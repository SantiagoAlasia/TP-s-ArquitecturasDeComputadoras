---
title: Decisiones
date: 2026-12-23
tags: [decisiones, enunciado]
---

# Decisiones

Up: [Índice](../INDEX.md)

## Preguntas del enunciado

| Pregunta | Respuesta |
|---|---|
| ¿Vaciar la memoria de programa? | Se rellena con HALT el resto (`FILL`) |
| ¿Y los registros y el pipeline? | Sí, `cpu_rst` en cada `p` |
| ¿Y la memoria de datos? | Sí, se borra en cada `p` para que sea repetible |
| ¿Sin instrucción de parada? | El `FILL` deja un HALT; un bucle infinito se corta con `p` |
| ¿Cómo se maneja el clock? | Clock enable, nunca clock gating |
| Camino crítico, skew, frecuencia | Pendiente: ver [Clock y timing](../SoC/clock-timing.md) |

## Pipeline

| Decisión | Motivo |
|---|---|
| Saltos resueltos en EX | Una sola ALU y comparación con forwarding; cuesta 2 ciclos |
| Forwarding EX/MEM y MEM/WB, stall solo en load-use | Evita NOPs en el programa |
| Bypass WB → ID en el banco | Cubre la dependencia a 3 instrucciones |
| `ecall`/`ebreak` como HALT, frenando PC e IF/ID | El pipeline se vacía solo |
| Memorias de lectura combinacional | Una instrucción por ciclo sin etapas extra; a cambio usan LUTs y alargan caminos |
| `valid` en cada latch | La TUI distingue burbujas |

> [!note]
> Los motivos del pipeline se dedujeron del código y sus comentarios. Conviene que los revises antes del informe.

## Debug Unit y TUI

| Decisión | Motivo |
|---|---|
| Comandos mínimos `p`, `c`, `s` | Simplicidad |
| `p` siempre válido | Salida de un bucle infinito |
| Tramas con longitud; `M` al final | Resincronización y fin de snapshot |
| `c`/`s` rechazado responde snapshot | La TUI no queda esperando |
| Solo el Serializer escribe en TX | Sin arbitraje |
| Señales sostenidas hasta `done` | La FIFO solo muestrea en `IDLE` |
| Loader con dos FSM | Sin supuestos de temporización |
| Errores como vector de bits en `S` | Se acumulan sin prioridad y sin trama nueva |
| La TUI bloquea comandos hasta `M` | Evita un `p` durante un volcado |
| 115200 baudios | Snapshot de ~19 ms |

## Cambios respecto de la documentación anterior

| Tema | Antes (`doc/DebugUnit`) | Ahora (código) |
|---|---|---|
| `halt_seen` | HALT en ID | HALT en **WB** |
| `DRAIN` | 4 | **1** |
| Lectura de debug | latencia 1 (BRAM) | combinacional (`READ_LATENCY = 0`) |
| Latches | 64/133/101/101, sin `valid` | 65/134/102/102, con `valid` |
| Clock | 100 MHz | 50 MHz por Clocking Wizard |
| Snapshot base | ~220 B | 224 B |
| `K` / `N` | opcionales | no existen |
| Ensamblador | sin implementar | implementado |
| Paneles TUI | Errores = 6 | Errores = 4, Pipeline = 5, Log = 6 |
| Contrato con el CPU | borrador | implementado |
