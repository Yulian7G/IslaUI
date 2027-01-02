#!/bin/sh
# Pone o quita IslaStage en KWin (guion y animaciones):  stage.sh on [x y ancho alto]... | off
# Cada grupo de cuatro medidas es una pantalla con columna: en las demás no hace nada.
aqui=$(cd "$(dirname "$0")" && pwd)
previos="${XDG_RUNTIME_DIR:-/tmp}/islaui-stage-efectos"
kwin() { busctl --user call org.kde.KWin /Scripting org.kde.kwin.Scripting "$@" >/dev/null 2>&1; }
efectos() { busctl --user call org.kde.KWin /Effects org.kde.kwin.Effects "$@" 2>/dev/null; }
kwin unloadScript s islaui-stage
efectos unloadEffect s islaui_stage >/dev/null
if [ "$1" = on ]; then
    dir="${XDG_DATA_HOME:-$HOME/.local/share}/kwin/effects/islaui_stage"
    rm -rf "${dir:?}"; mkdir -p "$dir" && cp -r "$aqui/../stage-efecto/." "$dir/"
    # el guion de KWin va en una copia, para escribirle la pantalla
    guion="${XDG_RUNTIME_DIR:-/tmp}/islaui-stage.js"
    cp "$aqui/stage.js" "$guion"
    shift
    lista=""
    while [ $# -ge 4 ]; do
        case "$1$2$3$4" in *[!0-9-]*) break ;; esac
        lista="$lista${lista:+, }{ x: $1, y: $2, width: $3, height: $4 }"
        shift 4
    done
    # apps marcadas en la columna (solo caracteres de un identificador de app)
    juntas=$(printf '%s' "$ISLA_JUNTAS" | tr -cd 'A-Za-z0-9._ -' | tr ' ' '\n' | sed '/^$/d; s/.*/"&"/' | paste -sd, -)
    [ -z "$juntas" ] || sed -i "s/^var JUNTAS = \[\];/var JUNTAS = [$juntas];/" "$guion"
    [ "$ISLA_ACOMODAR" != 1 ] || sed -i "s/^var ACOMODAR = false;/var ACOMODAR = true;/" "$guion"
    [ -z "$lista" ] || sed -i "s/^var PANTALLAS = \[\];/var PANTALLAS = [$lista];/" "$dir/contents/code/main.js" "$guion"
    efectos loadEffect s islaui_stage >/dev/null
    # la animación normal de minimizar solo se aparta si la nuestra cargó de verdad
    if [ "$(efectos isEffectLoaded s islaui_stage)" = "b true" ]; then
        for e in squash magiclamp islaui_minimizar; do
            if [ "$(efectos isEffectLoaded s $e)" = "b true" ]; then
                efectos unloadEffect s $e >/dev/null
                grep -qx $e "$previos" 2>/dev/null || echo $e >> "$previos"
            fi
        done
    fi
    kwin loadScript ss "$guion" islaui-stage && kwin start
elif [ -f "$previos" ]; then
    while read -r e; do efectos loadEffect s "$e" >/dev/null; done < "$previos"
    rm -f "$previos"
fi
