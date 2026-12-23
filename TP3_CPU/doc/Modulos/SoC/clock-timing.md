---
title: Clock y timing
date: 2026-12-23
tags: [clock, timing, vivado]
---

# Clock y timing

Up: [Índice](../INDEX.md) · [SoC_Top](soc-top.md)

## Clocking Wizard (`clk_wiz_0`)

| Ajuste | Valor |
|---|---|
| Entrada | 100 MHz |
| `CLKFBOUT_MULT_F` | 10 (VCO a 1000 MHz) |
| `CLKOUT0_DIVIDE_F` | 20 |
| **Salida** | **50 MHz** |
| Jitter / error de fase | 151,6 ps / 98,6 ps |

El clock no se toca en la lógica: el paso a paso usa `cpu_en`.

## Reportes guardados en el repo

**100 MHz: no cumple** (WNS −0,248 ns, TNS −0,871 ns, 8 endpoints fallan)

![Timing a 100 MHz](img/TimingReport-100MHz.png)

**70 MHz: cumple** (WNS +2,074 ns)

![Timing a 70 MHz](img/TimingReport-70MHz.png)

| Objetivo | Período | WNS | Camino más largo aprox. (período − WNS) |
|---|---|---|---|
| 100 MHz | 10 ns | −0,248 ns | 10,25 ns |
| 70 MHz | 14,29 ns | +2,074 ns | 12,21 ns |

Las dos cifras difieren porque Vivado deja de optimizar cuando cumple el objetivo. No sirven como frecuencia máxima exacta.

> [!warning] El proyecto está en 50 MHz
> Hay una captura a 70 MHz, pero el IP y `CLK_FREQ_HZ` del commit documentado son de 50 MHz. Falta decidir la frecuencia final y justificarla.

## Falta para responder el enunciado

- [ ] Identificar el **camino crítico** (`report_timing -delay_type max -max_paths 10`).
- [ ] Analizar el **skew** (`report_clock_utilization` y la columna de skew de cada camino). No hay datos en el repo.
- [ ] Buscar la frecuencia óptima con varias implementaciones y anotar WNS y skew de cada una.

## Recursos

Reporte de **síntesis** del 15/12/2026, anterior al forwarding (17/12), así que hay que regenerarlo.

| Recurso | Usado | Disponible | % |
|---|---|---|---|
| Slice LUTs | 3072 | 20800 | 14,8 |
| LUT como RAM distribuida | 704 | 9600 | 7,3 |
| Registros | 1866 | 41600 | 4,5 |
| Block RAM | 0 | 50 | 0 |

No hay BRAM porque las memorias se leen de forma combinacional. El reporte no cuenta el MMCM, que se sintetiza aparte como IP.
