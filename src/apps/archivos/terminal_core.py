# -*- coding: utf-8 -*-
"""Motor de terminal para el panel integrado de Archivos (F4).
Misma base que la versión en Python de «Terminal»: pty + pyte (vendor/, LGPL-3)."""
import base64
import codecs
import fcntl
import os
import pwd
import re
import shutil
import signal
import struct
import subprocess
import sys
import termios
import time
from collections import deque  # noqa: F401

HERE = os.path.dirname(os.path.abspath(__file__))
if os.path.join(HERE, "vendor") not in sys.path:
    sys.path.insert(0, os.path.join(HERE, "vendor"))
import pyte  # noqa: E402

from PyQt6.QtCore import QEvent, QObject, QPointF, QRect, QRectF, QSocketNotifier, Qt, QTimer, pyqtSignal  # noqa: E402
from PyQt6.QtGui import QColor, QFont, QFontDatabase, QFontMetricsF, QGuiApplication, QPainter, QPen  # noqa: E402
from PyQt6.QtWidgets import QMenu, QWidget  # noqa: E402

# flechas en «modo aplicación» (vim, less…): modo privado 1; pyte los guarda desplazados 5 bits
DECCKM = 1 << 5
APP_ID = "tahoe-files"
HOME = os.path.expanduser("~")
AA = QPainter.RenderHint.Antialiasing
DEFAULTS = {"font_size": 10.5}


class _Ctx:
    """Lo rellena Archivos: cfg (font_size, scrollback) y theme (Theme de abajo)."""
    cfg = {"font_size": 10.5, "scrollback": 5000, "font_family": ""}
    theme = None


S = _Ctx()

# Paleta oficial de Isla (src/tema/konsole/Isla.colorscheme) para consistencia con Konsole
ANSI_DARK = ["#28282E", "#FF5F57", "#30D158", "#FFBD2E", "#0A84FF", "#BF5AF2", "#5AC8FA", "#DCDCE2",
             "#63636B", "#FF5F57", "#30D158", "#FFBD2E", "#0A84FF", "#BF5AF2", "#5AC8FA", "#FFFFFF"]
ANSI_LIGHT = ["#1C1C1E", "#D7263D", "#12866B", "#A86E00", "#1F6FEB", "#8E44AD", "#0F8DA0", "#8A8F9C",
              "#5B5F6B", "#E5484D", "#1AA37A", "#C98A00", "#3B82F6", "#A855F7", "#14A3B8", "#3A3D46"]
NAMES = ["black", "red", "green", "brown", "blue", "magenta", "cyan", "white"]


class Theme:
    def __init__(self, dark, glass):
        self.dark = dark
        self.is_glass = glass is not None
        a = int((glass if glass is not None else 0.97) * 255)
        if dark:
            self.bg = QColor(24, 25, 30, a)
            self.fg = QColor("#E8E9EF")
            self.cursor = QColor("#2FE6B8")
            self.sel = QColor(95, 140, 255, 110)
            self.ansi = [QColor(c) for c in ANSI_DARK]
            self.window_border = QColor(255, 255, 255, 33)
            self.edge = QColor(255, 255, 255, 26)
            self.ctl = QColor(255, 255, 255, 31)
            self.ctl_hover = QColor(255, 255, 255, 46)
            self.line = QColor(236, 236, 240, 26)
            self.secondary = QColor(152, 152, 157)
            self.lights_off = QColor(80, 80, 84)
        else:
            self.bg = QColor(246, 246, 248, a)
            self.fg = QColor("#1C1C1E")
            self.cursor = QColor("#12866B")
            self.sel = QColor(60, 110, 255, 80)
            self.ansi = [QColor(c) for c in ANSI_LIGHT]
            self.window_border = QColor(0, 0, 0, 41)
            self.edge = QColor(255, 255, 255, 140)
            self.ctl = QColor(0, 0, 0, 18)
            self.ctl_hover = QColor(0, 0, 0, 28)
            self.line = QColor(28, 28, 30, 31)
            self.secondary = QColor(112, 112, 117)
            self.lights_off = QColor(205, 205, 210)
        self.opaque_bg = QColor(self.bg.red(), self.bg.green(), self.bg.blue())
        self._cache = {}

    def color(self, spec, bold=False):
        """Convierte un color de pyte ('red', 'brightred', 'ff00aa') en QColor."""
        c = self._cache.get((spec, bold))
        if c is not None:
            return c
        if spec.startswith("bright") and spec[6:] in NAMES:
            c = self.ansi[8 + NAMES.index(spec[6:])]
        elif spec in NAMES:
            c = self.ansi[NAMES.index(spec) + (8 if bold else 0)]
        elif len(spec) == 6 and re.fullmatch(r"[0-9a-fA-F]{6}", spec):
            c = QColor("#" + spec)
        else:
            c = self.fg
        self._cache[(spec, bold)] = c
        return c

    def qss(self):
        def css(c):
            return f"rgba({c.red()},{c.green()},{c.blue()},{c.alphaF():.3f})"
        menu = QColor(50, 50, 54) if self.dark else QColor(250, 250, 252)
        return f"""
QMenu {{ background: {css(menu)}; color: {css(self.fg)}; border: 1px solid {css(self.line)}; border-radius: 11px; padding: 5px 0; }}
QMenu::item {{ padding: 4px 26px 4px 22px; margin: 0 5px; border-radius: 6px; }}
QMenu::item:selected {{ background: {css(QColor(10, 132, 255))}; color: white; }}
QMenu::item:disabled {{ color: {css(self.secondary)}; }}
QMenu::separator {{ height: 1px; background: {css(self.line)}; margin: 5px 12px; }}
QMenu#IslaMenu {{ background: {css(QColor(menu.red(), menu.green(), menu.blue(), 132))}; border-radius: 20px; padding: 0; }}
QToolTip {{ background: {css(menu)}; color: {css(self.fg)}; border: 1px solid {css(self.line)}; border-radius: 6px; padding: 4px 7px; }}
QToolButton#CapBtn {{ border: none; border-radius: 13px; background: transparent; }}
QToolButton#CapBtn:hover, QToolButton#CapBtn:pressed {{ background: {css(self.ctl_hover)}; }}
QToolButton#TabClose {{ border: none; border-radius: 9px; background: transparent; }}
QToolButton#TabClose:hover, QToolButton#TabClose:pressed {{ background: {css(self.ctl_hover)}; }}
QLabel#Title {{ color: {css(self.fg)}; font-weight: 700; }}
QTabBar#Tabs {{ background: transparent; }}
QTabBar#Tabs::tab {{ background: transparent; color: {css(self.secondary)}; border: none; border-radius: 9px; margin: 0 2px;
    padding: 4px 12px 4px 6px; min-width: 90px; }}
QTabBar#Tabs::tab:selected {{ background: {css(self.ctl_hover)}; color: {css(self.fg)}; }}
QTabBar#Tabs::tab:hover:!selected {{ background: {css(self.ctl)}; }}
QMessageBox {{ background: {css(self.opaque_bg)}; }}
"""


