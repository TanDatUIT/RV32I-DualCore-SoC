// =============================================================================
// Class       : uart_monitor
// Project     : Dual-Core RV32I SoC UVM Verification Environment
// Description : Dual-channel UART 8-N-1 monitor decoding DUT->Host (o_uart_txd)
//               and Host->DUT (i_uart_rxd) streams, plus blocking helper API
//               for bootloader handshake sequences.
// =============================================================================
`ifndef UART_MONITOR_SV
`define UART_MONITOR_SV

class uart_monitor extends uvm_monitor;
    `uvm_component_utils(uart_monitor)

    soc_env_cfg        cfg;
    virtual soc_pin_if pin_vif;

    uvm_analysis_port #(uart_frame_item) tx_ap;  // DUT -> Host (o_uart_txd)
    uvm_analysis_port #(uart_frame_item) rx_ap;  // Host -> DUT (i_uart_rxd)

    // Internal FIFO for sequence-level handshake synchronization
    mailbox #(logic [7:0]) dut_tx_mbx;

    function new(string name = "uart_monitor", uvm_component parent = null);
        super.new(name, parent);
        tx_ap      = new("tx_ap", this);
        rx_ap      = new("rx_ap", this);
        dut_tx_mbx = new();
    endfunction

    virtual function void build_phase(uvm_phase phase);
        super.build_phase(phase);
        if (!uvm_config_db#(soc_env_cfg)::get(this, "", "soc_env_cfg", cfg)) begin
            `uvm_fatal("UART_MON", "Failed to get soc_env_cfg from uvm_config_db")
        end
        pin_vif = cfg.pin_vif;
        if (pin_vif == null) begin
            `uvm_fatal("UART_MON", "pin_vif handle in soc_env_cfg is null")
        end
    endfunction

    // Drain any stale bytes before a new bootloader phase
    virtual function void flush_dut_tx();
        logic [7:0] dummy;
        while (dut_tx_mbx.try_get(dummy)) begin
        end
    endfunction

    // Blocking wait for next DUT->Host byte with cycle timeout
    virtual task automatic wait_dut_tx_byte(
        output logic [7:0]  data,
        output bit          timed_out,
        input  int unsigned timeout_clks = 100000
    );
        int unsigned elapsed;
        data      = 8'h00;
        timed_out = 1'b0;
        elapsed   = 0;

        while (!dut_tx_mbx.try_get(data)) begin
            @(posedge pin_vif.clk);
            elapsed++;
            if (elapsed >= timeout_clks) begin
                timed_out = 1'b1;
                return;
            end
        end
    endtask

    virtual task run_phase(uvm_phase phase);
        fork
            monitor_dut_tx();
            monitor_host_rx();
        join
    endtask

    // Decode o_uart_txd (DUT -> Host)
    protected virtual task monitor_dut_tx();
        logic [7:0]     captured;
        int unsigned    b;
        bit             aborted;
        uart_frame_item item;

        forever begin
            // Wait for start bit while out of reset
            do begin
                @(posedge pin_vif.clk);
            end while (pin_vif.resetn !== 1'b1 || pin_vif.o_uart_txd !== 1'b0);

            aborted = 1'b0;
            // Half-bit check to reject reset/glitches
            repeat (cfg.clks_per_bit / 2) begin
                @(posedge pin_vif.clk);
                if (pin_vif.resetn !== 1'b1) begin
                    aborted = 1'b1;
                    break;
                end
            end
            if (aborted || pin_vif.o_uart_txd !== 1'b0) begin
                continue;
            end

            // Sample 8 data bits LSB-first at mid-bit
            captured = 8'h00;
            for (b = 0; b < 8; b++) begin
                repeat (cfg.clks_per_bit) begin
                    @(posedge pin_vif.clk);
                    if (pin_vif.resetn !== 1'b1) begin
                        aborted = 1'b1;
                        break;
                    end
                end
                if (aborted) break;
                captured[b] = pin_vif.o_uart_txd;
            end
            if (aborted) continue;

            // Advance past final data bit into stop/idle
            repeat ((cfg.clks_per_bit / 2) + 2) begin
                @(posedge pin_vif.clk);
                if (pin_vif.resetn !== 1'b1) begin
                    aborted = 1'b1;
                    break;
                end
            end
            if (aborted) continue;

            item = uart_frame_item::type_id::create("dut_tx_item");
            item.data      = captured;
            item.direction = UART_DIR_DUT_TO_HOST;
            item.timestamp = $time;

            `uvm_info("UART_MON", $sformatf("Captured DUT->Host byte: %s", item.convert2string()), UVM_HIGH)
            void'(dut_tx_mbx.try_put(captured));
            tx_ap.write(item);
        end
    endtask

    // Decode i_uart_rxd (Host -> DUT)
    protected virtual task monitor_host_rx();
        logic [7:0]     captured;
        int unsigned    b;
        bit             aborted;
        uart_frame_item item;

        forever begin
            do begin
                @(posedge pin_vif.clk);
            end while (pin_vif.resetn !== 1'b1 || pin_vif.i_uart_rxd !== 1'b0);

            aborted = 1'b0;
            repeat (cfg.clks_per_bit / 2) begin
                @(posedge pin_vif.clk);
                if (pin_vif.resetn !== 1'b1) begin
                    aborted = 1'b1;
                    break;
                end
            end
            if (aborted || pin_vif.i_uart_rxd !== 1'b0) begin
                continue;
            end

            captured = 8'h00;
            for (b = 0; b < 8; b++) begin
                repeat (cfg.clks_per_bit) begin
                    @(posedge pin_vif.clk);
                    if (pin_vif.resetn !== 1'b1) begin
                        aborted = 1'b1;
                        break;
                    end
                end
                if (aborted) break;
                captured[b] = pin_vif.i_uart_rxd;
            end
            if (aborted) continue;

            repeat ((cfg.clks_per_bit / 2) + 2) begin
                @(posedge pin_vif.clk);
                if (pin_vif.resetn !== 1'b1) begin
                    aborted = 1'b1;
                    break;
                end
            end
            if (aborted) continue;

            item = uart_frame_item::type_id::create("host_rx_item");
            item.data      = captured;
            item.direction = UART_DIR_HOST_TO_DUT;
            item.timestamp = $time;
            rx_ap.write(item);
        end
    endtask
endclass

`endif
