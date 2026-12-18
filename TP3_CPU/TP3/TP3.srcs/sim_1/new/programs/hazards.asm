# Riesgos de datos y control sin nops: forwarding EX/MEM, MEM/WB, prioridad,
# load-use stall, store forwarding, x0, saltos y jalr con forwarding.
        addi  x1, x0, 10        # 0x00 x1 = 10
        addi  x2, x1, 5         # 0x04 EX->EX rs1: x2 = 15
        add   x3, x1, x2        # 0x08 MEM->EX rs1 + EX->EX rs2: x3 = 25
        addi  x4, x0, 1         # 0x0C x4 = 1
        addi  x4, x0, 2         # 0x10 sobrescribe x4 = 2
        addi  x5, x4, 10        # 0x14 prioridad EX/MEM sobre MEM/WB: x5 = 12
        addi  x0, x0, 99        # 0x18 intento escribir x0 (se ignora)
        addi  x6, x0, 7         # 0x1C x6 = 7
        addi  x7, x0, 0x55      # 0x20 x7 = 0x55
        sw    x7, 0(x0)         # 0x24 EX->EX rs2 (store_data): mem[0] = 0x55
        addi  x8, x0, 4         # 0x28 x8 = 4
        sw    x7, 0(x8)         # 0x2C EX->EX rs1 (direccion): mem[4] = 0x55
        lw    x9, 0(x0)         # 0x30 x9 = 0x55
        addi  x10, x9, 1        # 0x34 load-use stall + MEM->EX rs1: x10 = 0x56
        lw    x11, 4(x0)        # 0x38 x11 = 0x55
        sw    x11, 8(x0)        # 0x3C load-use stall + MEM->EX rs2: mem[8] = 0x55
        addi  x12, x0, 3        # 0x40 contador = 3
        addi  x13, x0, 0        # 0x44 acumulador = 0
loop:   addi  x13, x13, 10      # 0x48 x13 += 10
        addi  x12, x12, -1      # 0x4C x12 -= 1
        bne   x12, x0, loop     # 0x50 EX->EX rs1 en branch: 3 vueltas -> x13 = 30
        lw    x14, 0(x0)        # 0x54 x14 = 0x55
        beq   x14, x7, ok       # 0x58 load-use stall + MEM->EX rs1 en beq
        addi  x15, x0, 99       # 0x5C descartada por flush
ok:     addi  x16, x0, 0x6C     # 0x60 direccion de target
        jalr  x17, 0(x16)       # 0x64 EX->EX rs1 en jalr: x17 = 0x68
        addi  x18, x0, 88       # 0x68 descartada por flush
target: addi  x19, x0, 42       # 0x6C x19 = 42
        lw    x20, 8(x0)        # 0x70 load antes de ebreak
        ebreak                  # 0x74 HALT
