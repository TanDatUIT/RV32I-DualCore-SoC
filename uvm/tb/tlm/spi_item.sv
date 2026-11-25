// =============================================================================
// Class       : spi_item
// Project     : Dual-Core RV32I SoC UVM Verification Environment
// Description : UVM sequence item for 8-bit full-duplex SPI transactions across
//               all 4 (CPOL, CPHA) modes.
// =============================================================================
`ifndef SPI_ITEM_SV
`define SPI_ITEM_SV

class spi_item extends uvm_sequence_item;
    rand logic [7:0] miso_byte;
    rand bit         use_loopback;

    // Observed fields from SPI bus + internal config tap
    logic [7:0]      mosi_byte;
    logic            cpol;
    logic            cpha;
    logic            cs_auto;
    logic [7:0]      clkdiv;
    time             timestamp;

    `uvm_object_utils_begin(spi_item)
        `uvm_field_int(mosi_byte,    UVM_ALL_ON)
        `uvm_field_int(miso_byte,    UVM_ALL_ON)
        `uvm_field_int(use_loopback, UVM_ALL_ON)
        `uvm_field_int(cpol,         UVM_ALL_ON)
        `uvm_field_int(cpha,         UVM_ALL_ON)
        `uvm_field_int(cs_auto,      UVM_ALL_ON)
        `uvm_field_int(clkdiv,       UVM_ALL_ON)
    `uvm_object_utils_end

    function new(string name = "spi_item");
        super.new(name);
        miso_byte    = 8'h00;
        mosi_byte    = 8'h00;
        use_loopback = 1'b1;
        cpol         = 1'b0;
        cpha         = 1'b0;
        cs_auto      = 1'b1;
        clkdiv       = 8'd1;
        timestamp    = 0;
    endfunction

    virtual function string convert2string();
        return $sformatf("SPI mode=%0d(CPOL=%0b,CPHA=%0b) cs_auto=%0b div=%0d MOSI=0x%02x MISO=0x%02x @%0t",
                         {cpol, cpha}, cpol, cpha, cs_auto, clkdiv, mosi_byte, miso_byte, timestamp);
    endfunction
endclass

`endif
