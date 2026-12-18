`timescale 1ns / 1ps

//////////////////////////////////////////////////////////////////////////////////
// Company: UNC
// Module Name: Hazard_Detection_Unit
// Project Name: TP3-RISCV
// Description: Detecta riesgos load-use entre EX e ID y genera senal de stall.
//////////////////////////////////////////////////////////////////////////////////

module Hazard_Detection_Unit
(
    input  wire [4 : 0] i_id_rs1,
    input  wire [4 : 0] i_id_rs2,
    input  wire         i_id_uses_rs1,
    input  wire         i_id_uses_rs2,
    input  wire [4 : 0] i_id_ex_rd,
    input  wire         i_id_ex_mem_to_reg,

    output wire         o_stall
);

    wire match_rs1 = i_id_uses_rs1 && (i_id_ex_rd == i_id_rs1);
    wire match_rs2 = i_id_uses_rs2 && (i_id_ex_rd == i_id_rs2);

    assign o_stall = i_id_ex_mem_to_reg && (i_id_ex_rd != 5'd0) && (match_rs1 || match_rs2);

endmodule
