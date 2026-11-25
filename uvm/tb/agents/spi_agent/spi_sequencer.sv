// =============================================================================
// Class       : spi_sequencer
// Project     : Dual-Core RV32I SoC UVM Verification Environment
// =============================================================================
`ifndef SPI_SEQUENCER_SV
`define SPI_SEQUENCER_SV

class spi_sequencer extends uvm_sequencer #(spi_item);
    `uvm_component_utils(spi_sequencer)

    function new(string name = "spi_sequencer", uvm_component parent = null);
        super.new(name, parent);
    endfunction
endclass

`endif
