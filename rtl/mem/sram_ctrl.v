// =============================================================================
// Module      : sram_ctrl
// Project     : SoC Physical Design Final Project (Cadence GPDK 45nm)
// Description : Bus slave that adapts the 1RW hard macro sram_2k_macro
//               (1024 x 32-bit, CEN/WEN active-low, no byte enables) to the
//               SoC byte-enable write protocol.
//
//               * word write  : 1 macro cycle
//               * read        : 1 macro cycle (Q valid the cycle after)
//               * byte / half : read-modify-write, 3 macro cycles
//
//               This is the RTL answer to the "1W1R vs single-port macro"
//               problem documented in the SRAM macro datasheet note.
// =============================================================================
`default_nettype none

module sram_ctrl (
    input  wire        i_clk,
    input  wire        i_resetn,

    input  wire        i_req,
    input  wire        i_we,
    input  wire [3:0]  i_be,
    input  wire [11:0] i_addr,
    input  wire [31:0] i_wdata,

    output reg  [31:0] o_rdata,
    output reg         o_ready
);

    localparam [2:0] LP_IDLE = 3'd0;   // waiting for a bus request
    localparam [2:0] LP_ACC  = 3'd1;   // macro access cycle
    localparam [2:0] LP_CAP  = 3'd2;   // read data capture
    localparam [2:0] LP_MRG  = 3'd3;   // merge byte lanes for RMW
    localparam [2:0] LP_MWR  = 3'd4;   // write merged word back
    localparam [2:0] LP_DONE = 3'd5;   // response cycle

    reg [2:0]  reg_state;
    reg [9:0]  reg_addr;
    reg [31:0] reg_wdata;
    reg [3:0]  reg_be;
    reg        reg_we;
    reg [31:0] reg_mdata;

    wire w_word_write = reg_we && (reg_be == 4'b1111);
    wire w_byte_write = reg_we && (reg_be != 4'b1111);

    // Macro control: read unless this is a full-word write.
    wire w_macro_cen = (reg_state != LP_IDLE) && (reg_state != LP_DONE);
    wire w_macro_wen = ((reg_state == LP_ACC) && w_word_write) ? 1'b0 :
                       (reg_state == LP_MWR) ? 1'b0 : 1'b1;
    wire [31:0] w_macro_d = (reg_state == LP_MWR) ? reg_mdata : reg_wdata;

    wire [31:0] w_macro_q;

    sram_2k_macro u_sram_macro (
        .CLK (i_clk),
        .CEN (~w_macro_cen),
        .WEN (w_macro_wen),
        .A   (reg_addr),
        .D   (w_macro_d),
        .Q   (w_macro_q)
    );

    // Byte-lane merge: insert the new bytes into the word read from the macro.
    reg [31:0] w_merged;
    always @(*) begin : p_merge
        w_merged = w_macro_q;
        if (reg_be[0]) w_merged[7:0]   = reg_wdata[7:0];
        if (reg_be[1]) w_merged[15:8]  = reg_wdata[15:8];
        if (reg_be[2]) w_merged[23:16] = reg_wdata[23:16];
        if (reg_be[3]) w_merged[31:24] = reg_wdata[31:24];
    end

    always @(posedge i_clk or negedge i_resetn) begin : p_sram_ctrl
        if (!i_resetn) begin
            reg_state  <= LP_IDLE;
            reg_addr   <= 10'd0;
            reg_wdata  <= 32'd0;
            reg_be     <= 4'd0;
            reg_we     <= 1'b0;
            reg_mdata  <= 32'd0;
            o_rdata    <= 32'd0;
            o_ready    <= 1'b0;
        end else begin
            o_ready <= 1'b0;

            case (reg_state)
                LP_IDLE: begin
                    if (i_req) begin
                        reg_addr  <= i_addr[11:2];
                        reg_wdata <= i_wdata;
                        reg_be    <= i_be;
                        reg_we    <= i_we;
                        reg_state <= LP_ACC;
                    end
                end

                LP_ACC: begin
                    if (!reg_we) begin
                        reg_state <= LP_CAP;          // read in flight
                    end else if (w_word_write) begin
                        reg_state <= LP_DONE;         // write commits on this edge
                    end else if (w_byte_write) begin
                        reg_state <= LP_MRG;          // RMW: read first
                    end else begin
                        reg_state <= LP_DONE;
                    end
                end

                LP_CAP: begin
                    o_rdata   <= w_macro_q;
                    o_ready   <= 1'b1;
                    reg_state <= LP_IDLE;
                end

                LP_MRG: begin
                    reg_mdata <= w_merged;
                    reg_state <= LP_MWR;
                end

                LP_MWR: begin
                    reg_state <= LP_DONE;
                end

                LP_DONE: begin
                    o_rdata   <= reg_mdata;
                    o_ready   <= 1'b1;
                    reg_state <= LP_IDLE;
                end

                default: reg_state <= LP_IDLE;
            endcase
        end
    end

endmodule

`default_nettype wire
