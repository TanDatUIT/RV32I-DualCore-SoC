// =============================================================================
// Module      : accel_wrapper
// Project     : SoC Physical Design Final Project (Cadence GPDK 45nm)
// Description : Bus wrapper (master/slave handshake) around the 4x4 systolic
//               MAC array. The array itself is a streaming accelerator: it
//               consumes one row of A and one column of B per cycle while
//               `busy` is high (10 cycles), so the wrapper buffers both
//               matrices in registers and streams them out.
//
// Register map (byte offsets, 32-bit accesses)
//   0x00 CTRL    [0] start (self clearing), [1] clear (self clearing)
//   0x04 STATUS  [0] busy, [1] done (sticky, cleared by reading STATUS)
//   0x08 A_IDX   [3:0] element index 0..15  (A[i][k] -> i*4+k)
//   0x0C A_DATA  [7:0] signed element
//   0x10 B_IDX   [3:0] element index 0..15  (B[k][j] -> k*4+j)
//   0x14 B_DATA  [7:0] signed element
//   0x18 R_IDX   [1:0] row, [3:2] column of the result to read
//   0x1C R_DATA  [19:0] signed accumulator result
// =============================================================================
`default_nettype none

module accel_wrapper (
    input  wire        i_clk,
    input  wire        i_resetn,

    input  wire        i_req,
    input  wire        i_we,
    input  wire [7:0]  i_addr,
    input  wire [31:0] i_wdata,

    output reg  [31:0] o_rdata,
    output wire        o_ready
);

    localparam [3:0] LP_REG_CTRL   = 4'h0;
    localparam [3:0] LP_REG_STATUS = 4'h1;
    localparam [3:0] LP_REG_A_IDX  = 4'h2;
    localparam [3:0] LP_REG_A_DATA = 4'h3;
    localparam [3:0] LP_REG_B_IDX  = 4'h4;
    localparam [3:0] LP_REG_B_DATA = 4'h5;
    localparam [3:0] LP_REG_R_IDX  = 4'h6;
    localparam [3:0] LP_REG_R_DATA = 4'h7;

    localparam [1:0] LP_ST_IDLE  = 2'd0;
    localparam [1:0] LP_ST_CLEAR = 2'd1;
    localparam [1:0] LP_ST_START = 2'd2;
    localparam [1:0] LP_ST_RUN   = 2'd3;

    wire [3:0] w_reg_sel = {1'b0, i_addr[4:2]};

    reg [7:0]  reg_mat_a [0:15];
    reg [7:0]  reg_mat_b [0:15];
    reg [3:0]  reg_idx_a;
    reg [3:0]  reg_idx_b;
    reg [3:0]  reg_idx_r;
    reg [2:0]  reg_k;
    reg [1:0]  reg_state;
    reg        reg_start;
    reg        reg_clear;
    reg        reg_done_sticky;
    reg [3:0]  reg_row_sel;

    wire       w_accel_busy;
    wire       w_accel_done;
    wire signed [19:0] w_res0;
    wire signed [19:0] w_res1;
    wire signed [19:0] w_res2;
    wire signed [19:0] w_res3;

    wire w_active = (reg_k < 3'd4);

    wire signed [7:0] w_a0 = w_active ? reg_mat_a[{2'b00, reg_k[1:0]}] : 8'sd0;
    wire signed [7:0] w_a1 = w_active ? reg_mat_a[{2'b01, reg_k[1:0]}] : 8'sd0;
    wire signed [7:0] w_a2 = w_active ? reg_mat_a[{2'b10, reg_k[1:0]}] : 8'sd0;
    wire signed [7:0] w_a3 = w_active ? reg_mat_a[{2'b11, reg_k[1:0]}] : 8'sd0;

    wire signed [7:0] w_b0 = w_active ? reg_mat_b[{reg_k[1:0], 2'b00}] : 8'sd0;
    wire signed [7:0] w_b1 = w_active ? reg_mat_b[{reg_k[1:0], 2'b01}] : 8'sd0;
    wire signed [7:0] w_b2 = w_active ? reg_mat_b[{reg_k[1:0], 2'b10}] : 8'sd0;
    wire signed [7:0] w_b3 = w_active ? reg_mat_b[{reg_k[1:0], 2'b11}] : 8'sd0;

    accelerator_top u_accelerator (
        .clk      (i_clk),
        .rst_n    (i_resetn),
        .start    (reg_start),
        .clear    (reg_clear),
        .row_sel  (reg_row_sel),
        .a_row0   (w_a0),
        .a_row1   (w_a1),
        .a_row2   (w_a2),
        .a_row3   (w_a3),
        .b_col0   (w_b0),
        .b_col1   (w_b1),
        .b_col2   (w_b2),
        .b_col3   (w_b3),
        .res_out0 (w_res0),
        .res_out1 (w_res1),
        .res_out2 (w_res2),
        .res_out3 (w_res3),
        .busy     (w_accel_busy),
        .done     (w_accel_done)
    );

    // Result column mux
    wire signed [19:0] w_res_col = (reg_idx_r[3:2] == 2'd0) ? w_res0 :
                                   (reg_idx_r[3:2] == 2'd1) ? w_res1 :
                                   (reg_idx_r[3:2] == 2'd2) ? w_res2 : w_res3;

    assign o_ready = i_req;

    // -------------------------------------------------------------------------
    // Read mux
    // -------------------------------------------------------------------------
    always @(*) begin : p_read
        o_rdata = 32'd0;
        if (!i_we) begin
            case (w_reg_sel)
                LP_REG_STATUS: o_rdata = {30'd0, reg_done_sticky, w_accel_busy};
                LP_REG_A_DATA: o_rdata = {24'd0, reg_mat_a[reg_idx_a]};
                LP_REG_B_DATA: o_rdata = {24'd0, reg_mat_b[reg_idx_b]};
                LP_REG_R_DATA: o_rdata = {{12{w_res_col[19]}}, w_res_col};
                default      : o_rdata = 32'd0;
            endcase
        end
    end

    // -------------------------------------------------------------------------
    // Register writes / FSM
    // -------------------------------------------------------------------------
    always @(posedge i_clk or negedge i_resetn) begin : p_accel_wrap
        if (!i_resetn) begin
            reg_idx_a       <= 4'd0;
            reg_idx_b       <= 4'd0;
            reg_idx_r       <= 4'd0;
            reg_k           <= 3'd0;
            reg_state       <= LP_ST_IDLE;
            reg_start       <= 1'b0;
            reg_clear       <= 1'b0;
            reg_done_sticky <= 1'b0;
            reg_row_sel     <= 4'b0001;
        end else begin
            reg_start <= 1'b0;
            reg_clear <= 1'b0;

            // streaming index counter
            if (w_accel_busy) begin
                reg_k <= reg_k + 3'd1;
            end else begin
                reg_k <= 3'd0;
            end

            // sticky done flag, cleared by reading STATUS
            if (w_accel_done) begin
                reg_done_sticky <= 1'b1;
            end
            if (i_req && !i_we && (w_reg_sel == LP_REG_STATUS)) begin
                reg_done_sticky <= 1'b0;
            end

            // software register writes
            if (i_req && i_we) begin
                case (w_reg_sel)
                    LP_REG_CTRL: begin
                        if (i_wdata[0] && (reg_state == LP_ST_IDLE)) begin
                            reg_state <= LP_ST_CLEAR;
                        end
                    end
                    LP_REG_A_IDX: reg_idx_a <= i_wdata[3:0];
                    LP_REG_A_DATA: reg_mat_a[reg_idx_a] <= i_wdata[7:0];
                    LP_REG_B_IDX: reg_idx_b <= i_wdata[3:0];
                    LP_REG_B_DATA: reg_mat_b[reg_idx_b] <= i_wdata[7:0];
                    LP_REG_R_IDX: begin
                        reg_idx_r   <= i_wdata[3:0];
                        reg_row_sel <= 4'b0001 << i_wdata[1:0];
                    end
                    default: begin
                        // STATUS is read-only here
                    end
                endcase
            end

            // start sequence: one clear cycle, one start pulse, then wait
            case (reg_state)
                LP_ST_IDLE: begin
                    reg_clear <= 1'b0;
                end
                LP_ST_CLEAR: begin
                    reg_clear <= 1'b1;
                    reg_state <= LP_ST_START;
                end
                LP_ST_START: begin
                    reg_clear <= 1'b0;
                    reg_start <= 1'b1;
                    reg_state <= LP_ST_RUN;
                end
                LP_ST_RUN: begin
                    if (w_accel_done) begin
                        reg_state <= LP_ST_IDLE;
                    end
                end
                default: reg_state <= LP_ST_IDLE;
            endcase
        end
    end

endmodule

`default_nettype wire
