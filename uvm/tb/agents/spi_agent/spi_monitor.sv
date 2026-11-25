// =============================================================================
// Class       : spi_monitor
// Project     : Dual-Core RV32I SoC UVM Verification Environment
// Description : Monitors 8-bit full-duplex SPI transfers across all 4
//               (CPOL, CPHA) modes and emits spi_item on analysis port.
// =============================================================================
`ifndef SPI_MONITOR_SV
`define SPI_MONITOR_SV

class spi_monitor extends uvm_monitor;
    `uvm_component_utils(spi_monitor)

    soc_env_cfg        cfg;
    virtual soc_pin_if pin_vif;
    virtual soc_tap_if tap_vif;

    uvm_analysis_port #(spi_item) ap;

    function new(string name = "spi_monitor", uvm_component parent = null);
        super.new(name, parent);
        ap = new("ap", this);
    endfunction

    virtual function void build_phase(uvm_phase phase);
        super.build_phase(phase);
        if (!uvm_config_db#(soc_env_cfg)::get(this, "", "soc_env_cfg", cfg)) begin
            `uvm_fatal("SPI_MON", "Failed to get soc_env_cfg from uvm_config_db")
        end
        pin_vif = cfg.pin_vif;
        tap_vif = cfg.tap_vif;
        if (pin_vif == null || tap_vif == null) begin
            `uvm_fatal("SPI_MON", "pin_vif or tap_vif is null in soc_env_cfg")
        end
    endfunction

    virtual task run_phase(uvm_phase phase);
        logic       prev_sclk;
        logic [7:0] mosi_sh;
        logic [7:0] miso_sh;
        int         bit_cnt;
        bit         sample_edge;
        logic       cpol, cpha;
        spi_item    item;

        prev_sclk = 1'b0;
        bit_cnt   = 0;
        mosi_sh   = 8'h00;
        miso_sh   = 8'h00;

        forever begin
            @(posedge pin_vif.clk);

            if (pin_vif.resetn !== 1'b1 || !tap_vif.spi_en) begin
                bit_cnt   = 0;
                prev_sclk = pin_vif.o_spi_sclk;
                continue;
            end

            // Track active frame (either CS_n low or controller busy in manual CS mode)
            if (pin_vif.o_spi_cs_n === 1'b1 && !tap_vif.spi_busy) begin
                bit_cnt   = 0;
                prev_sclk = pin_vif.o_spi_sclk;
                continue;
            end

            cpol = tap_vif.spi_cpol;
            cpha = tap_vif.spi_cpha;

            // Sample on leading edge (CPHA=0) or trailing edge (CPHA=1)
            if (!cpha) begin
                sample_edge = (prev_sclk === cpol) && (pin_vif.o_spi_sclk !== cpol);
            end else begin
                sample_edge = (prev_sclk !== cpol) && (pin_vif.o_spi_sclk === cpol);
            end

            if (sample_edge) begin
                mosi_sh = {mosi_sh[6:0], pin_vif.o_spi_mosi};
                miso_sh = {miso_sh[6:0], pin_vif.i_spi_miso};
                bit_cnt++;

                if (bit_cnt == 8) begin
                    item = spi_item::type_id::create("spi_obs");
                    item.mosi_byte    = mosi_sh;
                    item.miso_byte    = miso_sh;
                    item.cpol         = cpol;
                    item.cpha         = cpha;
                    item.cs_auto      = tap_vif.spi_cs_auto;
                    item.clkdiv       = tap_vif.spi_clkdiv;
                    item.use_loopback = pin_vif.spi_loopback_en;
                    item.timestamp    = $time;

                    `uvm_info("SPI_MON", item.convert2string(), UVM_MEDIUM)
                    ap.write(item);
                    bit_cnt = 0;
                end
            end

            prev_sclk = pin_vif.o_spi_sclk;
        end
    endtask
endclass

`endif
