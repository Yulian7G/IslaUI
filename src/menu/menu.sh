#!/bin/sh
# Menú del escritorio de IslaUI.   menu.sh poner | quitar
# Si no se puede compilar, se queda el menú de Plasma: nunca deja el escritorio sin menú.
aqui=$(cd "$(dirname "$0")" && pwd)
cfg=plasma-org.kde.plasma.desktop-appletsrc
destino="${ISLA_PLUGINS:-/usr/lib64/qt6/plugins}/plasma/containmentactions"

poner_en() {   # poner_en <plugin>
    kwriteconfig6 --file "$cfg" --group ActionPlugins --group 0 --key "RightButton;NoModifier" "$1"
}

# el selector de fondos de Plasma deja de salir al buscar: queda el de IslaUI
ajeno=/usr/share/applications/kcm_wallpaper.desktop
oculto="${XDG_DATA_HOME:-$HOME/.local/share}/applications/kcm_wallpaper.desktop"
mio() { grep -qsx 'X-IslaUI-Oculto=true' "$oculto"; }
ocultar_selector() {
    [ -f "$ajeno" ] || return 0
    [ ! -e "$oculto" ] || mio || return 0      # si ya tenías el tuyo, no se toca
    mkdir -p "$(dirname "$oculto")"
    sed -e '/^NoDisplay=/d' -e 's/^\[Desktop Entry\]$/&\nNoDisplay=true\nX-IslaUI-Oculto=true/' "$ajeno" > "$oculto"
}

case "$1" in
poner)
    command -v cmake >/dev/null || exit 1
    obra=$(mktemp -d) || exit 1
    if ! { cmake -S "$aqui" -B "$obra" -DCMAKE_BUILD_TYPE=Release && cmake --build "$obra"; } >"$obra.log" 2>&1; then
        echo "No se pudo compilar el menú del escritorio: sigue el de Plasma."
        echo "En Fedora falta seguramente:  sudo dnf install libplasma-devel extra-cmake-modules"
        grep -m 6 -i "error" "$obra.log" || tail -n 8 "$obra.log"
        cp "$obra.log" "$HOME/islaui-menu.log"
        rm -rf "${obra:?}" "${obra:?}.log"
        exit 1
    fi
    echo "Se pide tu contraseña para instalar el menú del escritorio:"
    if sudo install -Dm755 "$obra/org.islaui.menu.so" "$destino/org.islaui.menu.so"; then
        poner_en org.islaui.menu
        ocultar_selector
    fi
    rm -rf "${obra:?}" "${obra:?}.log"
    ;;
quitar)
    poner_en org.kde.contextmenu
    if mio; then rm -f "$oculto"; fi
    [ -e "$destino/org.islaui.menu.so" ] && sudo rm -f "$destino/org.islaui.menu.so"
    ;;
*) echo "uso: $0 poner|quitar"; exit 2 ;;
esac
exit 0
