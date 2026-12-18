"""Ensamblador RV32I (subconjunto del TP final) de dos pasadas.

    assemble(texto)            -> list[int]   palabras de 32 bits, una por instruccion
    assemble_full(texto)       -> Assembly    palabras + listado direccion/linea (para la TUI)

Como funciona
  1. Pasada 1: recorre las lineas, registra las etiquetas con su direccion y
     expande las pseudoinstrucciones (asi se sabe cuantas palabras ocupa cada una).
  2. Pasada 2: codifica cada instruccion segun su formato (R, I, S, B, U, J). Las
     instrucciones de un mismo formato solo se diferencian en opcode, funct3 y funct7,
     por eso el ensamblador es una tabla por formato y no un switch por instruccion.

Instrucciones soportadas (las del enunciado)
  R : add sub sll srl sra and or xor slt sltu
  I : addi andi ori xori slti sltiu slli srli srai     lb lh lw lbu lhu     jalr
  S : sb sh sw
  B : beq bne
  U : lui
  J : jal
  Parada: halt / ebreak (0x00100073). Debe coincidir con HALT_WORD del hardware.
Pseudoinstrucciones: nop, mv, li, j, jr, ret, halt
Directivas: .word valor ; .text / .globl / .global (se ignoran)

Sintaxis
  - Comentarios con # o ;      - Etiquetas  "nombre:"  (solas o antes de una instruccion)
  - Registros x0..x31 o nombres ABI (zero, ra, sp, gp, tp, t0-t6, s0-s11/fp, a0-a7)
  - Inmediatos en decimal, 0x... o 0b..., con signo opcional
  - Saltos (beq, bne, jal, j): a una etiqueta, o un numero = desplazamiento en BYTES
    relativo a la propia instruccion (como en RARS y Venus)
  - lui rd, imm20: imm20 es el valor de los 20 bits altos (lui x5, 0x12345 -> x5 = 0x12345000)
"""
import re
from dataclasses import dataclass, field


class AssemblerError(Exception):
    """Error de sintaxis. El mensaje empieza con 'línea N: ...'."""


# ---------------------------------------------------------------------------
# Registros
# ---------------------------------------------------------------------------
_ABI = ["zero", "ra", "sp", "gp", "tp", "t0", "t1", "t2", "s0", "s1",
        "a0", "a1", "a2", "a3", "a4", "a5", "a6", "a7",
        "s2", "s3", "s4", "s5", "s6", "s7", "s8", "s9", "s10", "s11",
        "t3", "t4", "t5", "t6"]
REGS = {f"x{i}": i for i in range(32)}
REGS.update({name: i for i, name in enumerate(_ABI)})
REGS["fp"] = 8

# ---------------------------------------------------------------------------
# Tablas por formato
# ---------------------------------------------------------------------------
OP_LOAD, OP_IMM, OP_STORE, OP_REG = 0x03, 0x13, 0x23, 0x33
OP_LUI, OP_BRANCH, OP_JALR, OP_JAL = 0x37, 0x63, 0x67, 0x6F
EBREAK = 0x00100073

R_TYPE = {                       # mnemonico: (funct7, funct3)
    "add": (0x00, 0), "sub": (0x20, 0), "sll": (0x00, 1), "slt": (0x00, 2),
    "sltu": (0x00, 3), "xor": (0x00, 4), "srl": (0x00, 5), "sra": (0x20, 5),
    "or": (0x00, 6), "and": (0x00, 7),
}
I_ALU = {"addi": 0, "slti": 2, "sltiu": 3, "xori": 4, "ori": 6, "andi": 7}   # mnemonico: funct3
I_SHIFT = {"slli": (0x00, 1), "srli": (0x00, 5), "srai": (0x20, 5)}          # mnemonico: (funct7, funct3)
LOADS = {"lb": 0, "lh": 1, "lw": 2, "lbu": 4, "lhu": 5}
STORES = {"sb": 0, "sh": 1, "sw": 2}
BRANCHES = {"beq": 0, "bne": 1}


