`timescale 1ns / 1ps

//////////////////////////////////////////////////////////////////////////////////
// Company: UNC
// Module Name: Execute
// Project Name: TP3-RISCV
// Description: Etapa EX. Ejecuta la ALU y resuelve saltos (beq, bne, jal, jalr).
//////////////////////////////////////////////////////////////////////////////////

module Execute
(
    input  wire [31 : 0] i_pc,
    input  wire [31 : 0] i_read_data_1,
    input  wire [31 : 0] i_read_data_2,
    input  wire [31 : 0] i_immediate,
    input  wire [2  : 0] i_funct3,
    input  wire          i_funct7_bit,
    input  wire          i_alu_src,
    input  wire [1  : 0] i_alu_op,
    input  wire          i_branch,
    input  wire          i_jump,
    input  wire          i_jump_register,
    input  wire          i_upper_immediate,
    input  wire [1  : 0] i_forward_a,
    input  wire [1  : 0] i_forward_b,
    input  wire [31 : 0] i_ex_mem_result,
    input  wire [31 : 0] i_wb_data,

    output wire [31 : 0] o_result,
    output wire [31 : 0] o_store_data,
    output wire          o_branch_taken,
    output wire [31 : 0] o_branch_target
);

    localparam INSTRUCTION_BYTES = 4;
    localparam FUNCT3_NOT_EQUAL  = 0;   // funct3[0]: 0 = beq, 1 = bne
    localparam [1 : 0] FWD_MEM_WB = 2'b01;
    localparam [1 : 0] FWD_EX_MEM = 2'b10;

    reg  [31 : 0] forwarded_rs1;
    reg  [31 : 0] forwarded_rs2;

    always @(*)
    begin
        case (i_forward_a)
            FWD_EX_MEM: forwarded_rs1 = i_ex_mem_result;
            FWD_MEM_WB: forwarded_rs1 = i_wb_data;
            default:    forwarded_rs1 = i_read_data_1;
        endcase

        case (i_forward_b)
            FWD_EX_MEM: forwarded_rs2 = i_ex_mem_result;
            FWD_MEM_WB: forwarded_rs2 = i_wb_data;
            default:    forwarded_rs2 = i_read_data_2;
        endcase
    end

    wire [31 : 0] data_a = i_upper_immediate ? 32'd0 : forwarded_rs1;
    wire [31 : 0] data_b = i_alu_src ? i_immediate : forwarded_rs2;
    wire [3  : 0] alu_opcode;
    wire [31 : 0] alu_result;

    wire is_link          = i_jump || i_jump_register;
    wire branch_condition = (forwarded_rs1 == forwarded_rs2) ^ i_funct3[FUNCT3_NOT_EQUAL];

    assign o_branch_taken  = (i_branch && branch_condition) || is_link;
    assign o_branch_target = i_jump_register ? {alu_result[31 : 1], 1'b0} : i_pc + i_immediate;
    assign o_result        = is_link ? i_pc + INSTRUCTION_BYTES : alu_result;
    assign o_store_data    = forwarded_rs2;

    ALU_Control alu_control_inst (
        .i_alu_op     (i_alu_op),
        .i_funct3     (i_funct3),
        .i_funct7_bit (i_funct7_bit),
        .o_opcode     (alu_opcode)
    );

    ALU_Core #(
        .NB_DATA (32),
        .NB_OP   (4)
    ) alu_core_inst (
        .o_result (alu_result),
        .i_data_a (data_a),
        .i_data_b (data_b),
        .i_opcode (alu_opcode)
    );

endmodule
