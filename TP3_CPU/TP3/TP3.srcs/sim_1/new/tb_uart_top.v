`timescale 1ns / 1ps

//////////////////////////////////////////////////////////////////////////////////
// Company: UNC
// Module Name: tb_uart_top
// Project Name: TP3
// Description: unit test sencillo de Uart_Top.
//  - El testbench hace de "PC": envia bytes por i_rx y decodifica o_tx.
//  - Tambien hace de "Debug Unit": lee la FIFO RX y escribe la FIFO TX con el
//    protocolo correcto (senal mantenida hasta o_read_done / o_write_done, y
//    bajada en ese mismo ciclo).
//
// Para acortar la simulacion: CLK 1 MHz y 31250 baudios -> 32 ciclos por bit.
//
//  T1  RX de un byte
//  T2  RX de 8 bytes consecutivos (a velocidad de cable): orden, sin perdidas
//  T3  TX de un byte
//  T4  TX de 20 bytes (mas que la FIFO de 16): orden, sin trabarse
//  T5  RX y TX al mismo tiempo (full duplex)
//////////////////////////////////////////////////////////////////////////////////

module tb_uart_top;

    localparam BIT_NS = 320;                 // 32 ciclos de 10 ns

    reg clk = 0;
    always #5 clk = ~clk;
    reg rst = 1;

    // Pines serie
    reg  rx_line = 1;
    wire tx_line;

    // Lado Debug Unit
    reg        rd_req = 0, wr_req = 0;
    reg  [7:0] wdata  = 0;
    wire       rd_done, wr_done, rx_empty, tx_full;
    wire [7:0] rdata;
    wire       rd = rd_req & ~rd_done;       // se baja en el ciclo del done
    wire       wr = wr_req & ~wr_done;

    Uart_Top #(
        .CLK_FREQ_HZ (1_000_000),
        .BAUD_RATE   (31_250),
        .N_DIR       (16)
    ) dut (
        .i_clk           (clk),
        .i_reset         (rst),
        .i_rx            (rx_line),
        .i_data_tx       (wdata),
        .i_write_fifo_tx (wr),
        .i_read_fifo_rx  (rd),
        .o_read_done     (rd_done),
        .o_fifo_rx_empty (rx_empty),
        .o_tx            (tx_line),
        .o_data_rx       (rdata),
        .o_fifo_tx_full  (tx_full),
        .o_write_done    (wr_done)
    );

    //----------------------------------------------------------------------
    // "PC": receptor serie (decodifica o_tx, muestrea en el medio de cada bit)
    //----------------------------------------------------------------------
    reg [7:0] got [0:63];
    integer   got_n = 0;
    reg [7:0] rbyte;
    integer   rk;

    initial begin
        forever begin
            @(negedge tx_line);                    // bit de start
            #(BIT_NS + BIT_NS/2);                  // medio del bit 0
            for (rk = 0; rk < 8; rk = rk + 1) begin
                rbyte[rk] = tx_line;
                #(BIT_NS);
            end
            got[got_n] = rbyte;
            got_n = got_n + 1;
        end
    end

    // "PC": transmisor serie 8N1, bytes consecutivos
    task send_serial(input [7:0] b);
        integer k;
        begin
            rx_line = 0; #(BIT_NS);
            for (k = 0; k < 8; k = k + 1) begin rx_line = b[k]; #(BIT_NS); end
            rx_line = 1; #(BIT_NS);
        end
    endtask

    //----------------------------------------------------------------------
    // "Debug Unit": lectura de la FIFO RX y escritura de la FIFO TX
    //----------------------------------------------------------------------
    integer errors = 0;

    task fifo_read(output [7:0] b);
        integer t;
        begin
            t = 0; b = 8'hxx;
            @(negedge clk);
            while (rx_empty && t < 20000) begin @(negedge clk); t = t + 1; end
            rd_req = 1;
            @(negedge clk);
            while (!rd_done && t < 20000) begin @(negedge clk); t = t + 1; end
            if (t >= 20000) begin errors = errors + 1; $display("  FAIL  timeout en fifo_read"); end
            b = rdata;
            rd_req = 0;
        end
    endtask

    task fifo_write(input [7:0] b);
        integer t;
        begin
            t = 0;
            @(negedge clk);
            while (tx_full && t < 20000) begin @(negedge clk); t = t + 1; end
            wdata = b; wr_req = 1;
            @(negedge clk);
            while (!wr_done && t < 20000) begin @(negedge clk); t = t + 1; end
            if (t >= 20000) begin errors = errors + 1; $display("  FAIL  timeout en fifo_write"); end
            wr_req = 0;
        end
    endtask

    task wait_tx_bytes(input integer n);           // espera n bytes en o_tx
        integer t;
        begin
            t = 0;
            while (got_n < n && t < 200000) begin @(negedge clk); t = t + 1; end
            if (got_n < n) begin errors = errors + 1; $display("  FAIL  o_tx: llegaron %0d de %0d bytes", got_n, n); end
        end
    endtask

    task check(input cond, input [8*56-1:0] msg);
        begin
            if (cond) $display("  ok    %0s", msg);
            else begin errors = errors + 1; $display("  FAIL  %0s", msg); end
        end
    endtask

    integer i, base;
    integer i_rx, i_tx;                     // variables separadas para las ramas del fork
    reg [7:0] b;
    reg       order_ok;

    initial begin
        repeat (5) @(negedge clk); rst = 0; repeat (10) @(negedge clk);

        $display("\n[T1] RX de un byte");
        send_serial(8'hA5);
        fifo_read(b);
        check(b == 8'hA5,        "byte leido de la FIFO RX = 0xA5");
        check(rx_empty == 1,     "FIFO RX vacia despues de leer");

        $display("\n[T2] RX de 8 bytes consecutivos (sin leer entre medio)");
        for (i = 0; i < 8; i = i + 1) send_serial(8'h10 + i);
        repeat (50) @(negedge clk);
        order_ok = 1;
        for (i = 0; i < 8; i = i + 1) begin
            fifo_read(b);
            if (b !== 8'h10 + i) order_ok = 0;
        end
        check(order_ok,          "los 8 bytes llegan completos y en orden");
        check(rx_empty == 1,     "FIFO RX vacia");

        $display("\n[T3] TX de un byte");
        base = got_n;
        fifo_write(8'h3C);
        wait_tx_bytes(base + 1);
        check(got[base] == 8'h3C, "byte decodificado en o_tx = 0x3C");

        $display("\n[T4] TX de 20 bytes (mas que la FIFO de 16)");
        base = got_n;
        for (i = 0; i < 20; i = i + 1) fifo_write(8'h40 + i);
        wait_tx_bytes(base + 20);
        order_ok = 1;
        for (i = 0; i < 20; i = i + 1) if (got[base + i] !== 8'h40 + i) order_ok = 0;
        check(order_ok,          "los 20 bytes salen completos y en orden");

        $display("\n[T5] RX y TX al mismo tiempo");
        base = got_n;
        fork
            begin : rx_side
                for (i_rx = 0; i_rx < 5; i_rx = i_rx + 1) send_serial(8'h80 + i_rx);
            end
            begin : tx_side
                for (i_tx = 0; i_tx < 5; i_tx = i_tx + 1) fifo_write(8'hC0 + i_tx);
            end
        join
        wait_tx_bytes(base + 5);
        order_ok = 1;
        for (i = 0; i < 5; i = i + 1) if (got[base + i] !== 8'hC0 + i) order_ok = 0;
        check(order_ok,          "TX: 5 bytes completos y en orden");
        order_ok = 1;
        for (i = 0; i < 5; i = i + 1) begin
            fifo_read(b);
            if (b !== 8'h80 + i) order_ok = 0;
        end
        check(order_ok,          "RX: 5 bytes completos y en orden");

        $display("\n=============================");
        if (errors == 0) $display("TODAS LAS PRUEBAS OK");
        else             $display("ERRORES: %0d", errors);
        $finish;
    end

    // Watchdog
    initial begin #100_000_000; $display("WATCHDOG: la simulacion no termino"); $finish; end

endmodule
