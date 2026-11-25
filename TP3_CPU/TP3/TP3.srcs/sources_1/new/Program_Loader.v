`timescale 1ns / 1ps

//////////////////////////////////////////////////////////////////////////////////
// Company: UNC
// Module Name: Program_Loader
// Project Name: TP3
// Description: Convierte el flujo de bytes del Command Decoder en el contenido
//              de las memorias y deja el sistema limpio antes de ejecutar.
//
//  Dos FSM independientes que se disparan con el mismo pulso i_cmd_prog:
//
//   FSM A (memoria de programa):
//      - IDLE,
//      - COLLECT: arma la palabra de 32 bits (little-endian) con un registro de
//                 desplazamiento: word <= {byte, word[31:8]}.
//      - WRITE:   escribe la palabra en imem y avanza la direccion.
//      - FILL:    rellena con HALT_WORD el resto de la memoria de programa.
//
//   FSM B (memoria de datos):
//      - D_IDLE,
//      - D_CLEAR: escribe ceros en toda la memoria de datos.
//
//  i_cmd_prog desde cualquier estado reinicia ambas FSM (salida de emergencia).
//  Requisito: el Decoder acepta N <= IMEM_DEPTH-1, asi siempre queda lugar para
//  al menos un HALT.
//
//  Bit "programa cargado" (o_prog_loaded):
//      - Se pone en 1 cuando termina el FILL (programa completo y el resto de la
//        memoria de programa relleno con HALT).
//      - Se pone en 0 con i_cmd_prog (empieza una carga) y con el reset.
//      El Execution Controller lo usa para no ejecutar antes del primer programa
//      ni despues de una carga rechazada o abortada.
//////////////////////////////////////////////////////////////////////////////////

module Program_Loader
#(
    parameter IMEM_DEPTH = 256,
    parameter DMEM_DEPTH = 256,
    parameter HALT_WORD  = 32'h00100073,          // ebreak
    parameter IMEM_AW    = $clog2(IMEM_DEPTH),    // No sobrescribir
    parameter DMEM_AW    = $clog2(DMEM_DEPTH)     // No sobrescribir
)
(
    input  wire                    i_clk,
    input  wire                    i_reset,

    // Desde el Command Decoder
    input  wire                    i_cmd_prog,
    input  wire                    i_ld_valid,
    input  wire [7:0]              i_ld_byte,
    input  wire                    i_prog_done,

    // Puerto de escritura de la memoria de programa
    output wire                    o_imem_we,
    output wire [IMEM_AW - 1 : 0]  o_imem_addr,
    output wire [31:0]             o_imem_data,

    // Puerto de escritura de la memoria de datos (desde la Debug Unit)
    output wire                    o_dm_we,
    output wire [DMEM_AW - 1 : 0]  o_dm_addr,
    output wire [31:0]             o_dm_data,

    output wire                    o_busy,

    // Hay un programa completo cargado en la memoria de programa
    output wire                    o_prog_loaded
);

    //==========================================================================
    // FSM A: carga de la memoria de programa
    //==========================================================================
    localparam [1:0] A_IDLE    = 2'd0;
    localparam [1:0] A_COLLECT = 2'd1;
    localparam [1:0] A_WRITE   = 2'd2;
    localparam [1:0] A_FILL    = 2'd3;

    reg [1:0]             a_state, a_state_next;
    reg [IMEM_AW - 1 : 0] addr,    addr_next;
    reg [1:0]             cnt,     cnt_next;
    reg [31:0]            word,    word_next;
    reg                   last,    last_next;
    reg                   imem_we;

    // FSM - Reg de Estado
    always @(posedge i_clk)
    begin
        if (i_reset)
        begin
            a_state <= A_IDLE;
            addr    <= {IMEM_AW{1'b0}};
            cnt     <= 2'd0;
            word    <= 32'd0;
            last    <= 1'b0;
        end
        else
        begin
            a_state <= a_state_next;
            addr    <= addr_next;
            cnt     <= cnt_next;
            word    <= word_next;
            last    <= last_next;
        end
    end

    // Logica de siguiente estado & Logica de salida
    always @(*)
    begin
        a_state_next = a_state;
        addr_next    = addr;
        cnt_next     = cnt;
        word_next    = word;
        last_next    = last;
        imem_we      = 1'b0;

        if (i_cmd_prog)
        begin
            a_state_next = A_COLLECT;
            addr_next    = {IMEM_AW{1'b0}};
            cnt_next     = 2'd0;
            last_next    = 1'b0;
        end
        else
        begin
            case (a_state)
                A_IDLE: ;

                A_COLLECT:
                    begin
                        if (i_ld_valid)
                        begin
                            word_next = {i_ld_byte, word[31:8]};
                            cnt_next  = cnt + 1'b1;           // 2 bits: 3 -> 0
                            if (cnt == 2'd3)
                            begin
                                last_next    = i_prog_done;
                                a_state_next = A_WRITE;
                            end
                        end
                    end

                A_WRITE:
                    begin
                        imem_we   = 1'b1;
                        addr_next = addr + 1'b1;
                        a_state_next = last ? A_FILL : A_COLLECT;
                    end

                A_FILL:
                    begin
                        imem_we   = 1'b1;
                        addr_next = addr + 1'b1;
                        if (addr == IMEM_DEPTH - 1)
                            a_state_next = A_IDLE;
                    end

                default: a_state_next = A_IDLE;
            endcase
        end
    end

    assign o_imem_we   = imem_we;
    assign o_imem_addr = addr;
    assign o_imem_data = (a_state == A_FILL) ? HALT_WORD : word;

    //==========================================================================
    // FSM B: borrado de la memoria de datos
    //==========================================================================
    localparam D_IDLE  = 1'b0;
    localparam D_CLEAR = 1'b1;

    reg                   d_state, d_state_next;
    reg [DMEM_AW - 1 : 0] daddr,   daddr_next;

    // FSM - Reg de Estado
    always @(posedge i_clk)
    begin
        if (i_reset)
        begin
            d_state <= D_IDLE;
            daddr   <= {DMEM_AW{1'b0}};
        end
        else
        begin
            d_state <= d_state_next;
            daddr   <= daddr_next;
        end
    end

    // Logica de siguiente estado & Logica de salida
    always @(*)
    begin
        d_state_next = d_state;
        daddr_next   = daddr;

        if (i_cmd_prog)
        begin
            d_state_next = D_CLEAR;
            daddr_next   = {DMEM_AW{1'b0}};
        end
        else if (d_state == D_CLEAR)
        begin
            if (daddr == DMEM_DEPTH - 1)
                d_state_next = D_IDLE;
            else
                daddr_next = daddr + 1'b1;
        end
    end

    assign o_dm_we   = (d_state == D_CLEAR);
    assign o_dm_addr = daddr;
    assign o_dm_data = 32'd0;

    assign o_busy = (a_state != A_IDLE) || (d_state != D_IDLE);

    //==========================================================================
    // Bit "programa cargado"
    //==========================================================================
    reg  prog_loaded;
    wire fill_done = (a_state == A_FILL) && (addr == IMEM_DEPTH - 1);   // Ultima escritura del FILL

    always @(posedge i_clk)
    begin
        if (i_reset || i_cmd_prog)
            prog_loaded <= 1'b0;
        else if (fill_done)
            prog_loaded <= 1'b1;
    end

    assign o_prog_loaded = prog_loaded;

endmodule