---
title: Núcleo UART
date: 2026-12-23
tags: [uart, fifo]
---

# Núcleo UART

Up: [Índice](../INDEX.md)

Reutilizado del TP de la ALU, con `Uart_Top` reescrito sin la interfaz de la ALU.

| Módulo | Rol |
|---|---|
| `BaudGenerator` | Tick a 16× el baud rate |
| `UartRx` | Receptor con sincronizador de 2 flops; `rx_done` solo si el stop es válido |
| `uart_tx` | Transmisor |
| `fifo` (×2) | Buffer circular de 16 bytes con FSM `IDLE/WRITE/READ` |

## La FIFO manda el diseño

Solo muestrea `i_read` e `i_write` en `IDLE`, y la escritura tiene prioridad. Por eso la señal se **mantiene en alto hasta ver `done`** y se baja en ese mismo ciclo. Lo cumplen el Byte Fetcher, el Byte Pusher y los dos arreglos de `Uart_Top`:

- **RX:** `rx_pending` retiene el pulso `rx_done` hasta que la FIFO acepta el byte.
- **TX:** un alimentador `IDLE → REQ → WAIT` pide el byte, arranca `uart_tx` al recibir `done_read` y espera a que esté ocupado.

## Baud rate

`DIVISOR = round(CLK_FREQ_HZ / (BAUD · 16))`. A 50 MHz es **27**, o sea 115741 baudios (**+0,47 %**).
