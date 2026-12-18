`timescale 1ns / 1ps

//////////////////////////////////////////////////////////////////////////////////
// Company: UNC
// Module Name: ID_EX
// Project Name: TP3-RISCV
// Description: Latch ID/EX con soporte de enable y flush.
//////////////////////////////////////////////////////////////////////////////////

module ID_EX
#(
    parameter NB_DATA = 32,
    parameter NB_REG  = 5
)
(
    input  wire                   clk,
    input  wire                   i_reset,
    input  wire                   i_enable,
    input  wire                   i_flush,
    input  wire [NB_DATA - 1 : 0] i_pc,
    input  wire                   i_valid,
    input  wire [NB_DATA - 1 : 0] i_read_data_1,
    input  wire [NB_DATA - 1 : 0] i_read_data_2,
    input  wire [NB_DATA - 1 : 0] i_immediate,
    input  wire [NB_REG  - 1 : 0] i_rs1,
    input  wire [NB_REG  - 1 : 0] i_rs2,
    input  wire [NB_REG  - 1 : 0] i_rd,
    input  wire [2 : 0]           i_funct3,
    input  wire                   i_funct7_bit,
    input  wire                   i_reg_write,
    input  wire                   i_mem_write,
    input  wire                   i_mem_to_reg,
    input  wire                   i_alu_src,
    input  wire [1 : 0]           i_alu_op,
    input  wire                   i_branch,
    input  wire                   i_jump,
    input  wire                   i_jump_register,
    input  wire                   i_upper_immediate,
    input  wire                   i_halt,

    output wire [NB_DATA - 1 : 0] o_pc,
    output wire                   o_valid,
    output wire [NB_DATA - 1 : 0] o_read_data_1,
    output wire [NB_DATA - 1 : 0] o_read_data_2,
    output wire [NB_DATA - 1 : 0] o_immediate,
    output wire [NB_REG  - 1 : 0] o_rs1,
    output wire [NB_REG  - 1 : 0] o_rs2,
    output wire [NB_REG  - 1 : 0] o_rd,
    output wire [2 : 0]           o_funct3,
    output wire                   o_funct7_bit,
    output wire                   o_reg_write,
    output wire                   o_mem_write,
    output wire                   o_mem_to_reg,
    output wire                   o_alu_src,
    output wire [1 : 0]           o_alu_op,
    output wire                   o_branch,
    output wire                   o_jump,
    output wire                   o_jump_register,
    output wire                   o_upper_immediate,
    output wire                   o_halt
);

    // pc, rs1v, rs2v, imm + rs1, rs2, rd + funct3 + valid/funct7 + 11 bits de control
    localparam NB_CONTROL = 11;
    localparam NB_LATCH   = 4 * NB_DATA + 3 * NB_REG + 3 + 2 + NB_CONTROL;

    Registro #(
        .NB (NB_LATCH)
    ) latch_inst (
        .clk      (clk),
        .i_reset  (i_reset || (i_enable && i_flush)),
        .i_enable (i_enable),
        .i_data   ({i_pc, i_valid, i_read_data_1, i_read_data_2, i_immediate,
                    i_rs1, i_rs2, i_rd, i_funct3, i_funct7_bit,
                    i_reg_write, i_mem_write, i_mem_to_reg, i_alu_src, i_alu_op,
                    i_branch, i_jump, i_jump_register, i_upper_immediate, i_halt}),
        .o_data   ({o_pc, o_valid, o_read_data_1, o_read_data_2, o_immediate,
                    o_rs1, o_rs2, o_rd, o_funct3, o_funct7_bit,
                    o_reg_write, o_mem_write, o_mem_to_reg, o_alu_src, o_alu_op,
                    o_branch, o_jump, o_jump_register, o_upper_immediate, o_halt})
    );

endmodule
