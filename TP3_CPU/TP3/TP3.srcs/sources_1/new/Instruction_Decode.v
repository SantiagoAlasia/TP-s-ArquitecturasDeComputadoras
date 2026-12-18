`timescale 1ns / 1ps

//////////////////////////////////////////////////////////////////////////////////
// Company: UNC
// Module Name: Instruction_Decode
// Project Name: TP3-RISCV
// Description: Etapa ID. Control, lectura de registros y generacion de inmediato.
//////////////////////////////////////////////////////////////////////////////////

module Instruction_Decode
(
    input  wire          clk,
    input  wire          i_reset,
    input  wire [31 : 0] i_instruction,
    input  wire          i_write_enable,      // desde WB
    input  wire [4  : 0] i_write_register,    // desde WB
    input  wire [31 : 0] i_write_data,        // desde WB
    input  wire [4  : 0] i_debug_register,

    output wire [4  : 0] o_rs1,
    output wire [4  : 0] o_rs2,
    output wire [4  : 0] o_rd,
    output wire [2  : 0] o_funct3,
    output wire          o_funct7_bit,
    output wire [31 : 0] o_read_data_1,
    output wire [31 : 0] o_read_data_2,
    output wire [31 : 0] o_immediate,
    output wire          o_reg_write,
    output wire          o_mem_write,
    output wire          o_mem_to_reg,
    output wire          o_alu_src,
    output wire [1  : 0] o_alu_op,
    output wire          o_branch,
    output wire          o_jump,
    output wire          o_jump_register,
    output wire          o_upper_immediate,
    output wire          o_halt,
    output wire [31 : 0] o_debug_data
);

    localparam FUNCT7_BIT = 30;

    assign o_rs1        = i_instruction[19 : 15];
    assign o_rs2        = i_instruction[24 : 20];
    assign o_rd         = i_instruction[11 : 7];
    assign o_funct3     = i_instruction[14 : 12];
    assign o_funct7_bit = i_instruction[FUNCT7_BIT];

    Control_Unit control_unit_inst (
        .i_opcode          (i_instruction[6 : 0]),
        .o_reg_write       (o_reg_write),
        .o_mem_write       (o_mem_write),
        .o_mem_to_reg      (o_mem_to_reg),
        .o_alu_src         (o_alu_src),
        .o_alu_op          (o_alu_op),
        .o_branch          (o_branch),
        .o_jump            (o_jump),
        .o_jump_register   (o_jump_register),
        .o_upper_immediate (o_upper_immediate),
        .o_halt            (o_halt)
    );

    Register_File register_file_inst (
        .clk               (clk),
        .i_reset           (i_reset),
        .i_write_enable    (i_write_enable),
        .i_write_register  (i_write_register),
        .i_write_data      (i_write_data),
        .i_read_register_1 (i_instruction[19 : 15]),
        .i_read_register_2 (i_instruction[24 : 20]),
        .i_debug_register  (i_debug_register),
        .o_read_data_1     (o_read_data_1),
        .o_read_data_2     (o_read_data_2),
        .o_debug_data      (o_debug_data)
    );

    Immediate_Generator immediate_generator_inst (
        .i_instruction (i_instruction),
        .o_immediate   (o_immediate)
    );

endmodule
