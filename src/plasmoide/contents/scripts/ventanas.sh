#!/bin/sh
# Animaciones de ventanas propias: abrir/cerrar, minimizar, maximizar y menús (efectos de KWin).  Uso: ventanas.sh poner|quitar
aqui=$(cd "$(dirname "$0")" && pwd)
data="${XDG_DATA_HOME:-$HOME/.local/share}"
cfg="${XDG_CONFIG_HOME:-$HOME/.config}"
ids="islaui_ventanas islaui_minimizar islaui_maximizar islaui_menus"
efectos="$data/kwin/effects"
antes="$cfg/dynamic-island/ventanas.antes"
otros="scale fade glide squash magiclamp maximize fadingpopups"

kwin() { busctl --user call org.kde.KWin /Effects org.kde.kwin.Effects "$1" s "$2" 2>/dev/null; }
pon() {
    if [ -n "$2" ]; then kwriteconfig6 --file kwinrc --group Plugins --key "$1Enabled" "$2"
    else kwriteconfig6 --file kwinrc --group Plugins --key "$1Enabled" --delete; fi
}
quitar() {
    for id in $ids; do
        kwin unloadEffect "$id" >/dev/null
        pon "$id" ""
        rm -rf "${efectos:?}/$id"
    done
    [ -e "$antes" ] || return 0
    while IFS='=' read -r e v; do pon "$e" "$v"; done < "$antes"
    rm -f "$antes"
    busctl --user call org.kde.KWin /KWin org.kde.KWin reconfigure >/dev/null 2>&1
}

# con IslaStage puesto, al minimizar manda su animación
respetar_stage() {
    [ "$(kwin isEffectLoaded islaui_stage)" = "b true" ] || return 0
    for e in squash magiclamp islaui_minimizar; do kwin unloadEffect "$e" >/dev/null; done
}
# las de Plasma vuelven a como estaban, y se cargan ya (reconfigurar no las carga solo)
plasma() {
    quitar
    for e in $otros; do
        v=$(kreadconfig6 --file kwinrc --group Plugins --key "${e}Enabled")
        case "$e:$v" in *:true|scale:|squash:|maximize:|fadingpopups:) kwin loadEffect "$e" >/dev/null ;; esac
    done
    respetar_stage
}

case "$1" in
poner)
    # lo elegido en Configuración de Isla → IslaUI → Animaciones
    if grep -q '"animaciones": *"plasma"' "$cfg/islaui/ajustes.json" 2>/dev/null; then plasma; exit 0; fi
    mkdir -p "$efectos" "$cfg/dynamic-island"
    for id in $ids; do
        rm -rf "${efectos:?}/$id"
        cp -r "$aqui/../efecto/$id" "$efectos/$id" || exit 1
    done
    # se apunta una sola vez cómo estaba cada animación de Plasma
    touch "$antes"
    for e in $otros; do
        grep -q "^$e=" "$antes" || printf '%s=%s\n' "$e" "$(kreadconfig6 --file kwinrc --group Plugins --key "${e}Enabled")" >> "$antes"
    done
    for e in $otros; do pon "$e" false; kwin unloadEffect "$e" >/dev/null; done
    for id in $ids; do pon "$id" true; done
    busctl --user call org.kde.KWin /KWin org.kde.KWin reconfigure >/dev/null 2>&1
    for id in $ids; do
        kwin unloadEffect "$id" >/dev/null
        # si KWin no acepta alguno, se deja todo como estaba
        [ "$(kwin loadEffect "$id")" != "b false" ] || { plasma; exit 1; }
    done
    respetar_stage
    ;;
quitar) quitar ;;
*) echo "Uso: ventanas.sh poner|quitar"; exit 1 ;;
esac
