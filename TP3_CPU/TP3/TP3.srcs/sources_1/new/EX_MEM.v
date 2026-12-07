`timescale 1ns / 1ps

//////////////////////////////////////////////////////////////////////////////////
// Company: UNC
// Module Name: EX_MEM
// Project Name: TP3-RISCV
// Description: Latch EX/MEM.
//////////////////////////////////////////////////////////////////////////////////

module EX_MEM
#(
    parameter NB_DATA = 32,
    parameter NB_REG  = 5
)
(
    input  wire                   clk,
    input  wire                   i_reset,
    input  wire                   i_enable,
    input  wire [NB_DATA - 1 : 0] i_pc,
    input  wire                   i_valid,
    input  wire [NB_DATA - 1 : 0] i_result,
    input  wire [NB_DATA - 1 : 0] i_store_data,
    input  wire [NB_REG  - 1 : 0] i_rd,
    input  wire [2 : 0]           i_funct3,
    input  wire                   i_reg_write,
    input  wire                   i_mem_write,
    input  wire                   i_mem_to_reg,
    input  wire                   i_halt,

    output wire [NB_DATA - 1 : 0] o_pc,
    output wire                   o_valid,
    output wire [NB_DATA - 1 : 0] o_result,
    output wire [NB_DATA - 1 : 0] o_store_data,
    output wire [NB_REG  - 1 : 0] o_rd,
    output wire [2 : 0]           o_funct3,
    output wire                   o_reg_write,
    output wire                   o_mem_write,
    output wire                   o_mem_to_reg,
    output wire                   o_halt
);

    // pc, resultado, dato a guardar + rd + funct3 + valid + 4 bits de control
    localparam NB_CONTROL = 4;
    localparam NB_LATCH   = 3 * NB_DATA + NB_REG + 3 + 1 + NB_CONTROL;

    Registro #(
        .NB (NB_LATCH)
    ) latch_inst (
        .clk      (clk),
        .i_reset  (i_reset),
        .i_enable (i_enable),
        .i_data   ({i_pc, i_valid, i_result, i_store_data, i_rd, i_funct3,
                    i_reg_write, i_mem_write, i_mem_to_reg, i_halt}),
        .o_data   ({o_pc, o_valid, o_result, o_store_data, o_rd, o_funct3,
                    o_reg_write, o_mem_write, o_mem_to_reg, o_halt})
    );

endmodule
