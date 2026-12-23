---
title: Command Decoder
date: 2026-12-23
tags: [fsm, decoder]
---

# Command Decoder

Up: [Índice](../INDEX.md)

`Command_Decoder.v`: dos FSM.

**Byte Fetcher** (`F_IDLE`, `F_REQ`): único que lee la FIFO RX; entrega `byte_valid`.

**FSM de comandos:**

```mermaid
stateDiagram-v2
    [*] --> IDLE
    IDLE --> DECODE: byte_valid
    DECODE --> LEN_LO: p / cmd_prog
    DECODE --> EXEC: c o s
    DECODE --> IDLE: otro / unknown_cmd
    EXEC --> IDLE: cmd_run o cmd_step
    LEN_LO --> LEN_HI: byte_valid
    LEN_HI --> DATA: N valido
    LEN_HI --> IDLE: N invalido / bad_len
    DATA --> IDLE: ultimo byte / prog_done
    LEN_LO --> IDLE: timeout
    LEN_HI --> IDLE: timeout
    DATA --> IDLE: timeout
```

- `cmd_prog` sale en `DECODE`, **antes de conocer N**: una carga rechazada ya reseteó el CPU e invalidó el programa anterior.
- En `DATA`, cada byte genera `ld_valid`; `remaining` arranca en `4·N`.
- Timeout: `CLK_FREQ_HZ/1000 · 50` ciclos (2,5 M a 50 MHz). Si coincide con un byte, gana el byte.

> [!warning] Limitación
> Tras `BAD_LEN` o `LOAD_TIMEOUT`, los bytes de programa que sigan se leen como comandos. Un `0x63`, `0x73` o `0x70` se ejecutaría. La TUI valida N antes de enviar.
