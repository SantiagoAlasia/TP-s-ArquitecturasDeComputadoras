---
title: Command Decoder
date: 2026-11-28
tags: [fsm, decoder, verilog]
aliases: [Decoder, Byte Fetcher]
---

# Command Decoder

Up: [Índice](INDEX.md)

Lee bytes de la FIFO RX, interpreta el comando y emite pulsos hacia el [Program Loader](05-program-loader.md) y el [Execution Controller](06-execution-controller.md). Código: `Command_Decoder.v`.

## Estructura: dos mini-FSM

### 1. Byte Fetcher (2 estados)

Es el único que toca la FIFO RX y entrega `byte_valid` (pulso de 1 ciclo) con el byte.

| Estado | Condición | Siguiente | Salida |
|---|---|---|---|
| `F_IDLE` | `!i_rx_empty` | `F_REQ` | |
| `F_REQ` | `i_rx_done` | `F_IDLE` | `byte_valid`; `o_rx_read = !i_rx_done` |

`o_rx_read` se mantiene alto hasta que llega `done` (la FIFO solo muestrea `i_read` en `IDLE`; ver [UART core](03-uart-core.md)).

### 2. FSM de comandos (6 estados)

```mermaid
stateDiagram-v2
    [*] --> IDLE
    IDLE --> DECODE: byte_valid
    DECODE --> LEN_LO: cmd p, pulso cmd_prog
    DECODE --> EXEC: cmd c o s
    DECODE --> IDLE: byte desconocido
    EXEC --> IDLE: pulso cmd_run o cmd_step
    LEN_LO --> LEN_HI: byte_valid
    LEN_HI --> DATA: N valido
    LEN_HI --> IDLE: N invalido
    DATA --> IDLE: ultimo byte, prog_done
    LEN_LO --> IDLE: timeout
    LEN_HI --> IDLE: timeout
    DATA --> IDLE: timeout
```

| Estado | Condición | Siguiente | Salidas / acción |
|---|---|---|---|
| `IDLE` | `byte_valid` | `DECODE` | guarda el byte en `cmd` |
| `DECODE` | `cmd == 'p'` | `LEN_LO` | pulso `cmd_prog` |
| | `cmd == 'c'` o `'s'` | `EXEC` | |
| | otro | `IDLE` | se ignora el byte; pulso `error_unknown_cmd` |
| `EXEC` | siempre | `IDLE` | pulso `cmd_run` o `cmd_step` |
| `LEN_LO` | `byte_valid` | `LEN_HI` | guarda `len_lo` |
| `LEN_HI` | `byte_valid`, N válido | `DATA` | `remaining <= 4·N` |
| | `byte_valid`, N inválido | `IDLE` | no se entrega ningún byte; pulso `error_bad_len` |
| `DATA` | `byte_valid`, quedan bytes | `DATA` | pulso `ld_valid`; `remaining--` |
| | `byte_valid`, último byte | `IDLE` | `ld_valid` y pulso `prog_done` |
| `LEN_LO`, `LEN_HI`, `DATA` | timeout sin bytes | `IDLE` | aborta la carga; pulso `error_load_timeout` |

Un `byte_valid` y un timeout simultáneos se resuelven a favor del byte.

## Señales

| Señal | Dir | Destino / origen |
|---|---|---|
| `i_rx_data[7:0]`, `i_rx_empty`, `i_rx_done` | in | FIFO RX (`o_data`, `o_empty`, `o_done_read`) |
| `o_rx_read` | out | FIFO RX (`i_read`) |
| `o_cmd_prog`, `o_cmd_run`, `o_cmd_step` | out (pulsos) | Execution Controller |
| `o_ld_valid`, `o_ld_byte[7:0]`, `o_prog_done` | out | Program Loader |
| `o_error_unknown_cmd`, `o_error_bad_len`, `o_error_load_timeout` | out (pulsos) | [Error Controller](14-error-controller.md) |

Parámetros: `NB_DATA` (8), `IMEM_DEPTH`, `CLK_FREQ_HZ`, `TIMEOUT_MS` (50).

## Decisiones de diseño

- **No conoce el estado del CPU.** Si llega un `c` o `s` en un momento inadecuado, solo emite el pulso y decide el Controller. Esto desacopla ambos bloques.
- **`p` siempre es válido.** El pulso `cmd_prog` frena y resetea el CPU.
- **No lleva registro de programa válido.** Una carga rechazada (longitud inválida) o abortada (timeout) no se informa al Controller con una señal propia: el [Program Loader](05-program-loader.md) borra su bit `prog_loaded` con `cmd_prog` y no lo vuelve a activar, así que no se ejecuta nada hasta el próximo `p` completo. El Decoder solo emite el pulso de error correspondiente.
- **Un pulso de error por tipo** (en lugar de un único `error`): el [Error Controller](14-error-controller.md) tiene la tabla de bits, y los bloques no necesitan conocer la numeración.
- **No escribe en la FIFO TX.** Solo el [Serializer](07-serializer.md) escribe, así que no hay arbitraje.
- **El Decoder cuenta bytes y el Loader arma las palabras**, de modo que el Decoder no conoce el ancho de instrucción.
- **Timeout de 50 ms** entre bytes durante un `p`, para que una pérdida de bytes no cuelgue la FSM.

## Ajuste incorporado

La condición de N válido es `1 <= N <= IMEM_DEPTH - 1`, para que siempre quede lugar para un HALT que rellene el [Program Loader](05-program-loader.md). Una carga con `N = 0` o `N >= IMEM_DEPTH` se rechaza: el Decoder vuelve a `IDLE` sin entregar bytes.

## Limitación conocida

Tras `BAD_LEN` o `LOAD_TIMEOUT` el Decoder vuelve a `IDLE`, y los bytes de programa que lleguen después se interpretan como comandos: cada byte desconocido genera un `UNKNOWN_CMD`, y un byte `0x63`, `0x73` o `0x70` dentro del programa se ejecutaría como `c`, `s` o `p`. La TUI valida N antes de enviar. Para blindarlo, el Decoder puede descartar los `4·N` bytes siguientes (ver [Pendientes y riesgos](11-pendientes.md)).

Related: [Protocolo UART](02-protocolo-uart.md), [UART core](03-uart-core.md), [Program Loader](05-program-loader.md), [Execution Controller](06-execution-controller.md), [Error Controller](14-error-controller.md)
