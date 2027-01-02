#!/bin/sh
# Fondos 4K de IslaUI, como paquetes de fondo de Plasma.   fondos.sh poner | quitar
aqui=$(cd "$(dirname "$0")" && pwd)
data="${XDG_DATA_HOME:-$HOME/.local/share}"
destino="$data/wallpapers"
animado="$data/plasma/wallpapers/org.local.isla.mar"   # el mar en movimiento, como complemento de fondo
lista="oscuro|Oscuro
claro|Claro
isla-dia|Isla de día
isla-noche|Isla de noche
marca|Marca
capsulas|Cápsulas
dunas|Dunas
aurora|Aurora
archipielago|Archipiélago
burbujas|Burbujas
faro|Faro
velero|Velero"

case "$1" in
poner)
    printf '%s\n' "$lista" | while IFS='|' read -r id nombre; do
        p="$destino/islaui-$id"
        mkdir -p "$p/contents/images"
        cp "$aqui/$id.jpg" "$p/contents/images/3840x2400.jpg"
        printf '{ "KPlugin": { "Id": "islaui-%s", "Name": "IslaUI · %s", "Authors": [ { "Name": "Julian G" } ] } }\n' "$id" "$nombre" > "$p/metadata.json"
    done
    rm -rf "${animado:?}"
    mkdir -p "$animado/contents/images"
    cp -r "$aqui/animado/." "$animado/"
    for f in fondo.jpg isla.png mar.frag.qsb reflejo.frag.qsb; do cp "$aqui/../tema/arranque/images/$f" "$animado/contents/images/"; done
    ;;
quitar)
    # igual que las imágenes: si está puesto, se queda para no dejar el escritorio en negro
    grep -qs "wallpaperplugin=org.local.isla.mar" "${XDG_CONFIG_HOME:-$HOME/.config}/plasma-org.kde.plasma.desktop-appletsrc" || rm -rf "${animado:?}"
    # si tienes puesto uno de estos fondos, se quedan: borrarlos dejaría el escritorio sin imagen
    grep -qs "wallpapers/islaui-" "${XDG_CONFIG_HOME:-$HOME/.config}/plasma-org.kde.plasma.desktop-appletsrc" && exit 0
    printf '%s\n' "$lista" | while IFS='|' read -r id nombre; do
        rm -rf "${destino:?}/islaui-${id:?}"
    done
    ;;
*) echo "uso: $0 poner|quitar"; exit 2 ;;
esac
