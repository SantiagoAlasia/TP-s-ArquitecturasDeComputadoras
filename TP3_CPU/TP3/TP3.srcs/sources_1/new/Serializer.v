`timescale 1ns / 1ps

//////////////////////////////////////////////////////////////////////////////////
// Company: UNC
// Module Name: Serializer
// Project Name: TP3
// Description: Convierte el estado congelado del CPU en tramas de bytes para la
//              TUI. Es el unico que escribe en la FIFO TX.
//
//  Un snapshot son 8 secciones, cada una: header + len_lo + len_hi + payload.
//     sec 0 'S' : 1 palabra  {18'b0, errores, 5'b0, flags}
//     sec 1 'C' : 1 palabra  PC
//     sec 2 'R' : 32 palabras (registros x0..x31)
//     sec 3 'I' : latch IF/ID   (ceil(W/32) palabras, relleno de ceros)
//     sec 4 'D' : latch ID/EX
//     sec 5 'E' : latch EX/MEM
//     sec 6 'W' : latch MEM/WB
//     sec 7 'M' : mem_used_words palabras de la memoria de datos (puede ser 0)
//  'M' es siempre la ultima: la TUI la usa como marcador de fin de snapshot.
//  Todo valor multibyte va en little-endian.
//
//  Estructura:
//   - FSM principal (8 estados): IDLE, HDR, LEN_LO, LEN_HI, FETCH, SEND,
//     NEXT_SEC, DONE.
//   - Byte Pusher (2 estados): mantiene i_write alto hasta que la FIFO confirma
//     con o_done_write. 
//////////////////////////////////////////////////////////////////////////////////

module Serializer
#(
    parameter W_IF_ID       = 64,     // Anchos de los latches (bits)
    parameter W_ID_EX       = 133,
    parameter W_EX_MEM      = 101,
    parameter W_MEM_WB      = 101,
    parameter DMEM_AW       = 8,      // Bits de direccion de la memoria de datos
    parameter READ_LATENCY  = 1       // Latencia de lectura de rf/dmem (0 = combinacional)
)
(
    input  wire                     i_clk,
    input  wire                     i_reset,

    // Desde el Execution Controller
    input  wire                     i_dump_req,
    input  wire [2:0]               i_flags,
    
    // Desde el Error Controller
    input  wire [5:0]               i_error_flags,

    // Estado del CPU
    input  wire [31:0]              i_cpu_pc,
    input  wire [DMEM_AW : 0]       i_mem_used_words,
    input  wire [W_IF_ID  - 1 : 0]  i_latch_if_id,
    input  wire [W_ID_EX  - 1 : 0]  i_latch_id_ex,
    input  wire [W_EX_MEM - 1 : 0]  i_latch_ex_mem,
    input  wire [W_MEM_WB - 1 : 0]  i_latch_mem_wb,

    // Puertos de lectura de debug
    output wire [4:0]               o_rf_addr,
    input  wire [31:0]              i_rf_data,
    output wire [DMEM_AW - 1 : 0]   o_dm_addr,
    input  wire [31:0]              i_dm_data,

    // Hacia la FIFO TX
    input  wire                     i_tx_full,
    input  wire                     i_tx_done_write,
    output wire                     o_tx_write,
    output wire [7:0]               o_tx_data,

    output wire                     o_dump_done
);

    // Estados de la FSM principal
    localparam [2:0] IDLE     = 3'd0;
    localparam [2:0] HDR      = 3'd1;
    localparam [2:0] LEN_LO   = 3'd2;
    localparam [2:0] LEN_HI   = 3'd3;
    localparam [2:0] FETCH    = 3'd4;
    localparam [2:0] SEND     = 3'd5;
    localparam [2:0] NEXT_SEC = 3'd6;
    localparam [2:0] DONE     = 3'd7;

    // Palabras de 32 bits por latch
    localparam NW_IF_ID  = (W_IF_ID  + 31) / 32;
    localparam NW_ID_EX  = (W_ID_EX  + 31) / 32;
    localparam NW_EX_MEM = (W_EX_MEM + 31) / 32;
    localparam NW_MEM_WB = (W_MEM_WB + 31) / 32;

    // Ancho de los contadores de palabra (cubre 32 palabras de registros y la memoria)
    localparam IW = (DMEM_AW + 1 > 6) ? (DMEM_AW + 1) : 6;

    reg [2:0]      state,       state_next;
    reg [2:0]      sec,         sec_next;
    reg [IW-1 : 0] word_idx,    word_idx_next;
    reg [IW-1 : 0] words_left,  words_left_next;
    reg [1:0]      byte_idx,    byte_idx_next;
    reg [31:0]     word,        word_next;
    reg [1:0]      lat_cnt,     lat_cnt_next;
    reg [2:0]      flags_r,     flags_next;
    reg [5:0]      error_flags, error_flags_next;
    reg [DMEM_AW : 0] used_r,   used_next;
    reg            done;

    // Latches extendidos con ceros hasta un multiplo de 32 bits
    wire [32*NW_IF_ID  - 1 : 0] pad_if_id  = i_latch_if_id;
    wire [32*NW_ID_EX  - 1 : 0] pad_id_ex  = i_latch_id_ex;
    wire [32*NW_EX_MEM - 1 : 0] pad_ex_mem = i_latch_ex_mem;
    wire [32*NW_MEM_WB - 1 : 0] pad_mem_wb = i_latch_mem_wb;

    // Cantidad de palabras de la seccion actual
    reg [IW-1 : 0] sec_words;
    always @(*)
    begin
        case (sec)
            3'd0:    sec_words = 1;
            3'd1:    sec_words = 1;
            3'd2:    sec_words = 32;
            3'd3:    sec_words = NW_IF_ID;
            3'd4:    sec_words = NW_ID_EX;
            3'd5:    sec_words = NW_EX_MEM;
            3'd6:    sec_words = NW_MEM_WB;
            default: sec_words = used_r;
        endcase
    end

    // Header de la seccion actual: S C R I D E W M
    reg [7:0] hdr_char;
    always @(*)
    begin
        case (sec)
            3'd0:    hdr_char = 8'h53;   // 'S'
            3'd1:    hdr_char = 8'h43;   // 'C'
            3'd2:    hdr_char = 8'h52;   // 'R'
            3'd3:    hdr_char = 8'h49;   // 'I'
            3'd4:    hdr_char = 8'h44;   // 'D'
            3'd5:    hdr_char = 8'h45;   // 'E'
            3'd6:    hdr_char = 8'h57;   // 'W'
            default: hdr_char = 8'h4D;   // 'M'
        endcase
    end

    // Palabra de la seccion actual segun word_idx
    reg [31:0] rd_mux;
    always @(*)
    begin
        case (sec)
            3'd0:    rd_mux = {18'd0, error_flags, 5'd0, flags_r};  
            3'd1:    rd_mux = i_cpu_pc;
            3'd2:    rd_mux = i_rf_data;
            3'd3:    rd_mux = pad_if_id [32 * word_idx +: 32];
            3'd4:    rd_mux = pad_id_ex [32 * word_idx +: 32];
            3'd5:    rd_mux = pad_ex_mem[32 * word_idx +: 32];
            3'd6:    rd_mux = pad_mem_wb[32 * word_idx +: 32];
            default: rd_mux = i_dm_data;
        endcase
    end

    assign o_rf_addr = word_idx[4:0];
    assign o_dm_addr = word_idx[DMEM_AW - 1 : 0];

    // Longitud en bytes de la seccion (4 * palabras)
    wire [15:0] words16 = words_left;
    wire [15:0] len16   = words16 << 2;

    //==========================================================================
    // Byte Pusher
    //==========================================================================
    localparam P_IDLE = 1'b0;
    localparam P_REQ  = 1'b1;

    reg       p_state, p_state_next;
    wire      put = (state == HDR) || (state == LEN_LO) || (state == LEN_HI) || (state == SEND);

    reg [7:0] put_byte;
    always @(*)
    begin
        case (state)
            HDR:     put_byte = hdr_char;
            LEN_LO:  put_byte = len16[7:0];
            LEN_HI:  put_byte = len16[15:8];
            default: put_byte = word[8 * byte_idx +: 8];
        endcase
    end

    always @(posedge i_clk)
    begin
        if (i_reset)
            p_state <= P_IDLE;
        else
            p_state <= p_state_next;
    end

    always @(*)
    begin
        p_state_next = p_state;
        case (p_state)
            P_IDLE: if (put && !i_tx_full) p_state_next = P_REQ;
            P_REQ:  if (i_tx_done_write)   p_state_next = P_IDLE;
        endcase
    end

    assign o_tx_write = (p_state == P_REQ) && !i_tx_done_write;
    assign o_tx_data  = put_byte;
    wire   put_ack    = (p_state == P_REQ) && i_tx_done_write;

    //==========================================================================
    // FSM principal
    //==========================================================================
    always @(posedge i_clk)
    begin
        if (i_reset)
        begin
            state       <= IDLE;
            sec         <= 3'd0;
            word_idx    <= {IW{1'b0}};
            words_left  <= {IW{1'b0}};
            byte_idx    <= 2'd0;
            word        <= 32'd0;
            lat_cnt     <= 2'd0;
            flags_r     <= 3'd0;
            error_flags <= 6'b0;
            used_r      <= {(DMEM_AW + 1){1'b0}};
        end
        else
        begin
            state       <= state_next;
            sec         <= sec_next;
            word_idx    <= word_idx_next;
            words_left  <= words_left_next;
            byte_idx    <= byte_idx_next;
            word        <= word_next;
            lat_cnt     <= lat_cnt_next;
            flags_r     <= flags_next;
            error_flags <= error_flags_next;
            used_r      <= used_next;
        end
    end

    always @(*)
    begin
        state_next       = state;
        sec_next         = sec;
        word_idx_next    = word_idx;
        words_left_next  = words_left;
        byte_idx_next    = byte_idx;
        word_next        = word;
        lat_cnt_next     = lat_cnt;
        flags_next       = flags_r;
        error_flags_next = error_flags;
        used_next        = used_r;
        done             = 1'b0;

        case (state)
            IDLE:
                begin
                    if (i_dump_req)
                    begin
                        flags_next       = i_flags;             // Se capturan: la longitud de 'M' queda fija
                        error_flags_next = i_error_flags;       // Se capturan los errores ocurridos 
                        used_next        = i_mem_used_words;
                        sec_next         = 3'd0;
                        word_idx_next    = {IW{1'b0}};
                        state_next       = HDR;
                    end
                end

            HDR:
                begin
                    if (put_ack)
                    begin
                        words_left_next = sec_words;
                        state_next      = LEN_LO;
                    end
                end

            LEN_LO:
                begin
                    if (put_ack)
                        state_next = LEN_HI;
                end

            LEN_HI:
                begin
                    if (put_ack)
                    begin
                        if (words_left == 0)
                            state_next = NEXT_SEC;
                        else
                        begin
                            lat_cnt_next = 2'd0;
                            state_next   = FETCH;
                        end
                    end
                end

            FETCH:
                begin
                    // La direccion (word_idx) ya esta presente; se espera la latencia de lectura
                    if (lat_cnt == READ_LATENCY)
                    begin
                        word_next     = rd_mux;
                        byte_idx_next = 2'd0;
                        state_next    = SEND;
                    end
                    else
                        lat_cnt_next = lat_cnt + 1'b1;
                end

            SEND:
                begin
                    if (put_ack)
                    begin
                        if (byte_idx != 2'd3)
                            byte_idx_next = byte_idx + 1'b1;
                        else if (words_left > 1)
                        begin
                            words_left_next = words_left - 1'b1;
                            word_idx_next   = word_idx + 1'b1;
                            lat_cnt_next    = 2'd0;
                            state_next      = FETCH;
                        end
                        else
                            state_next = NEXT_SEC;
                    end
                end

            NEXT_SEC:
                begin
                    if (sec == 3'd7)
                        state_next = DONE;
                    else
                    begin
                        sec_next      = sec + 1'b1;
                        word_idx_next = {IW{1'b0}};
                        state_next    = HDR;
                    end
                end

            DONE:
                begin
                    done       = 1'b1;
                    state_next = IDLE;
                end

            default: state_next = IDLE;
        endcase
    end

    assign o_dump_done = done;

endmodule