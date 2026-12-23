---
title: Etapas y latches
date: 2026-12-23
tags: [pipeline, latches]
---

# Etapas y latches

Up: [Índice](../INDEX.md) · [Visión del pipeline](pipeline.md)

## IF

- `next_pc = branch_taken ? branch_target : pc + 4`.
- El PC se actualiza con `enable && (branch_taken || !hold)`, con `hold = id_halt || hazard_stall`. Un salto tomado tiene prioridad sobre el hold.
- `Instruction_Memory`: lectura **combinacional**, escritura síncrona (solo la usa la Debug Unit). Se direcciona con `pc[9:2]`. Arranca llena de `ecall`.

## Latch IF/ID (65 bits)

`{pc, instr, valid}`. Se borra con reset o con `enable && flush` (salto tomado). Se congela con `hold`.

## ID

- Extrae `rs1`, `rs2`, `rd`, `funct3`, `instr[30]`.
- `Immediate_Generator`: formatos I, S, B, U y J con extensión de signo.
- `Register_File`: 32 × 32 bits, `x0` siempre 0, escritura en flanco, dos lecturas combinacionales y una tercera para debug. Tiene **bypass WB → ID**: si WB escribe el registro que ID lee, ID recibe el dato nuevo.

## Latch ID/EX (159 bits)

`pc, valid, rs1v, rs2v, imm, rs1, rs2, rd, funct3, funct7_bit` más 11 bits de control. Se borra con `salto tomado || stall` (burbuja).

## EX

- Elige cada operando según forwarding (registro, EX/MEM o WB).
- `A = upper_immediate ? 0 : rs1`; `B = alu_src ? imm : rs2`.
- Salto tomado: `(branch && condición) || jal || jalr`.
- Destino: `pc + imm`; para `jalr`, `(rs1 + imm)` con el bit 0 en cero.
- Resultado: `pc + 4` en `jal`/`jalr`; si no, la salida de la ALU.
- El dato a guardar de un store es `rs2` **ya forwardeado**.

## Latch EX/MEM (109 bits)

`pc, valid, result, store_data, rd, funct3, reg_write, mem_write, mem_to_reg, halt`.

## MEM

- `funct3[1:0]` da el tamaño (byte, half, word) y `funct3[2]` indica *unsigned*.
- Store: el dato se replica en los carriles y `byte_enable` elige cuáles se escriben.
- Load: se desplaza la palabra según `address[1:0]` y se extiende.
- `Data_Memory`: lectura combinacional, escritura síncrona. El puerto de escritura de la Debug Unit tiene **prioridad** sobre el del CPU. Segundo puerto de lectura para debug.

> [!warning] Accesos desalineados y fuera de rango
> No hay excepciones. Un `sh` en `offset = 3` escribe un solo byte; un `lw` desalineado devuelve la palabra desplazada. Las direcciones se truncan a 10 bits, así que las altas dan la vuelta.

## Latch MEM/WB (105 bits)

`pc, valid, result, load_data, rd, reg_write, mem_to_reg, halt`.

## WB

`wb_data = mem_to_reg ? load_data : result`. Se escribe en el banco solo con `enable && reg_write`.

## Memoria usada (`mem_used_words`)

Contador *high-water mark* dentro de `Pipeline.v`: palabra más alta escrita por un store del CPU, más 1 (0 = sin stores). No cuenta el borrado de la Debug Unit y se reinicia con el reset del CPU.
