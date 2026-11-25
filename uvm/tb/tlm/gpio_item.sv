// =============================================================================
// Class       : gpio_item
// Project     : Dual-Core RV32I SoC UVM Verification Environment
// Description : UVM sequence item for 16-bit GPIO stimulus and observation.
// =============================================================================
`ifndef GPIO_ITEM_SV
`define GPIO_ITEM_SV

class gpio_item extends uvm_sequence_item;
    rand logic [15:0] gpio_in;
    rand int unsigned hold_cycles;

    // Observed output state
    logic [15:0]      gpio_out;
    logic [15:0]      gpio_oe;
    bit               is_observed;
    time              timestamp;

    constraint c_hold {
        hold_cycles inside {[4:64]};
    }

    `uvm_object_utils_begin(gpio_item)
        `uvm_field_int(gpio_in,     UVM_ALL_ON)
        `uvm_field_int(gpio_out,    UVM_ALL_ON)
        `uvm_field_int(gpio_oe,     UVM_ALL_ON)
        `uvm_field_int(hold_cycles, UVM_ALL_ON | UVM_DEC)
        `uvm_field_int(is_observed, UVM_ALL_ON)
    `uvm_object_utils_end

    function new(string name = "gpio_item");
        super.new(name);
        gpio_in     = 16'h0000;
        gpio_out    = 16'h0000;
        gpio_oe     = 16'h0000;
        hold_cycles = 10;
        is_observed = 1'b0;
        timestamp   = 0;
    endfunction

    virtual function string convert2string();
        return $sformatf("GPIO in=0x%04x out=0x%04x oe=0x%04x hold=%0d obs=%0b @%0t",
                         gpio_in, gpio_out, gpio_oe, hold_cycles, is_observed, timestamp);
    endfunction
endclass

`endif