WRAP = -1          # marca en una línea: «continúa en la siguiente»
ALT_MODES = {1049 << 5, 1047 << 5, 47 << 5}


class TermScreen(pyte.Screen):
    """Pantalla de pyte con historial, pantalla alternativa y respuestas al proceso."""

    def __init__(self, cols, rows, history=10000):
        super().__init__(cols, rows)
        from collections import deque
        self.history = deque(maxlen=history)
        self.dropped = 0
        self.alt = None
        self.writer = None
        self.title = ""
        self.cursor_shape = 0        # DECSCUSR: 0-2 bloque, 3-4 subrayado, 5-6 barra
        self._drawing = False

    def draw(self, data):
        self._drawing = True
        try:
            super().draw(data)
        finally:
            self._drawing = False

    def linefeed(self):
        if self._drawing:            # la línea sigue abajo: al copiar no se parte
            self.buffer[self.cursor.y][WRAP] = self.default_char
        super().linefeed()

    def erase_in_line(self, how=0, private=False):
        if how in (0, 2):
            self.buffer[self.cursor.y].pop(WRAP, None)
        super().erase_in_line(how, private)

    def erase_in_display(self, how=0, *args, **kwargs):
        if how == 3:                 # «clear» también borra el historial
            self.history.clear()
            return
        first = 0 if how == 2 else self.cursor.y
        if how in (0, 2):
            for y in range(first, self.lines):
                self.buffer[y].pop(WRAP, None)
        super().erase_in_display(how, *args, **kwargs)

    def resize(self, lines=None, columns=None):
        lines = lines or self.lines
        if lines < self.lines and self.alt is None:
            # al encoger, lo de arriba pasa al historial (pyte lo tiraba)
            extra = max(0, self.cursor.y - (lines - 1))
            for y in range(extra):
                self.history.append(dict(self.buffer[y]))
            if extra:
                for y in range(self.lines):
                    if y + extra in self.buffer:
                        self.buffer[y] = self.buffer.pop(y + extra)
                    else:
                        self.buffer.pop(y, None)
                self.cursor.y -= extra
            for y in range(lines, self.lines):
                self.buffer.pop(y, None)
            self.lines = lines
            self.margins = None
            self.dirty.update(range(lines))
        super().resize(lines, columns)

    def scroll(self, n):
        """CSI S (n > 0) y CSI T (n < 0): desplazar la zona sin mover el cursor."""
        top, bottom = self.margins or (0, self.lines - 1)
        y = self.cursor.y
        self.cursor.y = bottom if n > 0 else top
        for _ in range(min(abs(n), self.lines)):
            self.index() if n > 0 else self.reverse_index()
        self.cursor.y = y

    def index(self):
        top, bottom = self.margins or (0, self.lines - 1)
        if self.cursor.y == bottom and top == 0 and self.alt is None:
            if len(self.history) == self.history.maxlen:
                self.dropped += 1
            self.history.append(dict(self.buffer[top]))
        super().index()

    def set_mode(self, *modes, **kwargs):
        if kwargs.get("private") and any((m << 5) in ALT_MODES for m in modes) and self.alt is None:
            self.alt = ({y: dict(self.buffer[y]) for y in range(self.lines)},
                        (self.cursor.x, self.cursor.y), self.columns, self.lines)
            self.buffer.clear()
            self.dirty.update(range(self.lines))
            modes = tuple(m for m in modes if (m << 5) not in ALT_MODES)
            if not modes:
                return
        super().set_mode(*modes, **kwargs)

    def reset_mode(self, *modes, **kwargs):
        if kwargs.get("private") and any((m << 5) in ALT_MODES for m in modes) and self.alt is not None:
            saved, (cx, cy), _cols, _rows = self.alt
            self.alt = None
            self.buffer.clear()
            for y, line in saved.items():
                if y < self.lines:
                    self.buffer[y].update({x: ch for x, ch in line.items() if x < self.columns})
            self.cursor.x = min(cx, self.columns - 1)
            self.cursor.y = min(cy, self.lines - 1)
            self.dirty.update(range(self.lines))
            modes = tuple(m for m in modes if (m << 5) not in ALT_MODES)
            if not modes:
                return
        super().reset_mode(*modes, **kwargs)

    def write_process_input(self, data):
        if self.writer:
            self.writer(data.encode())

    def set_title(self, param):
        self.title = param

    def bell(self, *a):
        pass

    def clear_history(self):
        self.history.clear()


