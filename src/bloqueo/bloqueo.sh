#!/usr/bin/env bash
# IslaUI: pantalla de bloqueo y menú de apagado.
# Uso: bloqueo.sh poner | reparar | estado | quitar | probar | probar-apagado
#
# Antes de Plasma 6.8 el menú de apagado sale del tema global activo: se cubre igual, en tu carpeta.
# No toca plasmashellrc ni tus paneles. Crea en tu carpeta una copia por enlaces del paquete de Plasma y
# cambia solo contents/lockscreen y contents/logout/Logout.qml. Se revisa antes de cada arranque de Plasma.
set -u
ID=org.kde.plasma.desktop
data="${XDG_DATA_HOME:-$HOME/.local/share}"
cfg="${XDG_CONFIG_HOME:-$HOME/.config}"
APP="$data/islaui/bloqueo"
FILES="$APP/files"
OV="$data/plasma/shells/$ID"
HERE="$(cd "$(dirname "$0")" && pwd)"
DROPIN_DIR="$cfg/systemd/user/plasma-plasmashell.service.d"
DROPIN="$DROPIN_DIR/10-islaui-bloqueo.conf"

sistema() {
    local d IFS=:
    for d in ${ISLAUI_SYSTEM_PKG:-/usr/share:/usr/local/share:${XDG_DATA_DIRS:-}}; do
        [ -f "$d/plasma/shells/$ID/metadata.json" ] && { echo "$d/plasma/shells/$ID"; return; }
    done
}
sello() { { find -L "$1" -printf '%p %T@ %s\n'; find "$FILES" -type f -exec md5sum {} +; } 2>/dev/null | sort | md5sum | cut -d' ' -f1; }
nuestro() { [ -f "$OV/.islaui" ] || [ -f "$OV/.tahoe-shell" ]; }

# el sonido de salida lo toca este menú: al ponerlo o quitarlo se ajusta el aviso de Plasma
sonidos() {
    local a="$HERE/../plasmoide/contents/scripts/ajustes.py"
    [ -f "$a" ] || a="$data/plasma/plasmoids/org.local.dynamicisland/contents/scripts/ajustes.py"
    [ -f "$a" ] && python3 -B "$a" sonidoinicio >/dev/null 2>&1
    return 0
}

# restos del paquete suelto anterior (Tahoe Shell): se sustituye
anterior() {
    rm -f "$DROPIN_DIR/10-tahoe-shell.conf"
    rm -rf "$data/tahoe-shell"
}

armar() {
    local sys="$1" f
    if [ -e "$OV" ] && ! nuestro; then echo "Ya existe $OV y no es de IslaUI. No lo toco."; return 1; fi
    rm -rf "${OV:?}"
    mkdir -p "$(dirname "$OV")"
    cp -rs "$sys" "$OV" || { rm -rf "${OV:?}"; echo "No pude crear la copia por enlaces"; return 1; }
    mkdir -p "$OV/contents/lockscreen" "$OV/contents/logout"
    for f in "$FILES"/lockscreen/*; do
        cp --remove-destination "$f" "$OV/contents/lockscreen/$(basename "$f")" || return 1
    done
    cp --remove-destination "$FILES/Logout.qml" "$FILES/despedida.js" "$FILES/Adios.qml" "$OV/contents/logout/" || return 1
    touch "$OV/.islaui"
    sello "$sys" > "$OV/.islaui-sello"
}

# Plasma 6.3–6.7: el menú de apagado está en el tema global (look-and-feel), no en el paquete de escritorio
antiguo() {
    local v; v=$(plasmashell --version 2>/dev/null | grep -oE '[0-9]+\.[0-9]+' | head -1)
    [ "${v%.*}" = 6 ] && [ "${v#*.}" -lt 8 ]
}
tema_global() { local t; t=$(kreadconfig6 --file kdeglobals --group KDE --key LookAndFeelPackage 2>/dev/null); echo "${t:-org.kde.breeze.desktop}"; }
quitar_menu() {
    local d
    for d in "$data"/plasma/look-and-feel/*/; do
        [ -f "$d/.islaui" ] && rm -rf "${d:?}"
    done
}
armar_menu() {
    antiguo || { quitar_menu; return 0; }
    local id d sys="" mio
    id=$(tema_global); mio="$data/plasma/look-and-feel/$id"
    if [ -e "$mio" ] && [ ! -f "$mio/.islaui" ]; then      # un tema instalado en tu carpeta: solo se cambia ese archivo
        [ -f "$mio/contents/logout/Logout.qml" ] && [ ! -e "$mio/contents/logout/Logout.qml.antes" ] \
            && cp -P "$mio/contents/logout/Logout.qml" "$mio/contents/logout/Logout.qml.antes"
        mkdir -p "$mio/contents/logout" && cp --remove-destination "$FILES/Logout.qml" "$FILES/despedida.js" "$FILES/Adios.qml" "$mio/contents/logout/"
        echo "$mio" > "$APP/menu-en-tema"
        return
    fi
    local IFS=:
    for d in ${ISLAUI_SYSTEM_PKG:-/usr/share:/usr/local/share:${XDG_DATA_DIRS:-}}; do
        [ -f "$d/plasma/look-and-feel/$id/metadata.json" ] && { sys="$d/plasma/look-and-feel/$id"; break; }
    done
    unset IFS
    [ -n "$sys" ] || { echo "No encuentro el tema global $id: el menú de apagado queda como estaba"; return 0; }
    rm -rf "${mio:?}"; mkdir -p "$(dirname "$mio")"
    cp -rs "$sys" "$mio" || { rm -rf "${mio:?}"; return 1; }
    mkdir -p "$mio/contents/logout"
    cp --remove-destination "$FILES/Logout.qml" "$FILES/despedida.js" "$FILES/Adios.qml" "$mio/contents/logout/" || return 1
    touch "$mio/.islaui"
}