# ---------------------------------------------------------------------------
# Codificadores por formato
# ---------------------------------------------------------------------------
def enc_r(f7, rs2, rs1, f3, rd, op):
    return (f7 << 25) | (rs2 << 20) | (rs1 << 15) | (f3 << 12) | (rd << 7) | op


def enc_i(imm, rs1, f3, rd, op):
    return ((imm & 0xFFF) << 20) | (rs1 << 15) | (f3 << 12) | (rd << 7) | op


def enc_s(imm, rs2, rs1, f3, op):
    return (((imm >> 5) & 0x7F) << 25) | (rs2 << 20) | (rs1 << 15) | (f3 << 12) | ((imm & 0x1F) << 7) | op


def enc_b(imm, rs2, rs1, f3, op):
    imm &= 0x1FFF
    return ((((imm >> 12) & 1) << 31) | (((imm >> 5) & 0x3F) << 25) | (rs2 << 20) | (rs1 << 15)
            | (f3 << 12) | (((imm >> 1) & 0xF) << 8) | (((imm >> 11) & 1) << 7) | op)


def enc_u(imm20, rd, op):
    return ((imm20 & 0xFFFFF) << 12) | (rd << 7) | op


def enc_j(imm, rd, op):
    imm &= 0x1FFFFF
    return ((((imm >> 20) & 1) << 31) | (((imm >> 1) & 0x3FF) << 21) | (((imm >> 11) & 1) << 20)
            | (((imm >> 12) & 0xFF) << 12) | (rd << 7) | op)


# ---------------------------------------------------------------------------
# Resultado
# ---------------------------------------------------------------------------
@dataclass
class Assembly:
    words: list = field(default_factory=list)      # palabras de 32 bits
    listing: list = field(default_factory=list)    # (direccion | None, texto) por cada fila a mostrar
    labels: dict = field(default_factory=dict)     # etiqueta -> direccion


@dataclass
class _Item:
    addr: int
    line: int
    mnemonic: str
    ops: list


_LABEL_RE = re.compile(r"^([A-Za-z_.$][\w.$]*)\s*:\s*(.*)$")
_NUM_RE = re.compile(r"^[+-]?(0[xX][0-9a-fA-F]+|0[bB][01]+|\d+)$")
_MEM_RE = re.compile(r"^(.*)\(\s*([\w$]+)\s*\)$")


def _err(line, msg):
    return AssemblerError(f"línea {line}: {msg}")


def _is_number(tok):
    return bool(_NUM_RE.match(tok))


def _number(tok, line):
    if not _is_number(tok):
        raise _err(line, f"inmediato inválido '{tok}'")
    sign = -1 if tok.startswith("-") else 1
    body = tok.lstrip("+-")
    if body[:2].lower() in ("0x", "0b"):
        return sign * int(body, 0)
    return sign * int(body, 10)


def _reg(tok, line):
    r = REGS.get(tok.lower())
    if r is None:
        raise _err(line, f"registro desconocido '{tok}'")
    return r


def _check(value, lo, hi, line, what):
    if not lo <= value <= hi:
        raise _err(line, f"{what} fuera de rango ({value}; permitido {lo}..{hi})")
    return value


def _split_ops(text):
    return [t.strip() for t in text.split(",")] if text.strip() else []


def _expect(ops, n, mnemonic, line):
    if len(ops) != n:
        raise _err(line, f"'{mnemonic}' espera {n} operando(s) y recibió {len(ops)}")


def _li_parts(value, line):
    """li rd, imm -> addi (12 bits) o lui + addi (32 bits), igual que GNU as."""
    _check(value, -(1 << 31), (1 << 32) - 1, line, "inmediato de li")
    v = value & 0xFFFFFFFF
    if v >= 1 << 31:
        v -= 1 << 32
    if -2048 <= v <= 2047:
        return [("addi", None, v)]
    lo = v & 0xFFF
    if lo >= 0x800:
        lo -= 0x1000
    hi = ((v - lo) >> 12) & 0xFFFFF
    parts = [("lui", None, hi)]
    if lo != 0:
        parts.append(("addi", None, lo))
    return parts


