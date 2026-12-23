---
title: Execution Controller
date: 2026-12-23
tags: [fsm, controller]
---

# Execution Controller

Up: [Índice](../INDEX.md)

`Execution_Controller.v` decide cuándo avanza el CPU y cuándo se saca el snapshot.

```mermaid
stateDiagram-v2
    [*] --> RESET
    RESET --> IDLE: 2 ciclos
    IDLE --> RESET: cmd_prog o prog_pending
    IDLE --> STEP: s ejecutable
    IDLE --> RUN: c ejecutable
    IDLE --> DUMP: c o s rechazado
    STEP --> DUMP
    RUN --> RESET: cmd_prog
    RUN --> DUMP: HALT drenado
    DUMP --> WAIT: dump_req
    WAIT --> IDLE: dump_done
```

"Ejecutable" = `prog_loaded && !ld_busy && !halted`.

| Salida | Definición |
|---|---|
| `o_cpu_en` | registrada: 1 en `RUN` y `STEP` |
| `o_cpu_rst` | estado `RESET` |
| `o_dump_req` | estado `DUMP` |
| flags | `{!dirty \|\| halted, halted, running}` |

## Fin de ejecución

- `halting = i_halt_seen | halt_lat`; `i_halt_seen` es `o_halt`, o sea **HALT en WB**.
- Por eso `SoC_Top` usa `DRAIN = 1`: el pipeline ya está vacío y solo se agrega un ciclo.
- `halted = (drain_cnt == DRAIN)`.

> [!bug] En paso a paso, `halted` llega un paso tarde
> Cuando un `s` lleva HALT a WB, el controller está en `DUMP` con `cpu_en = 0`, `drain_cnt` no sube y ese snapshot sale con `halted = 0`. El `s` siguiente lo marca. Ver [Pendientes](../Proyecto/pendientes.md).

## Casos especiales

- `cmd_prog` durante `STEP`, `DUMP` o `WAIT`: se recuerda en `prog_pending` y se emite `PROG_IN_DUMP`.
- `cmd_prog` durante `RUN`: va directo a `RESET`, sin snapshot.
- Un rechazo emite `NO_PROGRAM` o `LOADER_BUSY` en `IDLE`, un ciclo antes del `dump_req`, para que salga en ese mismo snapshot. Por HALT no hay error: lo indica el flag.
