#!/bin/bash
# IslaUI — instalador todo en uno · por Julian G · GPL-2.0-or-later
# Uso:  bash instalador.sh      (con --actualizar reinstala lo que ya tenías, sin preguntar qué;
#       --silencioso hace lo mismo sin ventana: lo usa «Actualizaciones de IslaUI»)
export CMAKE_BUILD_PARALLEL_LEVEL="$(nproc 2>/dev/null || echo 2)"   # compilar con todos los núcleos
set -e
msg() { if command -v kdialog >/dev/null; then kdialog --title IslaUI --msgbox "$1"; else echo "$1"; fi; }
salir() {
    if [ "$modo" = --silencioso ]; then      # sin ventana: el fallo se enseña en Configuración
        c="${XDG_CACHE_HOME:-$HOME/.cache}/islaui"; mkdir -p "$c"
        printf '{"estado": "error", "texto": "%s"}' "$(printf '%s' "$1" | tr '\n"\\' ' ..')" > "$c/actualizacion.json"
        exit 1
    fi
    msg "$1"; exit 1
}
modo=$1
if [ "$modo" = --silencioso ]; then      # desde ya se sabe qué proceso lo lleva
    c="${XDG_CACHE_HOME:-$HOME/.cache}/islaui"; mkdir -p "$c"
    printf '{"estado": "instalando", "pid": %s, "paso": 0, "total": 0, "texto": "Preparando…"}' "$$" > "$c/actualizacion.json"
fi

if [ "$1" = --extraer ]; then
    dest=${2:-IslaUI-src}; mkdir -p "$dest"
    tail -n +"$(awk '/^__CARGA__$/{print NR+1; exit}' "$0")" "$0" | tar xz -C "$dest"
    echo "Código extraído en $dest"; exit 0
fi
[ "$(id -u)" != 0 ] || salir "Ejecútalo con tu usuario normal, sin sudo."
[ -n "$WAYLAND_DISPLAY$DISPLAY" ] || salir "Ejecútalo desde tu sesión de escritorio."
. /etc/os-release
plasmashell --version 2>/dev/null | grep -qE " 6\.([3-9]|[1-9][0-9])" || salir "IslaUI necesita KDE Plasma 6.3 o más nuevo."
# los sistemas inmutables no dejan instalar el estilo en /usr
if [ -e /run/ostree-booted ] || [ "$ID" = steamos ]; then
    salir "IslaUI todavía no funciona en sistemas inmutables ($PRETTY_NAME)."
fi

# paquetes según la familia de tu distro
if command -v dnf >/dev/null; then
    deps="gcc-c++ cmake qt6-qtbase-devel qt6-qtdeclarative-devel qt6-qtmultimedia qt6-qtquick3d qt6-qtsvg-devel kf6-kconfig-devel kf6-kcmutils-devel python3-pyqt6 kf6-kwindowsystem kf6-kwindowsystem-devel kf6-kcoreaddons-devel kdecoration-devel layer-shell-qt kdialog wl-clipboard playerctl brightnessctl pulseaudio-utils python3 python3-gobject"
    tengo() { rpm -q --whatprovides "$1" >/dev/null 2>&1; }
    poner="dnf install -y"
elif command -v apt-get >/dev/null; then
    deps="g++ cmake qt6-base-dev qt6-declarative-dev qt6-svg-dev libkf6config-dev libkf6kcmutils-dev python3-pyqt6 python3-pyqt6.qtsvg libkf6windowsystem-dev libkf6coreaddons-dev libkdecorations3-dev qml6-module-org-kde-layershell qml6-module-qtquick-shapes qml6-module-qtmultimedia qml6-module-qtquick3d kdialog wl-clipboard playerctl brightnessctl pulseaudio-utils python3 python3-gi"
    tengo() { dpkg-query -W -f='${Status}' "$1" 2>/dev/null | grep -q "ok installed"; }
    poner="sh -c 'apt-get update; apt-get install -y \"\$@\"' _"
elif command -v pacman >/dev/null; then
    deps="gcc make cmake qt6-base qt6-declarative qt6-multimedia qt6-quick3d qt6-svg kconfig kcmutils python-pyqt6 kwindowsystem kcoreaddons kdecoration layer-shell-qt kdialog wl-clipboard playerctl brightnessctl libpulse python python-gobject"
    tengo() { pacman -T "$1" >/dev/null 2>&1; }
    poner="pacman -S --needed --noconfirm"
