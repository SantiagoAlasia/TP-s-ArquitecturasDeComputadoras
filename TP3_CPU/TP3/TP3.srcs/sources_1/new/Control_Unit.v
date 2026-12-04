`timescale 1ns / 1ps

//////////////////////////////////////////////////////////////////////////////////
// Company: UNC
// Module Name: Control_Unit
// Project Name: TP3-RISCV
// Description: Decodifica el opcode y genera las señales de control.
//              ecall/ebreak se usan como HALT.
//////////////////////////////////////////////////////////////////////////////////

module Control_Unit
(
    input  wire [6 : 0] i_opcode,

    output reg          o_reg_write,        // WB: escribe rd
    output reg          o_mem_write,        // MEM: store
    output reg          o_mem_to_reg,       // WB: rd <- memoria (loads)
    output reg          o_alu_src,          // EX: B = inmediato
    output reg  [1 : 0] o_alu_op,           // EX: ver ALU_Control
    output reg          o_branch,           // EX: beq/bne
    output reg          o_jump,             // EX: jal
    output reg          o_jump_register,    // EX: jalr
    output reg          o_upper_immediate,  // EX: A = 0 (lui)
    output reg          o_halt
);

    localparam [6 : 0] OPCODE_REGISTER  = 7'b0110011;
    localparam [6 : 0] OPCODE_IMMEDIATE = 7'b0010011;
    localparam [6 : 0] OPCODE_LOAD      = 7'b0000011;
    localparam [6 : 0] OPCODE_STORE     = 7'b0100011;
    localparam [6 : 0] OPCODE_BRANCH    = 7'b1100011;
    localparam [6 : 0] OPCODE_JAL       = 7'b1101111;
    localparam [6 : 0] OPCODE_JALR      = 7'b1100111;
    localparam [6 : 0] OPCODE_LUI       = 7'b0110111;
    localparam [6 : 0] OPCODE_SYSTEM    = 7'b1110011;

    localparam [1 : 0] ALU_OP_ADD       = 2'b00;
    localparam [1 : 0] ALU_OP_REGISTER  = 2'b10;
    localparam [1 : 0] ALU_OP_IMMEDIATE = 2'b11;

    always @(*)
    begin
        o_reg_write       = 1'b0;
        o_mem_write       = 1'b0;
        o_mem_to_reg      = 1'b0;
        o_alu_src         = 1'b0;
        o_alu_op          = ALU_OP_ADD;
        o_branch          = 1'b0;
        o_jump            = 1'b0;
        o_jump_register   = 1'b0;
        o_upper_immediate = 1'b0;
        o_halt            = 1'b0;

        case (i_opcode)
            OPCODE_REGISTER:
                begin
                    o_reg_write = 1'b1;
                    o_alu_op    = ALU_OP_REGISTER;
                end

            OPCODE_IMMEDIATE:
                begin
                    o_reg_write = 1'b1;
                    o_alu_src   = 1'b1;
                    o_alu_op    = ALU_OP_IMMEDIATE;
                end

            OPCODE_LOAD:
                begin
                    o_reg_write  = 1'b1;
                    o_mem_to_reg = 1'b1;
                    o_alu_src    = 1'b1;
                end

            OPCODE_STORE:
                begin
                    o_mem_write = 1'b1;
                    o_alu_src   = 1'b1;
                end

            OPCODE_BRANCH:
                o_branch = 1'b1;

            OPCODE_JAL:
                begin
                    o_reg_write = 1'b1;
                    o_jump      = 1'b1;
                end

            OPCODE_JALR:
                begin
                    o_reg_write     = 1'b1;
                    o_alu_src       = 1'b1;
                    o_jump_register = 1'b1;
                end

            OPCODE_LUI:
                begin
                    o_reg_write       = 1'b1;
                    o_alu_src         = 1'b1;
                    o_upper_immediate = 1'b1;
                end

            OPCODE_SYSTEM:
                o_halt = 1'b1;

            default: ;
        endcase
    end

endmodule
