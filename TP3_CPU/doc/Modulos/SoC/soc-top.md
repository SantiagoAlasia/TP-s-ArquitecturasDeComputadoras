---
title: SoC_Top
date: 2026-12-23
tags: [soc, integracion, fpga]
---

# SoC_Top

Up: [Índice](../INDEX.md)

`SoC_Top.v` es el módulo más alto: Clocking Wizard + reset + [Debug Unit](../DebugUnit/debug-unit.md) + [Pipeline](../Pipeline/pipeline.md).

```mermaid
flowchart LR
    CLK["i_clk 100 MHz (W5)"] --> CW[clk_wiz_0]
    BTN["i_reset (btnC)"] --> CW
    BTN --> RS["reset_sync (2 FF)"]
    CW -->|locked| RS
    CW -->|clk 70 MHz| DU[Debug_Unit_Top]
    CW -->|clk 70 MHz| P[Pipeline]
    RS -->|reset_sys| DU
    DU -->|cpu_en, cpu_rst| P
```

## Puertos y pines (Basys 3)

| Puerto | Pin | Elemento |
|---|---|---|
| `i_clk` | W5 | oscilador de 100 MHz |
| `i_reset` | U18 | botón central |
| `i_clear` | T17 | botón derecho: apaga los LEDs |
| `i_rx` / `o_tx` | B18 / A18 | puente USB-UART |
| `o_leds[5:0]` | U16, E19, U19, V19, W18, U15 | un LED por error |

## Reset: dos niveles

| Señal | Origen | Afecta |
|---|---|---|
| `reset_sys` | `i_reset \| ~locked`, sincronizado con 2 flops | toda la Debug Unit |
| `cpu_rst` | Execution Controller | solo el pipeline |

`reset_sys` hace que el Controller arranque en `RESET`, así que también resetea el CPU. `reset_sync` se inicializa en `11`: el sistema nace en reset.

## Parámetros que fija

| Parámetro      | Valor             | Motivo                                            |
| -------------- | ----------------- | ------------------------------------------------- |
| `CLK_FREQ_HZ`  | 70 000 000        | salida del Clocking Wizard                        |
| `DRAIN`        | 1                 | `o_halt` llega con HALT en WB                     |
| `READ_LATENCY` | 0                 | registros y memoria se leen combinacionalmente    |
| `W_*`          | 65, 134, 102, 102 | [buses de latches](../Pipeline/interfaz-debug.md) |

> [!important] Si cambia la frecuencia
> `CLK_FREQ_HZ` **no** se deduce del Clocking Wizard. Hay que cambiar el IP y el parámetro juntos, o se rompen el baud rate y el timeout.
