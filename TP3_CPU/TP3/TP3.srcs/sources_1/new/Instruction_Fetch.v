`timescale 1ns / 1ps

//////////////////////////////////////////////////////////////////////////////////
// Company: UNC
// Module Name: Instruction_Fetch
// Project Name: TP3-RISCV
// Description: Etapa IF. PC + 4, salto desde EX o hold si hay HALT en ID.
//////////////////////////////////////////////////////////////////////////////////

module Instruction_Fetch
#(
    parameter NB_ADDR = 8
)
(
    input  wire                   clk,
    input  wire                   i_reset,
    input  wire                   i_enable,
    input  wire                   i_hold,                 // HALT en ID
    input  wire                   i_branch_taken,
    input  wire [31 : 0]          i_branch_target,
    input  wire                   i_imem_write_enable,    // Carga de programa (Debug Unit)
    input  wire [NB_ADDR - 1 : 0] i_imem_write_address,
    input  wire [31 : 0]          i_imem_write_data,

    output wire [31 : 0]          o_pc,
    output wire [31 : 0]          o_instruction
);

    localparam INSTRUCTION_BYTES = 4;
    localparam NB_BYTE_OFFSET    = 2;

    wire [31 : 0] next_pc = i_branch_taken ? i_branch_target : o_pc + INSTRUCTION_BYTES;

    Registro #(
        .NB (32)
    ) pc_inst (
        .clk      (clk),
        .i_reset  (i_reset),
        .i_enable (i_enable && (i_branch_taken || !i_hold)),
        .i_data   (next_pc),
        .o_data   (o_pc)
    );

    Instruction_Memory #(
        .NB_DATA (32),
        .NB_ADDR (NB_ADDR)
    ) instruction_memory_inst (
        .clk             (clk),
        .i_write_enable  (i_imem_write_enable),
        .i_write_address (i_imem_write_address),
        .i_write_data    (i_imem_write_data),
        .i_read_address  (o_pc[NB_ADDR + NB_BYTE_OFFSET - 1 : NB_BYTE_OFFSET]),
        .o_instruction   (o_instruction)
    );

endmodule
