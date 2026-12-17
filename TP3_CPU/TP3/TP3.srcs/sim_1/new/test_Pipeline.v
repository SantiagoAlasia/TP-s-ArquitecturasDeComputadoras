`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////
// test_Pipeline - Testbench integral (modo continuo y paso a paso)
// Programas en programs/*.asm y programs/*.mem.
//////////////////////////////////////////////////////////////////////////////

module test_Pipeline;

    parameter CLK_PERIOD  = 10;
    parameter MAX_CYCLES  = 2000;
    parameter STEP_PERIOD = 3;      // paso a paso: un ciclo habilitado cada 3
    parameter NB_ADDR     = 8;

    localparam N_WORDS     = 1 << NB_ADDR;
    localparam ALU_PROGRAM     = 0;
    localparam MEMORY_PROGRAM  = 1;
    localparam CONTROL_PROGRAM = 2;
    localparam HAZARDS_PROGRAM = 3;

    reg                   clk;
    reg                   reset;
    reg                   enable;
    reg                   imem_write_enable;
    reg  [NB_ADDR - 1 : 0] imem_write_address;
    reg  [31 : 0]         imem_write_data;
    reg  [4  : 0]         debug_register;
    reg  [NB_ADDR - 1 : 0] debug_memory_address;
    wire [31 : 0]         debug_register_data;
    wire [31 : 0]         debug_memory_data;
    wire                  halt;

    reg  [31 : 0]         program_words [0 : N_WORDS - 1];
    reg  [8 * 256 - 1 : 0] programs_dir;
    reg  [8 * 256 - 1 : 0] path;

    integer errores, cycles, continuous_cycles, i, program_id;

    Pipeline #(
        .NB_IMEM_ADDR (NB_ADDR),
        .NB_DMEM_ADDR (NB_ADDR)
    ) DUT (
        .i_clk                        (clk),
        .i_reset                      (reset),
        .i_enable                     (enable),
        .i_imem_write_enable          (imem_write_enable),
        .i_imem_write_address         (imem_write_address),
        .i_imem_write_data            (imem_write_data),
        .i_debug_register             (debug_register),
        .i_debug_memory_address       (debug_memory_address),
        .i_debug_memory_write_enable  (1'b0),
        .i_debug_memory_write_address ({NB_ADDR{1'b0}}),
        .i_debug_memory_write_data    (32'd0),
        .o_debug_register_data        (debug_register_data),
        .o_debug_memory_data          (debug_memory_data),
        .o_pc                         (),
        .o_mem_used_words             (),
        .o_latch_if_id                (),
        .o_latch_id_ex                (),
        .o_latch_ex_mem               (),
        .o_latch_mem_wb               (),
        .o_halt                       (halt)
    );

    initial clk = 0;
    always #(CLK_PERIOD / 2) clk = ~clk;

    // Escribe el programa en la memoria de instrucciones con el CPU en reset
    task load_program;
        input [8 * 16 - 1 : 0] name;
        begin
            for (i = 0; i < N_WORDS; i = i + 1)
                program_words[i] = 32'bx;
            $sformat(path, "%0s%0s.mem", programs_dir, name);
            $readmemh(path, program_words);

            reset  = 1;
            enable = 0;
            i      = 0;
            while (i < N_WORDS && program_words[i] !== 32'bx)
            begin
                @(negedge clk);
                imem_write_enable  = 1;
                imem_write_address = i;
                imem_write_data    = program_words[i];
                i = i + 1;
            end
            @(negedge clk);
            imem_write_enable = 0;
            @(negedge clk);
            reset = 0;
        end
    endtask

    // Avanza el pipeline hasta el HALT: un flanco habilitado cada step_period ciclos
    task run;
        input integer step_period;
        begin
            cycles = 0;
            while (!halt && cycles < MAX_CYCLES)
            begin
                @(negedge clk);
                enable = 1;
                @(posedge clk);
                cycles = cycles + 1;
                #1;
                if (step_period > 1)
                begin
                    @(negedge clk);
                    enable = 0;
                    repeat (step_period - 2) @(negedge clk);
                end
            end
            @(negedge clk);
            enable = 0;

            if (!halt)
            begin
                $display("ERROR %0s: no llego al HALT en %0d ciclos", path, MAX_CYCLES);
                errores = errores + 1;
            end
            if (!(DUT.id_ex_halt && DUT.ex_mem_halt))
            begin
                $display("ERROR %0s: el pipeline no quedo vacio al terminar", path);
                errores = errores + 1;
            end
        end
    endtask

    task check_register;
        input [4  : 0] register;
        input [31 : 0] esperado;
        begin
            debug_register = register;
            #1;
            if (debug_register_data !== esperado)
            begin
                $display("ERROR %0s: x%0d = %h, esperado %h", path, register, debug_register_data, esperado);
                errores = errores + 1;
            end
        end
    endtask

    task check_memory;
        input [NB_ADDR - 1 : 0] address;
        input [31 : 0]          esperado;
        begin
            debug_memory_address = address >> 2;
            #1;
            if (debug_memory_data !== esperado)
            begin
                $display("ERROR %0s: mem[0x%0h] = %h, esperado %h", path, address, debug_memory_data, esperado);
                errores = errores + 1;
            end
        end
    endtask

    task check_results;
        input integer id;
        begin
            case (id)
                ALU_PROGRAM:
                    begin
                        check_register(5'd1,  32'h00000005);
                        check_register(5'd2,  32'hFFFFFFFD);
                        check_register(5'd3,  32'h80000000);
                        check_register(5'd4,  32'h00000002);   // add
                        check_register(5'd5,  32'h00000008);   // sub
                        check_register(5'd6,  32'h000000A0);   // sll
                        check_register(5'd7,  32'h04000000);   // srl
                        check_register(5'd8,  32'hFC000000);   // sra
                        check_register(5'd9,  32'h00000005);   // and
                        check_register(5'd10, 32'hFFFFFFFD);   // or
                        check_register(5'd11, 32'hFFFFFFF8);   // xor
                        check_register(5'd12, 32'h00000001);   // slt
                        check_register(5'd13, 32'h00000000);   // sltu
                        check_register(5'd14, 32'hFFFFFFFB);   // addi
                        check_register(5'd15, 32'h0000000D);   // andi
                        check_register(5'd16, 32'h00000035);   // ori
                        check_register(5'd17, 32'hFFFFFFFA);   // xori
                        check_register(5'd18, 32'h00000001);   // slti
                        check_register(5'd19, 32'h00000001);   // sltiu
                        check_register(5'd20, 32'h00000028);   // slli
                        check_register(5'd21, 32'h00000001);   // srli
                        check_register(5'd22, 32'hFFFFFFFF);   // srai
                        check_register(5'd23, 32'h00000400);   // addi con bit 30 en 1
                        check_register(5'd24, 32'h000007FD);   // andi justo antes del HALT
                        check_register(5'd0,  32'h00000000);
                    end

                MEMORY_PROGRAM:
                    begin
                        check_memory(8'd16, 32'h87654321);     // sw
                        check_memory(8'd20, 32'hFFFE00FE);     // sb + sh en la misma palabra
                        check_memory(8'd24, 32'h00002100);     // sb en el byte 1
                        check_register(5'd4,  32'h87654321);   // lw
                        check_register(5'd5,  32'hFFFFFF87);   // lb
                        check_register(5'd6,  32'h00000087);   // lbu
                        check_register(5'd7,  32'hFFFF8765);   // lh
                        check_register(5'd8,  32'h00008765);   // lhu
                        check_register(5'd9,  32'hFFFFFFFE);   // lh negativo
                        check_register(5'd10, 32'h000000FE);   // lbu
                        check_register(5'd11, 32'h00002100);   // lw
                    end

                CONTROL_PROGRAM:
                    begin
                        check_register(5'd1,  32'h00000000);   // el loop termino
                        check_register(5'd2,  32'd30);         // 3 vueltas
                        check_register(5'd9,  32'd99);         // fall-through del bne
                        check_register(5'd11, 32'h00000000);   // flush del beq
                        check_register(5'd5,  32'h00000038);   // link de jal
                        check_register(5'd13, 32'd42);         // cuerpo de func
                        check_register(5'd6,  32'h00000050);   // link de jalr
                        check_register(5'd12, 32'd7);          // volvio de func
                    end

                HAZARDS_PROGRAM:
                    begin
                        check_register(5'd1,  32'd10);         // base
                        check_register(5'd2,  32'd15);         // EX->EX rs1
                        check_register(5'd3,  32'd25);         // MEM->EX rs1 + EX->EX rs2
                        check_register(5'd4,  32'd2);          // sobrescritura
                        check_register(5'd5,  32'd12);         // prioridad EX/MEM sobre MEM/WB
                        check_register(5'd0,  32'd0);          // x0 inmutable
                        check_register(5'd6,  32'd7);          // no forwardea x0
                        check_memory(8'd0,    32'h00000055);   // EX->EX rs2 store_data
                        check_memory(8'd4,    32'h00000055);   // EX->EX rs1 direccion store
                        check_register(5'd9,  32'h00000055);   // lw
                        check_register(5'd10, 32'h00000056);   // load-use stall + MEM->EX rs1
                        check_memory(8'd8,    32'h00000055);   // load-use stall + MEM->EX rs2 store
                        check_register(5'd12, 32'd0);          // contador loop sin nops
                        check_register(5'd13, 32'd30);         // 3 vueltas con EX->EX en bne
                        check_register(5'd14, 32'h00000055);   // lw antes de beq
                        check_register(5'd15, 32'd0);          // flush de beq con load-use
                        check_register(5'd17, 32'h00000068);   // link de jalr con EX->EX rs1
                        check_register(5'd18, 32'd0);          // flush de jalr
                        check_register(5'd19, 32'd42);         // destino de jalr
                        check_register(5'd20, 32'h00000055);   // lw justo antes de ebreak
                    end
            endcase
        end
    endtask

    // Mismo programa en modo continuo y paso a paso: mismos resultados y mismos ciclos
    task run_both_modes;
        input [8 * 16 - 1 : 0] name;
        input integer          id;
        begin
            load_program(name);
            run(1);
            check_results(id);
            continuous_cycles = cycles;

            load_program(name);
            run(STEP_PERIOD);
            check_results(id);
            if (cycles !== continuous_cycles)
            begin
                $display("ERROR %0s: paso a paso tardo %0d ciclos y continuo %0d", path, cycles, continuous_cycles);
                errores = errores + 1;
            end
        end
    endtask

    initial begin
        $dumpfile("dump.vcd");
        $dumpvars(0, test_Pipeline);
        errores = 0;

        reset = 1; enable = 0;
        imem_write_enable = 0; imem_write_address = 0; imem_write_data = 0;
        debug_register = 0; debug_memory_address = 0;
        if (!$value$plusargs("PROGRAMS=%s", programs_dir))
            programs_dir = "";

        run_both_modes("alu",     ALU_PROGRAM);
        run_both_modes("memory",  MEMORY_PROGRAM);
        run_both_modes("control", CONTROL_PROGRAM);
        run_both_modes("hazards", HAZARDS_PROGRAM);

        if (errores == 0)
            $display("OK   test_Pipeline");
        else
            $fatal(1, "test_Pipeline: %0d errores", errores);
        $finish;
    end

endmodule
