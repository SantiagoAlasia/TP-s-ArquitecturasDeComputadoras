`timescale 1ns / 1ps
///////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////
// Company: UNC
// Module Name: Debug Unit 
// Project Name: TP3
// Description: Modulo mas alto de la Debug Unit. 
//              Hacia afuera solo hay dos cosas: los pines de la UART (i_rx, o_tx) y el
//              contrato con el CPU (ver 08-contrato-cpu.md):
//                  - o_cpu_en / o_cpu_rst : clock enable y reset del pipeline (el clock no se toca).
//                  - i_halt_seen          : HALT en ID. Tras HALT el CPU congela el PC.
//                  - o_imem_*             : escritura de la memoria de programa.
//                  - o_dm_we/addr/data    : escritura de la memoria de datos (CLEAR).
//                  - o_rf_addr / i_rf_data, o_dm_rd_addr / i_dm_rd_data : lecturas de debug.
//                  - i_latch_*            : buses planos; cada uno con su pc en los bits bajos.
//                  - i_mem_used_words     : 0 si no hubo stores; hwm + 1 en caso contrario.
///////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////

module Debug_Unit_Top
#(
    // UART
    parameter CLK_FREQ_HZ   = 100_000_000,
    parameter BAUD_RATE     = 115_200,
    parameter OVERSAMPLING  = 16,
    parameter NS_TICKS      = 16,
    parameter N_DIR         = 16,                   // Tamano de las FIFOs (potencia de 2)

    // Memorias y programa
    parameter IMEM_DEPTH    = 256,
    parameter DMEM_DEPTH    = 256,
    parameter HALT_WORD     = 32'h00100073,         // ebreak

    // Debug
    parameter TIMEOUT_MS    = 50,                   // Maximo entre bytes durante un 'p'
    parameter DRAIN         = 4,                    // Ciclos para sacar HALT del pipeline (ID..WB)
    parameter RESET_CYCLES  = 2,
    parameter W_IF_ID       = 64,                   // Anchos de los latches (bits)
    parameter W_ID_EX       = 133,
    parameter W_EX_MEM      = 101,
    parameter W_MEM_WB      = 101,
    parameter READ_LATENCY  = 1,                    // Latencia de lectura de rf/dmem

    parameter IMEM_AW       = $clog2(IMEM_DEPTH),   // No sobrescribir
    parameter DMEM_AW       = $clog2(DMEM_DEPTH),   // No sobrescribir
    
    parameter NB_ERROR = 6                         // Num. de errores considerados
)
(
    input  wire                     i_clk,
    input  wire                     i_reset,

    // Pines de la UART
    input  wire                     i_rx,
    output wire                     o_tx,

    // Control del CPU
    output wire                     o_cpu_en,
    output wire                     o_cpu_rst,
    input  wire                     i_halt_seen,
    output wire                     o_dbg_busy,

    // Escritura de la memoria de programa
    output wire                     o_imem_we,
    output wire [IMEM_AW - 1 : 0]   o_imem_addr,
    output wire [31:0]              o_imem_data,

    // Escritura de la memoria de datos (CLEAR)
    output wire                     o_dm_we,
    output wire [DMEM_AW - 1 : 0]   o_dm_wr_addr,
    output wire [31:0]              o_dm_wr_data,

    // Lectura de debug
    output wire [4:0]               o_rf_addr,
    input  wire [31:0]              i_rf_data,
    output wire [DMEM_AW - 1 : 0]   o_dm_rd_addr,
    input  wire [31:0]              i_dm_rd_data,

    // Estado del CPU
    input  wire [31:0]              i_cpu_pc,
    input  wire [DMEM_AW : 0]       i_mem_used_words,
    input  wire [W_IF_ID  - 1 : 0]  i_latch_if_id,
    input  wire [W_ID_EX  - 1 : 0]  i_latch_id_ex,
    input  wire [W_EX_MEM - 1 : 0]  i_latch_ex_mem,
    input  wire [W_MEM_WB - 1 : 0]  i_latch_mem_wb,
     
    // LED's
    input  wire                     i_clear,             // Boton para limpiar los leds de error              
    output wire [NB_ERROR - 1 : 0]  o_leds
);

    // UART <-> Decoder / Serializer
    wire [7:0] rx_data;
    wire       rx_empty, rx_done, rx_read;
    wire       tx_write, tx_full, tx_done_write;
    wire [7:0] tx_data;

    // Decoder -> Loader / Controller
    wire       cmd_prog, cmd_run, cmd_step;
    wire       ld_valid, prog_done;
    wire [7:0] ld_byte;

    // Loader -> Controller
    wire       prog_loaded;

    // Controller <-> Serializer
    wire       dump_req, dump_done;
    wire [2:0] flags;
    
    // Loader / Controller -> Error Controller
    wire       error_unknown_cmd;
    wire       error_bad_len;
    wire       error_load_timeout;
    wire       error_no_program;
    wire       error_loader_busy;
    wire       error_program_in_dump;
    
    // Error Controller -> Serializer
    wire [5:0] error_flags;

    Uart_Top #(
        .CLK_FREQ_HZ  (CLK_FREQ_HZ),
        .BAUD_RATE    (BAUD_RATE),
        .OVERSAMPLING (OVERSAMPLING),
        .NS_TICKS     (NS_TICKS),
        .N_DIR        (N_DIR)
    ) uart_top_inst (
        .i_clk                (i_clk),
        .i_reset              (i_reset),
        .i_rx                 (i_rx),
        .o_tx                 (o_tx),
        .i_read_fifo_rx       (rx_read),
        .o_data_rx            (rx_data),
        .o_fifo_rx_empty      (rx_empty),
        .o_read_done          (rx_done),
        .i_write_fifo_tx      (tx_write),
        .i_data_tx            (tx_data),
        .o_fifo_tx_full       (tx_full),
        .o_write_done         (tx_done_write)
    );

    Command_Decoder #(
        .NB_DATA     (8),
        .IMEM_DEPTH  (IMEM_DEPTH),
        .CLK_FREQ_HZ (CLK_FREQ_HZ),
        .TIMEOUT_MS  (TIMEOUT_MS)
    ) command_decoder_inst (
        .i_clk                (i_clk),
        .i_reset              (i_reset),
        .i_rx_data            (rx_data),
        .i_rx_empty           (rx_empty),
        .i_rx_done            (rx_done),
        .o_rx_read            (rx_read),
        .o_cmd_prog           (cmd_prog),
        .o_cmd_run            (cmd_run),
        .o_cmd_step           (cmd_step),
        .o_error_unknown_cmd  (error_unknown_cmd),   
        .o_error_bad_len      (error_bad_len),        
        .o_error_load_timeout (error_load_timeout),
        .o_ld_valid           (ld_valid),
        .o_ld_byte            (ld_byte),
        .o_prog_done          (prog_done)
    );

    Program_Loader #(
        .IMEM_DEPTH (IMEM_DEPTH),
        .DMEM_DEPTH (DMEM_DEPTH),
        .HALT_WORD  (HALT_WORD)
    ) program_loader_inst (
        .i_clk         (i_clk),
        .i_reset       (i_reset),
        .i_cmd_prog    (cmd_prog),
        .i_ld_valid    (ld_valid),
        .i_ld_byte     (ld_byte),
        .i_prog_done   (prog_done),
        .o_imem_we     (o_imem_we),
        .o_imem_addr   (o_imem_addr),
        .o_imem_data   (o_imem_data),
        .o_dm_we       (o_dm_we),
        .o_dm_addr     (o_dm_wr_addr),
        .o_dm_data     (o_dm_wr_data),
        .o_busy        (o_dbg_busy),
        .o_prog_loaded (prog_loaded)
    );

    Execution_Controller #(
        .DRAIN        (DRAIN),
        .RESET_CYCLES (RESET_CYCLES)
    ) execution_controller_inst (
        .i_clk                (i_clk),
        .i_reset              (i_reset),
        .i_cmd_prog           (cmd_prog),
        .i_cmd_run            (cmd_run),
        .i_cmd_step           (cmd_step),
        .i_ld_busy            (o_dbg_busy),
        .i_prog_loaded        (prog_loaded),
        .i_halt_seen          (i_halt_seen),
        .i_dump_done          (dump_done),
        .o_cpu_en             (o_cpu_en),
        .o_cpu_rst            (o_cpu_rst),
        .o_dump_req           (dump_req),
        .o_flags              (flags),
        .o_error_no_program   (error_no_program),
        .o_error_loader_busy  (error_loader_busy),    
        .o_error_prog_in_dump (error_program_in_dump)
    );

    Serializer #(
        .W_IF_ID       (W_IF_ID),
        .W_ID_EX       (W_ID_EX),
        .W_EX_MEM      (W_EX_MEM),
        .W_MEM_WB      (W_MEM_WB),
        .DMEM_AW       (DMEM_AW),
        .READ_LATENCY  (READ_LATENCY)
    ) serializer_inst (
        .i_clk            (i_clk),
        .i_reset          (i_reset),
        .i_dump_req       (dump_req),
        .i_flags          (flags),
        .i_error_flags    (error_flags),
        .i_cpu_pc         (i_cpu_pc),
        .i_mem_used_words (i_mem_used_words),
        .i_latch_if_id    (i_latch_if_id),
        .i_latch_id_ex    (i_latch_id_ex),
        .i_latch_ex_mem   (i_latch_ex_mem),
        .i_latch_mem_wb   (i_latch_mem_wb),
        .o_rf_addr        (o_rf_addr),
        .i_rf_data        (i_rf_data),
        .o_dm_addr        (o_dm_rd_addr),
        .i_dm_data        (i_dm_rd_data),
        .i_tx_full        (tx_full),
        .i_tx_done_write  (tx_done_write),
        .o_tx_write       (tx_write),
        .o_tx_data        (tx_data),
        .o_dump_done      (dump_done)
    );
    
    Error_Controller #(
        .NB_ERROR  (NB_ERROR)
    ) error_controller_inst(
        .i_clk                   (i_clk),
        .i_reset                 (i_reset),
        .i_clear                 (i_clear),
        .i_dump_req              (dump_req),
        .i_error_unknown_cmd     (error_unknown_cmd),
        .i_error_bad_len         (error_bad_len),
        .i_error_load_timeout    (error_load_timeout),
        .i_error_no_program      (error_no_program),
        .i_error_loader_busy     (error_loader_busy),
        .i_error_program_in_dump (error_program_in_dump),
        .o_error_flags           (error_flags),
        .o_leds                  (o_leds)
    );

endmodule