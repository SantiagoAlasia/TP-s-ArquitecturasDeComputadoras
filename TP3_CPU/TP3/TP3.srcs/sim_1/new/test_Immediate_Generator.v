`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////
// test_Immediate_Generator - Testbench con verificacion automatica
//////////////////////////////////////////////////////////////////////////////

module test_Immediate_Generator;

    reg  [31 : 0] instruction;
    wire [31 : 0] immediate;

    integer errores;

    Immediate_Generator DUT (
        .i_instruction (instruction),
        .o_immediate   (immediate)
    );

    task check;
        input [31 : 0] codificada;
        input [31 : 0] esperado;
        begin
            instruction = codificada;
            #1;
            if (immediate !== esperado)
            begin
                $display("ERROR instruccion=%h -> %h, esperado %h", codificada, immediate, esperado);
                errores = errores + 1;
            end
        end
    endtask

    initial begin
        $dumpfile("dump.vcd");
        $dumpvars(0, test_Immediate_Generator);
        errores = 0;

        check(32'h00500093, 32'd5);            // addi x1, x0, 5
        check(32'hFFF00093, 32'hFFFFFFFF);     // addi x1, x0, -1
        check(32'h00812283, 32'd8);            // lw x5, 8(x2)
        check(32'h000280E7, 32'd0);            // jalr x1, 0(x5)
        check(32'h00512423, 32'd8);            // sw x5, 8(x2)
        check(32'hFE110FA3, 32'hFFFFFFFF);     // sb x1, -1(x2)
        check(32'hFE208CE3, 32'hFFFFFFF8);     // beq x1, x2, -8
        check(32'h00208463, 32'd8);            // beq x1, x2, 8
        check(32'h123452B7, 32'h12345000);     // lui x5, 0x12345
        check(32'h001000EF, 32'd2048);         // jal x1, 2048
        check(32'hFFDFF06F, 32'hFFFFFFFC);     // jal x0, -4
        check(32'h40335293, 32'h00000403);     // srai x5, x6, 3 (funct7 queda en el inmediato)

        if (errores == 0)
            $display("OK   test_Immediate_Generator");
        else
            $fatal(1, "test_Immediate_Generator: %0d errores", errores);
        $finish;
    end

endmodule
