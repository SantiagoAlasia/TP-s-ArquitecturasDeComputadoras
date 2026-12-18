addi x1, x0, 0x123
        addi x2, x0, -1
        addi x3, x0, 0x7F
        nop
        nop
        sw   x1, 0(x0)
        sw   x2, 4(x0)
        sh   x3, 8(x0)
        sb   x3, 12(x0)
        lw   x10, 0(x0)
        lw   x11, 4(x0)
        lhu  x12, 8(x0)
        lb   x13, 12(x0)
        halt
