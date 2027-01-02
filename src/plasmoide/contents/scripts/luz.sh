#!/bin/sh
# Luz nocturna de KWin:  estado | cambiar   (responde 1 si la pantalla está cálida, 0 si no)
# Si tienes un horario puesto en Plasma, se respeta: solo se pausa o se reanuda.
previo="${XDG_CONFIG_HOME:-$HOME/.config}/islaui/luz-antes"
prop() { busctl --user get-property org.kde.KWin /org/kde/KWin/NightLight org.kde.KWin.NightLight "$1" 2>/dev/null | awk '{print $2}'; }
calida() { t=$(prop currentTemperature); [ -n "$t" ] && [ "$t" -lt 6000 ]; }
pausa() { busctl --user call org.kde.kglobalaccel /component/kwin org.kde.kglobalaccel.Component invokeShortcut s "Toggle Night Color" >/dev/null 2>&1; }
leer() { kreadconfig6 --file kwinrc --group NightColor --key "$1" --default "$2"; }
poner() { kwriteconfig6 --file kwinrc --group NightColor --key "$1" --notify "$2"; }
if [ "$1" = cambiar ]; then
    if calida; then
        if [ -f "$previo" ]; then       # la forzamos nosotros: se deja como estaba
            IFS='|' read -r activa modo < "$previo"; rm -f "$previo"
            poner Mode "$modo"; poner Active "$activa"
            sleep 2; calida && [ "$activa" = true ] && pausa
        else
            pausa
        fi
    else
        [ "$(prop inhibited)" = true ] && { pausa; sleep 2; }
        if ! calida; then
            mkdir -p "$(dirname "$previo")"
            [ -f "$previo" ] || printf '%s|%s\n' "$(leer Active false)" "$(leer Mode DarkLight)" > "$previo"
            poner Mode Constant; poner Active true
        fi
    fi
    sleep 2
fi
calida && echo 1 || echo 0