elif command -v zypper >/dev/null; then
    deps="gcc-c++ cmake qt6-base-devel qt6-declarative-devel qt6-multimedia-imports qt6-quick3d-imports qt6-svg-devel kf6-kconfig-devel kf6-kcmutils-devel python3-PyQt6 kf6-kwindowsystem-devel kf6-kcoreaddons-devel kdecoration6-devel kdialog wl-clipboard playerctl brightnessctl pulseaudio-utils python3 python3-gobject"
    tengo() { rpm -q --whatprovides "$1" >/dev/null 2>&1; }
    poner="zypper --non-interactive install"
else
    salir "No reconozco el gestor de paquetes de $PRETTY_NAME. IslaUI admite dnf, apt, pacman y zypper."
fi
# el menú del escritorio es un extra: si su paquete no está, todo lo demás se instala igual
if command -v dnf >/dev/null; then extra="libplasma-devel extra-cmake-modules"
elif command -v apt-get >/dev/null; then extra="libplasma-dev extra-cmake-modules"
elif command -v pacman >/dev/null; then extra="libplasma extra-cmake-modules"
else extra="libplasma6-devel kf6-extra-cmake-modules"; fi
faltan_extra=""
for p in $extra; do tengo "$p" || faltan_extra="$faltan_extra $p"; done
if [ -n "$faltan_extra" ]; then
    if command -v kdialog >/dev/null; then eval "pkexec $poner $faltan_extra" || true; else eval "sudo $poner $faltan_extra" || true; fi
fi

dir="${XDG_DATA_HOME:-$HOME/.local/share}/islaui-instalador"
rm -rf "${dir:?}"; mkdir -p "$dir"
tail -n +"$(awk '/^__CARGA__$/{print NR+1; exit}' "$0")" "$0" | tar xz -C "$dir"
partes_puestas() {
    datos="${XDG_DATA_HOME:-$HOME/.local/share}"; conf="${XDG_CONFIG_HOME:-$HOME/.config}"
    # hasta la 1.6 la voz venía con la isla, sin apuntarse aparte: quien la tiene la conserva
    [ ! -d "$datos/islaui/voz/habla" ] || grep -qsx voz "$datos/islaui/partes" || printf 'voz '
    if [ -s "$datos/islaui/partes" ]; then
        tr '\n' ' ' < "$datos/islaui/partes"
    else
        # instalaciones sin lista guardada: se deduce de lo que hay puesto
        partes="isla apps desenfoque"
        [ -e "$conf/isla-tema/anterior" ] && partes="$partes tema"
        [ -d "$datos/islaui/bloqueo" ] && partes="$partes bloqueo"
        [ -e "$conf/isla-tema/splash-anterior" ] && partes="$partes marca"
        echo "$partes"
    fi
}
if [ "$modo" = --silencioso ]; then
    # shellcheck disable=SC2046
    exec python3 "$dir/instalador/silencioso.py" "$dir" $(partes_puestas)
fi
command -v kdialog >/dev/null && kdialog --title IslaUI --passivepopup "Preparando el instalador…" 8 >/dev/null 2>&1 &
build=$(mktemp -d)
{ cmake -S "$dir/instalador" -B "$build" -DCMAKE_BUILD_TYPE=Release && cmake --build "$build"; } >"$HOME/islaui-instalador.log" 2>&1 \
    || salir "No se pudo preparar el instalador. Revisa ~/islaui-instalador.log"
cp "$build/islaui-setup" "$dir/"; rm -rf "${build:?}"
# Wayland saca el icono de la ventana de un .desktop con el mismo nombre que la aplicación
apps="${XDG_DATA_HOME:-$HOME/.local/share}/applications"; mkdir -p "$apps"
printf '[Desktop Entry]\nType=Application\nName=Instalador de IslaUI\nIcon=%s\nExec="%s" "%s"\nNoDisplay=true\n' \
    "$dir/instalador/logo.png" "$dir/islaui-setup" "$dir" > "$apps/org.islaui.instalador.desktop"
command -v kbuildsycoca6 >/dev/null && kbuildsycoca6 >/dev/null 2>&1 || true
if [ "$modo" = --actualizar ]; then
    ISLAUI_ACTUALIZAR=$(partes_puestas); export ISLAUI_ACTUALIZAR
fi
export ISLAUI_SISTEMA="$PRETTY_NAME"
ISLAUI_EQUIPO=$(python3 "$dir/src/plasmoide/contents/scripts/ajustes.py" equipo 2>/dev/null || true); export ISLAUI_EQUIPO
n=${NAME% GNU/Linux}; export ISLAUI_DISTRO="${n% Linux}"
exec "$dir/islaui-setup" "$dir"
