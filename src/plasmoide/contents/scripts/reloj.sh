#!/bin/sh
# Reloj de IslaUI: reloj mundial, alarmas, cronómetro y temporizadores.
#   reloj.sh poner | quitar | abrir
yo=$(readlink -f "$0")
aqui=$(dirname "$yo")
datos=${XDG_DATA_HOME:-$HOME/.local/share}
cfg=${XDG_CONFIG_HOME:-$HOME/.config}
entrada="$datos/applications/org.islaui.reloj.desktop"
icono="$datos/icons/hicolor/scalable/apps/islaui-reloj.svg"

# en el dock de IslaUI, una sola vez: si la quitas, no vuelve al actualizar
anclar() {
    d=$cfg/dynamic-island
    mkdir -p "$d"
    [ -e "$d/reloj-en-dock" ] && return 0
    sh "$aqui/dock.sh" get >/dev/null
    lista=$(head -n1 "$d/dock-launchers")
    case "$lista" in
    *applications:org.islaui.reloj.desktop*) ;;
    *) sh "$aqui/dock.sh" set "${lista:+$lista,}applications:org.islaui.reloj.desktop" ;;
    esac
    : > "$d/reloj-en-dock"
}

desanclar() {
    d=$cfg/dynamic-island
    rm -f "$d/reloj-en-dock"
    [ -e "$d/dock-launchers" ] && sed -i 's/,\{0,1\}applications:org\.islaui\.reloj\.desktop//g; s/^,//' "$d/dock-launchers"
}

case "$1" in
poner)
    mkdir -p "$datos/applications" "$(dirname "$icono")"
    cp "$aqui/reloj.svg" "$icono"
    cat > "$entrada" <<FIN
[Desktop Entry]
Type=Application
Name=Reloj
Comment=Reloj mundial, alarmas, cronómetro y temporizadores
Exec=sh "$yo" abrir
Icon=islaui-reloj
Categories=Utility;Clock;
Keywords=alarma;temporizador;cronómetro;hora;
StartupWMClass=org.islaui.reloj
FIN
    anclar
    python3 -B "$aqui/reloj_motor.py" programar || true
    python3 -B "$aqui/regla-ventanas.py" poner || true
    kbuildsycoca6 >/dev/null 2>&1 || true ;;
quitar)
    # tus alarmas y ciudades se conservan; solo dejan de sonar
    python3 -B "$aqui/reloj_motor.py" quitar || true
    rm -f "$entrada" "$icono"
    desanclar
    python3 -B "$aqui/regla-ventanas.py" quitar reloj || true
    kbuildsycoca6 >/dev/null 2>&1 || true ;;
abrir)
    python3 -c "import PyQt6.QtQml, PyQt6.QtNetwork" 2>/dev/null && exec python3 -B "$aqui/reloj_isla.py"
    notify-send -a IslaUI -i islaui-reloj "Reloj" "Para Reloj instala el paquete python3-pyqt6." 2>/dev/null ;;
*) echo "Uso: reloj.sh poner | quitar | abrir"; exit 2 ;;
esac
