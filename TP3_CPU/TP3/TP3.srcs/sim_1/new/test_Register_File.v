`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////
// test_Register_File - Testbench con verificacion automatica
//////////////////////////////////////////////////////////////////////////////

module test_Register_File;

    parameter CLK_PERIOD = 10;

    reg           clk;
    reg           reset;
    reg           write_enable;
    reg  [4  : 0] write_register;
    reg  [31 : 0] write_data;
    reg  [4  : 0] read_register_1;
    reg  [4  : 0] read_register_2;
    reg  [4  : 0] debug_register;
    wire [31 : 0] read_data_1;
    wire [31 : 0] read_data_2;
    wire [31 : 0] debug_data;

    integer errores;

    Register_File DUT (
        .clk               (clk),
        .i_reset           (reset),
        .i_write_enable    (write_enable),
        .i_write_register  (write_register),
        .i_write_data      (write_data),
        .i_read_register_1 (read_register_1),
        .i_read_register_2 (read_register_2),
        .i_debug_register  (debug_register),
        .o_read_data_1     (read_data_1),
        .o_read_data_2     (read_data_2),
        .o_debug_data      (debug_data)
    );

    initial clk = 0;
    always #(CLK_PERIOD / 2) clk = ~clk;

    task check;
        input [31 : 0]         valor;
        input [31 : 0]         esperado;
        input [8 * 32 - 1 : 0] caso;
        begin
            if (valor !== esperado)
            begin
                $display("ERROR %0s: %h, esperado %h", caso, valor, esperado);
                errores = errores + 1;
            end
        end
    endtask

    task write_reg;
        input [4  : 0] register;
        input [31 : 0] data;
        begin
            @(negedge clk);
            write_enable   = 1;
            write_register = register;
            write_data     = data;
            @(negedge clk);
            write_enable   = 0;
        end
    endtask

    initial begin
        $dumpfile("dump.vcd");
        $dumpvars(0, test_Register_File);
        errores = 0;

        reset = 1; write_enable = 0; write_register = 0; write_data = 0;
        read_register_1 = 0; read_register_2 = 0; debug_register = 0;
        @(negedge clk);
        reset = 0;

        write_reg(5'd1,  32'hCAFE0001);
        write_reg(5'd31, 32'hCAFE001F);
        read_register_1 = 5'd1; read_register_2 = 5'd31; debug_register = 5'd31;
        #1;
        check(read_data_1, 32'hCAFE0001, "lectura x1");
        check(read_data_2, 32'hCAFE001F, "lectura x31");
        check(debug_data,  32'hCAFE001F, "debug x31");

        write_reg(5'd0, 32'hFFFFFFFF);
        read_register_1 = 5'd0; debug_register = 5'd0;
        #1;
        check(read_data_1, 32'd0, "x0 sigue en 0");
        check(debug_data,  32'd0, "debug x0 en 0");

        // Bypass: WB escribe x7 mientras ID lo lee en el mismo ciclo
        @(negedge clk);
        write_enable = 1; write_register = 5'd7; write_data = 32'h00000077;
        read_register_1 = 5'd7; read_register_2 = 5'd0;
        #1;
        check(read_data_1, 32'h00000077, "bypass en el mismo ciclo");
        write_register = 5'd0;
        #1;
        check(read_data_2, 32'd0, "sin bypass hacia x0");
        @(negedge clk);
        write_enable = 0;

        reset = 1;
        @(negedge clk);
        reset = 0;
        read_register_1 = 5'd1; debug_register = 5'd31;
        #1;
        check(read_data_1, 32'd0, "reset limpia x1");
        check(debug_data,  32'd0, "reset limpia x31");

        if (errores == 0)
            $display("OK   test_Register_File");
        else
            $fatal(1, "test_Register_File: %0d errores", errores);
        $finish;
    end

endmodule
