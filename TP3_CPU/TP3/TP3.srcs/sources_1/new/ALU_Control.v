`timescale 1ns / 1ps

//////////////////////////////////////////////////////////////////////////////////
// Company: UNC
// Module Name: ALU_Control
// Project Name: TP3-RISCV
// Description: Traduce alu_op (Control_Unit) + funct3/funct7 al opcode de la ALU.
//              En tipo I el bit 30 es parte del inmediato, salvo en srai.
//////////////////////////////////////////////////////////////////////////////////

module ALU_Control
(
    input  wire [1 : 0] i_alu_op,
    input  wire [2 : 0] i_funct3,
    input  wire         i_funct7_bit,   // instruccion[30]: distingue sub/sra

    output wire [3 : 0] o_opcode
);

    localparam [1 : 0] ALU_OP_REGISTER    = 2'b10;
    localparam [1 : 0] ALU_OP_IMMEDIATE   = 2'b11;
    localparam [2 : 0] FUNCT3_SHIFT_RIGHT = 3'b101;
    localparam [3 : 0] OPCODE_ADD         = 4'b0000;

    reg [3 : 0] opcode;

    always @(*)
    begin
        case (i_alu_op)
            ALU_OP_REGISTER  : opcode = {i_funct7_bit, i_funct3};
            ALU_OP_IMMEDIATE : opcode = {i_funct7_bit && (i_funct3 == FUNCT3_SHIFT_RIGHT), i_funct3};
            default          : opcode = OPCODE_ADD;   // loads, stores, jalr, lui
        endcase
    end

    assign o_opcode = opcode;

endmodule
