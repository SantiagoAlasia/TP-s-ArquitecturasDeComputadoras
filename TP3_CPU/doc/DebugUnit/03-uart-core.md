---
title: UART core reutilizado
date: 2026-11-21
tags: [uart, fifo, verilog]
aliases: [UART, FIFO, Uart_Top]
---

# UART core reutilizado

Up: [Índice](INDEX.md)

Se reaprovecha la UART desarrollada en el TP anterior (ALU por UART).
10-decisiones
## Qué se reutiliza y qué se reemplaza

| Módulo | Estado | Nota |
|---|---|---|
| `Baud_Rate_Generator.v` | reutilizado | Genera el tick de muestreo |
| `Uart_Rx.v` | reutilizado | Entrega `rx_done` como pulso de 1 ciclo |
| `Uart_Tx.v` | reutilizado | Se dispara con `tx_start` |
| `Fifo.v` (RX y TX) | reutilizado | Ver el comportamiento de abajo |
| `Interface.v` | **reemplazado** | Estaba atado a la ALU (opcode + A + B); lo sustituyen los bloques de la Debug Unit |
| `Uart_Top.v` | **reescrito** | Ahora es solo el núcleo UART (Baud, Rx, Tx y las dos FIFOs), con las FIFOs expuestas hacia [Command Decoder](04-command-decoder.md) y [Serializer](07-serializer.md). Lo instancia `Debug_Unit_Top` |

## Comportamiento de la FIFO (importante)

- `i_read` y `i_write` se **muestrean solo en el estado `IDLE`** de su FSM interna. Una lectura o escritura que llega mientras la FIFO está en otro estado se descarta.
- En `IDLE`, si coinciden, la **escritura tiene prioridad** sobre la lectura.
- La lectura toma 2 ciclos: la FSM pasa por `READ`, y `o_done_read` sube un ciclo **después**, con el dato ya estable en `o_data`.

Consecuencias para el diseño:

- El **Byte Fetcher** del Decoder mantiene `o_rx_read` alto hasta ver `done`, y lo baja combinacionalmente en ese ciclo para no disparar una segunda lectura. Ver [Command Decoder](04-command-decoder.md).
- El **Byte Pusher** del Serializer hace lo mismo con la escritura, usando `o_done_write`. Ver [Serializer](07-serializer.md).

## Interfaz de `Uart_Top`

| Puerto | Dir | Descripción |
|---|---|---|
| `i_clk`, `i_reset` | in | Clock y reset |
| `i_rx` / `o_tx` | in / out | Pines serie |
| `i_read_fifo_rx` | in | Pedido de lectura de la FIFO RX (lo maneja el [Command Decoder](04-command-decoder.md)) |
| `o_data_rx[NB_DATA-1:0]` | out | Byte leído de la FIFO RX |
| `o_fifo_rx_empty` | out | FIFO RX vacía |
| `o_read_done` | out | Lectura de la FIFO RX lista (el dato en `o_data_rx` ya es válido) |
| `i_write_fifo_tx`, `i_data_tx[NB_DATA-1:0]` | in | Pedido de escritura y dato para la FIFO TX (lo maneja el [Serializer](07-serializer.md)) |
| `o_fifo_tx_full` | out | FIFO TX llena |
| `o_write_done` | out | Escritura en la FIFO TX lista |

Parámetros: `CLK_FREQ_HZ`, `BAUD_RATE` (115200), `OVERSAMPLING` (16), `NB_DATA` (8), `NS_TICKS` (16, ticks del stop) y `N_DIR` (tamaño de las FIFOs, potencia de 2).

**Protocolo de uso de las FIFOs:** la señal de lectura o de escritura se **mantiene en alto hasta ver el `done`** y se baja en ese mismo ciclo. Si queda en alto un ciclo más, la FIFO inicia una segunda operación.

## Pérdida de bytes: cómo se resuelve en `Uart_Top`

El `Uart_Top` original tenía dos puntos débiles por el comportamiento de la FIFO (solo muestrea `i_read` y `i_write` en `IDLE`, y da prioridad a la escritura):

- **RX:** `rx_done` es un pulso de un ciclo conectado directo a `i_write`. Si coincidía con el estado `READ` de la FIFO, el byte se perdía. **Solución:** el pulso se retiene en un registro `rx_pending` hasta que la FIFO confirma con `o_done_write`; la escritura se baja combinacionalmente en ese ciclo para no duplicarla.
- **TX:** el arranque de cada byte usaba un pulso por flanco (`read_pulse = cond && !cond_prev`). Si la FIFO estaba en otro estado en ese ciclo (por ejemplo escribiendo, porque la escritura tiene prioridad), la lectura se perdía y `cond` quedaba en 1 sin un nuevo flanco: la transmisión se trababa. **Solución:** un alimentador de 3 estados (`IDLE`, `REQ`, `WAIT`) que mantiene `i_read` hasta `done_read` y arranca `uart_tx` en ese momento; `WAIT` espera a que `uart_tx` pase a ocupado para no disparar una segunda lectura.  (FSM Interna que busca mantener la FIFO TX vacia)

Ambas soluciones siguen el mismo patrón que el Byte Fetcher y el Byte Pusher: **mantener la señal hasta recibir el `done`**.

## Velocidad (baud rate)

El TP anterior usaba 19200 baudios. Para la Debug Unit se recomienda **115200**, porque un snapshot de ~220 bytes tarda ~100 ms a 19200 y ~19 ms a 115200. El generador calcula el divisor a partir del parámetro `CLK_FREQ_HZ`. Con un clock de **100 MHz** el divisor es 54 y el baud real es 115 740, un **error de +0,47 %**, perfectamente aceptable. Si la placa usa otra frecuencia, hay que recalcularlo.

Related: [Command Decoder](04-command-decoder.md), [Serializer](07-serializer.md), [Protocolo UART](02-protocolo-uart.md), [Módulos RTL](13-rtl-modulos.md)
