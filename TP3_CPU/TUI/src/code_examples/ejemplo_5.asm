addi x1, x0, 0
        addi x2, x0, 0
        addi x3, x0, 256
        nop
        nop
loop:   sw   x2, 0(x1)
        addi x1, x1, 4
        addi x2, x2, 1
        nop
        nop
        bne  x1, x3, loop
        lw   x10, 0(x0)
        lw   x11, 128(x0)
        lw   x12, 252(x0)
        halt
