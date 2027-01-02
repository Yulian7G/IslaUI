#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
Tahoe Files — gestor de archivos con la estética de macOS Tahoe para KDE Plasma.

Funciones al estilo Dolphin: pestañas, vista dividida (F3), panel de previsualización,
vista rápida (Espacio), etiquetas de color compatibles con KDE (user.xdg.tags),
miniaturas (compartidas con Dolphin en ~/.cache/thumbnails), papelera freedesktop,
montaje de unidades (udisks), deshacer, compresión/extracción, "Abrir con", etc.

Requisitos (Fedora):  sudo dnf install python3-pyqt6
"""
from __future__ import annotations

import configparser
import ctypes
import ctypes.util
import errno
import grp
import hashlib
import json
import os
import pwd
import re
import shlex
import shutil
import stat
import subprocess
import sys
import tempfile
import time
import traceback
import unicodedata
import urllib.parse
import zipfile
import xml.etree.ElementTree as ET
from functools import partial

from PyQt6.QtCore import (
    QByteArray, QDate, QDateTime, QDir, QEvent, QFile, QFileInfo, QItemSelectionModel, QPersistentModelIndex,
    QLocale, QMimeData, QMimeDatabase, QModelIndex, QObject, QPoint, QPointF, QProcess, QProcessEnvironment,
    QRect, QRectF, QRunnable, QSize, QSizeF, QStandardPaths, QStorageInfo, Qt, QThread,
    QLibraryInfo, QThreadPool, QTimer, QUrl, pyqtClassInfo, pyqtSignal, pyqtSlot,
)
from PyQt6 import sip
from PyQt6.QtGui import (
    QAction, QActionGroup, QBrush, QColor, QCursor, QDesktopServices, QDrag, QFileSystemModel, QFont,
    QFontDatabase, QFontMetrics, QGuiApplication, QIcon, QIconEngine, QImage, QImageReader,
    QKeyEvent, QKeySequence, QLinearGradient, QPainter, QPainterPath, QPalette, QPen,
    QPixmap, QRegion, QStandardItem, QStandardItemModel, QTextLayout, QTextOption,
)
from PyQt6.QtSvg import QSvgRenderer
from PyQt6.QtWidgets import (
    QAbstractButton, QAbstractItemView, QApplication, QButtonGroup, QCheckBox, QColumnView, QComboBox,
    QCompleter, QDialog, QDialogButtonBox, QFrame, QGridLayout, QHBoxLayout, QHeaderView,
    QInputDialog, QLabel, QLineEdit, QListView, QListWidget, QListWidgetItem, QMenu,
    QMessageBox, QPlainTextEdit, QProgressBar, QProxyStyle, QPushButton, QScrollArea,
    QSizePolicy, QSlider, QSplitter, QStackedWidget, QStyle, QStyledItemDelegate,
    QStyleFactory, QStyleOptionViewItem, QTabBar, QToolButton, QTreeView, QVBoxLayout,
    QWidget, QWidgetAction,
)

try:
    from PyQt6.QtMultimedia import QAudioOutput, QMediaPlayer
    from PyQt6.QtMultimediaWidgets import QVideoWidget
    HAVE_MM = True
except Exception:  # módulo opcional
    HAVE_MM = False

try:
    from PyQt6.QtDBus import QDBusAbstractAdaptor, QDBusConnection, QDBusInterface, QDBusMessage
    HAVE_DBUS = True
except Exception:
    HAVE_DBUS = False

# ════════════════════════════════════════════════════════════════════ constantes
APP_ID = "tahoe-files"
APP_NAME = "Archivos de Isla"
APP_VERSION = "1.4.1"
DBUS_SERVICE = "io.github.TahoeFiles"

HOME = os.path.normpath(os.path.expanduser("~"))
USER = os.path.basename(HOME)
try:        # el mismo lector de carátulas de Música de Isla (install.sh lo copia junto a la app)
    import musica_biblioteca as biblioteca_musica
except ImportError:
    biblioteca_musica = None
# el menú de IslaUI: instalada, está al lado; en el código fuente, con los scripts de la isla
sys.path.append(os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "../../plasmoide/contents/scripts")))
import menu_isla  # noqa: E402

XDG_DATA = os.environ.get("XDG_DATA_HOME") or os.path.join(HOME, ".local/share")
XDG_CONFIG = os.environ.get("XDG_CONFIG_HOME") or os.path.join(HOME, ".config")
XDG_CACHE = os.environ.get("XDG_CACHE_HOME") or os.path.join(HOME, ".cache")
TRASH_DIR = os.path.join(XDG_DATA, "Trash")
TRASH_FILES = os.path.join(TRASH_DIR, "files")
TRASH_INFO = os.path.join(TRASH_DIR, "info")
THUMB_DIR = os.path.join(XDG_CACHE, "thumbnails")
CONFIG_FILE = os.path.join(XDG_CONFIG, APP_ID, "config.json")

DR = Qt.ItemDataRole
PATH_ROLE = DR.UserRole + 1
SORT_ROLE = DR.UserRole + 2
SIDE_ROLE = DR.UserRole + 3
SEL = QStyle.StateFlag.State_Selected
AA = QPainter.RenderHint.Antialiasing


def _os_name():
    try:
        with open("/etc/os-release", encoding="utf-8") as f:
            for line in f:
                if line.startswith("NAME="):
                    return line.split("=", 1)[1].strip().strip('"')
    except OSError:
        pass
    return "Equipo"


OS_NAME = _os_name()

ACCENTS = [
    ("azul", "Azul", "#007AFF"), ("morado", "Morado", "#A550A7"), ("rosa", "Rosa", "#F74F9E"),
    ("rojo", "Rojo", "#FF5257"), ("naranja", "Naranja", "#F7821B"), ("amarillo", "Amarillo", "#FFC600"),
    ("verde", "Verde", "#62BA46"), ("grafito", "Grafito", "#8C8C8C"), ("sistema", "Color de KDE", None),
]

TAGS = [
    ("Rojo", "#FF3B30", ("red", "rojo")), ("Naranja", "#FF9500", ("orange", "naranja")),
    ("Amarillo", "#FFCC00", ("yellow", "amarillo")), ("Verde", "#34C759", ("green", "verde")),
    ("Azul", "#007AFF", ("blue", "azul")), ("Morado", "#AF52DE", ("purple", "morado", "violeta")),
    ("Gris", "#8E8E93", ("gray", "grey", "gris")),
]

S = None  # servicios globales (se crea en main)

# ════════════════════════════════════════════════════════════════════ utilidades


def human_size(n):
    try:
        return QLocale.system().formattedDataSize(int(n), 1, QLocale.DataSizeFormat.DataSizeSIFormat)
    except Exception:
        return f"{n} B"


def fmt_date(dt):
    if dt is None or not dt.isValid():
        return "--"
    loc = QLocale.system()
    d = dt.date()
    today = QDate.currentDate()
    t = loc.toString(dt.time(), "H:mm")
    if d == today:
        return f"Hoy, {t}"
    if d == today.addDays(-1):
        return f"Ayer, {t}"
    return loc.toString(dt, "d MMM yyyy, H:mm")


def fmt_ts(ts):
    return fmt_date(QDateTime.fromSecsSinceEpoch(int(ts)))


def norm(s):
    return unicodedata.normalize("NFKD", s).encode("ascii", "ignore").decode().lower()


MULTI_EXT = (".tar.gz", ".tar.bz2", ".tar.xz", ".tar.zst")


def split_ext(name):
    low = name.lower()
    for e in MULTI_EXT:
        if low.endswith(e) and len(name) > len(e):
            return name[: -len(e)], name[-len(e):]
    base, ext = os.path.splitext(name)
    if not base:
        return name, ""
    return base, ext


def unique_path(d, name, suffix=None):
    base, ext = split_ext(name)
    if suffix:
        cand = f"{base} {suffix}{ext}"
        i = 2
        while os.path.lexists(os.path.join(d, cand)):
            cand = f"{base} {suffix} {i}{ext}"
            i += 1
    else:
        cand = name
        i = 2
        while os.path.lexists(os.path.join(d, cand)):
            cand = f"{base} {i}{ext}"
            i += 1
    return os.path.join(d, cand)


def escape_wild(t):
    return t.replace("[", "[[]").replace("*", "[*]").replace("?", "[?]")


def display_name(path):
    if not path:
        return ""
    path = os.path.normpath(path)
    if path == HOME:
        return USER
    if path == "/":
        return OS_NAME
    if path == TRASH_FILES:
        return "Papelera"
    if path in MOUNTS and MOUNTS[path].startswith("admin:"):
        return "Administrador"
    m = KIOFUSE_RE.match(path) if "kio-fuse-" in path else None
    if m and not m.group(2):
        return m.group(1).upper()
    return os.path.basename(path)


def tilde(path):
    if path == HOME or path.startswith(HOME + "/"):
        return "~" + path[len(HOME):]
    return path


def to_path(arg):
    if arg.startswith("file://"):
        return QUrl(arg).toLocalFile()
    if arg.startswith("trash:"):
        return TRASH_FILES
    return os.path.abspath(os.path.expanduser(arg))


ARCHIVE_EXT = (".zip", ".tar", ".tar.gz", ".tgz", ".tar.bz2", ".tbz2", ".tar.xz", ".txz",
               ".7z", ".rar", ".tar.zst", ".tzst")


def is_archive(path):
    return path.lower().endswith(ARCHIVE_EXT)


def shutil_can_unpack(path):
    low = path.lower()
    for _, exts, _ in shutil.get_unpack_formats():
        if any(low.endswith(e) for e in exts):
            return True
    return False


def css(c):
    return f"rgba({c.red()},{c.green()},{c.blue()},{c.alphaF():.3f})"


def blend(a, b, t):
    """Mezcla el color b sobre a con opacidad t."""
    return QColor(int(a.red() + (b.red() - a.red()) * t), int(a.green() + (b.green() - a.green()) * t),
                  int(a.blue() + (b.blue() - a.blue()) * t))


def which_terminal():
    own = os.path.expanduser("~/.local/bin/tahoe-terminal")
    if os.path.exists(own) and not shutil.which("tahoe-terminal"):
        return own
    for t in ("tahoe-terminal", "konsole", os.environ.get("TERMINAL", ""), "kgx", "gnome-terminal", "kitty", "alacritty",
              "foot", "wezterm", "xterm"):
        if t and shutil.which(t):
            return t
    return None


def open_terminal(path):
    t = which_terminal()
    if not t:
        return False
    args = {"tahoe-terminal": ["--workdir", path], "konsole": ["--workdir", path], "gnome-terminal": ["--working-directory", path],
            "kitty": ["-d", path], "alacritty": ["--working-directory", path],
            "wezterm": ["start", "--cwd", path]}.get(os.path.basename(t), [])
    return QProcess.startDetached(t, args, path)[0]


# ════════════════════════════════════════════════════════════════════ iconos SVG
SYMBOLS = {
    "m-shield": '<path d="M12 3.5l7 2.8v5.2c0 4.3-2.9 7.6-7 9-4.1-1.4-7-4.7-7-9V6.3z"/><path d="M9 12l2.2 2.2L15.3 10"/>',
    "m-branch": '<circle cx="7" cy="5.5" r="2"/><circle cx="7" cy="18.5" r="2"/><circle cx="17" cy="8" r="2"/><path d="M7 7.5v9M17 10c0 4-10 2.5-10 6.5"/>',
    "m-cut": '<circle cx="6.5" cy="17" r="2.6"/><circle cx="17.5" cy="17" r="2.6"/><path d="M8.4 15.2L17 4M15.6 15.2L7 4"/>',
    "m-copy": '<rect x="8.5" y="8.5" width="11" height="11" rx="2.2"/><path d="M15.5 8.5V6.2a1.7 1.7 0 0 0-1.7-1.7H6.2a1.7 1.7 0 0 0-1.7 1.7v7.6a1.7 1.7 0 0 0 1.7 1.7h2.3"/>',
    "m-paste": '<rect x="5" y="5.5" width="14" height="15" rx="2.2"/><path d="M9 5.5V4.6c0-.6.5-1.1 1.1-1.1h3.8c.6 0 1.1.5 1.1 1.1v.9M9 11h6M9 15h4"/>',
    "m-path": '<path d="M10 14l4-4"/><path d="M8.5 11.5l-2 2a3 3 0 0 0 4.2 4.2l2-2M15.5 12.5l2-2a3 3 0 0 0-4.2-4.2l-2 2"/>',
    "m-rename": '<path d="M14.5 5.5l4 4L9 19H5v-4z"/><path d="M12.5 7.5l4 4"/>',
    "m-archive": '<rect x="4" y="4.5" width="16" height="5" rx="1.5"/><path d="M5.5 9.5v8.3c0 .9.8 1.7 1.7 1.7h9.6c.9 0 1.7-.8 1.7-1.7V9.5M10 13h4"/>',
    "m-tab": '<rect x="3.5" y="5" width="17" height="14" rx="2.5"/><path d="M3.5 9h7V5M15 12v5M12.5 14.5h5"/>',
    "m-window": '<rect x="3.5" y="4.5" width="17" height="15" rx="2.5"/><path d="M3.5 8.5h17M12 11.5v5M9.5 14h5"/>',
    "m-props": '<rect x="4" y="4" width="16" height="16" rx="2.5"/><path d="M8 9h8M8 12.5h8M8 16h5"/>',
    "m-sort": '<path d="M7 4.5v15M4 16.5l3 3 3-3M14 7h6M14 12h4.5M14 17h3"/>',
    "m-hidden": '<path d="M3 12s3.3-6 9-6 9 6 9 6-3.3 6-9 6-9-6-9-6z"/><circle cx="12" cy="12" r="2.6"/><path d="M4.5 4.5l15 15"/>',
    "m-select": '<rect x="4" y="4" width="16" height="16" rx="2.5" stroke-dasharray="3 2.2"/><path d="M8.5 12.2l2.4 2.4 4.6-5"/>',
    "m-undo": '<path d="M9 7.5L5 11.5l4 4"/><path d="M5 11.5h9.5a4.5 4.5 0 0 1 0 9H11"/>',
    "m-open": '<path d="M4 7.2c0-1 .8-1.7 1.7-1.7h3.6l2 2h6.9c1 0 1.8.8 1.8 1.7v8.6c0 1-.8 1.7-1.8 1.7H5.7c-.9 0-1.7-.7-1.7-1.7z"/><path d="M10.5 11.5l3 2-3 2z" fill="currentColor"/>',
    "m-more": '<circle cx="12" cy="5.5" r="1.3" fill="currentColor"/><circle cx="12" cy="12" r="1.3" fill="currentColor"/><circle cx="12" cy="18.5" r="1.3" fill="currentColor"/>',
    "m-phone": '<rect x="7" y="3" width="10" height="18" rx="2.5"/><path d="M11 18h2"/>',
    "m-bookmark": '<path d="M7 4h10v16l-5-3.6L7 20z"/>',
    "m-zoom": '<circle cx="10.5" cy="10.5" r="6"/><path d="M15 15l5 5M8 10.5h5M10.5 8v5"/>',
    "m-wallpaper": '<rect x="3.5" y="5" width="17" height="14" rx="2.5"/><path d="M3.5 16l5-5 4 4 2.5-2.5 5.5 5"/><circle cx="16" cy="9" r="1.4"/>',
    "m-extract": '<rect x="4" y="4.5" width="16" height="5" rx="1.5"/><path d="M5.5 9.5v8.3c0 .9.8 1.7 1.7 1.7h9.6c.9 0 1.7-.8 1.7-1.7V9.5M12 11.5v5.5M9.5 14.5l2.5 2.5 2.5-2.5"/>',
    "chevron-left": '<path d="M15 5l-7 7 7 7"/>',
    "chevron-right": '<path d="M9 5l7 7-7 7"/>',
    "chevron-down": '<path d="M6 9l6 6 6-6"/>',
    "grid": '<rect x="4" y="4" width="7" height="7" rx="1.8"/><rect x="13" y="4" width="7" height="7" rx="1.8"/>'
            '<rect x="4" y="13" width="7" height="7" rx="1.8"/><rect x="13" y="13" width="7" height="7" rx="1.8"/>',
    "list": '<path d="M9 6.5h11M9 12h11M9 17.5h11"/><circle cx="4.8" cy="6.5" r="1.1" fill="currentColor"/>'
            '<circle cx="4.8" cy="12" r="1.1" fill="currentColor"/><circle cx="4.8" cy="17.5" r="1.1" fill="currentColor"/>',
    "columns": '<rect x="3" y="5" width="18" height="14" rx="2.5"/><path d="M9 5v14M15 5v14"/>',
    "search": '<circle cx="10.5" cy="10.5" r="6.5"/><path d="M15.5 15.5l5 5"/>',
    "ellipsis": '<circle cx="12" cy="12" r="9"/><circle cx="8" cy="12" r="1.05" fill="currentColor"/>'
                '<circle cx="12" cy="12" r="1.05" fill="currentColor"/><circle cx="16" cy="12" r="1.05" fill="currentColor"/>',
    "tag": '<path d="M3.5 4.5v6.3c0 .5.2 1 .6 1.4l8.2 8.2c.6.6 1.5.6 2.1 0l5.9-5.9c.6-.6.6-1.5 0-2.1L12.1 4.2c-.4-.4-.9-.6-1.4-.6H4.4c-.5 0-.9.4-.9.9z"/>'
           '<circle cx="8" cy="8.5" r="1.4"/>',
    "clock": '<circle cx="12" cy="12" r="9"/><path d="M12 7v5l3.5 2.2"/>',
    "house": '<path d="M3.5 11.5L12 4l8.5 7.5"/><path d="M6 10v10h12V10"/><path d="M10 20v-5.5h4V20"/>',
    "desktop": '<rect x="3" y="4" width="18" height="12.5" rx="2"/><path d="M9 20.5h6M12 16.5v4"/>',
    "doc": '<path d="M7 3h7l5 5v12a1 1 0 0 1-1 1H7a1 1 0 0 1-1-1V4a1 1 0 0 1 1-1z"/><path d="M14 3v5h5"/>',
    "download": '<circle cx="12" cy="12" r="9"/><path d="M12 7v9M8 12.5l4 4 4-4"/>',
    "photo": '<rect x="3" y="5" width="18" height="14" rx="2.5"/><circle cx="8.5" cy="10" r="1.6"/>'
             '<path d="M4 17.5l5-4.5 4 3.5 3-2.5 4 3.5"/>',
    "music": '<path d="M9 17.5V6l11-2v11.5"/><circle cx="6.5" cy="17.5" r="2.5"/><circle cx="17.5" cy="15.5" r="2.5"/>',
    "film": '<rect x="3" y="4" width="18" height="16" rx="2.5"/><path d="M7.5 4v16M16.5 4v16M3 9h4.5M3 15h4.5M16.5 9H21M16.5 15H21"/>',
    "drive": '<rect x="3" y="7" width="18" height="10" rx="2.5"/><circle cx="16.8" cy="12" r="1" fill="currentColor"/>',
    "usb": '<rect x="4" y="9" width="16" height="9" rx="2"/><path d="M8 9V5.5h8V9"/><path d="M10 7h0M14 7h0"/>',
    "computer": '<rect x="5" y="5" width="14" height="10" rx="1.6"/><path d="M2.8 19h18.4"/>',
    "trash": '<path d="M4 7h16M9.5 7V4.5h5V7M6 7l1.1 13h9.8L18 7"/><path d="M10 11v5.5M14 11v5.5"/>',
    "eject": '<path d="M12 5.5l6.5 7.5h-13z"/><path d="M5.5 18h13"/>',
    "folder": '<path d="M3 7.5A2.5 2.5 0 0 1 5.5 5H9l2 2h7.5A2.5 2.5 0 0 1 21 9.5v7a2.5 2.5 0 0 1-2.5 2.5h-13A2.5 2.5 0 0 1 3 16.5z"/>',
    "plus": '<path d="M12 5v14M5 12h14"/>',
    "xmark": '<path d="M7 7l10 10M17 7L7 17"/>',
    "eye": '<path d="M2.5 12S6 5.5 12 5.5 21.5 12 21.5 12 18 18.5 12 18.5 2.5 12 2.5 12z"/><circle cx="12" cy="12" r="3"/>',
    "terminal": '<rect x="3" y="4" width="18" height="16" rx="2.5"/><path d="M7 9.5l3 2.5-3 2.5M12.5 15H17"/>',
    "info": '<circle cx="12" cy="12" r="9"/><path d="M12 11v5.5"/><circle cx="12" cy="7.8" r=".9" fill="currentColor"/>',
    "split": '<rect x="3" y="5" width="18" height="14" rx="2.5"/><path d="M12 5v14"/>',
    "sidebar": '<rect x="3" y="5" width="18" height="14" rx="2.5"/><path d="M9 5v14"/>',
    "globe": '<circle cx="12" cy="12" r="9"/><path d="M3 12h18M12 3c3 3.2 3 14.8 0 18M12 3c-3 3.2-3 14.8 0 18"/>',
    "apps": '<rect x="4" y="4" width="6.5" height="6.5" rx="1.6"/><rect x="13.5" y="4" width="6.5" height="6.5" rx="1.6"/>'
            '<rect x="4" y="13.5" width="6.5" height="6.5" rx="1.6"/><rect x="13.5" y="13.5" width="6.5" height="6.5" rx="1.6"/>',
    "share": '<path d="M12 3.5v11M8 7.5l4-4 4 4"/><path d="M8 10.5H6.5A1.5 1.5 0 0 0 5 12v7a1.5 1.5 0 0 0 1.5 1.5h11A1.5 1.5 0 0 0 19 19v-7a1.5 1.5 0 0 0-1.5-1.5H16"/>',
    "play": '<path d="M7 5l12 7-12 7z" fill="currentColor"/>',
    "pause": '<path d="M8 5v14M16 5v14" stroke-width="3"/>',
}


def sym_svg(name, color):
    body = SYMBOLS.get(name, SYMBOLS["doc"]).replace("currentColor", color)
    return (f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none" stroke="{color}" '
            f'stroke-width="1.7" stroke-linecap="round" stroke-linejoin="round">{body}</svg>').encode()


def folder_svg(kind=None):
    glyph = ""
    if kind and kind in SYMBOLS:
        c = "#2C7BBF"
        glyph = (f'<g transform="translate(21.5,26.4) scale(0.875)" fill="none" stroke="{c}" stroke-opacity="0.62" '
                 f'stroke-width="2.1" stroke-linecap="round" stroke-linejoin="round">'
                 f'{SYMBOLS[kind].replace("currentColor", c)}</g>')
    return f'''<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 64 64">
<defs>
<linearGradient id="bk" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#58AEEA"/><stop offset="1" stop-color="#3C93D9"/></linearGradient>
<linearGradient id="fr" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#96D4FB"/><stop offset="1" stop-color="#69B9F1"/></linearGradient>
</defs>
<path d="M5 15.5C5 13 7 11 9.5 11H23c1.2 0 2.1.4 2.9 1.2L29 15h25.5C57 15 59 17 59 19.5V49c0 2.5-2 4.5-4.5 4.5h-45C7 53.5 5 51.5 5 49z" fill="url(#bk)"/>
<rect x="5" y="20" width="54" height="33.5" rx="4.2" fill="url(#fr)"/>
<rect x="6" y="20.6" width="52" height="1" rx=".5" fill="#ffffff" fill-opacity=".6"/>
{glyph}
</svg>'''.encode()


DOC_COLORS = {"image": "#2FA84F", "video": "#8E44C9", "audio": "#E0245E", "text": "#2F7BEA",
              "pdf": "#E5483D", "archive": "#8A8A8F", "app": "#5E5CE6", "other": "#6E6E73"}


def doc_svg(label, color):
    label = label.replace("&", "").replace("<", "")[:5]
    return f'''<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 64 64">
<defs><linearGradient id="g" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#ffffff"/><stop offset="1" stop-color="#F1F1F4"/></linearGradient></defs>
<path d="M15 4h23l14 14v40a2.5 2.5 0 0 1-2.5 2.5h-34.5A2.5 2.5 0 0 1 12.5 58V6.5A2.5 2.5 0 0 1 15 4z" fill="url(#g)" stroke="#C7C7CC" stroke-width="1"/>
<path d="M38 4v11.5a2.5 2.5 0 0 0 2.5 2.5H52" fill="#E9E9EE" stroke="#C7C7CC" stroke-width="1"/>
<text x="32.2" y="50" font-family="sans-serif" font-size="9.5" font-weight="bold" text-anchor="middle" fill="{color}">{label}</text>
</svg>'''.encode()


class SvgIconEngine(QIconEngine):
    """Motor de iconos SVG con caché; el SVG se genera dinámicamente (colores del tema)."""

    def __init__(self, svg_fn):
        super().__init__()
        self.svg_fn = svg_fn
        self._r = (None, None)
        self._pm = {}

    def _renderer(self):
        data = self.svg_fn()
        if self._r[0] != data:
            self._r = (data, QSvgRenderer(QByteArray(data)))
            self._pm.clear()
        return self._r[1]

    def paint(self, p, rect, mode, state):
        r = self._renderer()
        vb = r.viewBoxF()
        if vb.isEmpty():
            return
        sc = min(rect.width() / vb.width(), rect.height() / vb.height())
        w, h = vb.width() * sc, vb.height() * sc
        target = QRectF(rect.x() + (rect.width() - w) / 2, rect.y() + (rect.height() - h) / 2, w, h)
        p.save()
        if mode == QIcon.Mode.Disabled:
            p.setOpacity(0.35)
        r.render(p, target)
        p.restore()

    def pixmap(self, size, mode, state):
        return self.scaledPixmap(size, mode, state, 1.0)

    def scaledPixmap(self, size, mode, state, scale):
        self._renderer()
        key = (size.width(), size.height(), int(mode.value) if hasattr(mode, "value") else int(mode), round(scale, 2))
        pm = self._pm.get(key)
        if pm is None:
            w, h = max(1, int(size.width() * scale)), max(1, int(size.height() * scale))
            pm = QPixmap(w, h)
            pm.fill(Qt.GlobalColor.transparent)
            p = QPainter(pm)
            p.setRenderHint(AA)
            p.setRenderHint(QPainter.RenderHint.SmoothPixmapTransform)
            self.paint(p, QRect(0, 0, w, h), mode, state)
            p.end()
            pm.setDevicePixelRatio(scale)
            if len(self._pm) > 40:
                self._pm.clear()
            self._pm[key] = pm
        return pm

    def clone(self):
        return SvgIconEngine(self.svg_fn)


# ════════════════════════════════════════════════════════════════════ vidrio de KWin
class KWinGlass:
    """Desenfoque real detrás de la ventana, igual que Configuración (cristal-settings):
    KWindowEffects::enableBlurBehind + enableBackgroundContrast(1.0, 1.0, 1.6) sobre una
    región redondeada 1 px por dentro del borde. Se llama a libKF6WindowSystem con ctypes."""

    def __init__(self):
        self.ok = False
        self.reason = ""
        self._blur = self._contrast = None
        self._fx = (0.0, None)
        self.dbus_error = ""
        try:
            self._load()
            self.ok = True
        except Exception as e:  # noqa
            self.reason = str(e)

    @staticmethod
    def _lib_file(name):
        for line in open("/proc/self/maps", encoding="utf-8", errors="ignore"):
            if name in line and "/" in line:
                return line[line.index("/"):].strip()
        return None

    def _load(self):
        libdir = QLibraryInfo.path(QLibraryInfo.LibraryPath.LibrariesPath)
        if not libdir.startswith(("/usr/lib", "/usr/lib64")):
            raise RuntimeError("PyQt6 no usa las Qt del sistema: instálalo con «sudo dnf install python3-pyqt6».")
        if QGuiApplication.platformName() not in ("wayland", "xcb"):
            raise RuntimeError(f"Plataforma «{QGuiApplication.platformName()}» sin desenfoque.")
        name = ctypes.util.find_library("KF6WindowSystem") or "libKF6WindowSystem.so.6"
        try:
            lib = ctypes.CDLL(name)
        except OSError:
            raise RuntimeError("Falta KF6 WindowSystem: instálalo con «sudo dnf install kf6-kwindowsystem».")
        path = self._lib_file("libKF6WindowSystem")
        data = open(path, "rb").read() if path else b""
        mb = re.search(rb"_ZN14KWindowEffects16enableBlurBehindEP7QWindowbRK7QRegion", data)
        mc = re.search(rb"_ZN14KWindowEffects24enableBackgroundContrastEP7QWindowbd+RK7QRegion", data)
        bname = (mb.group() if mb else b"_ZN14KWindowEffects16enableBlurBehindEP7QWindowbRK7QRegion").decode()
        self._blur = getattr(lib, bname)
        self._blur.argtypes = [ctypes.c_void_p, ctypes.c_bool, ctypes.c_void_p]
        self._blur.restype = None
        cname = (mc.group() if mc else b"_ZN14KWindowEffects24enableBackgroundContrastEP7QWindowbdddRK7QRegion").decode()
        try:
            self._contrast = getattr(lib, cname)
            nd = len(re.search(r"QWindowb(d+)RK7", cname).group(1))
            if nd != 3:
                raise AttributeError(cname)
            self._contrast.argtypes = [ctypes.c_void_p, ctypes.c_bool] + [ctypes.c_double] * nd + [ctypes.c_void_p]
            self._contrast.restype = None
        except AttributeError:
            self._contrast = None

    def effects(self):
        """Efectos cargados en KWin (caché de 3 s). None si no se puede preguntar."""
        t, fx = self._fx
        if time.monotonic() - t < 3:
            return fx
        fx = None
        if HAVE_DBUS:
            try:
                bus = QDBusConnection.sessionBus()
                props = QDBusInterface("org.kde.KWin", "/Effects", "org.freedesktop.DBus.Properties", bus)
                props.setTimeout(1500)
                msg = props.call("Get", "org.kde.kwin.Effects", "loadedEffects")
                if msg.type() == QDBusMessage.MessageType.ReplyMessage and msg.arguments():
                    v = msg.arguments()[0]
                    if hasattr(v, "variant"):
                        v = v.variant()
                    if isinstance(v, (list, tuple)):
                        fx = [str(x) for x in v]
                if fx is None:
                    eff = QDBusInterface("org.kde.KWin", "/Effects", "org.kde.kwin.Effects", bus)
                    eff.setTimeout(1500)
                    found = []
                    for name in ("blur", "forceblur", "better_blur", "kwin_better_blur", "contrast"):
                        r = eff.call("isEffectLoaded", name)
                        if r.type() == QDBusMessage.MessageType.ReplyMessage and r.arguments() and r.arguments()[0] is True:
                            found.append(name)
                    if r.type() == QDBusMessage.MessageType.ReplyMessage:
                        fx = found
                    else:
                        self.dbus_error = r.errorMessage()
            except Exception as e:  # noqa
                self.dbus_error = str(e)
                fx = None
        self._fx = (time.monotonic(), fx)
        return fx

    def blur_loaded(self):
        fx = self.effects()
        if fx is None:  # sin D-Bus: mirar kwinrc
            return self.kwinrc_blur()
        return any("blur" in e.lower() for e in fx)

    @staticmethod
    def kwinrc_blur():
        """Sin D-Bus: «Desenfoque» viene activo salvo blurEnabled=false; también cuenta
        cualquier desenfoque de terceros (Better Blur, Force Blur…) activado en [Plugins]."""
        cp = configparser.ConfigParser(strict=False, interpolation=None)
        try:
            cp.read(os.path.join(XDG_CONFIG, "kwinrc"), encoding="utf-8")
        except Exception:
            return True
        if not cp.has_section("Plugins"):
            return True
        if cp.get("Plugins", "blurEnabled", fallback="true").strip().lower() != "false":
            return True
        return any("blur" in k and k.endswith("enabled") and v.strip().lower() == "true"
                   for k, v in cp.items("Plugins"))

    def available(self):
        return self.ok and self.blur_loaded()

    def apply(self, window, rect, radius, enabled=True):
        """window: QWindow; rect: zona del marco en coordenadas de la ventana."""
        if not self.ok or window is None:
            return
        inset = 1
        r = QRect(rect).adjusted(inset, inset, -inset, -inset)
        if radius > 0:
            path = QPainterPath()
            path.addRoundedRect(QRectF(r), radius - inset, radius - inset)
            region = QRegion(path.toFillPolygon().toPolygon()).intersected(QRegion(r))
        else:
            region = QRegion(r)
        try:
            wp = sip.unwrapinstance(window)
            rp = sip.unwrapinstance(region)
            self._blur(wp, bool(enabled), rp)
            if self._contrast is not None:
                fx = self.effects()
                contrast = enabled and (fx is None or "contrast" in fx)
                self._contrast(wp, bool(contrast), 1.0, 1.0, 1.6, rp)
        except Exception as e:  # noqa
            self.reason = str(e)


def cristal_glass_default():
    """Usa la misma opacidad de vidrio que Configuración si está guardada."""
    cp = configparser.ConfigParser(strict=False, interpolation=None)
    try:
        cp.read(os.path.join(XDG_CONFIG, "cristalsettingsrc"), encoding="utf-8")
        return max(20, min(100, int(cp.get("General", "glass", fallback="62"))))
    except Exception:
        return 62


# ════════════════════════════════════════════════════════════════════ tema
def tinta_menu():
    return QColor("#f2f2f4") if S.theme.dark else QColor("#1d1d1f")


def cristal_menu(ventana, zona, radio):
    if S.kwin and S.kwin.ok:
        S.kwin.apply(ventana, zona, radio, S.theme.is_glass)


class Theme:
    def __init__(self, dark, accent, glass=None):
        self.dark = dark
        self.accent = QColor(accent)
        self.is_glass = glass is not None
        self.menu_alpha = 255
        ca = sa = 255
        if dark:
            self.content = QColor(29, 29, 31, ca)
            self.sidebar = QColor(44, 44, 47, max(70, sa))
            self.text = QColor(236, 236, 240)
            self.secondary = QColor(152, 152, 157)
            self.tertiary = QColor(98, 98, 103)
            self.separator = QColor(255, 255, 255, 24)
            self.glass = QColor(62, 62, 66, 235)
            self.glass_border = QColor(255, 255, 255, 30)
            self.hover = QColor(255, 255, 255, 18)
            self.sel_inactive = QColor(255, 255, 255, 40)
            self.icon_sel = QColor(255, 255, 255, 30)
            self.alt_row = QColor(255, 255, 255, 9)
            self.window_border = QColor(0, 0, 0, 170)
            self.inner_border = QColor(255, 255, 255, 28)
            self.sidebar_border = QColor(255, 255, 255, 22)
            self.sidebar_sel = QColor(255, 255, 255, 30)
            self.field = QColor(255, 255, 255, 20)
            self.shadow = 90
            self.lights_off = QColor(80, 80, 84)
        else:
            self.content = QColor(255, 255, 255, ca)
            self.sidebar = QColor(244, 244, 247, max(70, sa))
            self.text = QColor(28, 28, 30)
            self.secondary = QColor(112, 112, 117)
            self.tertiary = QColor(178, 178, 183)
            self.separator = QColor(0, 0, 0, 22)
            self.glass = QColor(255, 255, 255, 238)
            self.glass_border = QColor(0, 0, 0, 24)
            self.hover = QColor(0, 0, 0, 13)
            self.sel_inactive = QColor(0, 0, 0, 28)
            self.icon_sel = QColor(0, 0, 0, 22)
            self.alt_row = QColor(0, 0, 0, 8)
            self.window_border = QColor(0, 0, 0, 55)
            self.inner_border = QColor(255, 255, 255, 0)
            self.sidebar_border = QColor(0, 0, 0, 16)
            self.sidebar_sel = QColor(0, 0, 0, 24)
            self.field = QColor(0, 0, 0, 12)
            self.shadow = 46
            self.lights_off = QColor(205, 205, 210)
        self.edge = QColor(255, 255, 255, 26) if dark else QColor(255, 255, 255, 140)
        # controles planos como en Configuración: ctl, ctlHover y line de Theme.qml
        self.ctl = QColor(255, 255, 255, 31) if dark else QColor(0, 0, 0, 18)
        self.ctl_hover = QColor(255, 255, 255, 46) if dark else QColor(0, 0, 0, 28)
        self.line = QColor(self.text.red(), self.text.green(), self.text.blue(), 26 if dark else 31)
        if self.is_glass:
            # misma receta que Configuración: color de ventana con opacidad «glass»,
            # barra lateral y cápsulas como capas claras encima del desenfoque
            a = int(max(0.2, min(1.0, glass)) * 255)
            self.menu_alpha = min(255, a + 25)
            self.content = QColor(30, 30, 32, a) if dark else QColor(246, 246, 248, a)
            self.sidebar = QColor(255, 255, 255, 12) if dark else QColor(255, 255, 255, 87)
            self.glass = QColor(255, 255, 255, 31) if dark else QColor(255, 255, 255, 148)
            self.glass_border = QColor(255, 255, 255, 34) if dark else QColor(255, 255, 255, 170)
            self.sidebar_border = QColor(255, 255, 255, 26) if dark else QColor(255, 255, 255, 140)
            self.window_border = QColor(255, 255, 255, 33) if dark else QColor(0, 0, 0, 41)
            self.inner_border = self.edge
            self.alt_row = QColor(255, 255, 255, 8) if dark else QColor(255, 255, 255, 70)
            self.field = QColor(255, 255, 255, 22) if dark else QColor(255, 255, 255, 120)

    def color(self, role):
        return getattr(self, role) if isinstance(role, str) else QColor(role)

    def opaque(self, c):
        if self.is_glass and c is self.content:
            return QColor(c.red(), c.green(), c.blue())
        base = QColor(30, 30, 30) if self.dark else QColor(255, 255, 255)
        return blend(base, QColor(c.red(), c.green(), c.blue()), c.alphaF())

    def palette(self):
        p = QPalette()
        cont = self.opaque(self.content)
        alt = blend(cont, QColor(255, 255, 255) if self.dark else QColor(0, 0, 0), self.alt_row.alphaF())
        roles = {
            QPalette.ColorRole.Window: cont, QPalette.ColorRole.WindowText: self.text,
            QPalette.ColorRole.Base: cont, QPalette.ColorRole.AlternateBase: alt,
            QPalette.ColorRole.Text: self.text, QPalette.ColorRole.Button: self.opaque(self.glass),
            QPalette.ColorRole.ButtonText: self.text, QPalette.ColorRole.Highlight: self.accent,
            QPalette.ColorRole.HighlightedText: QColor("white"), QPalette.ColorRole.ToolTipBase: self.opaque(self.glass),
            QPalette.ColorRole.ToolTipText: self.text, QPalette.ColorRole.PlaceholderText: self.secondary,
            QPalette.ColorRole.Link: self.accent, QPalette.ColorRole.BrightText: QColor("white"),
            QPalette.ColorRole.Light: blend(cont, QColor("white"), .5), QPalette.ColorRole.Midlight: blend(cont, QColor("gray"), .2),
            QPalette.ColorRole.Mid: blend(cont, QColor("gray"), .4), QPalette.ColorRole.Dark: blend(cont, QColor("black"), .3),
            QPalette.ColorRole.Shadow: QColor(0, 0, 0),
        }
        for g in (QPalette.ColorGroup.Active, QPalette.ColorGroup.Inactive, QPalette.ColorGroup.Disabled):
            for r, c in roles.items():
                p.setColor(g, r, c)
        for r in (QPalette.ColorRole.WindowText, QPalette.ColorRole.Text, QPalette.ColorRole.ButtonText):
            p.setColor(QPalette.ColorGroup.Disabled, r, self.tertiary)
        return p

    def qss(self):
        a = self.accent
        txt, sec, sep = css(self.text), css(self.secondary), css(self.separator)
        glass, gb, hov = css(self.opaque(self.glass)), css(self.glass_border), css(self.hover)
        cont = css(self.opaque(self.content))
        menu_bg = css(QColor(50, 50, 54) if self.dark else QColor(250, 250, 252))
        handle = css(QColor(255, 255, 255, 70) if self.dark else QColor(0, 0, 0, 60))
        handle_h = css(QColor(255, 255, 255, 120) if self.dark else QColor(0, 0, 0, 110))
        mb = QColor(50, 50, 54) if self.dark else QColor(250, 250, 252)
        mb.setAlpha(self.menu_alpha)
        menu_bg_m = css(mb)
        if mb.alpha() < 250:        # los menús de Isla dejan ver más el desenfoque
            mb.setAlpha(int(mb.alpha() * 0.66))
        menu_bg_isla = css(mb)
        menu_qss = f"""