# cuadros y líneas del juego de caracteres «DEC gráficos» (diálogos, mc, tmux…)
BOXES = str.maketrans("`afgjklmnopqrstuvwxyz{|}~", "◆▒°±┘┐┌└┼⎺⎻─⎼⎽├┤┴┬│≤≥π≠£·")
SEQ = re.compile(r"\x1b\[([0-?]*)([ -/]*)([@-~])|\x1b\]([^\x07\x1b]*)(?:\x07|\x1b\\)|\x1b[P_^X].*?\x1b\\"
                 r"|\x1b([()])(.)|[\x0e\x0f]", re.S)
PARTIAL = re.compile(r"\x1b(?:\[[0-?]*[ -/]*|\][^\x07\x1b]*\x1b?|[P_^X](?:(?!\x1b\\).)*|[()#%])?\Z", re.S)


class Filter:
    """Atiende lo que pyte no sabe (o entiende mal) antes de dárselo."""

    def __init__(self, screen):
        self.screen = screen
        self.stream = pyte.Stream(screen)
        self.decoder = codecs.getincrementaldecoder("utf-8")("replace")
        self.pending = ""
        self.g = [False, False]      # ¿G0/G1 en modo gráfico?
        self.shift = 0
        self.last = " "

    def feed(self, data):
        text = self.pending + self.decoder.decode(data)
        self.pending = ""
        tail = PARTIAL.search(text)
        if tail and len(text) - tail.start() < 200000:
            text, self.pending = text[:tail.start()], text[tail.start():]
        pos = 0
        for m in SEQ.finditer(text):
            self._plain(text[pos:m.start()])
            pos = m.end()
            self._sequence(m)
        self._plain(text[pos:])

    def _emit(self, text):
        try:
            self.stream.feed(text)
        except Exception as e:       # una secuencia rara no debe dejar muda la terminal
            print("terminal: secuencia ignorada:", repr(text[:40]), e, file=sys.stderr)
            self.stream = pyte.Stream(self.screen)

    def _plain(self, text):
        if not text:
            return
        if self.g[self.shift]:
            text = text.translate(BOXES)
        if text[-1] >= " " and text[-1] != "\x7f" and "\x1b" not in text[-2:]:
            self.last = text[-1]
        self._emit(text)

    def _reply(self, text):
        self.screen.write_process_input(text)

    def _sequence(self, m):
        raw = m.group(0)
        if raw in ("\x0e", "\x0f"):
            self.shift = 1 if raw == "\x0e" else 0
        elif m.group(5):
            self.g[0 if m.group(5) == "(" else 1] = m.group(6) == "0"
        elif m.group(3):
            self._csi(raw, m.group(1), m.group(2), m.group(3))
        elif m.group(4) is not None:
            self._osc(raw, m.group(4))
        # DCS, APC y compañía: se descartan (pyte los escribía como texto)

    def _csi(self, raw, params, inter, final):
        scr = self.screen
        first = params.split(";")[0]
        n = int(first) if first.isdigit() else 0
        if params[:1] in ("<", "=", ">"):
            if params[0] == ">" and final == "c":
                self._reply("\x1b[>41;354;0c")
        elif inter:
            if inter == " " and final == "q":
                scr.cursor_shape = n
            elif inter == "!" and final == "p":          # reinicio suave
                scr.margins = None
                scr.cursor.hidden = False
                self._emit("\x1b[0m")
            elif inter == "$" and final == "p" and params.startswith("?"):
                mode = params[1:]
                state = (1 if (int(mode) << 5) in scr.mode else 2) if mode.isdigit() else 0
                self._reply(f"\x1b[?{mode};{state}$y")
        elif params.startswith("?"):
            if final in "hlJKn":
                self._emit(raw)
        elif final in "ST":
            scr.scroll(max(1, n) * (1 if final == "S" else -1))
        elif final == "b":
            self._emit(self.last * min(max(1, n), 2000))
        elif final == "m" and ":" in params:
            out = []
            for part in params.split(";"):
                sub = part.split(":")
                if len(sub) == 1:
                    out.append(part)
                elif sub[0] in ("38", "48") and sub[1] == "2" and len(sub) >= 5:
                    out += [sub[0], "2"] + [v or "0" for v in sub[-3:]]
                elif sub[0] in ("38", "48") and sub[1] == "5" and len(sub) >= 3:
                    out += [sub[0], "5", sub[2]]
                elif sub[0] == "4":
                    out.append("24" if sub[1] == "0" else "4")
            if out:
                self._emit("\x1b[" + ";".join(out) + "m")
        elif final not in "tqup" or (final == "u" and not params):
            self._emit(raw)

    def _osc(self, raw, body):
        code, _, value = body.partition(";")
        if code in ("0", "1", "2"):
            self._emit(raw)
        elif code in ("10", "11") and value == "?" and S.theme is not None:
            c = S.theme.fg if code == "10" else S.theme.opaque_bg
            rgb = "/".join(f"{v * 257:04x}" for v in (c.red(), c.green(), c.blue()))
            self._reply(f"\x1b]{code};rgb:{rgb}\x1b\\")
        elif code == "52":           # copiar al portapapeles (vim, tmux, ssh)
            data = value.partition(";")[2]
            if data and data != "?":
                try:
                    QGuiApplication.clipboard().setText(base64.b64decode(data).decode("utf-8", "replace"))
                except ValueError:
                    pass


