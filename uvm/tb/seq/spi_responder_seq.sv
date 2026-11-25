// =============================================================================
// Class       : spi_responder_seq
// Project     : Dual-Core RV32I SoC UVM Verification Environment
// Description : SPI responder sequences supporting zero-delay loopback mode
//               and randomized MISO slave response patterns.
// =============================================================================
`ifndef SPI_RESPONDER_SEQ_SV
`define SPI_RESPONDER_SEQ_SV

class spi_loopback_seq extends uvm_sequence #(spi_item);
    `uvm_object_utils(spi_loopback_seq)

    function new(string name = "spi_loopback_seq");
        super.new(name);
    endfunction

    virtual task body();
        spi_item req;
        req = spi_item::type_id::create("spi_lb_req");
        start_item(req);
        req.use_loopback = 1'b1;
        req.miso_byte    = 8'h00;
        finish_item(req);
    endtask
endclass

class spi_random_responder_seq extends uvm_sequence #(spi_item);
    `uvm_object_utils(spi_random_responder_seq)

    int unsigned num_xfers;

    function new(string name = "spi_random_responder_seq");
        super.new(name);
        num_xfers = 8;
    endfunction

    virtual task body();
        spi_item req;
        logic [7:0] corner_bytes [0:3] = '{8'h00, 8'hFF, 8'hA5, 8'h5A};

        for (int unsigned i = 0; i < num_xfers; i++) begin
            req = spi_item::type_id::create($sformatf("spi_resp_%0d", i));
            start_item(req);
            if (i < 4) begin
                req.use_loopback = 1'b0;
                req.miso_byte    = corner_bytes[i];
            end else begin
                if (!req.randomize() with { use_loopback == 1'b0; }) begin
                    `uvm_fatal("SPI_SEQ", "Randomization failed for spi_item")
                end
            end
            finish_item(req);
        end
    endtask
endclass

`endif
