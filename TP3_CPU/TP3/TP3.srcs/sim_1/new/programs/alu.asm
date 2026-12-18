# Tipo R e I. Sin forwarding: 2 instrucciones entre productor y consumidor.
        addi  x1, x0, 5
        addi  x2, x0, -3
        lui   x3, 0x80000
        nop
        nop
        add   x4, x1, x2
        sub   x5, x1, x2
        sll   x6, x1, x1
        srl   x7, x3, x1
        sra   x8, x3, x1
        and   x9, x1, x2
        or    x10, x1, x2
        xor   x11, x1, x2
        slt   x12, x2, x1
        sltu  x13, x2, x1
        addi  x14, x1, -10
        andi  x15, x2, 0xF
        ori   x16, x1, 0x30
        xori  x17, x1, -1
        slti  x18, x2, 0
        sltiu x19, x1, -1
        slli  x20, x1, 3
        srli  x21, x3, 31
        srai  x22, x3, 31
        addi  x23, x0, 1024     # bit 30 = 1: no debe convertirse en sub
        andi  x24, x2, 0x7FF    # escribe justo antes del HALT
        ecall
