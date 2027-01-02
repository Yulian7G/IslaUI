#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""Terminal Isla: terminal de cristal con pestañas, colores y barra de estado.

Uso: terminal-isla [--workdir CARPETA] [-e ORDEN [ARGUMENTOS…]]
"""
import configparser
import json
import math
import os
import re
import shlex
import shutil
import subprocess
import sys

def _fast_cli_exit():
    args = sys.argv[1:]
    head = args[:args.index("-e")] if "-e" in args else args
    if any(a in ("-v", "-V", "--version") for a in head):
        print("Terminal Isla 1.7")
        raise SystemExit(0)

_fast_cli_exit()
import time
import traceback

HERE = os.path.dirname(os.path.abspath(__file__))
# instalada, el motor está al lado; en el código fuente se comparte con Archivos
for _d in (HERE, os.path.join(HERE, "..", "archivos")):
    if os.path.exists(os.path.join(_d, "terminal_core.py")):
        sys.path.append(os.path.abspath(_d))
        break
sys.path.insert(0, HERE)
sys.path.append(os.path.normpath(os.path.join(HERE, "../../plasmoide/contents/scripts")))

import menu_isla  # noqa: E402
import terminal_core as tc  # noqa: E402
from cristal import XDG_CONFIG, KWinGlass, cristal_glass_default  # noqa: E402

from PyQt6.QtCore import (QEasingCurve, QEvent, QPointF, QRectF, Qt, QTimer, QUrl, QVariantAnimation)  # noqa: E402
from PyQt6.QtGui import (QBrush, QColor, QDesktopServices, QFont, QFontMetricsF, QIcon, QImage, QKeySequence, QLinearGradient,  # noqa: E402
                         QPainter, QPainterPath, QPen, QRadialGradient, QShortcut, QTransform)
from PyQt6.QtWidgets import (QApplication, QGraphicsOpacityEffect, QHBoxLayout, QInputDialog, QLineEdit,  # noqa: E402
                             QMenu, QMessageBox, QStackedWidget, QVBoxLayout, QWidget)

APP_ID = "terminal-isla"
APP_NAME = "Terminal Isla"
CONF = os.path.join(XDG_CONFIG, "terminal-isla.json")
AA = QPainter.RenderHint.Antialiasing
RADIUS, GRIP, BAR, FOOT = 18, 5, 46, 32
URL = re.compile(r"(?:https?|ftp|file)://[^\s<>\"`]+")

# «Isla Cristal» es el vidrio neutro de las demás apps; el resto pintan el fondo con colores en movimiento
# nombre: (tres colores de los detalles, color del cursor)
CRISTAL = "Isla Cristal"
COLORS = {
    CRISTAL: (("#5ee7ff", "#2f7bff", "#7b3ff0"), "#5ee7ff"),
    "Isla": (("#5ee7ff", "#2f7bff", "#7b3ff0"), "#5ee7ff"),
    "Aurora": (("#5fffc0", "#14b8a6", "#2563eb"), "#5fe3a1"),
    "Atardecer": (("#ffd36e", "#ff6f61", "#c23ea0"), "#ffb457"),
    "Uva": (("#ff8ad4", "#a855f7", "#4f46e5"), "#d8a4ff"),
    "Grafito": (("#c9ced8", "#7b8291", "#3d4352"), "#e8e9ef"),
}


def load_conf():
    conf = {"theme": CRISTAL, "opacity": None, "font_size": 11.0}
    try:
        with open(CONF, encoding="utf-8") as f:
            conf.update(json.load(f))
    except (OSError, ValueError):
        pass
    conf.pop("color", None)          # clave antigua: todos empiezan en Isla Cristal
    if conf["theme"] not in COLORS:
        conf["theme"] = CRISTAL
    return conf


def save_conf(conf):
    try:
        os.makedirs(os.path.dirname(CONF), exist_ok=True)
        with open(CONF, "w", encoding="utf-8") as f:
            json.dump(conf, f)
    except OSError:
        pass


def alpha(color, a):
    c = QColor(color)
    c.setAlphaF(max(0.0, min(1.0, a)))
    return c


def anim(parent, ms, on_value, curve=QEasingCurve.Type.OutCubic):
    a = QVariantAnimation(parent, duration=ms)
    a.setEasingCurve(curve)
    a.valueChanged.connect(on_value)
    return a


def rim_light(r):
    """Degradado del filo de vidrio, igual que LiquidRim.qml."""
    g = QLinearGradient(r.topLeft(), QPointF(r.x() + min(r.width(), r.height() * 2), r.bottom()))
    for pos, a in ((0.0, .55), (0.35, .066), (0.65, .035), (1.0, .35)):
        g.setColorAt(pos, alpha("#ffffff", a))
    return g


def git_branch(path):
    """Rama del repositorio en el que está la carpeta, sin ejecutar git."""
    while path and path != "/":
        g = os.path.join(path, ".git")
        try:
            if os.path.isfile(g):
                with open(g, encoding="utf-8") as f:
                    g = os.path.join(path, f.read().split(":", 1)[1].strip())
            if os.path.isdir(g):
                with open(os.path.join(g, "HEAD"), encoding="utf-8") as f:
                    head = f.read().strip()
                return head.split("/", 2)[-1] if head.startswith("ref:") else head[:7]
        except (OSError, IndexError):
            return ""
        path = os.path.dirname(path)
    return ""


def fondos_quietos():
    """Opción de «Rendimiento» de IslaUI."""
    try:
        with open(os.path.join(XDG_CONFIG, "islaui", "ajustes.json"), encoding="utf-8") as f:
            return json.load(f).get("fondosQuietos") is True
    except (OSError, ValueError):
        return False


class Term(tc.TermView):
    """La vista de Archivos con un cursor que se desliza, brilla y respira."""

    def __init__(self, win, cwd=None, argv=None):
        super().__init__(win, cwd, argv)
        self.pos_now = self.pos_from = self.pos_to = None
        self.glide = anim(self, 90, self._glide)
        self.glide.setStartValue(0.0)
        self.glide.setEndValue(1.0)
        self.born = time.monotonic()
        self.breath = QTimer(self, interval=50, timeout=self._breathe)
        self.breath.start()
        self.setAcceptDrops(True)
        self.found = None

    def event(self, e):
        if e.type() == QEvent.Type.ShortcutOverride:
            ctrl = e.modifiers() & Qt.KeyboardModifier.ControlModifier
            if e.key() == Qt.Key.Key_F11 or (ctrl and e.key() in (Qt.Key.Key_Plus, Qt.Key.Key_Minus,
                                                                  Qt.Key.Key_Equal, Qt.Key.Key_0)):
                return QWidget.event(self, e)        # que actúe el atajo de la ventana
        return super().event(e)

    # ── enlaces: Ctrl+clic
    def link_at(self, pos):
        row, col = self._cell(pos)
        line = self._line(self._top() + row)
        default = self.session.screen.default_char
        text = "".join((line.get(x, default).data or " ")[:1] for x in range(self.session.screen.columns))
        for m in URL.finditer(text):
            if m.start() <= col < m.end():
                return m.group(0).rstrip(".,;:)]}'\"")
        return ""

    def mousePressEvent(self, e):
        if e.button() == Qt.MouseButton.LeftButton and e.modifiers() & Qt.KeyboardModifier.ControlModifier:
            link = self.link_at(e.position())
            if link:
                QDesktopServices.openUrl(QUrl(link))
                return
        super().mousePressEvent(e)

    # ── arrastrar archivos: se escribe su ruta
    def dragEnterEvent(self, e):
        if e.mimeData().hasUrls() or e.mimeData().hasText():
            e.acceptProposedAction()

    def dropEvent(self, e):
        md = e.mimeData()
        if md.hasUrls():
            text = " ".join(shlex.quote(u.toLocalFile() or u.toString()) for u in md.urls()) + " "
        else:
            text = md.text()
        self.session.write(text.encode())
        self.setFocus()
        e.acceptProposedAction()

    # ── buscar en lo que ya salió
    def find(self, needle, older=True):
        needle = needle.lower()
        if not needle:
            self.sel = self.found = None
            self.update()
            return False
        scr = self.session.screen
        default = scr.default_char
        hits = []
        for i in range(self._total()):
            line = self._line(i)
            text = "".join((line.get(x, default).data or " ")[:1] for x in range(scr.columns)).lower()
            start = text.find(needle)
            while start >= 0:
                hits.append((i + scr.dropped, start))
                start = text.find(needle, start + 1)
        if not hits:
            self.sel = self.found = None
            self.update()
            return False
        if older:
            prev = [h for h in hits if self.found is None or h < self.found]
            self.found = prev[-1] if prev else hits[-1]
        else:
            nxt = [h for h in hits if self.found is None or h > self.found]
            self.found = nxt[0] if nxt else hits[0]
        a, col = self.found
        self.sel = ((a, col), (a, col + len(needle)))
        idx = a - scr.dropped
        self.offset = max(0, min(len(scr.history), len(scr.history) - idx + scr.lines // 2))
        self.update()
        return True

    def _menu(self, pos):
        m = QMenu(self)
        link = self.link_at(QPointF(pos))
        if link:
            m.addAction("Abrir enlace", lambda: QDesktopServices.openUrl(QUrl(link)))
            m.addAction("Copiar enlace", lambda: QApplication.clipboard().setText(link))
            m.addSeparator()
        m.addAction("Copiar\tCtrl+Shift+C", self.copy).setEnabled(bool(self._norm_sel()))
        m.addAction("Pegar\tCtrl+Shift+V", self.paste)
        m.addAction("Seleccionar todo", self.select_all)
        m.addAction("Buscar…\tCtrl+Shift+F", self.win.search)
        m.addSeparator()
        m.addAction("Abrir esta carpeta", self.open_files)
        fichas = [("Copiar", "copiar", "#2f7bff", self.copy, bool(self._norm_sel())),
                  ("Pegar", "pegar", "#8a4be8", self.paste),
                  ("Buscar", "buscar", "#e0489c", self.win.search),
                  ("Ventana", "ventana", "#2e9d6a", self.win.new_window)]
        for a in m.actions():
            if a.text().split("\t")[0] in ("Copiar", "Pegar", "Buscar…"):
                m.removeAction(a)
        m.addAction("Limpiar historial", self.clear_scrollback)
        menu_isla.mostrar(m, fichas, self.mapToGlobal(pos), tc.S.theme.fg,
                          lambda v, r, radio: self.win.kwin.apply(v, r, radio, True))

    def _cursor_rect(self):
        scr = self.session.screen
        if self.offset or scr.cursor.hidden or scr.cursor.y >= scr.lines:
            return None
        return QRectF(tc.PAD_X + min(scr.cursor.x, scr.columns - 1) * self.cw,
                      tc.PAD_Y + scr.cursor.y * self.ch, self.cw, self.ch)

    def _glide(self, t):
        if self.pos_from is not None and self.pos_to is not None:
            a, b = self.pos_from, self.pos_to
            self.pos_now = QPointF(a.x() + (b.x() - a.x()) * t, a.y() + (b.y() - a.y()) * t)
            self.update()

    def _breathe(self):
        if self.isVisible() and self.hasFocus() and self.pos_now is not None:
            self.update(QRectF(self.pos_now.x() - 8, self.pos_now.y() - 6, self.cw + 16, self.ch + 12).toRect())

    def paintEvent(self, e):
        scr = self.session.screen
        hidden = scr.cursor.hidden
        r = self._cursor_rect()
        scr.cursor.hidden = True          # el cursor de siempre no se dibuja: va el de abajo
        try:
            super().paintEvent(e)
        finally:
            scr.cursor.hidden = hidden
        if r is None:
            self.pos_now = None
            return
        target = r.topLeft()
        if self.pos_now is None:
            self.pos_now = self.pos_to = target
        elif target != self.pos_to:
            self.pos_from, self.pos_to = self.pos_now, target
            self.glide.stop()
            self.glide.start()
        color = tc.S.theme.cursor
        shape = scr.cursor_shape
        box = QRectF(self.pos_now.x(), self.pos_now.y() + 1, self.cw, self.ch - 2)
        if shape in (3, 4):
            box = QRectF(box.x(), box.bottom() - 2.5, box.width(), 2.5)
        elif shape in (5, 6):
            box = QRectF(box.x(), box.y(), 2.2, box.height())
        p = QPainter(self)
        p.setRenderHint(AA)
        if not self.hasFocus():
            p.setBrush(Qt.BrushStyle.NoBrush)
            p.setPen(QPen(color, 1.2))
            p.drawRoundedRect(box.adjusted(.6, .6, -.6, -.6), 3, 3)
            return
        wave = 0.5 + 0.5 * math.cos((time.monotonic() - self.born) * 4.2)
        p.setPen(Qt.PenStyle.NoPen)
        for grow, a in ((5, .06), (3, .11), (1.4, .18)):
            p.setBrush(alpha(color, a * (0.4 + wave)))
            p.drawRoundedRect(box.adjusted(-grow, -grow, grow, grow), 3 + grow, 3 + grow)
        p.setBrush(alpha(color, 0.55 + 0.45 * wave))
        p.drawRoundedRect(box, 3, 3)
        if target == self.pos_now and shape < 3:
            ch = scr.buffer[scr.cursor.y].get(scr.cursor.x, scr.default_char).data
            if ch.strip():
                p.setFont(self.font_n)
                p.setPen(QColor("#10121a") if tc.S.theme.dark else QColor("#ffffff"))
                p.drawText(QPointF(box.x(), self.pos_now.y() + self.asc), ch)


class SearchBar(QLineEdit):
    """Cápsula de búsqueda: Intro hacia atrás, Mayús+Intro hacia delante, Esc cierra."""

    def __init__(self, win):
        super().__init__(win)
        self.win = win
        self.setPlaceholderText("Buscar…  (Intro: anterior)")
        self.setFixedSize(270, 32)
        self.textChanged.connect(self._new)
        self.hide()

    def _new(self, text):
        t = self.win.current()
        t.found = None
        ok = t.find(text)
        self.setProperty("missing", bool(text) and not ok)
        self.restyle()

    def restyle(self):
        th = tc.S.theme
        bg = "rgba(40,40,44,235)" if th.dark else "rgba(255,255,255,240)"
        edge = "#ff6b6b" if self.property("missing") else "rgba(128,128,140,110)"
        self.setStyleSheet(f"QLineEdit {{ background: {bg}; color: {th.fg.name()}; border: 1px solid {edge};"
                           " border-radius: 16px; padding: 0 14px; }")

    def open(self):
        self.restyle()
        self.move(self.win.width() - self.width() - 20, BAR + GRIP + 6)
        self.show()
        self.raise_()
        self.setFocus()
        self.selectAll()

    def keyPressEvent(self, e):
        if e.key() == Qt.Key.Key_Escape:
            self.hide()
            t = self.win.current()
            t.sel = t.found = None
            t.offset = 0
            t.setFocus()
            t.update()
        elif e.key() in (Qt.Key.Key_Return, Qt.Key.Key_Enter):
            self.win.current().find(self.text(), not e.modifiers() & Qt.KeyboardModifier.ShiftModifier)
        else:
            super().keyPressEvent(e)


def botones_derecha():
    """Lado del semáforo elegido en Configuración de Isla."""
    try:
        with open(os.path.expanduser("~/.config/islaui/botones")) as f:
            return f.read().startswith("derecha")
    except OSError:
        return False


class TitleBar(QWidget):
    """Semáforo, pestañas con una píldora que se desliza, «+» y colores."""

    LIGHTS = ["#FF5F57", "#FEBC2E", "#28C840"]

    def __init__(self, win):
        super().__init__(win)
        self.win = win
        self.setFixedHeight(BAR)
        self.setMouseTracking(True)
        self.hot = None
        self.derecha = botones_derecha()
        self.pill = QRectF()
        self.move_anim = anim(self, 320, self._slide, QEasingCurve.Type.OutBack)

    # ── geometría
    def _lights(self):
        # cerrar, minimizar, maximizar; a la derecha, cerrar queda en la esquina
        x0, orden = (self.width() - 71, (2, 0, 1)) if self.derecha else (16, (0, 1, 2))
        return [QRectF(x0 + i * 21, BAR / 2 - 6.5, 13, 13) for i in orden]

    def _buttons(self):
        n = max(1, len(self.win.terms))
        left = 12 if self.derecha else 92
        right = 76 if self.derecha else 0     # hueco del semáforo
        room = self.width() - left - 90 - right
        w = max(60.0, min(210.0, room / n))
        tabs = [QRectF(left + i * w, 8, w - 4, BAR - 16) for i in range(len(self.win.terms))]
        x = left + len(tabs) * w + 4
        return tabs, QRectF(x, 9, 28, 28), QRectF(self.width() - 44 - right, 9, 28, 28)

    def _close_rect(self, tab):
        return QRectF(tab.x() + 6, tab.center().y() - 8, 16, 16)

    def _hit(self, pos):
        for i, r in enumerate(self._lights()):
            if r.adjusted(-4, -4, 4, 4).contains(pos):
                return ("light", i)
        tabs, plus, palette = self._buttons()
        for i, r in enumerate(tabs):
            if r.contains(pos):
                return ("close" if self._close_rect(r).contains(pos) else "tab", i)
        if plus.contains(pos):
            return ("plus", 0)
        if palette.contains(pos):
            return ("palette", 0)
        return None

    # ── animación de la píldora
    def _slide(self, t):
        a, b = self.pill_from, self.pill_to
        self.pill = QRectF(a.x() + (b.x() - a.x()) * t, a.y(), a.width() + (b.width() - a.width()) * t, b.height())
        self.update()

    def sync(self, animate=True):
        tabs = self._buttons()[0]
        i = self.win.index()
        if not (0 <= i < len(tabs)):
            return
        if not animate or self.pill.isNull():
            self.pill = tabs[i]
            self.update()
            return
        self.pill_from, self.pill_to = QRectF(self.pill), tabs[i]
        self.move_anim.stop()
        self.move_anim.setStartValue(0.0)
        self.move_anim.setEndValue(1.0)
        self.move_anim.start()

    def resizeEvent(self, e):
        self.sync(False)

    # ── dibujo
    def paintEvent(self, e):
        th = tc.S.theme
        p = QPainter(self)
        p.setRenderHint(AA)
        active = self.win.isActiveWindow()
        for i, r in enumerate(self._lights()):
            p.setPen(Qt.PenStyle.NoPen)
            p.setBrush(QColor(self.LIGHTS[i]) if active or (self.hot and self.hot[0] == "light") else th.lights_off)
            p.drawEllipse(r)
            if self.hot and self.hot[0] == "light":
                p.setPen(QPen(QColor(0, 0, 0, 150), 1.4, cap=Qt.PenCapStyle.RoundCap))
                c = r.center()
                if i == 0:
                    p.drawLine(c + QPointF(-2.6, -2.6), c + QPointF(2.6, 2.6))
                    p.drawLine(c + QPointF(-2.6, 2.6), c + QPointF(2.6, -2.6))
                elif i == 1:
                    p.drawLine(c + QPointF(-3.3, 0), c + QPointF(3.3, 0))
                else:
                    p.drawLine(c + QPointF(-3, 0), c + QPointF(3, 0))
                    p.drawLine(c + QPointF(0, -3), c + QPointF(0, 3))
        tabs, plus, palette = self._buttons()
        g1, g2, g3 = (QColor(c) for c in COLORS[self.win.conf["theme"]][0])
        if not self.pill.isNull() and tabs:
            round_ = self.pill.height() / 2
            p.setPen(Qt.PenStyle.NoPen)
            if self.win.conf["theme"] == CRISTAL:
                p.setBrush(th.ctl_hover if th.dark else QColor(255, 255, 255, 150))
            else:
                grad = QLinearGradient(self.pill.topLeft(), self.pill.bottomRight())
                grad.setColorAt(0, alpha(g1, .34))
                grad.setColorAt(1, alpha(g3, .34))
                p.setBrush(grad)
            p.drawRoundedRect(self.pill, round_, round_)
            p.setBrush(Qt.BrushStyle.NoBrush)
            p.setPen(QPen(rim_light(self.pill), 1))
            p.drawRoundedRect(self.pill.adjusted(.5, .5, -.5, -.5), round_, round_)
        f = QFont(self.font())
        f.setPointSizeF(9.5)
        f.setWeight(QFont.Weight.DemiBold)
        p.setFont(f)
        cur = self.win.index()
        for i, r in enumerate(tabs):
            hover = self.hot is not None and self.hot[1] == i and self.hot[0] in ("tab", "close")
            if hover and i != cur:
                p.setPen(Qt.PenStyle.NoPen)
                p.setBrush(th.ctl)
                p.drawRoundedRect(r, r.height() / 2, r.height() / 2)
            if hover:
                c = self._close_rect(r)
                p.setPen(Qt.PenStyle.NoPen)
                p.setBrush(th.ctl_hover if self.hot[0] == "close" else th.ctl)
                p.drawEllipse(c)
                p.setPen(QPen(th.fg, 1.3, cap=Qt.PenCapStyle.RoundCap))
                m = c.center()
                p.drawLine(m + QPointF(-3, -3), m + QPointF(3, 3))
                p.drawLine(m + QPointF(-3, 3), m + QPointF(3, -3))
            p.setPen(th.fg if i == cur else th.secondary)
            room = r.adjusted(24, 0, -12, 0)
            text = QFontMetricsF(f).elidedText(getattr(self.win.terms[i], "name", "") or self.win.terms[i].title(), Qt.TextElideMode.ElideMiddle, room.width())
            p.drawText(room, Qt.AlignmentFlag.AlignCenter, text)
        for name, r in (("plus", plus), ("palette", palette)):
            p.setPen(Qt.PenStyle.NoPen)
            p.setBrush(th.ctl_hover if self.hot and self.hot[0] == name else th.ctl)
            p.drawEllipse(r)
        c = plus.center()
        p.setPen(QPen(th.fg, 1.6, cap=Qt.PenCapStyle.RoundCap))
        p.drawLine(c + QPointF(-5, 0), c + QPointF(5, 0))
        p.drawLine(c + QPointF(0, -5), c + QPointF(0, 5))
        dot = QLinearGradient(palette.topLeft(), palette.bottomRight())
        glass = self.win.conf["theme"] == CRISTAL
        dot.setColorAt(0, QColor(255, 255, 255, 235) if glass else g1)
        dot.setColorAt(.5, QColor(255, 255, 255, 90) if glass else g2)
        dot.setColorAt(1, QColor(255, 255, 255, 170) if glass else g3)
        p.setPen(QPen(QColor(255, 255, 255, 170), 1.4))
        p.setBrush(dot)
        p.drawEllipse(palette.adjusted(7, 7, -7, -7))

    # ── ratón
    def mouseMoveEvent(self, e):
        hot = self._hit(e.position())
        if hot != self.hot:
            self.hot = hot
            self.update()

    def leaveEvent(self, e):
        self.hot = None
        self.update()

    def mousePressEvent(self, e):
        hit = self._hit(e.position())
        if hit is None:
            if e.button() == Qt.MouseButton.LeftButton and self.win.windowHandle():
                self.win.windowHandle().startSystemMove()
            return
        kind, i = hit
        if e.button() == Qt.MouseButton.MiddleButton and kind in ("tab", "close"):
            self.win.close_tab(i)
        if e.button() != Qt.MouseButton.LeftButton:
            return
        if kind == "tab":
            self.win.go(i)
        elif kind == "close":
            self.win.close_tab(i)
        elif kind == "plus":
            self.win.new_tab()
        elif kind == "palette":
            self.win.palette_menu(self.mapToGlobal(self._buttons()[2].bottomRight().toPoint()))
        elif i == 0:
            self.win.close()
        elif i == 1:
            self.win.showMinimized()
        else:
            self.win.toggle_maximize()

    def mouseDoubleClickEvent(self, e):
        hit = self._hit(e.position())
        if hit is None:
            self.win.toggle_maximize()
        elif hit[0] == "tab":
            self.win.rename_tab(hit[1])


class StatusBar(QWidget):
    """Qué se está ejecutando, en qué carpeta y rama, el tamaño y la hora."""

    def __init__(self, win):
        super().__init__(win)
        self.win = win
        self.setFixedHeight(FOOT)

    def paintEvent(self, e):
        t = self.win.current()
        if t is None:
            return
        th = tc.S.theme
        p = QPainter(self)
        p.setRenderHint(AA)
        f = QFont(self.font())
        f.setPointSizeF(8.6)
        f.setWeight(QFont.Weight.DemiBold)
        fm = QFontMetricsF(f)
        p.setFont(f)
        g1, g2, g3 = COLORS[self.win.conf["theme"]][0]

        def chip(x, text, dot=None, right=False):
            w = fm.horizontalAdvance(text) + (30 if dot else 20)
            r = QRectF(x - w if right else x, 4, w, 22)
            p.setPen(QPen(th.line, 1))
            p.setBrush(th.ctl)
            p.drawRoundedRect(r, 11, 11)
            if dot:
                p.setPen(Qt.PenStyle.NoPen)
                p.setBrush(QColor(dot))
                p.drawEllipse(QPointF(r.x() + 12, r.center().y()), 3.5, 3.5)
            p.setPen(th.fg)
            p.drawText(r.adjusted(20 if dot else 0, 0, 0, 0), Qt.AlignmentFlag.AlignCenter, text)
            return r.width() + 6

        sess = t.session
        _, name = sess.foreground()
        busy = sess.busy()
        cwd = sess.cwd()
        short = "~" + cwd[len(tc.HOME):] if cwd.startswith(tc.HOME) else cwd
        x = 12.0
        x += chip(x, (name or "shell") if busy else "listo", "#ffd60a" if busy else "#30d158")
        x += chip(x, fm.elidedText(short, Qt.TextElideMode.ElideMiddle, max(80.0, self.width() * 0.42)), g1)
        branch = git_branch(cwd)
        if branch:
            x += chip(x, fm.elidedText(branch, Qt.TextElideMode.ElideRight, 160), g3)
        rx = self.width() - 12.0
        rx -= chip(rx, time.strftime("%H:%M"), right=True)
        if rx - 80 > x:
            chip(rx, "%d × %d" % (sess.screen.columns, sess.screen.lines), right=True)


class Grip(QWidget):
    """Zona de agarre de un borde o esquina: la flecha solo sale donde de verdad se puede redimensionar."""

    def __init__(self, win, edges, shape):
        super().__init__(win)
        self.edges = edges
        self.setCursor(shape)

    def mousePressEvent(self, e):
        handle = self.window().windowHandle()
        if e.button() == Qt.MouseButton.LeftButton and handle:
            handle.startSystemResize(self.edges)


class Window(QWidget):
    def __init__(self, cwd=None, argv=None):
        super().__init__()
        self.conf = load_conf()
        self.terms = []
        self.kwin = KWinGlass()
        self.flow, self.last_frame = 0.0, time.monotonic()
        self.setWindowTitle(APP_NAME)
        self.setWindowIcon(QIcon.fromTheme("islaui-terminal", QIcon(os.path.join(HERE, "islaui-terminal.svg"))))
        self.setWindowFlags(Qt.WindowType.Window | Qt.WindowType.FramelessWindowHint)
        self.setAttribute(Qt.WidgetAttribute.WA_TranslucentBackground)
        self.resize(900, 560)
        self.apply_theme()

        lay = QVBoxLayout(self)
        lay.setContentsMargins(GRIP, GRIP, GRIP, GRIP)
        lay.setSpacing(0)
        self.body = QWidget(self)
        inner = QVBoxLayout(self.body)
        inner.setContentsMargins(0, 0, 0, 0)
        inner.setSpacing(0)
        self.bar = TitleBar(self)
        self.stack = QStackedWidget()
        self.status = StatusBar(self)
        holder = QHBoxLayout()
        holder.setContentsMargins(6, 0, 6, 0)
        holder.addWidget(self.stack)
        inner.addWidget(self.bar)
        inner.addLayout(holder, 1)
        inner.addWidget(self.status)
        lay.addWidget(self.body)
        self.finder = SearchBar(self)
        L, R = Qt.Edge.LeftEdge, Qt.Edge.RightEdge
        T, B = Qt.Edge.TopEdge, Qt.Edge.BottomEdge
        hor, ver = Qt.CursorShape.SizeHorCursor, Qt.CursorShape.SizeVerCursor
        diag, anti = Qt.CursorShape.SizeFDiagCursor, Qt.CursorShape.SizeBDiagCursor
        # las esquinas van al final para quedar encima de los bordes
        self.grips = [Grip(self, ed, shape) for ed, shape in
                      ((L, hor), (R, hor), (T, ver), (B, ver), (T | L, diag), (T | R, anti), (B | L, anti), (B | R, diag))]

        for keys, fn in (("Ctrl+Shift+T", self.new_tab), ("Ctrl+Shift+W", lambda: self.close_tab(self.index())),
                         ("Ctrl+Shift+N", self.new_window), ("Ctrl+Shift+C", lambda: self.current().copy()),
                         ("Ctrl+Shift+V", lambda: self.current().paste()), ("Shift+Insert", lambda: self.current().paste()),
                         ("Ctrl+PgUp", lambda: self.step(-1)), ("Ctrl+PgDown", lambda: self.step(1)),
                         ("Shift+PgUp", lambda: self.current().scroll_page(1)),
                         ("Shift+PgDown", lambda: self.current().scroll_page(-1)),
                         ("Ctrl++", lambda: self.zoom(1)), ("Ctrl+=", lambda: self.zoom(1)),
                         ("Ctrl+-", lambda: self.zoom(-1)), ("Ctrl+0", lambda: self.zoom(0)),
                         ("Ctrl+Shift+F", self.search), ("F11", self.toggle_fullscreen)):
            QShortcut(QKeySequence(keys), self, activated=fn)

        self.clock = QTimer(self, interval=600, timeout=self.refresh)
        self.clock.start()
        self.motion = QTimer(self, interval=50, timeout=self.animate)
        if not fondos_quietos():
            self.motion.start()
        self.new_tab(cwd, argv)

    # ── aspecto
    def apply_theme(self):
        app = QApplication.instance()
        dark = app.palette().window().color().lightness() < 128
        tc.S.cfg = {"font_size": self.conf["font_size"], "scrollback": 8000, "font_family": ""}
        tc.S.theme = tc.Theme(dark, None)
        tc.S.theme.cursor = QColor(COLORS[self.conf["theme"]][1] if dark else COLORS[self.conf["theme"]][0][1])
        app.setStyleSheet(tc.S.theme.qss())

    def opacity(self):
        o = self.conf["opacity"]
        return (cristal_glass_default() if o is None else o) / 100.0

    def radius(self):
        return 0 if self.isMaximized() or self.isFullScreen() else RADIUS

    def paintEvent(self, e):
        th = tc.S.theme
        p = QPainter(self)
        p.setRenderHint(AA)
        m = 0 if self.radius() == 0 else GRIP
        r = QRectF(self.rect()).adjusted(m, m, -m, -m)
        path = QPainterPath()
        path.addRoundedRect(r, self.radius(), self.radius())
        # sin desenfoque (no hay KWin) el fondo queda casi opaco para que se lea bien
        a = self.opacity() if self.kwin.ok else 0.96
        # la misma receta que Archivos y Configuración: color de ventana con la opacidad del vidrio
        base = QColor(30, 30, 32) if th.dark else QColor(246, 246, 248)
        p.fillPath(path, alpha(base, a))
        if self.animated():
            self.paint_colors(p, path, r)
        if not self.radius():
            return
        p.setBrush(Qt.BrushStyle.NoBrush)
        p.setPen(QPen(QColor(255, 255, 255, 33) if th.dark else QColor(0, 0, 0, 41), 1))
        p.drawRoundedRect(r.adjusted(.5, .5, -.5, -.5), RADIUS, RADIUS)
        # el filo de vidrio de la píldora (LiquidRim): luz arriba a la izquierda y abajo a la derecha
        p.setPen(QPen(rim_light(r), 1))
        p.drawRoundedRect(r.adjusted(1, 1, -1, -1), RADIUS - 1, RADIUS - 1)

    def animated(self):
        return self.conf["theme"] != CRISTAL

    def paint_colors(self, p, path, r):
        """Manchas de color que flotan y se deforman, tan difuminadas que se funden sin contorno."""
        t = self.flow
        colors = COLORS[self.conf["theme"]][0]
        strength = 1.0 if tc.S.theme.dark else 0.8
        # son muy suaves: se dibujan a 1/8 de tamaño y se amplían, que cuesta mucho menos
        small = QImage(max(2, int(r.width() / 8)), max(2, int(r.height() / 8)), QImage.Format.Format_ARGB32_Premultiplied)
        small.fill(0)
        w, h = small.width(), small.height()
        side = max(w, h)
        q = QPainter(small)
        q.setPen(Qt.PenStyle.NoPen)
        # color, centro x/y, recorrido x/y, velocidad x/y, fase, tamaño, intensidad
        blobs = ((0, .20, .22, .28, .24, .52, .37, 0.0, .66, .46),
                 (1, .76, .24, .26, .30, .33, .49, 2.1, .58, .34),
                 (2, .70, .80, .32, .24, .43, .29, 4.2, .72, .48),
                 (1, .26, .82, .30, .22, .27, .41, 1.2, .52, .26))
        for i, cx, cy, ax, ay, sx, sy, ph, size, k in blobs:
            q.save()
            q.translate(w * (cx + ax * math.sin(t * sx + ph)), h * (cy + ay * math.cos(t * sy + ph)))
            q.rotate(math.degrees(t * .12 + ph))
            stretch = 1.0 + 0.35 * math.sin(t * .31 + ph)
            q.scale(stretch, 1.0 / stretch)
            radius = side * size
            g = QRadialGradient(0, 0, radius)
            # caída en campana: sin meseta en el centro ni borde donde termina
            for step in range(9):
                d = step / 8.0
                g.setColorAt(d, alpha(colors[i], k * strength * math.exp(-4.2 * d * d) * (1 - d * d)))
            q.setBrush(g)
            q.drawEllipse(QPointF(0, 0), radius, radius)
            q.restore()
        q.end()
        brush = QBrush(small)
        brush.setTransform(QTransform(r.width() / w, 0, 0, r.height() / h, r.x(), r.y()))
        p.setRenderHint(QPainter.RenderHint.SmoothPixmapTransform)
        p.fillPath(path, brush)

    def animate(self):
        """Avanza el fondo; solo con la ventana activa, para no gastar batería de más."""
        now = time.monotonic()
        step, self.last_frame = now - self.last_frame, now
        if self.animated() and self.isActiveWindow() and not self.isMinimized():
            self.flow += min(step, 0.1)
            self.update()

    def update_blur(self):
        if self.windowHandle() is None:
            return
        m = 0 if self.radius() == 0 else GRIP
        self.kwin.apply(self.windowHandle(), self.rect().adjusted(m, m, -m, -m), self.radius(), True)
        # la zona nueva no se aplica hasta que la ventana vuelve a dibujarse (Wayland): sin esto,
        # al maximizar el desenfoque se queda con el tamaño anterior
        self.update()

    def place_grips(self):
        m, c = GRIP + 3, GRIP + 14   # grosor del borde y lado de las esquinas
        w, h = self.width(), self.height()
        rects = ((0, c, m, h - 2 * c), (w - m, c, m, h - 2 * c), (c, 0, w - 2 * c, m), (c, h - m, w - 2 * c, m),
                 (0, 0, c, c), (w - c, 0, c, c), (0, h - c, c, c), (w - c, h - c, c, c))
        for grip, rect in zip(getattr(self, "grips", ()), rects):
            grip.setGeometry(*rect)
            grip.setVisible(self.radius() != 0)
            grip.raise_()

    def resizeEvent(self, e):
        self.place_grips()
        super().resizeEvent(e)
        QTimer.singleShot(0, self.update_blur)

    def showEvent(self, e):
        super().showEvent(e)
        QTimer.singleShot(60, self.update_blur)
        if not getattr(self, "_shown", False):
            self._shown = True
            self.reveal(self.body, 420)

    def reveal(self, widget, ms):
        """Aparece suavemente; el efecto se quita al terminar para no frenar la escritura."""
        fx = QGraphicsOpacityEffect(widget)
        fx.setOpacity(0.0)
        widget.setGraphicsEffect(fx)
        a = anim(self, ms, lambda v: fx.setOpacity(v))
        a.setStartValue(0.0)
        a.setEndValue(1.0)
        a.finished.connect(lambda: widget.setGraphicsEffect(None))
        a.start(QVariantAnimation.DeletionPolicy.DeleteWhenStopped)

    def set_color(self, name):
        self.conf["theme"] = name
        save_conf(self.conf)
        self.apply_theme()
        self.update()
        self.bar.update()
        self.status.update()
        for t in self.terms:
            t.update()

    def set_opacity(self, value):
        self.conf["opacity"] = value
        save_conf(self.conf)
        self.update()

    def palette_menu(self, where):
        m = QMenu(self)
        def option(name):
            a = m.addAction(("●  " if name == self.conf["theme"] else "○  ") + name)
            a.triggered.connect(lambda _=False, n=name: self.set_color(n))

        option(CRISTAL)
        m.addSeparator()
        m.addAction("Colores en movimiento").setEnabled(False)
        for name in COLORS:
            if name != CRISTAL:
                option(name)
        m.addSeparator()
        for label, value in (("Cristal muy transparente", 40), ("Cristal como el sistema", None), ("Fondo sólido", 94)):
            a = m.addAction(("✓  " if self.conf["opacity"] == value else "     ") + label)
            a.triggered.connect(lambda _=False, v=value: self.set_opacity(v))
        m.addSeparator()
        m.addAction("Letra más grande\tCtrl++", lambda: self.zoom(1))
        m.addAction("Letra más pequeña\tCtrl+-", lambda: self.zoom(-1))
        m.addAction("Ventana nueva\tCtrl+Shift+N", self.new_window)
        m.addAction("Buscar…\tCtrl+Shift+F", self.search)
        m.addSeparator()
        if self.is_default():
            m.addAction("Volver a usar Konsole", lambda: self.set_default(False))
        else:
            m.addAction("Usar como terminal predeterminada", lambda: self.set_default(True))
        m.setAttribute(Qt.WidgetAttribute.WA_TranslucentBackground)
        m.popup(where)
        QTimer.singleShot(0, lambda: m.windowHandle() and self.kwin.apply(m.windowHandle(), m.rect(), 11, True))

    def search(self):
        self.finder.open()

    def rename_tab(self, i):
        t = self.terms[i]
        name, ok = QInputDialog.getText(self, APP_NAME, "Nombre de la pestaña (vacío: automático)",
                                        text=getattr(t, "name", ""))
        if ok:
            t.name = name.strip()
            self.bar.update()
        t.setFocus()

    # ── terminal predeterminada (abrir desde Dolphin, menús y Ctrl+Alt+T)
    def is_default(self):
        cp = configparser.ConfigParser(strict=False, interpolation=None)
        try:
            cp.read(os.path.join(XDG_CONFIG, "kdeglobals"), encoding="utf-8")
            return cp.get("General", "TerminalService", fallback="") == APP_ID + ".desktop"
        except configparser.Error:
            return False

    def set_default(self, on):
        tool = shutil.which("kwriteconfig6")
        if not tool:
            QMessageBox.warning(self, APP_NAME, "No se encontró kwriteconfig6.")
            return

        def write(*args):
            subprocess.run([tool, *args], check=False)

        write("--file", "kdeglobals", "--group", "General", "--key", "TerminalApplication", APP_ID if on else "konsole")
        write("--file", "kdeglobals", "--group", "General", "--key", "TerminalService",
              (APP_ID if on else "org.kde.konsole") + ".desktop")
        for service, mine in ((APP_ID + ".desktop", True), ("org.kde.konsole.desktop", False)):
            write("--file", "kglobalshortcutsrc", "--group", "services", "--group", service, "--key", "_launch",
                  "Ctrl+Alt+T" if mine == on else "none")
        QMessageBox.information(self, APP_NAME,
                                ("Terminal Isla" if on else "Konsole") + " es ahora la terminal predeterminada.\n"
                                "Para que Ctrl+Alt+T cambie, cierra sesión y vuelve a entrar.")

    # ── pestañas
    def index(self):
        return self.stack.currentIndex()

    def current(self):
        return self.stack.currentWidget()

    def new_tab(self, cwd=None, argv=None):
        if cwd is None and self.current() is not None:
            cwd = self.current().session.cwd()
        t = Term(self, cwd, argv)
        t.closed.connect(lambda term=t: self.drop(term))
        t.titleChanged.connect(self.bar.update)
        self.terms.append(t)
        self.stack.addWidget(t)
        self.go(len(self.terms) - 1)
        if len(self.terms) > 1:
            self.reveal(t, 260)

    def go(self, i):
        if not 0 <= i < len(self.terms):
            return
        self.stack.setCurrentIndex(i)
        self.terms[i].setFocus()
        self.bar.sync()
        self.status.update()

    def step(self, d):
        if self.terms:
            self.go((self.index() + d) % len(self.terms))

    def confirm(self, text):
        box = QMessageBox(QMessageBox.Icon.Question, APP_NAME, text, parent=self)
        yes = box.addButton("Cerrar", QMessageBox.ButtonRole.DestructiveRole)
        box.addButton("Cancelar", QMessageBox.ButtonRole.RejectRole)
        box.exec()
        return box.clickedButton() is yes

    def close_tab(self, i):
        if not 0 <= i < len(self.terms):
            return
        t = self.terms[i]
        if t.session.busy() and not self.confirm("Hay un programa en marcha en esta pestaña. ¿Cerrarla?"):
            return
        t.session.terminate()
        self.drop(t)

    def drop(self, t):
        if t not in self.terms:
            return
        self.terms.remove(t)
        t.breath.stop()
        self.stack.removeWidget(t)
        t.deleteLater()
        if not self.terms:
            self.close()
            return
        self.go(max(0, self.index()))

    def closeEvent(self, e):
        busy = [t for t in self.terms if t.session.busy()]
        if busy and not self.confirm("Hay programas en marcha. ¿Cerrar la ventana?"):
            e.ignore()
            return
        terms, self.terms = self.terms, []
        for t in terms:
            t.session.terminate()
        save_conf(self.conf)
        e.accept()

    # ── otros
    def refresh(self):
        if self.isVisible() and not self.isMinimized():
            self.status.update()
            self.bar.update()

    def zoom(self, d):
        size = 11.0 if d == 0 else max(7.0, min(32.0, self.conf["font_size"] + d))
        self.conf["font_size"] = size
        tc.S.cfg["font_size"] = size
        for t in self.terms:
            t.set_font(size)
        save_conf(self.conf)

    def new_window(self):
        cwd = self.current().session.cwd() if self.current() else tc.HOME
        subprocess.Popen([sys.executable, os.path.abspath(__file__), "--workdir", cwd], start_new_session=True)

    def toggle_maximize(self):
        self.showNormal() if self.isMaximized() else self.showMaximized()

    def toggle_fullscreen(self):
        self.showNormal() if self.isFullScreen() else self.showFullScreen()

    def changeEvent(self, e):
        super().changeEvent(e)
        if hasattr(self, "bar"):
            if self.bar.derecha != botones_derecha():
                self.bar.derecha = not self.bar.derecha
                self.bar.sync(False)
            self.bar.update()
            self.layout().setContentsMargins(*([0 if self.radius() == 0 else GRIP] * 4))
            self.place_grips()
            self.update()
            QTimer.singleShot(0, self.update_blur)


def parse_args(args):
    """Acepta lo que KDE le pasa a Konsole: --workdir, -e orden… y opciones que aquí no hacen falta."""
    cwd, argv = None, None
    i = 0
    while i < len(args):
        a = args[i]
        opt, eq, value = a.partition("=")
        if opt in ("--workdir", "--working-directory"):
            if eq:
                cwd, i = value, i + 1
            else:
                cwd, i = (args[i + 1] if i + 1 < len(args) else None), i + 2
        elif a == "-e" and i + 1 < len(args):
            argv = args[i + 1:]
            break
        elif a in ("-h", "--help"):
            print(__doc__)
            raise SystemExit(0)
        elif a in ("-v", "-V", "--version"):
            print(f"{APP_NAME} 1.7")
            raise SystemExit(0)
        elif a in ("-p", "--profile"):
            i += 2
        else:
            cwd, i = a if os.path.isdir(a) else cwd, i + 1
    return cwd or os.getcwd(), argv


def main():
    cwd, argv = parse_args(sys.argv[1:])
    if cwd == "/":
        cwd = tc.HOME
    # PyQt aborta el proceso ante cualquier error no capturado: mejor anotarlo y seguir abierta
    sys.excepthook = lambda *a: traceback.print_exception(*a)
    app = QApplication(sys.argv[:1])
    app.setApplicationName(APP_ID)
    app.setApplicationDisplayName(APP_NAME)
    app.setDesktopFileName(APP_ID)
    tc.APP_ID = APP_ID
    win = Window(cwd, argv)
    win.show()
    sys.exit(app.exec())


if __name__ == "__main__":
    main()
