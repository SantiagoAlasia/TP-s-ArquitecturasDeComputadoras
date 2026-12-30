---
title: Visión de la Debug Unit
date: 2026-12-23
tags: [debug-unit, rtl]
aliases: [Debug_Unit_Top]
---

# Visión de la Debug Unit

Up: [Índice](../INDEX.md)

`Debug_Unit_Top` (`Debug_Unit.v`) contiene la UART y todos los bloques de debug. Hacia afuera tiene los pines serie, los LEDs, el botón `i_clear` y la [interfaz con el CPU](../Pipeline/interfaz-debug.md).

```mermaid
flowchart TB
    UART["Uart_Top"]
    DEC["Command_Decoder"]
    LDR["Program_Loader"]
    CTL["Execution_Controller"]
    SER["Serializer"]
    ERR["Error_Controller"]
    CPU[("Pipeline")]
    UART -->|FIFO RX| DEC
    DEC -->|cmd_prog, bytes| LDR
    DEC -->|cmd_prog, cmd_run, cmd_step| CTL
    LDR -->|prog_loaded, busy| CTL
    LDR -->|imem, dmem| CPU
    CTL -->|cpu_en, cpu_rst| CPU
    CPU -->|halt| CTL
    CTL -->|dump_req| SER
    SER -->|dump_done| CTL
    CPU -->|estado| SER
    SER -->|FIFO TX| UART
    DEC -->|errores| ERR
    CTL -->|errores| ERR
    ERR -->|error_flags| SER
```

| Bloque | Responsabilidad | Regla clave |
|---|---|---|
| [Uart_Top](uart-core.md) | Bytes serie con FIFOs | Handshake hasta `done` |
| [Command Decoder](command-decoder.md) | Interpreta `p`, `c`, `s` | No conoce el estado del CPU |
| [Program Loader](program-loader.md) | Escribe y limpia las memorias | Dos FSM en paralelo |
| [Execution Controller](execution-controller.md) | `cpu_en`, `cpu_rst`, fin de ejecución | Único dueño de `cpu_en` |
| [Serializer](serializer.md) | Arma el snapshot | Único que escribe en la FIFO TX |
| [Error Controller](error-controller.md) | Acumula errores | Trama `S` y LEDs |

## Parámetros

| Parámetro                     | Default del módulo | Valor desde `SoC_Top` |
| ----------------------------- | ------------------ | --------------------- |
| `CLK_FREQ_HZ`                 | 100 MHz            | **70 MHz**            |
| `BAUD_RATE`                   | 115200             | 115200                |
| `IMEM_DEPTH`, `DMEM_DEPTH`    | 256                | 256                   |
| `HALT_WORD`                   | `0x00100073`       | (default)             |
| `TIMEOUT_MS`                  | 50                 | 50                    |
| `DRAIN`                       | 4                  | **1**                 |
| `RESET_CYCLES`                | 2                  | (default)             |
| `READ_LATENCY`                | 1                  | **0**                 |
| `W_IF_ID/ID_EX/EX_MEM/MEM_WB` | 64/133/101/101     | **65/134/102/102**    |
| `N_DIR` (FIFOs)               | 16                 | 16                    |
| `NB_ERROR`                    | 6                  | 6                     |

Los defaults del módulo quedaron de una versión anterior: el sistema real usa los de la tercera columna.
