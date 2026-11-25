`timescale 1ns / 1ps

//////////////////////////////////////////////////////////////////////////////////
// Company: UNC
// Module Name: Uart_Top
// Project Name: TP3
// Description: Nucleo UART: BaudGenerator + UartRx + FIFO RX + FIFO TX + uart_tx.
//              Hacia afuera expone los pines (i_rx, o_tx) y, del lado de la
//              Debug Unit, las dos FIFOs como interfaces de bytes.
//              Implementacion de una pequeña FSM para mantener el vaciado de la 
//              FIFO TX.
//////////////////////////////////////////////////////////////////////////////////

module Uart_Top
#(
    parameter CLK_FREQ_HZ  = 100_000_000,
    parameter BAUD_RATE    = 115_200,        
    parameter OVERSAMPLING = 16,            
    parameter NB_DATA      = 8,                  // Tamaño en bits para los mensajes
    parameter NS_TICKS     = 16,                 // Ticks para el stop
    parameter N_DIR        = 16                  // Tamaño de las Fifos
)
(
    // Entradas
    input  wire                   i_clk,            // Señal de clock          
    input  wire                   i_reset,          // Señal de reset
    input  wire                   i_rx,             // Entrada de datos serial
    input  wire [NB_DATA - 1 : 0] i_data_tx,        // Entrada de datos para transmitir
    input  wire                   i_write_fifo_tx,  // Señal para la escritura del bus de datos en la fifo tx   
    input  wire                   i_read_fifo_rx,   // Señal para leer la fifo rx
    
    // Salidas
    output wire                   o_read_done,      // Señalizacion de lectura lista
    output wire                   o_fifo_rx_empty,  // Señalizacion de fifo rx vacia
    output wire                   o_tx,             // Salida de datos serial
    output wire [NB_DATA - 1 : 0] o_data_rx,        // Salida de datos recibidos
    output wire                   o_fifo_tx_full,   // Señalizacion de fifo tx llena
    output wire                   o_write_done      // Señalizacion de escritura lista  
);
    // Estados de la FSM interna
    localparam [1:0] IDLE = 2'd0;     // IDLE: espera dato en la FIFO y transmisor libre.
    localparam [1:0] REQ  = 2'd1;     // REQ : mantiene i_read hasta done_read; con done_read arranca el envio.
    localparam [1:0] WAIT = 2'd2;     // WAIT: espera a que uart_tx pase a ocupado (evita una segunda lectura).
    
    reg [1:0] t_state, t_state_next;
    
    wire                   tick;
    
    // FIFO + UART-RX
    wire [NB_DATA - 1 : 0] data_rx;
    wire                   rx_done;
    wire                   write_fifo_rx;
    wire                   done_write_fifo_rx;
    reg                    rx_pending;
    wire                   read_fifo_rx;
    wire                   empty_fifo_rx;
    wire                   done_read_fifo_rx;
    wire [NB_DATA - 1 : 0] data_fifo_rx;
    
    // FIFO + UART-TX
    wire [NB_DATA - 1 : 0] data_fifo_tx;
    wire                   empty_fifo_tx;
    wire                   done_read_fifo_tx;
    wire                   done_write_fifo_tx;
    wire                   read_fifo_tx;
    wire                   tx_start;
    wire                   tx_busy;
    wire                   tx_done;
    wire [NB_DATA - 1 : 0] data_tx;
    wire                   write_fifo_tx;    
    wire                   full_fifo_tx;

    // Baud Rate Generator
    BaudGenerator #(
        .CLK_FREQ_HZ  (CLK_FREQ_HZ),
        .BAUD_RATE    (BAUD_RATE),
        .OVERSAMPLING (OVERSAMPLING)
    ) baud_generator_inst (
        .i_clk   (i_clk),
        .i_reset (i_reset),
        .o_tick  (tick)
    );
    
    // UART RX
    UartRx #(
        .NB_DATA (NB_DATA),
        .NS_TICK (NS_TICKS),
        .N_TICKS (OVERSAMPLING)
    ) uart_rx_inst (
        .i_clk     (i_clk),
        .i_reset   (i_reset),
        .i_tick    (tick),
        .i_rx      (i_rx),
        .o_rx_done (rx_done),
        .o_data    (data_rx)
    );
    
    // El pulso rx_done se retiene hasta que la FIFO acepta la escritura.
    // data_rx se mantiene estable hasta el proximo byte (>= 1 bit despues).
    always @(posedge i_clk)
    begin
        if (i_reset)
            rx_pending <= 1'b0;
        else if (rx_done)
            rx_pending <= 1'b1;
        else if (done_write_fifo_rx)
            rx_pending <= 1'b0;
    end
    
    // Fifo de Rx
    fifo #(
        .NB_DATA (NB_DATA),
        .N_DIR   (N_DIR)
    ) fifo_rx_inst (
        .i_clk        (i_clk),
        .i_reset      (i_reset),
        .i_read       (read_fifo_rx),
        .i_write      (write_fifo_rx),
        .i_data       (data_rx),
        .o_data       (data_fifo_rx),
        .o_empty      (empty_fifo_rx),
        .o_full       (),
        .o_done_write (done_write_fifo_rx),
        .o_done_read  (done_read_fifo_rx)
    );
    
    // Fifo de Tx
    fifo #(
        .NB_DATA (NB_DATA),
        .N_DIR   (N_DIR)
    ) fifo_tx_inst (
        .i_clk        (i_clk),
        .i_reset      (i_reset),
        .i_read       (read_fifo_tx),
        .i_write      (write_fifo_tx),
        .i_data       (data_fifo_tx),
        .o_data       (data_tx),
        .o_empty      (empty_fifo_tx),
        .o_full       (full_fifo_tx),
        .o_done_write (done_write_fifo_tx),
        .o_done_read  (done_read_fifo_tx)
    );

    // FSM - Reg de Estado
    always @(posedge i_clk)
    begin
        if (i_reset)
            t_state <= IDLE;
        else
            t_state <= t_state_next;
    end

    // Logica de siguiente estado
    always @(*)
    begin
        t_state_next = t_state;
        case (t_state)
            IDLE: if (!empty_fifo_tx && !tx_busy) t_state_next = REQ;
            REQ:  if (done_read_fifo_tx)          t_state_next = WAIT;
            WAIT: if (tx_busy)                    t_state_next = IDLE;
            default:                              t_state_next = IDLE;
        endcase
    end

    // UART TX
    uart_tx #(
        .ND_BIT         (NB_DATA),
        .TICKS_POR_BIT  (OVERSAMPLING),
        .NS_TICK        (NS_TICKS)
    ) uart_tx_inst (
        .i_clk      (i_clk),
        .i_reset    (i_reset),
        .i_tick     (tick),
        .i_tx_start (tx_start),
        .o_tx_done  (),
        .o_busy     (tx_busy),
        .i_data     (data_tx),
        .o_tx       (o_tx)
    );
   
    assign write_fifo_rx   = rx_pending && !done_write_fifo_rx;
    
    assign data_fifo_tx       = i_data_tx;
    assign read_fifo_rx       = i_read_fifo_rx;
    assign write_fifo_tx      = i_write_fifo_tx;
    assign o_data_rx       = data_fifo_rx;
    assign o_read_done     = done_read_fifo_rx;
    assign o_fifo_rx_empty = empty_fifo_rx;
    assign o_fifo_tx_full  = full_fifo_tx;
    assign o_write_done    = done_write_fifo_tx;
    
    // FSM - Logica de salida
    assign read_fifo_tx = (t_state == REQ) && !done_read_fifo_tx;
    assign tx_start     = (t_state == REQ) && done_read_fifo_tx;
    
endmodule