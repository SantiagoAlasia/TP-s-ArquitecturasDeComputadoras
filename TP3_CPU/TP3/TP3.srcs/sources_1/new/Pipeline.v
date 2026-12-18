`timescale 1ns / 1ps

//////////////////////////////////////////////////////////////////////////////////
// Company: UNC
// Module Name: Pipeline
// Project Name: TP3-RISCV
// Description: Procesador RISC-V (RV32I) segmentado en 5 etapas (IF-ID-EX-MEM-WB)
//              con forwarding y deteccion de riesgos load-use.
//////////////////////////////////////////////////////////////////////////////////

module Pipeline
#(
    parameter NB_IMEM_ADDR = 8,
    parameter NB_DMEM_ADDR = 8
)
(
    input  wire                        i_clk,
    input  wire                        i_reset,
    input  wire                        i_enable,                 // Avance del pipeline (Debug Unit)
    input  wire                        i_imem_write_enable,      // Carga de programa por UART
    input  wire [NB_IMEM_ADDR - 1 : 0] i_imem_write_address,
    input  wire [31 : 0]               i_imem_write_data,
    input  wire [4  : 0]               i_debug_register,         // Lectura de registros (Debug Unit)
    input  wire [NB_DMEM_ADDR - 1 : 0] i_debug_memory_address,   // Lectura de memoria de datos (Debug Unit)
    input  wire                        i_debug_memory_write_enable,   // Escritura de memoria de datos (CLEAR, Debug Unit)
    input  wire [NB_DMEM_ADDR - 1 : 0] i_debug_memory_write_address,
    input  wire [31 : 0]               i_debug_memory_write_data,

    output wire [31 : 0]               o_debug_register_data,
    output wire [31 : 0]               o_debug_memory_data,
    output wire [31 : 0]               o_pc,                     // PC de busqueda
    output wire [NB_DMEM_ADDR : 0]     o_mem_used_words,         // 0 = sin stores; palabra mas alta escrita + 1
    output wire [64 : 0]               o_latch_if_id,            // {valid, instruccion, pc}
    output wire [133 : 0]              o_latch_id_ex,            // {valid, rd, inmediato, rs2v, rs1v, pc}
    output wire [101 : 0]              o_latch_ex_mem,           // {valid, rd, dato_store, resultado, pc}
    output wire [101 : 0]              o_latch_mem_wb,           // {valid, rd, dato_load, resultado, pc}
    output wire                        o_halt                    // HALT llego a WB: pipeline vacio
);
    wire [31 : 0] if_pc;
    wire [31 : 0] if_instruction;

    wire [31 : 0] if_id_pc;
    wire [31 : 0] if_id_instruction;
    wire          if_id_valid;

    wire [4  : 0] id_rs1;
    wire [4  : 0] id_rs2;
    wire [4  : 0] id_rd;
    wire [2  : 0] id_funct3;
    wire          id_funct7_bit;
    wire [31 : 0] id_read_data_1;
    wire [31 : 0] id_read_data_2;
    wire [31 : 0] id_immediate;
    wire          id_reg_write;
    wire          id_mem_write;
    wire          id_mem_to_reg;
    wire          id_alu_src;
    wire [1  : 0] id_alu_op;
    wire          id_branch;
    wire          id_jump;
    wire          id_jump_register;
    wire          id_upper_immediate;
    wire          id_halt;

    wire [31 : 0] id_ex_pc;
    wire          id_ex_valid;
    wire [31 : 0] id_ex_read_data_1;
    wire [31 : 0] id_ex_read_data_2;
    wire [31 : 0] id_ex_immediate;
    wire [4  : 0] id_ex_rs1;
    wire [4  : 0] id_ex_rs2;
    wire [4  : 0] id_ex_rd;
    wire [2  : 0] id_ex_funct3;
    wire          id_ex_funct7_bit;
    wire          id_ex_reg_write;
    wire          id_ex_mem_write;
    wire          id_ex_mem_to_reg;
    wire          id_ex_alu_src;
    wire [1  : 0] id_ex_alu_op;
    wire          id_ex_branch;
    wire          id_ex_jump;
    wire          id_ex_jump_register;
    wire          id_ex_upper_immediate;
    wire          id_ex_halt;

    wire [31 : 0] ex_result;
    wire [31 : 0] ex_store_data;
    wire          ex_branch_taken;
    wire [31 : 0] ex_branch_target;
    wire [1  : 0] forward_a;
    wire [1  : 0] forward_b;
    wire          hazard_stall;

    wire [31 : 0] ex_mem_pc;
    wire          ex_mem_valid;
    wire [31 : 0] ex_mem_result;
    wire [31 : 0] ex_mem_store_data;
    wire [4  : 0] ex_mem_rd;
    wire [2  : 0] ex_mem_funct3;
    wire          ex_mem_reg_write;
    wire          ex_mem_mem_write;
    wire          ex_mem_mem_to_reg;
    wire          ex_mem_halt;

    wire [31 : 0] mem_load_data;

    wire [31 : 0] mem_wb_pc;
    wire          mem_wb_valid;
    wire [31 : 0] mem_wb_result;
    wire [31 : 0] mem_wb_load_data;
    wire [4  : 0] mem_wb_rd;
    wire          mem_wb_reg_write;
    wire          mem_wb_mem_to_reg;
    wire          mem_wb_halt;

    // WB: dato a escribir en el banco de registros
    wire [31 : 0] wb_data = mem_wb_mem_to_reg ? mem_wb_load_data : mem_wb_result;

    // Registro fuente usado en ID (evita stalls innecesarios en I-type, lui, jal, ecall/ebreak)
    wire id_uses_rs1 = (id_alu_op == 2'b10) || (id_alu_op == 2'b11) ||
                       id_mem_to_reg || id_mem_write || id_branch || id_jump_register;
    wire id_uses_rs2 = (id_alu_op == 2'b10) || id_mem_write || id_branch;
    wire hold_if_id  = id_halt || hazard_stall;

    assign o_halt = mem_wb_halt;

    Hazard_Detection_Unit hazard_detection_inst (
        .i_id_rs1           (id_rs1),
        .i_id_rs2           (id_rs2),
        .i_id_uses_rs1      (id_uses_rs1),
        .i_id_uses_rs2      (id_uses_rs2),
        .i_id_ex_rd         (id_ex_rd),
        .i_id_ex_mem_to_reg (id_ex_mem_to_reg),
        .o_stall            (hazard_stall)
    );

    Forwarding_Unit forwarding_unit_inst (
        .i_id_ex_rs1        (id_ex_rs1),
        .i_id_ex_rs2        (id_ex_rs2),
        .i_ex_mem_rd        (ex_mem_rd),
        .i_ex_mem_reg_write (ex_mem_reg_write),
        .i_mem_wb_rd        (mem_wb_rd),
        .i_mem_wb_reg_write (mem_wb_reg_write),
        .o_forward_a        (forward_a),
        .o_forward_b        (forward_b)
    );

    Instruction_Fetch #(
        .NB_ADDR (NB_IMEM_ADDR)
    ) instruction_fetch_inst (
        .clk                  (i_clk),
        .i_reset              (i_reset),
        .i_enable             (i_enable),
        .i_hold               (hold_if_id),
        .i_branch_taken       (ex_branch_taken),
        .i_branch_target      (ex_branch_target),
        .i_imem_write_enable  (i_imem_write_enable),
        .i_imem_write_address (i_imem_write_address),
        .i_imem_write_data    (i_imem_write_data),
        .o_pc                 (if_pc),
        .o_instruction        (if_instruction)
    );

    IF_ID if_id_inst (
        .clk           (i_clk),
        .i_reset       (i_reset),
        .i_enable      (i_enable),
        .i_flush       (ex_branch_taken),
        .i_hold        (hold_if_id),
        .i_pc          (if_pc),
        .i_instruction (if_instruction),
        .o_pc          (if_id_pc),
        .o_instruction (if_id_instruction),
        .o_valid       (if_id_valid)
    );

    Instruction_Decode instruction_decode_inst (
        .clk               (i_clk),
        .i_reset           (i_reset),
        .i_instruction     (if_id_instruction),
        .i_write_enable    (i_enable && mem_wb_reg_write),
        .i_write_register  (mem_wb_rd),
        .i_write_data      (wb_data),
        .i_debug_register  (i_debug_register),
        .o_rs1             (id_rs1),
        .o_rs2             (id_rs2),
        .o_rd              (id_rd),
        .o_funct3          (id_funct3),
        .o_funct7_bit      (id_funct7_bit),
        .o_read_data_1     (id_read_data_1),
        .o_read_data_2     (id_read_data_2),
        .o_immediate       (id_immediate),
        .o_reg_write       (id_reg_write),
        .o_mem_write       (id_mem_write),
        .o_mem_to_reg      (id_mem_to_reg),
        .o_alu_src         (id_alu_src),
        .o_alu_op          (id_alu_op),
        .o_branch          (id_branch),
        .o_jump            (id_jump),
        .o_jump_register   (id_jump_register),
        .o_upper_immediate (id_upper_immediate),
        .o_halt            (id_halt),
        .o_debug_data      (o_debug_register_data)
    );

    ID_EX id_ex_inst (
        .clk               (i_clk),
        .i_reset           (i_reset),
        .i_enable          (i_enable),
        .i_flush           (ex_branch_taken || hazard_stall),
        .i_pc              (if_id_pc),
        .i_valid           (if_id_valid),
        .i_read_data_1     (id_read_data_1),
        .i_read_data_2     (id_read_data_2),
        .i_immediate       (id_immediate),
        .i_rs1             (id_rs1),
        .i_rs2             (id_rs2),
        .i_rd              (id_rd),
        .i_funct3          (id_funct3),
        .i_funct7_bit      (id_funct7_bit),
        .i_reg_write       (id_reg_write),
        .i_mem_write       (id_mem_write),
        .i_mem_to_reg      (id_mem_to_reg),
        .i_alu_src         (id_alu_src),
        .i_alu_op          (id_alu_op),
        .i_branch          (id_branch),
        .i_jump            (id_jump),
        .i_jump_register   (id_jump_register),
        .i_upper_immediate (id_upper_immediate),
        .i_halt            (id_halt),
        .o_pc              (id_ex_pc),
        .o_valid           (id_ex_valid),
        .o_read_data_1     (id_ex_read_data_1),
        .o_read_data_2     (id_ex_read_data_2),
        .o_immediate       (id_ex_immediate),
        .o_rs1             (id_ex_rs1),
        .o_rs2             (id_ex_rs2),
        .o_rd              (id_ex_rd),
        .o_funct3          (id_ex_funct3),
        .o_funct7_bit      (id_ex_funct7_bit),
        .o_reg_write       (id_ex_reg_write),
        .o_mem_write       (id_ex_mem_write),
        .o_mem_to_reg      (id_ex_mem_to_reg),
        .o_alu_src         (id_ex_alu_src),
        .o_alu_op          (id_ex_alu_op),
        .o_branch          (id_ex_branch),
        .o_jump            (id_ex_jump),
        .o_jump_register   (id_ex_jump_register),
        .o_upper_immediate (id_ex_upper_immediate),
        .o_halt            (id_ex_halt)
    );

    Execute execute_inst (
        .i_pc              (id_ex_pc),
        .i_read_data_1     (id_ex_read_data_1),
        .i_read_data_2     (id_ex_read_data_2),
        .i_immediate       (id_ex_immediate),
        .i_funct3          (id_ex_funct3),
        .i_funct7_bit      (id_ex_funct7_bit),
        .i_alu_src         (id_ex_alu_src),
        .i_alu_op          (id_ex_alu_op),
        .i_branch          (id_ex_branch),
        .i_jump            (id_ex_jump),
        .i_jump_register   (id_ex_jump_register),
        .i_upper_immediate (id_ex_upper_immediate),
        .i_forward_a       (forward_a),
        .i_forward_b       (forward_b),
        .i_ex_mem_result   (ex_mem_result),
        .i_wb_data         (wb_data),
        .o_result          (ex_result),
        .o_store_data      (ex_store_data),
        .o_branch_taken    (ex_branch_taken),
        .o_branch_target   (ex_branch_target)
    );

    EX_MEM ex_mem_inst (
        .clk          (i_clk),
        .i_reset      (i_reset),
        .i_enable     (i_enable),
        .i_pc         (id_ex_pc),
        .i_valid      (id_ex_valid),
        .i_result     (ex_result),
        .i_store_data (ex_store_data),
        .i_rd         (id_ex_rd),
        .i_funct3     (id_ex_funct3),
        .i_reg_write  (id_ex_reg_write),
        .i_mem_write  (id_ex_mem_write),
        .i_mem_to_reg (id_ex_mem_to_reg),
        .i_halt       (id_ex_halt),
        .o_pc         (ex_mem_pc),
        .o_valid      (ex_mem_valid),
        .o_result     (ex_mem_result),
        .o_store_data (ex_mem_store_data),
        .o_rd         (ex_mem_rd),
        .o_funct3     (ex_mem_funct3),
        .o_reg_write  (ex_mem_reg_write),
        .o_mem_write  (ex_mem_mem_write),
        .o_mem_to_reg (ex_mem_mem_to_reg),
        .o_halt       (ex_mem_halt)
    );

    Memory_Access #(
        .NB_ADDR (NB_DMEM_ADDR)
    ) memory_access_inst (
        .clk             (i_clk),
        .i_write_enable  (i_enable && ex_mem_mem_write),
        .i_address       (ex_mem_result),
        .i_store_data    (ex_mem_store_data),
        .i_funct3        (ex_mem_funct3),
        .i_debug_address (i_debug_memory_address),
        .i_debug_write_enable  (i_debug_memory_write_enable),
        .i_debug_write_address (i_debug_memory_write_address),
        .i_debug_write_data    (i_debug_memory_write_data),
        .o_load_data     (mem_load_data),
        .o_debug_data    (o_debug_memory_data)
    );

    MEM_WB mem_wb_inst (
        .clk          (i_clk),
        .i_reset      (i_reset),
        .i_enable     (i_enable),
        .i_pc         (ex_mem_pc),
        .i_valid      (ex_mem_valid),
        .i_result     (ex_mem_result),
        .i_load_data  (mem_load_data),
        .i_rd         (ex_mem_rd),
        .i_reg_write  (ex_mem_reg_write),
        .i_mem_to_reg (ex_mem_mem_to_reg),
        .i_halt       (ex_mem_halt),
        .o_pc         (mem_wb_pc),
        .o_valid      (mem_wb_valid),
        .o_result     (mem_wb_result),
        .o_load_data  (mem_wb_load_data),
        .o_rd         (mem_wb_rd),
        .o_reg_write  (mem_wb_reg_write),
        .o_mem_to_reg (mem_wb_mem_to_reg),
        .o_halt       (mem_wb_halt)
    );

    //------------------------------------------------------------------
    // Debug Unit: PC, buses de latches y memoria usada
    //------------------------------------------------------------------
    // Cada bus lleva el pc en los bits bajos y valid en el bit mas alto.
    // El orden de los campos debe coincidir con la tabla LATCHES de la TUI.
    assign o_pc            = if_pc;
    assign o_latch_if_id   = {if_id_valid,  if_id_instruction,                                        if_id_pc};
    assign o_latch_id_ex   = {id_ex_valid,  id_ex_rd, id_ex_immediate, id_ex_read_data_2, id_ex_read_data_1, id_ex_pc};
    assign o_latch_ex_mem  = {ex_mem_valid, ex_mem_rd, ex_mem_store_data, ex_mem_result,              ex_mem_pc};
    assign o_latch_mem_wb  = {mem_wb_valid, mem_wb_rd, mem_wb_load_data,  mem_wb_result,              mem_wb_pc};

    // Memoria usada (high-water mark): solo cuentan los stores del CPU, no las
    // escrituras de debug (el CLEAR de la Debug Unit). Se reinicia con i_reset.
    wire                    store_fire  = i_enable && ex_mem_mem_write;    // misma condicion que la escritura en Memory_Access
    wire [NB_DMEM_ADDR : 0] store_words = {1'b0, ex_mem_result[NB_DMEM_ADDR + 1 : 2]} + 1'b1;
    reg  [NB_DMEM_ADDR : 0] mem_used_words;

    always @(posedge i_clk)
    begin
        if (i_reset)
            mem_used_words <= {(NB_DMEM_ADDR + 1){1'b0}};
        else if (store_fire && store_words > mem_used_words)
            mem_used_words <= store_words;
    end

    assign o_mem_used_words = mem_used_words;

endmodule