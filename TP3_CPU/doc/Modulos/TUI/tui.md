---
title: TUI
date: 2026-12-23
tags: [tui, python, textual]
---

# TUI

Up: [Índice](../INDEX.md)

Interfaz de terminal de una sola pantalla (Textual + pyserial), en `TP3_CPU/TUI/`.

| Archivo | Rol |
|---|---|
| `src/tui.py` | Aplicación, paneles, atajos, bloqueo de comandos |
| `src/protocol.py` | Constantes, `FrameParser`, tablas `LATCHES` y `ERRORS` |
| `src/link.py` | Puerto serie e hilo lector |
| `src/assembler.py` | [Ensamblador](ensamblador.md) |
| `src/code_examples/` | `ejemplo_1.asm` a `ejemplo_9.asm` |

## Cómo ejecutarla

```bash
cd TP3_CPU/TUI
python3 -m venv .venv && source .venv/bin/activate
pip install -r requirements.txt
python src/tui.py                              # sin placa
python src/tui.py --port /dev/ttyUSB1          # con placa
```

Opciones: `--port`, `--baud` (115200), `--asm archivo.asm` (lo muestra, no lo envía), `--imem-depth` (256). En Linux, si falta permiso al puerto: `sudo usermod -aG dialout $USER`.

## Paneles y atajos

| N.º | Panel | Muestra |
|---|---|---|
| 1 | Programa | Listado con direcciones y la etapa de cada instrucción |
| 2 | Registros | x0–x31, resaltando los que cambiaron |
| 3 | Memoria de datos | Rango usado, 4 palabras por fila |
| 4 | Errores | Los 6 errores con contador |
| 5 | Pipeline | Campos de cada latch; marca las burbujas |
| 6 | Log UART | Tramas y avisos |

| Tecla | Acción |
|---|---|
| `p` | Elegir `.asm`, ensamblar y cargar |
| `c` / `s` | Continuo / un paso |
| `Tab`, `1`–`6` | Cambiar de panel |
| `a` | Nombres `x` o ABI |
| `l` | Mostrar u ocultar el log |
| `x` | Borrar historial de errores |
| `q` | Salir |

## Flujo de datos

```mermaid
flowchart LR
    S[Puerto serie] --> R["SerialLink._reader (hilo)"] --> P[FrameParser] --> F["DebugApp.on_frame"] --> UI[Paneles]
    K[Teclado] --> A[action_*] --> M{_may_send} --> S
```

El parser descarta bytes hasta encontrar un header válido (resincronización). La etapa de cada instrucción sale del `pc` de cada latch con `valid = 1`; IF usa el PC de la trama `C`.

## Bloqueo de comandos

| Fase | Cuándo | Se permite |
|---|---|---|
| `idle` | sin snapshot pendiente | todo |
| `waiting` | se envió `c`/`s` y no llegó `S` | solo `p` |
| `receiving` | llegó `S`, falta `M` | nada |

Timeouts: 3 s sin tramas durante un snapshot y 10 s sin respuesta (`SIN RESPUESTA`).
