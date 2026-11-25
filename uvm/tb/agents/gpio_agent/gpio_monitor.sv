// =============================================================================
// Class       : gpio_monitor
// Project     : Dual-Core RV32I SoC UVM Verification Environment
// Description : Monitors o_gpio_out / o_gpio_oe / i_gpio_in transitions on
//               every rising clock edge while out of reset.
// =============================================================================
`ifndef GPIO_MONITOR_SV
`define GPIO_MONITOR_SV

class gpio_monitor extends uvm_monitor;
    `uvm_component_utils(gpio_monitor)

    soc_env_cfg        cfg;
    virtual soc_pin_if pin_vif;

    uvm_analysis_port #(gpio_item) ap;

    function new(string name = "gpio_monitor", uvm_component parent = null);
        super.new(name, parent);
        ap = new("ap", this);
    endfunction

    virtual function void build_phase(uvm_phase phase);
        super.build_phase(phase);
        if (!uvm_config_db#(soc_env_cfg)::get(this, "", "soc_env_cfg", cfg)) begin
            `uvm_fatal("GPIO_MON", "Failed to get soc_env_cfg from uvm_config_db")
        end
        pin_vif = cfg.pin_vif;
        if (pin_vif == null) begin
            `uvm_fatal("GPIO_MON", "pin_vif handle in soc_env_cfg is null")
        end
    endfunction

    virtual task run_phase(uvm_phase phase);
        logic [15:0] prev_out = 16'h0000;
        logic [15:0] prev_oe  = 16'h0000;
        logic [15:0] prev_in  = 16'h0000;
        bit          in_reset = 1'b1;
        gpio_item    item;

        forever begin
            @(posedge pin_vif.clk);
            if (pin_vif.resetn !== 1'b1) begin
                in_reset = 1'b1;
                prev_out = 16'h0000;
                prev_oe  = 16'h0000;
                prev_in  = pin_vif.i_gpio_in;
                continue;
            end

            if (in_reset ||
                (pin_vif.o_gpio_out !== prev_out) ||
                (pin_vif.o_gpio_oe  !== prev_oe)  ||
                (pin_vif.i_gpio_in  !== prev_in)) begin
                in_reset = 1'b0;
                prev_out = pin_vif.o_gpio_out;
                prev_oe  = pin_vif.o_gpio_oe;
                prev_in  = pin_vif.i_gpio_in;

                item = gpio_item::type_id::create("gpio_obs");
                item.gpio_in     = pin_vif.i_gpio_in;
                item.gpio_out    = pin_vif.o_gpio_out;
                item.gpio_oe     = pin_vif.o_gpio_oe;
                item.is_observed = 1'b1;
                item.timestamp   = $time;
                ap.write(item);
            end
        end
    endtask
endclass

`endif
