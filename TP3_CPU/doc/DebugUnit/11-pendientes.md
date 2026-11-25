---
title: Pendientes y riesgos
date: 2026-11-21
tags: [pendientes, riesgos, todo]
aliases: [TODO, Riesgos]
---

# Pendientes y riesgos

Up: [Índice](INDEX.md)

## Pendientes

### Debug Unit

- [x] [Command Decoder](04-command-decoder.md): N válido `<= IMEM_DEPTH - 1`.
- [x] Verilog del [Program Loader](05-program-loader.md) (dos FSM).
- [x] Verilog del [Execution Controller](06-execution-controller.md), con drenaje.
- [x] Verilog del [Serializer](07-serializer.md) con el Byte Pusher.
- [x] `Uart_Top.v` reescrito y `Debug_Unit_Top` como módulo más alto (ver [Módulos RTL](13-rtl-modulos.md)).
- [x] Decidir cómo evitar que `c` o `s` ejecuten antes del primer `p` (ver [Execution Controller](06-execution-controller.md)).

- [ ] Sintetizar en Vivado y revisar advertencias y timing.
- [ ] Decidir si se agregan las respuestas `K` y `N` (hoy opcionales).

### Con el pipeline

- [ ] Acordar el [Contrato con el CPU](08-contrato-cpu.md): señales, orden de campos de los latches, `pc` en cada latch, puertos de debug.

- [ ] Fijar `IMEM_DEPTH` y `DMEM_DEPTH`.
- [ ] Fijar `HALT_WORD` (propuesta: `ebreak`, `0x00100073`) en el CPU, el Loader y el ensamblador.
- [ ] Confirmar que el pipeline hace *squash* después de HALT y que los puertos de lectura funcionan con `cpu_en = 0`.
- [ ] Integrar `Debug_Unit_Top` con el pipeline real.

### TUI

- [ ] Bloquear el envío de comandos hasta recibir la trama `M`.
- [ ] Implementar el ensamblador (`assembler.py`) con soporte de nombres `x` y ABI, y que devuelva el mapa dirección a línea.

- [ ] Ajustar la tabla `LATCHES` cuando el pipeline defina sus latches.
- [ ] Probar con la FPGA real.

### Integración (enunciado)

- [ ] **Camino crítico** del sistema, **skew** y sus consecuencias.
- [ ] Si hay skew: frecuencia óptima de funcionamiento, métricas con las herramientas de Vivado, y aplicarla (por ejemplo con Clock Wizard, sin intervenir el clock en la lógica).
- [ ] Confirmar la frecuencia real del clock de la placa para el baud rate (a 100 MHz el error es +0,47 %).
- [ ] Documentar y responder las preguntas del enunciado en el informe final.

## Riesgos conocidos

| Riesgo                                                       | Efecto                                                                                       | Mitigación                                                                                                                        |
| ------------------------------------------------------------ | -------------------------------------------------------------------------------------------- | --------------------------------------------------------------------------------------------------------------------------------- |
| Bytes perdidos o TX trabada por el comportamiento de la FIFO | Se perdía un byte o se trababa la transmisión                                                | **Resuelto** en `Uart_Top` con `rx_pending` y el alimentador de TX. Ver [UART core](03-uart-core.md)                              |
| `p` durante un volcado                                       | El final del snapshot sale con ceros                                                         | La TUI no manda comandos hasta recibir `M` (D33)                                                                                  |
| El pipeline no congela el PC tras HALT                       | El drenaje ejecuta instrucciones posteriores                                                 | Pedirlo en el contrato; el Controller no puede corregirlo                                                                         |
| `hwm` llevado al tope por el stack                           | Se pierde el beneficio de volcar solo lo usado                                               | Mapa de bits por palabra. Ver [Registro de decisiones](10-decisiones.md)                                                          |
| Direcciones del panel Programa por heurística                | Desfase con pseudoinstrucciones                                                              | Mapa dirección a línea desde el ensamblador                                                                                       |
| `c` o `s` antes del primer `p`                               | Ejecuta el contenido inicial de la memoria de programa; sin HALT, corre hasta recibir un `p` | Inicializar la memoria con HALT, o un bit "programa cargado" en el Loader. Ver [Execution Controller](06-execution-controller.md) |
| `dump_done` que nunca llega                                  | `WAIT` colgado                                                                               | Error de integración; no se agregó timeout                                                                                        |
| Latches con ancho cambiante                                  | Parser de la TUI desactualizado                                                              | Tabla `LATCHES` configurable (D30)                                                                                                |

## Posibles mejoras futuras

- Comando `x` (reset sin recargar el programa), si resulta incómodo reenviar `p`.
- Volcados durante la ejecución, con el flag `running`.
- Mapa de bits de memoria usada.
- Velocidades de UART mayores (230400) si el paso a paso se siente lento.

Related: [Registro de decisiones](10-decisiones.md), [Contrato con el CPU](08-contrato-cpu.md), [TUI](09-tui.md), [Arquitectura general](01-arquitectura.md)
