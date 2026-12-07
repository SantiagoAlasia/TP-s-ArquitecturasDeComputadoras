---
title: Error Controller
date: 2026-11-28
tags: [errores, leds, debug-unit, rtl]
aliases: [Errores, LEDs de error, error_pending]
---

# Error Controller

Up: [Índice](INDEX.md)

Reúne los errores de los demás bloques y los **informa de dos maneras**: por UART, en la trama `S` del **próximo dump**, y con los **LEDs** de la placa. No tiene FSM: es un vector de bits con dos registros.

## Idea general

- Cada bloque saca un **pulso de 1 bit por tipo de error**. Los bloques no conocen la numeración; la tabla de bits vive en este módulo y en `protocol.py` de la [TUI](09-tui.md).
- Un error **no se envía en el momento**: queda pendiente y viaja en el byte 1 de la trama `S` del siguiente snapshot. Así no hace falta una trama nueva, y no hay riesgo de intercalar un mensaje en medio de un volcado (solo el [Serializer](07-serializer.md) escribe en la FIFO TX).
- Un `c` o `s` rechazado **igual produce un dump**, así que el motivo del rechazo llega justo en la respuesta que la TUI está esperando.

## Errores (fase 1)

| Bit | Nombre | Significado | Lo detecta | Cuándo sale el pulso |
|---|---|---|---|---|
| 0 | `UNKNOWN_CMD` | Byte desconocido en modo comando | [Command Decoder](04-command-decoder.md) | En `DECODE`, con un byte distinto de `p`, `c`, `s` |
| 1 | `BAD_LEN` | Longitud de programa inválida (`N = 0` o `N >= IMEM_DEPTH`) | Decoder | En `LEN_HI` |
| 2 | `LOAD_TIMEOUT` | Timeout durante la carga de un programa | Decoder | Al vencer el timeout |
| 3 | `NO_PROGRAM` | `c` o `s` sin programa cargado | [Execution Controller](06-execution-controller.md) | En `IDLE`, con `!prog_loaded` |
| 4 | `LOADER_BUSY` | `c` o `s` con el Loader ocupado | Controller | En `IDLE`, con `prog_loaded` y `busy` |
| 5 | `PROG_IN_DUMP` | `p` recibido durante un volcado | Controller | Con `cmd_prog` en `STEP`, `DUMP` o `WAIT` |

Los pulsos del Controller salen en `IDLE`, **un ciclo antes** de `dump_req`: si salieran en `DUMP`, el Serializer ya habría capturado y el error aparecería recién en el snapshot siguiente.

`LOADER_BUSY` es prácticamente inalcanzable: `prog_loaded` solo vale 1 cuando el Loader ya terminó, así que `busy` está en 0. Queda como defensa.

## Interfaz

| Señal | Dir | Descripción |
|---|---|---|
| `i_clk`, `i_reset` | in | Clock y reset |
| `i_error_unknown_cmd`, `i_error_bad_len`, `i_error_load_timeout` | in | Pulsos del Decoder |
| `i_error_no_program`, `i_error_loader_busy`, `i_error_program_in_dump` | in | Pulsos del Controller |
| `i_dump_req` | in | El mismo pulso que ve el Serializer: indica que se capturan los errores pendientes en este ciclo |
| `i_clear` | in | Opcional (botón): apaga los LEDs |
| `o_error_flags[NB_ERROR-1:0]` | out | Errores pendientes, hacia el Serializer |
| `o_leds[NB_ERROR-1:0]` | out | Errores persistentes, hacia los LEDs |

Parámetro: `NB_ERROR` (6, fijo por la lista de errores).

## Lógica: dos registros con distinta vida

```verilog
error_pending <= (error_pending & ~{NB_ERROR{i_dump_req}}) | error_pulses;
error_leds    <= (i_clear ? {NB_ERROR{1'b0}} : error_leds) | error_pulses;
```

| Registro | Se activa | Se borra | Para qué |
|---|---|---|---|
| `error_pending` | Con cada pulso (acumula con OR) | Cuando el Serializer lo captura (`i_dump_req`) | Informar a la TUI **una sola vez** |
| `error_leds` | Con cada pulso | Con el reset o `i_clear` | Que el error se **vea** en la placa |

Si los LEDs mostraran `error_pending`, se apagarían en el primer dump y casi no se verían.

- **Acumular con OR, no con suma:** dos errores en el mismo ciclo no se pisan, y no hace falta una prioridad. Una suma corrompe los bits (un segundo pulso del bit 0 aparecería como el bit 1).
- **Un error coincidente con `dump_req`:** el Serializer captura la versión anterior; la expresión borra lo viejo y a la vez suma lo nuevo, así que el error nuevo sale en el dump siguiente.

### Ejemplo en el tiempo

| Momento | Pasa | `error_pending` | LEDs |
|---|---|---|---|
| 1 | Llega `z`: pulso `UNKNOWN_CMD` | `000001` | `000001` |
| 2 | Pasa el tiempo, nadie pide nada | `000001` (guardado) | `000001` |
| 3 | Llega `c`: `dump_req`, el Serializer captura `000001` | `000000` | `000001` |
| 4 | Otro `c`: nuevo dump | `000000` (no repite) | `000001` |

## Cómo viaja por UART

La palabra de la sección `S` queda así (little-endian: el byte 0 se envía primero):

```
bits 31:16   0
bits 15:14   0
bits 13:8    errores[5:0]   (byte 1)
bits  7:3    0
bits  2:0    flags {pipe_empty, halted, running}   (byte 0)
```

El Serializer captura `i_error_flags` en `IDLE`, en el mismo ciclo que los flags. La TUI lee `payload[1]` (ver [Protocolo UART](02-protocolo-uart.md)).

## LEDs

- Un LED por error (vector de bits): cada LED es un tipo de error, sin decodificar binario.
- Persisten hasta el reset o `i_clear`.
- `o_leds` sale por un puerto de `Debug_Unit_Top`; hay que asignarlo en el archivo de constraints, y `NB_ERROR` no puede superar los LEDs de la placa.

## Limitaciones

- **Un error que impide que haya un dump no se informa por UART:** un bucle infinito en `RUN` (sin HALT) o un `dump_done` que nunca llega. Ahí los LEDs son el único aviso, y para el bucle infinito la salida es `p`.
- **Bytes de programa interpretados como comandos:** tras `BAD_LEN` o `LOAD_TIMEOUT` el Decoder vuelve a `IDLE`, y los bytes de programa que sigan se interpretan como comandos. Cada byte desconocido genera un `UNKNOWN_CMD`, y un byte `0x63`, `0x73` o `0x70` dentro del programa se ejecutaría como `c`, `s` o `p`. La TUI valida N antes de enviar; si se quiere blindar, el Decoder puede descartar los `4·N` bytes siguientes.
- **Una ráfaga de errores iguales** se informa como uno solo (el vector no cuenta repeticiones).

Related: [Command Decoder](04-command-decoder.md), [Execution Controller](06-execution-controller.md), [Serializer](07-serializer.md), [Protocolo UART](02-protocolo-uart.md), [TUI](09-tui.md), [Registro de decisiones](10-decisiones.md)
