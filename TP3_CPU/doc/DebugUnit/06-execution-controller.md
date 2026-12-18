---
title: Execution Controller
date: 2026-11-28
tags: [fsm, controller, pipeline]
aliases: [Controller, Drenaje, cpu_en]
---

# Execution Controller

Up: [Índice](INDEX.md)

Decide **cuándo avanza el CPU y cuándo se saca una foto de su estado**. Es el único bloque que maneja `cpu_en` y `cpu_rst`, y el que sabe cuándo terminó una ejecución.

## FSM (6 estados)

```mermaid
stateDiagram-v2
    [*] --> RESET
    RESET --> IDLE: 2 ciclos
    IDLE --> RESET: cmd_prog o prog_pending
    IDLE --> STEP: cmd_step, prog_ok, no halted
    IDLE --> RUN: cmd_run, prog_ok, no halted
    IDLE --> DUMP: c o s ignorado
    STEP --> DUMP
    RUN --> DUMP: drenaje completo
    RUN --> RESET: cmd_prog
    DUMP --> WAIT: pulso dump_req
    WAIT --> IDLE: dump_done
```

| Estado | Condición | Siguiente | Salidas / acción |
|---|---|---|---|
| `RESET` | pasaron `RESET_CYCLES` (2) | `IDLE` | `cpu_rst = 1`; limpia `drain_cnt`, `halt_lat`, `dirty`, `prog_pending` |
| `IDLE` | `cmd_prog` o `prog_pending` | `RESET` | |
| | `cmd_step && prog_ok && !halted` | `STEP` | |
| | `cmd_run && prog_ok && !halted` | `RUN` | |
| | `c` o `s` pero `halted`, sin programa cargado o Loader ocupado | `DUMP` | sin habilitar el CPU; pulso `NO_PROGRAM` o `LOADER_BUSY` según el caso |
| `STEP` | siempre | `DUMP` | `cpu_en = 1` durante un ciclo |
| `RUN` | `cmd_prog` | `RESET` | `cpu_en = 1`; salida de emergencia |
| | `halting && drain_cnt == DRAIN - 1` | `DUMP` | último ciclo habilitado del drenaje |
| `DUMP` | siempre | `WAIT` | pulso `dump_req` |
| `WAIT` | `dump_done` | `IDLE` | |

