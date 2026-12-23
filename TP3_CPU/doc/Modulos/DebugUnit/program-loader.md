---
title: Program Loader
date: 2026-12-23
tags: [fsm, loader, memoria]
---

# Program Loader

Up: [Índice](../INDEX.md)

`Program_Loader.v`: dos FSM independientes disparadas por `cmd_prog`.

## FSM A: memoria de programa

```mermaid
stateDiagram-v2
    [*] --> IDLE
    IDLE --> COLLECT: cmd_prog
    COLLECT --> WRITE: cuarto byte
    WRITE --> COLLECT: no era el ultimo
    WRITE --> FILL: era el ultimo
    FILL --> IDLE: ultima direccion
```

- La palabra se arma con `word <= {byte, word[31:8]}` (llega LSB primero).
- `FILL` escribe `HALT_WORD` (`ebreak`) en todo lo que sobra, así no quedan restos del programa anterior.

## FSM B: memoria de datos

`D_IDLE → D_CLEAR`: escribe ceros en las 256 posiciones (5,1 µs a 50 MHz), en paralelo con la recepción. Así las ejecuciones son repetibles.

`cmd_prog` desde cualquier estado reinicia las dos FSM.

## Salidas de estado

| Señal | Vale 1 cuando |
|---|---|
| `o_busy` | alguna FSM no está en `IDLE` |
| `o_prog_loaded` | terminó el `FILL`; se borra con `cmd_prog` o reset |

Tras una carga abortada queda `busy = 1` y `prog_loaded = 0` hasta el próximo `p`.
