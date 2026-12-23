---
title: Riesgos y HALT
date: 2026-12-23
tags: [pipeline, hazards, forwarding, halt]
---

# Riesgos y HALT

Up: [Índice](../INDEX.md) · [Visión del pipeline](pipeline.md)

## Forwarding (`Forwarding_Unit`)

| Condición (para rs1 y para rs2) | Código | Operando |
|---|---|---|
| `ex_mem_reg_write`, `rd ≠ 0`, `rd == rs` | `10` | resultado en EX/MEM |
| si no: `mem_wb_reg_write`, `rd ≠ 0`, `rd == rs` | `01` | `wb_data` |
| si no | `00` | valor leído en ID |

EX/MEM tiene prioridad porque es el dato más nuevo.

## Stall load-use (`Hazard_Detection_Unit`)

`stall = id_ex_mem_to_reg && rd ≠ 0 && (uso_rs1 && rd == rs1 || uso_rs2 && rd == rs2)`

Durante un ciclo se congelan PC e IF/ID y entra una burbuja en ID/EX. `uso_rs1` y `uso_rs2` se calculan en `Pipeline.v` para no frenar por campos que la instrucción no usa (por ejemplo, el inmediato de un `lui`).

## Saltos

Se resuelven en EX y siempre se asume "no tomado". Un salto tomado descarta IF/ID e ID/EX: **penalidad de 2 ciclos**. Vale para `beq`, `bne`, `jal` y `jalr`.

Un HALT leído especulativamente detrás de un salto se descarta con ese mismo flush.

## HALT

1. `ecall` o `ebreak` llega a ID: `id_halt = 1`.
2. PC e IF/ID se congelan, así que ID sigue inyectando copias de HALT en ID/EX.
3. Las instrucciones anteriores terminan normalmente.
4. Cuando HALT llega a WB sube `o_halt`. En EX y MEM hay solo copias de HALT: **el pipeline ya no tiene trabajo pendiente**.

> [!note] Las copias de HALT figuran como válidas
> Al terminar, los latches muestran `valid = 1` con el `pc` del HALT. No son burbujas.

## Ciclos de una ejecución con `c`

$$
\text{ciclos habilitados} = K + 4 + S + 2T
$$

$K$: instrucciones ejecutadas incluyendo HALT; $S$: stalls load-use; $T$: saltos tomados. El último ciclo es el que agrega el [Execution Controller](../DebugUnit/execution-controller.md) (`DRAIN = 1`).

Ejemplo: 5 instrucciones con un load-use y sin saltos dan 10 ciclos.
