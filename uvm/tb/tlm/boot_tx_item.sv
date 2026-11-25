// =============================================================================
// Class       : boot_tx_item
// Project     : Dual-Core RV32I SoC UVM Verification Environment
// Description : High-level UART Secure Bootloader transaction summary used
//               for scoreboard verification and cg_uart_boot functional coverage.
// =============================================================================
`ifndef BOOT_TX_ITEM_SV
`define BOOT_TX_ITEM_SV

typedef enum logic [1:0] {
    BOOT_SYNC_VALID   = 2'd0,
    BOOT_SYNC_NOISE   = 2'd1,
    BOOT_SYNC_TIMEOUT = 2'd2
} boot_sync_e;

typedef enum logic [1:0] {
    BOOT_CRC_PASS          = 2'd0,
    BOOT_CRC_CORRUPT_1BIT  = 2'd1,
    BOOT_CRC_CORRUPT_MULTI = 2'd2,
    BOOT_CRC_TIMEOUT       = 2'd3
} boot_crc_status_e;

class boot_tx_item extends uvm_sequence_item;
    boot_sync_e       sync_type;
    int unsigned      word_len;
    boot_crc_status_e crc_status;
    logic [31:0]      golden_crc;
    logic [31:0]      sent_crc;
    logic [7:0]       dut_final_resp;  // EOT 0x04 or NAK 0x15
    int unsigned      ack_count;
    bit               boot_lock_after;

    `uvm_object_utils_begin(boot_tx_item)
        `uvm_field_enum(boot_sync_e,       sync_type,  UVM_ALL_ON)
        `uvm_field_int(word_len,                       UVM_ALL_ON | UVM_DEC)
        `uvm_field_enum(boot_crc_status_e, crc_status, UVM_ALL_ON)
        `uvm_field_int(golden_crc,                     UVM_ALL_ON)
        `uvm_field_int(sent_crc,                       UVM_ALL_ON)
        `uvm_field_int(dut_final_resp,                 UVM_ALL_ON)
        `uvm_field_int(ack_count,                      UVM_ALL_ON | UVM_DEC)
        `uvm_field_int(boot_lock_after,                UVM_ALL_ON)
    `uvm_object_utils_end

    function new(string name = "boot_tx_item");
        super.new(name);
        sync_type       = BOOT_SYNC_VALID;
        word_len        = 0;
        crc_status      = BOOT_CRC_PASS;
        golden_crc      = 32'd0;
        sent_crc        = 32'd0;
        dut_final_resp  = 8'h00;
        ack_count       = 0;
        boot_lock_after = 1'b0;
    endfunction

    virtual function string convert2string();
        return $sformatf("BOOT_TX sync=%s N=%0d crc_st=%s golden=0x%08x sent=0x%08x resp=0x%02x acks=%0d lock=%0b",
                         sync_type.name(), word_len, crc_status.name(),
                         golden_crc, sent_crc, dut_final_resp, ack_count, boot_lock_after);
    endfunction
endclass

`endif
