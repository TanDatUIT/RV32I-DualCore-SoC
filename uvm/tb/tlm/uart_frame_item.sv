// =============================================================================
// Class       : uart_frame_item
// Project     : Dual-Core RV32I SoC UVM Verification Environment
// Description : UVM sequence item representing a single 8-N-1 UART byte
//               (either Host -> DUT on i_uart_rxd or DUT -> Host on o_uart_txd).
// =============================================================================
`ifndef UART_FRAME_ITEM_SV
`define UART_FRAME_ITEM_SV

typedef enum logic [1:0] {
    UART_DIR_HOST_TO_DUT = 2'd0,
    UART_DIR_DUT_TO_HOST = 2'd1
} uart_dir_e;

class uart_frame_item extends uvm_sequence_item;
    rand logic [7:0]  data;
    rand int unsigned post_stop_clks;
    uart_dir_e        direction;
    bit               is_noise;
    time              timestamp;

    constraint c_post_stop {
        post_stop_clks inside {[2:8]};
    }

    `uvm_object_utils_begin(uart_frame_item)
        `uvm_field_int(data,           UVM_ALL_ON)
        `uvm_field_int(post_stop_clks, UVM_ALL_ON | UVM_DEC)
        `uvm_field_enum(uart_dir_e, direction, UVM_ALL_ON)
        `uvm_field_int(is_noise,       UVM_ALL_ON)
    `uvm_object_utils_end

    function new(string name = "uart_frame_item");
        super.new(name);
        data           = 8'h00;
        post_stop_clks = 2;
        direction      = UART_DIR_HOST_TO_DUT;
        is_noise       = 1'b0;
        timestamp      = 0;
    endfunction

    virtual function string convert2string();
        return $sformatf("UART[%s] data=0x%02x ('%s') gap=%0d noise=%0b @%0t",
                         (direction == UART_DIR_HOST_TO_DUT) ? "H->D" : "D->H",
                         data,
                         (data >= 8'h20 && data <= 8'h7E) ? string'(data) : ".",
                         post_stop_clks, is_noise, timestamp);
    endfunction
endclass

`endif
