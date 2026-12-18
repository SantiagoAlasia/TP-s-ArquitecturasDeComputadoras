addi x10, x0, 0
        jal  x1, suma
        jal  x1, suma
        jal  x0, fin
        addi x31, x0, -1
        addi x31, x0, -1
suma:   addi x10, x10, 7
        nop
        jalr x0, 0(x1)
        addi x31, x0, -1
        addi x31, x0, -1
fin:    addi x21, x0, 1
        halt
