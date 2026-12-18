"""TUI de la Debug Unit RISC-V (estilo lazygit, una sola pantalla).

Uso:
    python tui.py                           # solo interfaz, sin puerto (revisar layout)
    python tui.py --port /dev/ttyUSB1       # con FPGA
    python tui.py --port COM4 --baud 115200 --asm programa.asm
"""
import argparse
import time
from pathlib import Path

from rich.table import Table
from rich.text import Text
from textual.app import App, ComposeResult
from textual.binding import Binding
from textual.containers import Horizontal, Vertical, VerticalScroll
from textual.screen import ModalScreen
from textual.theme import Theme
from textual.widgets import DirectoryTree, Label, RichLog, Static

import assembler
import protocol as proto
from link import SerialLink

# Paleta (inspirada en Posting). Si se cambia, actualizar tambien el bloque CSS.
BG      = "#100f21"   # fondo
BG_ALT  = "#181829"   # barra inferior
FG      = "#f4f4f4"   # texto
MUTED   = "#857e8d"   # texto atenuado
BORDER  = "#523564"   # borde sin foco
PINK    = "#d964b4"   # borde con foco / puntero
VIOLET  = "#9368dc"
LILAC   = "#d48dff"   # acentos (titulos, atajos, TX)
GREEN   = "#3fcda7"   # OK / RX / etapas
RED     = "#ff5f87"
AMBER   = "#f0c674"

THEME = Theme(
    name="debug-unit", dark=True,
    primary=VIOLET, secondary=LILAC, accent=PINK,
    foreground=FG, background=BG, surface=BG, panel=BG_ALT,
    success=GREEN, warning=AMBER, error=RED,
)

ABI = ["zero", "ra", "sp", "gp", "tp", "t0", "t1", "t2",
       "s0", "s1", "a0", "a1", "a2", "a3", "a4", "a5",
       "a6", "a7", "s2", "s3", "s4", "s5", "s6", "s7",
       "s8", "s9", "s10", "s11", "t3", "t4", "t5", "t6"]


# ----------------------------------------------------------------------------
# Widgets
# ----------------------------------------------------------------------------
class Panel(VerticalScroll, can_focus=True):
    """Panel con borde, titulo y scroll. Se enfoca con Tab o con su numero."""

    def __init__(self, title: str, **kwargs):
        super().__init__(**kwargs)
        self.border_title = title
        self._body = Static()

    def compose(self) -> ComposeResult:
        yield self._body

    def set(self, renderable) -> None:
        self._body.update(renderable)


class AsmTree(DirectoryTree):
    """Arbol de directorios que solo muestra carpetas y archivos .asm / .s"""

    def filter_paths(self, paths):
        return [p for p in paths
                if (p.is_dir() and not p.name.startswith("."))
                or p.suffix.lower() in (".asm", ".s")]


class FilePicker(ModalScreen):
    """Buscador de archivos .asm. Devuelve la ruta elegida o None."""

    BINDINGS = [("escape", "cancel", "Cancelar")]

    def __init__(self, start: Path):
        super().__init__()
        self._start = start

    def compose(self) -> ComposeResult:
        with Vertical(id="picker"):
            yield Label("Elegí un archivo .asm   (↑↓ navegar · Enter abrir/seleccionar · Esc cancelar)")
            yield AsmTree(self._start)

    def on_directory_tree_file_selected(self, event: DirectoryTree.FileSelected) -> None:
        event.stop()
        self.dismiss(Path(event.path))

    def action_cancel(self) -> None:
        self.dismiss(None)


