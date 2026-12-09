`timescale 1ns / 1ps
///////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////
// Company: UNC
// Module Name: SoC_Top
// Project Name: TP3
// Description: Modulo mas alto del sistema: une la Debug Unit con el Pipeline. Ademas, agrega el Clock Wizard.
//
//  PASO 1 (integracion): solo se conecta lo que el Pipeline ya expone.
//
//   Debug Unit                         Pipeline
//   o_cpu_en ........................ i_enable
//   o_cpu_rst ....................... i_reset
//   o_imem_we / addr / data ......... i_imem_write_enable / address / data
//   o_rf_addr ....................... i_debug_register
//   i_rf_data ....................... o_debug_register_data
//   o_dm_rd_addr .................... i_debug_memory_address
//   i_dm_rd_data .................... o_debug_memory_data
//   i_halt_seen ..................... o_halt
//
//  Todavia NO conectado (se agrega en el paso 2; mientras tanto va en cero):
//   - i_cpu_pc, i_mem_used_words y los 4 buses de latches  -> secciones C, I, D, E, W, M
//   - o_dm_we / o_dm_wr_addr / o_dm_wr_data (CLEAR de la memoria de datos): el
//     Pipeline no tiene puerto de escritura de debug en la memoria de datos.
//
//  Sobre el HALT: o_halt sube cuando HALT llega a WB, o sea que el pipeline ya esta
//  vacio (las instrucciones anteriores ya escribieron sus registros) y se mantiene
//  en alto. Por eso DRAIN = 1: el Controller solo deja un ciclo habilitado mas.
///////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////

module SoC_Top
#(
    // UART
    parameter CLK_FREQ_HZ  = 50_000_000,
    parameter BAUD_RATE    = 115_200,
    parameter TIMEOUT_MS   = 50,
    parameter N_DIR        = 16,
    
    // Memorias
    parameter NB_IMEM_ADDR = 8,
    parameter NB_DMEM_ADDR = 8,
    
    // Debug Unit
    parameter DRAIN        = 1,                     // o_halt llega con HALT en WB (pipeline vacio)
    parameter READ_LATENCY = 0,                     // Lectura de registros y memoria: combinacional
    parameter NB_ERROR     = 6,
    
    // Anchos de los buses de latches de la Debug Unit
    parameter W_IF_ID      = 64,
    parameter W_ID_EX      = 133,
    parameter W_EX_MEM     = 101,
    parameter W_MEM_WB     = 101
    
)
(
    input  wire                     i_clk,           // Reloj de 100 MHz de la Basys 3 (Pin W5)
    input  wire                     i_reset,         // Botón central como reset
    input  wire                     i_clear,         // Boton Derecho: apaga los LEDs de error
    input  wire                     i_rx,            // Entrada de Datos serial
    
    output wire                     o_tx,            // Salida de Datos serial
    output wire [NB_ERROR - 1 : 0]  o_leds           // Un LED por error
    
);
    // Clocking Wizard
    wire clk;

    // Debug Unit <-> Pipeline
    wire                        cpu_en;
    wire                        cpu_rst;
    wire                        imem_we;
    wire [NB_IMEM_ADDR - 1 : 0] imem_addr;
    wire [31 : 0]               imem_data;
    wire [4 : 0]                rf_addr;
    wire [31 : 0]               rf_data;
    wire [NB_DMEM_ADDR - 1 : 0] dm_rd_addr;
    wire [31 : 0]               dm_rd_data;
    wire                        halt;

    // Instancia del Clocking Wizard
    clk_wiz_0 generador_reloj (
        .clk_out1 (clk),     
        .reset    (i_reset),
        .clk_in1  (i_clk)
    );

    // Instancia de la Debug Unit
    Debug_Unit_Top #(
        .CLK_FREQ_HZ   (CLK_FREQ_HZ),
        .BAUD_RATE     (BAUD_RATE),
        .N_DIR         (N_DIR),
        .IMEM_DEPTH    (1 << NB_IMEM_ADDR),
        .DMEM_DEPTH    (1 << NB_DMEM_ADDR),
        .TIMEOUT_MS    (TIMEOUT_MS),
        .DRAIN         (DRAIN),
        .READ_LATENCY  (READ_LATENCY),
        .W_IF_ID       (W_IF_ID),
        .W_ID_EX       (W_ID_EX),
        .W_EX_MEM      (W_EX_MEM),
        .W_MEM_WB      (W_MEM_WB),
        .NB_ERROR      (NB_ERROR)
    ) debug_unit_inst (
        .i_clk             (clk),            // Salida del Clocking Wizard
        .i_reset           (i_reset),
        .i_rx              (i_rx),
        .o_tx              (o_tx),

        // Control del CPU
        .o_cpu_en          (cpu_en),
        .o_cpu_rst         (cpu_rst),
        .i_halt_seen       (halt),
        .o_dbg_busy        (),

        // Escritura de la memoria de programa
        .o_imem_we         (imem_we),
        .o_imem_addr       (imem_addr),
        .o_imem_data       (imem_data),

        // Escritura de la memoria de datos (CLEAR): sin conectar todavia (paso 2)
        .o_dm_we           (),
        .o_dm_wr_addr      (),
        .o_dm_wr_data      (),

        // Lectura de debug
        .o_rf_addr         (rf_addr),
        .i_rf_data         (rf_data),
        .o_dm_rd_addr      (dm_rd_addr),
        .i_dm_rd_data      (dm_rd_data),

        // Estado del CPU: sin conectar todavia (paso 2)
        .i_cpu_pc          (32'd0),
        .i_mem_used_words  ({(NB_DMEM_ADDR + 1){1'b0}}),
        .i_latch_if_id     ({W_IF_ID{1'b0}}),
        .i_latch_id_ex     ({W_ID_EX{1'b0}}),
        .i_latch_ex_mem    ({W_EX_MEM{1'b0}}),
        .i_latch_mem_wb    ({W_MEM_WB{1'b0}}),

        // Errores
        .i_clear           (i_clear),
        .o_leds            (o_leds)
    );

    // Instancia del Pipeline
    Pipeline #(
        .NB_IMEM_ADDR (NB_IMEM_ADDR),
        .NB_DMEM_ADDR (NB_DMEM_ADDR)
    ) pipeline_inst (
        .clk                    (clk),          // Salida del Clocking Wizard
        .i_reset                (cpu_rst),
        .i_enable               (cpu_en),
        .i_imem_write_enable    (imem_we),
        .i_imem_write_address   (imem_addr),
        .i_imem_write_data      (imem_data),
        .i_debug_register       (rf_addr),
        .i_debug_memory_address (dm_rd_addr),
        .o_debug_register_data  (rf_data),
        .o_debug_memory_data    (dm_rd_data),
        .o_halt                 (halt)
    );

endmodule

