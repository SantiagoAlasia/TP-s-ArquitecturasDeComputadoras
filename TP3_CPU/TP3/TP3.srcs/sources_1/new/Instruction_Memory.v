`timescale 1ns / 1ps

//////////////////////////////////////////////////////////////////////////////////
// Company: UNC
// Module Name: Instruction_Memory
// Project Name: TP3-RISCV
// Description: Memoria de programa con lectura combinacional y escritura sincrona.
//              Inicializada con HALT (ecall).
//////////////////////////////////////////////////////////////////////////////////

module Instruction_Memory
#(
    parameter NB_DATA = 32,
    parameter NB_ADDR = 8       // 2^8 = 256 instrucciones
)
(
    input  wire                   clk,
    input  wire                   i_write_enable,
    input  wire [NB_ADDR - 1 : 0] i_write_address,
    input  wire [NB_DATA - 1 : 0] i_write_data,
    input  wire [NB_ADDR - 1 : 0] i_read_address,

    output wire [NB_DATA - 1 : 0] o_instruction
);

    localparam N_WORDS = 1 << NB_ADDR;
    localparam [NB_DATA - 1 : 0] HALT = 32'h00000073;   // ecall

    reg [NB_DATA - 1 : 0] mem [0 : N_WORDS - 1];
    integer               i;

    initial
    begin
        for (i = 0; i < N_WORDS; i = i + 1)
            mem[i] = HALT;
    end

    always @(posedge clk)
    begin
        if (i_write_enable)
            mem[i_write_address] <= i_write_data;
    end

    assign o_instruction = mem[i_read_address];

endmodule
