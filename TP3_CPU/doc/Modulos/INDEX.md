---
title: TP3 RISC-V - Índice
date: 2026-12-23
tags: [indice, tp-final, riscv]
aliases: [Índice, Home, MOC]
---

# TP3 RISC-V - Índice

Documentación de `TP3_CPU` (Arquitectura de Computadoras, UNC): procesador RV32I segmentado, Debug Unit por UART, TUI en la PC y la integración `SoC_Top` con Clocking Wizard.
## Notas

**Empezar acá**
- [Arquitectura general](arquitectura.md)

**Pipeline**
- [Visión del pipeline](Pipeline/pipeline.md): datapath, instrucciones soportadas y control
- [Etapas y latches](Pipeline/etapas.md)
- [Riesgos y HALT](Pipeline/riesgos.md): forwarding, stall, saltos y parada
- [Interfaz de debug del CPU](Pipeline/interfaz-debug.md)

**Debug Unit**
- [Visión de la Debug Unit](DebugUnit/debug-unit.md)
- [Protocolo UART](DebugUnit/protocolo-uart.md)
- [Núcleo UART](DebugUnit/uart-core.md)
- [Command Decoder](DebugUnit/command-decoder.md)
- [Program Loader](DebugUnit/program-loader.md)
- [Execution Controller](DebugUnit/execution-controller.md)
- [Serializer](DebugUnit/serializer.md)
- [Error Controller](DebugUnit/error-controller.md)

**TUI**
- [TUI](TUI/tui.md)
- [Ensamblador](TUI/ensamblador.md)

**SoC**
- [SoC_Top](SoC/soc-top.md)
- [Clock y timing](SoC/clock-timing.md)

**Proyecto**
- [Verificación](Proyecto/verificacion.md)
- [Decisiones](Proyecto/decisiones.md)
- [Pendientes y hallazgos](Proyecto/pendientes.md)
- [Glosario](Proyecto/glosario.md)