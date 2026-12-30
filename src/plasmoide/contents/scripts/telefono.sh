#!/bin/sh
# Enviar al teléfono con KDE Connect:
#   telefono.sh lista | enviar <id> <nombre> <archivo>... | enviar-texto <id> <nombre> <archivo-texto> | pegar
if [ "$1" = "pegar" ]; then
    cache="${XDG_CACHE_HOME:-$HOME/.cache}/islaui/drop-clip"
    mkdir -p "$cache"
    find "$cache" -type f -mmin +1440 -delete 2>/dev/null || true
    if ! command -v wl-paste >/dev/null 2>&1; then
        echo "@sinclip"
        exit 0
    fi
    types=$(wl-paste --list-types 2>/dev/null || true)
    if [ -z "$types" ]; then
        echo "@vacio"
        exit 0
    fi
    # 1) Archivos copiados desde un gestor de archivos (text/uri-list)
    if printf '%s\n' "$types" | grep -qx "text/uri-list"; then
        uris=$(wl-paste --no-newline --type text/uri-list 2>/dev/null | tr -d '\r' | grep -v '^#' | grep -v '^$' || true)
        if [ -n "$uris" ]; then
            printf '%s\n' "$uris" | while IFS= read -r u; do
                case "$u" in file://*) printf 'F|%s\n' "$u" ;; esac
            done > "$cache/uris.out"
            if [ -s "$cache/uris.out" ]; then
                cat "$cache/uris.out"
                rm -f "$cache/uris.out"
                exit 0
            fi
            rm -f "$cache/uris.out"
        fi
    fi
    # 2) Imagen o captura en el portapapeles
    img_mime=""
    img_ext=""
    if printf '%s\n' "$types" | grep -qx "image/png"; then img_mime="image/png"; img_ext="png"
    elif printf '%s\n' "$types" | grep -qx "image/jpeg"; then img_mime="image/jpeg"; img_ext="jpg"
    elif printf '%s\n' "$types" | grep -qx "image/webp"; then img_mime="image/webp"; img_ext="webp"
    fi
    if [ -n "$img_mime" ]; then
        out="$cache/portapapeles-$(date +%Y%m%d-%H%M%S).$img_ext"
        if wl-paste --type "$img_mime" > "$out" 2>/dev/null && [ -s "$out" ]; then
            printf 'I|file://%s\n' "$out"
            exit 0
        fi
        rm -f "$out"
    fi
    # 3) Texto plano o enlace
    txt_mime=""
    if printf '%s\n' "$types" | grep -qx "text/plain;charset=utf-8"; then txt_mime="text/plain;charset=utf-8"
    elif printf '%s\n' "$types" | grep -qx "text/plain"; then txt_mime="text/plain"
    fi
    if [ -n "$txt_mime" ]; then
        out="$cache/texto-$(date +%Y%m%d-%H%M%S).txt"
        if wl-paste --no-newline --type "$txt_mime" > "$out" 2>/dev/null && [ -s "$out" ]; then
            preview=$(tr '\r\n\t' '   ' < "$out" | sed 's/  */ /g; s/^ //; s/ $//' | cut -c1-46)
            printf 'T|%s|%s\n' "$out" "$preview"
            exit 0
        fi
        rm -f "$out"
    fi
    echo "@vacio"
    exit 0
fi
if ! command -v kdeconnect-cli >/dev/null 2>&1; then echo "@falta"; exit 0; fi
case "$1" in
lista) kdeconnect-cli -a --id-name-only 2>/dev/null ;;
enviar)
    id=$2; nombre=$3; shift 3; n=0
    # si el equipo se desconectó mientras tanto, no se da por enviado
    if kdeconnect-cli -a --id-only 2>/dev/null | grep -qxF -- "$id"; then
        for f in "$@"; do kdeconnect-cli -d "$id" --share "$f" >/dev/null 2>&1 && n=$((n + 1)); done
    fi
    if [ "$n" -eq "$#" ] && [ "$n" -gt 0 ]; then echo "@ok $n"
    else echo "@fallo $n $#"; notify-send -a IslaUI -i smartphone "No se pudo enviar a $nombre" "$n de $# archivo(s)"; fi ;;
enviar-texto)
    id=$2; nombre=$3; ruta=$4
    if [ -r "$ruta" ] && kdeconnect-cli -a --id-only 2>/dev/null | grep -qxF -- "$id"; then
        txt=$(cat "$ruta")
        if [ -n "$txt" ] && kdeconnect-cli -d "$id" --share-text "$txt" >/dev/null 2>&1; then
            echo "@ok 1"
            exit 0
        fi
    fi
    echo "@fallo 0 1"; notify-send -a IslaUI -i smartphone "No se pudo enviar a $nombre" "No se pudo enviar el texto" ;;
esac
