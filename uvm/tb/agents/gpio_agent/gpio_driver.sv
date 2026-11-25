// =============================================================================
// Class       : gpio_driver
// Project     : Dual-Core RV32I SoC UVM Verification Environment
// Description : Active 16-bit GPIO input driver (accounts for 2-FF sync delay
//               in soc_gpio.v by holding each driven vector >= 3 clock cycles).
// =============================================================================
`ifndef GPIO_DRIVER_SV
`define GPIO_DRIVER_SV

class gpio_driver extends uvm_driver #(gpio_item);
    `uvm_component_utils(gpio_driver)

    soc_env_cfg        cfg;
    virtual soc_pin_if pin_vif;

    function new(string name = "gpio_driver", uvm_component parent = null);
        super.new(name, parent);
    endfunction

    virtual function void build_phase(uvm_phase phase);
        super.build_phase(phase);
        if (!uvm_config_db#(soc_env_cfg)::get(this, "", "soc_env_cfg", cfg)) begin
            `uvm_fatal("GPIO_DRV", "Failed to get soc_env_cfg from uvm_config_db")
        end
        pin_vif = cfg.pin_vif;
        if (pin_vif == null) begin
            `uvm_fatal("GPIO_DRV", "pin_vif handle in soc_env_cfg is null")
        end
    endfunction

    virtual task run_phase(uvm_phase phase);
        gpio_item    req;
        int unsigned hold;

        forever begin
            seq_item_port.get_next_item(req);

            @(posedge pin_vif.clk);
            pin_vif.i_gpio_in <= req.gpio_in;

            // Enforce >= 3 cycles so 2-FF synchronizer (reg_gpio_in_sync1/2) settles
            hold = (req.hold_cycles < 3) ? 3 : req.hold_cycles;
            repeat (hold) @(posedge pin_vif.clk);

            `uvm_info("GPIO_DRV", $sformatf("Drove i_gpio_in=0x%04x for %0d cycles",
                      req.gpio_in, hold), UVM_HIGH)

            seq_item_port.item_done();
        end
    endtask
endclass

`endif
