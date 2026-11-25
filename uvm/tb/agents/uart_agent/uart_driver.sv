// =============================================================================
// Class       : uart_driver
// Project     : Dual-Core RV32I SoC UVM Verification Environment
// Description : Active UART 8-N-1 Host->DUT driver on soc_pin_if.i_uart_rxd.
// =============================================================================
`ifndef UART_DRIVER_SV
`define UART_DRIVER_SV

class uart_driver extends uvm_driver #(uart_frame_item);
    `uvm_component_utils(uart_driver)

    soc_env_cfg        cfg;
    virtual soc_pin_if pin_vif;

    function new(string name = "uart_driver", uvm_component parent = null);
        super.new(name, parent);
    endfunction

    virtual function void build_phase(uvm_phase phase);
        super.build_phase(phase);
        if (!uvm_config_db#(soc_env_cfg)::get(this, "", "soc_env_cfg", cfg)) begin
            `uvm_fatal("UART_DRV", "Failed to get soc_env_cfg from uvm_config_db")
        end
        pin_vif = cfg.pin_vif;
        if (pin_vif == null) begin
            `uvm_fatal("UART_DRV", "pin_vif handle in soc_env_cfg is null")
        end
    endfunction

    virtual task run_phase(uvm_phase phase);
        uart_frame_item req;
        pin_vif.i_uart_rxd = 1'b1;

        forever begin
            seq_item_port.get_next_item(req);

            // Wait until out of reset before driving serial frame
            while (pin_vif.resetn !== 1'b1) begin
                @(posedge pin_vif.clk);
            end

            `uvm_info("UART_DRV", $sformatf("Driving H->D byte 0x%02x (gap=%0d)",
                      req.data, req.post_stop_clks), UVM_HIGH)

            pin_vif.uart_send_byte(req.data, cfg.clks_per_bit, req.post_stop_clks);

            seq_item_port.item_done();
        end
    endtask
endclass

`endif
