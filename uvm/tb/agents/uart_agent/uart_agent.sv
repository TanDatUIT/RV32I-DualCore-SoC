// =============================================================================
// Class       : uart_agent
// Project     : Dual-Core RV32I SoC UVM Verification Environment
// =============================================================================
`ifndef UART_AGENT_SV
`define UART_AGENT_SV

class uart_agent extends uvm_agent;
    `uvm_component_utils(uart_agent)

    soc_env_cfg    cfg;
    uart_driver    driver;
    uart_sequencer sequencer;
    uart_monitor   monitor;

    uvm_analysis_port #(uart_frame_item) tx_ap;
    uvm_analysis_port #(uart_frame_item) rx_ap;

    function new(string name = "uart_agent", uvm_component parent = null);
        super.new(name, parent);
    endfunction

    virtual function void build_phase(uvm_phase phase);
        super.build_phase(phase);
        if (!uvm_config_db#(soc_env_cfg)::get(this, "", "soc_env_cfg", cfg)) begin
            `uvm_fatal("UART_AGT", "Failed to get soc_env_cfg from uvm_config_db")
        end
        monitor = uart_monitor::type_id::create("monitor", this);
        if (cfg.uart_is_active == UVM_ACTIVE) begin
            driver    = uart_driver::type_id::create("driver", this);
            sequencer = uart_sequencer::type_id::create("sequencer", this);
        end
    endfunction

    virtual function void connect_phase(uvm_phase phase);
        super.connect_phase(phase);
        tx_ap = monitor.tx_ap;
        rx_ap = monitor.rx_ap;
        if (cfg.uart_is_active == UVM_ACTIVE) begin
            driver.seq_item_port.connect(sequencer.seq_item_export);
        end
    endfunction
endclass

`endif
