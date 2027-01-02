#!/bin/sh
# «Reportar un problema»: junta en un texto lo necesario para entender un fallo. No envía nada.
# Uso: reporte.sh [abrir]
destino=$(xdg-user-dir DOWNLOAD 2>/dev/null)
[ -d "$destino" ] && [ "$destino" != "$HOME" ] || destino="$HOME/Descargas"
mkdir -p "$destino"
archivo="$destino/reporte-islaui-$(date +%Y%m%d-%H%M%S).txt"
data="${XDG_DATA_HOME:-$HOME/.local/share}"

# fuera datos personales: carpeta, usuario, nombre del equipo, correos, direcciones y claves
limpiar() {
    u=$(id -un); h=$(uname -n)
    sed -E -e "s|$HOME|~|g" -e "s/\b$u\b/usuario/g" -e "s/\b$h\b/equipo/g" \
        -e 's/[[:alnum:]._%+-]+@[[:alnum:].-]+\.[[:alpha:]]{2,}/[correo]/g' \
        -e 's#(https?|file)://[^ "'"'"']+#[dirección]#g' \
        -e 's/([[:xdigit:]]{2}:){5}[[:xdigit:]]{2}/[mac]/g' \
        -e 's/\b([0-9]{1,3}\.){3}[0-9]{1,3}\b/[ip]/g' \
        -e 's/[A-Za-z0-9_-]{32,}/[oculto]/g' \
        -e 's/\x1b\[[0-9;]*m//g'
}
titulo() { printf '\n===== %s =====\n' "$1"; }

{
    echo "Reporte de IslaUI · $(date '+%Y-%m-%d %H:%M')"
    titulo "Versiones"
    sed -n 's/.*"Version": *"\([^"]*\)".*/IslaUI \1/p' "$data/plasma/plasmoids/org.local.dynamicisland/metadata.json" 2>/dev/null
    sed -n 's/^PRETTY_NAME=//p' /etc/os-release
    plasmashell --version 2>/dev/null
    kwin_wayland --version 2>/dev/null
    echo "Kernel $(uname -r) · sesión ${XDG_SESSION_TYPE:-?}"
    titulo "Equipo"
    sed -n 's/^model name[^:]*: //p' /proc/cpuinfo | head -1
    sed -n 's/^MemTotal: *//p' /proc/meminfo
    (command -v lspci >/dev/null && lspci | grep -iE 'vga|3d|display' | cut -d' ' -f2-)
    titulo "Monitores"
    timeout 5 kscreen-doctor -o 2>/dev/null | grep -E 'Output:|Geometry:|Scale:|priority|enabled' | sed -E 's/(Output: [0-9]+ [^ ]+).*/\1/'
    titulo "Partes instaladas"
    cat "$data/islaui/partes" 2>/dev/null | tr '\n' ' '; echo
    titulo "Errores de Plasma (desde que encendiste)"
    journalctl --user -u plasma-plasmashell -b --no-pager -o cat 2>/dev/null | grep -iE 'qml|islaui|dynamicisland|error|segfault|crash|fail' | grep -v 'already running' | tail -n 150
    titulo "Cierres inesperados"
    journalctl -b --no-pager -o cat 2>/dev/null | grep -E '(plasmashell|kwin_wayland).*(dumped core|segfault)' | tail -n 20
    titulo "Rescates"
    tail -n 20 "$data/islaui/rescate.log" 2>/dev/null
    titulo "Instalador (final)"
    tail -n 100 "$HOME/islaui-instalador.log" 2>/dev/null
} | limpiar > "$archivo"

echo "$archivo"
[ "${1:-}" != abrir ] || xdg-open "$archivo" >/dev/null 2>&1 &
