---
title: Error Controller
date: 2026-12-23
tags: [errores, leds]
---

# Error Controller

Up: [Índice](../INDEX.md)

`Error_Controller.v`: sin FSM, un bit por error.

| Bit / LED | Nombre | Lo genera |
|---|---|---|
| 0 | `UNKNOWN_CMD` | Decoder |
| 1 | `BAD_LEN` | Decoder |
| 2 | `LOAD_TIMEOUT` | Decoder |
| 3 | `NO_PROGRAM` | Controller |
| 4 | `LOADER_BUSY` | Controller (prácticamente inalcanzable) |
| 5 | `PROG_IN_DUMP` | Controller |

```verilog
error_pending <= (error_pending & ~{NB_ERROR{i_dump_req}}) | error_pulses;
error_leds    <= (i_clear ? {NB_ERROR{1'b0}} : error_leds) | error_pulses;
```

- `error_pending` se informa **una vez**, en el siguiente snapshot.
- `error_leds` persiste hasta `i_clear` (botón derecho) o reset.
- Errores iguales repetidos cuentan como uno.
- Un error no se informa por UART hasta que haya un snapshot; mientras tanto solo se ve en los LEDs.
