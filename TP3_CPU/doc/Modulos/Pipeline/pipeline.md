---
title: Visión del pipeline
date: 2026-12-23
tags: [pipeline, riscv, verilog]
---

# Visión del pipeline

Up: [Índice](../INDEX.md)

`Pipeline.v` es un RV32I (subconjunto) de 5 etapas: **IF, ID, EX, MEM, WB**. Tiene forwarding hacia EX, stall por load-use y saltos resueltos en EX.

```mermaid
flowchart LR
    IF["IF<br/>PC + IMEM"] --> L1[/IF_ID/] --> ID["ID<br/>Control, RegFile, Inmediato"] --> L2[/ID_EX/] --> EX["EX<br/>ALU y saltos"] --> L3[/EX_MEM/] --> MEM["MEM<br/>DMEM"] --> L4[/MEM_WB/] --> WB["WB"]
    WB -->|rd, dato| ID
    EX -->|salto tomado, destino| IF
    L3 -.forwarding.-> EX
    WB -.forwarding.-> EX
    HDU["Hazard_Detection_Unit"] -.stall.-> IF
    HDU -.stall.-> L1
    HDU -.burbuja.-> L2
```

## Módulos

| Módulo                                                                       | Etapa   | Rol                                                    |
| ---------------------------------------------------------------------------- | ------- | ------------------------------------------------------ |
| `Instruction_Fetch`, `Instruction_Memory`                                    | IF      | PC y memoria de programa (256 palabras)                |
| `IF_ID`, `ID_EX`, `EX_MEM`, `MEM_WB`                                         | latches | Construidos sobre `Registro` (reset síncrono + enable) |
| `Instruction_Decode`, `Control_Unit`, `Register_File`, `Immediate_Generator` | ID      | Decodificación                                         |
| `Execute`, `ALU_Control`, `ALU_Core`                                         | EX      | Operación y saltos                                     |
| `Memory_Access`, `Data_Memory`                                               | MEM     | Loads y stores (256 palabras)                          |
| `Forwarding_Unit`, `Hazard_Detection_Unit`                                   | control | Ver [Riesgos y HALT](riesgos.md)                       |

Parámetros: `NB_IMEM_ADDR = 8` y `NB_DMEM_ADDR = 8` (1 KiB cada memoria).

## Instrucciones soportadas

| Formato | Instrucciones | Opcode |
|---|---|---|
| R | `add sub sll srl sra and or xor slt sltu` | `0110011` |
| I (ALU) | `addi andi ori xori slti sltiu slli srli srai` | `0010011` |
| I (load) | `lb lh lw lbu lhu` | `0000011` |
| I | `jalr` | `1100111` |
| S | `sb sh sw` | `0100011` |
| B | `beq bne` | `1100011` |
| U | `lui` | `0110111` |
| J | `jal` | `1101111` |
| SYSTEM | `ecall`, `ebreak` = **HALT** | `1110011` |

> [!warning] Fuera del subconjunto
> Un opcode desconocido (por ejemplo `auipc`) se ejecuta como NOP. En los branches solo se mira `funct3[0]`, así que `blt`, `bge`, etc. se comportarían como `beq`/`bne`. El ensamblador no los emite; solo podrían entrar con `.word`.

## Señales de control (`Control_Unit`)

| Instrucción | reg_write | mem_write | mem_to_reg | alu_src | alu_op | otra |
|---|---|---|---|---|---|---|
| R | 1 | 0 | 0 | 0 | `10` | |
| I ALU | 1 | 0 | 0 | 1 | `11` | |
| Load | 1 | 0 | 1 | 1 | `00` | |
| Store | 0 | 1 | 0 | 1 | `00` | |
| Branch | 0 | 0 | 0 | 0 | `00` | `branch` |
| JAL | 1 | 0 | 0 | 0 | `00` | `jump` |
| JALR | 1 | 0 | 0 | 1 | `00` | `jump_register` |
| LUI | 1 | 0 | 0 | 1 | `00` | `upper_immediate` |
| SYSTEM | 0 | 0 | 0 | 0 | `00` | `halt` |

`alu_op`: `00` suma, `10` tipo R (`{instr[30], funct3}`), `11` tipo I (`instr[30]` solo cuenta en `srai`/`srli`, porque en el resto es parte del inmediato).

## Control de avance

Todo el estado del CPU avanza solo con `i_enable` (viene de `cpu_en`). Con `i_enable = 0` no cambian PC, latches, registros ni memoria de datos. El clock nunca se corta.