QMenu {{ background: {menu_bg_m}; color: {txt}; border: 1px solid {gb}; border-radius: 11px; padding: 5px 0; }}
QMenu::item {{ padding: 4px 26px 4px 24px; margin: 0 5px; border-radius: 6px; background: transparent; }}
QMenu::item:selected {{ background: {css(a)}; color: white; }}
QMenu::item:disabled {{ color: {css(self.tertiary)}; }}
QMenu::separator {{ height: 1px; background: {sep}; margin: 5px 12px; }}
QMenu::icon {{ padding-left: 8px; }}
QMenu::right-arrow {{ width: 8px; height: 8px; }}
QMenu#IslaMenu {{ background: {menu_bg_isla}; border-radius: 20px; padding: 0; }}
"""
        return f"""
QToolTip {{ background: {menu_bg}; color: {txt}; border: 1px solid {gb}; border-radius: 6px; padding: 4px 7px; }}
{menu_qss}QScrollBar:vertical {{ background: transparent; width: 11px; margin: 2px 1px; }}
QScrollBar::handle:vertical {{ background: {handle}; border-radius: 3px; min-height: 36px; margin: 0 2px; }}
QScrollBar::handle:vertical:hover {{ background: {handle_h}; margin: 0 1px; border-radius: 4px; }}
QScrollBar:horizontal {{ background: transparent; height: 11px; margin: 1px 2px; }}
QScrollBar::handle:horizontal {{ background: {handle}; border-radius: 3px; min-width: 36px; margin: 2px 0; }}
QScrollBar::handle:horizontal:hover {{ background: {handle_h}; }}
QScrollBar::add-line, QScrollBar::sub-line {{ width: 0; height: 0; }}
QScrollBar::add-page, QScrollBar::sub-page {{ background: none; }}
QAbstractItemView {{ background: transparent; border: none; outline: 0; }}
QHeaderView {{ background: transparent; border: none; }}
QHeaderView::section {{ background: transparent; color: {sec}; border: none; border-right: 1px solid {sep};
    border-bottom: 1px solid {sep}; padding: 4px 8px; font-size: 12px; }}
QHeaderView::section:last {{ border-right: none; }}
QHeaderView::up-arrow, QHeaderView::down-arrow {{ width: 9px; height: 9px; subcontrol-position: center right; right: 6px; }}
QLineEdit {{ background: {css(self.field)}; color: {txt}; border: 1px solid {gb}; border-radius: 7px; padding: 4px 7px;
    selection-background-color: {css(a)}; selection-color: white; }}
QLineEdit:focus {{ border: 2px solid {css(QColor(a.red(), a.green(), a.blue(), 150))}; padding: 3px 6px; }}
QLineEdit#SearchField, QLineEdit#SearchField:focus {{ background: transparent; border: none; padding: 0 2px; }}
QLineEdit#RenameEdit {{ background: {cont}; border: 2px solid {css(a)}; border-radius: 4px; padding: 0 3px; }}
QPlainTextEdit {{ background: transparent; color: {txt}; border: none; selection-background-color: {css(a)}; }}
QPlainTextEdit#RenameEdit {{ background: {cont}; color: {txt}; border: 2px solid {css(a)}; border-radius: 9px; padding: 0;
    selection-color: white; }}
QPushButton {{ background: {glass}; color: {txt}; border: 1px solid {gb}; border-radius: 8px; padding: 5px 16px; min-height: 18px; }}
QPushButton:hover {{ background: {css(blend(self.opaque(self.glass), self.text, .06))}; }}
QPushButton:pressed {{ background: {css(blend(self.opaque(self.glass), self.text, .14))}; }}
QPushButton:default {{ background: {css(a)}; color: white; border: none; }}
QPushButton:disabled {{ color: {css(self.tertiary)}; }}
QPushButton#Flat {{ background: transparent; border: none; color: {css(a)}; padding: 3px 8px; }}
QPushButton#Flat:hover {{ background: {hov}; }}
QComboBox {{ background: {glass}; color: {txt}; border: 1px solid {gb}; border-radius: 7px; padding: 4px 10px; min-height: 18px; }}
QComboBox::drop-down {{ border: none; width: 18px; }}
QComboBox QAbstractItemView {{ background: {menu_bg}; border: 1px solid {gb}; border-radius: 8px; padding: 4px;
    selection-background-color: {css(a)}; selection-color: white; }}
QCheckBox {{ spacing: 8px; color: {txt}; }}
QProgressBar {{ background: {sep}; border: none; border-radius: 3px; max-height: 6px; min-height: 6px; }}
QProgressBar::chunk {{ background: {css(a)}; border-radius: 3px; }}
QSlider::groove:horizontal {{ height: 4px; background: {sep}; border-radius: 2px; }}
QSlider::sub-page:horizontal {{ background: {css(a)}; border-radius: 2px; }}
QSlider::handle:horizontal {{ background: {css(QColor(235,235,240) if self.dark else QColor('white'))}; border: 1px solid {gb};
    width: 15px; height: 15px; margin: -6px 0; border-radius: 8px; }}
QSplitter::handle {{ background: transparent; }}
QTabBar#Tabs {{ background: transparent; }}
QTabBar#Tabs::tab {{ background: transparent; color: {sec}; border: none; border-radius: 9px; margin: 0 2px; padding: 5px 12px;
    min-width: 90px; font-size: 12px; }}
