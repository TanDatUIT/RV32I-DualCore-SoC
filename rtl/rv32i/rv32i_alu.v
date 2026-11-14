// =============================================================================
// Module      : rv32i_alu
// Project     : SoC Physical Design Final Project (Cadence GPDK 45nm)
// Description : 32-bit combinational ALU for the RV32I core.
//               Optimized with unified adder/subtractor/comparator datapath
//               for area and timing closure.
// =============================================================================
`default_nettype none

module rv32i_alu (
    input  wire [3:0]  i_alu_op,
    input  wire [31:0] i_op_a,
    input  wire [31:0] i_op_b,
    output reg  [31:0] o_result
);

    localparam [3:0] LP_ALU_ADD  = 4'd0;
    localparam [3:0] LP_ALU_SUB  = 4'd1;
    localparam [3:0] LP_ALU_SLL  = 4'd2;
    localparam [3:0] LP_ALU_SLT  = 4'd3;
    localparam [3:0] LP_ALU_SLTU = 4'd4;
    localparam [3:0] LP_ALU_XOR  = 4'd5;
    localparam [3:0] LP_ALU_SRL  = 4'd6;
    localparam [3:0] LP_ALU_SRA  = 4'd7;
    localparam [3:0] LP_ALU_OR   = 4'd8;
    localparam [3:0] LP_ALU_AND  = 4'd9;
    localparam [3:0] LP_ALU_PASS = 4'd10;

    // -------------------------------------------------------------------------
    // Shared 33-bit Adder/Subtractor and Comparator Unit
    // Unifies ADD, SUB, SLT, SLTU onto a single adder to eliminate redundant
    // arithmetic datapath operators and minimize cell area / fanout.
    // -------------------------------------------------------------------------
    wire        w_is_sub = (i_alu_op == LP_ALU_SUB)  ||
                           (i_alu_op == LP_ALU_SLT)  ||
                           (i_alu_op == LP_ALU_SLTU);
    wire [31:0] w_b_inv  = w_is_sub ? ~i_op_b : i_op_b;
    wire [32:0] w_adder  = {1'b0, i_op_a} + {1'b0, w_b_inv} + {32'd0, w_is_sub};

    // SLT (signed comparison):
    // Different signs: op_a < op_b iff op_a is negative (i_op_a[31] == 1)
    // Same signs: op_a < op_b iff (op_a - op_b) is negative (w_adder[31] == 1)
    wire w_slt = (i_op_a[31] != i_op_b[31]) ? i_op_a[31] : w_adder[31];

    // SLTU (unsigned comparison):
    // op_a < op_b iff carry-out from (op_a + ~op_b + 1) is 0
    wire w_sltu = ~w_adder[32];

    always @(*) begin : p_alu
        case (i_alu_op)
            LP_ALU_ADD : o_result = w_adder[31:0];
            LP_ALU_SUB : o_result = w_adder[31:0];
            LP_ALU_SLL : o_result = i_op_a << i_op_b[4:0];
            LP_ALU_SLT : o_result = {31'd0, w_slt};
            LP_ALU_SLTU: o_result = {31'd0, w_sltu};
            LP_ALU_XOR : o_result = i_op_a ^ i_op_b;
            LP_ALU_SRL : o_result = i_op_a >> i_op_b[4:0];
            LP_ALU_SRA : o_result = $signed(i_op_a) >>> i_op_b[4:0];
            LP_ALU_OR  : o_result = i_op_a | i_op_b;
            LP_ALU_AND : o_result = i_op_a & i_op_b;
            LP_ALU_PASS: o_result = i_op_b;
            default    : o_result = i_op_b;
        endcase
    end

endmodule

`default_nettype wire
