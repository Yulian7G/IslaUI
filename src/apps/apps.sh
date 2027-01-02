#!/bin/sh
# Configuración, Archivos y Terminal de Isla, en tu usuario (~/.local) y sin contraseña.
#   apps.sh poner | quitar
aqui=$(cd "$(dirname "$0")" && pwd)
dock="$aqui/../plasmoide/contents/scripts/dock.sh"
data="${XDG_DATA_HOME:-$HOME/.local/share}"
cfg="${XDG_CONFIG_HOME:-$HOME/.config}"
conf=io.github.cristal.settings
mal=0

anclar() {   # anclar <nombre.desktop> <marca>: una sola vez; si la quitas del dock, no vuelve
    mkdir -p "$cfg/dynamic-island"
    [ -e "$cfg/dynamic-island/$2" ] && return 0
    sh "$dock" get >/dev/null
    list=$(head -n1 "$cfg/dynamic-island/dock-launchers")
    case "$list" in
    *"applications:$1"*) ;;
    *) sh "$dock" set "${list:+$list,}applications:$1" ;;
    esac
    : > "$cfg/dynamic-island/$2"
}

integrar() {   # los Ajustes de IslaUI son ahora un apartado de Configuración: sobra su entrada propia
    mkdir -p "$data/islaui"; : > "$data/islaui/configuracion.islaui"
    rm -f "$data/applications/org.islaui.ajustes.desktop"
}

configuracion() {
    bin="$HOME/.local/bin/cristal-settings"
    sello="$data/islaui/configuracion.sello"
    nuevo=$(cd "$aqui/configuracion" && find . -type f | LC_ALL=C sort | xargs cat | cksum)
    # solo se compila si cambió el código
    if [ -x "$bin" ] && [ "$(cat "$sello" 2>/dev/null)" = "$nuevo" ]; then integrar; return 0; fi
    echo "   Compilando Configuración de Isla (un par de minutos)…"
    obra=$(mktemp -d) || return 1
    cp -r "$aqui/configuracion/." "$obra/src"
    rapido=OFF; [ "$(nproc)" -le 4 ] && rapido=ON
    if cmake -DISLAUI_RAPIDO=$rapido -S "$obra/src" -B "$obra/build" -DCMAKE_BUILD_TYPE=Release -DCMAKE_INSTALL_PREFIX="$HOME/.local" -Wno-dev > "$obra/log" 2>&1 \
        && cmake --build "$obra/build" -j"$(nproc)" >> "$obra/log" 2>&1 \
        && rm -f "$bin" && cmake --install "$obra/build" >> "$obra/log" 2>&1; then
        d="$HOME/.local/share/applications/$conf.desktop"
        sed -i "s|^Exec=cristal-settings|Exec=$bin|" "$d"
        mkdir -p "$data/islaui"; printf '%s\n' "$nuevo" > "$sello"
        integrar
        rm -rf "${obra:?}"
    else
        tail -n 25 "$obra/log"
        echo "No se pudo compilar. En Fedora faltan seguramente estos paquetes:"
        echo "  sudo dnf install cmake gcc-c++ qt6-qtbase-devel qt6-qtdeclarative-devel qt6-qtsvg-devel kf6-kconfig-devel kf6-kwindowsystem-devel kf6-kcoreaddons-devel kf6-kcmutils-devel"
        rm -rf "${obra:?}"
        return 1
    fi
}

case "$1" in
poner)
    sh "$aqui/../fondos/fondos.sh" poner || mal=1
    if configuracion; then anclar "$conf.desktop" configuracion-en-dock; else mal=1; fi
    if (cd "$aqui/archivos" && bash install.sh); then anclar tahoe-files.desktop archivos-en-dock; else mal=1; fi
    if (cd "$aqui/terminal" && sh install.sh); then
        # si ya tenías la terminal anterior en el dock, la nueva ocupa su sitio
        if [ ! -e "$cfg/dynamic-island/terminal-en-dock" ] && grep -q 'applications:tahoe-terminal\.desktop' "$cfg/dynamic-island/dock-launchers" 2>/dev/null; then
            sh "$dock" set "$(head -n1 "$cfg/dynamic-island/dock-launchers" | sed 's/applications:tahoe-terminal\.desktop/applications:terminal-isla.desktop/')"
        fi
        anclar terminal-isla.desktop terminal-en-dock
    else mal=1; fi
    python3 "$aqui/../plasmoide/contents/scripts/regla-ventanas.py" poner || true
    rm -f "${XDG_CACHE_HOME:-$HOME/.cache}/icon-cache.kcache"
    touch "$data/icons/hicolor" 2>/dev/null
    command -v kbuildsycoca6 >/dev/null && kbuildsycoca6 >/dev/null 2>&1
    ;;
quitar)
    sh "$aqui/../fondos/fondos.sh" quitar
    # cristalsettingsrc se conserva: guarda la opacidad que usa el tema
    rm -f "$HOME/.local/bin/cristal-settings" "$HOME/.local/share/applications/$conf.desktop" \
        "$HOME/.local/share/icons/hicolor/scalable/apps/islaui-configuracion.svg" "$data/islaui/configuracion.sello" "$data/islaui/configuracion.islaui"
    [ -d "$data/tahoe-files" ] && bash "$aqui/archivos/uninstall.sh"
    # si Terminal Isla era la predeterminada, vuelve Konsole (si no, Ctrl+Alt+T quedaría sin nada)
    if grep -q '^TerminalService=terminal-isla\.desktop' "$cfg/kdeglobals" 2>/dev/null && command -v kwriteconfig6 >/dev/null; then
        kwriteconfig6 --file kdeglobals --group General --key TerminalApplication konsole
        kwriteconfig6 --file kdeglobals --group General --key TerminalService org.kde.konsole.desktop
        kwriteconfig6 --file kglobalshortcutsrc --group services --group org.kde.konsole.desktop --key _launch Ctrl+Alt+T
        kwriteconfig6 --file kglobalshortcutsrc --group services --group terminal-isla.desktop --key _launch none
    fi
    rm -rf "${data:?}/terminal-isla"
    rm -f "$HOME/.local/bin/terminal-isla" "$data/applications/terminal-isla.desktop" "$data/icons/hicolor/scalable/apps/islaui-terminal.svg"
    for m in configuracion-en-dock archivos-en-dock terminal-en-dock; do rm -f "$cfg/dynamic-island/$m"; done
    [ -e "$cfg/dynamic-island/dock-launchers" ] && sed -i "s/,\{0,1\}applications:io\.github\.cristal\.settings\.desktop//g; s/,\{0,1\}applications:tahoe-files\.desktop//g; s/,\{0,1\}applications:terminal-isla\.desktop//g; s/^,//" "$cfg/dynamic-island/dock-launchers"
    command -v kbuildsycoca6 >/dev/null && kbuildsycoca6 >/dev/null 2>&1
    ;;
*) echo "Uso: apps.sh poner|quitar"; exit 1 ;;
esac
exit $mal
