---
title: Interfaz de debug del CPU
date: 2026-12-23
tags: [pipeline, contrato, latches]
aliases: [Contrato con el CPU]
---

# Interfaz de debug del CPU

Up: [Índice](../INDEX.md) · [Visión del pipeline](pipeline.md)

| Puerto de `Pipeline` | Dir | Uso |
|---|---|---|
| `i_reset` (`cpu_rst`) | in | PC, latches, registros y contador de memoria a 0 |
| `i_enable` (`cpu_en`) | in | Avance del pipeline |
| `i_imem_write_*` | in | Carga del programa |
| `i_debug_memory_write_*` | in | Borrado de la memoria de datos |
| `i_debug_register` → `o_debug_register_data` | in/out | Lectura de registros (combinacional) |
| `i_debug_memory_address` → `o_debug_memory_data` | in/out | Lectura de memoria (combinacional) |
| `o_pc` | out | PC de búsqueda (IF) |
| `o_mem_used_words[8:0]` | out | Palabras usadas |
| `o_latch_*` | out | Buses de los latches |
| `o_halt` | out | HALT en **WB** |

El reset del CPU **no borra** la memoria de programa ni la de datos: de eso se ocupa el [Program Loader](../DebugUnit/program-loader.md).

## Buses de latches

`pc` en los bits bajos y `valid` en el bit más alto. `valid = 0` es una burbuja.

| Bus | Ancho | Campos `[bits]` | Palabras enviadas |
|---|---|---|---|
| `o_latch_if_id` | 65 | pc `[31:0]`, instr `[63:32]`, valid `[64]` | 3 |
| `o_latch_id_ex` | 134 | pc `[31:0]`, rs1v `[63:32]`, rs2v `[95:64]`, imm `[127:96]`, rd `[132:128]`, valid `[133]` | 5 |
| `o_latch_ex_mem` | 102 | pc `[31:0]`, alu `[63:32]`, wdata `[95:64]`, rd `[100:96]`, valid `[101]` | 4 |
| `o_latch_mem_wb` | 102 | pc `[31:0]`, alu `[63:32]`, rdata `[95:64]`, rd `[100:96]`, valid `[101]` | 4 |

> [!important] Tres lugares que tienen que coincidir
> Los `assign o_latch_*` de `Pipeline.v`, los parámetros `W_*` de `SoC_Top.v` y la tabla `LATCHES` de `protocol.py`.

Los buses son un **resumen** de los latches: no llevan `rs1`, `rs2`, `funct3` ni las señales de control. Si la cátedra pide ver todo el latch, hay que ampliarlos.
