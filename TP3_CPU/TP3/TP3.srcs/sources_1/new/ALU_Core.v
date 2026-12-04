`timescale 1ns / 1ps

//////////////////////////////////////////////////////////////////////////////////
// Company: UNC
// Module Name: ALU_Core
// Project Name: TP3-RISCV
// Description: ALU de 32 bits para RV32I. Opcode = {funct7[5], funct3}.
//////////////////////////////////////////////////////////////////////////////////

module ALU_Core
#(
    parameter NB_DATA = 32,
    parameter NB_OP   = 4
)
(
    output wire [NB_DATA - 1 : 0] o_result,

    input  wire [NB_DATA - 1 : 0] i_data_a, // dato A
    input  wire [NB_DATA - 1 : 0] i_data_b, // dato B
    input  wire [NB_OP   - 1 : 0] i_opcode  // Operacion
);

    localparam [NB_OP - 1 : 0] ADD  = 4'b0000;
    localparam [NB_OP - 1 : 0] SUB  = 4'b1000;
    localparam [NB_OP - 1 : 0] SLL  = 4'b0001;
    localparam [NB_OP - 1 : 0] SLT  = 4'b0010;
    localparam [NB_OP - 1 : 0] SLTU = 4'b0011;
    localparam [NB_OP - 1 : 0] XOR  = 4'b0100;
    localparam [NB_OP - 1 : 0] SRL  = 4'b0101;
    localparam [NB_OP - 1 : 0] SRA  = 4'b1101;
    localparam [NB_OP - 1 : 0] OR   = 4'b0110;
    localparam [NB_OP - 1 : 0] AND  = 4'b0111;

    // RISC-V solo usa los 5 bits bajos de B como cantidad de desplazamiento
    localparam NB_SHAMT = $clog2(NB_DATA);

    wire [NB_SHAMT - 1 : 0] shamt = i_data_b[NB_SHAMT - 1 : 0];

    reg [NB_DATA - 1 : 0] res;

    always @(*)
    begin
        case (i_opcode)
            ADD  : res = i_data_a + i_data_b;
            SUB  : res = i_data_a - i_data_b;
            SLL  : res = i_data_a << shamt;
            SLT  : res = {{(NB_DATA - 1){1'b0}}, $signed(i_data_a) < $signed(i_data_b)};
            SLTU : res = {{(NB_DATA - 1){1'b0}}, i_data_a < i_data_b};
            XOR  : res = i_data_a ^ i_data_b;
            SRL  : res = i_data_a >> shamt;
            SRA  : res = $signed(i_data_a) >>> shamt;
            OR   : res = i_data_a | i_data_b;
            AND  : res = i_data_a & i_data_b;
            default : res = {NB_DATA{1'b0}};
        endcase
    end

    assign o_result = res;

endmodule
