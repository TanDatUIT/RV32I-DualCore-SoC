// =============================================================================
// Class       : sys_tap_agent
// Project     : Dual-Core RV32I SoC UVM Verification Environment
// Description : Passive white-box tap agent wrapping sys_tap_monitor.
// =============================================================================
`ifndef SYS_TAP_AGENT_SV
`define SYS_TAP_AGENT_SV

class sys_tap_agent extends uvm_agent;
    `uvm_component_utils(sys_tap_agent)

    sys_tap_monitor monitor;
    uvm_analysis_port #(bus_tap_item) ap;

    function new(string name = "sys_tap_agent", uvm_component parent = null);
        super.new(name, parent);
    endfunction

    virtual function void build_phase(uvm_phase phase);
        super.build_phase(phase);
        monitor = sys_tap_monitor::type_id::create("monitor", this);
    endfunction

    virtual function void connect_phase(uvm_phase phase);
        super.connect_phase(phase);
        ap = monitor.ap;
    endfunction
endclass

`endif
