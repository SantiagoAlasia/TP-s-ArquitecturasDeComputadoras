`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////
// test_ALU_Core - Testbench con verificacion automatica
//////////////////////////////////////////////////////////////////////////////

module test_ALU_Core;

    parameter NB_DATA = 32;
    parameter NB_OP   = 4;

    reg  [NB_DATA - 1 : 0] data_a;
    reg  [NB_DATA - 1 : 0] data_b;
    reg  [NB_OP   - 1 : 0] opcode;
    wire [NB_DATA - 1 : 0] result;

    integer errores;

    ALU_Core #(
        .NB_DATA (NB_DATA),
        .NB_OP   (NB_OP)
    ) DUT (
        .o_result (result),
        .i_data_a (data_a),
        .i_data_b (data_b),
        .i_opcode (opcode)
    );

    task check;
        input [NB_OP   - 1 : 0] op;
        input [NB_DATA - 1 : 0] a;
        input [NB_DATA - 1 : 0] b;
        input [NB_DATA - 1 : 0] esperado;
        begin
            opcode = op;
            data_a = a;
            data_b = b;
            #1;
            if (result !== esperado)
            begin
                $display("ERROR op=%b a=%h b=%h -> %h, esperado %h", op, a, b, result, esperado);
                errores = errores + 1;
            end
        end
    endtask

    initial begin
        $dumpfile("dump.vcd");
        $dumpvars(0, test_ALU_Core);
        errores = 0;

        check(4'b0000, 32'd7,        32'd5,        32'd12);         // ADD
        check(4'b0000, 32'hFFFFFFFF, 32'd1,        32'd0);          // ADD con overflow
        check(4'b1000, 32'd5,        32'd7,        32'hFFFFFFFE);   // SUB negativo
        check(4'b0001, 32'h00000001, 32'd31,       32'h80000000);   // SLL maximo
        check(4'b0001, 32'h00000001, 32'h00000021, 32'h00000002);   // SLL usa solo 5 bits
        check(4'b0010, 32'hFFFFFFFF, 32'd1,        32'd1);          // SLT: -1 < 1
        check(4'b0010, 32'd1,        32'hFFFFFFFF, 32'd0);
        check(4'b0011, 32'hFFFFFFFF, 32'd1,        32'd0);          // SLTU: 0xFFFFFFFF > 1
        check(4'b0011, 32'd1,        32'hFFFFFFFF, 32'd1);
        check(4'b0100, 32'hF0F0F0F0, 32'hFF00FF00, 32'h0FF00FF0);   // XOR
        check(4'b0101, 32'h80000000, 32'd4,        32'h08000000);   // SRL rellena con 0
        check(4'b1101, 32'h80000000, 32'd4,        32'hF8000000);   // SRA extiende el signo
        check(4'b1101, 32'h40000000, 32'd4,        32'h04000000);
        check(4'b0110, 32'hF0F0F0F0, 32'h0F0F0000, 32'hFFFFF0F0);   // OR
        check(4'b0111, 32'hF0F0F0F0, 32'hFF00FF00, 32'hF000F000);   // AND
        check(4'b1111, 32'd1,        32'd1,        32'd0);          // opcode invalido

        if (errores == 0)
            $display("OK   test_ALU_Core");
        else
            $fatal(1, "test_ALU_Core: %0d errores", errores);
        $finish;
    end

endmodule
