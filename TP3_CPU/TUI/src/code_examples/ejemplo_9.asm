addi x1, x0, -2
        nop
        nop
        sw   x1, 0(x0)
        lh   x10, 0(x0)
        lhu  x11, 0(x0)
        lb   x12, 1(x0)
        lbu  x13, 1(x0)
        lh   x14, 2(x0)
        halt
