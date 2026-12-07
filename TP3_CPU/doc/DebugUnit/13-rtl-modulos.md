---
title: Módulos RTL
date: 2026-11-28
tags: [rtl, verilog, jerarquia]
aliases: [Debug_Unit_Top, Jerarquía RTL]
---

# Módulos RTL

Up: [Índice](INDEX.md)

Código Verilog de la Debug Unit. `Debug_Unit_Top` (archivo `Debug_Unit.v`) es el **módulo más alto**: contiene la UART y todos los bloques de debug.

## Jerarquía

```
Debug_Unit_Top
 |- Uart_Top              BaudGenerator, UartRx, FIFO RX, FIFO TX, uart_tx
 |- Command_Decoder       Byte Fetcher + FSM de comandos (p, c, s)
 |- Program_Loader        carga imem, FILL con HALT, CLEAR de dmem
 |- Execution_Controller  cpu_en / cpu_rst, drenaje, pide el snapshot
 |- Serializer            arma el snapshot, Byte Pusher hacia la FIFO TX
 `- Error_Controller      reúne los errores: byte 1 de la trama S y LEDs
```

Hacia afuera, `Debug_Unit_Top` solo expone los pines `i_rx` y `o_tx`, los LEDs de error (`o_leds`) y el [contrato con el CPU](08-contrato-cpu.md).

## Archivos

| Archivo | Módulo | Rol | Nota detallada |
|---|---|---|---|
| `Debug_Unit.v` | `Debug_Unit_Top` | Módulo más alto; solo conecta | Esta nota |
| `Uart_Top.v` | `Uart_Top` | Núcleo UART con `rx_pending` y alimentador de TX | [UART core](03-uart-core.md) |
| `Command_Decoder.v` | `Command_Decoder` | Interpreta `p`, `c`, `s` | [Command Decoder](04-command-decoder.md) |
| `Program_Loader.v` | `Program_Loader` | Escribe memorias y las deja limpias | [Program Loader](05-program-loader.md) |
| `Execution_Controller.v` | `Execution_Controller` | Maneja `cpu_en` y `cpu_rst` | [Execution Controller](06-execution-controller.md) |
| `Serializer.v` | `Serializer` | Envía el snapshot | [Serializer](07-serializer.md) |
| `Error_Controller.v` | `Error_Controller` | Errores: byte 1 de la trama `S` y LEDs | [Error Controller](14-error-controller.md) |
| `Baud_Rate_Generator.v`, `Uart_Rx.v`, `Uart_Tx.v`, `Fifo.v` | `BaudGenerator`, `UartRx`, `uart_tx`, `fifo` | Núcleo del TP anterior | [UART core](03-uart-core.md) |

## Parámetros de `Debug_Unit_Top`

| Parámetro | Valor por defecto | Nota |
|---|---|---|
| `CLK_FREQ_HZ` | 100 000 000 | Frecuencia real del clock |
| `BAUD_RATE` | 115 200 | A 100 MHz: divisor 54, baud real 115 740 (error +0,47 %) |
| `OVERSAMPLING` | 16 | Ticks por bit |
| `NS_TICKS` | 16 | Ticks del stop |
| `N_DIR` | 16 | Tamaño de las FIFOs (potencia de 2) |
| `IMEM_DEPTH`, `DMEM_DEPTH` | 256 | Potencias de 2. N válido de un programa: 1 a `IMEM_DEPTH - 1` |
| `HALT_WORD` | `32'h00100073` | `ebreak`; debe coincidir con el CPU y el ensamblador |
| `TIMEOUT_MS` | 50 | Máximo entre bytes durante un `p` |
| `DRAIN` | 4 | Ciclos para sacar HALT del pipeline (ID a WB) |
| `RESET_CYCLES` | 2 | Duración del reset del CPU |
| `W_IF_ID`, `W_ID_EX`, `W_EX_MEM`, `W_MEM_WB` | 64, 133, 101, 101 | Anchos reales de los latches del pipeline |
| `READ_LATENCY` | 1 | 0 si el regfile y la memoria se leen combinacionalmente |
| `NB_ERROR` | 6 | Cantidad de errores (bits de la trama `S` y LEDs) |
| `IMEM_AW`, `DMEM_AW` | `$clog2(...)` | Derivados; no sobrescribir |

## Flujo de ejemplo

**Programar** (`p`, N y los bytes del programa):

1. `UartRx` deserializa cada byte; `rx_pending` lo retiene hasta que la FIFO RX lo acepta.
2. El Byte Fetcher del Decoder lee la FIFO. La FSM decodifica `p`: emite `cmd_prog`, lee N (2 bytes) y entrega cada byte con `ld_valid`.
3. `cmd_prog` llega a dos bloques: el Controller pasa a `RESET` (2 ciclos con `cpu_rst`), y el Loader arranca `CLEAR` (memoria de datos en cero) y `COLLECT`.
4. El Loader arma una palabra cada 4 bytes y la escribe en la memoria de programa. Con el último byte (`prog_done`) pasa a `FILL`, que rellena el resto con HALT. Al terminar, `busy` baja, `prog_loaded` pasa a 1 y el sistema queda listo.

**Ejecutar** (`c`):

1. El Decoder emite `cmd_run`. El Controller, si hay un programa cargado (`prog_loaded`), el Loader está libre y el CPU no está en HALT, pasa a `RUN` y pone `cpu_en = 1`. Si no puede ejecutar, hace igual un `DUMP` y emite el pulso de error (`NO_PROGRAM`).
2. Al detectar HALT en ID, cuenta 4 ciclos habilitados de drenaje y pasa a `DUMP`: `cpu_en = 0` y pulso `dump_req`.
3. El Serializer captura los flags, los errores pendientes y recorre las 8 secciones `S C R I D E W M`. Cada byte pasa por el Byte Pusher a la FIFO TX; el alimentador de TX lo toma y `uart_tx` lo envía a la PC.
4. Al terminar emite `dump_done` y el Controller vuelve a `IDLE`.

Related: [Arquitectura general](01-arquitectura.md), [Error Controller](14-error-controller.md), [Contrato con el CPU](08-contrato-cpu.md), [Registro de decisiones](10-decisiones.md), [Pendientes y riesgos](11-pendientes.md)
