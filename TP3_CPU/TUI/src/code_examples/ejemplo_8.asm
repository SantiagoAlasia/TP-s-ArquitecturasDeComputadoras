addi x1, x0, -8
        addi x2, x0, 3
        addi x3, x0, 0xF0
        addi x4, x0, 0xCC
        addi x5, x0, 33
        nop
        nop
        add  x10, x1, x2
        sub  x11, x1, x2
        and  x12, x3, x4
        or   x13, x3, x4
        xor  x14, x3, x4
        sll  x15, x3, x2
        srl  x16, x1, x2
        sra  x17, x1, x2
        slt  x18, x1, x2
        sltu x19, x1, x2
        andi x20, x3, 0x3C
        ori  x21, x3, 0x0F
        xori x22, x3, -1
        slti x23, x1, 5
        sltiu x24, x1, 5
        slli x25, x2, 4
        srli x26, x1, 28
        srai x27, x1, 1
        sll  x28, x2, x5
        add  x0, x2, x2
        halt
