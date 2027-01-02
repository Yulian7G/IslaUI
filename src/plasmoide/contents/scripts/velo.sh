#!/bin/sh
# Pone en KWin el efecto que funde el fondo del centro de control.
aqui=$(cd "$(dirname "$0")" && pwd)
dir="${XDG_DATA_HOME:-$HOME/.local/share}/kwin/effects/islaui_velo"
efectos() { busctl --user call org.kde.KWin /Effects org.kde.kwin.Effects "$@" 2>/dev/null; }
rm -rf "${dir:?}"; mkdir -p "$dir" && cp -r "$aqui/../velo-efecto/." "$dir/" || exit 1
kwriteconfig6 --file kwinrc --group Plugins --key islaui_veloEnabled true
efectos unloadEffect s islaui_velo >/dev/null
efectos loadEffect s islaui_velo >/dev/null
efectos isEffectLoaded s islaui_velo
