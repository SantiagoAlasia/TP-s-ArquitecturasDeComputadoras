`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////
// test_Memory_Access - Testbench con verificacion automatica
// Stores parciales (sb/sh) no deben pisar los bytes vecinos.
//////////////////////////////////////////////////////////////////////////////

module test_Memory_Access;

    parameter CLK_PERIOD = 10;

    localparam [2 : 0] BYTE = 3'b000, HALF = 3'b001, WORD = 3'b010;
    localparam [2 : 0] BYTE_U = 3'b100, HALF_U = 3'b101;

    reg           clk;
    reg           write_enable;
    reg  [31 : 0] address;
    reg  [31 : 0] store_data;
    reg  [2  : 0] funct3;
    reg  [7  : 0] debug_address;
    wire [31 : 0] load_data;
    wire [31 : 0] debug_data;

    integer errores;

    Memory_Access DUT (
        .clk                   (clk),
        .i_write_enable        (write_enable),
        .i_address             (address),
        .i_store_data          (store_data),
        .i_funct3              (funct3),
        .i_debug_address       (debug_address),
        .i_debug_write_enable  (1'b0),
        .i_debug_write_address (8'd0),
        .i_debug_write_data    (32'd0),
        .o_load_data           (load_data),
        .o_debug_data          (debug_data)
    );

    initial clk = 0;
    always #(CLK_PERIOD / 2) clk = ~clk;

    task store;
        input [2  : 0] size;
        input [31 : 0] addr;
        input [31 : 0] data;
        begin
            @(negedge clk);
            funct3 = size; address = addr; store_data = data; write_enable = 1;
            @(negedge clk);
            write_enable = 0;
        end
    endtask

    task check_load;
        input [2  : 0] size;
        input [31 : 0] addr;
        input [31 : 0] esperado;
        begin
            funct3 = size; address = addr;
            #1;
            if (load_data !== esperado)
            begin
                $display("ERROR load funct3=%b addr=%h -> %h, esperado %h", size, addr, load_data, esperado);
                errores = errores + 1;
            end
        end
    endtask

    task check_word;
        input [7  : 0] index;
        input [31 : 0] esperado;
        begin
            debug_address = index;
            #1;
            if (debug_data !== esperado)
            begin
                $display("ERROR palabra[%0d] = %h, esperado %h", index, debug_data, esperado);
                errores = errores + 1;
            end
        end
    endtask

    initial begin
        $dumpfile("dump.vcd");
        $dumpvars(0, test_Memory_Access);
        errores = 0;
        write_enable = 0; address = 0; store_data = 0; funct3 = WORD; debug_address = 0;

        store(WORD, 32'h4, 32'h11223344);
        check_word(8'd1, 32'h11223344);

        store(BYTE, 32'h5, 32'hFFFFFFAA);           // solo el byte 1
        check_word(8'd1, 32'h1122AA44);

        store(HALF, 32'h6, 32'h0000BEEF);           // solo la mitad alta
        check_word(8'd1, 32'hBEEFAA44);

        store(BYTE, 32'h4, 32'h00000080);
        check_word(8'd1, 32'hBEEFAA80);
        check_word(8'd0, 32'h00000000);             // la palabra vecina no cambia

        check_load(WORD,   32'h4, 32'hBEEFAA80);
        check_load(BYTE,   32'h4, 32'hFFFFFF80);    // lb extiende el signo
        check_load(BYTE_U, 32'h4, 32'h00000080);    // lbu no
        check_load(BYTE,   32'h7, 32'hFFFFFFBE);
        check_load(BYTE_U, 32'h5, 32'h000000AA);
        check_load(HALF,   32'h6, 32'hFFFFBEEF);
        check_load(HALF_U, 32'h6, 32'h0000BEEF);
        check_load(HALF,   32'h4, 32'hFFFFAA80);

        // Sin write_enable no se escribe
        @(negedge clk);
        funct3 = WORD; address = 32'h8; store_data = 32'hDEADBEEF; write_enable = 0;
        @(negedge clk);
        check_word(8'd2, 32'h00000000);

        if (errores == 0)
            $display("OK   test_Memory_Access");
        else
            $fatal(1, "test_Memory_Access: %0d errores", errores);
        $finish;
    end

endmodule
