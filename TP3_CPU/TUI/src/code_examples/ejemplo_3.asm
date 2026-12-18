        addi x1, x0, 5
        addi x2, x0, 5
        addi x3, x0, 7
        nop
        nop

        beq  x1, x2, t1
        addi x31, x0, -1
        addi x31, x0, -1
t1:     addi x10, x0, 1

        beq  x1, x3, fail
        addi x11, x0, 1

        bne  x1, x3, t3
        addi x31, x0, -1
        addi x31, x0, -1
t3:     addi x12, x0, 1

        bne  x1, x2, fail
        addi x13, x0, 1

        addi x4, x0, 3
        addi x5, x0, 0
        nop
        nop
loop:   addi x5, x5, 1
        addi x4, x4, -1
        nop
        nop
        bne  x4, x0, loop
        addi x14, x0, 1

        .word 0x0030C663
        addi x16, x0, -1
        addi x16, x0, -1
        addi x17, x0, 1

        beq  x0, x0, end
fail:   addi x31, x0, -1
        halt
end:    addi x15, x0, 1
        halt
