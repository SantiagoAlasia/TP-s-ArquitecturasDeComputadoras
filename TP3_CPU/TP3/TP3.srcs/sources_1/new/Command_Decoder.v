`timescale 1ns / 1ps

//////////////////////////////////////////////////////////////////////////////////
// Company: UNC
// Module Name: Command_Decoder
// Project Name: TP3
// Description: Lee bytes de la FIFO RX, interpreta comandos y los distribuye al
//              Program Loader y al Execution Controller.
//
//  Comandos (ASCII, PC -> FPGA):
//    'p' (0x70) + N_lo + N_hi + 4*N bytes : cargar programa (N instrucciones,
//                                           cada una en little-endian)
//    'c' (0x63)                           : modo continuo
//    's' (0x73)                           : un paso (un ciclo de clock)
//
//  Estructura interna:
//    1) Byte Fetcher (2 estados): unico que toca la FIFO RX. Entrega byte_valid.
//    2) FSM de comandos (6 estados): IDLE, DECODE, EXEC, LEN_LO, LEN_HI, DATA.
//////////////////////////////////////////////////////////////////////////////////

module Command_Decoder
#(
    parameter NB_DATA     = 8,
    parameter IMEM_DEPTH  = 256,          // Posiciones de la memoria de programa (N valido: 1 .. IMEM_DEPTH-1)
    parameter CLK_FREQ_HZ = 100_000_000,
    parameter TIMEOUT_MS  = 50            // Maximo tiempo entre bytes durante un 'p'
)
(
    input  wire                    i_clk,
    input  wire                    i_reset,

    // Interfaz con la FIFO RX
    input  wire [NB_DATA - 1 : 0]  i_rx_data,
    input  wire                    i_rx_empty,
    input  wire                    i_rx_done,                // o_done_read de la FIFO
    output wire                    o_rx_read,

    // Hacia el Execution Controller
    output wire                    o_cmd_prog,               // pulso: frenar y resetear CPU
    output wire                    o_cmd_run,                // pulso
    output wire                    o_cmd_step,               // pulso

    // Hacia el Program Loader
    output wire                    o_ld_valid,               // pulso por cada byte de programa
    output wire [NB_DATA - 1 : 0]  o_ld_byte,
    output wire                    o_prog_done,              // pulso: se entrego el ultimo byte
    
    // Hacia el Error Controller
    output wire                    o_error_unknown_cmd,       // flag: no se reconocio el comando enviado
    output wire                    o_error_bad_len,           // flag: la longitud no es valida  N = 0 o N ≥ IMEM_DEPTH
    output wire                    o_error_load_timeout             // flag: tiempo excedido
);

    // Codigos de comando
    localparam [7:0] CMD_PROG = 8'h70;   // 'p'
    localparam [7:0] CMD_RUN  = 8'h63;   // 'c'
    localparam [7:0] CMD_STEP = 8'h73;   // 's'

    // Estados de la FSM de comandos
    localparam [2:0] IDLE   = 3'd0;
    localparam [2:0] DECODE = 3'd1;
    localparam [2:0] EXEC   = 3'd2;
    localparam [2:0] LEN_LO = 3'd3;
    localparam [2:0] LEN_HI = 3'd4;
    localparam [2:0] DATA   = 3'd5;

    localparam integer TIMEOUT_CYCLES = (CLK_FREQ_HZ / 1000) * TIMEOUT_MS;

    //==========================================================================
    // BYTE FETCHER
    //==========================================================================
    localparam F_IDLE = 1'b0;
    localparam F_REQ  = 1'b1;

    reg f_state, f_state_next;

    // FSM - Reg de Estado
    always @(posedge i_clk)
    begin
        if (i_reset)
            f_state <= F_IDLE;
        else
            f_state <= f_state_next;
    end

    // Logica de siguiente estado
    always @(*)
    begin
        f_state_next = f_state;
        case (f_state)
            F_IDLE: if (!i_rx_empty) f_state_next = F_REQ;
            F_REQ:  if (i_rx_done)   f_state_next = F_IDLE;
            default:                 f_state_next = F_IDLE;
        endcase
    end

    assign o_rx_read = (f_state == F_REQ) && !i_rx_done;

    wire                    byte_valid = (f_state == F_REQ) && i_rx_done;
    wire [NB_DATA - 1 : 0]  rx_byte    = i_rx_data;

    //==========================================================================
    // 2) FSM DE COMANDOS
    //==========================================================================
    reg [2:0]  state, state_next;
    reg [7:0]  cmd, cmd_next;
    reg [7:0]  len_lo, len_lo_next;
    reg [17:0] remaining, remaining_next;   // 4 * N bytes (max 4 * 65535)

    // Salidas (combinacionales, pulsos de 1 ciclo)
    reg cmd_prog, cmd_run, cmd_step;
    reg error_unknown_cmd, error_bad_len, error_load_timeout;
    reg ld_valid, prog_done;

    // Timeout entre bytes (solo activo durante la carga de un programa)
    reg  [31:0] timer;
    wire        waiting     = (state == LEN_LO) || (state == LEN_HI) || (state == DATA);
    wire        timeout_hit = waiting && !byte_valid && (timer == TIMEOUT_CYCLES - 1);

    always @(posedge i_clk)
    begin
        if (i_reset || !waiting || byte_valid)
            timer <= 32'd0;
        else
            timer <= timer + 1'b1;
    end

     // FSM - Reg de Estado
    always @(posedge i_clk)
    begin
        if (i_reset)
        begin
            state     <= IDLE;
            cmd       <= 8'd0;
            len_lo    <= 8'd0;
            remaining <= 18'd0;
        end
        else
        begin
            state     <= state_next;
            cmd       <= cmd_next;
            len_lo    <= len_lo_next;
            remaining <= remaining_next;
        end
    end

    // Logica de siguiente estado & Logica de salida
    always @(*)
    begin
        state_next     = state;
        cmd_next       = cmd;
        len_lo_next    = len_lo;
        remaining_next = remaining;

        cmd_prog  = 1'b0;
        cmd_run   = 1'b0;
        cmd_step  = 1'b0;
        ld_valid  = 1'b0;
        prog_done = 1'b0;
        
        error_unknown_cmd  = 1'b0;
        error_bad_len      = 1'b0;
        error_load_timeout = 1'b0;

        case (state)
            IDLE:
                begin
                    if (byte_valid)
                    begin
                        cmd_next   = rx_byte;
                        state_next = DECODE;
                    end
                end

            DECODE:
                begin
                    case (cmd)
                        CMD_PROG:
                            begin
                                cmd_prog    = 1'b1;
                                state_next  = LEN_LO;
                            end
                        CMD_RUN, CMD_STEP:
                            state_next = EXEC;
                        default:
                            begin
                                error_unknown_cmd = 1'b1;       // Comando no valido
                                state_next = IDLE;
                            end
                    endcase
                end

            EXEC:
                begin
                    cmd_run    = (cmd == CMD_RUN);
                    cmd_step   = (cmd == CMD_STEP);
                    state_next = IDLE;
                end

            LEN_LO:
                begin
                    if (byte_valid)
                    begin
                        len_lo_next = rx_byte;
                        state_next  = LEN_HI;
                    end
                end

            LEN_HI:
                begin
                    if (byte_valid)
                    begin
                        if (({rx_byte, len_lo} == 16'd0) || ({rx_byte, len_lo} >= IMEM_DEPTH))
                        begin
                            error_bad_len = 1'b1;  // Longitud invalida (N=0 o N >= IMEM_DEPTH: debe quedar lugar para un HALT)
                            state_next = IDLE;     
                        end
                        else
                        begin
                            remaining_next = {rx_byte, len_lo, 2'b00};   // 4 * N
                            state_next     = DATA;
                        end
                    end
                end

            DATA:
                begin
                    if (byte_valid)
                    begin
                        ld_valid       = 1'b1;
                        remaining_next = remaining - 1'b1;
                        if (remaining == 18'd1)
                        begin
                            prog_done  = 1'b1;
                            state_next = IDLE;
                        end
                    end
                end

            default:
                state_next = IDLE;
        endcase

       // Timeout: aborta la carga y vuelve a esperar comandos
        if (timeout_hit)
        begin
            error_load_timeout = 1'b1;
            state_next  = IDLE;
        end
    end

    assign o_cmd_prog           = cmd_prog;
    assign o_cmd_run            = cmd_run;
    assign o_cmd_step           = cmd_step;
    assign o_ld_valid           = ld_valid;
    assign o_ld_byte            = rx_byte;
    assign o_error_unknown_cmd  = error_unknown_cmd; 
    assign o_error_bad_len      = error_bad_len;
    assign o_error_load_timeout = error_load_timeout;
    assign o_prog_done          = prog_done;

endmodule