`prog_ok = i_prog_loaded && !i_ld_busy`. Ver [Programa válido](#programa-válido).

## El drenaje

El enunciado exige que el pipeline quede **vacío** al terminar. No alcanza con detectar HALT: hay que dejar avanzar el CPU hasta que HALT salga de WB.

- HALT se detecta en ID; le faltan EX, MEM y WB. Con el ciclo de ID, son 4 ciclos habilitados: `DRAIN = 4` (parámetro, por si cambia el pipeline).
- `drain_cnt` cuenta los ciclos habilitados desde que HALT apareció. Cuando llega a `DRAIN`, `halted = 1`.
- El Controller tiene su **propio latch** (`halt_lat`): `halting = halt_seen | halt_lat`. Así no depende de si el CPU mantiene `halt_seen` alto o solo un ciclo.
- **Un solo mecanismo para `c` y `s`.** En paso a paso, el CPU queda `halted` recién cuando el pipeline se vació, tras los pasos de drenaje; los `s` posteriores se ignoran.

Ejemplo (modo continuo, K instrucciones hasta HALT incluido): HALT llega a ID en el ciclo K + 1; los ciclos K + 1 a K + 4 son los 4 de drenaje, y el último es el que saca a HALT de WB. Después `DUMP`. La duración total en `RUN` es **K + 4** ciclos.

## Detalles de implementación

- **`cpu_en` sale de un flop**, calculado desde el estado siguiente: `cpu_en <= (state_next == RUN || state_next == STEP)`. Maneja el CE de todo el pipeline y no conviene que sea lógica combinacional larga.
- **`prog_pending`** (un flop): si `cmd_prog` llega en `STEP`, `DUMP` o `WAIT`, el pulso de un ciclo se perdería. Se recuerda y se atiende al volver a `IDLE`.
- **Flags para la trama `S`:** `halted`; `pipe_empty = !dirty || halted` (`dirty` se activa con el primer `cpu_en` tras un reset); y `running`, que hoy siempre vale 0 en lo que ve la TUI porque el snapshot solo sale con el CPU detenido.
- Mientras se envía el snapshot (`DUMP` y `WAIT`), `cpu_en = 0`.

## Decisión: `c` o `s` ignorado responde con snapshot

Si el CPU ya está en HALT, no hay programa cargado o el Loader está ocupado, y llega un `c` o `s`, el Controller hace igual un `DUMP` sin habilitar el CPU. La TUI recibe un snapshot y sabe por qué no avanzó (`halted = 1` si fue por HALT, o el error `NO_PROGRAM` en la trama `S`), sin agregar comandos ni respuestas nuevas. Para volver a ejecutar el mismo programa hay que reenviar `p` (~1,3 ms a 115200). Si resulta incómodo, un comando `x` (reset sin recargar) encaja sin tocar nada de lo anterior.

## Programa válido

El Controller recibe del [Program Loader](05-program-loader.md) el bit `prog_loaded` (hay un programa completo) y `busy` (el Loader está trabajando):

- **Antes del primer `p`:** `prog_loaded = 0`, así que `c` y `s` no ejecutan; el snapshot informa `NO_PROGRAM`.
- **Carga en curso:** `prog_loaded = 0` (se borra con `cmd_prog`), no se ejecuta.
- **Carga rechazada o abortada** (longitud inválida, timeout): `prog_loaded` queda en 0 hasta el próximo `p` completo.
- **Carga completa:** `prog_loaded = 1` y `busy = 0`: se puede ejecutar.

## Errores que genera

Tres pulsos de 1 bit hacia el [Error Controller](14-error-controller.md):

| Error | Condición |
|---|---|
| `NO_PROGRAM` | En `IDLE`, `c` o `s` con `!prog_loaded` |
| `LOADER_BUSY` | En `IDLE`, `c` o `s` con `prog_loaded` pero el Loader ocupado (prácticamente inalcanzable) |
| `PROG_IN_DUMP` | `cmd_prog` en `STEP`, `DUMP` o `WAIT` (la misma condición que activa `prog_pending`) |

Los dos primeros salen en `IDLE`, un ciclo antes de `dump_req`, para que el Serializer los capture en ese mismo snapshot.

## Limitaciones conocidas

- **`p` durante un volcado:** el Loader empezaría a borrar la memoria de datos mientras se la lee, y el final del volcado saldría con ceros. No hay control de flujo en la UART, así que se resuelve por protocolo: la TUI no manda comandos hasta recibir la trama `M` (ver [Protocolo UART](02-protocolo-uart.md)). `prog_pending` garantiza que el CPU se resetee después, y se informa `PROG_IN_DUMP` en el snapshot siguiente.
- **Si `dump_done` nunca llegara**, `WAIT` quedaría colgado. Es un error de integración, no un caso de uso; no se agregó timeout.

## Requisitos sobre el CPU

Ver el detalle en [Contrato con el CPU](08-contrato-cpu.md).

1. Después de HALT no se ejecuta nada: el PC se congela y lo que entra detrás son burbujas que no escriben registros ni memoria.
2. `cpu_en` apaga todo, incluidos los write-enable del regfile y de la memoria de datos.
3. Los puertos de lectura de debug funcionan con `cpu_en = 0`.
4. `cpu_rst` es síncrono y deja en cero PC, latches, registros y el contador de memoria usada.

Related: [Command Decoder](04-command-decoder.md), [Program Loader](05-program-loader.md), [Serializer](07-serializer.md), [Error Controller](14-error-controller.md), [Contrato con el CPU](08-contrato-cpu.md)