class Session(QObject):
    updated = pyqtSignal()
    finished = pyqtSignal()

    def __init__(self, cols, rows, cwd=None, argv=None):
        super().__init__()
        self.screen = TermScreen(cols, rows, int(S.cfg["scrollback"]))
        self.screen.writer = self.write
        self.stream = Filter(self.screen)
        shell = os.environ.get("SHELL") or pwd.getpwuid(os.getuid()).pw_shell or "/bin/bash"
        argv = argv or [shell]
        self.master, slave = os.openpty()
        self._winsize(slave, cols, rows)
        env = dict(os.environ)
        env.update({"TERM": "xterm-256color", "COLORTERM": "truecolor", "TERM_PROGRAM": APP_ID})
        for k in ("COLUMNS", "LINES", "TERMCAP"):
            env.pop(k, None)
        cmd = (["setsid", "-w", "-c"] + argv) if shutil.which("setsid") else argv
        cwd = cwd if cwd and os.path.isdir(cwd) else HOME
        try:
            self.proc = subprocess.Popen(cmd, stdin=slave, stdout=slave, stderr=slave, cwd=cwd, env=env, close_fds=True)
        finally:
            os.close(slave)
        os.set_blocking(self.master, False)
        self.notifier = QSocketNotifier(self.master, QSocketNotifier.Type.Read, self)
        self.notifier.activated.connect(self._read)
        self.closed = False

    @staticmethod
    def _winsize(fd, cols, rows, w=0, h=0):
        try:
            fcntl.ioctl(fd, termios.TIOCSWINSZ, struct.pack("HHHH", rows, cols, w, h))
        except OSError:
            pass

    def _read(self, *a):
        got = False
        for _ in range(4):
            try:
                data = os.read(self.master, 16384)
            except BlockingIOError:
                break
            except OSError:
                data = b""
            if not data:
                self._close()
                return
            self.stream.feed(data)
            got = True
        if got:
            self.updated.emit()

    def write(self, data):
        if self.closed:
            return
        view = memoryview(data)
        deadline = time.monotonic() + 2
        while view and time.monotonic() < deadline:
            try:
                n = os.write(self.master, view)
                view = view[n:]
            except BlockingIOError:
                time.sleep(0.002)
            except OSError:
                return

    def resize(self, cols, rows, w=0, h=0):
        if cols < 2 or rows < 1:
            return
        if (cols, rows) != (self.screen.columns, self.screen.lines):
            self.screen.resize(rows, cols)
            self._winsize(self.master, cols, rows, w, h)

    def shell_pid(self):
        return self.proc.pid

    def foreground(self):
        """Nombre del proceso en primer plano (para el título y el aviso al cerrar)."""
        try:
            pg = os.tcgetpgrp(self.master)
            with open(f"/proc/{pg}/comm") as f:
                return pg, f.read().strip()
        except OSError:
            return None, ""

    def cwd(self):
        for pid in (self.foreground()[0], self.proc.pid):
            try:
                return os.readlink(f"/proc/{pid}/cwd")
            except (OSError, TypeError):
                continue
        return HOME

    def busy(self):
        pg, name = self.foreground()
        try:
            shell_pg = os.getpgid(self.proc.pid)
        except OSError:
            return False
        return pg is not None and pg != shell_pg and name not in ("bash", "zsh", "fish", "sh")

    def _close(self):
        if self.closed:
            return
        self.closed = True
        self.notifier.setEnabled(False)
        try:
            os.close(self.master)
        except OSError:
            pass
        try:
            self.proc.wait(timeout=0.2)
        except Exception:
            pass
        self.finished.emit()

    def terminate(self):
        if not self.closed:
            try:
                os.killpg(os.getpgid(self.proc.pid), signal.SIGHUP)
            except OSError:
                pass
            self._close()


KEYS = {
    Qt.Key.Key_Up: "A", Qt.Key.Key_Down: "B", Qt.Key.Key_Right: "C", Qt.Key.Key_Left: "D",
    Qt.Key.Key_Home: "H", Qt.Key.Key_End: "F",
}
TILDE = {Qt.Key.Key_Insert: 2, Qt.Key.Key_Delete: 3, Qt.Key.Key_PageUp: 5, Qt.Key.Key_PageDown: 6,
         Qt.Key.Key_F5: 15, Qt.Key.Key_F6: 17, Qt.Key.Key_F7: 18, Qt.Key.Key_F8: 19, Qt.Key.Key_F9: 20,
         Qt.Key.Key_F10: 21, Qt.Key.Key_F11: 23, Qt.Key.Key_F12: 24}
