# Saltos: bne/beq tomados y no tomados, jal/jalr con link, flush de 2 burbujas.
        addi  x1, x0, 3         # 0x00 contador
        addi  x2, x0, 0         # 0x04 acumulador
        nop
        nop
loop:   addi  x2, x2, 10        # 0x10
        addi  x1, x1, -1        # 0x14
        nop
        nop
        bne   x1, x0, loop      # 0x20 se toma 2 veces
        addi  x9, x0, 99        # 0x24 solo se ejecuta al salir del loop
        beq   x0, x0, skip      # 0x28 siempre se toma
        ecall                   # 0x2C HALT especulativo: lo descarta el flush
        addi  x11, x0, 1        # 0x30 descartada por el flush
skip:   jal   x5, func          # 0x34 x5 = 0x38
        addi  x12, x0, 7        # 0x38 vuelta de func
        nop
        nop
        ecall                   # 0x44
func:   addi  x13, x0, 42       # 0x48
        jalr  x6, 1(x5)         # 0x4C vuelve a 0x38 (bit 0 en 0), x6 = 0x50