# ----------------------------------------------------------------------------
# Aplicacion
# ----------------------------------------------------------------------------
class DebugApp(App):
    TITLE = "RISC-V Debug Unit"
    ENABLE_COMMAND_PALETTE = False

    CSS = """
    Screen { background: #100f21; color: #f4f4f4; }

    Panel, RichLog#log {
        background: #100f21;
        border: round #523564;
        border-title-color: #d48dff;
        border-subtitle-color: #857e8d;
        padding: 0 1;
        scrollbar-color: #523564;
        scrollbar-color-hover: #d964b4;
        scrollbar-color-active: #d964b4;
        scrollbar-background: #100f21;
        scrollbar-corner-color: #100f21;
    }
    Panel:focus, RichLog#log:focus {
        border: round #d964b4;
        border-title-color: #f4f4f4;
        border-title-style: bold;
    }

    /* Panel de errores: borde rojo si el ultimo snapshot informo errores */
    Panel.alert {
        border: round #ff5f87;
        border-title-color: #ff5f87;
        border-subtitle-color: #ff5f87;
    }
    Panel.alert:focus { border: round #ff5f87; border-title-color: #f4f4f4; }

    #main   { height: 1fr; }
    #prog   { width: 44; height: 100%; }
    #right  { width: 1fr; height: 100%; }
    #regs   { height: 11; }
    #mid    { height: 1fr; }
    #mem    { width: 1fr; height: 100%; }
    #errors { width: 30; height: 100%; }
    #pipe   { height: 9; }
    #log    { height: 7; }
    #bar    { height: 1; background: #181829; }
    #status { width: 1fr; padding: 0 1; text-wrap: nowrap; text-overflow: ellipsis; }
    #keys   { width: auto; padding: 0 1; }

    FilePicker { align: center middle; }
    #picker { width: 80%; height: 80%; border: round #d964b4; background: #100f21; padding: 0 1; }
    AsmTree { background: #100f21; }
    AsmTree > .directory-tree--folder { color: #d48dff; }
    AsmTree > .tree--cursor { background: #523564; color: #f4f4f4; }
    AsmTree:focus > .tree--cursor { background: #9368dc; color: #f4f4f4; }
    """

    # (tecla, descripcion) mostrados a la derecha de la barra de estado
    KEYS = [("p", "Programa"), ("c", "Continuo"), ("s", "Paso"),
            ("Tab", "Panel"), ("a", "ABI"), ("l", "Log"), ("x", "Err"), ("q", "Salir")]

    # Bloqueo de comandos: tras un c/s no se envia nada hasta recibir la trama M
    # (fin del snapshot). Estos tiempos desbloquean el envio si la FPGA no responde.
    SNAPSHOT_STALL_S   = 3.0     # sin bytes durante un snapshot en curso
    RESPONSE_TIMEOUT_S = 10.0    # sin ninguna respuesta a un c/s
    BLOCK_WARN_EVERY_S = 0.5     # evita llenar el log si se insiste con una tecla

    BINDINGS = [
        Binding("p", "program", "Programa"),
        Binding("c", "run", "Continuo"),
        Binding("s", "step", "Paso"),
        Binding("tab", "focus_next", "Panel"),
        Binding("a", "toggle_abi", "ABI"),
        Binding("l", "toggle_log", "Log"),
        Binding("x", "clear_errors", "Borrar errores"),
        Binding("q", "quit", "Salir"),
        Binding("1", "focus_panel('prog')", show=False),
        Binding("2", "focus_panel('regs')", show=False),
        Binding("3", "focus_panel('mem')", show=False),
        Binding("5", "focus_panel('pipe')", show=False),
        Binding("6", "focus_panel('log')", show=False),
        Binding("4", "focus_panel('errors')", show=False),
    ]

    def __init__(self, port: str | None, baud: int, asm: Path | None, imem_depth: int = 256):
        super().__init__()
        self.register_theme(THEME)
        self.theme = "debug-unit"
        self.port, self.baud, self.initial_asm = port, baud, asm
        self.imem_depth = imem_depth        # posiciones de la memoria de programa (N valido: 1 .. imem_depth-1)
        self.link: SerialLink | None = None

        # Estado del sistema (lo que muestran los paneles)
        self.state_txt = "SIN CONEXIÓN" if port is None else "PAUSADO"
        self.pc = 0
        self.regs = [0] * 32
        self.prev_regs = [0] * 32
        self.latches: dict[str, dict] = {}
        self.mem_words: list[int] = []
        self.use_abi = False

        # Bloqueo de comandos: "idle" (libre), "waiting" (c/s enviado, falta el
        # snapshot) o "receiving" (llego la trama S, falta la trama M)
        self.phase = "idle"
        self.t_cmd = 0.0          # instante del ultimo c/s enviado
        self.t_rx = 0.0           # instante de la ultima trama recibida
        self._t_block_warn = 0.0

        # Errores informados por la FPGA (trama S, byte 1)
        self.err_active = 0                       # bits informados en el ultimo snapshot
        self.err_counts = [0] * proto.NB_ERROR    # veces informado cada error

        # Programa cargado
        self.asm_path: Path | None = None
        self.listing: list[tuple[int | None, str]] = []   # (direccion | None, texto)

    # ------------------------------------------------------------------ UI
    def compose(self) -> ComposeResult:
        with Horizontal(id="main"):
            yield Panel("1 Programa", id="prog")
            with Vertical(id="right"):
                yield Panel("2 Registros", id="regs")
                with Horizontal(id="mid"):
                    yield Panel("3 Memoria de datos", id="mem")
                    yield Panel("4 Errores", id="errors")
                yield Panel("5 Pipeline (latches)", id="pipe")
                yield RichLog(id="log", markup=False, wrap=False)
        with Horizontal(id="bar"):
            yield Static(id="status")
            yield Static(id="keys")

    def on_mount(self) -> None:
        self.query_one("#log", RichLog).border_title = "6 Log UART"
        self.query_one("#prog").focus()
        self.render_keys()
        self.set_interval(0.25, self._check_timeouts)
        if self.port:
            self._open_port()
        if self.initial_asm:
            self._load_asm(self.initial_asm, send=False)
        self.refresh_all()

    # -------------------------------------------------------------- acciones
    def action_focus_panel(self, panel_id: str) -> None:
        self.query_one(f"#{panel_id}").focus()

    def action_toggle_abi(self) -> None:
        self.use_abi = not self.use_abi
        self.render_regs()

    def action_toggle_log(self) -> None:
        log = self.query_one("#log")
        log.display = not log.display

    def action_clear_errors(self) -> None:
        """Borra el historial de errores que muestra la TUI (la FPGA ya los borro)."""
        self.err_active = 0
        self.err_counts = [0] * proto.NB_ERROR
        self.render_errors()
        self.render_status()

    def action_program(self) -> None:
        if not self._may_send("p"):
            return
        start = self.asm_path.parent if self.asm_path else Path.cwd()
        self.push_screen(FilePicker(start), self._on_file_chosen)

    def action_run(self) -> None:
        if not self._may_send("c"):
            return
        if self._send(proto.CMD_RUN, "c  (continuo)", expects_snapshot=True):
            self.state_txt = "CORRIENDO"
            self.render_status()

    def action_step(self) -> None:
        if not self._may_send("s"):
            return
        self._send(proto.CMD_STEP, "s  (paso)", expects_snapshot=True)

    # ------------------------------------------------- bloqueo de comandos
    def _may_send(self, kind: str) -> bool:
        """Regla del protocolo: no enviar comandos hasta recibir la trama M del
        snapshot anterior. Excepcion: p se permite mientras se espera el primer
        byte del snapshot, porque es la unica salida si el CPU no llega a HALT
        (bucle infinito en modo continuo)."""
        blocked = None
        if self.phase == "receiving":
            blocked = "recibiendo un snapshot: esperá la trama M antes de enviar otro comando"
        elif self.phase == "waiting" and kind != "p":
            blocked = "esperando el snapshot del comando anterior; usá p para abortar la ejecución"
        if blocked is None:
            return True
        now = time.monotonic()
        if now - self._t_block_warn >= self.BLOCK_WARN_EVERY_S:
            self.log_line("WARN", f"comando '{kind}' bloqueado: {blocked}")
            self._t_block_warn = now
        return False

    def _expect_snapshot(self) -> None:
        now = time.monotonic()
        self.phase, self.t_cmd, self.t_rx = "waiting", now, now
        self.render_status()

    def _check_timeouts(self) -> None:
        """Desbloquea el envio si la FPGA no responde (se perdio una trama)."""
        now = time.monotonic()
        if self.phase == "receiving" and now - self.t_rx > self.SNAPSHOT_STALL_S:
            self.phase = "idle"
            self.log_line("WARN", "snapshot incompleto: no llegó la trama M; se desbloquea el envío")
            self.render_status()
        elif self.phase == "waiting" and now - self.t_cmd > self.RESPONSE_TIMEOUT_S:
            self.phase = "idle"
            self.state_txt = "SIN RESPUESTA"
            self.log_line("WARN", f"sin respuesta en {self.RESPONSE_TIMEOUT_S:.0f} s; se desbloquea el envío "
                                  "(si el programa no termina, usá p)")
            self.render_status()

    # ------------------------------------------------------------- programa
    def _on_file_chosen(self, path: Path | None) -> None:
        if path is not None:
            self._load_asm(path, send=True)

    def _load_asm(self, path: Path, send: bool) -> None:
        try:
            text = path.read_text(encoding="utf-8")
        except OSError as exc:
            self.log_line("ERR", f"no se pudo leer {path}: {exc}")
            return
        self.asm_path = path
        self.log_line("---", f"archivo: {path.name}")

        # Ensambla siempre: el listado real trae las direcciones exactas (incluso con
        # pseudoinstrucciones de varias palabras). Si hay un error de sintaxis se
        # muestra el codigo igual, con el listado aproximado.
        try:
            assembly = assembler.assemble_full(text)
        except assembler.AssemblerError as exc:
            self.listing = self._build_listing(text)
            self.log_line("ERR", str(exc))
            self.render_prog()
            self.render_status()
            return
        self.listing = assembly.listing
        words = assembly.words
        self.log_line("---", f"ensamblado: {len(words)} instrucciones")
        self.render_prog()
        self.render_status()
        if not send:
            return

        # El Decoder rechaza N = 0 y N >= IMEM_DEPTH (siempre debe quedar lugar para un HALT)
        max_words = self.imem_depth - 1
        if not 1 <= len(words) <= max_words:
            self.log_line("ERR", f"el programa tiene {len(words)} instrucciones; "
                                 f"permitido 1..{max_words} (IMEM_DEPTH = {self.imem_depth})")
            return
        if self.link is None:
            self.log_line("WARN", "sin puerto serie: programa ensamblado, no enviado")
            return
        if not self._may_send("p"):          # pudo cambiar mientras estaba el buscador abierto
            return
        if self.phase == "waiting":
            self.log_line("WARN", "p aborta la ejecución en curso: ya no se espera el snapshot")
        try:
            self.link.send_program(words)
            self.pc = 0
            self.latches = {}
            self.regs = [0] * 32
            self.prev_regs = [0] * 32
            self.mem_words = []
            self.refresh_all()
            self.phase = "idle"
            self.state_txt = "PAUSADO"
            self.log_line("TX", f"p  N={len(words)}  ({4 * len(words)} bytes)")
        except Exception as exc:
            self.log_line("ERR", str(exc))

    @staticmethod
    def _build_listing(text: str) -> list[tuple[int | None, str]]:
        """Asigna direcciones asumiendo 1 instruccion = 4 bytes (heuristica).
        Si el ensamblador expande pseudoinstrucciones, esto debe reemplazarse
        por el mapa direccion->linea que devuelva el ensamblador real."""
        rows, addr = [], 0
        for raw in text.splitlines():
            code = raw.split("#")[0].split(";")[0].strip()
            if ":" in code:
                code = code.split(":", 1)[1].strip()
            if code and not code.startswith("."):
                rows.append((addr, raw.strip()))
                addr += 4
            elif raw.strip():
                rows.append((None, raw.strip()))
        return rows

    # ---------------------------------------------------------------- serie
    def _open_port(self) -> None:
        self.link = SerialLink(
            self.port, self.baud,
            on_frame=lambda h, p: self.call_from_thread(self.on_frame, h, p),
            on_error=lambda m: self.call_from_thread(self.on_link_error, m),
        )
        try:
            self.link.open()
            self.log_line("---", f"puerto abierto: {self.port} @ {self.baud}")
        except Exception as exc:
            self.link = None
            self.state_txt = "SIN CONEXIÓN"
            self.log_line("ERR", f"no se pudo abrir {self.port}: {exc}")

    def on_link_error(self, msg: str) -> None:
        self.state_txt = "SIN CONEXIÓN"
        self.log_line("ERR", f"enlace serie: {msg}")
        self.render_status()

    def _send(self, data: bytes, label: str, expects_snapshot: bool = False) -> bool:
        if self.link is None:
            self.log_line("WARN", "sin puerto serie (iniciar con --port)")
            return False
        try:
            self.link.send(data)
            self.log_line("TX", label)
            if expects_snapshot:
                self._expect_snapshot()
            return True
        except Exception as exc:
            self.log_line("ERR", str(exc))
            return False

    def on_frame(self, header: str, payload: bytes) -> None:
        """Procesa una trama recibida de la FPGA (corre en el hilo de la UI)."""
        self.t_rx = time.monotonic()
        self.log_line("RX", f"{header}  ({len(payload)} B)")
        if header == "S" and payload:
            self.phase = "receiving"          # empieza un snapshot: bloquea hasta la trama M
            flags, errors = proto.decode_status(payload)
            if flags & proto.FLAG_HALTED:
                self.state_txt = "HALT"
            elif flags & proto.FLAG_RUNNING:
                self.state_txt = "CORRIENDO"
            else:
                self.state_txt = "PAUSADO"
            self._register_errors(errors)
        elif header == "C" and len(payload) >= 4:
            self.pc = int.from_bytes(payload[:4], "little")
        elif header == "R" and len(payload) >= 128:
            self.prev_regs = self.regs
            self.regs = proto.decode_words(payload[:128])
        elif header in proto.LATCHES:
            self.latches[header] = proto.decode_latch(header, payload)
        elif header == "M":
            self.mem_words = proto.decode_words(payload)
            self.phase = "idle"               # fin del snapshot: se puede enviar de nuevo
        elif header == "N":
            self.log_line("ERR", "la FPGA respondió NACK")
        self.refresh_all()

    def _register_errors(self, errors: int) -> None:
        """Errores informados en la trama S de este snapshot."""
        self.err_active = errors
        for bit, (name, desc) in enumerate(proto.ERRORS):
            if errors & (1 << bit):
                self.err_counts[bit] += 1
                self.log_line("ERR", f"{name}: {desc}")

    # -------------------------------------------------------------- render
    def log_line(self, tag: str, msg: str) -> None:
        styles = {"TX": LILAC, "RX": GREEN, "ERR": f"bold {RED}",
                  "WARN": AMBER, "---": MUTED}
        line = Text(f"{time.strftime('%H:%M:%S')} ", style=MUTED)
        line.append(f"{tag:<4}", style=styles.get(tag, ""))
        line.append(msg)
        self.query_one("#log", RichLog).write(line)

    def refresh_all(self) -> None:
        self.render_prog()
        self.render_regs()
        self.render_pipe()
        self.render_mem()
        self.render_errors()
        self.render_status()

    def _stage_by_addr(self) -> dict[int, str]:
        """Etapa en la que esta cada instruccion, segun el pc de cada latch."""
        stages = {}
        if self.latches:
            stages[self.pc] = "IF"
        for key, name in (("I", "ID"), ("D", "EX"), ("E", "MEM"), ("W", "WB")):
            latch = self.latches.get(key, {})
            if latch.get("valid", 1):          # una burbuja (valid = 0) no es una instruccion
                pc = latch.get("pc")
                if pc is not None:
                    stages[pc] = name
        return stages

    def render_prog(self) -> None:
        panel = self.query_one("#prog", Panel)
        if not self.listing:
            panel.set(Text("Sin programa.\nPresioná [p] para elegir un .asm", style=MUTED))
            return
        stages = self._stage_by_addr()
        text = Text()
        current_row = 0
        for row, (addr, src) in enumerate(self.listing):
            if addr is None:
                text.append(f"         {src}\n", style=MUTED)
                continue
            current = addr == self.pc and bool(self.latches)
            if current:
                current_row = row
            text.append("▶ " if current else "  ", style=f"bold {PINK}")
            text.append(f"0x{addr:04X}  ", style=MUTED)
            text.append(f"{src:<24}", style="bold" if current else "")
            text.append(f" {stages.get(addr, '')}\n", style=f"bold {GREEN}")
        panel.set(text)
        # mantiene visible la instruccion actual (con algo de contexto arriba)
        panel.scroll_to(y=max(current_row - 3, 0), animate=False)

    def render_regs(self) -> None:
        text = Text()
        for row in range(8):
            for col in range(4):
                r = row + 8 * col
                label = ABI[r] if self.use_abi else f"x{r}"
                changed = self.regs[r] != self.prev_regs[r]
                text.append(f"{label:<5}", style=MUTED)
                text.append(f"{self.regs[r]:08X}", style=f"bold {BG} on {LILAC}" if changed else "")
                if col < 3:
                    text.append("  ")
            text.append("\n")
        text.append("resaltado = cambió en el último paso   [a] nombres ABI", style=MUTED)
        self.query_one("#regs", Panel).set(text)

    def render_pipe(self) -> None:
        grid = Table.grid(padding=(0, 3), expand=True)
        for _ in proto.LATCHES:
            grid.add_column()
        cols = []
        for key, (name, fields) in proto.LATCHES.items():
            data = self.latches.get(key)
            bubble = data is not None and not data.get("valid", 1)    # valid = 0: burbuja
            col = Text(name, style=f"bold {LILAC}")
            if bubble:
                col.append("  (burbuja)", style=MUTED)
            col.append("\n")
            for fname, _, _ in fields:
                col.append(f"{fname:<6}", style=MUTED)
                if data is None:
                    col.append("--\n", style=MUTED)
                    continue
                style = MUTED if bubble else ""
                if fname == "rd":
                    col.append(f"x{data[fname]}\n", style=style)
                elif fname == "valid":
                    col.append(f"{data[fname]}\n", style=MUTED if bubble else GREEN)
                else:
                    col.append(f"0x{data[fname]:08X}\n", style=style)
            cols.append(col)
        grid.add_row(*cols)
        self.query_one("#pipe", Panel).set(grid)

    def render_mem(self) -> None:
        panel = self.query_one("#mem", Panel)
        if not self.mem_words:
            panel.set(Text("Sin datos de memoria todavía", style=MUTED))
            return
        text = Text()
        for i in range(0, len(self.mem_words), 4):
            text.append(f"0x{4 * i:04X}  ", style=MUTED)
            text.append("  ".join(f"{w:08X}" for w in self.mem_words[i:i + 4]) + "\n")
        panel.set(text)

    def render_errors(self) -> None:
        """Un renglon por error: ● informado en el ultimo snapshot, ○ historial."""
        panel = self.query_one("#errors", Panel)
        text = Text()
        for bit, (name, _desc) in enumerate(proto.ERRORS):
            active = bool(self.err_active & (1 << bit))
            count = self.err_counts[bit]
            if active:
                mark, style = "●", f"bold {RED}"
            elif count:
                mark, style = "○", AMBER
            else:
                mark, style = "○", MUTED
            text.append(f"{mark} {name:<12} x{count}\n", style=style)
        text.append("● último  ○ historial\n", style=MUTED)
        text.append("[x] borrar historial", style=MUTED)
        panel.set(text)
        total = sum(self.err_counts)
        panel.border_subtitle = "✓ sin errores" if total == 0 else f"{total} informados"
        panel.set_class(self.err_active != 0, "alert")

    def render_keys(self) -> None:
        text = Text()
        for i, (key, desc) in enumerate(self.KEYS):
            if i:
                text.append("  ")
            text.append(key, style=f"bold {LILAC}")
            text.append(f" {desc}")
        self.query_one("#keys", Static).update(text)

    def render_status(self) -> None:
        colors = {"CORRIENDO": GREEN, "PAUSADO": LILAC, "HALT": RED, "SIN RESPUESTA": AMBER}
        color = colors.get(self.state_txt, MUTED)
        text = Text()
        text.append(f" {self.state_txt} ", style=f"bold {BG} on {color}")
        if self.phase == "waiting":
            text.append(" ⏳ esperando", style=AMBER)
        elif self.phase == "receiving":
            text.append(" ⏳ recibiendo", style=AMBER)
        if self.err_active:
            n = bin(self.err_active).count("1")
            text.append(f" ⚠ {n} error{'es' if n > 1 else ''}", style=f"bold {RED}")
        text.append(" │ ", style=MUTED)
        text.append(f"PC 0x{self.pc:04X}")
        text.append(" │ ", style=MUTED)
        text.append(f"{self.port} @ {self.baud}" if self.port else "sin puerto")
        if self.asm_path:
            text.append(" │ ", style=MUTED)
            text.append(self.asm_path.name)
        self.query_one("#status", Static).update(text)

    def on_unmount(self) -> None:
        if self.link:
            self.link.close()


def main() -> None:
    ap = argparse.ArgumentParser(description="TUI de la Debug Unit RISC-V")
    ap.add_argument("--port", help="puerto serie (ej. /dev/ttyUSB1, COM4). Sin esto: solo interfaz")
    ap.add_argument("--baud", type=int, default=115200)
    ap.add_argument("--asm", type=Path, help="archivo .asm a mostrar al iniciar")
    ap.add_argument("--imem-depth", type=int, default=256,
                    help="posiciones de la memoria de programa (IMEM_DEPTH del hardware; defecto 256)")
    args = ap.parse_args()
    DebugApp(args.port, args.baud, args.asm, args.imem_depth).run()


if __name__ == "__main__":
    main()