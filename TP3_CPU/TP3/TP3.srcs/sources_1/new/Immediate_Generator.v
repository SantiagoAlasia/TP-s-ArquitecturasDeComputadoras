`timescale 1ns / 1ps

//////////////////////////////////////////////////////////////////////////////////
// Company: UNC
// Module Name: Immediate_Generator
// Project Name: TP3-RISCV
// Description: Arma el inmediato de 32 bits con extension de signo segun el
//              formato de la instruccion (I, S, B, U, J).
//////////////////////////////////////////////////////////////////////////////////

module Immediate_Generator
(
    input  wire [31 : 0] i_instruction,

    output wire [31 : 0] o_immediate
);

    localparam [6 : 0] OPCODE_STORE  = 7'b0100011;
    localparam [6 : 0] OPCODE_BRANCH = 7'b1100011;
    localparam [6 : 0] OPCODE_LUI    = 7'b0110111;
    localparam [6 : 0] OPCODE_JAL    = 7'b1101111;

    wire [31 : 0] inst = i_instruction;
    wire          sign = inst[31];

    reg  [31 : 0] immediate;

    always @(*)
    begin
        case (inst[6 : 0])
            OPCODE_STORE  : immediate = {{20{sign}}, inst[31 : 25], inst[11 : 7]};
            OPCODE_BRANCH : immediate = {{19{sign}}, sign, inst[7], inst[30 : 25], inst[11 : 8], 1'b0};
            OPCODE_LUI    : immediate = {inst[31 : 12], 12'b0};
            OPCODE_JAL    : immediate = {{11{sign}}, sign, inst[19 : 12], inst[20], inst[30 : 21], 1'b0};
            default       : immediate = {{20{sign}}, inst[31 : 20]};   // tipo I: loads, op-imm, jalr
        endcase
    end

    assign o_immediate = immediate;

endmodule
