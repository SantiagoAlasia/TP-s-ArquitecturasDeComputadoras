`timescale 1ns / 1ps

//////////////////////////////////////////////////////////////////////////////////
// Company: UNC
// Module Name: Register_File
// Project Name: TP3-RISCV
// Description: Banco de 32 registros de 32 bits (x0 = 0). Escritura en posedge
//              y lectura combinacional con bypass WB -> ID.
//////////////////////////////////////////////////////////////////////////////////

module Register_File
#(
    parameter NB_DATA = 32,
    parameter NB_REG  = 5
)
(
    input  wire                   clk,
    input  wire                   i_reset,
    input  wire                   i_write_enable,
    input  wire [NB_REG  - 1 : 0] i_write_register,
    input  wire [NB_DATA - 1 : 0] i_write_data,
    input  wire [NB_REG  - 1 : 0] i_read_register_1,
    input  wire [NB_REG  - 1 : 0] i_read_register_2,
    input  wire [NB_REG  - 1 : 0] i_debug_register,    // Puerto de lectura para la Debug Unit

    output wire [NB_DATA - 1 : 0] o_read_data_1,
    output wire [NB_DATA - 1 : 0] o_read_data_2,
    output wire [NB_DATA - 1 : 0] o_debug_data
);

    localparam N_REGISTERS = 1 << NB_REG;
    localparam [NB_REG - 1 : 0] ZERO = {NB_REG{1'b0}};

    reg [NB_DATA - 1 : 0] registers [0 : N_REGISTERS - 1];
    integer               i;

    wire write = i_write_enable && (i_write_register != ZERO);

    always @(posedge clk)
    begin
        if (i_reset)
        begin
            for (i = 0; i < N_REGISTERS; i = i + 1)
                registers[i] <= {NB_DATA{1'b0}};
        end
        else if (write)
            registers[i_write_register] <= i_write_data;
    end

    function [NB_DATA - 1 : 0] read_register;
        input [NB_REG - 1 : 0] register;
        begin
            if (register == ZERO)
                read_register = {NB_DATA{1'b0}};
            else if (write && (register == i_write_register))
                read_register = i_write_data;
            else
                read_register = registers[register];
        end
    endfunction

    assign o_read_data_1 = read_register(i_read_register_1);
    assign o_read_data_2 = read_register(i_read_register_2);
    assign o_debug_data  = registers[i_debug_register];

endmodule
