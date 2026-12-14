`timescale 1ns / 1ps

//////////////////////////////////////////////////////////////////////////////////
// Company: UNC
// Module Name: Memory_Access
// Project Name: TP3-RISCV
// Description: Etapa MEM. Maneja byte_enable para stores y alineacion/extension
//              para loads segun funct3.
//////////////////////////////////////////////////////////////////////////////////

module Memory_Access
#(
    parameter NB_ADDR = 8
)
(
    input  wire                   clk,
    input  wire                   i_write_enable,
    input  wire [31 : 0]          i_address,        // direccion en bytes (resultado de la ALU)
    input  wire [31 : 0]          i_store_data,
    input  wire [2  : 0]          i_funct3,
    input  wire [NB_ADDR - 1 : 0] i_debug_address,
    input  wire                   i_debug_write_enable,     // CLEAR de la Debug Unit
    input  wire [NB_ADDR - 1 : 0] i_debug_write_address,
    input  wire [31 : 0]          i_debug_write_data,

    output wire [31 : 0]          o_load_data,
    output wire [31 : 0]          o_debug_data
);

    localparam NB_BYTE        = 8;
    localparam NB_BYTE_OFFSET = 2;
    localparam [1 : 0] SIZE_BYTE = 2'b00;
    localparam [1 : 0] SIZE_HALF = 2'b01;

    wire [1 : 0]           size         = i_funct3[1 : 0];
    wire                   is_unsigned  = i_funct3[2];
    wire [1 : 0]           byte_offset  = i_address[NB_BYTE_OFFSET - 1 : 0];
    wire [NB_ADDR - 1 : 0] word_address = i_address[NB_ADDR + NB_BYTE_OFFSET - 1 : NB_BYTE_OFFSET];
    wire [31 : 0]          read_word;
    wire [31 : 0]          shifted_word = read_word >> (byte_offset * NB_BYTE);

    reg  [3  : 0]          byte_enable;
    reg  [31 : 0]          store_word;
    reg  [31 : 0]          load_data;

    // Store: se replica el dato en todos los carriles y la mascara elige cual se escribe
    always @(*)
    begin
        case (size)
            SIZE_BYTE:
                begin
                    byte_enable = 4'b0001 << byte_offset;
                    store_word  = {4{i_store_data[7 : 0]}};
                end

            SIZE_HALF:
                begin
                    byte_enable = 4'b0011 << byte_offset;
                    store_word  = {2{i_store_data[15 : 0]}};
                end

            default:
                begin
                    byte_enable = 4'b1111;
                    store_word  = i_store_data;
                end
        endcase
    end

    // Load: se baja el byte/half pedido a la parte baja y se extiende
    always @(*)
    begin
        case (size)
            SIZE_BYTE : load_data = {{24{~is_unsigned & shifted_word[7]}},  shifted_word[7  : 0]};
            SIZE_HALF : load_data = {{16{~is_unsigned & shifted_word[15]}}, shifted_word[15 : 0]};
            default   : load_data = shifted_word;
        endcase
    end

    Data_Memory #(
        .NB_DATA (32),
        .NB_ADDR (NB_ADDR)
    ) data_memory_inst (
        .clk                   (clk),
        .i_write_enable        (i_write_enable),
        .i_byte_enable         (byte_enable),
        .i_address             (word_address),
        .i_write_data          (store_word),
        .i_debug_address       (i_debug_address),
        .i_debug_write_enable  (i_debug_write_enable),
        .i_debug_write_address (i_debug_write_address),
        .i_debug_write_data    (i_debug_write_data),
        .o_read_data           (read_word),
        .o_debug_data          (o_debug_data)
    );

    assign o_load_data = load_data;

endmodule