# ---------------------------------------------------------------------------
# Pasada 1: etiquetas y expansion de pseudoinstrucciones
# ---------------------------------------------------------------------------
def _expand(mnemonic, ops, line):
    """Devuelve la lista de (mnemonico, operandos) base que reemplaza a la instruccion."""
    m = mnemonic
    if m == "nop":
        _expect(ops, 0, m, line)
        return [("addi", ["x0", "x0", "0"])]
    if m in ("halt", "ebreak"):
        _expect(ops, 0, m, line)
        return [("ebreak", [])]
    if m == "mv":
        _expect(ops, 2, m, line)
        return [("addi", [ops[0], ops[1], "0"])]
    if m == "li":
        _expect(ops, 2, m, line)
        parts = _li_parts(_number(ops[1], line), line)
        out = []
        for name, _, imm in parts:
            if name == "addi":
                src = "x0" if len(parts) == 1 else ops[0]
                out.append(("addi", [ops[0], src, str(imm)]))
            else:
                out.append(("lui", [ops[0], str(imm)]))
        return out
    if m == "j":
        _expect(ops, 1, m, line)
        return [("jal", ["x0", ops[0]])]
    if m == "jr":
        _expect(ops, 1, m, line)
        return [("jalr", ["x0", ops[0], "0"])]
    if m == "ret":
        _expect(ops, 0, m, line)
        return [("jalr", ["x0", "ra", "0"])]
    return [(m, ops)]


_KNOWN = (set(R_TYPE) | set(I_ALU) | set(I_SHIFT) | set(LOADS) | set(STORES) | set(BRANCHES)
          | {"lui", "jal", "jalr", "ebreak", ".word"})


def _pass1(text):
    items, labels, listing = [], {}, []
    addr = 0
    for n, raw in enumerate(text.splitlines(), 1):
        code = re.split(r"[#;]", raw, maxsplit=1)[0].strip()
        shown = raw.strip()
        rest = code
        while True:
            m = _LABEL_RE.match(rest)
            if not m:
                break
            name = m.group(1)
            if name in labels:
                raise _err(n, f"etiqueta '{name}' repetida")
            labels[name] = addr
            rest = m.group(2).strip()
        if not rest:
            if shown:
                listing.append((None, shown))
            continue
        parts = rest.split(None, 1)                      # mnemonico y el resto (operandos)
        mnemonic = parts[0].lower()
        ops = _split_ops(parts[1] if len(parts) > 1 else "")
        if mnemonic in (".text", ".globl", ".global"):
            listing.append((None, shown))
            continue
        if mnemonic.startswith(".") and mnemonic != ".word":
            raise _err(n, f"directiva '{mnemonic}' no soportada")
        base = _expand(mnemonic, ops, n) if mnemonic != ".word" else [(".word", ops)]
        for k, (mn, bops) in enumerate(base):
            if mn not in _KNOWN:
                raise _err(n, f"instrucción '{mnemonic}' no soportada")
            items.append(_Item(addr, n, mn, bops))
            if k == 0:
                listing.append((addr, shown))
            else:
                listing.append((addr, f"↳ {mn} {', '.join(bops)}"))
            addr += 4
    return items, labels, listing


# ---------------------------------------------------------------------------
# Pasada 2: codificacion
# ---------------------------------------------------------------------------
def _target(tok, item, labels, lo, hi):
    """Desplazamiento en bytes de un salto: etiqueta o numero (relativo a la instruccion)."""
    if _is_number(tok):
        off = _number(tok, item.line)
    elif tok in labels:
        off = labels[tok] - item.addr
    else:
        raise _err(item.line, f"etiqueta no definida '{tok}'")
    if off % 2:
        raise _err(item.line, f"desplazamiento de salto impar ({off})")
    return _check(off, lo, hi, item.line, "desplazamiento de salto")


def _mem(tok, line):
    m = _MEM_RE.match(tok)
    if not m:
        raise _err(line, f"se esperaba 'desplazamiento(registro)' y se encontró '{tok}'")
    off = _number(m.group(1).strip(), line) if m.group(1).strip() else 0
    return off, _reg(m.group(2), line)


