---
title: Serializer
date: 2026-12-23
tags: [fsm, serializer, snapshot]
---

# Serializer

Up: [Índice](../INDEX.md)

`Serializer.v` convierte el estado congelado en las 8 tramas del [protocolo](protocolo-uart.md).

```mermaid
stateDiagram-v2
    [*] --> IDLE
    IDLE --> HDR: dump_req
    HDR --> LEN_LO
    LEN_LO --> LEN_HI
    LEN_HI --> FETCH: hay palabras
    LEN_HI --> NEXT_SEC: longitud 0
    FETCH --> SEND
    SEND --> FETCH: otra palabra
    SEND --> NEXT_SEC: ultima palabra
    NEXT_SEC --> HDR: seccion menor a 7
    NEXT_SEC --> DONE: seccion 7
    DONE --> IDLE: dump_done
```

- En `IDLE` captura flags, errores y `mem_used_words`, así la longitud de `M` queda fija. El resto se lee en vivo.
- `rf_addr` y `dm_addr` salen de `word_idx`. Con `READ_LATENCY = 0`, `FETCH` dura un ciclo.
- Los latches se rellenan con ceros hasta múltiplo de 32 bits.
- **Byte Pusher** (`P_IDLE`, `P_REQ`): escribe en la FIFO TX y sostiene la señal hasta `done_write`. Si la FIFO se llena, todo el Serializer espera (contrapresión).