QTabBar#Tabs::tab:selected {{ background: {glass}; color: {txt}; border: 1px solid {gb}; }}
QTabBar#Tabs::tab:hover:!selected {{ background: {hov}; }}
QToolButton#CapBtn {{ border: none; border-radius: 13px; background: transparent; padding: 0; }}
QToolButton#CapBtn:hover {{ background: {css(self.ctl_hover)}; }}
QToolButton#CapBtn:pressed {{ background: {css(self.ctl_hover)}; }}
QToolButton#CapBtn:checked {{ background: {css(self.ctl_hover)}; }}
QToolButton#CapBtn::menu-indicator {{ image: none; width: 0; }}
QLabel#Title {{ font-size: 15px; font-weight: 700; color: {txt}; }}
QLabel#Secondary {{ color: {sec}; }}
QLabel#Section {{ color: {sec}; font-weight: 600; font-size: 12px; }}
QFrame#SidePanel {{ background: {css(self.sidebar)}; border: 1px solid {css(self.line if self.is_glass else self.sidebar_border)}; border-radius: 15px; }}
QListView#FinderColumn {{ border-right: 1px solid {sep}; }}
QFrame#Banner {{ background: transparent; border-bottom: 1px solid {sep}; }}
QFrame#Banner[admin="true"] {{ background: rgba(215, 45, 45, 220); border-bottom: none; }}
QFrame#Banner[admin="true"] QLabel {{ color: white; }}
QWidget#BottomBar {{ border-top: 1px solid {sep}; }}
QWidget#TermPanel {{ border-top: 1px solid {sep}; }}
QScrollArea {{ background: transparent; border: none; }}
QDialog {{ background: {cont}; }}
"""


# ════════════════════════════════════════════════════════════════════ configuración
class Config(dict):
    DEFAULTS = {
        "view_mode": "icons", "icon_size": 64, "show_hidden": False, "show_pathbar": True,
        "show_statusbar": True, "show_preview": False, "show_sidebar": True, "theme": "auto",
        "accent": "azul", "native_titlebar": False, "thumbnails": True, "single_click": False,
        "sidebar_width": 210, "size": [1080, 680], "favorites": None, "sort_column": 0,
        "sort_order": 0, "blur": True, "glass": None, "doc_icons": "tema", "warn_ext": True,
        "warn_empty_trash": True, "new_window_path": "home", "servers": [], "git_status": True,
    }

    def __init__(self):
        super().__init__(self.DEFAULTS)
        try:
            with open(CONFIG_FILE, encoding="utf-8") as f:
                data = json.load(f)
            if isinstance(data, dict):
                self.update({k: v for k, v in data.items() if k in self.DEFAULTS})
        except (OSError, ValueError):
            pass

    def save(self):
        try:
            os.makedirs(os.path.dirname(CONFIG_FILE), exist_ok=True)
            tmp = CONFIG_FILE + ".tmp"
            with open(tmp, "w", encoding="utf-8") as f:
                json.dump(dict(self), f, indent=2, ensure_ascii=False)
            os.replace(tmp, CONFIG_FILE)
        except OSError:
            pass


# ════════════════════════════════════════════════════════════════════ miniaturas / caché asíncrona
def thumbable(mime):
    return (mime.startswith("image/") or mime.startswith("video/") or mime == "application/pdf"
            or (biblioteca_musica is not None and mime.startswith("audio/")))


def portada_musica(path):
    """La carátula que trae la canción o, si no trae, la imagen «cover» de su carpeta."""
    img = QImage()
    img.loadFromData(biblioteca_musica.etiquetas(path).get("img") or b"")
    if img.isNull():
        url = biblioteca_musica._portada_de_carpeta(os.path.dirname(path), {})
        img = QImage(QUrl(url).toLocalFile()) if url else img
    return img


def make_thumb(path, mime, size=256, save=True):
    """Se ejecuta en un hilo. Usa la caché freedesktop (compartida con Dolphin)."""
    try:
        st = os.stat(path)
    except OSError:
        return None
    mtime = int(st.st_mtime)
    uri = bytes(QUrl.fromLocalFile(path).toEncoded()).decode()
    md5 = hashlib.md5(uri.encode()).hexdigest()
    if size <= 512:
        for sub in ("x-large", "large", "normal") if size > 128 else ("normal", "large"):
            tp = os.path.join(THUMB_DIR, sub, md5 + ".png")
            if os.path.exists(tp):
                r = QImageReader(tp)
                if r.text("Thumb::MTime") == str(mtime):
                    img = r.read()
                    if not img.isNull() and max(img.width(), img.height()) >= min(size, 128):
                        return img
    img = None
    try:
        if mime.startswith("image/"):
            if st.st_size > 200 * 1024 * 1024:
                return None
            r = QImageReader(path)
            r.setAutoTransform(True)
            sz = r.size()
            if sz.isValid() and (sz.width() > size or sz.height() > size):
                r.setScaledSize(sz.scaled(size, size, Qt.AspectRatioMode.KeepAspectRatio))
            img = r.read()
        elif mime.startswith("audio/") and biblioteca_musica is not None:
            img = portada_musica(path)
        elif mime.startswith("video/") and shutil.which("ffmpegthumbnailer"):
            fd, tmp = tempfile.mkstemp(suffix=".png")
            os.close(fd)
            subprocess.run(["ffmpegthumbnailer", "-i", path, "-o", tmp, "-s", str(size), "-t", "10%"],
                           capture_output=True, timeout=25)
            img = QImage(tmp)
            os.unlink(tmp)
        elif mime == "application/pdf" and shutil.which("pdftoppm"):
            d = tempfile.mkdtemp()
            base = os.path.join(d, "p")
            subprocess.run(["pdftoppm", "-png", "-singlefile", "-f", "1", "-l", "1", "-scale-to", str(size), path, base],
                           capture_output=True, timeout=25)
            img = QImage(base + ".png")
            shutil.rmtree(d, ignore_errors=True)
    except Exception:
        img = None
    if img is None or img.isNull():
        return None
    if img.width() > size or img.height() > size:
        img = img.scaled(size, size, Qt.AspectRatioMode.KeepAspectRatio, Qt.TransformationMode.SmoothTransformation)
    if save and size == 256 and not path.startswith(THUMB_DIR) and (st.st_size > 120 * 1024 or not mime.startswith("image/")):
        try:
            d = os.path.join(THUMB_DIR, "large")
            os.makedirs(d, mode=0o700, exist_ok=True)
            c = img.convertToFormat(QImage.Format.Format_ARGB32)
            c.setText("Thumb::URI", uri)
            c.setText("Thumb::MTime", str(mtime))
            tmp = os.path.join(d, f"{md5}.{os.getpid()}.tmp.png")
            if c.save(tmp, "PNG"):
                os.chmod(tmp, 0o600)
                os.replace(tmp, os.path.join(d, md5 + ".png"))
        except Exception:
            pass
    return img


def decorate_thumb(img):
    w, h = img.width(), img.height()
    pad = 3
    pm = QPixmap(w + pad * 2, h + pad * 2)
    pm.fill(Qt.GlobalColor.transparent)
    p = QPainter(pm)
    p.setRenderHint(AA)
    p.setRenderHint(QPainter.RenderHint.SmoothPixmapTransform)
    alpha = img.hasAlphaChannel()
    if not alpha:
        p.setPen(Qt.PenStyle.NoPen)
        p.setBrush(QColor(0, 0, 0, 30))
        p.drawRoundedRect(QRectF(pad - 1, pad + 0.5, w + 2, h + 2), 4, 4)
        path = QPainterPath()
        path.addRoundedRect(QRectF(pad, pad, w, h), 3, 3)
        p.setClipPath(path)
    p.drawImage(pad, pad, img)
    if not alpha:
        p.setClipping(False)
        p.setPen(QPen(QColor(0, 0, 0, 38), 1))
        p.setBrush(Qt.BrushStyle.NoBrush)
        p.drawRoundedRect(QRectF(pad + .5, pad + .5, w - 1, h - 1), 3, 3)
    p.end()
    return QIcon(pm)


def count_entries(path, hidden):
    try:
        with os.scandir(path) as it:
            return sum(1 for e in it if hidden or not e.name.startswith("."))
    except OSError:
        return None


def dir_usage(path):
    total = 0
    n = 0
    for root, dirs, files in os.walk(path):
        for name in files + dirs:
            try:
                total += os.lstat(os.path.join(root, name)).st_size
                n += 1
            except OSError:
                pass
    return (total, n)


class _Bridge(QObject):
    done = pyqtSignal(str, str, object, object)


class _Task(QRunnable):
    def __init__(self, bridge, kind, key, stamp, fn):
        super().__init__()
        self.bridge, self.kind, self.key, self.stamp, self.fn = bridge, kind, key, stamp, fn

    def run(self):
        try:
            v = self.fn()
        except Exception:
            v = None
        try:
            self.bridge.done.emit(self.kind, self.key, self.stamp, v)
        except RuntimeError:
            pass


class AsyncCache(QObject):
    updated = pyqtSignal(str)

    def __init__(self):
        super().__init__()
        self.pool = QThreadPool(self)
        self.pool.setMaxThreadCount(max(2, min(6, os.cpu_count() or 4)))
        self.values = {}
        self.pending = set()
        self.bridge = _Bridge()
        self.bridge.done.connect(self._done)

    def get(self, kind, key, stamp, fn):
        k = (kind, key)
        v = self.values.get(k)
        if v is not None and v[0] == stamp:
            return v[1]
        if k not in self.pending:
            self.pending.add(k)
            self.pool.start(_Task(self.bridge, kind, key, stamp, fn))
        return v[1] if v else None

    def _done(self, kind, key, stamp, value):
        self.pending.discard((kind, key))
        if kind == "thumb":
            value = decorate_thumb(value) if isinstance(value, QImage) and not value.isNull() else False
        elif value is None:
            value = False
        self.values[(kind, key)] = (stamp, value)
        if len(self.values) > 8000:
            for k in list(self.values)[:2000]:
                del self.values[k]
        self.updated.emit(key)

    def drop(self, key):
        for k in [k for k in self.values if k[1] == key]:
            del self.values[k]

    def clear(self):
        self.values.clear()


# ════════════════════════════════════════════════════════════════════ iconos
class Icons:
    def __init__(self):
        self.db = QMimeDatabase()
        self.ext_mime = {}
        self.path_mime = {}
        self.mime_icons = {}
        self.folders = {}
        self.syms = {}
        self.refresh_special()

    def refresh_special(self):
        sp = {}
        L = QStandardPaths.StandardLocation
        for loc, kind in ((L.DesktopLocation, "desktop"), (L.DocumentsLocation, "doc"),
                          (L.DownloadLocation, "download"), (L.PicturesLocation, "photo"),
                          (L.MusicLocation, "music"), (L.MoviesLocation, "film")):
            p = QStandardPaths.writableLocation(loc)
            if p and os.path.normpath(p) != HOME:
                sp[os.path.normpath(p)] = kind
        sp[HOME] = "house"
        sp[TRASH_FILES] = "trash"
        self.special = sp

    def mime(self, path):
        name = os.path.basename(path)
        i = name.rfind(".")
        if 0 < i < len(name) - 1:
            low = name.lower()
            ext = low[i + 1:]
            for e in MULTI_EXT:
                if low.endswith(e):
                    ext = e[1:]
            m = self.ext_mime.get(ext)
            if m is None:
                m = self.db.mimeTypeForFile(name, QMimeDatabase.MatchMode.MatchExtension)
                if m.isDefault():
                    return self._by_content(path)
                self.ext_mime[ext] = m
            return m
        return self._by_content(path)

    def _by_content(self, path):
        m = self.path_mime.get(path)
        if m is None:
            m = self.db.mimeTypeForFile(path)
            if len(self.path_mime) > 6000:
                self.path_mime.clear()
            self.path_mime[path] = m
        return m

    def sym(self, name, role="text"):
        key = (name, role)
        ic = self.syms.get(key)
        if ic is None:
            ic = QIcon(SvgIconEngine(lambda n=name, r=role: sym_svg(n, S.theme.color(r).name())))
            self.syms[key] = ic
        return ic

    def folder(self, kind=None):
        ic = self.folders.get(kind)
        if ic is None:
            data = folder_svg(kind)
            ic = QIcon(SvgIconEngine(lambda d=data: d))
            self.folders[kind] = ic
        return ic

    def folder_for(self, path):
        return self.folder(self.special.get(path))

    def mime_icon(self, m):
        mode = S.cfg["doc_icons"]
        key = (m.name(), mode)
        ic = self.mime_icons.get(key)
        if ic is not None:
            return ic
        ic = None
        if mode == "tema":
            for cand in (m.iconName(), m.genericIconName()):
                if cand and QIcon.hasThemeIcon(cand):
                    ic = QIcon.fromTheme(cand)
                    break
        if ic is None:
            n = m.name()
            if n.startswith("image/"):
                cat = "image"
            elif n.startswith("video/"):
                cat = "video"
            elif n.startswith("audio/"):
                cat = "audio"
            elif n == "application/pdf":
                cat = "pdf"
            elif "zip" in n or "tar" in n or "compressed" in n or "archive" in n or "7z" in n or "rar" in n:
                cat = "archive"
            elif n.startswith("text/") or m.inherits("text/plain"):
                cat = "text"
            elif "executable" in n or "appimage" in n or "x-sharedlib" in n:
                cat = "app"
            else:
                cat = "other"
            label = (m.preferredSuffix() or n.split("/")[-1].split("-")[-1]).upper()[:4]
            data = doc_svg(label, DOC_COLORS[cat])
            ic = QIcon(SvgIconEngine(lambda d=data: d))
        self.mime_icons[key] = ic
        return ic

    def for_path(self, path, is_dir=None, thumbs=False, stamp=0):
        if is_dir is None:
            is_dir = os.path.isdir(path)
        if is_dir:
            return self.folder_for(path)
        m = self.mime(path)
        if thumbs and S.cfg["thumbnails"] and thumbable(m.name()):
            t = S.cache.get("thumb", path, stamp, partial(make_thumb, path, m.name()))
            if isinstance(t, QIcon):
                return t
        return self.mime_icon(m)


# ════════════════════════════════════════════════════════════════════ etiquetas (xattr)
class Tags:
    XATTR = "user.xdg.tags"

    def __init__(self):
        self._c = {}

    def get(self, path):
        v = self._c.get(path)
        if v is None:
            try:
                raw = os.getxattr(path, self.XATTR).decode("utf-8", "ignore")
                v = [t.strip() for t in raw.split(",") if t.strip()]
            except (OSError, AttributeError):
                v = []
            if len(self._c) > 20000:
                self._c.clear()
            self._c[path] = v
        return v

    def set(self, path, tags):
        try:
            if tags:
                os.setxattr(path, self.XATTR, ",".join(tags).encode())
            else:
                try:
                    os.removexattr(path, self.XATTR)
                except OSError:
                    pass
            self._c[path] = list(tags)
            return True
        except OSError:
            return False

    @staticmethod
    def match(tag, name):
        n = tag.lower()
        return n == name.lower() or any(n == a for a in next((t[2] for t in TAGS if t[0] == name), ()))

    def has(self, path, name):
        return any(self.match(t, name) for t in self.get(path))

    def toggle(self, paths, name):
        all_have = all(self.has(p, name) for p in paths)
        ok = True
        for p in paths:
            cur = [t for t in self.get(p) if not self.match(t, name)]
            if not all_have:
                cur.append(name)
            ok = self.set(p, cur) and ok
        return ok

    def colors(self, path):
        out = []
        for t in self.get(path):
            for name, col, aliases in TAGS:
                if self.match(t, name):
                    out.append(QColor(col))
                    break
        return out

    def clear_cache(self):
        self._c.clear()


# ════════════════════════════════════════════════════════════════════ aplicaciones (.desktop)
class AppsDB:
    def __init__(self):
        self.apps = None
        self.defaults = {}

    def _dirs(self):
        out = [os.path.join(XDG_DATA, "applications")]
        for d in (os.environ.get("XDG_DATA_DIRS") or "/usr/local/share:/usr/share").split(":"):
            if d:
                out.append(os.path.join(d, "applications"))
        out += ["/var/lib/flatpak/exports/share/applications",
                os.path.join(XDG_DATA, "flatpak/exports/share/applications")]
        seen, res = set(), []
        for d in out:
            d = os.path.normpath(d)
            if d not in seen and os.path.isdir(d):
                seen.add(d)
                res.append(d)
        return res

    @staticmethod
    def parse(path):
        lang = (os.environ.get("LC_MESSAGES") or os.environ.get("LANG") or "es").split(".")[0]
        short = lang.split("_")[0]
        e = {"path": path, "mimes": []}
        names = {}
        in_sec = False
        try:
            with open(path, encoding="utf-8", errors="replace") as f:
                for line in f:
                    line = line.strip()
                    if line.startswith("["):
                        in_sec = line == "[Desktop Entry]"
                        continue
                    if not in_sec or "=" not in line or line.startswith("#"):
                        continue
                    k, v = line.split("=", 1)
                    k = k.strip()
                    v = v.strip()
                    if k.startswith("Name"):
                        names[k] = v
                    elif k == "Exec":
                        e["exec"] = v
                    elif k == "Icon":
                        e["icon"] = v
                    elif k == "MimeType":
                        e["mimes"] = [m for m in v.split(";") if m]
                    elif k == "NoDisplay":
                        e["nodisplay"] = v.lower() == "true"
                    elif k == "Hidden":
                        e["hidden"] = v.lower() == "true"
                    elif k == "Terminal":
                        e["terminal"] = v.lower() == "true"
                    elif k == "Type":
                        e["type"] = v
        except OSError:
            return None
        e["name"] = names.get(f"Name[{lang}]") or names.get(f"Name[{short}]") or names.get("Name") or os.path.basename(path)
        return e

    def load(self):
        if self.apps is not None:
            return
        self.apps = {}
        for d in self._dirs():
            for root, _, files in os.walk(d):
                for fn in files:
                    if not fn.endswith(".desktop"):
                        continue
                    p = os.path.join(root, fn)
                    did = os.path.relpath(p, d).replace("/", "-")
                    if did in self.apps:
                        continue
                    e = self.parse(p)
                    if e:
                        e["id"] = did
                        self.apps[did] = e

    def default_for(self, mime_name):
        if mime_name in self.defaults:
            return self.defaults[mime_name]
        did = None
        try:
            r = subprocess.run(["xdg-mime", "query", "default", mime_name], capture_output=True, text=True, timeout=3)
            did = r.stdout.strip() or None
        except Exception:
            pass
        self.defaults[mime_name] = did
        return did

    def for_mime(self, m):
        self.load()
        names = {m.name(), *m.allAncestors(), *m.aliases()}
        res = [a for a in self.apps.values() if a.get("exec") and not a.get("hidden") and a.get("type", "Application") == "Application"
               and names.intersection(a["mimes"])]
        res.sort(key=lambda a: a["name"].lower())
        did = self.default_for(m.name())
        if did:
            for i, a in enumerate(res):
                if a["id"] == did:
                    res.insert(0, res.pop(i))
                    break
        return res

    def all_apps(self):
        self.load()
        return sorted((a for a in self.apps.values() if a.get("exec") and not a.get("hidden") and not a.get("nodisplay")
                       and a.get("type", "Application") == "Application"), key=lambda a: a["name"].lower())

    @staticmethod
    def icon(app):
        ic = app.get("icon") or ""
        if ic.startswith("/") and os.path.exists(ic):
            return QIcon(ic)
        return QIcon.fromTheme(ic) if ic else QIcon()

    def launch(self, app, paths):
        try:
            args = shlex.split(app["exec"])
        except ValueError:
            args = app["exec"].split()
        single = any(a in ("%f", "%u") for a in args)
        groups = [[p] for p in paths] if (single and len(paths) > 1) else [paths]
        ok = True
        for files in groups:
            out, used = [], False
            for a in args:
                if a in ("%F", "%U"):
                    out += files
                    used = True
                elif a in ("%f", "%u"):
                    if files:
                        out.append(files[0])
                    used = True
                elif a == "%i":
                    if app.get("icon"):
                        out += ["--icon", app["icon"]]
                elif a == "%c":
                    out.append(app["name"])
                elif a == "%k":
                    out.append(app["path"])
                elif a in ("%d", "%D", "%n", "%N", "%v", "%m"):
                    continue
                else:
                    a = re.sub(r"%[fFuU]", lambda _m: files[0] if files else "", a)
                    out.append(a.replace("%%", "%"))
            if not used:
                out += files
            if not out:
                continue
            if app.get("terminal"):
                t = which_terminal()
                if t:
                    out = [t, "-e"] + out
            wd = os.path.dirname(files[0]) if files else HOME
            ok = QProcess.startDetached(out[0], out[1:], wd)[0] and ok
        return ok

    def set_default(self, app_id, mime_name):
        try:
            subprocess.run(["xdg-mime", "default", app_id, mime_name], timeout=5)
            self.defaults[mime_name] = app_id
            return True
        except Exception:
            return False


# ════════════════════════════════════════════════════════════════════ papelera
def trash_file(path):
    try:
        r = QFile.moveToTrash(path)
        if isinstance(r, tuple):
            if r[0]:
                return True, r[1] or None
        elif r:
            return True, None
    except Exception:
        pass
    if shutil.which("gio"):
        try:
            if subprocess.run(["gio", "trash", path], capture_output=True, timeout=60).returncode == 0:
                return True, None
        except Exception:
            pass
    return False, None


def trash_info_path(trashed):
    return os.path.join(TRASH_INFO, os.path.basename(trashed) + ".trashinfo")


def trash_original(trashed):
    try:
        with open(trash_info_path(trashed), encoding="utf-8") as f:
            for line in f:
                if line.startswith("Path="):
                    return urllib.parse.unquote(line[5:].strip())
    except OSError:
        pass
    return None


def trash_count():
    try:
        return len(os.listdir(TRASH_FILES))
    except OSError:
        return 0


# ════════════════════════════════════════════════════════════════════ operaciones de archivo
class Cancelled(Exception):
    pass


class FileJob(QThread):
    conflict = pyqtSignal(str, str)

    VERBS = {"copy": "Copiando", "move": "Moviendo", "duplicate": "Duplicando", "trash": "Moviendo a la papelera",
             "delete": "Eliminando", "move_pairs": "Moviendo", "restore": "Restaurando", "compress": "Comprimiendo",
             "extract": "Extrayendo", "empty_trash": "Vaciando la papelera", "untrash": "Restaurando"}

    def __init__(self, op, sources=(), dest=None, pairs=None):
        super().__init__()
        self.op = op
        self.sources = [os.path.normpath(s) for s in sources]
        self.dest = os.path.normpath(dest) if dest else None
        self.pairs = pairs or []
        self.results, self.errors = [], []
        self.undo = None
        self.record_undo = True
        self.cancel = False
        self.answer = None
        self.apply_all = None
        self.total = 0
        self.done = 0
        self.cur = ""
        self.win = None
        self.on_done = None
        self.started_at = time.monotonic()

    def describe(self):
        n = len(self.sources) or len(self.pairs)
        what = f"“{os.path.basename(self.sources[0])}”" if len(self.sources) == 1 else f"{n} elementos"
        verb = self.VERBS.get(self.op, "Procesando")
        if self.op in ("copy", "move") and self.dest:
            return f"{verb} {what} a “{display_name(self.dest)}”"
        if self.op == "empty_trash":
            return verb
        return f"{verb} {what}"

    def run(self):
        try:
            getattr(self, "_op_" + self.op)()
        except Cancelled:
            pass
        except Exception as e:  # noqa
            self.errors.append(str(e))

    # helpers
    def _check(self):
        if self.cancel:
            raise Cancelled()

    def _tick(self, n, name=""):
        self.done += n
        if name:
            self.cur = name

    def _size(self, p):
        tot = 0
        try:
            st = os.lstat(p)
        except OSError:
            return 1
        if stat.S_ISDIR(st.st_mode):
            for root, dirs, files in os.walk(p):
                self._check()
                for n in dirs + files:
                    try:
                        tot += os.lstat(os.path.join(root, n)).st_size + 1
                    except OSError:
                        pass
            return tot + 1
        return st.st_size + 1

    def _resolve(self, src, dst):
        if not os.path.lexists(dst):
            return dst
        if self.apply_all:
            ans = self.apply_all
        else:
            self.answer = None
            self.conflict.emit(src, dst)
            ans, all_ = self.answer or ("cancel", False)
            if all_:
                self.apply_all = ans
        if ans == "skip":
            return None
        if ans == "cancel":
            raise Cancelled()
        if ans == "keep":
            return unique_path(os.path.dirname(dst), os.path.basename(dst))
        # replace
        if os.path.normpath(src) == os.path.normpath(dst):
            return None
        self._remove(dst)
        return dst

    def _remove(self, p):
        if os.path.isdir(p) and not os.path.islink(p):
            shutil.rmtree(p)
        else:
            os.unlink(p)

    def _copy_file(self, src, dst):
        name = os.path.basename(src)
        try:
            with open(src, "rb") as fi, open(dst, "wb") as fo:
                fast = hasattr(os, "copy_file_range")
                while True:
                    self._check()
                    if fast:
                        try:
                            n = os.copy_file_range(fi.fileno(), fo.fileno(), 64 << 20)
                            if n == 0:
                                break
                            self._tick(n, name)
                            continue
                        except OSError:
                            fast = False
                    b = fi.read(4 << 20)
                    if not b:
                        break
                    fo.write(b)
                    self._tick(len(b), name)
        except Cancelled:
            try:
                os.unlink(dst)
            except OSError:
                pass
            raise
        try:
            shutil.copystat(src, dst)
        except OSError:
            pass
        self._tick(1, name)

    def _copy_any(self, src, dst):
        self._check()
        if os.path.islink(src):
            os.symlink(os.readlink(src), dst)
            self._tick(1, os.path.basename(src))
        elif os.path.isdir(src):
            os.mkdir(dst)
            with os.scandir(src) as it:
                entries = list(it)
            for e in entries:
                try:
                    self._copy_any(e.path, os.path.join(dst, e.name))
                except Cancelled:
                    raise
                except OSError as ex:
                    self.errors.append(f"{e.name}: {ex.strerror or ex}")
            try:
                shutil.copystat(src, dst)
            except OSError:
                pass
            self._tick(1, os.path.basename(src))
        else:
            self._copy_file(src, dst)

    def _move_one(self, s, d):
        try:
            os.rename(s, d)
            self._tick(1, os.path.basename(s))
        except OSError as e:
            if e.errno != errno.EXDEV:
                raise
            self.total += self._size(s)
            try:
                self._copy_any(s, d)
            except Cancelled:
                if os.path.lexists(d):
                    self._remove(d)
                raise
            self._remove(s)

    # operaciones
    def _op_copy(self):
        self.total = sum(self._size(s) for s in self.sources)
        created = []
        for s in self.sources:
            name = os.path.basename(s)
            if self.dest == s or self.dest.startswith(s + "/"):
                self.errors.append(f"“{name}” no se puede copiar dentro de sí mismo.")
                continue
            if os.path.dirname(s) == self.dest:
                dst = unique_path(self.dest, name, "copia")
            else:
                dst = self._resolve(s, os.path.join(self.dest, name))
                if not dst:
                    continue
            try:
                self._copy_any(s, dst)
                created.append(dst)
            except Cancelled:
                if os.path.lexists(dst):
                    try:
                        self._remove(dst)
                    except OSError:
                        pass
                raise
            except OSError as e:
                self.errors.append(f"{name}: {e.strerror or e}")
        self.results = created
        self.undo = ("created", created)

    def _op_duplicate(self):
        self.total = sum(self._size(s) for s in self.sources)
        created = []
        for s in self.sources:
            dst = unique_path(os.path.dirname(s), os.path.basename(s), "copia")
            try:
                self._copy_any(s, dst)
                created.append(dst)
            except OSError as e:
                self.errors.append(f"{os.path.basename(s)}: {e.strerror or e}")
        self.results = created
        self.undo = ("created", created)

    def _op_move(self):
        self.total = len(self.sources)
        pairs = []
        for s in self.sources:
            name = os.path.basename(s)
            if os.path.dirname(s) == self.dest:
                continue
            if self.dest == s or self.dest.startswith(s + "/"):
                self.errors.append(f"“{name}” no se puede mover dentro de sí mismo.")
                continue
            dst = self._resolve(s, os.path.join(self.dest, name))
            if not dst:
                continue
            try:
                self._move_one(s, dst)
                pairs.append((s, dst))
            except OSError as e:
                self.errors.append(f"{name}: {e.strerror or e}")
        self.results = [d for _, d in pairs]
        self.undo = ("moved", pairs)

    def _op_move_pairs(self):
        self.total = len(self.pairs)
        done = []
        for s, d in self.pairs:
            try:
                os.makedirs(os.path.dirname(d), exist_ok=True)
                if os.path.lexists(d):
                    d = unique_path(os.path.dirname(d), os.path.basename(d))
                self._move_one(s, d)
                done.append((s, d))
            except OSError as e:
                self.errors.append(f"{os.path.basename(s)}: {e.strerror or e}")
        self.results = [d for _, d in done]
        self.undo = ("moved", done)

    def _op_untrash(self):
        self._op_move_pairs()
        for s, _ in self.pairs:
            try:
                os.unlink(trash_info_path(s))
            except OSError:
                pass
        self.undo = None

    def _op_trash(self):
        self.total = len(self.sources)
        pairs = []
        for s in self.sources:
            self._check()
            ok, tp = trash_file(s)
            if ok:
                pairs.append((s, tp))
            else:
                self.errors.append(f"“{os.path.basename(s)}” no se pudo mover a la papelera.")
            self._tick(1, os.path.basename(s))
        self.results = []
        self.undo = ("trashed", pairs)

    def _op_delete(self):
        self.total = len(self.sources)
        for s in self.sources:
            self._check()
            try:
                self._remove(s)
                info = trash_info_path(s)
                if s.startswith(TRASH_FILES + "/") and os.path.exists(info):
                    os.unlink(info)
            except OSError as e:
                self.errors.append(f"{os.path.basename(s)}: {e.strerror or e}")
            self._tick(1, os.path.basename(s))

    def _op_restore(self):
        self.total = len(self.sources)
        restored = []
        for tp in self.sources:
            orig = trash_original(tp)
            if not orig or not orig.startswith("/"):
                self.errors.append(f"No se conoce la ubicación original de “{os.path.basename(tp)}”.")
                continue
            dst = self._resolve(tp, orig)
            if not dst:
                continue
            try:
                os.makedirs(os.path.dirname(dst), exist_ok=True)
                self._move_one(tp, dst)
                os.unlink(trash_info_path(tp))
                restored.append(dst)
            except OSError as e:
                self.errors.append(f"{os.path.basename(tp)}: {e.strerror or e}")
        self.results = restored

    def _op_empty_trash(self):
        items = []
        for d in (TRASH_FILES, TRASH_INFO, os.path.join(TRASH_DIR, "expunged")):
            try:
                items += [os.path.join(d, n) for n in os.listdir(d)]
            except OSError:
                pass
        self.total = len(items)
        for p in items:
            self._check()
            try:
                self._remove(p)
            except OSError as e:
                self.errors.append(f"{os.path.basename(p)}: {e.strerror or e}")
            self._tick(1, os.path.basename(p))
        try:
            os.unlink(os.path.join(TRASH_DIR, "directorysizes"))
        except OSError:
            pass

    def _op_compress(self):
        self.total = sum(self._size(s) for s in self.sources)
        out = self.dest
        tmp = out + ".part"
        try:
            with zipfile.ZipFile(tmp, "w", zipfile.ZIP_DEFLATED, allowZip64=True) as z:
                for s in self.sources:
                    base = os.path.dirname(s)
                    if os.path.isdir(s) and not os.path.islink(s):
                        for root, dirs, files in os.walk(s):
                            self._check()
                            z.write(root, os.path.relpath(root, base))
                            for f in files:
                                self._check()
                                fp = os.path.join(root, f)
                                if os.path.islink(fp) and not os.path.exists(fp):
                                    continue
                                z.write(fp, os.path.relpath(fp, base))
                                self._tick(os.path.getsize(fp) + 1, f)
                    else:
                        z.write(s, os.path.basename(s))
                        self._tick(os.path.getsize(s) + 1, os.path.basename(s))
            os.replace(tmp, out)
            self.results = [out]
            self.undo = ("created", [out])
        except BaseException:
            try:
                os.unlink(tmp)
            except OSError:
                pass
            raise

    def _op_extract(self):
        self.total = len(self.sources)
        for arc in self.sources:
            self._check()
            d = os.path.dirname(arc)
            stem = split_ext(os.path.basename(arc))[0]
            self.cur = os.path.basename(arc)
            try:
                if shutil_can_unpack(arc):
                    tmpd = tempfile.mkdtemp(prefix=".extrayendo-", dir=d)
                    try:
                        shutil.unpack_archive(arc, tmpd)
                        entries = os.listdir(tmpd)
                        if len(entries) == 1:
                            dst = unique_path(d, entries[0])
                            os.rename(os.path.join(tmpd, entries[0]), dst)
                        else:
                            dst = unique_path(d, stem)
                            os.rename(tmpd, dst)
                            tmpd = None
                        self.results.append(dst)
                    finally:
                        if tmpd and os.path.isdir(tmpd):
                            shutil.rmtree(tmpd, ignore_errors=True)
                elif shutil.which("ark"):
                    subprocess.run(["ark", "--batch", "--autosubfolder", "--destination", d, arc], capture_output=True)
                elif shutil.which("7z"):
                    dst = unique_path(d, stem)
                    subprocess.run(["7z", "x", f"-o{dst}", arc], capture_output=True)
                    self.results.append(dst)
                else:
                    self.errors.append(f"No hay ninguna herramienta para extraer “{os.path.basename(arc)}”. Instala ark o p7zip.")
            except Exception as e:
                self.errors.append(f"{os.path.basename(arc)}: {e}")
            self._tick(1)
        self.undo = ("created", list(self.results))


class ConflictDialog(QDialog):
    def __init__(self, src, dst, parent=None):
        super().__init__(parent)
        self.setWindowTitle("Ya existe un elemento con ese nombre")
        self.res = ("cancel", False)
        v = QVBoxLayout(self)
        v.setContentsMargins(22, 20, 22, 16)
        v.setSpacing(12)
        top = QHBoxLayout()
        ic = QLabel()
        ic.setPixmap(S.icons.for_path(dst).pixmap(QSize(56, 56), self.devicePixelRatioF()))
        top.addWidget(ic, 0, Qt.AlignmentFlag.AlignTop)
        name = os.path.basename(dst)
        newer = ""
        try:
            a, b = os.lstat(src).st_mtime, os.lstat(dst).st_mtime
            newer = " El elemento que mueves es más reciente." if a > b else (" El elemento que mueves es más antiguo." if a < b else "")
        except OSError:
            pass
        lbl = QLabel(f"<b>Ya existe un elemento llamado “{name}” en “{display_name(os.path.dirname(dst))}”.</b>"
                     f"<br><br>¿Quieres reemplazarlo por el que estás copiando o moviendo?{newer}")
        lbl.setWordWrap(True)
        lbl.setMinimumWidth(360)
        top.addWidget(lbl, 1)
        v.addLayout(top)
        self.all = QCheckBox("Aplicar a todos")
        v.addWidget(self.all)
        bb = QHBoxLayout()
        for text, key in (("Detener", "cancel"), ("Omitir", "skip")):
            b = QPushButton(text)
            b.clicked.connect(partial(self._set, key))
            bb.addWidget(b)
        bb.addStretch()
        for text, key, default in (("Mantener ambos", "keep", False), ("Reemplazar", "replace", True)):
            b = QPushButton(text)
            b.setDefault(default)
            b.clicked.connect(partial(self._set, key))
            bb.addWidget(b)
        v.addLayout(bb)

    def _set(self, key):
        self.res = (key, self.all.isChecked())
        self.accept()


class Ops(QObject):
    changed = pyqtSignal()

    def __init__(self):
        super().__init__()
        self.jobs = []
        self.undo_stack = []

    def start(self, job, win=None, on_done=None, record_undo=True):
        if S.admin_job(job, win, on_done):
            return job
        job.win = win
        job.on_done = on_done
        job.record_undo = record_undo
        job.conflict.connect(partial(self._conflict, job), Qt.ConnectionType.BlockingQueuedConnection)
        job.finished.connect(partial(self._finished, job))
        self.jobs.append(job)
        job.start()
        self.changed.emit()
        return job

    def _conflict(self, job, src, dst):
        dlg = ConflictDialog(src, dst, job.win)
        dlg.exec()
        job.answer = dlg.res

    def _finished(self, job):
        if job in self.jobs:
            self.jobs.remove(job)
        if job.record_undo and job.undo and job.undo[1]:
            self.push_undo(job.undo)
        if job.errors:
            box = QMessageBox(job.win)
            box.setIcon(QMessageBox.Icon.Warning)
            box.setWindowTitle("No se pudo completar la operación")
            box.setText("Algunos elementos no se pudieron procesar.")
            box.setDetailedText("\n".join(job.errors[:200]))
            box.setInformativeText("\n".join(job.errors[:6]))
            box.exec()
        if job.on_done:
            try:
                job.on_done(job.results)
            except RuntimeError:
                pass
        self.changed.emit()
        S.refresh_trash_state()
        job.deleteLater()

    def push_undo(self, entry):
        self.undo_stack.append(entry)
        del self.undo_stack[:-60]

    def undo(self, win):
        if not self.undo_stack:
            return
        kind, data = self.undo_stack.pop()
        if kind == "created":
            self.start(FileJob("trash", [p for p in data if os.path.lexists(p)]), win, record_undo=False)
        elif kind == "moved":
            self.start(FileJob("move_pairs", pairs=[(d, s) for s, d in data if os.path.lexists(d)]), win,
                       on_done=lambda res: win.active.select_paths_later(res), record_undo=False)
        elif kind == "trashed":
            pairs = [(tp, orig) for orig, tp in data if tp and os.path.lexists(tp)]
            if pairs:
                self.start(FileJob("untrash", pairs=pairs), win,
                           on_done=lambda res: win.active.select_paths_later(res), record_undo=False)
        elif kind == "renamed":
            old, new = data
            if os.path.lexists(new) and not os.path.lexists(old):
                try:
                    os.rename(new, old)
                    win.active.select_paths_later([old])
                except OSError as e:
                    QMessageBox.warning(win, "Deshacer", str(e))

    def drop(self, mime, action, target, win, decided=False):
        srcs = [os.path.normpath(u.toLocalFile()) for u in mime.urls() if u.isLocalFile() and u.toLocalFile()]
        if not srcs or not target or not os.path.isdir(target):
            return False
        target = os.path.normpath(target)
        if target == TRASH_FILES:
            self.start(FileJob("trash", [s for s in srcs if not s.startswith(TRASH_FILES + "/")]), win)
            return True
        if action == Qt.DropAction.LinkAction:
            made = []
            for s in srcs:
                try:
                    d = unique_path(target, os.path.basename(s))
                    os.symlink(s, d)
                    made.append(d)
                except OSError:
                    pass
            if made:
                self.push_undo(("created", made))
            return True
        mods = QGuiApplication.keyboardModifiers()
        op = "copy" if action == Qt.DropAction.CopyAction else "move"
        if op == "move" and not decided and not (mods & Qt.KeyboardModifier.ShiftModifier):
            try:
                tdev = os.stat(target).st_dev
                if any(os.lstat(s).st_dev != tdev for s in srcs):
                    op = "copy"
            except OSError:
                pass
        srcs = [s for s in srcs if s != target and (op == "copy" or os.path.dirname(s) != target)]
        if not srcs:
            return False
        self.start(FileJob(op, srcs, dest=target), win, on_done=partial(S.select_in_windows, target))
        return True



# ════════════════════════════════════════════════════════════════════ red (kio-fuse)
KIOFUSE_RE = re.compile(r"^/run/user/\d+/kio-fuse-[^/]+/([^/]+)/?(.*)$")
GVFS_PREFIX = f"/run/user/{os.getuid()}/gvfs/"


MOUNTS = {}   # carpeta local de kio-fuse -> dirección que se montó (lo que devolvió mountUrl)


def _mount_of(path):
    for lp in sorted(MOUNTS, key=len, reverse=True):
        if path == lp or path.startswith(lp.rstrip("/") + "/"):
            return lp
    return None


def remote_url(path):
    """Dirección remota (smb://…, admin:/…) de una carpeta montada por kio-fuse, o None."""
    path = path or ""
    lp = _mount_of(path)
    if lp:
        rest = path[len(lp):].strip("/")
        base = MOUNTS[lp].rstrip("/")
        if base.endswith(":"):
            base += "/"
            return base + rest
        return base + ("/" + rest if rest else "")
    m = KIOFUSE_RE.match(path)
    if not m:
        return None
    scheme, rest = m.group(1), m.group(2)
    return f"{scheme}:/{rest}" if scheme in ("mtp", "admin") else f"{scheme}://{rest}"


def is_remote(path):
    return bool(path) and (KIOFUSE_RE.match(path) is not None or path.startswith(GVFS_PREFIX))


def is_url(text):
    return bool(re.match(r"^[a-z][a-z0-9+.-]*:/", text.strip())) and not text.strip().startswith("file:")


def kio_worker_exists(scheme):
    for base in ("/usr/lib64/qt6/plugins/kf6/kio", "/usr/lib/qt6/plugins/kf6/kio",
                 "/usr/lib/x86_64-linux-gnu/qt6/plugins/kf6/kio"):
        if os.path.exists(os.path.join(base, f"kio_{scheme}.so")) or os.path.exists(os.path.join(base, f"{scheme}.so")):
            return True
    return False


def kioclient_bin():
    for b in ("kioclient", "kioclient6"):
        x = shutil.which(b)
        if x:
            return x
    return None


def admin_available():
    if os.environ.get("TAHOE_FAKE_KIO_ADMIN"):
        return bool(kioclient_bin())
    return kio_worker_exists("admin") and bool(kioclient_bin())


def admin_url(path):
    """admin:/ruta (kio-admin) codificada para pasársela a kioclient."""
    u = QUrl()
    u.setScheme(os.environ.get("TAHOE_FAKE_KIO_ADMIN_SCHEME", "admin"))
    u.setPath(os.path.normpath(path))
    return u.toString(QUrl.ComponentFormattingOption.FullyEncoded)


def file_url(path):
    return QUrl.fromLocalFile(os.path.normpath(path)).toString(QUrl.ComponentFormattingOption.FullyEncoded)


class Network(QObject):
    """Monta direcciones de KIO (smb, sftp, ftp, webdav, mtp…) con kio-fuse, como Dolphin."""

    def __init__(self):
        super().__init__()
        self._watchers = set()

    @staticmethod
    def available():
        return HAVE_DBUS and (shutil.which("kio-fuse") is not None or os.path.exists("/usr/libexec/kio-fuse")
                              or os.path.exists("/usr/share/dbus-1/services/org.kde.KIOFuse.service"))

    def mount(self, url, callback):
        if not HAVE_DBUS:
            callback(None, "Qt sin soporte de D-Bus.")
            return
        from PyQt6.QtDBus import QDBusPendingCallWatcher
        bus = QDBusConnection.sessionBus()
        iface = QDBusInterface("org.kde.KIOFuse", "/org/kde/KIOFuse", "org.kde.KIOFuse.VFS", bus)
        iface.setTimeout(120000)   # puede pedir contraseña
        call = iface.asyncCall("mountUrl", url.strip())
        w = QDBusPendingCallWatcher(call, self)
        self._watchers.add(w)

        def done(watcher):
            from PyQt6.QtDBus import QDBusReply
            self._watchers.discard(watcher)
            rep = QDBusReply(watcher)
            if not rep.isValid():
                e = rep.error()
                err = e.message() or e.name()
                if "ServiceUnknown" in (e.name() or ""):
                    err = "No está instalado kio-fuse (sudo dnf install kio-fuse)."
                callback(None, err)
            else:
                v = rep.value()
                if v:
                    MOUNTS[os.path.normpath(v)] = url.strip()
                callback(os.path.normpath(v) if v else None, None if v else "Respuesta vacía de kio-fuse.")
            watcher.deleteLater()
        w.finished.connect(done)


# ════════════════════════════════════════════════════════════════════ actividades de Plasma
class Activities:
    """Vincular archivos y carpetas a actividades de Plasma (lo mismo que el menú «Actividades» de Dolphin)."""
    SVC = "org.kde.ActivityManager"
    AGENT = ":global"

    def _iface(self, path, name):
        if not HAVE_DBUS:
            return None
        i = QDBusInterface(self.SVC, path, name, QDBusConnection.sessionBus())
        return i if i.isValid() else None

    @staticmethod
    def _val(reply, default=None):
        try:
            if reply.type() == QDBusMessage.MessageType.ReplyMessage and reply.arguments():
                return reply.arguments()[0]
        except Exception:
            pass
        return default

    def list(self):
        a = self._iface("/ActivityManager/Activities", "org.kde.ActivityManager.Activities")
        if a is None:
            return [], None
        ids = self._val(a.call("ListActivities"), []) or []
        cur = self._val(a.call("CurrentActivity"), None)
        return [(i, self._val(a.call("ActivityName", i), i) or i) for i in ids], cur

    def _link(self):
        return self._iface("/ActivityManager/Resources/Linking", "org.kde.ActivityManager.ResourcesLinking")

    def linked(self, path, aid):
        li = self._link()
        return bool(li and self._val(li.call("IsResourceLinkedToActivity", self.AGENT, path, aid), False))

    def set(self, paths, aid, on):
        li = self._link()
        if li is None:
            return False
        for p in paths:
            li.call("LinkResourceToActivity" if on else "UnlinkResourceFromActivity", self.AGENT, p, aid)
        return True


# ════════════════════════════════════════════════════════════════════ estado de Git (como el plugin de Dolphin)
class GitStatus(QObject):
    updated = pyqtSignal()
    PRIO = {"conflict": 4, "modified": 3, "added": 2, "untracked": 1}
    COLORS = {"conflict": "#ff453a", "modified": "#ff9f0a", "added": "#30d158", "untracked": "#8e8e93"}
    NAMES = {"conflict": "En conflicto", "modified": "Modificado", "added": "Añadido al índice", "untracked": "Sin seguimiento"}
    TTL = 8.0

    def __init__(self):
        super().__init__()
        self.git = shutil.which("git")
        self.roots = {}
        self.data = {}
        self.stamp = {}
        self.procs = {}

    def enabled(self):
        return bool(self.git) and bool(S.cfg["git_status"])

    def root_of(self, d):
        if not d or is_remote(d):
            return None
        r = self.roots.get(d)
        if r is None:
            r = ""
            x = d
            for _ in range(64):
                if os.path.exists(os.path.join(x, ".git")):
                    r = x
                    break
                nx = os.path.dirname(x)
                if nx == x:
                    break
                x = nx
            if len(self.roots) > 20000:
                self.roots.clear()
            self.roots[d] = r
        return r or None

    def state(self, path):
        if not self.enabled() or not path:
            return None
        root = self.root_of(os.path.dirname(path))
        if not root:
            return None
        self._ensure(root)
        return self.data.get(root, {}).get(path)

    def invalidate(self, root=None):
        if root:
            self.stamp.pop(root, None)
        else:
            self.stamp.clear()
            self.roots.clear()

    def _ensure(self, root):
        if root in self.procs or time.time() - self.stamp.get(root, 0) < self.TTL:
            return
        self.stamp[root] = time.time()
        pr = QProcess(self)
        self.procs[root] = pr
        pr.finished.connect(lambda *_a, r=root, q=pr: self._done(r, q))
        pr.start(self.git, ["-C", root, "status", "--porcelain=v1", "-z", "--untracked-files=normal"])

    def _done(self, root, pr):
        self.procs.pop(root, None)
        raw = bytes(pr.readAllStandardOutput()).decode("utf-8", "replace")
        pr.deleteLater()
        out = {}
        items = raw.split("\0")
        i = 0
        while i < len(items):
            e = items[i]
            i += 1
            if len(e) < 4:
                continue
            xy, rel = e[:2], e[3:]
            if xy[0] in "RC":
                i += 1   # ruta de origen del renombrado
            if "U" in xy or xy in ("AA", "DD"):
                st = "conflict"
            elif xy == "??":
                st = "untracked"
            elif xy[0] == "A" and xy[1] in " M":
                st = "added"
            else:
                st = "modified"
            full = os.path.normpath(os.path.join(root, rel))
            pr_ = self.PRIO[st]
            if self.PRIO.get(out.get(full), 0) < pr_:
                out[full] = st
            d = os.path.dirname(full)
            while len(d) > len(root):
                if self.PRIO.get(out.get(d), 0) < pr_:
                    out[d] = "modified" if st != "conflict" else "conflict"
                d = os.path.dirname(d)
        changed = out != self.data.get(root)
        self.data[root] = out
        if changed:
            self.updated.emit()


def draw_git_badge(p, path, cx, cy, r):
    st = S.git.state(path) if S and getattr(S, "git", None) else None
    if not st:
        return
    p.save()
    p.setRenderHint(AA)
    p.setOpacity(1.0)
    p.setPen(QPen(QColor("white"), max(1.2, r / 3.5)))
    p.setBrush(QColor(GitStatus.COLORS[st]))
    p.drawEllipse(QPointF(cx, cy), r, r)
    p.restore()


# ════════════════════════════════════════════════════════════════════ acciones de KDE (service menus)
class ServiceMenus:
    """Lee los «service menus» de KDE (los mismos que usa Dolphin)."""

    def __init__(self):
        self.entries = None

    def _dirs(self):
        out = [os.path.join(XDG_DATA, "kio", "servicemenus"), os.path.join(XDG_DATA, "kservices5", "ServiceMenus")]
        for d in (os.environ.get("XDG_DATA_DIRS") or "/usr/local/share:/usr/share").split(":"):
            if d:
                out += [os.path.join(d, "kio", "servicemenus"), os.path.join(d, "kservices5", "ServiceMenus")]
        seen, res = set(), []
        for d in out:
            if d not in seen and os.path.isdir(d):
                seen.add(d)
                res.append(d)
        return res

    def load(self):
        if self.entries is not None:
            return
        self.entries = []
        seen = set()
        lang = (os.environ.get("LC_MESSAGES") or os.environ.get("LANG") or "es").split(".")[0]
        short = lang.split("_")[0]
        for d in self._dirs():
            for fn in sorted(os.listdir(d)):
                if not fn.endswith(".desktop") or fn in seen:
                    continue
                seen.add(fn)
                secs, cur = {}, None
                try:
                    with open(os.path.join(d, fn), encoding="utf-8", errors="replace") as f:
                        for line in f:
                            line = line.strip()
                            if line.startswith("[") and line.endswith("]"):
                                cur = secs.setdefault(line[1:-1], {})
                            elif cur is not None and "=" in line and not line.startswith("#"):
                                k, v = line.split("=", 1)
                                cur.setdefault(k.strip(), v.strip())
                except OSError:
                    continue
                main = secs.get("Desktop Entry", {})
                if main.get("Hidden", "").lower() == "true" or main.get("NoDisplay", "").lower() == "true":
                    continue
                te = main.get("TryExec")
                if te and not shutil.which(te):
                    continue
                mimes = [m for m in (main.get("MimeType", "") + ";" + main.get("X-KDE-ServiceTypes", "")).split(";")
                         if "/" in m]
                if not mimes:
                    continue

                def loc(sec, key):
                    return sec.get(f"{key}[{lang}]") or sec.get(f"{key}[{short}]") or sec.get(key, "")
                submenu = loc(main, "X-KDE-Submenu")
                for a in [x for x in main.get("Actions", "").split(";") if x]:
                    sec = secs.get(f"Desktop Action {a}")
                    if not sec or not sec.get("Exec"):
                        continue
                    self.entries.append({
                        "name": loc(sec, "Name") or a, "exec": sec["Exec"], "icon": sec.get("Icon") or main.get("Icon", ""),
                        "mimes": mimes, "submenu": submenu, "path": os.path.join(d, fn),
                        "min": int(main.get("X-KDE-MinNumberOfUrls", "0") or 0),
                        "max": int(main.get("X-KDE-MaxNumberOfUrls", "0") or 0),
                        "req": int(main.get("X-KDE-RequiredNumberOfUrls", "0") or 0),
                    })

    @staticmethod
    def _matches(pattern, path, m):
        if pattern == "all/all":
            return True
        if pattern == "all/allfiles":
            return not os.path.isdir(path)
        if os.path.isdir(path):
            return pattern in ("inode/directory", "inode/*")
        if pattern.endswith("/*"):
            return m.name().startswith(pattern[:-1]) or any(a.startswith(pattern[:-1]) for a in m.allAncestors())
        return m.name() == pattern or m.inherits(pattern)

    def for_paths(self, paths):
        self.load()
        n = len(paths)
        mimes = [(p, S.icons.mime(p) if not os.path.isdir(p) else None) for p in paths]
        out = []
        for e in self.entries:
            if (e["min"] and n < e["min"]) or (e["max"] and n > e["max"]) or (e["req"] and n != e["req"]):
                continue
            if all(any(self._matches(pat, p, m) for pat in e["mimes"]) for p, m in mimes):
                out.append(e)
        return out


def kdeconnect_devices():
    if not shutil.which("kdeconnect-cli"):
        return []
    try:
        r = subprocess.run(["kdeconnect-cli", "-a", "--id-name-only"], capture_output=True, text=True, timeout=2)
    except Exception:
        return []
    out = []
    for line in r.stdout.splitlines():
        parts = line.strip().split(" ", 1)
        if len(parts) == 2:
            out.append((parts[0], parts[1]))
    return out


class ConnectDialog(QDialog):
    """«Conectar al servidor» (como Cmd+K en Finder), con kio-fuse."""
    EXAMPLES = ["smb://servidor/carpeta", "sftp://usuario@servidor/ruta", "ftp://servidor",
                "webdavs://servidor/remote.php/dav/files/usuario", "mtp:/"]

    def __init__(self, win, url=""):
        super().__init__(win)
        self.win = win
        self.setWindowTitle("Conectar al servidor")
        self.setMinimumWidth(480)
        v = QVBoxLayout(self)
        v.setContentsMargins(20, 18, 20, 14)
        v.addWidget(QLabel("Dirección del servidor:"))
        self.edit = QLineEdit(url)
        self.edit.setPlaceholderText("smb://servidor/carpeta")
        v.addWidget(self.edit)
        hint = QLabel("Ejemplos: " + " · ".join(self.EXAMPLES))
        hint.setWordWrap(True)
        hint.setObjectName("Secondary")
        v.addWidget(hint)
        recent = S.cfg.get("servers") or []
        if recent:
            lab = QLabel("Servidores guardados")
            lab.setObjectName("Section")
            v.addWidget(lab)
            self.list = QListWidget()
            self.list.setMaximumHeight(120)
            for sv in recent:
                self.list.addItem(sv["url"])
            self.list.itemClicked.connect(lambda it: self.edit.setText(it.text()))
            self.list.itemDoubleClicked.connect(lambda it: (self.edit.setText(it.text()), self._go()))
            v.addWidget(self.list)
        self.save = QCheckBox("Añadir a la barra lateral")
        self.save.setChecked(True)
        v.addWidget(self.save)
        self.status = QLabel()
        self.status.setObjectName("Secondary")
        v.addWidget(self.status)
        bb = QDialogButtonBox(QDialogButtonBox.StandardButton.Cancel | QDialogButtonBox.StandardButton.Ok)
        bb.button(QDialogButtonBox.StandardButton.Ok).setText("Conectar")
        bb.button(QDialogButtonBox.StandardButton.Cancel).setText("Cancelar")
        bb.accepted.connect(self._go)
        bb.rejected.connect(self.reject)
        v.addWidget(bb)
        self.bb = bb

    def _go(self):
        url = self.edit.text().strip()
        if not url:
            return
        if "://" not in url and not url.startswith("mtp:"):
            url = "smb://" + url.lstrip("/")
        self.status.setText("Conectando…")
        self.bb.setEnabled(False)
        save = self.save.isChecked()

        def done(path, err):
            try:
                self.bb.setEnabled(True)
            except RuntimeError:
                return
            if err or not path:
                self.status.setText("")
                QMessageBox.warning(self, "No se pudo conectar", err or "Error desconocido")
                return
            if save:
                S.add_server(url)
            self.accept()
            self.win.active.navigate(path)
        S.net.mount(url, done)


# ════════════════════════════════════════════════════════════════════ terminal integrada (F4)
class TerminalPanel(QWidget):
    """Panel de terminal bajo las carpetas, como el de Dolphin: sigue la carpeta
    actual y, si haces cd en la terminal, Archivos también cambia de carpeta."""

    def __init__(self, win):
        super().__init__()
        self.win = win
        self.view = None
        self.synced = None
        self.setObjectName("TermPanel")
        self.setAttribute(Qt.WidgetAttribute.WA_StyledBackground)
        self.lay = QVBoxLayout(self)
        self.lay.setContentsMargins(0, 0, 0, 0)
        self.timer = QTimer(self, interval=700, timeout=self._follow_shell)
        self.hide()

    def _theme(self):
        import terminal_core as tc
        tc.S.cfg = {"font_size": 10.5, "scrollback": 5000, "font_family": ""}
        tc.S.theme = tc.Theme(S.theme.dark, None)
        return tc

    def ensure(self):
        if self.view is not None:
            return
        tc = self._theme()
        cwd = self.win.active.path if self.win.active and self.win.active.mode == "dir" else HOME
        self.view = tc.TermView(self.win, cwd)
        self.view.closed.connect(self._closed)
        self.lay.addWidget(self.view)
        self.synced = cwd

    def _closed(self):
        if self.view is not None:
            self.view.setParent(None)
            self.view.deleteLater()
            self.view = None
        self.hide()
        self.timer.stop()
        self.win.A["term_panel"].setChecked(False)

    def toggle(self):
        if self.isVisible():
            self.hide()
            self.timer.stop()
            self.win.active.focus_view()
        else:
            self.ensure()
            self._theme()
            self.show()
            self.timer.start()
            self.sync_to(self.win.active.path)
            self.view.setFocus()
        self.win.A["term_panel"].setChecked(self.isVisible())

    def sync_to(self, path):
        """Archivos → terminal: cd a la carpeta mostrada, si el shell está libre."""
        if not self.isVisible() or self.view is None or not path or not os.path.isdir(path):
            return
        sess = self.view.session
        if sess.busy() or os.path.normpath(sess.cwd()) == os.path.normpath(path):
            self.synced = path
            return
        self.synced = path
        sess.write(b" cd -- " + shlex.quote(path).encode() + b"\r")

    def _follow_shell(self):
        """Terminal → Archivos: si haces cd en la terminal, la carpeta cambia."""
        if self.view is None:
            return
        sess = self.view.session
        if sess.busy():
            return
        cwd = os.path.normpath(sess.cwd())
        if self.synced and cwd != os.path.normpath(self.synced) and os.path.isdir(cwd):
            self.synced = cwd
            pane = self.win.active
            if pane.path != cwd:
                pane.navigate(cwd)


# ════════════════════════════════════════════════════════════════════ estilo
MENU_FALLBACK = {
    "edit-cut": "m-cut", "edit-copy": "m-copy", "edit-paste": "m-paste", "edit-copy-path": "m-path",
    "edit-duplicate": "m-copy", "edit-rename": "m-rename", "insert-link": "m-path", "user-trash": "trash",
    "edit-delete": "trash", "trash-empty": "trash", "edit-undo": "m-undo", "archive-insert": "m-archive",
    "archive-extract": "m-extract", "application-zip": "m-archive", "ark": "m-archive", "tab-new": "m-tab",
    "window-new": "m-window", "view-split-left-right": "split", "document-open": "m-open",
    "document-open-folder": "folder", "view-preview": "eye", "list-add": "plus", "folder-new": "folder",
    "text-plain": "doc", "overflow-menu": "m-more", "tag": "tag", "document-properties": "m-props",
    "view-choose": "grid", "view-list-icons": "grid", "view-list-details": "list", "view-file-columns": "columns",
    "view-sort": "m-sort", "zoom-in": "m-zoom", "view-hidden": "m-hidden", "edit-select-all": "m-select",
    "utilities-terminal": "terminal", "dialog-scripts": "terminal", "bookmark-new": "m-bookmark",
    "kdeconnect": "m-phone", "smartphone": "m-phone", "preferences-desktop-wallpaper": "m-wallpaper",
}


def ti(*names):
    """Icono del tema del sistema (Breeze, Tahoe Glass…), el primero que exista;
    si el tema no lo tiene, un icono propio equivalente."""
    for n in names:
        if n and QIcon.hasThemeIcon(n):
            return QIcon.fromTheme(n)
    for n in names:
        if n in MENU_FALLBACK and S and S.icons:
            return S.icons.sym(MENU_FALLBACK[n], "text")
    return QIcon()


class GlassMenus(QObject):
    """Mismo efecto de vidrio que las ventanas para todos los menús: fondo translúcido
    con esquinas redondeadas + desenfoque de KWin detrás."""

    def __init__(self, app):
        super().__init__(app)
        app.installEventFilter(self)

    def eventFilter(self, obj, ev):
        t = ev.type()
        # la flecha de redimensionar la pone la ventana en el borde; al pasar de ahí a un botón o
        # a la lista la ventana ya no recibe el ratón y se quedaba pegada encima de todo
        if t == QEvent.Type.Enter and obj.isWidgetType() and not obj.isWindow():
            top = obj.window()
            if isinstance(top, MainWindow) and top.testAttribute(Qt.WidgetAttribute.WA_SetCursor):
                top.unsetCursor()
        if t == QEvent.Type.Polish and isinstance(obj, QMenu) and not obj.property("_glass"):
            obj.setProperty("_glass", True)
            obj.setAttribute(Qt.WidgetAttribute.WA_TranslucentBackground, True)
            obj.setWindowFlag(Qt.WindowType.NoDropShadowWindowHint, False)
        elif t == QEvent.Type.Show and isinstance(obj, QMenu):
            QTimer.singleShot(0, lambda m=obj: self.blur(m))
        elif t == QEvent.Type.Resize and isinstance(obj, QMenu) and obj.isVisible():
            self.blur(obj)
        return False

    @staticmethod
    def blur(m):
        try:
            if not sip.isdeleted(m) and S.kwin and S.kwin.ok and m.windowHandle() is not None:
                S.kwin.apply(m.windowHandle(), m.rect().adjusted(1, 1, -1, -1),
                             20 if m.objectName() == "IslaMenu" else 10, S.theme.is_glass)
        except RuntimeError:
            pass


class AppStyle(QProxyStyle):
    def __init__(self):
        super().__init__(QStyleFactory.create("Fusion"))

    def styleHint(self, hint, opt=None, widget=None, ret=None):
        if hint == QStyle.StyleHint.SH_ItemView_ActivateItemOnSingleClick:
            return 1 if (S and S.cfg["single_click"]) else 0
        if hint == QStyle.StyleHint.SH_ItemView_ShowDecorationSelected:
            return 0
        if hint == QStyle.StyleHint.SH_Menu_SubMenuPopupDelay:
            return 120
        return super().styleHint(hint, opt, widget, ret)

    def drawPrimitive(self, pe, opt, p, w=None):
        if pe == QStyle.PrimitiveElement.PE_FrameFocusRect:
            return
        super().drawPrimitive(pe, opt, p, w)


# ════════════════════════════════════════════════════════════════════ modelo de archivos
HEAD_FS = ["Nombre", "Tamaño", "Tipo", "Fecha de modificación"]


class FSModel(QFileSystemModel):
    def __init__(self, pane):
        super().__init__(pane)
        self.pane = pane
        self.drop_root = None
        self._requested = set()
        self.setReadOnly(False)
        self.setOption(QFileSystemModel.Option.DontUseCustomDirectoryIcons, True)
        S.cache.updated.connect(self._cache_updated)

    def headerData(self, section, orientation, role=DR.DisplayRole):
        if orientation == Qt.Orientation.Horizontal and role == DR.DisplayRole and 0 <= section < 4:
            return HEAD_FS[section]
        return super().headerData(section, orientation, role)

    def data(self, idx, role=DR.DisplayRole):
        if role == DR.DecorationRole:
            return self._icon(idx) if idx.column() == 0 else None
        if role == DR.DisplayRole:
            c = idx.column()
            if c == 1:
                return self._size_text(idx)
            if c == 2:
                return "Carpeta" if self.isDir(idx) else S.icons.mime(self.filePath(idx)).comment()
            if c == 3:
                return fmt_date(self.lastModified(idx))
        elif role == DR.ForegroundRole:
            if idx.column() > 0:
                return QBrush(S.theme.secondary)
        elif role == DR.TextAlignmentRole:
            if idx.column() == 1:
                return Qt.AlignmentFlag.AlignRight | Qt.AlignmentFlag.AlignVCenter
        elif role == DR.EditRole:
            return self.fileName(idx)
        return super().data(idx, role)

    def _remember(self, path):
        if len(self._requested) > 30000:
            self._requested.clear()
        self._requested.add(path)

    def _icon(self, idx):
        path = self.filePath(idx)
        if self.isDir(idx):
            return S.icons.folder_for(path)
        m = S.icons.mime(path)
        if S.cfg["thumbnails"] and thumbable(m.name()) and not is_remote(path):
            self._remember(path)
            t = S.cache.get("thumb", path, self.lastModified(idx).toSecsSinceEpoch(), partial(make_thumb, path, m.name()))
            if isinstance(t, QIcon):
                return t
        return S.icons.mime_icon(m)

    def _size_text(self, idx):
        if self.isDir(idx):
            path = self.filePath(idx)
            if is_remote(path):
                return "--"
            self._remember(path)
            n = S.cache.get("count", path, (self.lastModified(idx).toSecsSinceEpoch(), S.cfg["show_hidden"]),
                            partial(count_entries, path, S.cfg["show_hidden"]))
            if n is None:
                return "…"
            if n is False:
                return "--"
            return "1 elemento" if n == 1 else f"{n} elementos"
        return human_size(self.size(idx))

    def _cache_updated(self, key):
        if key in self._requested:
            idx = self.index(key)
            if idx.isValid():
                self.dataChanged.emit(idx, idx.siblingAtColumn(1))

    def supportedDropActions(self):
        return Qt.DropAction.CopyAction | Qt.DropAction.MoveAction | Qt.DropAction.LinkAction

    def canDropMimeData(self, data, action, row, column, parent):
        return data.hasUrls()

    def dropMimeData(self, data, action, row, column, parent):
        target = self.filePath(parent) if parent.isValid() else self.drop_root
        if parent.isValid() and not self.isDir(parent):
            target = os.path.dirname(target)
        return S.ops.drop(data, action, target, self.pane.win)


class ResultsModel(QStandardItemModel):
    HEAD = ["Nombre", "Carpeta", "Fecha de modificación", "Tamaño"]

    def __init__(self, pane):
        super().__init__(0, 4, pane)
        self.setHorizontalHeaderLabels(self.HEAD)
        self.setSortRole(SORT_ROLE)

    def reset_rows(self):
        self.removeRows(0, self.rowCount())

    def add_paths(self, paths):
        sec = QBrush(S.theme.secondary)
        for p in paths:
            try:
                st = os.lstat(p)
            except OSError:
                continue
            isdir = stat.S_ISDIR(st.st_mode) or (stat.S_ISLNK(st.st_mode) and os.path.isdir(p))
            name = os.path.basename(p) or p
            it0 = QStandardItem(S.icons.for_path(p, isdir), name)
            it0.setData(p, PATH_ROLE)
            it0.setData(norm(name), SORT_ROLE)
            it0.setToolTip(tilde(p))
            parent = os.path.dirname(p)
            it1 = QStandardItem(tilde(parent))
            it1.setData(parent.lower(), SORT_ROLE)
            it2 = QStandardItem(fmt_ts(st.st_mtime))
            it2.setData(st.st_mtime, SORT_ROLE)
            it3 = QStandardItem("--" if isdir else human_size(st.st_size))
            it3.setData(-1 if isdir else st.st_size, SORT_ROLE)
            for it in (it0, it1, it2, it3):
                it.setEditable(False)
            for it in (it1, it2, it3):
                it.setForeground(sec)
            self.appendRow([it0, it1, it2, it3])

    def path(self, idx):
        it = self.item(idx.row(), 0)
        return it.data(PATH_ROLE) if it else None

    def mimeTypes(self):
        return ["text/uri-list"]

    def mimeData(self, idxs):
        seen, urls = set(), []
        for i in idxs:
            p = self.path(i)
            if p and p not in seen:
                seen.add(p)
                urls.append(QUrl.fromLocalFile(p))
        md = QMimeData()
        md.setUrls(urls)
        return md

    def flags(self, idx):
        return super().flags(idx) | Qt.ItemFlag.ItemIsDragEnabled

    def supportedDragActions(self):
        return Qt.DropAction.CopyAction | Qt.DropAction.MoveAction | Qt.DropAction.LinkAction


# ════════════════════════════════════════════════════════════════════ búsqueda
def recent_files(limit=300):
    path = os.path.join(XDG_DATA, "recently-used.xbel")
    items = {}
    try:
        root = ET.parse(path).getroot()
    except (OSError, ET.ParseError):
        return []
    for bm in root.iter("bookmark"):
        href = bm.get("href", "")
        if not href.startswith("file://"):
            continue
        p = urllib.parse.unquote(urllib.parse.urlparse(href).path)
        when = bm.get("visited") or bm.get("modified") or ""
        if p and os.path.exists(p) and (p not in items or items[p] < when):
            items[p] = when
    return [p for p, _ in sorted(items.items(), key=lambda kv: kv[1], reverse=True)[:limit]]


def baloo_search(query, root, limit=2000):
    """Búsqueda por contenido con Baloo (el indexador de KDE que usa Dolphin)."""
    exe = shutil.which("baloosearch6") or shutil.which("baloosearch")
    if not exe or is_remote(root):
        return []
    try:
        r = subprocess.run([exe, "-l", str(limit), "-d", root, query], capture_output=True, text=True, timeout=10)
    except Exception:
        return []
    out = []
    for line in r.stdout.splitlines():
        line = line.strip()
        if line.startswith("/") and os.path.lexists(line):
            out.append(line)
    return out


class SearchJob(QThread):
    found = pyqtSignal(list)
    SKIP_ROOT = {"/proc", "/sys", "/dev", "/run", "/snap"}

    def __init__(self, spec, hidden):
        super().__init__()
        self.spec = spec
        self.hidden = hidden
        self.stop = False
        self.count = 0

    def run(self):
        buf = []
        last = time.monotonic()

        def flush(force=False):
            nonlocal buf, last
            if buf and (force or len(buf) >= 150 or time.monotonic() - last > 0.2):
                self.found.emit(buf)
                buf = []
                last = time.monotonic()

        t = self.spec["type"]
        if t == "recents":
            self.found.emit(recent_files())
            return
        if t == "search":
            words = norm(self.spec["query"]).split()
            root = self.spec["root"]

            def match(d, n):
                nn = norm(n)
                return all(w in nn for w in words)
        else:
            tag = self.spec["tag"]
            root = HOME

            def match(d, n):
                try:
                    raw = os.getxattr(os.path.join(d, n), Tags.XATTR, follow_symlinks=False).decode("utf-8", "ignore")
                except OSError:
                    return False
                return any(Tags.match(x.strip(), tag) for x in raw.split(","))
        seen = set()
        if t == "search":
            for p_ in baloo_search(self.spec["query"], root):
                if self.stop:
                    return
                if p_ not in seen and (self.hidden or "/." not in p_):
                    seen.add(p_)
                    buf.append(p_)
                    self.count += 1
            flush(True)
        for d, dirs, files in os.walk(root):
            if self.stop:
                return
            if not self.hidden:
                dirs[:] = [x for x in dirs if not x.startswith(".")]
                files = [x for x in files if not x.startswith(".")]
            if d == "/":
                dirs[:] = [x for x in dirs if "/" + x not in self.SKIP_ROOT]
            for n in dirs + files:
                if match(d, n):
                    full = os.path.join(d, n)
                    if full not in seen:
                        buf.append(full)
                        self.count += 1
            flush()
            if self.count >= 10000:
                break
        flush(True)


# ════════════════════════════════════════════════════════════════════ delegados
_WRAP = {}


def wrap2(text, font, fm, width):
    key = (text, width, font.key())
    r = _WRAP.get(key)
    if r is not None:
        return r
    tw = fm.horizontalAdvance(text)
    if tw <= width or (" " not in text and tw <= width * 1.18):
        r = [text]
    else:
        lay = QTextLayout(text, font)
        opt = QTextOption()
        opt.setWrapMode(QTextOption.WrapMode.WrapAtWordBoundaryOrAnywhere)
        lay.setTextOption(opt)
        lay.beginLayout()
        line = lay.createLine()
        line.setLineWidth(width)
        n = max(1, line.textLength())
        lay.endLayout()
        first, rest = text[:n].rstrip(), text[n:]
        r = [first, fm.elidedText(rest, Qt.TextElideMode.ElideMiddle, width)] if rest else [first]
    if len(_WRAP) > 5000:
        _WRAP.clear()
    _WRAP[key] = r
    return r


class RenameEdit(QPlainTextEdit):
    """Renombrar en la vista de iconos: el nombre entero, en varias líneas, como en Finder."""

    def __init__(self, parent):
        super().__init__(parent)
        self.setObjectName("RenameEdit")
        self.setWordWrapMode(QTextOption.WrapMode.WrapAtWordBoundaryOrAnywhere)
        self.setHorizontalScrollBarPolicy(Qt.ScrollBarPolicy.ScrollBarAlwaysOff)
        self.setVerticalScrollBarPolicy(Qt.ScrollBarPolicy.ScrollBarAlwaysOff)
        self.setTabChangesFocus(True)
        self.document().setDocumentMargin(3)
        op = self.document().defaultTextOption()
        op.setAlignment(Qt.AlignmentFlag.AlignHCenter)
        self.document().setDefaultTextOption(op)
        self.cell = QRect()
        self.textChanged.connect(self.grow)

    # los mismos nombres que usa un campo de una línea
    def text(self):
        return self.toPlainText().replace("\r", "").replace("\n", " ")

    def setText(self, t):
        self.setPlainText(t)

    def setSelection(self, start, n):
        t = self.toPlainText()
        pos = lambda i: len(t[:i].encode("utf-16-le")) // 2     # Qt cuenta en UTF-16
        c = self.textCursor()
        c.setPosition(pos(start))
        c.setPosition(pos(start + n), c.MoveMode.KeepAnchor)
        self.setTextCursor(c)

    def showEvent(self, ev):
        super().showEvent(ev)
        QTimer.singleShot(0, self._later)

    def _later(self):
        if not sip.isdeleted(self):
            self.grow()

    def place(self, cell):
        self.cell = QRect(cell)
        self.grow()

    def grow(self):
        area = self.parentWidget()
        if area is None or self.cell.isNull():
            return
        w = min(max(self.cell.width() + 40, 180), max(60, area.width() - 4))
        x = max(2, min(self.cell.x() + (self.cell.width() - w) // 2, area.width() - w - 2))
        self.resize(w, max(self.height(), 24))      # primero el ancho: de él dependen las líneas
        lines = max(1, int(self.document().size().height()))
        h = lines * self.fontMetrics().lineSpacing() + 12
        fits = h <= area.height() - 4
        h = min(h, max(24, area.height() - 4))
        y = max(2, min(self.cell.y(), area.height() - h - 2))
        self.setGeometry(x, y, w, h)
        if fits:
            self.verticalScrollBar().setValue(0)
        else:
            self.ensureCursorVisible()


class RenameMixin:
    pane = None
    center = False

    def createEditor(self, parent, opt, idx):
        e = QLineEdit(parent)
        e.setObjectName("RenameEdit")
        if self.center:
            e.setAlignment(Qt.AlignmentFlag.AlignCenter)
        return e

    def setEditorData(self, editor, idx):
        name = idx.data(DR.EditRole) or idx.data(DR.DisplayRole) or ""
        editor.setText(name)
        model = idx.model()
        is_dir = hasattr(model, "isDir") and model.isDir(idx)
        n = len(name) if is_dir else len(split_ext(name)[0])

        def sel():
            try:
                editor.setSelection(0, n)
            except RuntimeError:
                pass
        QTimer.singleShot(0, sel)

    def setModelData(self, editor, model, idx):
        self.pane.commit_rename(model.filePath(idx), editor.text())


class IconDelegate(RenameMixin, QStyledItemDelegate):
    center = True

    def __init__(self, view):
        super().__init__(view)
        self.view = view
        self.pane = view.pane

    def sizeHint(self, opt, idx):
        g = self.view.gridSize()
        return QSize(g.width() - 4, g.height() - 4)

    editing = None       # archivo que se está renombrando: su etiqueta no se pinta debajo

    def createEditor(self, parent, opt, idx):
        self.editing = QPersistentModelIndex(idx)
        return RenameEdit(parent)

    def destroyEditor(self, editor, idx):
        self.editing = None
        super().destroyEditor(editor, idx)
        self.view.viewport().update()

    def eventFilter(self, editor, ev):
        # en un campo de varias líneas Qt deja Intro para saltar de línea: aquí confirma el nombre
        if ev.type() == QEvent.Type.KeyPress and ev.key() in (Qt.Key.Key_Return, Qt.Key.Key_Enter):
            self.commitData.emit(editor)
            self.closeEditor.emit(editor, QStyledItemDelegate.EndEditHint.NoHint)
            return True
        return super().eventFilter(editor, ev)

    def updateEditorGeometry(self, editor, opt, idx):
        r = opt.rect
        s = self.view.iconSize().width()
        editor.place(QRect(r.x() + 2, r.y() + 5 + s + 4, r.width() - 4, r.height()))

    def paint(self, p, opt, idx):
        v = self.view
        th = S.theme
        p.save()
        p.setRenderHint(AA)
        p.setRenderHint(QPainter.RenderHint.SmoothPixmapTransform)
        r = opt.rect
        s = v.iconSize().width()
        sel = bool(opt.state & SEL)
        focus = v.hasFocus()
        m = idx.model()
        path = m.filePath(idx)
        name = m.fileName(idx)
        if path in S.cut_paths or name.startswith("."):
            p.setOpacity(0.5)
        ir = QRect(r.x() + (r.width() - s) // 2, r.y() + 5, s, s)
        di = v.drop_index() if hasattr(v, "drop_index") else None
        if di is not None and di == idx:
            p.setPen(QPen(th.accent, 2))
            p.setBrush(QColor(th.accent.red(), th.accent.green(), th.accent.blue(), 45))
            p.drawRoundedRect(QRectF(ir).adjusted(-6, -6, 6, 6), 10, 10)
        if sel:
            p.setPen(Qt.PenStyle.NoPen)
            p.setBrush(th.icon_sel)
            p.drawRoundedRect(QRectF(ir).adjusted(-5, -5, 5, 5), 9, 9)
        icon = idx.data(DR.DecorationRole)
        if isinstance(icon, QIcon):
            pm = icon.pixmap(QSize(s, s), v.devicePixelRatioF())
            ps = pm.deviceIndependentSize()
            p.drawPixmap(QPointF(ir.x() + (s - ps.width()) / 2, ir.bottom() + 1 - ps.height()), pm)
        if m.fileInfo(idx).isSymLink():
            b = max(12, s // 4)
            br = QRectF(ir.x() + 1, ir.bottom() - b + 1, b, b)
            p.setPen(QPen(QColor(0, 0, 0, 60), 1))
            p.setBrush(QColor("white"))
            p.drawRoundedRect(br, 3, 3)
            p.setPen(QPen(QColor(40, 40, 40), max(1.2, b / 9)))
            pa = QPainterPath()
            pa.moveTo(br.left() + b * .28, br.bottom() - b * .25)
            pa.quadTo(br.left() + b * .3, br.top() + b * .35, br.right() - b * .3, br.top() + b * .32)
            p.setBrush(Qt.BrushStyle.NoBrush)
            p.drawPath(pa)
            p.drawLine(QPointF(br.right() - b * .3, br.top() + b * .32), QPointF(br.right() - b * .45, br.top() + b * .2))
            p.drawLine(QPointF(br.right() - b * .3, br.top() + b * .32), QPointF(br.right() - b * .45, br.top() + b * .45))
        draw_git_badge(p, path, ir.right() - max(5, s / 10), ir.bottom() - max(5, s / 10), max(4.5, s / 11))
        font = v.font()
        fm = QFontMetrics(font)
        tags = S.tags.colors(path)
        tagw = len(tags) * 7 + 5 if tags else 0
        tw = r.width() - 10 - tagw
        renaming = self.editing is not None and self.editing == QPersistentModelIndex(idx)
        lines = [] if renaming else wrap2(name, font, fm, tw)
        y = ir.bottom() + 8
        lh = fm.height()
        for i, line in enumerate(lines):
            w = fm.horizontalAdvance(line)
            extra = tagw if i == 0 else 0
            total = w + extra
            x = r.x() + (r.width() - total) / 2
            if sel:
                p.setPen(Qt.PenStyle.NoPen)
                p.setBrush(th.accent if focus else th.sel_inactive)
                p.drawRoundedRect(QRectF(x - 5, y - 1, total + 10, lh + 2), 5, 5)
            if extra:
                for j, c in enumerate(tags):
                    p.setPen(QPen(QColor("white") if sel else th.opaque(th.content), 1))
                    p.setBrush(c)
                    p.drawEllipse(QPointF(x + 4 + j * 7, y + lh / 2), 4, 4)
            p.setPen(QColor("white") if (sel and focus) else th.text)
            p.drawText(QRectF(x + extra, y, w + 2, lh), Qt.AlignmentFlag.AlignLeft | Qt.AlignmentFlag.AlignVCenter, line)
            y += lh + 1
        p.restore()


class ListDelegate(RenameMixin, QStyledItemDelegate):
    def __init__(self, pane, view, fs=True):
        super().__init__(view)
        self.pane = pane
        self.view = view
        self.fs = fs

    def sizeHint(self, opt, idx):
        s = super().sizeHint(opt, idx)
        return QSize(s.width(), 26)

    def paint(self, p, opt, idx):
        m = idx.model()
        path = m.filePath(idx) if self.fs else m.path(idx)
        p.save()
        if path and (path in S.cut_paths or os.path.basename(path).startswith(".")):
            p.setOpacity(0.5)
        super().paint(p, opt, idx)
        if idx.column() == 0 and path and self.fs:
            draw_git_badge(p, path, opt.rect.x() + 19, opt.rect.center().y() + 6, 3.8)
        if idx.column() == 0 and path:
            tags = S.tags.colors(path)
            if tags:
                p.setRenderHint(AA)
                fm = opt.fontMetrics
                x = opt.rect.x() + 30 + fm.horizontalAdvance(idx.data(DR.DisplayRole) or "")
                x = min(x, opt.rect.right() - len(tags) * 7 - 6)
                cy = opt.rect.center().y() + .5
                for j, c in enumerate(tags):
                    p.setPen(QPen(S.theme.opaque(S.theme.content), 1))
                    p.setBrush(c)
                    p.drawEllipse(QPointF(x + j * 7, cy), 4, 4)
        p.restore()


class ColumnDelegate(RenameMixin, QStyledItemDelegate):
    def __init__(self, pane):
        super().__init__(pane)
        self.pane = pane

    def sizeHint(self, opt, idx):
        return QSize(180, 26)

    def paint(self, p, opt, idx):
        th = S.theme
        m = idx.model()
        path = m.filePath(idx)
        is_dir = m.isDir(idx)
        w = opt.widget
        p.save()
        p.setRenderHint(AA)
        r = QRectF(opt.rect).adjusted(6, 1, -6, -1)
        sel = bool(opt.state & SEL)
        focus = bool(w and w.hasFocus())
        cur = self.pane.path or ""
        trail = (not sel) and is_dir and (cur == path or cur.startswith(path.rstrip("/") + "/"))
        di = w.drop_index() if (w is not None and hasattr(w, "drop_index")) else None
        if di is not None and di == idx:
            p.setPen(QPen(th.accent, 2))
            p.setBrush(QColor(th.accent.red(), th.accent.green(), th.accent.blue(), 45))
            p.drawRoundedRect(r, 6, 6)
            p.setPen(Qt.PenStyle.NoPen)
        if sel or trail:
            p.setPen(Qt.PenStyle.NoPen)
            p.setBrush(th.accent if (sel and focus) else th.sel_inactive)
            p.drawRoundedRect(r, 6, 6)
        if path in S.cut_paths or m.fileName(idx).startswith("."):
            p.setOpacity(0.5)
        icon = idx.data(DR.DecorationRole)
        dpr = w.devicePixelRatioF() if w else 1.0
        if isinstance(icon, QIcon):
            pm = icon.pixmap(QSize(18, 18), dpr)
            ps = pm.deviceIndependentSize()
            p.drawPixmap(QPointF(r.x() + 6 + (18 - ps.width()) / 2, r.center().y() - ps.height() / 2), pm)
        draw_git_badge(p, path, r.x() + 22, r.center().y() + 6, 3.8)
        white = sel and focus
        right = r.right() - 6
        if is_dir:
            ch = S.icons.sym("chevron-right", "secondary").pixmap(QSize(11, 11), dpr)
            if white:
                ch = QIcon(SvgIconEngine(lambda: sym_svg("chevron-right", "#ffffff"))).pixmap(QSize(11, 11), dpr)
            p.drawPixmap(QPointF(right - 10, r.center().y() - 5.5), ch)
            right -= 16
        tags = S.tags.colors(path)
        for j, c in enumerate(reversed(tags)):
            p.setPen(QPen(th.opaque(th.content), 1))
            p.setBrush(c)
            p.drawEllipse(QPointF(right - 4 - j * 7, r.center().y()), 4, 4)
        if tags:
            right -= len(tags) * 7 + 6
        p.setPen(QColor("white") if white else th.text)
        tx = r.x() + 30
        txt = opt.fontMetrics.elidedText(m.fileName(idx), Qt.TextElideMode.ElideMiddle, int(right - tx))
        p.drawText(QRectF(tx, r.y(), right - tx, r.height()), Qt.AlignmentFlag.AlignVCenter | Qt.AlignmentFlag.AlignLeft, txt)
        p.restore()


# ════════════════════════════════════════════════════════════════════ vistas
def _setup_dnd(v):
    v.setDragEnabled(True)
    v.setAcceptDrops(True)
    v.viewport().setAcceptDrops(True)
    v.setDropIndicatorShown(False)
    v.setDragDropMode(QAbstractItemView.DragDropMode.DragDrop)
    v.setDefaultDropAction(Qt.DropAction.MoveAction)
    v.setEditTriggers(QAbstractItemView.EditTrigger.EditKeyPressed | QAbstractItemView.EditTrigger.SelectedClicked)


DRAG_SOURCES = set()   # rutas que se están arrastrando desde esta app


def drag_pixmap(paths, dpr):
    """Icono del primer elemento con un contador, como en Finder."""
    size = 64
    ic = S.icons.for_path(paths[0], os.path.isdir(paths[0]), True)
    base = ic.pixmap(QSize(size, size), dpr)
    w = int(size * dpr) + int(22 * dpr)
    pm = QPixmap(w, w)
    pm.setDevicePixelRatio(dpr)
    pm.fill(Qt.GlobalColor.transparent)
    p = QPainter(pm)
    p.setRenderHint(AA)
    p.setOpacity(0.85)
    p.drawPixmap(QPointF(6, 14), base)
    p.setOpacity(1)
    if len(paths) > 1:
        t = str(len(paths))
        f = QFont()
        f.setPixelSize(12)
        f.setWeight(QFont.Weight.Bold)
        p.setFont(f)
        bw = max(22, QFontMetrics(f).horizontalAdvance(t) + 12)
        r = QRectF(w / dpr - bw - 2, 2, bw, 22)
        p.setPen(Qt.PenStyle.NoPen)
        p.setBrush(QColor("#FF3B30"))
        p.drawRoundedRect(r, 11, 11)
        p.setPen(QColor("white"))
        p.drawText(r, Qt.AlignmentFlag.AlignCenter, t)
    p.end()
    return pm


class DnDMixin:
    """Arrastrar y soltar gestionado por Archivos (no por la lógica interna de Qt,
    que en la vista de iconos rechaza soltar sobre carpetas)."""
    _drop_idx = None

    def drop_index(self):
        return self._drop_idx if self._drop_idx is not None and self._drop_idx.isValid() else None

    def startDrag(self, actions):
        sm = self.selectionModel()
        m = self.model()
        paths, seen = [], set()
        for i in sm.selectedIndexes():
            if i.column() != 0:
                continue
            p = self.pane.path_of(self, i) if hasattr(m, "filePath") else None
            if p is None and hasattr(m, "path"):
                p = m.path(i)
            if p and p not in seen:
                seen.add(p)
                paths.append(p)
        if not paths:
            return
        md = QMimeData()
        md.setUrls([QUrl.fromLocalFile(x) for x in paths])
        md.setText("\n".join(paths))
        drag = QDrag(self)
        drag.setMimeData(md)
        pm = drag_pixmap(paths, self.devicePixelRatioF())
        drag.setPixmap(pm)
        drag.setHotSpot(QPoint(int(pm.width() / pm.devicePixelRatio() / 2), int(pm.height() / pm.devicePixelRatio() / 2)))
        DRAG_SOURCES.clear()
        DRAG_SOURCES.update(paths)
        try:
            drag.exec(Qt.DropAction.CopyAction | Qt.DropAction.MoveAction | Qt.DropAction.LinkAction,
                      Qt.DropAction.MoveAction)
        finally:
            DRAG_SOURCES.clear()
            self._set_drop(None)

    # destino: la carpeta bajo el cursor, o la carpeta que se está viendo
    def _drop_target(self, pos, srcs):
        m = self.model()
        if not hasattr(m, "isDir"):
            return None, None
        idx = self.indexAt(pos)
        if idx.isValid():
            idx = idx.siblingAtColumn(0)
            p = m.filePath(idx)
            if m.isDir(idx) and p not in srcs:
                return p, idx
        root = self.rootIndex()
        folder = m.filePath(root) if root.isValid() else self.pane.path
        return folder, None

    @staticmethod
    def _local(md):
        return [os.path.normpath(u.toLocalFile()) for u in md.urls() if u.isLocalFile() and u.toLocalFile()]

    def _decide(self, e, srcs, target):
        mods = e.modifiers()
        ctrl = bool(mods & Qt.KeyboardModifier.ControlModifier)
        shift = bool(mods & Qt.KeyboardModifier.ShiftModifier)
        if ctrl and shift:
            act = Qt.DropAction.LinkAction
        elif ctrl:
            act = Qt.DropAction.CopyAction
        elif shift or target == TRASH_FILES:
            act = Qt.DropAction.MoveAction
        else:
            act = Qt.DropAction.MoveAction
            try:   # a otro disco: copiar (como Finder)
                tdev = os.stat(target).st_dev
                if any(os.lstat(x).st_dev != tdev for x in srcs):
                    act = Qt.DropAction.CopyAction
            except OSError:
                pass
        if not (e.possibleActions() & act):
            act = e.proposedAction()
        return act

    def _valid(self, srcs, target, act):
        if not srcs or not target or not os.path.isdir(target) or not os.access(target, os.W_OK):
            return False
        for x in srcs:
            if target == x or target.startswith(x.rstrip("/") + "/"):
                return False   # una carpeta dentro de sí misma
        if act == Qt.DropAction.MoveAction and all(os.path.dirname(x) == target for x in srcs):
            return False       # ya están en esa carpeta
        return True

    def _set_drop(self, idx):
        new = QPersistentModelIndex(idx) if idx is not None and idx.isValid() else None
        old = self._drop_idx
        if (old is None and new is None) or (old is not None and new is not None and old == new):
            return
        self._drop_idx = new
        self.viewport().update()

    def dragEnterEvent(self, e):
        if e.mimeData().hasUrls():
            e.acceptProposedAction()
        else:
            e.ignore()

    def dragMoveEvent(self, e):
        pos = e.position().toPoint()
        srcs = self._local(e.mimeData())
        target, idx = self._drop_target(pos, srcs)
        act = self._decide(e, srcs, target) if target else e.proposedAction()
        ok = self._valid(srcs, target, act)
        self._set_drop(idx if ok else None)
        # desplazamiento automático cerca de los bordes
        vh = self.viewport().height()
        sb = self.verticalScrollBar()
        if pos.y() < 24:
            sb.setValue(sb.value() - 12)
        elif pos.y() > vh - 24:
            sb.setValue(sb.value() + 12)
        if ok:
            e.setDropAction(act)
            e.accept()
        else:
            e.ignore()

    def dragLeaveEvent(self, e):
        self._set_drop(None)

    def dropEvent(self, e):
        pos = e.position().toPoint()
        srcs = self._local(e.mimeData())
        target, idx = self._drop_target(pos, srcs)
        act = self._decide(e, srcs, target) if target else e.proposedAction()
        self._set_drop(None)
        if not self._valid(srcs, target, act):
            e.ignore()
            return
        self.pane.win.set_active_pane(self.pane)
        S.ops.drop(e.mimeData(), act, target, self.pane.win, decided=True)
        e.setDropAction(act)
        e.accept()


class ColumnList(DnDMixin, QListView):
    """Columna de la vista por columnas, con el mismo arrastrar y soltar."""

    def __init__(self, pane, parent=None):
        super().__init__(parent)
        self.pane = pane


class IconView(DnDMixin, QListView):
    def __init__(self, pane):
        super().__init__()
        self.pane = pane
        self.setViewMode(QListView.ViewMode.IconMode)
        self.setMovement(QListView.Movement.Static)
        self.setResizeMode(QListView.ResizeMode.Adjust)
        self.setFlow(QListView.Flow.LeftToRight)
        self.setWrapping(True)
        self.setSelectionMode(QAbstractItemView.SelectionMode.ExtendedSelection)
        self.setUniformItemSizes(True)
        self.setLayoutMode(QListView.LayoutMode.Batched)
        self.setBatchSize(300)
        self.setSelectionRectVisible(True)
        self.setFrameShape(QFrame.Shape.NoFrame)
        self.setVerticalScrollMode(QAbstractItemView.ScrollMode.ScrollPerPixel)
        self.verticalScrollBar().setSingleStep(26)
        self.setSpacing(2)
        _setup_dnd(self)
        self.setItemDelegate(IconDelegate(self))
        self.setViewportMargins(8, 6, 8, 6)
        self.set_icon_size(S.cfg["icon_size"])

    def set_icon_size(self, s):
        self.setIconSize(QSize(s, s))
        self.setGridSize(QSize(max(100, s + 44), s + 54))


class ListView(DnDMixin, QTreeView):
    def __init__(self, pane, fs=True):
        super().__init__()
        self.pane = pane
        self.fs = fs
        self.setUniformRowHeights(True)
        self.setAllColumnsShowFocus(True)
        self.setSelectionMode(QAbstractItemView.SelectionMode.ExtendedSelection)
        self.setAlternatingRowColors(False)
        self.setFrameShape(QFrame.Shape.NoFrame)
        self.setIndentation(18 if fs else 0)
        self.setRootIsDecorated(fs)
        self.setItemsExpandable(fs)
        self.setExpandsOnDoubleClick(False)
        self.setAnimated(True)
        self.setIconSize(QSize(18, 18))
        self.setVerticalScrollMode(QAbstractItemView.ScrollMode.ScrollPerPixel)
        self.setItemDelegate(ListDelegate(pane, self, fs))
        if fs:
            _setup_dnd(self)
        else:
            self.setDragEnabled(True)
            self.setDragDropMode(QAbstractItemView.DragDropMode.DragOnly)
            self.setEditTriggers(QAbstractItemView.EditTrigger.NoEditTriggers)
        h = self.header()
        h.setStretchLastSection(False)
        h.setSectionsMovable(True)
        h.setDefaultAlignment(Qt.AlignmentFlag.AlignLeft | Qt.AlignmentFlag.AlignVCenter)
        h.setHighlightSections(False)
        h.setMinimumSectionSize(60)
        self.setSortingEnabled(True)

    def setModel(self, m):
        super().setModel(m)
        h = self.header()
        h.setSectionResizeMode(0, QHeaderView.ResizeMode.Stretch)
        for c, w in ((1, 110), (2, 150), (3, 170)):
            h.setSectionResizeMode(c, QHeaderView.ResizeMode.Interactive)
            h.resizeSection(c, w)
        if self.fs:
            h.moveSection(h.visualIndex(3), 1)
            h.resizeSection(1, 100)
            h.resizeSection(2, 160)
        self._fit_columns()

    def resizeEvent(self, e):
        super().resizeEvent(e)
        self._fit_columns()

    def _fit_columns(self):
        if self.model() is None:
            return
        avail = self.viewport().width()
        order = (2, 1, 3) if self.fs else (1, 3, 2)   # columnas que se ocultan primero
        h = self.header()
        widths = {1: 110 if not self.fs else 100, 2: 220 if not self.fs else 160, 3: 170}
        if not self.fs:
            widths = {1: 220, 2: 170, 3: 100}
        shown = {c for c in (1, 2, 3)}
        need = 230 + sum(widths[c] for c in shown)
        for c in order:
            if need <= avail:
                break
            shown.discard(c)
            need -= widths[c]
        for c in (1, 2, 3):
            if h.isSectionHidden(c) == (c in shown):
                h.setSectionHidden(c, c not in shown)

    def drawRow(self, p, opt, idx):
        th = S.theme
        y = opt.rect.y()
        hgt = opt.rect.height()
        vrow = (y + self.verticalOffset()) // max(1, hgt)
        w = self.viewport().width()
        sel = self.selectionModel() is not None and self.selectionModel().isSelected(idx)
        p.save()
        p.setRenderHint(AA)
        p.setPen(Qt.PenStyle.NoPen)
        if vrow % 2 == 1 and not sel:
            p.setBrush(th.alt_row)
            p.drawRoundedRect(QRectF(4, y, w - 8, hgt), 6, 6)
        di = self.drop_index()
        if di is not None and di == idx.siblingAtColumn(0):
            p.setPen(QPen(th.accent, 2))
            p.setBrush(QColor(th.accent.red(), th.accent.green(), th.accent.blue(), 45))
            p.drawRoundedRect(QRectF(5, y + 1, w - 10, hgt - 2), 6, 6)
            p.setPen(Qt.PenStyle.NoPen)
        o = QStyleOptionViewItem(opt)
        if sel:
            focus = self.hasFocus()
            p.setBrush(th.accent if focus else th.sel_inactive)
            p.drawRoundedRect(QRectF(4, y + .5, w - 8, hgt - 1), 6, 6)
            pal = QPalette(o.palette)
            for g in (QPalette.ColorGroup.Active, QPalette.ColorGroup.Inactive):
                pal.setColor(g, QPalette.ColorRole.Highlight, QColor(0, 0, 0, 0))
                pal.setColor(g, QPalette.ColorRole.HighlightedText, QColor("white") if focus else th.text)
            o.palette = pal
        p.restore()
        super().drawRow(p, o, idx)


class ColumnView(QColumnView):
    def __init__(self, pane):
        super().__init__()
        self.pane = pane
        self.setFrameShape(QFrame.Shape.NoFrame)
        self.setResizeGripsVisible(False)
        self.setColumnWidths([240] * 32)
        self.setSelectionMode(QAbstractItemView.SelectionMode.ExtendedSelection)
        self.setItemDelegate(ColumnDelegate(pane))
        _setup_dnd(self)
        self.preview = PreviewWidget(compact=True)
        self.setPreviewWidget(self.preview)
        self.updatePreviewWidget.connect(self._upd_preview)

    def _upd_preview(self, idx):
        self.preview.set_path(self.model().filePath(idx))

    def createColumn(self, index):
        v = ColumnList(self.pane, self.viewport())
        self.initializeColumn(v)
        v.setRootIndex(index)
        if self.model().canFetchMore(index):
            self.model().fetchMore(index)
        v.setFrameShape(QFrame.Shape.NoFrame)
        v.setObjectName("FinderColumn")
        v.setVerticalScrollMode(QAbstractItemView.ScrollMode.ScrollPerPixel)
        _setup_dnd(v)
        v.setSelectionMode(QAbstractItemView.SelectionMode.ExtendedSelection)
        v.setContextMenuPolicy(Qt.ContextMenuPolicy.CustomContextMenu)
        v.customContextMenuRequested.connect(partial(self.pane.context_menu, view=v))
        v.installEventFilter(self.pane)
        v.viewport().installEventFilter(self.pane)
        return v


# ════════════════════════════════════════════════════════════════════ widgets de chrome
class Capsule(QFrame):
    """Cápsula plana, igual que la de atrás/adelante de Configuración:
    30 px de alto, radio 15, relleno «ctl» y borde «line» de 1 px, sin sombra."""

    def __init__(self, parent=None):
        super().__init__(parent)
        self.lay = QHBoxLayout(self)
        self.lay.setContentsMargins(2, 2, 2, 2)
        self.lay.setSpacing(0)
        self.setSizePolicy(QSizePolicy.Policy.Maximum, QSizePolicy.Policy.Fixed)
        self.setFixedHeight(30)

    def add(self, w):
        self.lay.addWidget(w)
        return w

    def paintEvent(self, e):
        th = S.theme
        p = QPainter(self)
        p.setRenderHint(AA)
        r = QRectF(self.rect()).adjusted(.5, .5, -.5, -.5)
        rad = r.height() / 2
        p.setBrush(th.ctl)
        p.setPen(QPen(th.line, 1))
        p.drawRoundedRect(r, rad, rad)


class CapButton(QToolButton):
    def __init__(self, sym, tip="", checkable=False, size=(30, 26), icon_size=16, role="text"):
        super().__init__()
        self.setObjectName("CapBtn")
        self.setIcon(S.icons.sym(sym, role))
        self.setIconSize(QSize(icon_size, icon_size))
        self.setFixedSize(*size)
        self.setToolTip(tip)
        self.setCheckable(checkable)
        self.setAutoRaise(True)
        self.setFocusPolicy(Qt.FocusPolicy.NoFocus)


class NavButton(QToolButton):
    """Flecha fina de atrás/adelante dibujada a mano, como NavButton.qml de Configuración."""

    def __init__(self, forward=False, tip=""):
        super().__init__()
        self.forward = forward
        self.setObjectName("CapBtn")
        self.setFixedSize(28, 26)
        self.setToolTip(tip)
        self.setAutoRaise(True)
        self.setFocusPolicy(Qt.FocusPolicy.NoFocus)

    def paintEvent(self, e):
        super().paintEvent(e)
        p = QPainter(self)
        p.setRenderHint(AA)
        p.setOpacity(0.85 if self.isEnabled() else 0.3)
        pen = QPen(S.theme.text, 1.6)
        pen.setCapStyle(Qt.PenCapStyle.RoundCap)
        pen.setJoinStyle(Qt.PenJoinStyle.RoundJoin)
        p.setPen(pen)
        cx, cy = self.width() / 2, self.height() / 2
        d = 1 if self.forward else -1
        path = QPainterPath()
        path.moveTo(cx - 2 * d, cy - 5)
        path.lineTo(cx + 2.5 * d, cy)
        path.lineTo(cx - 2 * d, cy + 5)
        p.drawPath(path)


def botones_derecha():
    """Lado del semáforo elegido en Configuración de Isla."""
    try:
        with open(os.path.expanduser("~/.config/islaui/botones")) as f:
            return f.read().startswith("derecha")
    except OSError:
        return False


class TrafficLights(QWidget):
    COLORS = [("#FF5F57", "#E14640"), ("#FEBC2E", "#DFA123"), ("#28C840", "#1DAD2B")]

    def __init__(self, win):
        super().__init__(win)
        self.win = win
        self.hover = False
        self.derecha = botones_derecha()
        self.setFixedSize(62, 22)

    def _rects(self):
        # orden de la lista: cerrar, minimizar, maximizar; a la derecha, cerrar queda en la esquina
        return [QRectF(3 + i * 20, 5, 12.5, 12.5) for i in ((2, 0, 1) if self.derecha else (0, 1, 2))]

    def enterEvent(self, e):
        self.hover = True
        self.update()

    def leaveEvent(self, e):
        self.hover = False
        self.update()

    def paintEvent(self, e):
        p = QPainter(self)
        p.setRenderHint(AA)
        active = self.win.isActiveWindow() or self.hover
        for i, r in enumerate(self._rects()):
            fill, border = self.COLORS[i]
            if active:
                p.setBrush(QColor(fill))
                p.setPen(QPen(QColor(border), .8))
            else:
                p.setBrush(S.theme.lights_off)
                p.setPen(QPen(S.theme.lights_off.darker(110), .8))
            p.drawEllipse(r)
            if self.hover:
                p.setPen(QPen(QColor(0, 0, 0, 150), 1.3, cap=Qt.PenCapStyle.RoundCap))
                c = r.center()
                k = 2.6
                if i == 0:
                    p.drawLine(QPointF(c.x() - k, c.y() - k), QPointF(c.x() + k, c.y() + k))
                    p.drawLine(QPointF(c.x() - k, c.y() + k), QPointF(c.x() + k, c.y() - k))
                elif i == 1:
                    p.drawLine(QPointF(c.x() - 3.3, c.y()), QPointF(c.x() + 3.3, c.y()))
                else:
                    p.setPen(Qt.PenStyle.NoPen)
                    p.setBrush(QColor(0, 0, 0, 150))
                    t1 = QPainterPath()
                    t1.moveTo(c.x() - 3.2, c.y() - 3.2)
                    t1.lineTo(c.x() + 1.4, c.y() - 3.2)
                    t1.lineTo(c.x() - 3.2, c.y() + 1.4)
                    t1.closeSubpath()
                    t2 = QPainterPath()
                    t2.moveTo(c.x() + 3.2, c.y() + 3.2)
                    t2.lineTo(c.x() - 1.4, c.y() + 3.2)
                    t2.lineTo(c.x() + 3.2, c.y() - 1.4)
                    t2.closeSubpath()
                    p.drawPath(t1)
                    p.drawPath(t2)

    def mousePressEvent(self, e):
        # el botón se queda con la pulsación: si sube a la barra, empieza a mover la ventana
        # a la vez que se maximiza, y queda a medio tamaño o corrida
        e.accept()

    def mouseReleaseEvent(self, e):
        pos = e.position()
        for i, r in enumerate(self._rects()):
            if r.adjusted(-3, -3, 3, 3).contains(pos):
                if i == 0:
                    self.win.close()
                elif i == 1:
                    self.win.showMinimized()
                else:
                    self.win.toggle_maximize()
                return


class TagRow(QWidget):
    def __init__(self, paths, parent=None, on_change=None):
        super().__init__(parent)
        self.paths = paths
        self.on_change = on_change
        self.hover = -1
        self.setFixedHeight(30)
        self.setMinimumWidth(7 * 24 + 30)
        self.setMouseTracking(True)

    def _rects(self):
        return [QRectF(18 + i * 24, 7, 16, 16) for i in range(len(TAGS))]

    def paintEvent(self, e):
        p = QPainter(self)
        p.setRenderHint(AA)
        th = S.theme
        for i, r in enumerate(self._rects()):
            name, col, _ = TAGS[i]
            on = bool(self.paths) and all(S.tags.has(x, name) for x in self.paths)
            rr = r.adjusted(-2, -2, 2, 2) if i == self.hover else r
            p.setBrush(QColor(col))
            p.setPen(QPen(th.opaque(th.content), 1.5))
            p.drawEllipse(rr)
            if on or i == self.hover:
                p.setPen(QPen(QColor("white"), 1.8, cap=Qt.PenCapStyle.RoundCap))
                c = rr.center()
                if on and i == self.hover:
                    p.drawLine(QPointF(c.x() - 3, c.y() - 3), QPointF(c.x() + 3, c.y() + 3))
                    p.drawLine(QPointF(c.x() - 3, c.y() + 3), QPointF(c.x() + 3, c.y() - 3))
                elif on:
                    p.drawLine(QPointF(c.x() - 3.5, c.y()), QPointF(c.x() - 1, c.y() + 3))
                    p.drawLine(QPointF(c.x() - 1, c.y() + 3), QPointF(c.x() + 3.8, c.y() - 3))
                else:
                    p.drawLine(QPointF(c.x() - 3, c.y()), QPointF(c.x() + 3, c.y()))
                    p.drawLine(QPointF(c.x(), c.y() - 3), QPointF(c.x(), c.y() + 3))

    def mouseMoveEvent(self, e):
        h = -1
        for i, r in enumerate(self._rects()):
            if r.adjusted(-4, -4, 4, 4).contains(e.position()):
                h = i
        if h != self.hover:
            self.hover = h
            self.setToolTip(TAGS[h][0] if h >= 0 else "")
            self.update()

    def leaveEvent(self, e):
        self.hover = -1
        self.update()

    def mouseReleaseEvent(self, e):
        if self.hover >= 0 and self.paths:
            if not S.tags.toggle(self.paths, TAGS[self.hover][0]):
                QMessageBox.warning(self, "Etiquetas", "No se pudieron guardar las etiquetas (¿el sistema de archivos admite atributos extendidos?).")
            self.update()
            S.repaint_views()
            if self.on_change:
                self.on_change()


class PreviewWidget(QWidget):
    """Panel de previsualización (columna de vista por columnas y panel lateral)."""

    def __init__(self, compact=False):
        super().__init__()
        self.compact = compact
        self.path = None
        self.setMinimumWidth(230)
        v = QVBoxLayout(self)
        v.setContentsMargins(18, 18, 18, 14)
        v.setSpacing(6)
        self.img = QLabel()
        self.img.setAlignment(Qt.AlignmentFlag.AlignCenter)
        self.img.setMinimumHeight(150)
        v.addWidget(self.img)
        self.name = QLabel()
        self.name.setAlignment(Qt.AlignmentFlag.AlignCenter)
        self.name.setWordWrap(True)
        f = self.name.font()
        f.setPixelSize(15)
        f.setWeight(QFont.Weight.Bold)
        self.name.setFont(f)
        v.addWidget(self.name)
        self.kind = QLabel()
        self.kind.setObjectName("Secondary")
        self.kind.setAlignment(Qt.AlignmentFlag.AlignCenter)
        v.addWidget(self.kind)
        v.addSpacing(8)
        self.info_title = QLabel("Información")
        self.info_title.setObjectName("Section")
        v.addWidget(self.info_title)
        self.grid = QGridLayout()
        self.grid.setHorizontalSpacing(10)
        self.grid.setVerticalSpacing(5)
        v.addLayout(self.grid)
        self.tags = TagRow([], self)
        v.addWidget(self.tags)
        v.addStretch(1)
        S.cache.updated.connect(self._cache_updated)

    def _cache_updated(self, key):
        if key == self.path and self.isVisible():
            self.set_path(self.path)

    def _rows(self, rows):
        while self.grid.count():
            it = self.grid.takeAt(0)
            if it.widget():
                it.widget().deleteLater()
        for i, (k, val) in enumerate(rows):
            a = QLabel(k)
            a.setObjectName("Secondary")
            b = QLabel(val)
            b.setAlignment(Qt.AlignmentFlag.AlignRight)
            b.setWordWrap(True)
            b.setTextInteractionFlags(Qt.TextInteractionFlag.TextSelectableByMouse)
            self.grid.addWidget(a, i, 0, Qt.AlignmentFlag.AlignTop)
            self.grid.addWidget(b, i, 1)

    def set_path(self, path):
        self.path = path
        if not path or not os.path.lexists(path):
            self.img.clear()
            self.name.setText("")
            self.kind.setText("")
            self.info_title.hide()
            self.tags.hide()
            self._rows([])
            return
        self.info_title.show()
        self.tags.show()
        self.tags.paths = [path]
        self.tags.update()
        info = QFileInfo(path)
        dpr = self.devicePixelRatioF()
        w = max(120, min(self.width() - 40, 260))
        is_dir = info.isDir()
        pm = None
        mime = None
        if not is_dir:
            mime = S.icons.mime(path)
            if thumbable(mime.name()):
                img = S.cache.get("preview", path, info.lastModified().toSecsSinceEpoch(),
                                  partial(make_thumb, path, mime.name(), 512, False))
                if isinstance(img, QImage) and not img.isNull():
                    pm = QPixmap.fromImage(img)
                    pm.setDevicePixelRatio(1)
                    pm = pm.scaled(int(w * dpr), int(w * dpr), Qt.AspectRatioMode.KeepAspectRatio,
                                   Qt.TransformationMode.SmoothTransformation)
                    pm.setDevicePixelRatio(dpr)
        if pm is None:
            ic = S.icons.folder_for(path) if is_dir else S.icons.mime_icon(mime)
            pm = ic.pixmap(QSize(min(w, 128), min(w, 128)), dpr)
        self.img.setPixmap(pm)
        self.name.setText(info.fileName() or display_name(path))
        rows = []
        if is_dir:
            n = count_entries(path, S.cfg["show_hidden"])
            self.kind.setText("Carpeta" + (f" — {n} elementos" if n is not None else ""))
        else:
            self.kind.setText(f"{mime.comment()} — {human_size(info.size())}")
            if mime.name().startswith("image/"):
                sz = QImageReader(path).size()
                if sz.isValid():
                    rows.append(("Dimensiones", f"{sz.width()} × {sz.height()}"))
        bt = info.birthTime()
        if bt.isValid():
            rows.append(("Creado", fmt_date(bt)))
        rows.append(("Modificado", fmt_date(info.lastModified())))
        rows.append(("Último acceso", fmt_date(info.lastRead())))
        if info.isSymLink():
            rows.append(("Enlace a", info.symLinkTarget()))
        if not self.compact:
            rows.append(("Ubicación", tilde(os.path.dirname(path))))
        self._rows(rows)


class PathBar(QWidget):
    def __init__(self, win):
        super().__init__()
        self.win = win
        self.segs = []
        self.rects = []
        self.hover = -1
        self.drop = -1
        self.setFixedHeight(26)
        self.setMouseTracking(True)
        self.setAcceptDrops(True)

    def set_path(self, path, title=None):
        segs = []
        if title:
            segs = [(title, None, "search")]
        elif path and S and path in S.admin_dirs():
            segs.append(("Administrador", "/", "m-shield"))
            cur = "/"
            for part in [x for x in path.split("/") if x]:
                cur = os.path.join(cur, part)
                segs.append((part, cur, None))
        elif path and KIOFUSE_RE.match(path):
            m = KIOFUSE_RE.match(path)
            base = path[:m.start(1)] + m.group(1)
            parts = [x for x in m.group(2).split("/") if x]
            cur = base
            for i, part in enumerate(parts):
                cur = cur + "/" + part
                segs.append((f"{m.group(1)}://{part}" if i == 0 and m.group(1) != "mtp" else part, cur,
                             "globe" if i == 0 else None))
            if not segs:
                segs.append((m.group(1).upper(), base, "globe"))
        elif path:
            if path == TRASH_FILES or path.startswith(TRASH_FILES + "/"):
                segs.append(("Papelera", TRASH_FILES, "trash"))
                rest = path[len(TRASH_FILES):].strip("/")
                cur = TRASH_FILES
                for part in rest.split("/") if rest else []:
                    cur = os.path.join(cur, part)
                    segs.append((part, cur, None))
            else:
                segs.append((OS_NAME, "/", "computer"))
                cur = "/"
                for part in [x for x in path.split("/") if x]:
                    cur = os.path.join(cur, part)
                    segs.append((display_name(cur), cur, None))
        self.segs = segs
        self.update()

    def paintEvent(self, e):
        p = QPainter(self)
        p.setRenderHint(AA)
        th = S.theme
        f = self.font()
        f.setPixelSize(12)
        p.setFont(f)
        fm = QFontMetrics(f)
        dpr = self.devicePixelRatioF()
        widths = [16 + 4 + fm.horizontalAdvance(s[0]) for s in self.segs]
        sepw = 16
        avail = self.width() - 24
        start = 0
        while start < len(self.segs) - 1 and sum(widths[start:]) + sepw * (len(widths) - start - 1) + (24 if start else 0) > avail:
            start += 1
        x = 12
        self.rects = []
        if start:
            p.setPen(th.secondary)
            p.drawText(QRectF(x, 0, 14, self.height()), Qt.AlignmentFlag.AlignVCenter, "…")
            x += 14
            self._chev(p, x, dpr)
            x += sepw
        for i in range(start, len(self.segs)):
            name, path, kind = self.segs[i]
            w = widths[i]
            r = QRectF(x - 3, 3, w + 6, self.height() - 6)
            self.rects.append((i, r))
            if i == self.drop:
                p.setPen(QPen(th.accent, 1.5))
                p.setBrush(Qt.BrushStyle.NoBrush)
                p.drawRoundedRect(r, 5, 5)
            elif i == self.hover and path:
                p.setPen(Qt.PenStyle.NoPen)
                p.setBrush(th.hover)
                p.drawRoundedRect(r, 5, 5)
            if kind in ("computer", "search", "trash", "globe"):
                ic = S.icons.sym(kind, "secondary")
            else:
                ic = S.icons.folder_for(path)
            pm = ic.pixmap(QSize(16, 16), dpr)
            p.drawPixmap(QPointF(x, (self.height() - 16) / 2), pm)
            p.setPen(th.text if i == len(self.segs) - 1 else th.secondary)
            p.drawText(QRectF(x + 20, 0, w - 20, self.height()), Qt.AlignmentFlag.AlignVCenter, name)
            x += w
            if i < len(self.segs) - 1:
                self._chev(p, x, dpr)
                x += sepw

    def _chev(self, p, x, dpr):
        pm = S.icons.sym("chevron-right", "tertiary").pixmap(QSize(10, 10), dpr)
        p.drawPixmap(QPointF(x + 3, (self.height() - 10) / 2), pm)

    def _at(self, pos):
        for i, r in self.rects:
            if r.contains(pos):
                return i
        return -1

    def mouseMoveEvent(self, e):
        h = self._at(e.position())
        if h != self.hover:
            self.hover = h
            self.update()

    def leaveEvent(self, e):
        self.hover = -1
        self.update()

    def mouseReleaseEvent(self, e):
        i = self._at(e.position())
        if i >= 0 and self.segs[i][1]:
            pane = self.win.active
            if e.button() == Qt.MouseButton.MiddleButton:
                self.win.new_tab(self.segs[i][1])
            elif pane.path != self.segs[i][1] or pane.mode != "dir":
                pane.navigate(self.segs[i][1])

    def mouseDoubleClickEvent(self, e):
        if self._at(e.position()) < 0:
            self.win.goto_dialog()

    def dragEnterEvent(self, e):
        if e.mimeData().hasUrls():
            e.acceptProposedAction()

    def dragMoveEvent(self, e):
        i = self._at(e.position())
        self.drop = i if (i >= 0 and self.segs[i][1]) else -1
        self.update()
        if self.drop >= 0:
            e.acceptProposedAction()
        else:
            e.ignore()

    def dragLeaveEvent(self, e):
        self.drop = -1
        self.update()

    def dropEvent(self, e):
        i = self.drop
        self.drop = -1
        self.update()
        if i >= 0:
            S.ops.drop(e.mimeData(), e.dropAction(), self.segs[i][1], self.win)
            e.acceptProposedAction()


class StatusBar(QWidget):
    def __init__(self, win):
        super().__init__()
        self.win = win
        self.setFixedHeight(26)
        h = QHBoxLayout(self)
        h.setContentsMargins(12, 0, 14, 2)
        self.left = QWidget()
        self.left.setFixedWidth(130)
        h.addWidget(self.left)
        h.addStretch(1)
        self.label = QLabel()
        self.label.setObjectName("Secondary")
        f = self.label.font()
        f.setPixelSize(11)
        self.label.setFont(f)
        h.addWidget(self.label)
        h.addStretch(1)
        self.slider = QSlider(Qt.Orientation.Horizontal)
        self.slider.setRange(2, 16)
        self.slider.setFixedWidth(130)
        self.slider.setToolTip("Tamaño de los iconos")
        self.slider.setFocusPolicy(Qt.FocusPolicy.NoFocus)
        self.slider.valueChanged.connect(lambda v: win.set_icon_size(v * 16))
        h.addWidget(self.slider)

    def set_text(self, t):
        self.label.setText(t)


class OpsPanel(QWidget):
    def __init__(self, win):
        super().__init__()
        self.win = win
        self.rows = {}
        self.v = QVBoxLayout(self)
        self.v.setContentsMargins(14, 6, 14, 6)
        self.v.setSpacing(6)
        self.timer = QTimer(self, interval=150, timeout=self.refresh)
        S.ops.changed.connect(self.sync)
        self.hide()

    def sync(self):
        for job in list(self.rows):
            if job not in S.ops.jobs:
                self.rows.pop(job).deleteLater()
        for job in S.ops.jobs:
            if job not in self.rows and job.win is self.win:
                row = QWidget()
                g = QGridLayout(row)
                g.setContentsMargins(0, 0, 0, 0)
                g.setHorizontalSpacing(10)
                g.setVerticalSpacing(3)
                row.lbl = QLabel(job.describe())
                row.det = QLabel()
                row.det.setObjectName("Secondary")
                f = row.det.font()
                f.setPixelSize(11)
                row.det.setFont(f)
                row.bar = QProgressBar()
                row.bar.setRange(0, 1000)
                row.bar.setTextVisible(False)
                b = CapButton("xmark", "Cancelar", size=(24, 24), icon_size=12, role="secondary")
                b.clicked.connect(lambda _=False, j=job: setattr(j, "cancel", True))
                g.addWidget(row.lbl, 0, 0)
                g.addWidget(b, 0, 1, 2, 1)
                g.addWidget(row.bar, 1, 0)
                g.addWidget(row.det, 2, 0)
                row.hide()
                self.v.addWidget(row)
                self.rows[job] = row
        if self.rows:
            self.timer.start()
        else:
            self.timer.stop()
            self.hide()

    def refresh(self):
        any_vis = False
        now = time.monotonic()
        for job, row in self.rows.items():
            if now - job.started_at > 0.45:
                row.show()
                any_vis = True
                tot = max(1, job.total)
                row.bar.setValue(int(min(1.0, job.done / tot) * 1000))
                if job.op in ("copy", "move", "duplicate", "compress", "move_pairs") and job.total > 1000:
                    row.det.setText(f"{human_size(job.done)} de {human_size(job.total)} — {job.cur}")
                else:
                    row.det.setText(job.cur)
        self.setVisible(any_vis)


class Banner(QFrame):
    def __init__(self, pane):
        super().__init__()
        self.pane = pane
        self.setObjectName("Banner")
        h = QHBoxLayout(self)
        h.setContentsMargins(16, 6, 12, 6)
        self.title = QLabel()
        f = self.title.font()
        f.setWeight(QFont.Weight.DemiBold)
        self.title.setFont(f)
        h.addWidget(self.title)
        self.sub = QLabel()
        self.sub.setObjectName("Secondary")
        h.addWidget(self.sub)
        h.addStretch(1)
        self.btn = QPushButton()
        self.btn.setFocusPolicy(Qt.FocusPolicy.NoFocus)
        h.addWidget(self.btn)
        self._cb = None
        self.btn.clicked.connect(lambda: self._cb and self._cb())
        self.hide()

    def show_msg(self, title, sub="", button=None, cb=None):
        self.title.setText(title)
        self.sub.setText(sub)
        self.btn.setVisible(bool(button))
        if button:
            self.btn.setText(button)
        self._cb = cb
        self.show()


# ════════════════════════════════════════════════════════════════════ panel del navegador
class BrowserPane(QWidget):
    pathChanged = pyqtSignal(object)
    selChanged = pyqtSignal(object)
    statusChanged = pyqtSignal(object)

    def __init__(self, win, path):
        super().__init__()
        self.win = win
        self.path = None
        self.mode = "dir"
        self.spec = None
        self.history = []
        self.hidx = -1
        self._pending = None
        self.search_job = None
        self.filter_text = ""
        self.admin = False
        self.model = FSModel(self)
        self.apply_filters()
        self.model.directoryLoaded.connect(self._dir_loaded)
        self.model.rowsInserted.connect(self._schedule_status)
        self.model.rowsRemoved.connect(self._schedule_status)
        self._st = QTimer(self, singleShot=True, interval=120, timeout=self._emit_status)

        lay = QVBoxLayout(self)
        lay.setContentsMargins(0, 0, 0, 0)
        lay.setSpacing(0)
        self.header = QLabel()
        self.header.setContentsMargins(14, 4, 8, 4)
        self.header.hide()
        lay.addWidget(self.header)
        self.banner = Banner(self)
        lay.addWidget(self.banner)
        self.stack = QStackedWidget()
        lay.addWidget(self.stack, 1)

        self.icon_view = IconView(self)
        self.list_view = ListView(self, True)
        self.column_view = ColumnView(self)
        self.results_view = ListView(self, False)
        self.results_model = ResultsModel(self)
        for v in (self.icon_view, self.list_view, self.column_view):
            v.setModel(self.model)
        self.results_view.setModel(self.results_model)
        self.results_view.header().resizeSection(1, 220)
        self.results_view.header().resizeSection(2, 170)
        self.results_view.header().resizeSection(3, 100)
        for v in (self.icon_view, self.list_view, self.column_view, self.results_view):
            self.stack.addWidget(v)
            v.selectionModel().selectionChanged.connect(self._sel_changed)
            v.installEventFilter(self)
            v.viewport().installEventFilter(self)
            v.setContextMenuPolicy(Qt.ContextMenuPolicy.CustomContextMenu)
            v.customContextMenuRequested.connect(partial(self.context_menu, view=v))
            v.activated.connect(partial(self._activated, v))
        self.column_view.selectionModel().currentChanged.connect(self._column_current)
        self.list_view.header().sortIndicatorChanged.connect(self._sort_changed)
        self.view_mode = S.cfg["view_mode"]
        self.sort(S.cfg["sort_column"], Qt.SortOrder(S.cfg["sort_order"]), save=False)
        self.navigate(path)

    # ── estado
    def apply_filters(self):
        f = QDir.Filter.Dirs | QDir.Filter.Files | QDir.Filter.NoDotAndDotDot | QDir.Filter.Drives | QDir.Filter.System
        if S.cfg["show_hidden"]:
            f |= QDir.Filter.Hidden
        self.model.setFilter(f)

    def current_view(self):
        if self.mode == "results":
            return self.results_view
        return {"icons": self.icon_view, "list": self.list_view, "columns": self.column_view}[self.view_mode]

    def focus_view(self):
        v = self.current_view()
        if v is self.column_view:
            idx = v.currentIndex()
            v.setFocus()
            if idx.isValid():
                v.scrollTo(idx)
        else:
            v.setFocus()

    def title(self):
        if self.mode == "results" and self.spec:
            t = self.spec["type"]
            if t == "recents":
                return "Recientes"
            if t == "tag":
                return self.spec["tag"]
            return f"Buscando “{self.spec['query']}”"
        return display_name(self.path)

    # ── navegación
    def navigate(self, path, push=True, select=None, admin=None):
        if not path:
            return
        if admin is not None:
            self.admin = admin
        path = os.path.normpath(os.path.abspath(os.path.expanduser(path)))
        if not os.path.isdir(path):
            if os.path.lexists(path):
                select = path
                path = os.path.dirname(path)
            else:
                QMessageBox.warning(self.win, "Carpeta no encontrada", f"No se ha encontrado “{tilde(path)}”.")
                return
        if not is_remote(path) and not os.access(path, os.R_OK | os.X_OK):
            if self.admin:
                QMessageBox.information(self.win, "Carpeta solo para root",
                                        f"“{display_name(path)}” solo la puede leer el administrador, así que Archivos no puede "
                                        "mostrar su contenido (sí puede modificar carpetas del sistema que se pueden leer, como /etc o /usr).")
                if shutil.which("dolphin"):
                    r = QMessageBox.question(self.win, "Carpeta solo para root", "¿Quieres abrirla en Dolphin como administrador?")
                    if r == QMessageBox.StandardButton.Yes:
                        QProcess.startDetached("dolphin", ["--new-window", admin_url(path)])
                return
            if admin_available():
                r = QMessageBox.question(self.win, "Sin permiso",
                                         f"No tienes permiso para ver el contenido de “{display_name(path)}”.\n\n"
                                         "¿Quieres abrirla como administrador?",
                                         QMessageBox.StandardButton.Open | QMessageBox.StandardButton.Cancel)
                if r == QMessageBox.StandardButton.Open:
                    S.open_admin(path, self.win)
            else:
                QMessageBox.warning(self.win, "Sin permiso", f"No tienes permiso para ver el contenido de “{display_name(path)}”.")
            return
        self.stop_search()
        self.mode = "dir"
        self.spec = None
        self.path = path
        if push:
            del self.history[self.hidx + 1:]
            self.history.append(("dir", path))
            self.hidx = len(self.history) - 1
        if self.filter_text:
            self.set_filter("")
        self.model.drop_root = path
        root = self.model.setRootPath(path)
        if self.view_mode == "columns":
            self.column_view.setRootIndex(root)
        elif self.view_mode == "list":
            self.list_view.setRootIndex(root)
            self.list_view.collapseAll()
        else:
            self.icon_view.setRootIndex(root)
        self.stack.setCurrentWidget(self.current_view())
        self.current_view().selectionModel().clearSelection()
        self.current_view().scrollToTop()
        if select:
            self.select_paths_later([select])
        self._update_banner()
        self.pathChanged.emit(self)
        self._schedule_status()

    def _update_banner(self):
        adm = self.mode == "dir" and self.admin
        if bool(self.banner.property("admin")) != adm:
            self.banner.setProperty("admin", adm)
            for w in (self.banner, self.banner.title, self.banner.sub):
                w.style().unpolish(w)
                w.style().polish(w)
        if adm:
            self.banner.show_msg("Modo administrador", "Los cambios afectan a todo el sistema.", "Salir",
                                 self.leave_admin)
        elif self.mode == "dir" and self.path == TRASH_FILES:
            self.banner.show_msg("Papelera", "", "Vaciar", lambda: self.win.empty_trash())
            self.banner.btn.setEnabled(trash_count() > 0)
        elif self.mode != "results":
            self.banner.hide()

    def leave_admin(self):
        self.admin = False
        self._update_banner()
        self.pathChanged.emit(self)

    def refresh(self):
        S.cache.clear()
        S.tags.clear_cache()
        if self.mode == "results":
            self.show_results(self.spec, push=False)
            return
        # forzar relectura
        self.model.setRootPath("")
        self.model.setRootPath(self.path)
        for v in (self.icon_view, self.list_view, self.column_view):
            v.viewport().update()
        self._schedule_status()

    def go_back(self):
        if self.hidx > 0:
            prev = self.path
            self.hidx -= 1
            self._restore(self.history[self.hidx], prev)

    def go_forward(self):
        if self.hidx < len(self.history) - 1:
            self.hidx += 1
            self._restore(self.history[self.hidx], None)

    def _restore(self, e, prev):
        if e[0] == "dir":
            sel = prev if prev and os.path.dirname(prev) == e[1] else None
            self.navigate(e[1], push=False, select=sel)
        else:
            self.show_results(e[1], push=False)

    def go_up(self):
        if self.mode == "results":
            self.navigate(self.path)
            return
        if self.path and self.path != "/":
            child = self.path
            self.navigate(os.path.dirname(self.path), select=child)

    def can_back(self):
        return self.hidx > 0

    def can_forward(self):
        return self.hidx < len(self.history) - 1

    # ── vistas
    def set_view_mode(self, mode):
        if mode not in ("icons", "list", "columns"):
            return
        sel = self.selected_paths() if self.mode == "dir" else []
        self.view_mode = mode
        if self.mode == "results":
            return
        root = self.model.index(self.path)
        v = self.current_view()
        v.setRootIndex(root)
        self.stack.setCurrentWidget(v)
        if sel:
            self.select_paths(sel)
        self.focus_view()
        self.pathChanged.emit(self)

    def sort(self, col, order, save=True):
        self.model.sort(col, order)
        h = self.list_view.header()
        h.blockSignals(True)
        h.setSortIndicator(col, order)
        h.blockSignals(False)
        if save:
            S.cfg["sort_column"] = col
            S.cfg["sort_order"] = order.value
            S.cfg.save()

    def _sort_changed(self, col, order):
        S.cfg["sort_column"] = col
        S.cfg["sort_order"] = order.value

    # ── búsqueda
    def set_filter(self, text):
        self.filter_text = text
        if text:
            self.model.setNameFilters([f"*{escape_wild(text)}*"])
            self.model.setNameFilterDisables(False)
        else:
            self.model.setNameFilters([])
        self._schedule_status()

    def show_results(self, spec, push=True):
        self.stop_search()
        self.mode = "results"
        self.spec = spec
        if push:
            del self.history[self.hidx + 1:]
            self.history.append(("results", spec))
            self.hidx = len(self.history) - 1
        self.results_model.reset_rows()
        self.results_view.setSortingEnabled(False)
        self.stack.setCurrentWidget(self.results_view)
        job = SearchJob(spec, S.cfg["show_hidden"])
        job.found.connect(self._found)
        job.finished.connect(partial(self._search_done, job))
        self.search_job = job
        S.zombies.add(job)
        job.start()
        self._search_banner(True)
        self.pathChanged.emit(self)

    def _found(self, paths):
        self.results_model.add_paths(paths)
        self._schedule_status()

    def _search_banner(self, running):
        t = self.spec["type"]
        n = self.results_model.rowCount()
        if t == "search":
            title = f"Resultados de “{self.spec['query']}”"
            sub = f"en “{display_name(self.spec['root'])}” — " + ("buscando…" if running else f"{n} encontrados")
        elif t == "tag":
            title = f"Etiqueta: {self.spec['tag']}"
            sub = "buscando en tu carpeta personal…" if running else f"{n} elementos"
        else:
            title = "Recientes"
            sub = "" if running else f"{n} elementos"
        if running and t != "recents":
            self.banner.show_msg(title, sub, "Detener", self.stop_search)
        else:
            self.banner.show_msg(title, sub)

    def _search_done(self, job):
        S.zombies.discard(job)
        if job is self.search_job:
            self.search_job = None
            self.results_view.setSortingEnabled(True)
            if self.spec and self.spec["type"] == "recents":
                self.results_view.sortByColumn(2, Qt.SortOrder.DescendingOrder)
            if self.mode == "results":
                self._search_banner(False)
            self._schedule_status()
        job.deleteLater()

    def stop_search(self):
        job = self.search_job
        if job:
            job.stop = True
            try:
                job.found.disconnect(self._found)
            except TypeError:
                pass
            self.search_job = None
            if self.mode == "results" and self.spec:
                self._search_banner(False)
                self.results_view.setSortingEnabled(True)

    # ── selección
    def path_of(self, view, idx):
        if not idx.isValid():
            return None
        if view is self.results_view:
            return self.results_model.path(idx)
        return self.model.filePath(idx)

    def selected_paths(self):
        v = self.current_view()
        sm = v.selectionModel()
        if sm is None:
            return []
        out, seen = [], set()
        for i in sm.selectedIndexes():
            if i.column() != 0:
                continue
            p = self.path_of(v, i)
            if p and p not in seen:
                seen.add(p)
                out.append(p)
        if v is self.column_view:
            # quitar carpetas del "rastro" (ancestros de la ruta actual)
            out = [p for p in out if not (self.path and self.path.startswith(p.rstrip("/") + "/"))] or out
        return out

    def select_paths(self, paths):
        v = self.current_view()
        sm = v.selectionModel()
        first = None
        sm.clearSelection()
        for p in paths:
            idx = self.model.index(p) if v is not self.results_view else QModelIndex()
            if idx.isValid() and (v is self.column_view or os.path.dirname(p) == self.path or v is self.list_view):
                sm.select(idx, QItemSelectionModel.SelectionFlag.Select | QItemSelectionModel.SelectionFlag.Rows)
                if first is None:
                    first = idx
        if first is not None:
            sm.setCurrentIndex(first, QItemSelectionModel.SelectionFlag.NoUpdate)
            v.scrollTo(first)
        return first is not None

    def select_paths_later(self, paths, edit=False):
        paths = [p for p in paths if p]
        if not paths or self.mode != "dir":
            return
        self._pending = (paths, edit, time.monotonic() + 3)
        self._try_pending()

    def _try_pending(self):
        if not self._pending:
            return
        paths, edit, deadline = self._pending
        present = [p for p in paths if os.path.lexists(p)]
        if present and self.select_paths(present):
            idx = self.model.index(present[0])
            if self.model.rowCount(idx.parent()) > idx.row() >= 0:
                self._pending = None
                if edit:
                    v = self.current_view()
                    v.setFocus()
                    v.setCurrentIndex(idx)
                    QTimer.singleShot(60, lambda: v.edit(idx) if idx.isValid() else None)
                return
        if time.monotonic() < deadline:
            QTimer.singleShot(120, self._try_pending)
        else:
            self._pending = None

    def _dir_loaded(self, path):
        if path == self.path:
            self._schedule_status()
            if self._pending:
                self._try_pending()

    def _sel_changed(self, *a):
        self._schedule_status()
        self.selChanged.emit(self)

    def _column_current(self, cur, prev):
        if self.view_mode != "columns" or self.mode != "dir" or not cur.isValid():
            return
        p = self.model.filePath(cur)
        if self.model.isDir(cur):
            if p != self.path:
                self.path = p
                del self.history[self.hidx + 1:]
                self.history.append(("dir", p))
                self.hidx = len(self.history) - 1
                self.model.drop_root = p
                self.pathChanged.emit(self)
        else:
            d = os.path.dirname(p)
            if d != self.path:
                self.path = d
                self.model.drop_root = d
                self.pathChanged.emit(self)
        self._schedule_status()

    def _schedule_status(self, *a):
        self._st.start()

    def _emit_status(self):
        self.statusChanged.emit(self)

    def status_text(self):
        if self.mode == "results":
            n = self.results_model.rowCount()
        else:
            n = self.model.rowCount(self.model.index(self.path)) if self.path else 0
        k = len(self.selected_paths())
        try:
            free = human_size(QStorageInfo(self.path or HOME).bytesAvailable())
        except Exception:
            free = "--"
        items = "1 elemento" if n == 1 else f"{n} elementos"
        if k:
            sel = f"{k} de {n} seleccionados"
            if k == 1:
                sel = f"1 de {n} seleccionado"
            return f"{sel}, {free} disponibles"
        return f"{items}, {free} disponibles"

    # ── teclado / ratón
    def eventFilter(self, obj, ev):
        t = ev.type()
        if t == QEvent.Type.KeyPress and isinstance(obj, QAbstractItemView):
            if self.handle_key(obj, ev):
                return True
        elif t == QEvent.Type.FocusIn and isinstance(obj, QAbstractItemView):
            self.win.set_active_pane(self)
        elif t == QEvent.Type.MouseButtonPress and not isinstance(obj, QAbstractItemView):
            self.win.set_active_pane(self)
        elif t == QEvent.Type.MouseButtonRelease and ev.button() == Qt.MouseButton.MiddleButton \
                and not isinstance(obj, QAbstractItemView):
            view = obj.parent()
            if isinstance(view, QAbstractItemView):
                p = self.path_of(view, view.indexAt(ev.position().toPoint()))
                if p and os.path.isdir(p):
                    self.win.new_tab(p, focus=False)
                    return True
        return False

    def handle_key(self, view, ev):
        if view.state() == QAbstractItemView.State.EditingState:
            return False
        k = ev.key()
        mods = ev.modifiers() & ~Qt.KeyboardModifier.KeypadModifier
        if k == Qt.Key.Key_Space and not mods:
            self.win.toggle_quicklook()
            return True
        if k in (Qt.Key.Key_Return, Qt.Key.Key_Enter) and not mods:
            self.open_selection()
            return True
        if k == Qt.Key.Key_Backspace and not mods:
            self.go_back()
            return True
        if k == Qt.Key.Key_Escape and not mods:
            if self.filter_text or self.mode == "results":
                self.win.clear_search()
                return True
            view.clearSelection()
            return True
        return False

    def _activated(self, view, idx):
        if self.mode == "results":
            p = self.results_model.path(idx)
            if p:
                self.open_paths([p])
            return
        if self.view_mode == "columns" and self.model.isDir(idx):
            return
        p = self.model.filePath(idx)
        paths = self.selected_paths()
        if p not in paths:
            paths = [p]
        self.open_paths(paths)

    def open_selection(self):
        paths = self.selected_paths()
        if not paths and self.view_mode == "columns":
            idx = self.column_view.currentIndex()
            if idx.isValid():
                paths = [self.model.filePath(idx)]
        if paths:
            self.open_paths(paths)

    def open_paths(self, paths, new_tab=False):
        dirs = [p for p in paths if os.path.isdir(p)]
        files = [p for p in paths if not os.path.isdir(p)]
        if len(dirs) == 1 and not files and not new_tab:
            self.navigate(dirs[0])
            return
        for d in dirs:
            self.win.new_tab(d, focus=False)
        for f in files:
            if self.admin and not os.access(f, os.W_OK) and kioclient_bin():
                # como en Dolphin: la app abre admin:/… y al guardar KIO pide la contraseña
                QProcess.startDetached(kioclient_bin(), ["exec", admin_url(f)])
            else:
                S.open_file(f, self.win)

    def context_menu(self, pos, view=None):
        view = view or self.current_view()
        self.win.set_active_pane(self)
        idx = view.indexAt(pos)
        paths = []
        if idx.isValid():
            sm = view.selectionModel()
            if not sm.isSelected(idx):
                sm.select(idx, QItemSelectionModel.SelectionFlag.ClearAndSelect | QItemSelectionModel.SelectionFlag.Rows)
                sm.setCurrentIndex(idx, QItemSelectionModel.SelectionFlag.NoUpdate)
            paths = self.selected_paths()
            p = self.path_of(view, idx)
            if p and p not in paths:
                paths = [p]
        menu = self.win.item_menu(self, paths) if paths else self.win.background_menu(self)
        K = self.win.A
        if not paths:
            enCarpeta = self.mode == "dir" and not self.in_trash()
            fichas = [("Carpeta", "carpeta", "#2f7bff", K["new_folder"].trigger, enCarpeta),
                      ("Pestaña", "pestana", "#8a4be8", K["new_tab"].trigger),
                      ("Terminal", "terminal", "#2e9d6a", K["terminal"].trigger),
                      ("Info", "info", "#5a6478", lambda: InfoDialog.show_for(self.path, self.win), enCarpeta)]
            sin = ["terminal"] + (["new_folder"] if enCarpeta else [])
            for a in menu.actions():
                if enCarpeta and a.text() == "Obtener información":
                    menu.removeAction(a)
        else:
            enPapelera = self.in_trash() and all(os.path.dirname(p) == TRASH_FILES for p in paths)
            fichas = [("Abrir", "abrir", "#2f7bff", K["open"].trigger),
                      ("Renombrar", "lapiz", "#8a4be8", K["rename"].trigger, K["rename"].isEnabled()),
                      ("Info", "info", "#5a6478", K["info"].trigger),
                      (("Eliminar", "basura", "#e5484d", K["delete"].trigger) if enPapelera else
                       ("Papelera", "basura", "#e5484d", K["trash"].trigger))]
            sin = ["open", "rename", "info", "delete" if enPapelera else "trash"]
        for k in sin:
            menu.removeAction(K[k])
        menu_isla.mostrar(menu, fichas, view.viewport().mapToGlobal(pos), tinta_menu(), cristal_menu)

    # ── operaciones
    def in_trash(self):
        return bool(self.path) and (self.path == TRASH_FILES or self.path.startswith(TRASH_FILES + "/"))

    def new_folder(self):
        if self.mode != "dir":
            return
        p = unique_path(self.path, "carpeta sin título")
        if self.admin and S.admin_scope([self.path]):
            S.admin_create(p, True, self.win, after=lambda r: self.select_paths_later(r, edit=True))
            return
        try:
            os.mkdir(p)
        except OSError as e:
            QMessageBox.warning(self.win, "No se pudo crear la carpeta", e.strerror or str(e))
            return
        S.ops.push_undo(("created", [p]))
        self.select_paths_later([p], edit=True)

    def new_file(self):
        if self.mode != "dir":
            return
        p = unique_path(self.path, "documento sin título.txt")
        if self.admin and S.admin_scope([self.path]):
            S.admin_create(p, False, self.win, after=lambda r: self.select_paths_later(r, edit=True))
            return
        try:
            open(p, "x").close()
        except OSError as e:
            QMessageBox.warning(self.win, "No se pudo crear el documento", e.strerror or str(e))
            return
        S.ops.push_undo(("created", [p]))
        self.select_paths_later([p], edit=True)

    def rename_selected(self):
        paths = self.selected_paths()
        if len(paths) != 1:
            if len(paths) > 1:
                self.batch_rename(paths)
            return
        p = paths[0]
        if self.mode == "results":
            name, ok = QInputDialog.getText(self.win, "Renombrar", "Nombre nuevo:", text=os.path.basename(p))
            if ok:
                self.commit_rename(p, name)
                self.show_results(self.spec, push=False)
            return
        v = self.current_view()
        idx = self.model.index(p)
        v.setCurrentIndex(idx)
        v.edit(idx)

    def batch_rename(self, paths):
        text, ok = QInputDialog.getText(self.win, f"Renombrar {len(paths)} elementos",
                                        "Nombre base (se añadirá un número):", text="Archivo")
        if not ok or not text.strip():
            return
        text = text.strip().replace("/", "-")
        if self.admin and S.admin_scope([os.path.dirname(paths[0])]):
            pairs = []
            for i, p in enumerate(sorted(paths), 1):
                ext = "" if os.path.isdir(p) else split_ext(os.path.basename(p))[1]
                dst = os.path.join(os.path.dirname(p), f"{text} {i}{ext}")
                if os.path.lexists(dst):
                    dst = unique_path(os.path.dirname(p), os.path.basename(dst))
                pairs.append((p, dst))
            S.admin_run([["move", admin_url(a), admin_url(b)] for a, b in pairs], self.win,
                        after=lambda _r: self.select_paths_later([b for _, b in pairs]))
            return
        done = []
        for i, p in enumerate(sorted(paths), 1):
            ext = "" if os.path.isdir(p) else split_ext(os.path.basename(p))[1]
            dst = os.path.join(os.path.dirname(p), f"{text} {i}{ext}")
            if os.path.lexists(dst):
                dst = unique_path(os.path.dirname(p), os.path.basename(dst))
            try:
                os.rename(p, dst)
                done.append((p, dst))
            except OSError:
                pass
        if done:
            S.ops.push_undo(("moved", done))
            self.select_paths_later([d for _, d in done])

    def commit_rename(self, old_path, new):
        new = new.strip()
        old = os.path.basename(old_path)
        if not new or new == old:
            return
        if "/" in new or new in (".", ".."):
            QMessageBox.warning(self.win, "Nombre no válido", "El nombre no puede contener “/”.")
            return
        if S.cfg["warn_ext"] and not os.path.isdir(old_path):
            oe, ne = split_ext(old)[1], split_ext(new)[1]
            if oe and oe.lower() != ne.lower():
                b = QMessageBox.question(
                    self.win, "Cambiar extensión",
                    f"¿Seguro que quieres cambiar la extensión de “{oe}” a “{ne or 'ninguna'}”?\n\n"
                    "Si haces este cambio, es posible que el documento se abra con otra aplicación.",
                    QMessageBox.StandardButton.Yes | QMessageBox.StandardButton.No)
                if b != QMessageBox.StandardButton.Yes:
                    return
        dst = os.path.join(os.path.dirname(old_path), new)
        if os.path.lexists(dst):
            QMessageBox.warning(self.win, "Nombre en uso", f"El nombre “{new}” ya está en uso. Elige otro nombre.")
            return
        if self.admin and S.admin_scope([os.path.dirname(old_path)]):
            S.admin_run([["move", admin_url(old_path), admin_url(dst)]], self.win,
                        after=lambda _r: self.select_paths_later([dst]))
            return
        try:
            os.rename(old_path, dst)
        except OSError as e:
            QMessageBox.warning(self.win, "No se pudo renombrar", e.strerror or str(e))
            return
        S.ops.push_undo(("renamed", (old_path, dst)))
        S.tags._c.pop(old_path, None)
        self.select_paths_later([dst])

    def trash_selected(self):
        paths = self.selected_paths()
        if not paths:
            return
        if self.in_trash():
            self.delete_selected()
            return
        S.ops.start(FileJob("trash", paths), self.win)

    def delete_selected(self):
        paths = self.selected_paths()
        if not paths:
            return
        what = f"“{os.path.basename(paths[0])}”" if len(paths) == 1 else f"los {len(paths)} elementos seleccionados"
        b = QMessageBox.warning(self.win, "Eliminar inmediatamente",
                                f"¿Seguro que quieres eliminar {what} de forma permanente?\n\nEsta acción no se puede deshacer.",
                                QMessageBox.StandardButton.Cancel | QMessageBox.StandardButton.Yes,
                                QMessageBox.StandardButton.Cancel)
        if b == QMessageBox.StandardButton.Yes:
            S.ops.start(FileJob("delete", paths), self.win)

    def restore_selected(self):
        paths = [p for p in self.selected_paths() if os.path.dirname(p) == TRASH_FILES]
        if paths:
            S.ops.start(FileJob("restore", paths), self.win)

    def copy_selected(self, cut=False):
        paths = self.selected_paths()
        if not paths:
            return
        md = QMimeData()
        md.setUrls([QUrl.fromLocalFile(p) for p in paths])
        md.setText("\n".join(paths))
        md.setData("application/x-kde-cutselection", b"1" if cut else b"0")
        md.setData("x-special/gnome-copied-files",
                   (("cut" if cut else "copy") + "\n" + "\n".join(bytes(QUrl.fromLocalFile(p).toEncoded()).decode() for p in paths)).encode())
        QGuiApplication.clipboard().setMimeData(md)
        S.cut_paths = set(paths) if cut else set()
        S.repaint_views()

    def paste(self):
        if self.mode != "dir":
            return
        md = QGuiApplication.clipboard().mimeData()
        if md is None:
            return
        srcs = [u.toLocalFile() for u in md.urls() if u.isLocalFile()] if md.hasUrls() else []
        dest = self.path
        if srcs:
            cut = bytes(md.data("application/x-kde-cutselection")).strip() == b"1" or \
                bytes(md.data("x-special/gnome-copied-files")).startswith(b"cut")
            job = FileJob("move" if cut else "copy", srcs, dest=dest)

            def done(res, cut=cut):
                if cut:
                    QGuiApplication.clipboard().clear()
                    S.cut_paths = set()
                    S.repaint_views()
                S.select_in_windows(dest, res)
            S.ops.start(job, self.win, on_done=done)
        elif md.hasImage():
            img = QImage(md.imageData())
            p = unique_path(dest, "Imagen pegada.png")
            if img.save(p, "PNG"):
                S.ops.push_undo(("created", [p]))
                self.select_paths_later([p])
        elif md.hasText() and md.text().strip():
            p = unique_path(dest, "Texto pegado.txt")
            try:
                with open(p, "w", encoding="utf-8") as f:
                    f.write(md.text())
                S.ops.push_undo(("created", [p]))
                self.select_paths_later([p])
            except OSError as e:
                QMessageBox.warning(self.win, "Pegar", str(e))

    def duplicate(self):
        paths = self.selected_paths()
        if paths:
            S.ops.start(FileJob("duplicate", paths), self.win, on_done=lambda r: self.select_paths_later(r))

    def make_links(self):
        made = []
        for p in self.selected_paths():
            d = unique_path(os.path.dirname(p), os.path.basename(p), "enlace")
            try:
                os.symlink(p, d)
                made.append(d)
            except OSError as e:
                QMessageBox.warning(self.win, "Crear enlace", str(e))
        if made:
            S.ops.push_undo(("created", made))
            self.select_paths_later(made)

    def compress(self):
        paths = self.selected_paths()
        if not paths:
            return
        d = os.path.dirname(paths[0])
        name = (os.path.basename(paths[0]) + ".zip") if len(paths) == 1 else "Archivo.zip"
        out = unique_path(d, name)
        S.ops.start(FileJob("compress", paths, dest=out), self.win, on_done=lambda r: self.select_paths_later(r))

    def extract(self):
        arcs = [p for p in self.selected_paths() if is_archive(p)]
        if arcs:
            S.ops.start(FileJob("extract", arcs), self.win, on_done=lambda r: self.select_paths_later(r))

    def select_all(self):
        self.current_view().selectAll()

    def invert_selection(self):
        v = self.current_view()
        if self.mode == "results":
            m, root = self.results_model, QModelIndex()
        else:
            m, root = self.model, v.rootIndex() if v is not self.column_view else self.model.index(self.path)
        sm = v.selectionModel()
        for r in range(m.rowCount(root)):
            idx = m.index(r, 0, root)
            sm.select(idx, QItemSelectionModel.SelectionFlag.Toggle | QItemSelectionModel.SelectionFlag.Rows)

    def shutdown(self):
        self.stop_search()


class TabPage(QSplitter):
    def __init__(self, win, path):
        super().__init__(Qt.Orientation.Horizontal)
        self.win = win
        self.panes = []
        self.active = None
        self.setChildrenCollapsible(False)
        self.setHandleWidth(1)
        self.add_pane(path)

    def add_pane(self, path):
        p = BrowserPane(self.win, path)
        p.pathChanged.connect(self.win.pane_changed)
        p.selChanged.connect(self.win.pane_selection)
        p.statusChanged.connect(self.win.pane_status)
        self.addWidget(p)
        self.panes.append(p)
        self._headers()
        self.set_active(p)
        return p

    def set_active(self, p):
        if p is self.active or p not in self.panes:
            return
        self.active = p
        self._headers()
        self.win.active_changed()

    def _headers(self):
        split = len(self.panes) > 1
        for q in self.panes:
            q.header.setVisible(split)
            f = q.header.font()
            f.setWeight(QFont.Weight.Bold if q is self.active else QFont.Weight.Normal)
            q.header.setFont(f)
            q.header.setText(("● " if q is self.active else "") + (q.title() or ""))

    def toggle_split(self):
        if len(self.panes) == 1:
            p = self.add_pane(self.active.path)
            p.set_view_mode(self.active.view_mode)
            self.setSizes([self.width() // 2] * 2)
            p.focus_view()
        else:
            keep = self.active
            for q in list(self.panes):
                if q is not keep:
                    q.shutdown()
                    self.panes.remove(q)
                    q.setParent(None)
                    q.deleteLater()
            self._headers()
            keep.focus_view()
            self.win.active_changed()

    def shutdown(self):
        for p in self.panes:
            p.shutdown()


# ════════════════════════════════════════════════════════════════════ barra lateral
def list_devices():
    out = []
    try:
        r = subprocess.run(["lsblk", "-J", "-b", "-o", "NAME,PATH,LABEL,FSTYPE,MOUNTPOINT,SIZE,TYPE,HOTPLUG,RM,PKNAME"],
                           capture_output=True, text=True, timeout=2)
        data = json.loads(r.stdout or "{}")
    except Exception:
        data = {}

    def walk(devs):
        for d in devs or []:
            yield d
            yield from walk(d.get("children"))
    seen_mounts = set()
    for d in walk(data.get("blockdevices")):
        fs = d.get("fstype")
        if not fs or fs in ("swap", "LVM2_member", "crypto_LUKS", "squashfs", "zfs_member", "linux_raid_member"):
            continue
        mp = d.get("mountpoint")
        if mp and not mp.startswith(("/run/media/", "/media/", "/mnt/")):
            continue
        if not mp and (d.get("label") or "").lower() in ("efi", "esp", "boot", "system reserved", "recovery"):
            continue
        if not mp and fs in ("vfat",) and int(d.get("size") or 0) < 1100 * 1024 * 1024 and not (d.get("hotplug") or d.get("rm")):
            continue
        size = int(d.get("size") or 0)
        label = d.get("label") or (os.path.basename(mp) if mp else f"Volumen de {human_size(size)}")
        removable = bool(d.get("hotplug") or d.get("rm"))
        out.append({"type": "device", "dev": d.get("path"), "path": mp, "name": label, "removable": removable,
                    "icon": "usb" if removable else "drive", "eject": bool(mp) or removable, "dim": not mp})
        if mp:
            seen_mounts.add(mp)
    for st in QStorageInfo.mountedVolumes():
        rp = st.rootPath()
        if rp.startswith(("/run/media/", "/media/", "/mnt/")) and rp not in seen_mounts and st.isValid():
            dn = st.displayName()
            out.append({"type": "device", "dev": None, "path": rp, "name": os.path.basename(dn) if dn.startswith("/") else (dn or os.path.basename(rp)),
                        "removable": False, "icon": "globe" if st.fileSystemType() in (b"nfs", b"cifs", b"fuse.sshfs") else "drive",
                        "eject": True, "dim": False})
    return out


class SidebarDelegate(QStyledItemDelegate):
    def __init__(self, sidebar):
        super().__init__(sidebar)
        self.sb = sidebar

    def sizeHint(self, opt, idx):
        d = idx.data(SIDE_ROLE) or {}
        if d.get("type") == "header":
            return QSize(100, 22 if idx.row() == 0 else 32)
        return QSize(100, 28)

    def paint(self, p, opt, idx):
        d = idx.data(SIDE_ROLE) or {}
        th = S.theme
        p.save()
        p.setRenderHint(AA)
        r = opt.rect
        if d.get("type") == "header":
            f = QFont(opt.font)
            f.setPixelSize(11)
            f.setWeight(QFont.Weight.DemiBold)
            p.setFont(f)
            p.setPen(th.secondary)
            p.drawText(r.adjusted(18, 0, -8, -5), Qt.AlignmentFlag.AlignLeft | Qt.AlignmentFlag.AlignBottom, d["name"])
            p.restore()
            return
        rr = QRectF(r).adjusted(9, 1, -9, -1)
        if opt.state & SEL:
            p.setPen(Qt.PenStyle.NoPen)
            p.setBrush(th.sidebar_sel)
            p.drawRoundedRect(rr, 8, 8)
        if self.sb.drop_row == idx.row():
            p.setPen(QPen(th.accent, 2))
            p.setBrush(QColor(th.accent.red(), th.accent.green(), th.accent.blue(), 40))
            p.drawRoundedRect(rr.adjusted(1, 1, -1, -1), 8, 8)
        x = rr.x() + 9
        cy = rr.center().y()
        dpr = self.sb.devicePixelRatioF()
        if d["type"] == "tag":
            p.setPen(QPen(th.opaque(th.sidebar), 1))
            p.setBrush(QColor(d["color"]))
            p.drawEllipse(QPointF(x + 8, cy), 5.5, 5.5)
        else:
            role = "secondary" if d.get("dim") else "accent"
            pm = S.icons.sym(d.get("icon", "folder"), role).pixmap(QSize(18, 18), dpr)
            p.drawPixmap(QPointF(x, cy - 9), pm)
        right = rr.right() - 6
        if d.get("eject"):
            pm = S.icons.sym("eject", "secondary").pixmap(QSize(14, 14), dpr)
            p.drawPixmap(QPointF(right - 14, cy - 7), pm)
            right -= 22
        f = QFont(opt.font)
        f.setPixelSize(13)
        p.setFont(f)
        p.setPen(th.secondary if d.get("dim") else th.text)
        fm = QFontMetrics(f)
        tx = x + 27
        p.drawText(QRectF(tx, rr.y(), right - tx, rr.height()), Qt.AlignmentFlag.AlignVCenter,
                   fm.elidedText(d["name"], Qt.TextElideMode.ElideRight, int(right - tx)))
        p.restore()

    def eject_rect(self, rect):
        rr = QRectF(rect).adjusted(9, 1, -9, -1)
        return QRectF(rr.right() - 26, rr.y(), 24, rr.height())


class Sidebar(QListWidget):
    def __init__(self, win):
        super().__init__()
        self.win = win
        self.drop_row = -1
        self.devices = []
        self.setObjectName("SidebarList")
        self.setFrameShape(QFrame.Shape.NoFrame)
        self.setItemDelegate(SidebarDelegate(self))
        self.setHorizontalScrollBarPolicy(Qt.ScrollBarPolicy.ScrollBarAlwaysOff)
        self.setVerticalScrollMode(QAbstractItemView.ScrollMode.ScrollPerPixel)
        self.setAcceptDrops(True)
        self.setDragDropMode(QAbstractItemView.DragDropMode.DropOnly)
        self.setFocusPolicy(Qt.FocusPolicy.NoFocus)
        self.setContextMenuPolicy(Qt.ContextMenuPolicy.CustomContextMenu)
        self.customContextMenuRequested.connect(self._menu)
        self.itemClicked.connect(self._clicked)
        self.timer = QTimer(self, interval=4000, timeout=self.refresh_devices)
        self.timer.start()
        self.devices = list_devices()
        self.rebuild()

    @staticmethod
    def default_favorites():
        L = QStandardPaths.StandardLocation
        out = [HOME]
        for loc in (L.DesktopLocation, L.DocumentsLocation, L.DownloadLocation, L.PicturesLocation,
                    L.MusicLocation, L.MoviesLocation):
            p = os.path.normpath(QStandardPaths.writableLocation(loc) or "")
            if p and p != HOME and os.path.isdir(p) and p not in out:
                out.append(p)
        return out

    def favorites(self):
        fav = S.cfg["favorites"]
        return list(fav) if isinstance(fav, list) else self.default_favorites()

    def _add(self, d):
        it = QListWidgetItem()
        it.setData(SIDE_ROLE, d)
        if d["type"] == "header":
            it.setFlags(Qt.ItemFlag.NoItemFlags)
        else:
            it.setToolTip(d.get("tip") or (tilde(d["path"]) if d.get("path") else d["name"]))
        self.addItem(it)
        return it

    def rebuild(self):
        cur = self.currentItem().data(SIDE_ROLE) if self.currentItem() else None
        self.clear()
        self._add({"type": "header", "name": "Favoritos"})
        self._add({"type": "recents", "name": "Recientes", "icon": "clock"})
        for p in self.favorites():
            kind = S.icons.special.get(p, "folder")
            self._add({"type": "dir", "path": p, "name": display_name(p), "icon": kind, "fav": True,
                       "dim": not os.path.isdir(p)})
        self._add({"type": "header", "name": "Ubicaciones"})
        self._add({"type": "dir", "path": "/", "name": OS_NAME, "icon": "computer"})
        for d in self.devices:
            self._add(dict(d))
        self._add({"type": "trash", "path": TRASH_FILES, "name": "Papelera", "icon": "trash"})
        self._add({"type": "header", "name": "Red"})
        for sv in S.cfg.get("servers") or []:
            u = sv["url"]
            name = re.sub(r"^[a-z0-9+.-]+:/+", "", u).rstrip("/") or u
            self._add({"type": "server", "url": u, "name": name, "icon": "globe", "tip": u})
        if kio_worker_exists("smb"):
            self._add({"type": "server", "url": "smb://", "name": "Red de Windows (SMB)", "icon": "globe", "builtin": True})
        if kio_worker_exists("mtp"):
            self._add({"type": "server", "url": "mtp:/", "name": "Teléfonos y cámaras", "icon": "usb", "builtin": True})
        self._add({"type": "connect", "name": "Conectar…", "icon": "plus", "tip": "Conectar al servidor (Ctrl+K)"})
        self._add({"type": "header", "name": "Etiquetas"})
        for name, col, _ in TAGS:
            self._add({"type": "tag", "name": name, "color": col})
        if cur:
            for i in range(self.count()):
                d = self.item(i).data(SIDE_ROLE)
                if d.get("type") == cur.get("type") and d.get("path") == cur.get("path") and d.get("name") == cur.get("name"):
                    self.setCurrentRow(i)

    def refresh_devices(self):
        if not self.isVisible():
            return
        devs = list_devices()
        if devs != self.devices:
            self.devices = devs
            self.rebuild()

    def sync(self, pane):
        target = None
        for i in range(self.count()):
            d = self.item(i).data(SIDE_ROLE)
            if pane.mode == "results" and pane.spec:
                t = pane.spec["type"]
                if (t == "recents" and d["type"] == "recents") or (t == "tag" and d["type"] == "tag" and d["name"] == pane.spec["tag"]):
                    target = i
            elif d.get("path") and d.get("path") == pane.path and d["type"] in ("dir", "trash", "device"):
                target = i
                break
        self.blockSignals(True)
        if target is None:
            self.clearSelection()
            self.setCurrentRow(-1)
        else:
            self.setCurrentRow(target)
        self.blockSignals(False)

    def _clicked(self, it):
        d = it.data(SIDE_ROLE)
        pane = self.win.active
        pos = self.viewport().mapFromGlobal(QCursor.pos())
        if d.get("eject") and self.itemDelegate().eject_rect(self.visualItemRect(it)).contains(QPointF(pos)):
            self.eject(d)
            return
        self.activate(d, pane)

    def activate(self, d, pane, new_tab=False):
        t = d["type"]
        if t == "recents":
            pane.show_results({"type": "recents"})
        elif t == "tag":
            pane.show_results({"type": "tag", "tag": d["name"]})
        elif t == "trash":
            os.makedirs(TRASH_FILES, exist_ok=True)
            pane.navigate(TRASH_FILES)
        elif t == "device" and not d.get("path"):
            self.mount(d, pane)
        elif t == "server":
            S.open_url(d["url"], self.win, new_tab)
            return
        elif t == "connect":
            ConnectDialog(self.win).exec()
            return
        elif d.get("path"):
            if new_tab:
                self.win.new_tab(d["path"])
            else:
                pane.navigate(d["path"])
        pane.focus_view()

    def mount(self, d, pane):
        if not d.get("dev") or not shutil.which("udisksctl"):
            QMessageBox.warning(self.win, "Montar", "No se encontró udisksctl (paquete udisks2).")
            return
        proc = QProcess(self)

        def done(code, _st):
            out = bytes(proc.readAllStandardOutput()).decode(errors="replace")
            err = bytes(proc.readAllStandardError()).decode(errors="replace")
            m = re.search(r" at (.+?)\.?\s*$", out.strip())
            if code == 0 and m:
                self.refresh_devices()
                pane.navigate(m.group(1))
            else:
                QMessageBox.warning(self.win, "No se pudo montar", err or out or "Error desconocido")
        proc.finished.connect(done)
        proc.start("udisksctl", ["mount", "-b", d["dev"]])

    def eject(self, d):
        mp = d.get("path")
        for w in S.windows:
            for tab in w.tabs():
                for p in tab.panes:
                    if mp and p.path and (p.path == mp or p.path.startswith(mp + "/")):
                        p.navigate(HOME)
        if d.get("dev") and shutil.which("udisksctl"):
            cmd = ["udisksctl", "unmount", "-b", d["dev"]] if mp else ["udisksctl", "power-off", "-b", d["dev"]]
        elif mp and shutil.which("gio"):
            cmd = ["gio", "mount", "-u", mp]
        else:
            cmd = ["umount", mp]
        r = subprocess.run(cmd, capture_output=True, text=True)
        if r.returncode != 0:
            QMessageBox.warning(self.win, "No se pudo expulsar", (r.stderr or r.stdout or "").strip() or
                                "El volumen está en uso por otra aplicación.")
        elif d.get("removable") and d.get("dev") and mp and shutil.which("udisksctl"):
            subprocess.run(["udisksctl", "power-off", "-b", d["dev"]], capture_output=True)
        self.devices = list_devices()
        self.rebuild()

    def _menu(self, pos):
        it = self.itemAt(pos)
        if not it:
            return
        d = it.data(SIDE_ROLE)
        if d["type"] == "header":
            return
        m = QMenu(self)
        pane = self.win.active
        m.addAction("Abrir", lambda: self.activate(d, pane))
        if d.get("path"):
            m.addAction("Abrir en una pestaña nueva", lambda: self.win.new_tab(d["path"]))
            m.addAction("Abrir en una ventana nueva", lambda: S.new_window([d["path"]]))
        if d["type"] == "server" and not d.get("builtin"):
            m.addSeparator()
            m.addAction("Quitar de la barra lateral", lambda: S.remove_server(d["url"]))
        if d.get("fav"):
            m.addSeparator()
            m.addAction("Quitar de la barra lateral", lambda: self.remove_favorite(d["path"]))
            m.addAction("Mover arriba", lambda: self.move_favorite(d["path"], -1))
            m.addAction("Mover abajo", lambda: self.move_favorite(d["path"], 1))
        if d["type"] == "trash":
            m.addSeparator()
            a = m.addAction("Vaciar papelera…", self.win.empty_trash)
            a.setEnabled(trash_count() > 0)
        if d["type"] == "device":
            m.addSeparator()
            if d.get("path"):
                m.addAction("Expulsar" if d.get("removable") else "Desmontar", lambda: self.eject(d))
            else:
                m.addAction("Montar", lambda: self.mount(d, pane))
        if d.get("path") and os.path.exists(d["path"]):
            m.addSeparator()
            m.addAction("Obtener información", lambda: InfoDialog.show_for(d["path"], self.win))
            m.addAction("Abrir terminal aquí", lambda: open_terminal(d["path"]))
        ruta = d.get("path")
        fichas = [("Abrir", "abrir", "#2f7bff", lambda: self.activate(d, pane)),
                  ("Pestaña", "pestana", "#8a4be8", lambda: self.win.new_tab(ruta), bool(ruta)),
                  ("Ventana", "ventana", "#e0489c", lambda: S.new_window([ruta]), bool(ruta)),
                  ("Info", "info", "#5a6478", lambda: InfoDialog.show_for(ruta, self.win), bool(ruta) and os.path.exists(ruta))]
        for a in m.actions():
            if a.text() in ("Abrir", "Abrir en una pestaña nueva", "Abrir en una ventana nueva", "Obtener información"):
                m.removeAction(a)
        menu_isla.mostrar(m, fichas, self.viewport().mapToGlobal(pos), tinta_menu(), cristal_menu)

    def add_favorite(self, path, before=None):
        fav = self.favorites()
        path = os.path.normpath(path)
        if path in fav:
            return
        fav.append(path)
        S.cfg["favorites"] = fav
        S.cfg.save()
        S.rebuild_sidebars()

    def remove_favorite(self, path):
        fav = [p for p in self.favorites() if p != path]
        S.cfg["favorites"] = fav
        S.cfg.save()
        S.rebuild_sidebars()

    def move_favorite(self, path, delta):
        fav = self.favorites()
        if path in fav:
            i = fav.index(path)
            j = max(0, min(len(fav) - 1, i + delta))
            fav.insert(j, fav.pop(i))
            S.cfg["favorites"] = fav
            S.cfg.save()
            S.rebuild_sidebars()

    def mousePressEvent(self, e):
        if e.button() == Qt.MouseButton.MiddleButton:
            it = self.itemAt(e.position().toPoint())
            if it:
                d = it.data(SIDE_ROLE)
                if d.get("path"):
                    self.win.new_tab(d["path"])
            return
        super().mousePressEvent(e)

    # arrastrar y soltar
    def _drop_target(self, pos, mime):
        it = self.itemAt(pos)
        if it:
            d = it.data(SIDE_ROLE)
            r = self.visualItemRect(it)
            near_edge = pos.y() < r.top() + 5 or pos.y() > r.bottom() - 5
            if d["type"] in ("dir", "trash", "device") and d.get("path") and not near_edge:
                return ("into", it)
        if all(u.isLocalFile() and os.path.isdir(u.toLocalFile()) for u in mime.urls()):
            return ("fav", None)
        return (None, None)

    def dragEnterEvent(self, e):
        if e.mimeData().hasUrls():
            e.acceptProposedAction()
        else:
            e.ignore()

    def dragMoveEvent(self, e):
        kind, it = self._drop_target(e.position().toPoint(), e.mimeData())
        row = self.row(it) if it else -1
        if row != self.drop_row:
            self.drop_row = row
            self.viewport().update()
        if kind:
            e.acceptProposedAction()
        else:
            e.ignore()

    def dragLeaveEvent(self, e):
        self.drop_row = -1
        self.viewport().update()

    def dropEvent(self, e):
        kind, it = self._drop_target(e.position().toPoint(), e.mimeData())
        self.drop_row = -1
        self.viewport().update()
        if kind == "into":
            S.ops.drop(e.mimeData(), e.dropAction(), it.data(SIDE_ROLE)["path"], self.win)
            e.acceptProposedAction()
        elif kind == "fav":
            for u in e.mimeData().urls():
                self.add_favorite(u.toLocalFile())
            e.setDropAction(Qt.DropAction.LinkAction)
            e.accept()


# ════════════════════════════════════════════════════════════════════ vista rápida
class ImageView(QWidget):
    def __init__(self):
        super().__init__()
        self.pm = None

    def set_pixmap(self, pm):
        self.pm = pm
        self.update()

    def paintEvent(self, e):
        if not self.pm or self.pm.isNull():
            return
        p = QPainter(self)
        p.setRenderHint(QPainter.RenderHint.SmoothPixmapTransform)
        dpr = self.pm.devicePixelRatio()
        sz = QSizeF(self.pm.width() / dpr, self.pm.height() / dpr)
        avail = QSizeF(self.width() - 24, self.height() - 24)
        if sz.width() > avail.width() or sz.height() > avail.height():
            sz = sz.scaled(avail, Qt.AspectRatioMode.KeepAspectRatio)
        x = (self.width() - sz.width()) / 2
        y = (self.height() - sz.height()) / 2
        p.drawPixmap(QRectF(x, y, sz.width(), sz.height()), self.pm, QRectF(self.pm.rect()))


class QuickLook(QWidget):
    def __init__(self, win):
        super().__init__(win, Qt.WindowType.Tool | Qt.WindowType.FramelessWindowHint)
        self.win = win
        self.path = None
        self.player = None
        self.setAttribute(Qt.WidgetAttribute.WA_TranslucentBackground)
        self.resize(860, 620)
        self.setMinimumSize(380, 280)
        v = QVBoxLayout(self)
        v.setContentsMargins(1, 1, 1, 1)
        v.setSpacing(0)
        self.head = QWidget()
        hh = QHBoxLayout(self.head)
        hh.setContentsMargins(12, 10, 12, 8)
        self.close_btn = CapButton("xmark", "Cerrar (Espacio)", size=(28, 28), icon_size=14)
        self.close_btn.clicked.connect(self.close_ql)
        hh.addWidget(self.close_btn)
        self.title = QLabel()
        f = self.title.font()
        f.setWeight(QFont.Weight.DemiBold)
        self.title.setFont(f)
        self.title.setAlignment(Qt.AlignmentFlag.AlignCenter)
        hh.addWidget(self.title, 1)
        self.open_btn = QPushButton("Abrir")
        self.open_btn.setFocusPolicy(Qt.FocusPolicy.NoFocus)
        self.open_btn.clicked.connect(lambda: self.path and S.open_file(self.path, self.win))
        hh.addWidget(self.open_btn)
        v.addWidget(self.head)
        self.head.installEventFilter(self)
        self.stack = QStackedWidget()
        v.addWidget(self.stack, 1)
        self.img = ImageView()
        self.text = QPlainTextEdit()
        self.text.setReadOnly(True)
        mono = QFontDatabase.systemFont(QFontDatabase.SystemFont.FixedFont)
        self.text.setFont(mono)
        self.text.setFocusPolicy(Qt.FocusPolicy.NoFocus)
        self.info = QWidget()
        iv = QVBoxLayout(self.info)
        iv.addStretch()
        self.big = QLabel()
        self.big.setAlignment(Qt.AlignmentFlag.AlignCenter)
        iv.addWidget(self.big)
        self.info_name = QLabel()
        self.info_name.setAlignment(Qt.AlignmentFlag.AlignCenter)
        f2 = self.info_name.font()
        f2.setPixelSize(18)
        f2.setWeight(QFont.Weight.Bold)
        self.info_name.setFont(f2)
        iv.addWidget(self.info_name)
        self.info_sub = QLabel()
        self.info_sub.setObjectName("Secondary")
        self.info_sub.setAlignment(Qt.AlignmentFlag.AlignCenter)
        iv.addWidget(self.info_sub)
        iv.addStretch()
        for w in (self.img, self.text, self.info):
            self.stack.addWidget(w)
        self.video_box = None
        if HAVE_MM:
            self.video_box = QWidget()
            vb = QVBoxLayout(self.video_box)
            vb.setContentsMargins(10, 0, 10, 10)
            self.video = QVideoWidget()
            vb.addWidget(self.video, 1)
            ctl = QHBoxLayout()
            self.play_btn = CapButton("pause", "Reproducir/Pausa", size=(30, 28), icon_size=14)
            self.play_btn.clicked.connect(self._toggle_play)
            self.seek = QSlider(Qt.Orientation.Horizontal)
            self.seek.setFocusPolicy(Qt.FocusPolicy.NoFocus)
            self.seek.sliderMoved.connect(lambda v: self.player and self.player.setPosition(v))
            ctl.addWidget(self.play_btn)
            ctl.addWidget(self.seek, 1)
            vb.addLayout(ctl)
            self.stack.addWidget(self.video_box)
        S.cache.updated.connect(self._cache_updated)
        self._drag = None
        self._bt = QTimer(self, singleShot=True, interval=40, timeout=self.update_blur)

    def update_blur(self):
        if S.kwin and S.kwin.ok and self.windowHandle() is not None:
            S.kwin.apply(self.windowHandle(), self.rect(), 16, S.theme.is_glass)

    def showEvent(self, e):
        super().showEvent(e)
        self._bt.start()

    def resizeEvent(self, e):
        super().resizeEvent(e)
        self._bt.start()

    def paintEvent(self, e):
        th = S.theme
        p = QPainter(self)
        p.setRenderHint(AA)
        r = QRectF(self.rect()).adjusted(.5, .5, -.5, -.5)
        p.setBrush(th.content if th.is_glass else th.opaque(th.content))
        p.setPen(QPen(th.window_border, 1))
        p.drawRoundedRect(r, 16, 16)
        if th.is_glass:
            p.setBrush(Qt.BrushStyle.NoBrush)
            p.setPen(QPen(th.edge, 1))
            p.setOpacity(0.7)
            p.drawRoundedRect(r.adjusted(1, 1, -1, -1), 15, 15)

    def eventFilter(self, obj, ev):
        if obj is self.head and ev.type() == QEvent.Type.MouseButtonPress and ev.button() == Qt.MouseButton.LeftButton:
            if self.windowHandle():
                self.windowHandle().startSystemMove()
            return True
        return False

    def _cache_updated(self, key):
        if key == self.path and self.isVisible():
            self.show_path(self.path, keep_media=True)

    def _stop_media(self):
        if self.player:
            self.player.stop()

    def _toggle_play(self):
        if not self.player:
            return
        if self.player.playbackState() == QMediaPlayer.PlaybackState.PlayingState:
            self.player.pause()
            self.play_btn.setIcon(S.icons.sym("play"))
        else:
            self.player.play()
            self.play_btn.setIcon(S.icons.sym("pause"))

    def show_path(self, path, keep_media=False):
        if not keep_media:
            self._stop_media()
        self.path = path
        if not path:
            return
        info = QFileInfo(path)
        self.title.setText(info.fileName() or display_name(path))
        dpr = self.devicePixelRatioF()
        if info.isDir():
            self.open_btn.setText("Abrir")
            self._info(S.icons.folder_for(path), info, "Carpeta")
            return
        m = S.icons.mime(path)
        mn = m.name()
        apps = S.apps.for_mime(m)
        self.open_btn.setText(f"Abrir con {apps[0]['name']}" if apps else "Abrir")
        if mn.startswith("image/") or mn == "application/pdf":
            img = S.cache.get("ql", path, info.lastModified().toSecsSinceEpoch(), partial(make_thumb, path, mn, 2048, False))
            if isinstance(img, QImage) and not img.isNull():
                pm = QPixmap.fromImage(img)
                self.img.set_pixmap(pm)
                self.stack.setCurrentWidget(self.img)
                return
            if img is None:
                t = S.icons.for_path(path, False, True, info.lastModified().toSecsSinceEpoch())
                self.img.set_pixmap(t.pixmap(QSize(256, 256), dpr))
                self.stack.setCurrentWidget(self.img)
                return
        if HAVE_MM and (mn.startswith("video/") or mn.startswith("audio/")):
            if not keep_media:
                if self.player is None:
                    self.player = QMediaPlayer(self)
                    self.audio = QAudioOutput(self)
                    self.player.setAudioOutput(self.audio)
                    self.player.setVideoOutput(self.video)
                    self.player.durationChanged.connect(lambda d: self.seek.setRange(0, d))
                    self.player.positionChanged.connect(lambda p_: (not self.seek.isSliderDown()) and self.seek.setValue(p_))
                self.player.setSource(QUrl.fromLocalFile(path))
                self.player.play()
                self.play_btn.setIcon(S.icons.sym("pause"))
            self.stack.setCurrentWidget(self.video_box)
            return
        if m.inherits("text/plain") or mn.startswith("text/") or mn in ("application/json", "application/xml",
                                                                        "application/x-shellscript", "application/javascript",
                                                                        "application/x-yaml", "application/toml"):
            try:
                with open(path, "rb") as f:
                    data = f.read(512 * 1024)
                self.text.setPlainText(data.decode("utf-8", errors="replace"))
                self.stack.setCurrentWidget(self.text)
                return
            except OSError:
                pass
        self._info(S.icons.for_path(path, False, True, info.lastModified().toSecsSinceEpoch()), info, m.comment())

    def _info(self, icon, info, kind):
        self.big.setPixmap(icon.pixmap(QSize(160, 160), self.devicePixelRatioF()))
        self.info_name.setText(info.fileName() or display_name(info.absoluteFilePath()))
        size = "" if info.isDir() else f" — {human_size(info.size())}"
        self.info_sub.setText(f"{kind}{size}\nModificado: {fmt_date(info.lastModified())}")
        self.stack.setCurrentWidget(self.info)

    def keyPressEvent(self, e):
        k = e.key()
        if k in (Qt.Key.Key_Space, Qt.Key.Key_Escape):
            self.close_ql()
        elif k in (Qt.Key.Key_Up, Qt.Key.Key_Down, Qt.Key.Key_Left, Qt.Key.Key_Right):
            v = self.win.active.current_view()
            ev = QKeyEvent(e.type(), e.key(), e.modifiers(), e.text())
            QApplication.sendEvent(v, ev)
        else:
            super().keyPressEvent(e)

    def close_ql(self):
        self._stop_media()
        self.hide()
        self.win.activateWindow()
        self.win.active.focus_view()

    def closeEvent(self, e):
        self._stop_media()
        super().closeEvent(e)


# ════════════════════════════════════════════════════════════════════ diálogos
class InfoDialog(QDialog):
    _open = {}

    @classmethod
    def show_for(cls, path, parent):
        d = cls._open.get(path)
        if d is not None:
            try:
                d.raise_()
                d.activateWindow()
                return
            except RuntimeError:
                pass
        d = InfoDialog(path, parent)
        cls._open[path] = d
        d.show()

    def __init__(self, path, parent):
        super().__init__(parent)
        self.path = path
        self.setAttribute(Qt.WidgetAttribute.WA_DeleteOnClose)
        self.destroyed.connect(lambda *_: InfoDialog._open.pop(path, None))
        info = QFileInfo(path)
        self.setWindowTitle(f"Información de {info.fileName() or display_name(path)}")
        self.setMinimumWidth(380)
        outer = QVBoxLayout(self)
        outer.setContentsMargins(0, 0, 0, 0)
        sa = QScrollArea()
        sa.setWidgetResizable(True)
        outer.addWidget(sa)
        body = QWidget()
        sa.setWidget(body)
        v = QVBoxLayout(body)
        v.setContentsMargins(20, 18, 20, 18)
        v.setSpacing(8)
        top = QHBoxLayout()
        ic = QLabel()
        ic.setPixmap(S.icons.for_path(path, info.isDir(), True, info.lastModified().toSecsSinceEpoch())
                     .pixmap(QSize(64, 64), self.devicePixelRatioF()))
        top.addWidget(ic)
        tv = QVBoxLayout()
        nm = QLabel(info.fileName() or display_name(path))
        f = nm.font()
        f.setPixelSize(15)
        f.setWeight(QFont.Weight.Bold)
        nm.setFont(f)
        nm.setWordWrap(True)
        tv.addWidget(nm)
        self.size_top = QLabel()
        self.size_top.setObjectName("Secondary")
        tv.addWidget(self.size_top)
        mod = QLabel(f"Modificado: {fmt_date(info.lastModified())}")
        mod.setObjectName("Secondary")
        tv.addWidget(mod)
        top.addLayout(tv, 1)
        v.addLayout(top)
        v.addWidget(TagRow([path], self))

        def section(title):
            lab = QLabel(title)
            lab.setObjectName("Section")
            v.addSpacing(6)
            v.addWidget(lab)
            g = QGridLayout()
            g.setHorizontalSpacing(12)
            g.setVerticalSpacing(5)
            v.addLayout(g)
            return g

        def row(g, k, val):
            r = g.rowCount()
            a = QLabel(k)
            a.setObjectName("Secondary")
            a.setAlignment(Qt.AlignmentFlag.AlignRight | Qt.AlignmentFlag.AlignTop)
            g.addWidget(a, r, 0)
            if isinstance(val, QWidget):
                g.addWidget(val, r, 1)
                return val
            b = QLabel(val)
            b.setWordWrap(True)
            b.setTextInteractionFlags(Qt.TextInteractionFlag.TextSelectableByMouse)
            g.addWidget(b, r, 1)
            return b

        g = section("General")
        mime = None if info.isDir() else S.icons.mime(path)
        row(g, "Tipo:", "Carpeta" if info.isDir() else f"{mime.comment()} ({mime.name()})")
        self.size_lbl = row(g, "Tamaño:", "Calculando…" if info.isDir() else
                            f"{human_size(info.size())} ({info.size():,} bytes)".replace(",", "."))
        row(g, "Ubicación:", tilde(os.path.dirname(path)))
        if info.birthTime().isValid():
            row(g, "Creado:", fmt_date(info.birthTime()))
        row(g, "Modificado:", fmt_date(info.lastModified()))
        if info.isSymLink():
            row(g, "Enlace a:", info.symLinkTarget())
        try:
            sv = QStorageInfo(path)
            row(g, "Volumen:", f"{sv.displayName()} — {human_size(sv.bytesAvailable())} disponibles")
        except Exception:
            pass
        if info.isDir():
            self.size_top.setText("Calculando…")
            S.cache.updated.connect(self._du)
            self._du_v = S.cache.get("du", path, info.lastModified().toSecsSinceEpoch(), partial(dir_usage, path))
            if self._du_v:
                self._du(path)
        else:
            self.size_top.setText(human_size(info.size()))

        g = section("Nombre y extensión")
        self.name_edit = QLineEdit(info.fileName())
        self.name_edit.editingFinished.connect(self._rename)
        row(g, "Nombre:", self.name_edit)

        if mime is not None:
            g = section("Abrir con")
            self.apps = S.apps.for_mime(mime)
            cb = QComboBox()
            for a in self.apps:
                cb.addItem(S.apps.icon(a), a["name"])
            row(g, "Aplicación:", cb)
            b = QPushButton("Usar para todos")
            b.setToolTip(f"Abrir siempre los documentos de tipo «{mime.comment()}» con esta aplicación")
            b.clicked.connect(lambda: self.apps and S.apps.set_default(self.apps[cb.currentIndex()]["id"], mime.name()))
            row(g, "", b)
            cb.setEnabled(bool(self.apps))

        g = section("Compartir y permisos")
        try:
            st = os.lstat(path)
            owner = pwd.getpwuid(st.st_uid).pw_name
            group = grp.getgrgid(st.st_gid).gr_name
        except (OSError, KeyError):
            st, owner, group = None, "?", "?"
        mine = st is not None and (st.st_uid == os.getuid() or os.getuid() == 0)
        self.combos = []
        for label, shift in ((f"{owner} (propietario)", 6), (f"{group} (grupo)", 3), ("Todos", 0)):
            cb = QComboBox()
            cb.addItems(["Lectura y escritura", "Solo lectura", "Solo escritura", "Sin acceso"])
            if st:
                bits = (st.st_mode >> shift) & 0o6
                cb.setCurrentIndex({6: 0, 4: 1, 2: 2, 0: 3}[bits])
            cb.setEnabled(mine)
            cb.currentIndexChanged.connect(partial(self._perm, shift))
            row(g, label + ":", cb)
        if st and not info.isDir():
            self.exe = QCheckBox("Permitir ejecutar como programa")
            self.exe.setChecked(bool(st.st_mode & stat.S_IXUSR))
            self.exe.setEnabled(mine)
            self.exe.toggled.connect(self._exe)
            row(g, "", self.exe)
        if not mine:
            n = QLabel("Solo el propietario puede cambiar los permisos.")
            n.setObjectName("Secondary")
            row(g, "", n)
        v.addStretch(1)
        self.resize(400, 620)

    def _du(self, key):
        if key != self.path:
            return
        val = S.cache.values.get(("du", key))
        if val and val[1]:
            total, n = val[1]
            txt = f"{human_size(total)} en disco ({n} elementos)"
            try:
                self.size_lbl.setText(txt)
                self.size_top.setText(txt)
            except RuntimeError:
                pass

    def _rename(self):
        new = self.name_edit.text().strip()
        if new and new != os.path.basename(self.path):
            win = self.parent()
            if isinstance(win, MainWindow):
                win.active.commit_rename(self.path, new)
                self.path = os.path.join(os.path.dirname(self.path), new)

    def _perm(self, shift, i):
        bits = {0: 6, 1: 4, 2: 2, 3: 0}[i]
        try:
            mode = os.stat(self.path).st_mode
            mode = (mode & ~(0o6 << shift)) | (bits << shift)
            os.chmod(self.path, stat.S_IMODE(mode))
        except OSError as e:
            QMessageBox.warning(self, "Permisos", str(e))

    def _exe(self, on):
        try:
            mode = stat.S_IMODE(os.stat(self.path).st_mode)
            if on:
                mode |= (mode & 0o444) >> 2
            else:
                mode &= ~0o111
            os.chmod(self.path, mode)
        except OSError as e:
            QMessageBox.warning(self, "Permisos", str(e))


class AppChooser(QDialog):
    def __init__(self, paths, parent):
        super().__init__(parent)
        self.paths = paths
        self.setWindowTitle("Abrir con")
        self.resize(420, 520)
        v = QVBoxLayout(self)
        v.addWidget(QLabel(f"Elige una aplicación para abrir “{os.path.basename(paths[0])}”:"))
        self.filter = QLineEdit()
        self.filter.setPlaceholderText("Buscar aplicación")
        v.addWidget(self.filter)
        self.list = QListWidget()
        self.list.setIconSize(QSize(24, 24))
        v.addWidget(self.list, 1)
        self.always = QCheckBox("Usar siempre esta aplicación para este tipo de archivo")
        v.addWidget(self.always)
        bb = QDialogButtonBox(QDialogButtonBox.StandardButton.Cancel | QDialogButtonBox.StandardButton.Open)
        bb.button(QDialogButtonBox.StandardButton.Open).setText("Abrir")
        bb.button(QDialogButtonBox.StandardButton.Cancel).setText("Cancelar")
        bb.accepted.connect(self._go)
        bb.rejected.connect(self.reject)
        v.addWidget(bb)
        self.mime = S.icons.mime(paths[0])
        rec = S.apps.for_mime(self.mime)
        rec_ids = {a["id"] for a in rec}
        self.apps = rec + [a for a in S.apps.all_apps() if a["id"] not in rec_ids]
        for a in self.apps:
            it = QListWidgetItem(S.apps.icon(a), a["name"] + ("  — recomendada" if a["id"] in rec_ids else ""))
            it.setData(PATH_ROLE, a["id"])
            self.list.addItem(it)
        self.list.setCurrentRow(0)
        self.list.itemDoubleClicked.connect(lambda *_: self._go())
        self.filter.textChanged.connect(self._filter)

    def _filter(self, t):
        t = norm(t)
        for i in range(self.list.count()):
            it = self.list.item(i)
            it.setHidden(bool(t) and t not in norm(it.text()))

    def _go(self):
        it = self.list.currentItem()
        if not it:
            return
        app = S.apps.apps.get(it.data(PATH_ROLE))
        if app:
            if self.always.isChecked():
                S.apps.set_default(app["id"], self.mime.name())
            S.apps.launch(app, self.paths)
        self.accept()


class GoToDialog(QDialog):
    def __init__(self, win):
        super().__init__(win)
        self.win = win
        self.setWindowTitle("Ir a la carpeta")
        self.setMinimumWidth(460)
        v = QVBoxLayout(self)
        v.setContentsMargins(20, 18, 20, 14)
        v.addWidget(QLabel("Ir a la carpeta:"))
        self.edit = QLineEdit(tilde(win.active.path or HOME) + "/")
        self.edit.setPlaceholderText("Ruta (~/Documentos) o dirección de red (smb://servidor/carpeta)")
        comp = QCompleter(self)
        fsm = QFileSystemModel(comp)
        fsm.setRootPath("/")
        fsm.setFilter(QDir.Filter.AllDirs | QDir.Filter.NoDotAndDotDot | QDir.Filter.Hidden)
        comp.setModel(fsm)
        comp.setCaseSensitivity(Qt.CaseSensitivity.CaseInsensitive)
        self.edit.setCompleter(comp)
        v.addWidget(self.edit)
        bb = QDialogButtonBox(QDialogButtonBox.StandardButton.Cancel | QDialogButtonBox.StandardButton.Ok)
        bb.button(QDialogButtonBox.StandardButton.Ok).setText("Ir")
        bb.button(QDialogButtonBox.StandardButton.Cancel).setText("Cancelar")
        bb.accepted.connect(self._go)
        bb.rejected.connect(self.reject)
        v.addWidget(bb)

    def _go(self):
        text = self.edit.text().strip()
        if is_url(text):
            self.accept()
            S.open_url(text, self.win)
            return
        p = to_path(text or "~")
        if os.path.lexists(p):
            self.win.active.navigate(p)
            self.accept()
        else:
            QMessageBox.warning(self, "Ir a la carpeta", "No se puede encontrar la carpeta.")


class PrefsDialog(QDialog):
    def __init__(self, win):
        super().__init__(win)
        self.setWindowTitle("Preferencias")
        self.setMinimumWidth(480)
        c = S.cfg
        v = QVBoxLayout(self)
        v.setContentsMargins(22, 18, 22, 16)
        v.setSpacing(8)

        def sect(t):
            lab = QLabel(t)
            lab.setObjectName("Section")
            v.addSpacing(6)
            v.addWidget(lab)

        sect("Apariencia")
        g = QGridLayout()
        g.addWidget(QLabel("Tema:"), 0, 0)
        self.theme = QComboBox()
        self.theme.addItems(["Automático (según KDE)", "Claro", "Oscuro"])
        self.theme.setCurrentIndex(["auto", "claro", "oscuro"].index(c["theme"]) if c["theme"] in ("auto", "claro", "oscuro") else 0)
        self.theme.currentIndexChanged.connect(lambda i: self._set("theme", ["auto", "claro", "oscuro"][i], True))
        g.addWidget(self.theme, 0, 1)
        g.addWidget(QLabel("Color de acento:"), 1, 0)
        acc = QHBoxLayout()
        acc.setSpacing(4)
        grp_ = QButtonGroup(self)
        for key, name, col in ACCENTS:
            b = QToolButton()
            b.setCheckable(True)
            b.setToolTip(name)
            b.setFixedSize(24, 24)
            color = col or S.sys_palette.color(QPalette.ColorRole.Highlight).name()
            b.setStyleSheet(f"QToolButton{{background:{color};border-radius:9px;border:2px solid transparent;margin:1px}}"
                            f"QToolButton:checked{{border:2px solid {css(S.theme.text)};}}")
            b.setChecked(c["accent"] == key)
            b.clicked.connect(partial(self._set, "accent", key, True))
            grp_.addButton(b)
            acc.addWidget(b)
        acc.addStretch()
        g.addLayout(acc, 1, 1)
        g.addWidget(QLabel("Opacidad del vidrio:"), 2, 0)
        sl = QSlider(Qt.Orientation.Horizontal)
        sl.setRange(20, 100)
        sl.setValue(c["glass"] if isinstance(c["glass"], int) else cristal_glass_default())
        sl.setToolTip("Por defecto usa el mismo valor que la app Configuración")
        sl.valueChanged.connect(lambda val: self._set("glass", int(val), True))
        g.addWidget(sl, 2, 1)
        g.addWidget(QLabel("Iconos de documentos:"), 3, 0)
        di = QComboBox()
        di.addItems(["Tema de iconos del sistema", "Estilo macOS (página con extensión)"])
        di.setCurrentIndex(0 if c["doc_icons"] == "tema" else 1)
        di.currentIndexChanged.connect(lambda i: self._set("doc_icons", "tema" if i == 0 else "mac", True))
        g.addWidget(di, 3, 1)
        v.addLayout(g)
        bl = QCheckBox("Vidrio con desenfoque de KWin (como Configuración)")
        bl.setChecked(bool(c["blur"]))
        bl.toggled.connect(lambda on: self._set("blur", on, True))
        v.addWidget(bl)
        tb = QCheckBox("Usar la barra de título del sistema (KWin) — requiere reiniciar la app")
        tb.setChecked(c["native_titlebar"])
        tb.toggled.connect(lambda on: self._set("native_titlebar", on))
        v.addWidget(tb)
        if S.kwin and S.kwin.ok and S.kwin.blur_loaded():
            msg = "Desenfoque activo: KWin difumina lo que hay detrás de la ventana."
        elif S.kwin and S.kwin.ok:
            msg = "El efecto «Desenfoque» de KWin está desactivado. Actívalo en Configuración → Efectos de escritorio."
        else:
            msg = "Desenfoque no disponible: " + ((S.kwin.reason if S.kwin else "") or "se necesita KDE Plasma.")
        note = QLabel(msg)
        note.setWordWrap(True)
        note.setObjectName("Secondary")
        v.addWidget(note)

        sect("Comportamiento")
        for key, text in (("single_click", "Abrir los elementos con un solo clic"),
                          ("show_hidden", "Mostrar archivos ocultos"),
                          ("thumbnails", "Mostrar miniaturas de imágenes, vídeos, música y PDF"),
                          ("warn_ext", "Avisar antes de cambiar una extensión"),
                          ("warn_empty_trash", "Avisar antes de vaciar la papelera")):
            cb = QCheckBox(text)
            cb.setChecked(bool(c[key]))
            cb.toggled.connect(partial(self._toggle, key))
            v.addWidget(cb)
        h = QHBoxLayout()
        h.addWidget(QLabel("Las ventanas nuevas muestran:"))
        nw = QComboBox()
        opts = [("home", "Carpeta personal"), ("desktop", "Escritorio"), ("documents", "Documentos"),
                ("downloads", "Descargas"), ("recents", "Recientes")]
        for k, t in opts:
            nw.addItem(t, k)
        nw.setCurrentIndex(max(0, [k for k, _ in opts].index(c["new_window_path"]) if c["new_window_path"] in [k for k, _ in opts] else 0))
        nw.currentIndexChanged.connect(lambda i: self._set("new_window_path", opts[i][0]))
        h.addWidget(nw, 1)
        v.addLayout(h)

        sect("Sistema")
        b = QPushButton("Usar como gestor de archivos predeterminado")
        b.clicked.connect(self._default)
        v.addWidget(b)
        bb = QDialogButtonBox(QDialogButtonBox.StandardButton.Close)
        bb.button(QDialogButtonBox.StandardButton.Close).setText("Cerrar")
        bb.rejected.connect(self.accept)
        v.addWidget(bb)

    def _set(self, k, val, theme=False, *a):
        S.cfg[k] = val
        S.cfg.save()
        if k == "doc_icons":
            S.icons.mime_icons.clear()
        if theme:
            S.apply_theme()
        S.repaint_views()

    def _toggle(self, key, on):
        S.cfg[key] = on
        S.cfg.save()
        if key == "show_hidden":
            S.apply_hidden()
        if key == "thumbnails":
            S.cache.clear()
        S.repaint_views()

    def _default(self):
        ok = S.set_default_fm()
        QMessageBox.information(self, "Gestor predeterminado",
                                "Hecho. Las carpetas se abrirán con Archivos." if ok else
                                "No se pudo cambiar (¿está instalado xdg-utils?).")


SHORTCUTS_HELP = [
    ("Navegación", [("Atrás / Adelante", "Alt+← / Alt+→ (o Retroceso)"), ("Carpeta contenedora", "Alt+↑ / Ctrl+↑"),
                    ("Abrir", "Intro / Ctrl+↓ / doble clic"), ("Ir a la carpeta", "Ctrl+L / Ctrl+Mayús+G"),
                    ("Carpeta personal", "Ctrl+Mayús+H"), ("Buscar", "Ctrl+F")]),
    ("Archivos", [("Nueva carpeta", "Ctrl+Mayús+N"), ("Nuevo documento de texto", "Ctrl+Alt+N"), ("Renombrar", "F2"),
                  ("Copiar / Cortar / Pegar", "Ctrl+C / Ctrl+X / Ctrl+V"), ("Duplicar", "Ctrl+D"),
                  ("Mover a la papelera", "Supr"), ("Eliminar inmediatamente", "Mayús+Supr"), ("Deshacer", "Ctrl+Z"),
                  ("Obtener información", "Ctrl+I / Alt+Intro"), ("Vista rápida", "Espacio"), ("Copiar ruta", "Ctrl+Alt+C")]),
    ("Vista", [("Iconos / Lista / Columnas", "Ctrl+1 / Ctrl+2 / Ctrl+3"), ("Mostrar ocultos", "Ctrl+H"),
               ("Dividir vista", "F3"), ("Terminal integrada", "F4"), ("Abrir en Terminal", "Mayús+F4"),
               ("Actualizar", "F5"), ("Panel de previsualización", "F11"), ("Conectar al servidor", "Ctrl+K"),
               ("Barra lateral", "Ctrl+Alt+S"), ("Tamaño de iconos", "Ctrl++ / Ctrl+-")]),
    ("Pestañas y ventanas", [("Nueva pestaña / cerrar", "Ctrl+T / Ctrl+W"), ("Siguiente / anterior", "Ctrl+Tab / Ctrl+Mayús+Tab"),
                             ("Nueva ventana", "Ctrl+N"), ("Abrir carpeta en pestaña", "clic central"), ("Preferencias", "Ctrl+,")]),
]


class ShortcutsDialog(QDialog):
    def __init__(self, win):
        super().__init__(win)
        self.setWindowTitle("Atajos de teclado")
        self.resize(520, 600)
        outer = QVBoxLayout(self)
        sa = QScrollArea()
        sa.setWidgetResizable(True)
        outer.addWidget(sa)
        body = QWidget()
        sa.setWidget(body)
        g = QGridLayout(body)
        g.setContentsMargins(18, 14, 18, 14)
        r = 0
        for sec, items in SHORTCUTS_HELP:
            lab = QLabel(sec)
            lab.setObjectName("Section")
            g.addWidget(lab, r, 0, 1, 2)
            r += 1
            for a, b in items:
                g.addWidget(QLabel(a), r, 0)
                kb = QLabel(b)
                kb.setObjectName("Secondary")
                g.addWidget(kb, r, 1)
                r += 1
            g.setRowMinimumHeight(r, 10)
            r += 1


# ════════════════════════════════════════════════════════════════════ ventana principal
class WindowFrame(QWidget):
    def __init__(self, win):
        super().__init__(win)
        self.win = win

    def paintEvent(self, e):
        th = S.theme
        p = QPainter(self)
        p.setRenderHint(AA)
        rad = self.win.radius()
        r = QRectF(self.rect()).adjusted(.5, .5, -.5, -.5)
        p.setBrush(th.content)
        p.setPen(QPen(th.window_border, 1) if rad else Qt.PenStyle.NoPen)
        p.drawRoundedRect(r, rad, rad)
        if rad and (th.dark or th.is_glass):
            # reflejo interior, como en Configuración (Theme.edge al 70 %)
            p.setBrush(Qt.BrushStyle.NoBrush)
            p.setOpacity(0.7 if th.is_glass else 1.0)
            p.setPen(QPen(th.edge if th.is_glass else th.inner_border, 1))
            p.drawRoundedRect(r.adjusted(1, 1, -1, -1), rad - 1, rad - 1)
            p.setOpacity(1.0)
        sp = self.win.side_panel
        if self.win.side_wrap.isVisible() and not th.is_glass:
            tl = sp.mapTo(self, QPoint(0, 0))
            sr = QRectF(tl.x(), tl.y(), sp.width(), sp.height())
            p.setBrush(Qt.BrushStyle.NoBrush)
            n = 9
            for i in range(1, n):
                a = int(th.shadow * 0.35 * (1 - i / n) ** 2)
                p.setPen(QPen(QColor(0, 0, 0, a), 1))
                p.drawRoundedRect(sr.adjusted(-i, -i + 2, i, i + 2), 15 + i, 15 + i)


class Toolbar(QWidget):
    def __init__(self, win):
        super().__init__()
        self.win = win
        self.setFixedHeight(56)
        h = QHBoxLayout(self)
        h.setContentsMargins(12, 9, 12, 7)
        h.setSpacing(10)
        nav = Capsule()
        self.back = nav.add(NavButton(False, "Atrás (Alt+←)"))
        self.fwd = nav.add(NavButton(True, "Adelante (Alt+→)"))
        self.back.clicked.connect(lambda: win.active.go_back())
        self.fwd.clicked.connect(lambda: win.active.go_forward())
        h.addWidget(nav)
        self.title = QLabel()
        self.title.setObjectName("Title")
        self.title.setMinimumWidth(40)
        self.title.setSizePolicy(QSizePolicy.Policy.Ignored, QSizePolicy.Policy.Preferred)
        h.addWidget(self.title, 1)
        views = Capsule()
        self.vbtn = {}
        self.vgroup = QButtonGroup(self)
        for mode, sym, tip in (("icons", "grid", "Iconos (Ctrl+1)"), ("list", "list", "Lista (Ctrl+2)"),
                               ("columns", "columns", "Columnas (Ctrl+3)")):
            b = views.add(CapButton(sym, tip, checkable=True))
            self.vgroup.addButton(b)
            b.clicked.connect(partial(win.set_view_mode, mode))
            self.vbtn[mode] = b
        h.addWidget(views)
        acts = Capsule()
        self.tagbtn = acts.add(CapButton("tag", "Etiquetas"))
        self.tagbtn.clicked.connect(self._tags)
        self.more = acts.add(CapButton("ellipsis", "Más opciones"))
        self.more_menu = QMenu(self)
        self.more_menu.aboutToShow.connect(lambda: win.fill_action_menu(self.more_menu))
        self.more.setMenu(self.more_menu)
        self.more.setPopupMode(QToolButton.ToolButtonPopupMode.InstantPopup)
        h.addWidget(acts)
        sc = Capsule()
        sc.lay.setContentsMargins(11, 2, 6, 2)
        ic = QLabel()
        ic.setPixmap(S.icons.sym("search", "secondary").pixmap(QSize(16, 16), self.devicePixelRatioF()))
        self.search_icon = ic
        sc.add(ic)
        self.search = SearchField(win)
        sc.add(self.search)
        h.addWidget(sc)
        for w in (self, self.title):
            w.installEventFilter(self)

    def _tags(self):
        paths = self.win.active.selected_paths()
        m = QMenu(self)
        if not paths:
            a = m.addAction("Selecciona elementos para etiquetarlos")
            a.setEnabled(False)
        else:
            wa = QWidgetAction(m)
            wa.setDefaultWidget(TagRow(paths, m))
            m.addAction(wa)
        m.exec(self.tagbtn.mapToGlobal(QPoint(0, self.tagbtn.height() + 6)))

    def eventFilter(self, obj, ev):
        t = ev.type()
        if t == QEvent.Type.MouseButtonDblClick and ev.button() == Qt.MouseButton.LeftButton:
            self.win.toggle_maximize()
            return True
        if t == QEvent.Type.MouseButtonPress and ev.button() == Qt.MouseButton.LeftButton and not self.win.native:
            if self.win.windowHandle():
                self.win.windowHandle().startSystemMove()
            return True
        return False


class SearchField(QLineEdit):
    def __init__(self, win):
        super().__init__()
        self.win = win
        self.setObjectName("SearchField")
        self.setPlaceholderText("Buscar")
        self.setClearButtonEnabled(True)
        self.setFixedWidth(190)
        self.setFixedHeight(26)
        self._t = QTimer(self, singleShot=True, interval=160, timeout=lambda: win.active.set_filter(self.text()))
        self.textEdited.connect(self._edited)
        self.returnPressed.connect(self._submit)

    def _edited(self, t):
        pane = self.win.active
        if not t and pane.mode == "results" and pane.spec and pane.spec["type"] == "search":
            pane.navigate(pane.path, push=False)
            return
        self._t.start()

    def _submit(self):
        t = self.text().strip()
        pane = self.win.active
        if t:
            root = pane.spec["root"] if (pane.mode == "results" and pane.spec and pane.spec.get("root")) else pane.path
            pane.show_results({"type": "search", "query": t, "root": root})

    def keyPressEvent(self, e):
        if e.key() == Qt.Key.Key_Escape:
            self.win.clear_search()
            self.win.active.focus_view()
            return
        if e.key() == Qt.Key.Key_Down:
            self.win.active.focus_view()
            return
        super().keyPressEvent(e)


class MainWindow(QWidget):
    SHADOW = 14
    GRIP = 6   # margen transparente (sin sombra) para redimensionar en modo vidrio

    def margin(self):
        if self.native:
            return 0
        return self.GRIP if S.theme.is_glass else self.SHADOW

    def __init__(self, paths=None):
        super().__init__()
        self.native = bool(S.cfg["native_titlebar"])
        self.ql = None
        self.setWindowTitle(APP_NAME)
        self.setWindowIcon(S.app_icon)
        self.setAttribute(Qt.WidgetAttribute.WA_TranslucentBackground)
        if not self.native:
            self.setWindowFlags(Qt.WindowType.Window | Qt.WindowType.FramelessWindowHint)
            self.setMouseTracking(True)
        self._blur_timer = QTimer(self, singleShot=True, interval=40, timeout=self.update_blur)
        self.outer = QVBoxLayout(self)
        self.outer.setSpacing(0)
        self.frame = WindowFrame(self)
        self.outer.addWidget(self.frame)
        self._margins()

        h = QHBoxLayout(self.frame)
        h.setContentsMargins(0, 0, 0, 0)
        h.setSpacing(0)
        self.splitter = QSplitter(Qt.Orientation.Horizontal)
        self.splitter.setHandleWidth(6)
        self.splitter.setChildrenCollapsible(False)
        h.addWidget(self.splitter)

        # barra lateral flotante
        self.side_wrap = QWidget()
        sw = QVBoxLayout(self.side_wrap)
        sw.setContentsMargins(9, 9, 0, 9)
        self.side_panel = QFrame()
        self.side_panel.setObjectName("SidePanel")
        sp = QVBoxLayout(self.side_panel)
        sp.setContentsMargins(0, 0, 0, 6)
        sp.setSpacing(0)
        top = QWidget()
        top.setFixedHeight(44 if not self.native else 8)
        th_ = QHBoxLayout(top)
        th_.setContentsMargins(14, 8, 10, 0)
        if not self.native:
            self.lights = TrafficLights(self)
            th_.addWidget(self.lights, 0, Qt.AlignmentFlag.AlignVCenter)
            top.installEventFilter(self)
        th_.addStretch()
        self.side_top = top
        sp.addWidget(top)
        self.sidebar = Sidebar(self)
        sp.addWidget(self.sidebar, 1)
        sw.addWidget(self.side_panel)
        self.side_wrap.setMinimumWidth(150)
        self.side_wrap.setMaximumWidth(400)
        self.splitter.addWidget(self.side_wrap)

        # zona derecha
        right = QWidget()
        rv = QVBoxLayout(right)
        rv.setContentsMargins(0, 0, 0, 0)
        rv.setSpacing(0)
        self.toolbar = Toolbar(self)
        rv.addWidget(self.toolbar)
        tbw = QWidget()
        tbl = QHBoxLayout(tbw)
        tbl.setContentsMargins(10, 0, 10, 4)
        self.tabbar = QTabBar()
        self.tabbar.setObjectName("Tabs")
        self.tabbar.setExpanding(True)
        self.tabbar.setTabsClosable(False)
        self.tabbar.setMovable(True)
        self.tabbar.setDocumentMode(True)
        self.tabbar.setDrawBase(False)
        self.tabbar.setElideMode(Qt.TextElideMode.ElideMiddle)
        self.tabbar.setFocusPolicy(Qt.FocusPolicy.NoFocus)
        self.tabbar.setChangeCurrentOnDrag(True)
        self.tabbar.setAcceptDrops(True)
        self.tabbar.tabCloseRequested.connect(self.close_tab)
        self.tabbar.currentChanged.connect(self._tab_changed)
        self.tabbar.tabBarDoubleClicked.connect(lambda i: i < 0 and self.new_tab(self.active.path))
        tbl.addWidget(self.tabbar)
        tbl.addWidget(btn_newtab := CapButton("plus", "Nueva pestaña (Ctrl+T)", size=(28, 26), icon_size=14))
        btn_newtab.clicked.connect(lambda: self.new_tab(self.active.path))
        self.tabwrap = tbw
        rv.addWidget(tbw)
        self.content_split = QSplitter(Qt.Orientation.Horizontal)
        self.content_split.setHandleWidth(1)
        self.tabstack = QStackedWidget()
        self.content_split.addWidget(self.tabstack)
        self.preview = PreviewWidget()
        self.preview.setMaximumWidth(380)
        self.content_split.addWidget(self.preview)
        self.content_split.setStretchFactor(0, 1)
        self.vsplit = QSplitter(Qt.Orientation.Vertical)
        self.vsplit.setHandleWidth(1)
        self.vsplit.setChildrenCollapsible(False)
        self.vsplit.addWidget(self.content_split)
        self.term_panel = TerminalPanel(self)
        self.vsplit.addWidget(self.term_panel)
        self.vsplit.setStretchFactor(0, 1)
        self.vsplit.setSizes([500, 200])
        rv.addWidget(self.vsplit, 1)
        self.ops_panel = OpsPanel(self)
        rv.addWidget(self.ops_panel)
        self.bottom = QWidget()
        self.bottom.setObjectName("BottomBar")
        self.bottom.setAttribute(Qt.WidgetAttribute.WA_StyledBackground)
        bv = QVBoxLayout(self.bottom)
        bv.setContentsMargins(0, 0, 0, 2)
        bv.setSpacing(0)
        self.pathbar = PathBar(self)
        self.statusbar = StatusBar(self)
        bv.addWidget(self.pathbar)
        bv.addWidget(self.statusbar)
        rv.addWidget(self.bottom)
        self.splitter.addWidget(right)
        self.splitter.setStretchFactor(1, 1)
        self.splitter.setSizes([S.cfg["sidebar_width"], 900])
        self.splitter.splitterMoved.connect(lambda *_: self.frame.update())

        self._build_actions()
        self.apply_visibility()
        w, hgt = S.cfg["size"] if isinstance(S.cfg["size"], list) and len(S.cfg["size"]) == 2 else (1080, 680)
        m = self.margin() * 2
        self.resize(int(w) + m, int(hgt) + m)
        for p in (paths or [S.default_path()]):
            if isinstance(p, dict):
                self.new_tab(HOME).active.show_results(p)
            else:
                self.new_tab(p)
        QApplication.instance().focusChanged.connect(self._focus_changed)

    # ── geometría / marco
    def radius(self):
        if self.native or self.isMaximized() or self.isFullScreen():
            return 0
        return 16

    def _margins(self):
        m = 0 if (self.isMaximized() or self.isFullScreen()) else self.margin()
        if self.outer.contentsMargins().left() != m:
            self.outer.setContentsMargins(m, m, m, m)
            self.outer.activate()

    def update_blur(self):
        self._margins()
        if S.kwin is None or not S.kwin.ok or self.windowHandle() is None:
            return
        on = S.theme.is_glass
        r = self.frame.geometry() if on else self.rect()
        S.kwin.apply(self.windowHandle(), r, self.radius(), on)
        # la zona nueva no se aplica hasta que la ventana vuelve a dibujarse (Wayland): sin esto,
        # al maximizar el desenfoque se queda con el tamaño anterior
        self.update()

    def showEvent(self, e):
        super().showEvent(e)
        self._blur_timer.start()

    def resizeEvent(self, e):
        super().resizeEvent(e)
        self._blur_timer.start()

    def changeEvent(self, e):
        if e.type() == QEvent.Type.WindowStateChange:
            self._margins()
            self.update()
            self._blur_timer.start()
        elif e.type() == QEvent.Type.ActivationChange:
            if self.isActiveWindow() and S.cfg["blur"] and S.kwin and S.kwin.ok \
                    and S.kwin.available() != S.theme.is_glass:
                S.apply_theme()
            if hasattr(self, "lights"):
                if self.lights.derecha != botones_derecha():
                    self.lights.derecha = not self.lights.derecha
                    self.apply_visibility()
                self.lights.update()
            for tab in self.tabs():
                for p in tab.panes:
                    p.current_view().viewport().update()
        super().changeEvent(e)

    def toggle_maximize(self):
        if self.isMaximized():
            self.showNormal()
        else:
            self.showMaximized()

    def paintEvent(self, e):
        if self.native or self.isMaximized() or self.isFullScreen():
            return
        p = QPainter(self)
        p.setRenderHint(AA)
        if S.theme.is_glass:
            return   # como Configuración: sin sombra pintada alrededor
        m = self.SHADOW
        r = QRectF(self.rect()).adjusted(m, m, -m, -m)
        p.setBrush(Qt.BrushStyle.NoBrush)
        base = S.theme.shadow * (1.0 if self.isActiveWindow() else 0.6)
        for i in range(1, m):
            a = int(base * (1 - i / m) ** 2.2)
            p.setPen(QPen(QColor(0, 0, 0, a), 1.2))
            p.drawRoundedRect(r.adjusted(-i, -i + 3, i, i + 3), 16 + i, 16 + i)

    def _edges(self, pos):
        e = Qt.Edge(0)
        if self.native or self.isMaximized() or self.isFullScreen():
            return e
        if isinstance(self.childAt(pos), (QAbstractButton, TrafficLights)):
            return e       # sobre un botón manda el botón, aunque esté junto a la esquina
        m = self.margin() + 2
        c = m + 14
        x, y, w, h = pos.x(), pos.y(), self.width(), self.height()
        if x < m or (x < c and (y < m or y > h - m)):
            e |= Qt.Edge.LeftEdge
        if x > w - m or (x > w - c and (y < m or y > h - m)):
            e |= Qt.Edge.RightEdge
        if y < m or (y < c and (x < m or x > w - m)):
            e |= Qt.Edge.TopEdge
        if y > h - m or (y > h - c and (x < m or x > w - m)):
            e |= Qt.Edge.BottomEdge
        return e

    def mouseMoveEvent(self, e):
        ed = self._edges(e.position().toPoint())
        L, R, T, B = Qt.Edge.LeftEdge, Qt.Edge.RightEdge, Qt.Edge.TopEdge, Qt.Edge.BottomEdge
        if (ed & L and ed & T) or (ed & R and ed & B):
            self.setCursor(Qt.CursorShape.SizeFDiagCursor)
        elif (ed & R and ed & T) or (ed & L and ed & B):
            self.setCursor(Qt.CursorShape.SizeBDiagCursor)
        elif ed & (L | R):
            self.setCursor(Qt.CursorShape.SizeHorCursor)
        elif ed & (T | B):
            self.setCursor(Qt.CursorShape.SizeVerCursor)
        else:
            self.unsetCursor()

    def mousePressEvent(self, e):
        ed = self._edges(e.position().toPoint())
        if ed != Qt.Edge(0) and e.button() == Qt.MouseButton.LeftButton and self.windowHandle():
            self.windowHandle().startSystemResize(ed)
            return
        super().mousePressEvent(e)

    def leaveEvent(self, e):
        self.unsetCursor()

    def eventFilter(self, obj, ev):
        if obj is self.side_top:
            if ev.type() == QEvent.Type.MouseButtonPress and ev.button() == Qt.MouseButton.LeftButton:
                if self.windowHandle():
                    self.windowHandle().startSystemMove()
                return True
            if ev.type() == QEvent.Type.MouseButtonDblClick:
                self.toggle_maximize()
                return True
        return False

    # ── pestañas
    def tabs(self):
        return [self.tabstack.widget(i) for i in range(self.tabstack.count())]

    def current_tab(self):
        return self.tabstack.currentWidget()

    @property
    def active(self):
        t = self.current_tab()
        return t.active if t else None

    def new_tab(self, path=None, focus=True):
        page = TabPage(self, path or HOME)
        self.tabstack.addWidget(page)
        i = self.tabbar.addTab(display_name(page.active.path))
        self.tabbar.setTabData(i, page)
        cb = CapButton("xmark", "Cerrar pestaña (Ctrl+W)", size=(20, 20), icon_size=10, role="secondary")
        cb.clicked.connect(lambda _=False, pg=page: self.close_tab(self._tab_index(pg)))
        self.tabbar.setTabButton(i, QTabBar.ButtonPosition.LeftSide, cb)
        self.tabbar.setTabIcon(i, S.icons.folder_for(page.active.path))
        self.tabwrap.setVisible(self.tabbar.count() > 1)
        if focus or self.tabbar.count() == 1:
            self.tabbar.setCurrentIndex(i)
            self._tab_changed(i)
            QTimer.singleShot(0, page.active.focus_view)
        return page

    def _tab_changed(self, i):
        if i < 0:
            return
        page = self.tabbar.tabData(i)
        if page is not None:
            self.tabstack.setCurrentWidget(page)
            self.active_changed()

    def close_tab(self, i=None):
        if i is None or i is False:
            i = self.tabbar.currentIndex()
        if self.tabbar.count() <= 1:
            self.close()
            return
        page = self.tabbar.tabData(i)
        self.tabbar.removeTab(i)
        if page is not None:
            page.shutdown()
            self.tabstack.removeWidget(page)
            page.deleteLater()
        self.tabwrap.setVisible(self.tabbar.count() > 1)
        self._tab_changed(self.tabbar.currentIndex())

    def cycle_tab(self, d):
        n = self.tabbar.count()
        if n > 1:
            self.tabbar.setCurrentIndex((self.tabbar.currentIndex() + d) % n)

    def _tab_index(self, page):
        for i in range(self.tabbar.count()):
            if self.tabbar.tabData(i) is page:
                return i
        return -1

    # ── panel activo
    def _focus_changed(self, old, new):
        w = new
        while w is not None:
            if isinstance(w, BrowserPane):
                if w.win is self:
                    self.set_active_pane(w)
                return
            w = w.parentWidget()

    def set_active_pane(self, pane):
        for t in self.tabs():
            if pane in t.panes:
                if t is self.current_tab():
                    t.set_active(pane)
                return

    def active_changed(self):
        pane = self.active
        if not pane:
            return
        self.pane_changed(pane)
        self.pane_selection(pane)

    def pane_changed(self, pane):
        tab = None
        for t in self.tabs():
            if pane in t.panes:
                tab = t
        if tab is None:
            return
        tab._headers()
        i = self._tab_index(tab)
        if i >= 0 and tab.active is pane:
            self.tabbar.setTabText(i, pane.title())
            self.tabbar.setTabIcon(i, S.icons.sym("search", "secondary") if pane.mode == "results"
                                   else S.icons.folder_for(pane.path))
        if pane is not self.active:
            return
        title = pane.title()
        self.toolbar.title.setText(title)
        self.setWindowTitle(title)
        self.toolbar.back.setEnabled(pane.can_back())
        self.toolbar.fwd.setEnabled(pane.can_forward())
        for mode, b in self.toolbar.vbtn.items():
            b.setChecked(mode == pane.view_mode)
        self.A["view_" + pane.view_mode].setChecked(True)
        if pane.mode == "results":
            self.pathbar.set_path(None, title)
        else:
            self.pathbar.set_path(pane.path)
            if not pane.filter_text and self.toolbar.search.text():
                self.toolbar.search.clear()
        self.statusbar.slider.setVisible(pane.view_mode == "icons" and pane.mode == "dir")
        self.statusbar.slider.blockSignals(True)
        self.statusbar.slider.setValue(pane.icon_view.iconSize().width() // 16)
        self.statusbar.slider.blockSignals(False)
        self.sidebar.sync(pane)
        self.pane_status(pane)
        if pane.mode == "dir":
            self.term_panel.sync_to(pane.path)

    def pane_selection(self, pane):
        if pane is not self.active:
            return
        sel = pane.selected_paths()
        if self.preview.isVisible():
            self.preview.set_path(sel[0] if sel else (pane.path if pane.mode == "dir" else None))
        if self.ql and self.ql.isVisible() and sel:
            self.ql.show_path(sel[0])

    def pane_status(self, pane):
        if pane is self.active:
            self.statusbar.set_text(pane.status_text())

    # ── acciones
    def _build_actions(self):
        self.A = {}

        def mk(key, text, slot, keys=(), checkable=False, sym=None):
            a = QAction(text, self)
            if keys:
                a.setShortcuts([QKeySequence(k) for k in keys])
            a.setCheckable(checkable)
            if sym:
                a.setIcon(S.icons.sym(sym, "text"))
            a.triggered.connect(slot)
            a.setShortcutContext(Qt.ShortcutContext.WindowShortcut)
            self.addAction(a)
            self.A[key] = a
            return a

        P = lambda name, *args: (lambda *_: getattr(self.active, name)(*args))  # noqa: E731
        mk("new_window", "Nueva ventana", lambda: S.new_window([self.active.path]), ["Ctrl+N"])
        mk("new_tab", "Nueva pestaña", lambda: self.new_tab(self.active.path), ["Ctrl+T"])
        mk("close_tab", "Cerrar pestaña", lambda: self.close_tab(), ["Ctrl+W"])
        mk("new_folder", "Nueva carpeta", P("new_folder"), ["Ctrl+Shift+N"], sym="folder")
        mk("new_file", "Nuevo documento de texto", P("new_file"), ["Ctrl+Alt+N"], sym="doc")
        mk("open", "Abrir", P("open_selection"), ["Ctrl+O", "Ctrl+Down"])
        mk("info", "Obtener información", self.show_info, ["Ctrl+I", "Alt+Return"], sym="info")
        mk("rename", "Renombrar", P("rename_selected"), ["F2"])
        mk("trash", "Mover a la papelera", P("trash_selected"), ["Delete", "Ctrl+Backspace"], sym="trash")
        mk("delete", "Eliminar inmediatamente…", P("delete_selected"), ["Shift+Delete"])
        mk("copy", "Copiar", P("copy_selected", False), ["Ctrl+C"])
        mk("cut", "Cortar", P("copy_selected", True), ["Ctrl+X"])
        mk("paste", "Pegar", P("paste"), ["Ctrl+V"])
        mk("duplicate", "Duplicar", P("duplicate"), ["Ctrl+D"])
        mk("select_all", "Seleccionar todo", P("select_all"), ["Ctrl+A"])
        mk("invert", "Invertir selección", P("invert_selection"), ["Ctrl+Shift+A"])
        mk("undo", "Deshacer", lambda: S.ops.undo(self), ["Ctrl+Z"])
        mk("back", "Atrás", P("go_back"), ["Alt+Left", "Ctrl+["])
        mk("forward", "Adelante", P("go_forward"), ["Alt+Right", "Ctrl+]"])
        mk("up", "Carpeta contenedora", P("go_up"), ["Alt+Up", "Ctrl+Up"])
        mk("home", "Carpeta personal", lambda: self.active.navigate(HOME), ["Alt+Home", "Ctrl+Shift+H"], sym="house")
        mk("goto", "Ir a la carpeta…", self.goto_dialog, ["Ctrl+L", "Ctrl+Shift+G"])
        mk("find", "Buscar", self.focus_search, ["Ctrl+F"])
        mk("hidden", "Mostrar archivos ocultos", self.toggle_hidden, ["Ctrl+H", "Ctrl+Shift+."], checkable=True)
        grp_ = QActionGroup(self)
        for k, t, sc in (("icons", "Como iconos", "Ctrl+1"), ("list", "Como lista", "Ctrl+2"), ("columns", "Como columnas", "Ctrl+3")):
            a = mk("view_" + k, t, partial(self.set_view_mode, k), [sc], checkable=True, sym={"icons": "grid", "list": "list", "columns": "columns"}[k])
            grp_.addAction(a)
        mk("split", "Dividir vista", lambda: self.current_tab().toggle_split(), ["F3"], sym="split")
        mk("refresh", "Actualizar", P("refresh"), ["F5", "Ctrl+R"])
        mk("preview", "Mostrar panel de previsualización", self.toggle_preview, ["F11", "Ctrl+Shift+P"], checkable=True)
        mk("sidebar", "Mostrar barra lateral", self.toggle_sidebar, ["Ctrl+Alt+S", "F9"], checkable=True)
        mk("pathbar", "Mostrar barra de ruta", partial(self.toggle_bar, "show_pathbar"), ["Ctrl+Alt+P"], checkable=True)
        mk("statusbar", "Mostrar barra de estado", partial(self.toggle_bar, "show_statusbar"), ["Ctrl+/"], checkable=True)
        mk("terminal", "Abrir en Terminal", self.open_terminal_here, ["Shift+F4"], sym="terminal")
        mk("term_panel", "Mostrar terminal integrada", lambda: self.term_panel.toggle(), ["F4"], checkable=True)
        mk("connect", "Conectar al servidor…", lambda: ConnectDialog(self).exec(), ["Ctrl+K"], sym="globe")
        mk("quicklook", "Vista rápida", self.toggle_quicklook, ["Ctrl+Y"], sym="eye")
        mk("zoom_in", "Aumentar iconos", lambda: self.set_icon_size(self.active.icon_view.iconSize().width() + 16), ["Ctrl++", "Ctrl+="])
        mk("zoom_out", "Reducir iconos", lambda: self.set_icon_size(self.active.icon_view.iconSize().width() - 16), ["Ctrl+-"])
        mk("copy_path", "Copiar ruta", self.copy_path, ["Ctrl+Alt+C"])
        mk("prefs", "Preferencias…", lambda: PrefsDialog(self).exec(), ["Ctrl+,"])
        mk("shortcuts", "Atajos de teclado", lambda: ShortcutsDialog(self).exec(), ["Ctrl+Shift+/"])
        mk("next_tab", "Pestaña siguiente", lambda: self.cycle_tab(1), ["Ctrl+Tab", "Ctrl+PgDown"])
        mk("prev_tab", "Pestaña anterior", lambda: self.cycle_tab(-1), ["Ctrl+Shift+Tab", "Ctrl+PgUp"])
        mk("empty_trash", "Vaciar papelera…", self.empty_trash, ["Ctrl+Shift+Delete"], sym="trash")
        mk("quit", "Salir", S.quit, ["Ctrl+Q"])
        mk("fullscreen", "Pantalla completa", lambda: self.showNormal() if self.isFullScreen() else self.showFullScreen(), ["Ctrl+Meta+F"])

    def apply_visibility(self):
        c = S.cfg
        self.A["hidden"].setChecked(c["show_hidden"])
        self.A["preview"].setChecked(c["show_preview"])
        self.A["sidebar"].setChecked(c["show_sidebar"])
        self.A["pathbar"].setChecked(c["show_pathbar"])
        self.A["statusbar"].setChecked(c["show_statusbar"])
        self.preview.setVisible(c["show_preview"])
        self.side_wrap.setVisible(c["show_sidebar"])
        self.pathbar.setVisible(c["show_pathbar"])
        self.statusbar.setVisible(c["show_statusbar"])
        self.bottom.setVisible(c["show_pathbar"] or c["show_statusbar"])
        derecha = hasattr(self, "lights") and self.lights.derecha
        if not c["show_sidebar"] and not self.native and not derecha:
            # semáforos en la barra de herramientas si la barra lateral está oculta
            self.toolbar.layout().setContentsMargins(84, 9, 12, 7)
        else:
            self.toolbar.layout().setContentsMargins(12, 9, 12, 7)
        if not self.native:     # sin semáforo arriba, la barra lateral empieza antes
            self.side_top.setFixedHeight(8 if derecha else 44)
        if derecha:
            self.toolbar.layout().addWidget(self.lights, 0, Qt.AlignmentFlag.AlignVCenter)
            self.lights.show()
        elif hasattr(self, "lights"):
            if c["show_sidebar"]:
                self.side_top.layout().insertWidget(0, self.lights, 0, Qt.AlignmentFlag.AlignVCenter)
            else:
                self.lights.setParent(self.toolbar)
                self.lights.move(18, 17)
                self.lights.show()
        self.frame.update()

    def fill_action_menu(self, m):
        m.clear()
        A = self.A
        pane = self.active
        m.addAction(A["new_folder"])
        m.addAction(A["new_file"])
        m.addAction(A["new_tab"])
        m.addAction(A["new_window"])
        m.addSeparator()
        for k in ("view_icons", "view_list", "view_columns"):
            m.addAction(A[k])
        self._sort_menu(m.addMenu("Ordenar por"), pane)
        m.addSeparator()
        for k in ("hidden", "sidebar", "preview", "pathbar", "statusbar", "split", "term_panel"):
            m.addAction(A[k])
        m.addSeparator()
        m.addAction(A["goto"])
        m.addAction(A["connect"])
        m.addAction(A["terminal"])
        m.addAction(A["empty_trash"])
        A["empty_trash"].setEnabled(trash_count() > 0)
        m.addSeparator()
        m.addAction(A["prefs"])
        m.addAction(A["shortcuts"])
        m.addAction("Acerca de Archivos", self.about)

    def _sort_menu(self, sm, pane):
        g = QActionGroup(sm)
        cur = pane.model.sortColumn() if hasattr(pane.model, "sortColumn") else S.cfg["sort_column"]
        cur = S.cfg["sort_column"] if cur < 0 else cur
        for col, name in ((0, "Nombre"), (2, "Tipo"), (3, "Fecha de modificación"), (1, "Tamaño")):
            a = sm.addAction(name)
            a.setCheckable(True)
            a.setChecked(col == cur)
            g.addAction(a)
            a.triggered.connect(lambda _=False, c=col: pane.sort(c, Qt.SortOrder(S.cfg["sort_order"])))
        sm.addSeparator()
        d = sm.addAction("Orden descendente")
        d.setCheckable(True)
        d.setChecked(S.cfg["sort_order"] == 1)
        d.triggered.connect(lambda on: pane.sort(S.cfg["sort_column"], Qt.SortOrder.DescendingOrder if on else Qt.SortOrder.AscendingOrder))

    def item_menu(self, pane, paths):
        A = self.A
        m = QMenu(self)
        one = len(paths) == 1
        dirs = [p for p in paths if os.path.isdir(p)]
        files = [p for p in paths if p not in dirs]
        in_trash = pane.in_trash() and all(os.path.dirname(p) == TRASH_FILES for p in paths)
        m.addAction(A["open"])
        if files:
            mimes = {S.icons.mime(f).name() for f in files}
            mime = S.icons.mime(files[0])
            sub = m.addMenu("Abrir con")
            apps = S.apps.for_mime(mime) if len(mimes) == 1 else []
            for i, app in enumerate(apps[:14]):
                a = sub.addAction(S.apps.icon(app), app["name"] + (" (predeterminada)" if i == 0 else ""))
                a.triggered.connect(lambda _=False, ap=app: S.apps.launch(ap, files))
                if i == 0 and len(apps) > 1:
                    sub.addSeparator()
            if apps:
                sub.addSeparator()
            sub.addAction("Otra aplicación…", lambda: AppChooser(files, self).exec())
        if dirs:
            m.addAction("Abrir en una pestaña nueva", lambda: [self.new_tab(d, focus=False) for d in dirs])
            m.addAction("Abrir en una ventana nueva", lambda: S.new_window(dirs))
            if one and not is_remote(dirs[0]) and not pane.admin:
                m.addAction(S.icons.sym("m-shield", "text"), "Abrir como administrador", lambda: S.open_admin(dirs[0], self))
        if pane.mode == "results" and one:
            m.addAction("Mostrar en la carpeta contenedora", lambda: pane.navigate(os.path.dirname(paths[0]), select=paths[0]))
        m.addSeparator()
        if in_trash:
            m.addAction("Restaurar", pane.restore_selected)
            m.addAction(A["delete"])
        else:
            m.addAction(A["trash"])
        m.addSeparator()
        m.addAction(A["info"])
        m.addAction(A["rename"])
        if one:
            A["rename"].setText("Renombrar")
        else:
            A["rename"].setText(f"Renombrar {len(paths)} elementos…")
        if not in_trash:
            what = f"“{os.path.basename(paths[0])}”" if one else f"{len(paths)} elementos"
            m.addAction(f"Comprimir {what}", pane.compress)
            if any(is_archive(p) for p in files):
                m.addAction("Extraer aquí", pane.extract)
            m.addAction(A["duplicate"])
            m.addAction("Crear enlace", pane.make_links)
        if not in_trash and shutil.which("ark"):
            m.addAction("Comprimir con Ark…", lambda: QProcess.startDetached("ark", ["--add", "--changetodir", "--dialog"] + paths))
            arcs = [x for x in files if is_archive(x)]
            if arcs:
                m.addAction("Extraer con Ark…", lambda: [QProcess.startDetached("ark", ["--batch", "--dialog", a]) for a in arcs])
        m.addAction(A["quicklook"])
        A["quicklook"].setText(f"Vista rápida de “{os.path.basename(paths[0])}”" if one else "Vista rápida")
        self._kde_actions(m, paths, files)
        self._activities_menu(m, paths)
        self._git_menu(m, paths)
        m.addSeparator()
        m.addAction(A["copy"])
        m.addAction(A["cut"])
        m.addAction(A["copy_path"])
        if dirs and pane.mode == "dir":
            pa = m.addAction("Pegar en la carpeta", lambda: self._paste_into(dirs[0]))
            pa.setEnabled(one and QGuiApplication.clipboard().mimeData() is not None and QGuiApplication.clipboard().mimeData().hasUrls())
        m.addSeparator()
        wa = QWidgetAction(m)
        wa.setDefaultWidget(TagRow(paths, m))
        m.addAction(wa)
        m.addSeparator()
        if one and dirs:
            m.addAction("Añadir a la barra lateral", lambda: self.sidebar.add_favorite(dirs[0]))
            m.addAction(A["terminal"])
        if one and files and S.icons.mime(files[0]).name().startswith("image/") and shutil.which("plasma-apply-wallpaperimage"):
            m.addAction("Establecer como fondo de escritorio",
                        lambda: QProcess.startDetached("plasma-apply-wallpaperimage", [files[0]]))
        return m

    def _kde_actions(self, m, paths, files):
        """Acciones de otras apps (service menus de KDE) y «Enviar con KDE Connect»."""
        entries = S.smenus.for_paths(paths)
        if entries:
            sub = m.addMenu("Acciones")
            subs = {}
            for e in sorted(entries, key=lambda x: (x["submenu"], x["name"].lower())):
                target = sub
                if e["submenu"]:
                    target = subs.get(e["submenu"]) or subs.setdefault(e["submenu"], sub.addMenu(e["submenu"]))
                ic = QIcon.fromTheme(e["icon"]) if e["icon"] and not e["icon"].startswith("/") else QIcon(e["icon"] or "")
                a = target.addAction(ic, e["name"])
                a.triggered.connect(lambda _=False, ee=e: S.apps.launch({"exec": ee["exec"], "name": ee["name"],
                                                                       "icon": ee["icon"], "path": ee["path"]}, paths))
        if files and shutil.which("kdeconnect-cli"):
            kc = m.addMenu("Enviar con KDE Connect")

            def fill(menu=kc):
                menu.clear()
                devs = kdeconnect_devices()
                if not devs:
                    a = menu.addAction("No hay dispositivos conectados")
                    a.setEnabled(False)
                for did, name in devs:
                    menu.addAction(name, lambda _=False, i=did: [QProcess.startDetached(
                        "kdeconnect-cli", ["-d", i, "--share", f]) for f in files])
            kc.aboutToShow.connect(fill)

    def _paste_into(self, d):
        md = QGuiApplication.clipboard().mimeData()
        if md and md.hasUrls():
            srcs = [u.toLocalFile() for u in md.urls() if u.isLocalFile()]
            cut = bytes(md.data("application/x-kde-cutselection")).strip() == b"1"
            S.ops.start(FileJob("move" if cut else "copy", srcs, dest=d), self)

    def background_menu(self, pane):
        A = self.A
        m = QMenu(self)
        if pane.mode == "dir":
            if pane.in_trash():
                a = m.addAction("Vaciar papelera…", self.empty_trash)
                a.setEnabled(trash_count() > 0)
                m.addSeparator()
            else:
                m.addAction(A["new_folder"])
                m.addAction(A["new_file"])
                m.addSeparator()
                md = QGuiApplication.clipboard().mimeData()
                A["paste"].setEnabled(md is not None and (md.hasUrls() or md.hasImage() or md.hasText()))
                m.addAction(A["paste"])
                A["paste"].setEnabled(True)
                m.addSeparator()
            m.addAction("Obtener información", lambda: InfoDialog.show_for(pane.path, self))
        vm = m.addMenu("Ver como")
        for k in ("view_icons", "view_list", "view_columns"):
            vm.addAction(A[k])
        self._sort_menu(m.addMenu("Ordenar por"), pane)
        if pane.view_mode == "icons":
            im = m.addMenu("Tamaño de los iconos")
            for s, t in ((32, "Pequeño"), (48, "Mediano"), (64, "Normal"), (96, "Grande"), (128, "Muy grande"), (192, "Enorme")):
                a = im.addAction(t)
                a.setCheckable(True)
                a.setChecked(pane.icon_view.iconSize().width() == s)
                a.triggered.connect(lambda _=False, sz=s: self.set_icon_size(sz))
        m.addAction(A["hidden"])
        m.addSeparator()
        m.addAction(A["select_all"])
        if pane.mode == "dir":
            m.addAction(A["terminal"])
            if pane.path not in self.sidebar.favorites():
                m.addAction("Añadir a la barra lateral", lambda: self.sidebar.add_favorite(pane.path))
            self._git_menu(m, [pane.path], folder=True)
            m.addSeparator()
            if pane.admin:
                m.addAction(S.icons.sym("m-shield", "text"), "Salir del modo administrador", pane.leave_admin)
            elif not is_remote(pane.path):
                m.addAction(S.icons.sym("m-shield", "text"), "Abrir como administrador",
                            lambda: S.open_admin(pane.path, self))
        return m

    # ── actividades
    def _activities_menu(self, m, paths):
        if any(is_remote(x) for x in paths):
            return
        acts, cur = S.activities.list()
        if not acts:
            return
        sub = m.addMenu("Actividades")
        for aid, name in acts:
            a = sub.addAction(name + (" (actual)" if aid == cur else ""))
            a.setCheckable(True)
            a.setChecked(all(S.activities.linked(x, aid) for x in paths))
            a.triggered.connect(lambda on, i=aid: S.activities.set(paths, i, on))

    # ── git
    def _git_menu(self, m, paths, folder=False):
        if not S.git.git or not paths:
            return
        base = paths[0] if folder else os.path.dirname(paths[0])
        root = S.git.root_of(base)
        if not root:
            return
        sub = m.addMenu(S.icons.sym("m-branch", "text"), "Git")
        if not folder:
            rel = [os.path.relpath(x, root) for x in paths]
            sub.addAction("Añadir al índice", lambda: self._git(root, ["add", "--"] + rel))
            sub.addAction("Quitar del índice", lambda: self._git(root, ["restore", "--staged", "--"] + rel))
            sub.addAction("Descartar cambios…", lambda: self._git_discard(root, rel))
            sub.addSeparator()
        sub.addAction("Hacer commit…", lambda: self._git_commit(root))
        sub.addAction("Traer cambios (pull)", lambda: self._git(root, ["pull"], show=True))
        sub.addAction("Enviar cambios (push)", lambda: self._git(root, ["push"], show=True))
        sub.addSeparator()
        sub.addAction("Ver historial", lambda: self._git_log(root, [] if folder else [os.path.relpath(x, root) for x in paths]))

    def _git(self, root, args, show=False, after=None):
        pr = QProcess(self)
        env = QProcessEnvironment.systemEnvironment()
        env.insert("GIT_TERMINAL_PROMPT", "0")
        env.insert("LC_ALL", "C.UTF-8")
        pr.setProcessEnvironment(env)
        pr.setProcessChannelMode(QProcess.ProcessChannelMode.MergedChannels)

        def done(code, _st=None):
            out = bytes(pr.readAll()).decode("utf-8", "replace").strip()
            pr.deleteLater()
            S.git.invalidate(root)
            S.repaint_views()
            if code != 0:
                QMessageBox.warning(self, "Git", f"git {' '.join(args[:2])} falló:\n\n{out[-3000:] or 'sin detalles'}")
            elif show:
                QMessageBox.information(self, "Git", out[-3000:] or "Listo.")
            if after and code == 0:
                after(out)
        pr.finished.connect(done)
        pr.start(S.git.git, ["-C", root] + args)
        return pr

    def _git_discard(self, root, rel):
        r = QMessageBox.warning(self, "Descartar cambios",
                                "Se perderán los cambios sin guardar en git de los elementos seleccionados.\n¿Continuar?",
                                QMessageBox.StandardButton.Discard | QMessageBox.StandardButton.Cancel)
        if r == QMessageBox.StandardButton.Discard:
            self._git(root, ["restore", "--"] + rel)

    def _git_commit(self, root):
        msg, ok = QInputDialog.getMultiLineText(self, "Hacer commit", "Mensaje del commit (se incluye lo añadido al índice):")
        if ok and msg.strip():
            self._git(root, ["commit", "-m", msg.strip()], show=True)

    def _git_log(self, root, rel):
        def show(out):
            d = QDialog(self)
            d.setWindowTitle("Historial de Git")
            d.resize(720, 460)
            lay = QVBoxLayout(d)
            t = QPlainTextEdit(out or "(sin commits)")
            t.setReadOnly(True)
            f = QFontDatabase.systemFont(QFontDatabase.SystemFont.FixedFont)
            t.setFont(f)
            lay.addWidget(t)
            d.exec()
        self._git(root, ["log", "--date=short", "--pretty=format:%h  %ad  %an  %s", "-n", "300", "--"] + rel, after=show)

    # ── comandos
    def set_view_mode(self, mode, *a):
        self.active.set_view_mode(mode)
        S.cfg["view_mode"] = mode
        S.cfg.save()
        self.pane_changed(self.active)

    def set_icon_size(self, s):
        s = max(32, min(256, int(s)))
        self.active.icon_view.set_icon_size(s)
        S.cfg["icon_size"] = s
        self.statusbar.slider.blockSignals(True)
        self.statusbar.slider.setValue(s // 16)
        self.statusbar.slider.blockSignals(False)

    def toggle_hidden(self):
        S.cfg["show_hidden"] = not S.cfg["show_hidden"]
        S.cfg.save()
        S.apply_hidden()

    def toggle_preview(self):
        S.cfg["show_preview"] = not S.cfg["show_preview"]
        S.cfg.save()
        for w in S.windows:
            w.apply_visibility()
            w.pane_selection(w.active)

    def toggle_sidebar(self):
        S.cfg["show_sidebar"] = not S.cfg["show_sidebar"]
        S.cfg.save()
        for w in S.windows:
            w.apply_visibility()

    def toggle_bar(self, key):
        S.cfg[key] = not S.cfg[key]
        S.cfg.save()
        for w in S.windows:
            w.apply_visibility()

    def focus_search(self):
        self.toolbar.search.setFocus()
        self.toolbar.search.selectAll()

    def clear_search(self):
        self.toolbar.search.clear()
        pane = self.active
        pane.set_filter("")
        if pane.mode == "results" and pane.spec and pane.spec["type"] == "search":
            pane.navigate(pane.path, push=False)

    def goto_dialog(self):
        GoToDialog(self).exec()

    def show_info(self):
        paths = self.active.selected_paths() or [self.active.path]
        for p in paths[:10]:
            InfoDialog.show_for(p, self)

    def copy_path(self):
        paths = self.active.selected_paths() or [self.active.path]
        QGuiApplication.clipboard().setText("\n".join(paths))

    def open_terminal_here(self):
        pane = self.active
        sel = [p for p in pane.selected_paths() if os.path.isdir(p)]
        path = sel[0] if len(sel) == 1 else pane.path
        if not open_terminal(path):
            QMessageBox.warning(self, "Terminal", "No se encontró ninguna aplicación de terminal (instala konsole).")

    def toggle_quicklook(self):
        if self.ql is None:
            self.ql = QuickLook(self)
        if self.ql.isVisible():
            self.ql.close_ql()
            return
        pane = self.active
        sel = pane.selected_paths()
        if not sel:
            return
        self.ql.show_path(sel[0])
        self.ql.show()
        self.ql.raise_()
        self.ql.activateWindow()

    def empty_trash(self):
        n = trash_count()
        if not n:
            return
        if S.cfg["warn_empty_trash"]:
            b = QMessageBox.warning(self, "Vaciar papelera",
                                    f"¿Seguro que quieres eliminar de forma permanente los {n} elementos de la papelera?\n\n"
                                    "No puedes deshacer esta acción.",
                                    QMessageBox.StandardButton.Cancel | QMessageBox.StandardButton.Yes,
                                    QMessageBox.StandardButton.Cancel)
            if b != QMessageBox.StandardButton.Yes:
                return
        S.ops.start(FileJob("empty_trash"), self)

    def about(self):
        QMessageBox.about(self, "Acerca de Archivos",
                          f"<b>Archivos de Isla</b> {APP_VERSION}<br>Gestor de archivos de IslaUI para KDE Plasma.<br><br>"
                          f"Python {sys.version.split()[0]} · Qt {QApplication.instance().applicationVersion() or ''}")

    def closeEvent(self, e):
        if len(S.windows) == 1 and S.ops.jobs:
            b = QMessageBox.question(self, "Operaciones en curso",
                                     "Hay operaciones de archivos en curso. ¿Quieres cancelarlas y salir?")
            if b != QMessageBox.StandardButton.Yes:
                e.ignore()
                return
            for j in list(S.ops.jobs):
                j.cancel = True
                j.wait(3000)
        if not self.isMaximized() and not self.isFullScreen():
            m = self.margin() * 2
            S.cfg["size"] = [self.width() - m, self.height() - m]
        if self.side_wrap.isVisible():
            S.cfg["sidebar_width"] = self.splitter.sizes()[0]
        S.cfg.save()
        for t in self.tabs():
            t.shutdown()
        if self.ql:
            self.ql.close()
        if self in S.windows:
            S.windows.remove(self)
        e.accept()
        self.deleteLater()


# ════════════════════════════════════════════════════════════════════ servicios
def make_app_icon():
    own = os.path.join(os.path.dirname(os.path.abspath(__file__)), "islaui-archivos.svg")
    if os.path.exists(own):
        with open(own, "rb") as f:
            svg = f.read()
    else:
        svg = folder_svg("search")
    return QIcon(SvgIconEngine(lambda: svg))


class Services(QObject):
    def __init__(self, app):
        super().__init__()
        self.app = app
        self.cfg = Config()
        self.sys_palette = QPalette(app.palette())
        self.sys_font = QFont(app.font())
        self.icons = None
        self.cache = AsyncCache()
        self.tags = Tags()
        self.apps = AppsDB()
        self.ops = Ops()
        self.cut_paths = set()
        self.windows = []
        self.zombies = set()
        self.theme = None
        self.app_icon = None
        self.kwin = None

    def init(self):
        self.icons = Icons()
        self.net = Network()
        self.smenus = ServiceMenus()
        self.activities = Activities()
        self.git = GitStatus()
        self.git.updated.connect(self.repaint_views)
        self.kwin = KWinGlass()
        self.app_icon = make_app_icon()
        self.app.setWindowIcon(self.app_icon)
        self.app.setStyle(AppStyle())
        self.glassmenus = GlassMenus(self.app)
        fams = set(QFontDatabase.families())
        f = QFont(self.app.font())
        for fam in ("SF Pro Text", "SF Pro Display", "Inter", "Inter Variable", "Inter Display"):
            if fam in fams:
                f.setFamily(fam)
                break
        f.setPixelSize(13)
        self.app.setFont(f)
        self.apply_theme()
        try:
            self.app.styleHints().colorSchemeChanged.connect(lambda *_: self.cfg["theme"] == "auto" and self.apply_theme())
        except Exception:
            pass

    def is_dark(self):
        t = self.cfg["theme"]
        if t == "oscuro":
            return True
        if t == "claro":
            return False
        try:
            cs = self.app.styleHints().colorScheme()
            if cs == Qt.ColorScheme.Dark:
                return True
            if cs == Qt.ColorScheme.Light:
                return False
        except Exception:
            pass
        return self.sys_palette.color(QPalette.ColorRole.Window).lightness() < 128

    def accent(self):
        key = self.cfg["accent"]
        for k, _, col in ACCENTS:
            if k == key:
                return col or self.sys_palette.color(QPalette.ColorRole.Highlight).name()
        return "#007AFF"

    def add_server(self, url):
        servers = [x for x in (self.cfg.get("servers") or []) if x.get("url") != url]
        servers.insert(0, {"url": url})
        self.cfg["servers"] = servers[:12]
        self.cfg.save()
        self.rebuild_sidebars()

    def remove_server(self, url):
        self.cfg["servers"] = [x for x in (self.cfg.get("servers") or []) if x.get("url") != url]
        self.cfg.save()
        self.rebuild_sidebars()

    def open_admin(self, path, win, new_tab=False):
        """Modo administrador como Dolphin: se navega por la carpeta real y las operaciones
        que modifican algo pasan por KIO + kio-admin (kioclient), que pide la contraseña con polkit.
        Archivos sigue ejecutándose como tu usuario."""
        path = os.path.normpath(path or "/")
        if not admin_available():
            QMessageBox.information(win, "Modo administrador",
                                    "Para trabajar como administrador hacen falta kio-admin y kioclient (kde-cli-tools).\n\n"
                                    "Primero actualiza el sistema y luego instálalos:\n"
                                    "sudo dnf upgrade --refresh\nsudo dnf install kio-admin kde-cli-tools")
            return
        if new_tab:
            win.new_tab(path)
        win.active.navigate(path, admin=True)

    def admin_dirs(self):
        out = set()
        for w in self.windows:
            for t in w.tabs():
                for p in t.panes:
                    if getattr(p, "admin", False) and p.path:
                        out.add(p.path)
        return out

    def admin_scope(self, dirs_involved):
        """¿Debe hacerse como administrador? Solo si hay un panel en modo administrador y alguna
        carpeta implicada es de ese panel o no se puede escribir como usuario."""
        adm = self.admin_dirs()
        if not adm:
            return False
        for d in dirs_involved:
            if d and (d in adm or not os.access(d, os.W_OK)):
                return True
        return False

    def admin_run(self, cmds, win, after=None, results=None):
        """Ejecuta una lista de órdenes de kioclient (en serie). Cada una puede pedir la contraseña."""
        kc = kioclient_bin()
        cmds = list(cmds)
        errors = []

        def step():
            if not cmds:
                if errors:
                    QMessageBox.warning(win, "Modo administrador", "\n\n".join(errors)[-3000:])
                if after:
                    after(results or [])
                return
            args = cmds.pop(0)
            pr = QProcess(self)
            pr.setProcessChannelMode(QProcess.ProcessChannelMode.MergedChannels)

            def fin(code, _st=None, a=args, q=pr):
                out = bytes(q.readAll()).decode("utf-8", "replace").strip()
                q.deleteLater()
                if code != 0:
                    errors.append(out or f"kioclient {a[0]} terminó con error {code}.")
                step()
            pr.finished.connect(fin)
            pr.start(kc, ["--noninteractive"] + args)
        step()

    def admin_job(self, job, win, on_done):
        """Versión «administrador» de un FileJob. Devuelve True si se encargó."""
        op, srcs, dest = job.op, job.sources, job.dest
        if op not in ("copy", "move", "duplicate", "trash", "delete", "move_pairs"):
            return False
        involved = [dest] + [os.path.dirname(x) for x in srcs] + [os.path.dirname(d) for _, d in job.pairs]
        if not self.admin_scope(involved):
            return False
        adm = self.admin_dirs()
        A = lambda x: admin_url(x)   # noqa: E731
        cmds, res = [], []
        if op in ("copy", "move"):
            cmds.append([op] + [A(x) for x in srcs] + [A(dest) + "/"])
            res = [os.path.join(dest, os.path.basename(x)) for x in srcs]
        elif op == "duplicate":
            for x in srcs:
                d = unique_path(os.path.dirname(x), os.path.basename(x))
                cmds.append(["copy", A(x), A(d)])
                res.append(d)
        elif op == "move_pairs":
            for a, b in job.pairs:
                cmds.append(["move", A(a), A(b)])
                res.append(b)
        else:
            what = f"“{os.path.basename(srcs[0])}”" if len(srcs) == 1 else f"los {len(srcs)} elementos"
            b = QMessageBox.warning(win, "Eliminar como administrador",
                                    f"En modo administrador no hay papelera: {what} se eliminará de forma permanente.\n\n¿Continuar?",
                                    QMessageBox.StandardButton.Cancel | QMessageBox.StandardButton.Yes,
                                    QMessageBox.StandardButton.Cancel)
            if b != QMessageBox.StandardButton.Yes:
                return True
            cmds.append(["remove"] + [A(x) for x in srcs])
        _ = adm
        self.admin_run(cmds, win, after=on_done, results=res)
        return True

    def admin_create(self, path, folder, win, after=None):
        """Crear carpeta o documento vacío como administrador (se copia uno vacío temporal)."""
        tmp = tempfile.mkdtemp(prefix="tahoe-")
        src = tmp if folder else os.path.join(tmp, "vacío")
        if not folder:
            open(src, "w").close()

        def done(_r):
            shutil.rmtree(tmp, ignore_errors=True)
            if after:
                after([path])
        self.admin_run([["copy", file_url(src), admin_url(path)]], win, after=done)

    def open_url(self, url, win, new_tab=False):
        """Monta una dirección de red con kio-fuse y la abre."""
        if url.strip().startswith("admin:"):
            return self.open_admin("/" + QUrl.fromPercentEncoding(re.sub(r"^admin:/*", "", url.strip()).encode()), win, new_tab)

        def done(path, err):
            if err or not path:
                QMessageBox.warning(win, "No se pudo conectar", err or "Error desconocido")
            elif new_tab:
                win.new_tab(path)
            else:
                win.active.navigate(path)
        self.net.mount(url, done)

    def set_default_fm(self):
        """Gestor predeterminado: tipos MIME de carpeta + servicio D-Bus FileManager1
        (para que responda aunque esté cerrado, p. ej. «Mostrar en carpeta» de Firefox)."""
        ok = True
        for m in ("inode/directory", "x-directory/normal"):
            try:
                subprocess.run(["xdg-mime", "default", f"{APP_ID}.desktop", m], timeout=5)
            except Exception:
                ok = False
        exe = shutil.which(APP_ID) or os.path.join(HOME, ".local/bin", APP_ID)
        d = os.path.join(XDG_DATA, "dbus-1", "services")
        try:
            os.makedirs(d, exist_ok=True)
            with open(os.path.join(d, "org.freedesktop.FileManager1.service"), "w") as f:
                f.write(f"[D-BUS Service]\nName=org.freedesktop.FileManager1\nExec={exe} --dbus-activation\n")
        except OSError:
            ok = False
        return ok

    def glass_active(self):
        return bool(self.cfg["blur"]) and self.kwin is not None and self.kwin.available()

    def refresh_blur(self):
        for w in self.windows:
            w.update_blur()
            if w.ql and w.ql.isVisible():
                w.ql.update_blur()

    def apply_theme(self):
        glass = None
        if self.glass_active():
            g = self.cfg["glass"] if isinstance(self.cfg["glass"], int) else cristal_glass_default()
            glass = g / 100
        self.theme = Theme(self.is_dark(), self.accent(), glass)
        self.app.setPalette(self.theme.palette())
        self.app.setStyleSheet(self.theme.qss())
        for w in self.app.allWidgets():
            w.update()
        try:
            import terminal_core as tc
            tc.S.theme = tc.Theme(self.theme.dark, None)
        except Exception:
            pass
        self.refresh_blur()

    def apply_hidden(self):
        for w in self.windows:
            w.A["hidden"].setChecked(self.cfg["show_hidden"])
            for t in w.tabs():
                for p in t.panes:
                    p.apply_filters()
                    p._schedule_status()

    def repaint_views(self):
        for w in self.windows:
            for t in w.tabs():
                for p in t.panes:
                    for v in (p.icon_view, p.list_view, p.column_view, p.results_view):
                        v.viewport().update()
                    for c in p.column_view.findChildren(QAbstractItemView):
                        c.viewport().update()

    def rebuild_sidebars(self):
        for w in self.windows:
            w.sidebar.rebuild()
            w.sidebar.sync(w.active)

    def refresh_trash_state(self):
        for w in self.windows:
            for t in w.tabs():
                for p in t.panes:
                    if p.in_trash():
                        p._update_banner()

    def select_in_windows(self, target, results):
        for w in self.windows:
            p = w.active
            if p and p.mode == "dir" and p.path == target:
                p.select_paths_later(results)

    def default_path(self):
        k = self.cfg["new_window_path"]
        L = QStandardPaths.StandardLocation
        loc = {"desktop": L.DesktopLocation, "documents": L.DocumentsLocation, "downloads": L.DownloadLocation}.get(k)
        if k == "recents":
            return {"type": "recents"}
        if loc:
            p = QStandardPaths.writableLocation(loc)
            if p and os.path.isdir(p):
                return p
        return HOME

    def new_window(self, paths=None):
        w = MainWindow(paths)
        self.windows.append(w)
        w.show()
        w.raise_()
        w.activateWindow()
        return w

    def open_uris(self, uris, kind="folders"):
        nets = [u for u in uris if u and is_url(u) and not u.startswith("trash:")]
        if nets:
            w = self.windows[0] if self.windows else self.new_window()
            for u in nets:
                self.open_url(u, w, new_tab=True)
            uris = [u for u in uris if u not in nets]
            if not uris:
                return
        paths = [to_path(u) for u in uris if u]
        if kind == "props":
            for p in paths:
                InfoDialog.show_for(p, self.windows[0] if self.windows else None)
            return
        if not paths:
            self.new_window()
            return
        if kind == "items":
            groups = {}
            for p in paths:
                groups.setdefault(os.path.dirname(p), []).append(p)
            for d, items in groups.items():
                w = self.new_window([d])
                QTimer.singleShot(300, lambda w=w, items=items: w.active.select_paths_later(items))
            return
        self.new_window(paths)

    def open_file(self, path, win):
        info = QFileInfo(path)
        if path.endswith(".desktop"):
            e = AppsDB.parse(path)
            if e and e.get("exec"):
                e["id"] = os.path.basename(path)
                b = QMessageBox.question(win, "Ejecutar", f"¿Quieres ejecutar «{e['name']}»?")
                if b == QMessageBox.StandardButton.Yes:
                    self.apps.launch(e, [])
                return
        mime = self.icons.mime(path).name()
        exe_types = ("application/x-executable", "application/x-pie-executable", "application/vnd.appimage",
                     "application/x-sharedlib", "application/x-shellscript", "application/x-iso9660-appimage")
        if info.isExecutable() and mime in exe_types:
            box = QMessageBox(win)
            box.setWindowTitle("Archivo ejecutable")
            box.setText(f"“{info.fileName()}” es un programa ejecutable. ¿Qué quieres hacer?")
            run = box.addButton("Ejecutar", QMessageBox.ButtonRole.AcceptRole)
            opn = box.addButton("Abrir", QMessageBox.ButtonRole.ActionRole) if mime == "application/x-shellscript" else None
            box.addButton("Cancelar", QMessageBox.ButtonRole.RejectRole)
            box.exec()
            if box.clickedButton() is run:
                QProcess.startDetached(path, [], os.path.dirname(path))
                return
            if opn is None or box.clickedButton() is not opn:
                return
        if not QDesktopServices.openUrl(QUrl.fromLocalFile(path)):
            AppChooser([path], win).exec()

    def quit(self):
        for w in list(self.windows):
            w.close()


# ════════════════════════════════════════════════════════════════════ D-Bus (instancia única + FileManager1)
if HAVE_DBUS:
    @pyqtClassInfo("D-Bus Interface", "org.freedesktop.FileManager1")
    class FM1Adaptor(QDBusAbstractAdaptor):
        def __init__(self, parent):
            super().__init__(parent)

        @pyqtSlot("QStringList", str)
        def ShowFolders(self, uris, startup_id):
            S.open_uris(uris, "folders")

        @pyqtSlot("QStringList", str)
        def ShowItems(self, uris, startup_id):
            S.open_uris(uris, "items")

        @pyqtSlot("QStringList", str)
        def ShowItemProperties(self, uris, startup_id):
            S.open_uris(uris, "props")

    @pyqtClassInfo("D-Bus Interface", DBUS_SERVICE)
    class AppAdaptor(QDBusAbstractAdaptor):
        def __init__(self, parent):
            super().__init__(parent)

        @pyqtSlot(str)
        def Open(self, payload):
            try:
                paths = json.loads(payload)
            except ValueError:
                paths = []
            S.open_uris(paths, "folders")


def dbus_forward(paths):
    if not HAVE_DBUS or os.environ.get("TAHOE_FILES_NEW_INSTANCE"):
        return False
    try:
        bus = QDBusConnection.sessionBus()
        if not bus.isConnected():
            return False
        if not bus.interface().isServiceRegistered(DBUS_SERVICE).value():
            return False
        iface = QDBusInterface(DBUS_SERVICE, "/org/freedesktop/FileManager1", DBUS_SERVICE, bus)
        iface.setTimeout(4000)
        msg = iface.call("Open", json.dumps(paths))
        return msg.type() != QDBusMessage.MessageType.ErrorMessage
    except Exception:
        return False


def dbus_register(app):
    if not HAVE_DBUS:
        return None
    try:
        bus = QDBusConnection.sessionBus()
        if not bus.isConnected():
            return None
        holder = QObject(app)
        FM1Adaptor(holder)
        AppAdaptor(holder)
        bus.registerObject("/org/freedesktop/FileManager1", holder)
        bus.registerService(DBUS_SERVICE)
        bus.registerService("org.freedesktop.FileManager1")
        return holder
    except Exception:
        return None


# ════════════════════════════════════════════════════════════════════ main
def diagnose():
    """Explica en la terminal por qué hay (o no hay) desenfoque."""
    global S
    import PyQt6
    # PyQt aborta el proceso ante un error no capturado: mejor anotarlo y seguir abierta
    sys.excepthook = lambda *a: traceback.print_exception(*a)
    app = QApplication(sys.argv[:1])
    S = Services(app)
    S.cfg = Config()
    print(f"Archivos {APP_VERSION}")
    print(f"  Plataforma Qt     : {QGuiApplication.platformName()}")
    print(f"  Qt                : {QLibraryInfo.version().toString()} en {QLibraryInfo.path(QLibraryInfo.LibraryPath.LibrariesPath)}")
    print(f"  PyQt6             : {os.path.dirname(PyQt6.__file__)}")
    g = KWinGlass()
    print(f"  KWindowEffects    : {'cargado' if g.ok else 'NO — ' + g.reason}")
    if g.ok:
        fx = g.effects()
        print(f"  Efectos de KWin   : {', '.join(fx) if fx else ('(ninguno)' if fx == [] else '(no se pudo consultar por D-Bus: ' + (g.dbus_error or '?') + ')')}")
        cp = configparser.ConfigParser(strict=False, interpolation=None)
        try:
            cp.read(os.path.join(XDG_CONFIG, "kwinrc"), encoding="utf-8")
            keys = [f"{k}={v}" for k, v in cp.items("Plugins") if "blur" in k] if cp.has_section("Plugins") else []
        except Exception:
            keys = []
        print(f"  kwinrc [Plugins]  : {', '.join(keys) or '(sin claves de desenfoque: valor por defecto, activo)'}")
        print(f"  Desenfoque activo : {'sí' if g.blur_loaded() else 'NO — activa «Desenfoque» en Efectos de escritorio'}")
        print(f"  Contraste         : {'sí' if (fx is None or 'contrast' in fx) else 'no'}")
    print(f"  Opción «vidrio»   : {'activada' if S.cfg['blur'] else 'DESACTIVADA en Preferencias'}")
    return 0


def main():
    global S
    args = sys.argv[1:]
    if "--help" in args or "-h" in args:
        print(f"Uso: {APP_ID} [CARPETA|ARCHIVO|URI...]\n\nGestor de archivos con estética macOS Tahoe para KDE Plasma.")
        return 0
    if "--version" in args:
        print(f"{APP_NAME} {APP_VERSION}")
        return 0
    if "--diagnostico" in args:
        return diagnose()
    urls = [a for a in args if is_url(a) and not a.startswith("trash:")]
    paths = [to_path(a) for a in args if not a.startswith("-") and a not in urls]
    QApplication.setDesktopFileName(APP_ID)
    # PyQt aborta el proceso ante un error no capturado: mejor anotarlo y seguir abierta
    sys.excepthook = lambda *a: traceback.print_exception(*a)
    app = QApplication(sys.argv[:1])
    app.setApplicationName(APP_ID)
    app.setApplicationDisplayName(APP_NAME)
    app.setApplicationVersion(APP_VERSION)
    if "--dbus-activation" in args:
        if HAVE_DBUS and QDBusConnection.sessionBus().interface().isServiceRegistered(DBUS_SERVICE).value():
            return 0   # ya hay una ventana abierta que atiende las llamadas
    elif dbus_forward(paths + urls):
        return 0
    S = Services(app)
    S.init()
    S.dbus = dbus_register(app)
    os.makedirs(TRASH_FILES, exist_ok=True)
    os.makedirs(TRASH_INFO, exist_ok=True)
    groups = []
    for p in paths:
        if os.path.isdir(p):
            groups.append(p)
        elif os.path.lexists(p):
            groups.append(p)  # navigate() selecciona el archivo
    if "--dbus-activation" in args:
        # lanzado por D-Bus (p. ej. «Mostrar en carpeta»): la llamada abrirá la ventana
        QTimer.singleShot(15000, lambda: (not S.windows) and app.quit())
    else:
        w = S.new_window(groups or None)
        for u in urls:
            S.open_url(u, w, new_tab=True)
    app.setQuitOnLastWindowClosed(True)
    return app.exec()


if __name__ == "__main__":
    sys.exit(main())
