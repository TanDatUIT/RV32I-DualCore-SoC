// =============================================================================
// Class       : gpio_agent
// Project     : Dual-Core RV32I SoC UVM Verification Environment
// =============================================================================
`ifndef GPIO_AGENT_SV
`define GPIO_AGENT_SV

class gpio_agent extends uvm_agent;
    `uvm_component_utils(gpio_agent)

    soc_env_cfg    cfg;
    gpio_driver    driver;
    gpio_sequencer sequencer;
    gpio_monitor   monitor;

    uvm_analysis_port #(gpio_item) ap;

    function new(string name = "gpio_agent", uvm_component parent = null);
        super.new(name, parent);
    endfunction

    virtual function void build_phase(uvm_phase phase);
        super.build_phase(phase);
        if (!uvm_config_db#(soc_env_cfg)::get(this, "", "soc_env_cfg", cfg)) begin
            `uvm_fatal("GPIO_AGT", "Failed to get soc_env_cfg from uvm_config_db")
        end
        monitor = gpio_monitor::type_id::create("monitor", this);
        if (cfg.gpio_is_active == UVM_ACTIVE) begin
            driver    = gpio_driver::type_id::create("driver", this);
            sequencer = gpio_sequencer::type_id::create("sequencer", this);
        end
    endfunction

    virtual function void connect_phase(uvm_phase phase);
        super.connect_phase(phase);
        ap = monitor.ap;
        if (cfg.gpio_is_active == UVM_ACTIVE) begin
            driver.seq_item_port.connect(sequencer.seq_item_export);
        end
    endfunction
endclass

`endif
