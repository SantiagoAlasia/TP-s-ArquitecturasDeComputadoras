`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////
// test_Forwarding_Hazard - Testbench unitario de Forwarding_Unit y
//                          Hazard_Detection_Unit.
//////////////////////////////////////////////////////////////////////////////

module test_Forwarding_Hazard;

    localparam [1 : 0] FWD_NONE   = 2'b00;
    localparam [1 : 0] FWD_MEM_WB = 2'b01;
    localparam [1 : 0] FWD_EX_MEM = 2'b10;

    reg  [4 : 0] id_ex_rs1, id_ex_rs2;
    reg  [4 : 0] ex_mem_rd, mem_wb_rd;
    reg          ex_mem_reg_write, mem_wb_reg_write;
    wire [1 : 0] forward_a, forward_b;

    reg  [4 : 0] id_rs1, id_rs2, id_ex_rd;
    reg          id_uses_rs1, id_uses_rs2, id_ex_mem_to_reg;
    wire         stall;

    integer errores;

    Forwarding_Unit dut_fwd (
        .i_id_ex_rs1        (id_ex_rs1),
        .i_id_ex_rs2        (id_ex_rs2),
        .i_ex_mem_rd        (ex_mem_rd),
        .i_ex_mem_reg_write (ex_mem_reg_write),
        .i_mem_wb_rd        (mem_wb_rd),
        .i_mem_wb_reg_write (mem_wb_reg_write),
        .o_forward_a        (forward_a),
        .o_forward_b        (forward_b)
    );

    Hazard_Detection_Unit dut_haz (
        .i_id_rs1           (id_rs1),
        .i_id_rs2           (id_rs2),
        .i_id_uses_rs1      (id_uses_rs1),
        .i_id_uses_rs2      (id_uses_rs2),
        .i_id_ex_rd         (id_ex_rd),
        .i_id_ex_mem_to_reg (id_ex_mem_to_reg),
        .o_stall            (stall)
    );

    task check_fwd;
        input [1 : 0] exp_a;
        input [1 : 0] exp_b;
        begin
            #1;
            if (forward_a !== exp_a || forward_b !== exp_b)
            begin
                $display("ERROR fwd: got (%b,%b) esperado (%b,%b)", forward_a, forward_b, exp_a, exp_b);
                errores = errores + 1;
            end
        end
    endtask

    task check_stall;
        input exp_stall;
        begin
            #1;
            if (stall !== exp_stall)
            begin
                $display("ERROR stall: got %b esperado %b", stall, exp_stall);
                errores = errores + 1;
            end
        end
    endtask

    initial begin
        errores = 0;

        // Sin dependencias
        id_ex_rs1 = 5'd1; id_ex_rs2 = 5'd2;
        ex_mem_rd = 5'd3; ex_mem_reg_write = 1'b1;
        mem_wb_rd = 5'd4; mem_wb_reg_write = 1'b1;
        check_fwd(FWD_NONE, FWD_NONE);

        // EX/MEM hacia rs1 y MEM/WB hacia rs2
        ex_mem_rd = 5'd1; mem_wb_rd = 5'd2;
        check_fwd(FWD_EX_MEM, FWD_MEM_WB);

        // Prioridad EX/MEM sobre MEM/WB cuando ambos escriben el mismo registro
        ex_mem_rd = 5'd1; mem_wb_rd = 5'd1;
        check_fwd(FWD_EX_MEM, FWD_NONE);

        // No forwardear x0 aunque reg_write = 1
        id_ex_rs1 = 5'd0; id_ex_rs2 = 5'd0;
        ex_mem_rd = 5'd0; mem_wb_rd = 5'd0;
        check_fwd(FWD_NONE, FWD_NONE);

        // No forwardear si reg_write = 0
        id_ex_rs1 = 5'd5; id_ex_rs2 = 5'd6;
        ex_mem_rd = 5'd5; ex_mem_reg_write = 1'b0;
        mem_wb_rd = 5'd6; mem_wb_reg_write = 1'b0;
        check_fwd(FWD_NONE, FWD_NONE);

        // Load-use en rs1 -> stall
        id_rs1 = 5'd5; id_rs2 = 5'd6;
        id_uses_rs1 = 1'b1; id_uses_rs2 = 1'b1;
        id_ex_rd = 5'd5; id_ex_mem_to_reg = 1'b1;
        check_stall(1'b1);

        // Load-use en rs2 -> stall
        id_ex_rd = 5'd6;
        check_stall(1'b1);

        // Mismo campo rs2 pero instruccion no usa rs2 (ej: I-type o ebreak) -> sin stall
        id_uses_rs2 = 1'b0;
        check_stall(1'b0);

        // Load a x0 -> sin stall
        id_rs1 = 5'd0; id_ex_rd = 5'd0; id_uses_rs1 = 1'b1;
        check_stall(1'b0);

        // Instruccion en EX no es load -> sin stall
        id_rs1 = 5'd5; id_ex_rd = 5'd5; id_ex_mem_to_reg = 1'b0;
        check_stall(1'b0);

        if (errores == 0)
            $display("OK   test_Forwarding_Hazard");
        else
            $fatal(1, "test_Forwarding_Hazard: %0d errores", errores);
        $finish;
    end

endmodule
