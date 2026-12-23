---
title: Ensamblador
date: 2026-12-23
tags: [ensamblador, riscv, python]
---

# Ensamblador

Up: [Índice](../INDEX.md) · [TUI](tui.md)

`assembler.py`, de dos pasadas:

1. Registra etiquetas y expande pseudoinstrucciones.
2. Codifica según el formato (R, I, S, B, U, J), con una tabla por formato.

| Función | Devuelve |
|---|---|
| `assemble(texto)` | lista de palabras |
| `assemble_full(texto)` | `Assembly(words, listing, labels)` |

## Sintaxis

- Comentarios con `#` o `;`. Etiquetas `nombre:`.
- Registros `x0`–`x31` o ABI (incluye `fp`).
- Inmediatos decimales, `0x` o `0b`, con signo.
- En saltos, un número es un desplazamiento en **bytes** relativo a la instrucción.
- `lui rd, imm20` recibe los 20 bits altos.
- Directivas: `.word`; `.text`, `.globl`, `.global` se ignoran.

## Pseudoinstrucciones

| Pseudo | Se expande a |
|---|---|
| `nop` | `addi x0, x0, 0` |
| `mv rd, rs` | `addi rd, rs, 0` |
| `li rd, imm` | `addi` o `lui` (+ `addi`) |
| `j destino` | `jal x0, destino` |
| `jr rs` | `jalr x0, rs, 0` |
| `ret` | `jalr x0, ra, 0` |
| `halt` | `ebreak` |

Los errores lanzan `AssemblerError` con el número de línea. En ese caso la TUI muestra el código con direcciones aproximadas y no envía nada.

El listado trae la dirección real de cada fila, incluidas las que agrega una expansión (`↳`).
