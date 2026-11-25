`timescale 1ns / 1ps

//////////////////////////////////////////////////////////////////////////////////
// Company: UNC
// Module Name: Execution_Controller
// Project Name: TP3
// Description: Decide cuando avanza el CPU y cuando se saca un snapshot. Es el
//              unico bloque que maneja cpu_en y cpu_rst. El clock nunca se toca:
//              el paso a paso se hace con clock enable.
//
//  FSM (6 estados):
//      RESET -> IDLE -> (STEP | RUN) -> DUMP -> WAIT 
//
//  - Todo termina en un snapshot. Mientras se envia (DUMP y WAIT) cpu_en = 0.
//  - Drenaje: al detectar HALT (en ID) se dejan correr DRAIN ciclos habilitados
//    para que el pipeline termine de vaciarse. halt_lat guarda el HALT aunque el
//    CPU levante halt_seen un solo ciclo.
//  - Un c/s que no puede ejecutarse (CPU en HALT, sin programa cargado o Loader
//    ocupado) igual genera un DUMP, sin habilitar el CPU.
//  - prog_ok = i_prog_loaded && !i_ld_busy: no se ejecuta nada antes del primer
//    programa ni despues de una carga rechazada o abortada.
//  - i_cmd_prog siempre es valido: si llega durante STEP/DUMP/WAIT se recuerda
//    en prog_pending y se atiende al volver a IDLE.
//  - Requisito sobre el CPU: tras HALT congela el PC y no ejecuta nada posterior.
//////////////////////////////////////////////////////////////////////////////////

module Execution_Controller
#(
    parameter DRAIN        = 4,    // Ciclos habilitados para sacar HALT del pipeline (ID..WB)
    parameter RESET_CYCLES = 2
)
(
    input  wire        i_clk,
    input  wire        i_reset,

    // Desde el Command Decoder
    input  wire        i_cmd_prog,
    input  wire        i_cmd_run,
    input  wire        i_cmd_step,

    // Estado del sistema
    input  wire        i_ld_busy,               // Program Loader ocupado
    input  wire        i_prog_loaded,           // Hay un programa completo cargado
    input  wire        i_halt_seen,             // El CPU tiene HALT en ID
    input  wire        i_dump_done,             // El Serializer termino

    // Hacia el CPU y el Serializer
    output wire        o_cpu_en,
    output wire        o_cpu_rst,
    output wire        o_dump_req,
    output wire [2:0]  o_flags,                 // {pipe_empty, halted, running}
    
    // Hacia el Error Controller
    output wire        o_error_no_program,      // pulso: se quiere correr el pipeline sin tener cargado un programa
    output wire        o_error_loader_busy,     // pulso: se quiere correr el pipeline pero el loader esta ocupado
    output wire        o_error_prog_in_dump     // pulso: se quiere cargar un nuevo programa pero hay uno corriendo
);

    localparam [2:0] RESET = 3'd0;
    localparam [2:0] IDLE  = 3'd1;
    localparam [2:0] STEP  = 3'd2;
    localparam [2:0] RUN   = 3'd3;
    localparam [2:0] DUMP  = 3'd4;
    localparam [2:0] WAIT  = 3'd5;

    reg [2:0] state, state_next;
    reg [3:0] rst_cnt;
    reg [7:0] drain_cnt;
    reg       halt_lat;
    reg       dirty;          // El CPU fue habilitado al menos una vez desde el reset
    reg       prog_pending;
    reg       cpu_en_r;
 
    reg       error_no_program, error_loader_busy, error_prog_in_dump;
    wire halting  = i_halt_seen | halt_lat;
    wire halted   = (drain_cnt == DRAIN);
    
    wire drain_inc = cpu_en_r && halting && (drain_cnt < DRAIN);


    // FSM - Reg de Estado - Logica de siguiente estado 
    always @(*)
    begin
        state_next = state;

        error_no_program   = 1'b0;
        error_loader_busy  = 1'b0;
        error_prog_in_dump = 1'b0;

        case (state)
            RESET:
                begin
                    if (!i_cmd_prog && rst_cnt == RESET_CYCLES - 1)
                        state_next = IDLE;
                end

            IDLE:
                begin
                    if (i_cmd_prog || prog_pending)
                        state_next = RESET;
                    else if (i_cmd_step)
                        begin 
                            if (i_prog_loaded)
                                begin
                                    if (!i_ld_busy)
                                    begin
                                        if (!halted)
                                            state_next = STEP;
                                        else
                                            state_next = DUMP;
                                    end
                                    else
                                        begin
                                            error_loader_busy = 1'b1; 
                                            state_next = DUMP;
                                        end
                                end
                            else    
                                begin
                                    error_no_program = 1'b1;
                                    state_next = DUMP;
                                end
                        end     
                    else if (i_cmd_run)
                        begin 
                            if (i_prog_loaded)
                                begin
                                    if (!i_ld_busy)
                                    begin
                                        if (!halted)
                                            state_next = RUN;
                                        else
                                            state_next = DUMP;
                                    end
                                    else
                                        begin
                                            error_loader_busy = 1'b1; 
                                            state_next = DUMP;
                                        end
                                end
                            else    
                                begin
                                    error_no_program = 1'b1;
                                    state_next = DUMP;
                                end
                        end
                end

            STEP:
                begin
                    if(i_cmd_prog)
                        error_prog_in_dump = 1'b1;
                    state_next = DUMP;
                end

            RUN:
                begin
                    if (i_cmd_prog)
                        state_next = RESET;
                    else if (halting && drain_cnt == DRAIN - 1)
                        state_next = DUMP;          // Ultimo ciclo habilitado del drenaje
                end

            DUMP:
                begin 
                    if(i_cmd_prog)
                        error_prog_in_dump = 1'b1;
                    state_next = WAIT;
                end

            WAIT:
                begin
                    if(i_cmd_prog)
                        error_prog_in_dump = 1'b1;
                        
                    if (i_dump_done)
                        state_next = IDLE;
                end

            default:
                state_next = RESET;
        endcase
    end

    // Logica de salida
    always @(posedge i_clk)
    begin
        if (i_reset)
        begin
            state        <= RESET;
            rst_cnt      <= 4'd0;
            drain_cnt    <= 8'd0;
            halt_lat     <= 1'b0;
            dirty        <= 1'b0;
            prog_pending <= 1'b0;
            cpu_en_r     <= 1'b0;
        end
        else
        begin
            state    <= state_next;
            // cpu_en sale de un flop (maneja el CE de todo el pipeline)
            cpu_en_r <= (state_next == RUN) || (state_next == STEP);

            if (state == RESET)
            begin
                rst_cnt      <= i_cmd_prog ? 4'd0 : rst_cnt + 1'b1;
                drain_cnt    <= 8'd0;
                halt_lat     <= 1'b0;
                dirty        <= 1'b0;
                prog_pending <= 1'b0;
            end
            else
            begin
                rst_cnt <= 4'd0;
                if (i_halt_seen)
                    halt_lat <= 1'b1;
                if (drain_inc)
                    drain_cnt <= drain_cnt + 1'b1;
                if (cpu_en_r)
                    dirty <= 1'b1;
                if (i_cmd_prog && (state == STEP || state == DUMP || state == WAIT))
                    prog_pending <= 1'b1;
            end
        end
    end

    assign o_cpu_en             = cpu_en_r;
    assign o_cpu_rst            = (state == RESET);
    assign o_dump_req           = (state == DUMP);
    assign o_flags              = {(!dirty || halted),                      // pipe_empty
                                  halted,                                   // halted
                                  (state == RUN) || (state == STEP)};       // running
    assign o_error_no_program   = error_no_program;
    assign o_error_loader_busy  = error_loader_busy;
    assign o_error_prog_in_dump = error_prog_in_dump;

endmodule
