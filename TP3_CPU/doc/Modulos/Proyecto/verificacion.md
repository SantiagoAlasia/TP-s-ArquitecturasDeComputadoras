---
title: Verificación
date: 2026-12-23
tags: [testbench, simulacion]
---

# Verificación

Up: [Índice](../INDEX.md)

## Testbenches del repo

```bash
cd TP3_CPU
./run_tests.sh                  # todos los test_*.v con Icarus Verilog
./run_tests.sh test_Pipeline    # uno solo
```

| Test | Cubre | Resultado (23/12/2026) |
|---|---|---|
| `test_ALU_Core` | ALU | OK |
| `test_Immediate_Generator` | inmediatos | OK |
| `test_Register_File` | banco de registros | OK |
| `test_Memory_Access` | stores parciales y loads | OK |
| `test_Forwarding_Hazard` | forwarding y stall | OK |
| `test_Pipeline` | programas `alu`, `memory`, `control`, `hazards` en continuo y paso a paso | OK |

`tb_uart_top.v` no entra en el script (no empieza con `test_`) y no se corrió.

## Prueba de punta a punta del `SoC_Top`

Se hizo al escribir esta documentación; **no está en el repo**. Simuló `SoC_Top` en Icarus con un sustituto de `clk_wiz_0`, reloj y baud escalados (1 MHz, 31250), comandos por `i_rx` y la salida de `o_tx` decodificada con `protocol.py`. El programa se ensambló con `assembler.py`.

Programa: `addi x1,x0,5` · `sw x1,8(x0)` · `lw x2,8(x0)` · `add x3,x2,x1` · `ebreak`

| Caso | Resultado |
|---|---|
| `s` sin programa | snapshot con `NO_PROGRAM` |
| `p` + `c` | x1=5, x2=5, x3=10, `M = [0, 0, 5]`, halted |
| `c` estando en HALT | snapshot igual, sin avanzar |
| `p` + 10 veces `s` | mismo resultado; `halted` recién en el paso 10 (WB ya tenía HALT en el 9) |
| byte `z`, luego `s` | `UNKNOWN_CMD` |
| bucle infinito + `c`, luego `p` | aborta y el programa nuevo corre |
| `p` con N=0, luego `s` | `BAD_LEN` y `NO_PROGRAM` |

No cubre: MMCM real, `LOAD_TIMEOUT`, `PROG_IN_DUMP`, ni el comportamiento en la placa.
