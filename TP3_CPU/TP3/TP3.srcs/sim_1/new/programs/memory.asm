# Loads y stores de byte, half y word, con y sin signo.
        lui   x1, 0x87654
        addi  x2, x0, 16        # base
        addi  x3, x0, -2        # 0xFFFFFFFE
        nop
        addi  x1, x1, 0x321     # x1 = 0x87654321
        nop
        nop
        sw    x1, 0(x2)         # mem[16] = 87654321
        sb    x3, 4(x2)         # mem[20] = 000000FE
        sh    x3, 6(x2)         # mem[20] = FFFE00FE
        sb    x1, 9(x2)         # mem[24] = 00002100
        lw    x4, 0(x2)
        lb    x5, 3(x2)
        lbu   x6, 3(x2)
        lh    x7, 2(x2)
        lhu   x8, 2(x2)
        lh    x9, 6(x2)
        lbu   x10, 4(x2)
        lw    x11, 8(x2)
        ecall