def _encode(it, labels):
    mn, ops, n = it.mnemonic, it.ops, it.line

    if mn == ".word":
        _expect(ops, 1, ".word", n)
        return _check(_number(ops[0], n), -(1 << 31), (1 << 32) - 1, n, "valor de .word") & 0xFFFFFFFF
    if mn == "ebreak":
        return EBREAK
    if mn in R_TYPE:
        _expect(ops, 3, mn, n)
        f7, f3 = R_TYPE[mn]
        return enc_r(f7, _reg(ops[2], n), _reg(ops[1], n), f3, _reg(ops[0], n), OP_REG)
    if mn in I_ALU:
        _expect(ops, 3, mn, n)
        imm = _check(_number(ops[2], n), -2048, 2047, n, "inmediato")
        return enc_i(imm, _reg(ops[1], n), I_ALU[mn], _reg(ops[0], n), OP_IMM)
    if mn in I_SHIFT:
        _expect(ops, 3, mn, n)
        f7, f3 = I_SHIFT[mn]
        shamt = _check(_number(ops[2], n), 0, 31, n, "cantidad de bits a desplazar")
        return enc_i((f7 << 5) | shamt, _reg(ops[1], n), f3, _reg(ops[0], n), OP_IMM)
    if mn in LOADS:
        _expect(ops, 2, mn, n)
        off, base = _mem(ops[1], n)
        return enc_i(_check(off, -2048, 2047, n, "desplazamiento"), base, LOADS[mn], _reg(ops[0], n), OP_LOAD)
    if mn in STORES:
        _expect(ops, 2, mn, n)
        off, base = _mem(ops[1], n)
        return enc_s(_check(off, -2048, 2047, n, "desplazamiento"), _reg(ops[0], n), base, STORES[mn], OP_STORE)
    if mn in BRANCHES:
        _expect(ops, 3, mn, n)
        off = _target(ops[2], it, labels, -4096, 4094)
        return enc_b(off, _reg(ops[1], n), _reg(ops[0], n), BRANCHES[mn], OP_BRANCH)
    if mn == "lui":
        _expect(ops, 2, mn, n)
        imm = _check(_number(ops[1], n), -(1 << 19), (1 << 20) - 1, n, "inmediato de 20 bits")
        return enc_u(imm, _reg(ops[0], n), OP_LUI)
    if mn == "jal":
        if len(ops) == 1:
            rd, dest = 1, ops[0]                        # jal etiqueta -> jal ra, etiqueta
        else:
            _expect(ops, 2, mn, n)
            rd, dest = _reg(ops[0], n), ops[1]
        return enc_j(_target(dest, it, labels, -(1 << 20), (1 << 20) - 2), rd, OP_JAL)
    if mn == "jalr":
        if len(ops) == 1:                               # jalr rs -> jalr ra, 0(rs)
            rd, rs1, imm = 1, _reg(ops[0], n), 0
        elif len(ops) == 2:                             # jalr rd, imm(rs1)  |  jalr rd, rs1
            rd = _reg(ops[0], n)
            if _MEM_RE.match(ops[1]):
                imm, rs1 = _mem(ops[1], n)
            else:
                imm, rs1 = 0, _reg(ops[1], n)
        else:
            _expect(ops, 3, mn, n)                      # jalr rd, rs1, imm
            rd, rs1, imm = _reg(ops[0], n), _reg(ops[1], n), _number(ops[2], n)
        return enc_i(_check(imm, -2048, 2047, n, "desplazamiento"), rs1, 0, rd, OP_JALR)
    raise _err(n, f"instrucción '{mn}' no soportada")


# ---------------------------------------------------------------------------
# API
# ---------------------------------------------------------------------------
def assemble_full(text: str) -> Assembly:
    items, labels, listing = _pass1(text)
    return Assembly(words=[_encode(it, labels) for it in items], listing=listing, labels=labels)


def assemble(text: str) -> list:
    """Texto del .asm -> lista de palabras de 32 bits (una por instruccion)."""
    return assemble_full(text).words