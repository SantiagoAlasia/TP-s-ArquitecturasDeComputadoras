---
title: TUI
date: 2026-11-28
tags: [tui, textual, python, interfaz]
aliases: [Interfaz, rvdebug, Textual]
---

# TUI

Up: [Índice](INDEX.md)

Interfaz de terminal para operar la Debug Unit, al estilo de lazygit: **una sola pantalla** con toda la información y una barra de atajos. Código en `rvdebug/` (Python, [Textual](https://textual.textualize.io/) y pyserial).

## Disposición

```
┌─ 1 Programa ─────────┐┌─ 2 Registros ──────────────────────────────────┐
│                      ││  (4 columnas x 8)                              │
│                      │├─ 3 Memoria de datos ────────┬─ 6 Errores ──────┤
│  (alto completo,     ││                             │                  │
│   sigue al PC)       │├─ 4 Pipeline (latches) ──────┴──────────────────┤
│                      ││                                                │
│                      │├─ 5 Log UART ───────────────────────────────────┤
│                      ││                                                │
└──────────────────────┘└────────────────────────────────────────────────┘
 PAUSADO ⚠ 1 error │ PC 0x0010 │ /dev/ttyUSB1 @ 115200 │ demo.asm      p Programa  c Continuo  s Paso ...
```

| Panel | Contenido |
|---|---|
| 1 Programa | Fuente del `.asm` con direcciones; marca la instrucción actual y la **etapa** (IF, ID, EX, MEM, WB) de cada una, calculada con el `pc` de cada latch. Sigue al PC si el programa es largo |
| 2 Registros | x0 a x31 en 4 columnas; resalta los que **cambiaron** respecto al snapshot anterior; `a` alterna `x1` y `ra` |
| 3 Memoria de datos | Solo el rango usado (`hwm`), 4 palabras por fila |
| 4 Pipeline | Un bloque por latch con campos con nombre |
| 5 Log UART | Bytes TX y RX, errores y avisos |
| 6 Errores | Los 6 errores de la [trama `S`](02-protocolo-uart.md) con su contador (ver abajo) |
| Barra | Estado (`PAUSADO`, `CORRIENDO`, `HALT`, `SIN CONEXIÓN`, `SIN RESPUESTA`), indicador de espera, errores, PC, puerto, archivo; atajos a la derecha |

## Panel de errores

Una línea por error, en el mismo orden de bits que el [Error Controller](14-error-controller.md) (tabla `ERRORS` en `protocol.py`):

| Marca | Significado |
|---|---|
| `●` (rojo) | Informado en el **último snapshot** |
| `○` (ámbar) | Informado antes (historial) |
| `○` (gris) | Nunca informado |

- Cada línea lleva un **contador** (`x2`): cuántos snapshots informaron ese error.
- El **borde del panel se pone rojo** cuando el último snapshot informó errores, y abajo muestra el total (`3 informados`).
- Cada error nuevo también se escribe en el log con su descripción, y la barra de estado muestra `⚠ n error(es)`.
- `x` borra el historial de la TUI. La FPGA ya borró los pendientes al informarlos; los LEDs de la placa son aparte.

## Bloqueo de comandos

La TUI no envía un comando hasta recibir la trama `M` del snapshot anterior (regla del [protocolo](02-protocolo-uart.md)), porque un `p` durante el volcado haría que el Loader borre la memoria de datos mientras se la lee.

| Fase | Cuándo | Se permite |
|---|---|---|
| libre | Sin snapshot en curso | Todo |
| esperando | Se envió `c` o `s` y no llegó ningún byte | Solo `p` |
| recibiendo | Llegó la trama `S`, falta la `M` | Nada, ni `p` |

- **`p` se permite al esperar** porque es la única salida si el programa no tiene HALT: `c` nunca terminaría y la `M` no llegaría. Enviar `p` en esa fase aborta la ejecución y deja de esperar el snapshot.
- Un comando bloqueado **no se envía**; se escribe un aviso en el log (como mucho uno cada 0,5 s).
- **Timeouts**, para que una trama perdida no deje la TUI bloqueada (constantes al inicio de `DebugApp`): `SNAPSHOT_STALL_S` = 3 s sin bytes durante un snapshot, y `RESPONSE_TIMEOUT_S` = 10 s sin respuesta a un `c` o `s` (el estado pasa a `SIN RESPUESTA`).
- La barra de estado muestra `⏳ esperando` o `⏳ recibiendo` mientras dure el bloqueo.

## Atajos

| Tecla | Acción |
|---|---|
| `p` | Abrir el buscador de `.asm` y programar |
| `c` | Modo continuo |
| `s` | Un paso |
| `Tab` o `1` a `6` | Cambiar de panel |
| `a` | Alternar nombres de registros (`x` o ABI; ver [Glosario](12-glosario.md)) |
| `l` | Mostrar u ocultar el log |
| `x` | Borrar el historial de errores |
| `q` | Salir |

## Cargar un programa

`p` abre un buscador de archivos (solo carpetas y `.asm` o `.s`). Al elegir uno: se muestra en el panel Programa, se llama a `assembler.assemble(texto)` y, si hay puerto, se envía `p + N + bytes`. También se puede pasar `--asm archivo.asm` al arrancar. El ensamblador es **solo un punto de enganche** (`assembler.py`): hoy lanza `NotImplementedError` y la TUI muestra el programa sin enviarlo.

## Estructura del código

| Archivo | Rol |
|---|---|
| `tui.py` | Aplicación Textual: paneles, atajos, buscador, tema, bloqueo de comandos, panel de errores |
| `protocol.py` | Constantes del [protocolo](02-protocolo-uart.md), parser de tramas con resincronización, tabla `LATCHES`, tabla `ERRORS` y `decode_status` |
| `link.py` | Hilo lector del puerto serie y envío de comandos |
| `assembler.py` | Gancho del ensamblador (`assemble`, `AssemblerError`) |
| `requirements.txt` | `textual`, `pyserial` |

## Paleta

Inspirada en Posting.

| Uso | Color |
|---|---|
| Fondo | `#100f21` |
| Borde sin foco | `#523564` |
| Borde con foco y puntero | `#d964b4` |
| Títulos, atajos, TX | `#d48dff` |
| OK, RX, etapas | `#3fcda7` |
| Errores, HALT | `#ff5f87` |
| Texto atenuado | `#857e8d` |

Las constantes están al principio de `tui.py`; el bloque `CSS` repite algunas como valores literales, así que un cambio de color hay que hacerlo en ambos lados. Necesita una terminal de 24 bits de color y unas **125 columnas** como mínimo (con menos, la memoria se parte en dos líneas y el final de la barra de estado se recorta).

## Cómo ejecutarla

```bash
cd ~/tp-riscv/rvdebug
python3 -m venv .venv
source .venv/bin/activate
pip install -r requirements.txt     # ojo: con -r
python tui.py                       # solo interfaz, sin puerto
python tui.py --port /dev/ttyUSB1   # con la FPGA
```

Se eligió un venv y no Docker: el acceso al puerto serie en un contenedor es incómodo (hay que pasar el dispositivo y se pierde al reconectar la FPGA) y solo hay dos dependencias. Si da `Permission denied` en el puerto: `sudo usermod -aG dialout $USER` y volver a iniciar sesión.

## Limitaciones actuales

- Las direcciones del panel Programa son una **heurística** (1 instrucción = 4 bytes). Si el ensamblador expande pseudoinstrucciones se desfasan; lo correcto es que el ensamblador devuelva el mapa dirección a línea.
- Los campos de los latches en `LATCHES` son **provisorios** hasta que el pipeline defina los suyos.
- Si se agregan errores (fase 2), hay que extender `ERRORS` en `protocol.py` y revisar el alto del panel (hoy entran 6 más la leyenda).

Related: [Protocolo UART](02-protocolo-uart.md), [Error Controller](14-error-controller.md), [Contrato con el CPU](08-contrato-cpu.md), [Pendientes y riesgos](11-pendientes.md)
