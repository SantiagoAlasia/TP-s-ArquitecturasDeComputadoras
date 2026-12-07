`timescale 1ns / 1ps

//////////////////////////////////////////////////////////////////////////////////
// Company: UNC
// Module Name: Data_Memory
// Project Name: TP3-RISCV
// Description: Memoria de datos con habilitacion por byte y puerto de lectura
//              para la Debug Unit.
//////////////////////////////////////////////////////////////////////////////////

module Data_Memory
#(
    parameter NB_DATA = 32,
    parameter NB_ADDR = 8       // 2^8 = 256 palabras
)
(
    input  wire                       clk,
    input  wire                       i_write_enable,
    input  wire [NB_DATA / 8 - 1 : 0] i_byte_enable,    // un bit por byte de la palabra
    input  wire [NB_ADDR - 1 : 0]     i_address,
    input  wire [NB_DATA - 1 : 0]     i_write_data,
    input  wire [NB_ADDR - 1 : 0]     i_debug_address,

    output wire [NB_DATA - 1 : 0]     o_read_data,
    output wire [NB_DATA - 1 : 0]     o_debug_data
);

    localparam NB_BYTE = 8;
    localparam N_BYTES = NB_DATA / NB_BYTE;
    localparam N_WORDS = 1 << NB_ADDR;

    reg [NB_DATA - 1 : 0] mem [0 : N_WORDS - 1];
    integer               i;

    initial
    begin
        for (i = 0; i < N_WORDS; i = i + 1)
            mem[i] = {NB_DATA{1'b0}};
    end

    always @(posedge clk)
    begin
        if (i_write_enable)
        begin
            for (i = 0; i < N_BYTES; i = i + 1)
                if (i_byte_enable[i])
                    mem[i_address][i * NB_BYTE +: NB_BYTE] <= i_write_data[i * NB_BYTE +: NB_BYTE];
        end
    end

    assign o_read_data  = mem[i_address];
    assign o_debug_data = mem[i_debug_address];

endmodule
