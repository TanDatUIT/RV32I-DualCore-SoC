// =============================================================================
// Class       : gpio_sequencer
// Project     : Dual-Core RV32I SoC UVM Verification Environment
// =============================================================================
`ifndef GPIO_SEQUENCER_SV
`define GPIO_SEQUENCER_SV

class gpio_sequencer extends uvm_sequencer #(gpio_item);
    `uvm_component_utils(gpio_sequencer)

    function new(string name = "gpio_sequencer", uvm_component parent = null);
        super.new(name, parent);
    endfunction
endclass

`endif
