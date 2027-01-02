#!/bin/sh
# Sonido que pide una app en su notificación.   sonido-aviso.sh <nombre-del-tema> [archivo]
# Va fuera de Plasma a propósito: si el audio se atasca, se atasca este proceso y no el escritorio.
# Los dos datos vienen de la app que avisa: se tratan como texto, nunca como órdenes.
nombre=$1
archivo=${2#file://}
conf="${XDG_CONFIG_HOME:-$HOME/.config}/kdeglobals"
data="${XDG_DATA_HOME:-$HOME/.local/share}"

clave() {   # clave <nombre> : valor en el apartado [Sounds] de kdeglobals
    [ -r "$conf" ] || return 0
    sed -n "/^\[Sounds\]/,/^\[/s/^$1=//p" "$conf" | head -n 1
}
[ "$(clave Enable)" != false ] || exit 0

suena() {
    case "$1" in *.oga|*.ogg|*.wav|*.flac|*.mp3|*.opus) ;; *) return 1 ;; esac
    [ -f "$1" ] && [ -r "$1" ] || return 1
    if command -v pw-play >/dev/null 2>&1; then timeout 10 pw-play "$1" 2>/dev/null
    else timeout 10 paplay "$1" 2>/dev/null; fi
    exit 0
}

case "$archivo" in /*) suena "$archivo" ;; esac

case "$nombre" in ''|*[!A-Za-z0-9._-]*) exit 0 ;; esac
tema=$(clave Theme)
case "$tema" in ''|*[!A-Za-z0-9._-]*) tema=ocean ;; esac
for t in "$tema" ocean freedesktop; do
    for base in "$data/sounds" /usr/local/share/sounds /usr/share/sounds; do
        for ext in oga ogg wav; do
            suena "$base/$t/stereo/$nombre.$ext"
        done
    done
done
exit 0