quitar() {
    quitar_menu
    local m; m=$(cat "$APP/menu-en-tema" 2>/dev/null)
    if [ -n "$m" ]; then
        if [ -e "$m/contents/logout/Logout.qml.antes" ]; then mv -f "$m/contents/logout/Logout.qml.antes" "$m/contents/logout/Logout.qml"
        else rm -f "$m/contents/logout/Logout.qml"; fi
        rm -f "$m/contents/logout/despedida.js" "$m/contents/logout/Adios.qml"
    fi
    nuestro && rm -rf "${OV:?}"
    rm -f "$DROPIN"; rmdir "$DROPIN_DIR" 2>/dev/null
    rm -rf "${APP:?}"
    anterior
    systemctl --user daemon-reload 2>/dev/null
    return 0
}

case "${1:-}" in
poner)
    sys="$(sistema)"
    [ -n "$sys" ] || { echo "No encuentro el paquete de escritorio de Plasma"; exit 1; }
    mkdir -p "$APP"
    if [ "$HERE" != "$APP" ]; then
        rm -rf "${FILES:?}" && cp -r "$HERE/files" "$FILES" && cp "$0" "$APP/bloqueo.sh" || exit 1
    fi
    armar "$sys" || exit 1
    armar_menu || echo "No se pudo poner el menú de apagado"
    anterior
    mkdir -p "$DROPIN_DIR"
    printf '[Service]\nExecStartPre=-/bin/bash "%s/bloqueo.sh" reparar\n' "$APP" > "$DROPIN"
    systemctl --user daemon-reload 2>/dev/null
    sonidos
    echo "Listo: bloqueo y menú de apagado de IslaUI. Para volver a los de Plasma, desinstala IslaUI con el instalador."
    ;;
reparar)
    [ -d "$FILES" ] || exit 0
    armar_menu
    sys="$(sistema)"
    if [ -z "$sys" ]; then nuestro && rm -rf "${OV:?}"; exit 0; fi
    [ -e "$OV" ] && ! nuestro && exit 0
    if [ "$(cat "$OV/.islaui-sello" 2>/dev/null)" != "$(sello "$sys")" ] || [ -n "$(find "$OV" -xtype l 2>/dev/null | head -1)" ]; then
        armar "$sys"
    fi
    ;;
estado) [ -f "$OV/.islaui" ] && echo "instalado" || echo "no instalado" ;;
quitar) quitar; sonidos; echo "Vuelven el bloqueo y el menú de apagado originales." ;;
probar)
    bin="$(ls /usr/libexec/kscreenlocker_greet /usr/lib*/libexec/kscreenlocker_greet /usr/libexec/kf6/kscreenlocker_greet 2>/dev/null | head -1)"
    [ -n "$bin" ] || bin="$(command -v kscreenlocker_greet)"
    [ -n "$bin" ] || { echo "No encuentro kscreenlocker_greet"; exit 1; }
    echo "Modo de prueba: NO bloquea de verdad. Mueve el ratón; se cierra con tu contraseña o con Ctrl+C."
    exec "$bin" --testing
    ;;
probar-apagado)
    bin="$(command -v ksmserver-logout-greeter || ls /usr/libexec/ksmserver-logout-greeter /usr/lib*/libexec/ksmserver-logout-greeter 2>/dev/null | head -1)"
    [ -n "$bin" ] || { echo "No encuentro ksmserver-logout-greeter"; exit 1; }
    echo "OJO: los botones SÍ apagan de verdad. Para salir pulsa Esc."
    exec "$bin" --windowed
    ;;
*) echo "Uso: bloqueo.sh poner|reparar|estado|quitar|probar|probar-apagado"; exit 1 ;;
esac
