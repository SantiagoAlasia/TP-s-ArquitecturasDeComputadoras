`timescale 1ns / 1ps
///////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////
// Company: UNC
// Module Name: SoC_Top
// Project Name: TP3
// Description: Modulo mas alto del sistema: une la Debug Unit con el Pipeline. Ademas, agrega el Clock Wizard.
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
    parameter W_IF_ID      = 65,
    parameter W_ID_EX      = 134,
    parameter W_EX_MEM     = 102,
    parameter W_MEM_WB     = 102
    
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
    wire locked;                 // 1 cuando la salida del Clocking Wizard esta estable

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
    wire                        dm_wr_en;
    wire [NB_DMEM_ADDR - 1 : 0] dm_wr_addr;
    wire [31 : 0]               dm_wr_data;
    wire [31 : 0]               cpu_pc;
    wire [NB_DMEM_ADDR : 0]     mem_used_words;
    wire [W_IF_ID  - 1 : 0]     latch_if_id;
    wire [W_ID_EX  - 1 : 0]     latch_id_ex;
    wire [W_EX_MEM - 1 : 0]     latch_ex_mem;
    wire [W_MEM_WB - 1 : 0]     latch_mem_wb;

    // Instancia del Clocking Wizard
    clk_wiz_0 generador_reloj (
        .clk_out1 (clk),     
        .reset    (i_reset),
        .clk_in1  (i_clk),
        .locked   (locked)
    );

    // Reset del sistema: activo mientras se aprieta el boton o el reloj no esta estable
    // (locked = 0). Se sincroniza a clk porque el boton es asincronico, y arranca en 1
    // para que el sistema inicie en reset.
    (* ASYNC_REG = "TRUE" *) reg [1:0] reset_sync = 2'b11;
    
    always @(posedge clk)
        reset_sync <= {reset_sync[0], i_reset | ~locked};
    
    wire reset_sys = reset_sync[1];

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
        .i_reset           (reset_sys),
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

        // Escritura de la memoria de datos (CLEAR)
        .o_dm_we           (dm_wr_en),
        .o_dm_wr_addr      (dm_wr_addr),
        .o_dm_wr_data      (dm_wr_data),

        // Lectura de debug
        .o_rf_addr         (rf_addr),
        .i_rf_data         (rf_data),
        .o_dm_rd_addr      (dm_rd_addr),
        .i_dm_rd_data      (dm_rd_data),

        // Estado del CPU
        .i_cpu_pc          (cpu_pc),
        .i_mem_used_words  (mem_used_words),
        .i_latch_if_id     (latch_if_id),
        .i_latch_id_ex     (latch_id_ex),
        .i_latch_ex_mem    (latch_ex_mem),
        .i_latch_mem_wb    (latch_mem_wb),

        // Errores
        .i_clear           (i_clear),
        .o_leds            (o_leds)
    );

    // Instancia del Pipeline
    Pipeline #(
        .NB_IMEM_ADDR (NB_IMEM_ADDR),
        .NB_DMEM_ADDR (NB_DMEM_ADDR)
    ) pipeline_inst (
        .i_clk                        (clk),          // Salida del Clocking Wizard
        .i_reset                      (cpu_rst),
        .i_enable                     (cpu_en),
        .i_imem_write_enable          (imem_we),
        .i_imem_write_address         (imem_addr),
        .i_imem_write_data            (imem_data),
        .i_debug_register             (rf_addr),
        .i_debug_memory_address       (dm_rd_addr),
        .i_debug_memory_write_enable  (dm_wr_en),
        .i_debug_memory_write_address (dm_wr_addr),
        .i_debug_memory_write_data    (dm_wr_data),
        .o_debug_register_data        (rf_data),
        .o_debug_memory_data          (dm_rd_data),
        .o_pc                         (cpu_pc),
        .o_mem_used_words             (mem_used_words),
        .o_latch_if_id                (latch_if_id),
        .o_latch_id_ex                (latch_id_ex),
        .o_latch_ex_mem               (latch_ex_mem),
        .o_latch_mem_wb               (latch_mem_wb),
        .o_halt                       (halt)
    );

endmodule