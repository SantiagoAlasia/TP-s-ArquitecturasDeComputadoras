---
title: Arquitectura general
date: 2026-12-23
tags: [arquitectura]
---

# Arquitectura general

Up: [Índice](INDEX.md)

## Qué pide el enunciado

- Programar y reprogramar el procesador **por UART, sin resintetizar**.
- **No intervenir el clock**: el paso a paso se hace con *clock enable*.
- Enviar a la PC los **32 registros**, los **latches intermedios** y la **memoria de datos usada**.
- Modo **continuo** y modo **paso a paso**; en ambos el pipeline queda vacío al terminar.
- Instrucción **HALT** y ensamblador propio.

## Bloques

```mermaid
flowchart LR
    TUI["TUI + ensamblador<br/>(PC, Python)"]
    subgraph SOC["SoC_Top (FPGA Basys 3)"]
        CW["clk_wiz_0<br/>100 → 70 MHz"]
        DU["Debug_Unit_Top"]
        CPU["Pipeline RV32I"]
        CW -->|clk| DU
        CW -->|clk| CPU
        DU -->|cpu_en, cpu_rst, escritura de memorias| CPU
        CPU -->|halt, registros, latches, memoria| DU
    end
    TUI <-->|UART 115200| DU
```

| Parte | Carpeta / archivo | Nota |
|---|---|---|
| Pipeline | `TP3/TP3.srcs/sources_1/new/Pipeline.v` y etapas | [Pipeline](Pipeline/pipeline.md) |
| Debug Unit | `Debug_Unit.v` y bloques | [Debug Unit](DebugUnit/debug-unit.md) |
| Integración | `SoC_Top.v`, `SoC_Const.xdc`, IP `clk_wiz_0` | [SoC_Top](SoC/soc-top.md) |
| PC | `TUI/src/` | [TUI](TUI/tui.md) |

## Ciclo de uso

1. En la TUI se elige un `.asm`; se ensambla y se envía con `p`.
2. La Debug Unit resetea el CPU, carga la memoria de programa, rellena con HALT y borra la memoria de datos.
3. `c` ejecuta hasta HALT; `s` avanza un ciclo.
4. Después de cada `c` o `s`, el CPU queda congelado y se envía un **snapshot** completo.

Como el CPU está congelado (`cpu_en = 0`) mientras se transmite, todos los datos de un snapshot son coherentes entre sí.
