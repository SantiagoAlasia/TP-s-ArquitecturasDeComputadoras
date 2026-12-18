addi x6, x0, 0x7FF
        lui  x1, 0x12345
        lui  x2, 0xFFFFF
        lui  x3, 0x87654
        lui  x4, 0xDEADC
        nop
        addi x3, x3, 0x321
        addi x4, x4, -273
        lui  x6, 1
        halt
