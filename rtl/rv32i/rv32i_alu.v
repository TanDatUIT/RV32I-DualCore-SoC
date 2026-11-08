// =============================================================================
// Module      : rv32i_alu
// Project     : SoC Physical Design Final Project (Cadence GPDK 45nm)
// Description : 32-bit combinational ALU for the RV32I core.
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

    always @(*) begin : p_alu
        case (i_alu_op)
            LP_ALU_ADD : o_result = i_op_a + i_op_b;
            LP_ALU_SUB : o_result = i_op_a - i_op_b;
            LP_ALU_SLL : o_result = i_op_a << i_op_b[4:0];
            LP_ALU_SLT : o_result = {31'd0, ($signed(i_op_a) < $signed(i_op_b))};
            LP_ALU_SLTU: o_result = {31'd0, (i_op_a < i_op_b)};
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
