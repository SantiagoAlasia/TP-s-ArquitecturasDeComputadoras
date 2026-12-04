`timescale 1ns / 1ps

//////////////////////////////////////////////////////////////////////////////////
// Company: UNC
// Module Name: IF_ID
// Project Name: TP3-RISCV
// Description: Latch IF/ID con soporte de enable, flush y hold.
//////////////////////////////////////////////////////////////////////////////////

module IF_ID
#(
    parameter NB_DATA = 32
)
(
    input  wire                   clk,
    input  wire                   i_reset,
    input  wire                   i_enable,       // Avance del pipeline (lo maneja la Debug Unit)
    input  wire                   i_flush,        // Salto tomado: descarta la instruccion
    input  wire                   i_hold,         // HALT en ID: congela el latch
    input  wire [NB_DATA - 1 : 0] i_pc,
    input  wire [NB_DATA - 1 : 0] i_instruction,

    output wire [NB_DATA - 1 : 0] o_pc,
    output wire [NB_DATA - 1 : 0] o_instruction,
    output wire                   o_valid         // 0 = burbuja
);

    localparam NB_LATCH = 2 * NB_DATA + 1;

    Registro #(
        .NB (NB_LATCH)
    ) latch_inst (
        .clk      (clk),
        .i_reset  (i_reset || (i_enable && i_flush)),
        .i_enable (i_enable && !i_hold),
        .i_data   ({i_pc, i_instruction, 1'b1}),
        .o_data   ({o_pc, o_instruction, o_valid})
    );

endmodule
