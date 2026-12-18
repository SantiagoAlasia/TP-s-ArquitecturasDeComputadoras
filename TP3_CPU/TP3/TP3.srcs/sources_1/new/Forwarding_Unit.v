`timescale 1ns / 1ps

//////////////////////////////////////////////////////////////////////////////////
// Company: UNC
// Module Name: Forwarding_Unit
// Project Name: TP3-RISCV
// Description: Unidad de forwarding (cortocircuito) EX/MEM y MEM/WB hacia EX.
//////////////////////////////////////////////////////////////////////////////////

module Forwarding_Unit
(
    input  wire [4 : 0] i_id_ex_rs1,
    input  wire [4 : 0] i_id_ex_rs2,
    input  wire [4 : 0] i_ex_mem_rd,
    input  wire         i_ex_mem_reg_write,
    input  wire [4 : 0] i_mem_wb_rd,
    input  wire         i_mem_wb_reg_write,

    output reg  [1 : 0] o_forward_a,
    output reg  [1 : 0] o_forward_b
);

    localparam [1 : 0] FWD_NONE   = 2'b00;
    localparam [1 : 0] FWD_MEM_WB = 2'b01;
    localparam [1 : 0] FWD_EX_MEM = 2'b10;

    always @(*)
    begin
        if (i_ex_mem_reg_write && (i_ex_mem_rd != 5'd0) && (i_ex_mem_rd == i_id_ex_rs1))
            o_forward_a = FWD_EX_MEM;
        else if (i_mem_wb_reg_write && (i_mem_wb_rd != 5'd0) && (i_mem_wb_rd == i_id_ex_rs1))
            o_forward_a = FWD_MEM_WB;
        else
            o_forward_a = FWD_NONE;

        if (i_ex_mem_reg_write && (i_ex_mem_rd != 5'd0) && (i_ex_mem_rd == i_id_ex_rs2))
            o_forward_b = FWD_EX_MEM;
        else if (i_mem_wb_reg_write && (i_mem_wb_rd != 5'd0) && (i_mem_wb_rd == i_id_ex_rs2))
            o_forward_b = FWD_MEM_WB;
        else
            o_forward_b = FWD_NONE;
    end

endmodule