SS3 = {Qt.Key.Key_F1: "P", Qt.Key.Key_F2: "Q", Qt.Key.Key_F3: "R", Qt.Key.Key_F4: "S"}
PAD_X, PAD_Y = 12, 6


class TermView(QWidget):
    titleChanged = pyqtSignal()
    closed = pyqtSignal()

    def __init__(self, win, cwd=None, argv=None):
        super().__init__()
        self.win = win
        self.setFocusPolicy(Qt.FocusPolicy.StrongFocus)
        self.setAttribute(Qt.WidgetAttribute.WA_InputMethodEnabled)
        self.setAttribute(Qt.WidgetAttribute.WA_OpaquePaintEvent, False)
        self.setMouseTracking(True)
        self.setCursor(Qt.CursorShape.IBeamCursor)
        self.offset = 0              # líneas desplazadas hacia el historial
        self.sel = None              # ((línea, col), (línea, col)) en coordenadas absolutas
        self._press = None
        self._clicks = (0, 0.0)
        self.set_font(S.cfg["font_size"])
        self.session = Session(80, 24, cwd, argv)
        self.session.updated.connect(self._schedule)
        self.session.finished.connect(self.closed.emit)
        self._timer = QTimer(self, singleShot=True, interval=8, timeout=self._refresh)
        self._last_title = ""
        self.setContextMenuPolicy(Qt.ContextMenuPolicy.CustomContextMenu)
        self.customContextMenuRequested.connect(self._menu)

    # ── fuente y tamaño
    def set_font(self, size):
        fam = S.cfg["font_family"]
        f = QFont(fam) if (fam and fam in QFontDatabase.families()) else None
        if f is None:
            fams = set(QFontDatabase.families())
            for cand in ("JetBrains Mono", "Hack", "Fira Code", "Source Code Pro", "Cascadia Code",
                         "Noto Sans Mono", "DejaVu Sans Mono", "Liberation Mono"):
                if cand in fams:
                    f = QFont(cand)
                    break
            if f is None:
                f = QFontDatabase.systemFont(QFontDatabase.SystemFont.FixedFont)
        f.setPointSizeF(max(6.0, min(40.0, float(size))))
        f.setStyleHint(QFont.StyleHint.Monospace)
        f.setFixedPitch(True)
        f.setKerning(False)
        self.font_n = f
        self.font_b = QFont(f)
        self.font_b.setWeight(QFont.Weight.Bold)
        self.font_i = QFont(f)
        self.font_i.setItalic(True)
        self.font_bi = QFont(self.font_b)
        self.font_bi.setItalic(True)
        fm = QFontMetricsF(f)
        self.cw = fm.horizontalAdvance("M")
        self.ch = round(fm.height() + 2)
        self.asc = fm.ascent() + 1
        if hasattr(self, "session"):
            self._fit()
            self.update()

    def _fit(self):
        cols = max(2, int((self.width() - PAD_X * 2) // self.cw))
        rows = max(1, int((self.height() - PAD_Y * 2) // self.ch))
        self.session.resize(cols, rows, self.width(), self.height())

    def resizeEvent(self, e):
        super().resizeEvent(e)
        self._fit()

    # ── actualización
    def _schedule(self):
        if not self._timer.isActive():
            self._timer.start()

    def _refresh(self):
        if self.session.screen.title != self._last_title:
            self._last_title = self.session.screen.title
            self.titleChanged.emit()
        self.session.screen.dirty.clear()
        self.update()

    def title(self):
        t = self.session.screen.title.strip()
        if t:
            return t
        _, name = self.session.foreground()
        cwd = self.session.cwd()
        short = "~" + cwd[len(HOME):] if cwd.startswith(HOME) else cwd
        return f"{name} — {short}" if name else short

    # ── líneas visibles (historial + pantalla)
    def _total(self):
        return len(self.session.screen.history) + self.session.screen.lines

    def _line(self, idx):
        scr = self.session.screen
        h = len(scr.history)
        if idx < h:
            return scr.history[idx]
        return scr.buffer[idx - h]

    def _top(self):
        return len(self.session.screen.history) - self.offset

    def _abs(self, idx):
        return idx + self.session.screen.dropped

    def _rel(self, a):
        return a - self.session.screen.dropped

    # ── pintado
    def paintEvent(self, e):
        th = S.theme
        scr = self.session.screen
        p = QPainter(self)
        p.setRenderHint(QPainter.RenderHint.TextAntialiasing)
        cols, rows = scr.columns, scr.lines
        top = self._top()
        default = scr.default_char
        sel = self._norm_sel()
        clip = e.rect()
        for r in range(rows):
            y = PAD_Y + r * self.ch
            if y + self.ch < clip.top() or y > clip.bottom():
                continue
            idx = top + r
            line = self._line(idx)
            x = 0
            while x < cols:
                c = line.get(x, default)
                key = (c.fg, c.bg, c.bold, c.italics, c.underscore, c.strikethrough, c.reverse)
                start = x
                chars = []
                while x < cols:
                    c2 = line.get(x, default)
                    if (c2.fg, c2.bg, c2.bold, c2.italics, c2.underscore, c2.strikethrough, c2.reverse) != key:
                        break
                    chars.append(c2.data)
                    x += 1
                self._draw_run(p, th, start, y, chars, key)
            if sel:
                a = self._abs(idx)
                (sl, sc), (el, ec) = sel
                if sl <= a <= el:
                    c0 = sc if a == sl else 0
                    c1 = ec if a == el else cols
                    if c1 > c0:
                        p.fillRect(QRectF(PAD_X + c0 * self.cw, y, (c1 - c0) * self.cw, self.ch), th.sel)
        # cursor
        if self.offset == 0 and not scr.cursor.hidden and scr.cursor.y < rows:
            cx = PAD_X + min(scr.cursor.x, cols - 1) * self.cw
            cy = PAD_Y + scr.cursor.y * self.ch
            r = QRectF(cx, cy, self.cw, self.ch)
            p.setRenderHint(AA)
            if self.hasFocus():
                p.setPen(Qt.PenStyle.NoPen)
                p.setBrush(th.cursor)
                p.drawRoundedRect(r.adjusted(0, 1, 0, -1), 2, 2)
                ch = scr.buffer[scr.cursor.y].get(scr.cursor.x, default).data
                if ch.strip():
                    p.setFont(self.font_n)
                    p.setPen(th.opaque_bg)
                    p.drawText(QPointF(cx, cy + self.asc), ch)
            else:
                p.setBrush(Qt.BrushStyle.NoBrush)
                p.setPen(QPen(th.cursor, 1.2))
                p.drawRoundedRect(r.adjusted(.6, 1.6, -.6, -1.6), 2, 2)
        # indicador de desplazamiento
        total = self._total()
        if self.offset > 0 and total > rows:
            p.setRenderHint(AA)
            h = max(30.0, self.height() * rows / total)
            y = (self.height() - h) * (1 - self.offset / max(1, len(scr.history)))
            p.setPen(Qt.PenStyle.NoPen)
            p.setBrush(QColor(255, 255, 255, 90) if th.dark else QColor(0, 0, 0, 70))
            p.drawRoundedRect(QRectF(self.width() - 7, y, 4, h), 2, 2)

    def _draw_run(self, p, th, col, y, chars, key):
        fg, bg, bold, italics, under, strike, reverse = key
        fgc = th.fg if fg == "default" else th.color(fg, bold)
        bgc = None if bg == "default" else th.color(bg)
        if reverse:
            fgc, bgc = (th.opaque_bg if bgc is None else bgc), fgc
        x0 = PAD_X + col * self.cw
        w = len(chars) * self.cw
        if bgc is not None:
            p.fillRect(QRectF(x0, y, w, self.ch), bgc)
        text = "".join(chars)
        if not text.strip() and not under and not strike:
            return
        p.setFont(self.font_bi if (bold and italics) else self.font_b if bold else self.font_i if italics else self.font_n)
        p.setPen(fgc)
        if text.isascii():
            p.drawText(QPointF(x0, y + self.asc), text)
        else:
            for i, chh in enumerate(chars):
                if chh and chh != " ":
                    p.drawText(QPointF(x0 + i * self.cw, y + self.asc), chh)
        if under:
            p.drawLine(QPointF(x0, y + self.ch - 2), QPointF(x0 + w, y + self.ch - 2))
        if strike:
            p.drawLine(QPointF(x0, y + self.ch / 2), QPointF(x0 + w, y + self.ch / 2))

    def focusInEvent(self, e):
        if (1004 << 5) in self.session.screen.mode:
            self.session.write(b"\x1b[I")
        self.update()

    def focusOutEvent(self, e):
        if (1004 << 5) in self.session.screen.mode:
            self.session.write(b"\x1b[O")
        self.update()

    # ── teclado
    def focusNextPrevChild(self, nxt):
        return False

    def event(self, e):
        if e.type() == QEvent.Type.ShortcutOverride:
            mods = e.modifiers()
            ctrl_shift = (mods & Qt.KeyboardModifier.ControlModifier) and (mods & Qt.KeyboardModifier.ShiftModifier)
            if not ctrl_shift and e.key() not in (Qt.Key.Key_PageUp, Qt.Key.Key_PageDown, Qt.Key.Key_F4) and \
                    not (e.key() == Qt.Key.Key_Insert and mods & Qt.KeyboardModifier.ShiftModifier):
                e.accept()   # que las teclas lleguen a la terminal y no a los atajos
                return True
        return super().event(e)

    def keyPressEvent(self, e):
        data = self._encode_key(e)
        if data:
            self.offset = 0
            self.sel = None
            self.session.write(data)
            self.update()

    def _encode_key(self, e):
        k = e.key()
        mods = e.modifiers() & ~Qt.KeyboardModifier.KeypadModifier
        ctrl = bool(mods & Qt.KeyboardModifier.ControlModifier)
        alt = bool(mods & Qt.KeyboardModifier.AltModifier)
        shift = bool(mods & Qt.KeyboardModifier.ShiftModifier)
        scr = self.session.screen
        m = 1 + (1 if shift else 0) + (2 if alt else 0) + (4 if ctrl else 0)
        if k in KEYS:
            ch = KEYS[k]
            if m > 1:
                return f"\x1b[1;{m}{ch}".encode()
            if DECCKM in scr.mode and k not in (Qt.Key.Key_Home, Qt.Key.Key_End):
                return f"\x1bO{ch}".encode()
            return f"\x1b[{ch}".encode()
        if k in TILDE:
            n = TILDE[k]
            return (f"\x1b[{n};{m}~" if m > 1 else f"\x1b[{n}~").encode()
        if k in SS3:
            return (f"\x1b[1;{m}{SS3[k]}" if m > 1 else f"\x1bO{SS3[k]}").encode()
        if k in (Qt.Key.Key_Return, Qt.Key.Key_Enter):
            return b"\x1b\r" if alt else b"\r"
        if k == Qt.Key.Key_Backspace:
            return b"\x1b\x7f" if alt else (b"\x08" if ctrl else b"\x7f")
        if k == Qt.Key.Key_Tab:
            return b"\t"
        if k == Qt.Key.Key_Backtab:
            return b"\x1b[Z"
        if k == Qt.Key.Key_Escape:
            return b"\x1b"
        if ctrl and not shift:
            if Qt.Key.Key_A <= k <= Qt.Key.Key_Z:
                b = bytes([k - Qt.Key.Key_A + 1])
                return b"\x1b" + b if alt else b
            special = {Qt.Key.Key_Space: b"\x00", Qt.Key.Key_BracketLeft: b"\x1b", Qt.Key.Key_Backslash: b"\x1c",
                       Qt.Key.Key_BracketRight: b"\x1d", Qt.Key.Key_AsciiCircum: b"\x1e", Qt.Key.Key_Underscore: b"\x1f",
                       Qt.Key.Key_Minus: b"\x1f", Qt.Key.Key_Slash: b"\x1f", Qt.Key.Key_2: b"\x00"}
            if k in special:
                return special[k]
        t = e.text()
        if t:
            b = t.encode("utf-8", "replace")
            return b"\x1b" + b if alt and not ctrl else b
        return b""

    def inputMethodEvent(self, e):
        t = e.commitString()
        if t:
            self.offset = 0
            self.session.write(t.encode())
        e.accept()

    def inputMethodQuery(self, q):
        if q == Qt.InputMethodQuery.ImCursorRectangle:
            scr = self.session.screen
            return QRect(int(PAD_X + scr.cursor.x * self.cw), int(PAD_Y + scr.cursor.y * self.ch), int(self.cw), self.ch)
        return super().inputMethodQuery(q)

    # ── portapapeles
    def paste(self, mode=None):
        cb = QGuiApplication.clipboard()
        t = cb.text(mode) if mode is not None else cb.text()
        if not t:
            return
        t = t.replace("\r\n", "\r").replace("\n", "\r")
        if (2004 << 5) in self.session.screen.mode:
            t = "\x1b[200~" + t + "\x1b[201~"
        self.offset = 0
        self.session.write(t.encode())

    def copy(self):
        t = self.selected_text()
        if t:
            QGuiApplication.clipboard().setText(t)

    def selected_text(self):
        sel = self._norm_sel()
        if not sel:
            return ""
        (sl, sc), (el, ec) = sel
        out, joined = [], False
        cols = self.session.screen.columns
        default = self.session.screen.default_char
        for a in range(sl, el + 1):
            idx = self._rel(a)
            if idx < 0 or idx >= self._total():
                continue
            line = self._line(idx)
            c0 = sc if a == sl else 0
            c1 = ec if a == el else cols
            text = "".join(line.get(x, default).data for x in range(c0, c1))
            wrapped = WRAP in line and c1 == cols
            if not wrapped:
                text = text.rstrip()
            if joined and out:
                out[-1] += text
            else:
                out.append(text)
            joined = wrapped
        return "\n".join(out)

    def select_all(self):
        self.sel = ((self._abs(0), 0), (self._abs(self._total() - 1), self.session.screen.columns))
        self.update()

    def clear_scrollback(self):
        self.session.screen.clear_history()
        self.offset = 0
        self.sel = None
        self.session.write(b"\x0c")

    # ── ratón
    def _cell(self, pos):
        col = int(max(0, min(self.session.screen.columns, round((pos.x() - PAD_X) / self.cw))))
        row = int(max(0, min(self.session.screen.lines - 1, (pos.y() - PAD_Y) // self.ch)))
        return row, col

    def _norm_sel(self):
        if not self.sel:
            return None
        a, b = self.sel
        if a == b:
            return None
        return (a, b) if a <= b else (b, a)

    def _mouse_mode(self):
        md = self.session.screen.mode
        return any((n << 5) in md for n in (1000, 1002, 1003))

    def _send_mouse(self, button, pos, release=False, motion=False):
        row, col = self._cell(pos)
        col = min(col, self.session.screen.columns - 1)
        b = button + (32 if motion else 0)
        if (1006 << 5) in self.session.screen.mode:
            self.session.write(f"\x1b[<{b};{col + 1};{row + 1}{'m' if release else 'M'}".encode())
        else:
            if release:
                b = 3
            self.session.write(bytes([27, 91, 77, 32 + b, 32 + min(col + 1, 223), 32 + min(row + 1, 223)]))

    BTN = {Qt.MouseButton.LeftButton: 0, Qt.MouseButton.MiddleButton: 1, Qt.MouseButton.RightButton: 2}

    def mousePressEvent(self, e):
        self.setFocus()
        if self._mouse_mode() and not (e.modifiers() & Qt.KeyboardModifier.ShiftModifier):
            if e.button() in self.BTN:
                self._send_mouse(self.BTN[e.button()], e.position())
            return
        if e.button() == Qt.MouseButton.MiddleButton:
            self.paste(QGuiApplication.clipboard().Mode.Selection)
            return
        if e.button() != Qt.MouseButton.LeftButton:
            return
        row, col = self._cell(e.position())
        a = self._abs(self._top() + row)
        n, t = self._clicks
        now = time.monotonic()
        n = n + 1 if now - t < 0.4 else 1
        self._clicks = (n, now)
        if n == 2:
            self._select_word(a, col)
        elif n >= 3:
            self.sel = ((a, 0), (a, self.session.screen.columns))
            self._to_primary()
        else:
            self.sel = ((a, col), (a, col))
        self._press = n
        self.update()

    def mouseMoveEvent(self, e):
        if self._mouse_mode() and (e.buttons() & Qt.MouseButton.LeftButton) and \
                not (e.modifiers() & Qt.KeyboardModifier.ShiftModifier):
            if (1002 << 5) in self.session.screen.mode or (1003 << 5) in self.session.screen.mode:
                self._send_mouse(0, e.position(), motion=True)
            return
        if self._press == 1 and e.buttons() & Qt.MouseButton.LeftButton and self.sel:
            row, col = self._cell(e.position())
            if e.position().y() < 0 and self.offset < len(self.session.screen.history):
                self.offset += 1
            elif e.position().y() > self.height() and self.offset > 0:
                self.offset -= 1
            self.sel = (self.sel[0], (self._abs(self._top() + row), col))
            self.update()

    def mouseReleaseEvent(self, e):
        if self._mouse_mode() and not (e.modifiers() & Qt.KeyboardModifier.ShiftModifier):
            if e.button() in self.BTN:
                self._send_mouse(self.BTN[e.button()], e.position(), release=True)
            return
        if e.button() == Qt.MouseButton.LeftButton:
            self._press = None
            self._to_primary()

    def _to_primary(self):
        t = self.selected_text()
        cb = QGuiApplication.clipboard()
        if t and cb.supportsSelection():
            cb.setText(t, cb.Mode.Selection)

    def _select_word(self, a, col):
        line = self._line(self._rel(a))
        default = self.session.screen.default_char
        cols = self.session.screen.columns

        def ok(x):
            ch = line.get(x, default).data
            return bool(ch) and (ch.isalnum() or ch in "-_./~:@%+=#?&")
        if col >= cols or not ok(col):
            self.sel = ((a, col), (a, min(col + 1, cols)))
            return
        s = col
        while s > 0 and ok(s - 1):
            s -= 1
        t = col
        while t < cols and ok(t):
            t += 1
        self.sel = ((a, s), (a, t))
        self._to_primary()

    def wheelEvent(self, e):
        dy = e.angleDelta().y()
        if dy == 0:
            return
        steps = max(1, abs(dy) // 40)
        scr = self.session.screen
        if self._mouse_mode():
            for _ in range(steps):
                self._send_mouse(64 if dy > 0 else 65, e.position())
            return
        if scr.alt is not None:
            seq = (b"\x1bOA" if DECCKM in scr.mode else b"\x1b[A") if dy > 0 else \
                  (b"\x1bOB" if DECCKM in scr.mode else b"\x1b[B")
            self.session.write(seq * steps)
            return
        self.offset = max(0, min(len(scr.history), self.offset + (steps if dy > 0 else -steps)))
        self.update()

    def scroll_page(self, d):
        scr = self.session.screen
        self.offset = max(0, min(len(scr.history), self.offset + d * max(1, scr.lines - 1)))
        self.update()

    def open_files(self):
        cwd = self.session.cwd()
        exe = shutil.which("tahoe-files") or os.path.expanduser("~/.local/bin/tahoe-files")
        if os.path.exists(exe):
            subprocess.Popen([exe, cwd], start_new_session=True)
        else:
            from PyQt6.QtCore import QUrl
            from PyQt6.QtGui import QDesktopServices
            QDesktopServices.openUrl(QUrl.fromLocalFile(cwd))

    def _menu(self, pos):
        m = QMenu(self)
        a = m.addAction("Copiar", self.copy)
        a.setEnabled(bool(self._norm_sel()))
        m.addAction("Pegar", self.paste)
        m.addAction("Seleccionar todo", self.select_all)
        m.addSeparator()
        m.addAction("Limpiar historial", self.clear_scrollback)
        fichas = [("Copiar", "copiar", "#2f7bff", self.copy, bool(self._norm_sel())),
                  ("Pegar", "pegar", "#8a4be8", self.paste),
                  ("Todo", "todo", "#e0489c", self.select_all),
                  ("Limpiar", "basura", "#5a6478", self.clear_scrollback)]
        for a in m.actions():
            if a.text() in ("Copiar", "Pegar", "Seleccionar todo", "Limpiar historial"):
                m.removeAction(a)
        import menu_isla
        menu_isla.mostrar(m, fichas, self.mapToGlobal(pos), S.theme.fg)


