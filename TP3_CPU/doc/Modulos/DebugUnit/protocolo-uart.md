---
title: Protocolo UART
date: 2026-12-23
tags: [protocolo, uart]
---

# Protocolo UART

Up: [Índice](../INDEX.md)

Formato serie: 115200 baudios, 8 bits, sin paridad, 1 stop. Todo valor multibyte va en **little-endian**.

## Comandos (PC → FPGA)

| Byte | Argumentos | Efecto | Respuesta |
|---|---|---|---|
| `p` (`0x70`) | `N_lo N_hi` + `4·N` bytes | Resetea el CPU y carga N instrucciones | **ninguna** |
| `c` (`0x63`) | — | Ejecuta hasta HALT | snapshot |
| `s` (`0x73`) | — | Un ciclo | snapshot |

- `N` válido: 1 a 255 (debe quedar lugar para un HALT).
- `p` es válido siempre; con el CPU corriendo es la salida de un bucle infinito.
- Más de 50 ms sin bytes dentro de un `p` aborta la carga.
- Un `c`/`s` que no se puede ejecutar (HALT, sin programa, loader ocupado) **igual responde un snapshot**.
- Un `c`/`s` que llega mientras se ejecuta o se transmite **se pierde sin respuesta**.

## Tramas (FPGA → PC)

`header (1) + len_lo (1) + len_hi (1) + payload (len)`

Un snapshot son 8 tramas, siempre en este orden:

| # | Header | Contenido | Bytes de payload |
|---|---|---|---|
| 1 | `S` | flags y errores | 4 |
| 2 | `C` | PC | 4 |
| 3 | `R` | x0 a x31 | 128 |
| 4 | `I` | IF/ID | 12 |
| 5 | `D` | ID/EX | 20 |
| 6 | `E` | EX/MEM | 16 |
| 7 | `W` | MEM/WB | 16 |
| 8 | `M` | memoria usada, desde la dirección 0 | `4 · mem_used_words` |

`M` es **siempre la última**, aunque tenga longitud 0: marca el fin del snapshot.

> [!note] Sin ACK ni NACK
> No hay tramas `K` ni `N`. Los errores viajan dentro de `S`.

## Trama `S`

| Byte | Bits | Contenido                                                                |
| ---- | ---- | ------------------------------------------------------------------------ |
| 0    | 0    | running (en la práctica siempre 0: el snapshot sale con el CPU detenido) |
| 0    | 1    | halted                                                                   |
| 0    | 2    | pipeline vacío (`!dirty \|\| halted`)                                    |
| 1    | 0–5  | errores pendientes, ver [Error Controller](error-controller.md)          |
| 2–3  |      | cero                                                                     |

## Tamaño y duración

Base: **224 bytes** (24 de headers y 200 de payload), más 4 por cada palabra de memoria usada. A 87 µs por byte son unos **19 ms** la base y hasta ~108 ms con las 256 palabras.

Un programa de N instrucciones se envía en `3 + 4N` bytes.

## Reglas para la PC

No mandar comandos hasta recibir `M`. Única excepción: `p` mientras todavía no llegó nada (ver [TUI](../TUI/tui.md)). Un `p` durante un volcado hace que el Loader borre la memoria mientras se la lee.
