#!/bin/sh
# "poner": Faro ocupa el lugar de KRunner (atajos y teclear en el escritorio). "quitar": vuelve KRunner.
data="${XDG_DATA_HOME:-$HOME/.local/share}"
cfg="${XDG_CONFIG_HOME:-$HOME/.config}"
unit="$cfg/systemd/user/plasma-krunner.service"
bridge="$data/islaui/spotlight-bridge.py"

# deshace el atajo aparte que ponía la versión anterior
save="$cfg/isla-tema/krunner-atajo"
if [ -e "$save" ]; then
    old=$(cat "$save")
    if [ -n "$old" ]; then kwriteconfig6 --file kglobalshortcutsrc --group services --group org.kde.krunner.desktop --key _launch "$old"
    else kwriteconfig6 --file kglobalshortcutsrc --group services --group org.kde.krunner.desktop --key _launch --delete; fi
    kwriteconfig6 --file kglobalshortcutsrc --group services --group org.islaui.spotlight.desktop --key _launch --delete
    rm -f "$save" "$data/applications/org.islaui.spotlight.desktop"
fi

if [ "$1" = poner ]; then
    /usr/bin/env python3 -c 'from gi.repository import Gio' 2>/dev/null || exit 1
    mkdir -p "$(dirname "$unit")" "$(dirname "$bridge")"
    cp "$(dirname "$0")/spotlight-bridge.py" "$bridge"
    printf '[Unit]\nDescription=Faro de IslaUI (en lugar de KRunner)\nPartOf=graphical-session.target\n\n[Service]\nExecStart=/usr/bin/env python3 "%s"\nType=dbus\nBusName=org.kde.krunner\nSlice=background.slice\n' "$bridge" > "$unit"
    systemctl --user daemon-reload
    kquitapp6 krunner >/dev/null 2>&1 || true
    systemctl --user restart plasma-krunner.service
    # el asistente: icono (en el dock y en las apps) y Meta+Mayús+Espacio
    mkdir -p "$data/applications" "$data/icons/hicolor/scalable/apps"
    cp "$(dirname "$0")/../icons/islaui-asistente.svg" "$data/icons/hicolor/scalable/apps/"
    rm -f "${XDG_CACHE_HOME:-$HOME/.cache}/icon-cache.kcache"     # si no, Plasma sigue mostrando el icono anterior
    printf '[Desktop Entry]\nType=Application\nName=Asistente\nComment=Asistente de IslaUI con Gemini\nIcon=islaui-asistente\nCategories=Utility;\nExec=busctl --user call org.kde.krunner /org/islaui org.islaui.Spotlight Assistant s ""\nStartupNotify=false\nX-KDE-Shortcuts=Meta+Shift+Space\n' > "$data/applications/org.islaui.asistente.desktop"
    kwriteconfig6 --file kglobalshortcutsrc --group services --group org.islaui.asistente.desktop --key _launch "Meta+Shift+Space"
    # se fija en el dock una sola vez: si lo quitas, no vuelve
    mark="$cfg/dynamic-island/asistente-en-dock"
    if [ ! -e "$mark" ]; then
        sh "$(dirname "$0")/dock.sh" get >/dev/null
        list=$(head -n1 "$cfg/dynamic-island/dock-launchers")
        case "$list" in
        *org.islaui.asistente*) ;;
        *) sh "$(dirname "$0")/dock.sh" set "${list:+$list,}applications:org.islaui.asistente.desktop" ;;
        esac
        : > "$mark"
    fi
    # Ajustes: sale en Faro y en el menú de apps
    printf '[Desktop Entry]\nType=Application\nName=Ajustes de IslaUI\nComment=Apariencia, dock y concentración\nIcon=preferences-system\nCategories=Settings;\nExec=busctl --user call org.kde.krunner /org/islaui org.islaui.Spotlight Assistant s "@ajustes"\nStartupNotify=false\n' > "$data/applications/org.islaui.ajustes.desktop"
    # con Configuración de Isla instalada, los ajustes están dentro de ella
    [ -e "$data/islaui/configuracion.islaui" ] && rm -f "$data/applications/org.islaui.ajustes.desktop"
    # Mission Control queda solo en las esquinas activas: se retiran su entrada de menú y su atajo
    rm -f "$data/applications/org.islaui.ventanas.desktop" "$data/icons/hicolor/scalable/apps/islaui-ventanas.svg"
    kwriteconfig6 --file kglobalshortcutsrc --group services --group org.islaui.ventanas.desktop --key _launch --delete
    # la 3.99 fijó Mission Control en el dock: se retira 
    if [ -e "$cfg/dynamic-island/ventanas-en-dock" ]; then
        sed -i 's/,\{0,1\}applications:org\.islaui\.ventanas\.desktop//g; s/^,//' "$cfg/dynamic-island/dock-launchers"
        rm -f "$cfg/dynamic-island/ventanas-en-dock"
    fi
    cp "$(dirname "$0")/../icons/islaui-escenario.svg" "$data/icons/hicolor/scalable/apps/"
    printf '[Desktop Entry]\nType=Application\nName=IslaStage\nComment=La app que usas al centro y las demás a un lado\nIcon=islaui-escenario\nCategories=Utility;\nExec=busctl --user call org.kde.krunner /org/islaui org.islaui.Spotlight Assistant s "@escenario"\nStartupNotify=false\nX-KDE-Shortcuts=Meta+Shift+E\n' > "$data/applications/org.islaui.escenario.desktop"
    kwriteconfig6 --file kglobalshortcutsrc --group services --group org.islaui.escenario.desktop --key _launch "Meta+Shift+E"
    cp "$(dirname "$0")/../icons/islaui-widgets.svg" "$data/icons/hicolor/scalable/apps/"
    printf '[Desktop Entry]\nType=Application\nName=Widgets\nComment=Añade, mueve y quita widgets del escritorio\nIcon=islaui-widgets\nCategories=Utility;\nExec=busctl --user call org.kde.krunner /org/islaui org.islaui.Spotlight Assistant s "@widgets"\nStartupNotify=false\n' > "$data/applications/org.islaui.widgets.desktop"
    printf '[Desktop Entry]\nType=Application\nName=IslaDrop\nComment=Envía archivos a tu teléfono\nIcon=smartphone\nCategories=Utility;\nExec=busctl --user call org.kde.krunner /org/islaui org.islaui.Spotlight Assistant s "@isladrop"\nStartupNotify=false\n' > "$data/applications/org.islaui.isladrop.desktop"
    cp "$(dirname "$0")/../icons/islaui-galeria.svg" "$data/icons/hicolor/scalable/apps/"
    touch "$data/icons/hicolor"    # para que KDE vuelva a leer los iconos
    printf '[Desktop Entry]\nType=Application\nName=Fotos de Isla\nComment=Tus fotos, videos y capturas\nIcon=islaui-galeria\nCategories=Graphics;\nExec=busctl --user call org.kde.krunner /org/islaui org.islaui.Spotlight Assistant s "@galeria"\nStartupNotify=false\n' > "$data/applications/org.islaui.galeria.desktop"
    python3 "$(dirname "$0")/regla-ventanas.py" poner || true
    # Fotos de Isla se ancla al dock una sola vez: si la quitas, no vuelve
    mark="$cfg/dynamic-island/fotos-en-dock"
    if [ ! -e "$mark" ]; then
        sh "$(dirname "$0")/dock.sh" get >/dev/null
        list=$(head -n1 "$cfg/dynamic-island/dock-launchers")
        case "$list" in
        *org.islaui.galeria*) ;;
        *) sh "$(dirname "$0")/dock.sh" set "${list:+$list,}applications:org.islaui.galeria.desktop" ;;
        esac
        : > "$mark"
    fi
    # se maneja desde el Centro de control: si la 4.0 lo fijó en el dock, se retira
    if [ -e "$cfg/dynamic-island/escenario-en-dock" ]; then
        sed -i 's/,\{0,1\}applications:org\.islaui\.escenario\.desktop//g; s/^,//' "$cfg/dynamic-island/dock-launchers"
        rm -f "$cfg/dynamic-island/escenario-en-dock"
    fi
    kbuildsycoca6 >/dev/null 2>&1 || true
    python3 "$(dirname "$0")/atajo-captura.py" poner || true
elif [ -e "$unit" ]; then
    systemctl --user stop plasma-krunner.service >/dev/null 2>&1 || true
    rm -f "$unit" "$bridge" "$data/applications/org.islaui.asistente.desktop" "$data/applications/org.islaui.ajustes.desktop" "$data/applications/org.islaui.ventanas.desktop"
    kwriteconfig6 --file kglobalshortcutsrc --group services --group org.islaui.asistente.desktop --key _launch --delete
    rm -f "$data/icons/hicolor/scalable/apps/islaui-asistente.svg" "$cfg/dynamic-island/asistente-en-dock"
    kwriteconfig6 --file kglobalshortcutsrc --group services --group org.islaui.ventanas.desktop --key _launch --delete
    rm -f "$data/icons/hicolor/scalable/apps/islaui-ventanas.svg" "$cfg/dynamic-island/ventanas-en-dock"
    rm -f "$cfg/dynamic-island/fotos-en-dock"
    [ -e "$cfg/dynamic-island/dock-launchers" ] && sed -i 's/,\{0,1\}applications:org\.islaui\.galeria\.desktop//g; s/^,//' "$cfg/dynamic-island/dock-launchers"
    sh "$(dirname "$0")/stage.sh" off
    python3 "$(dirname "$0")/capturas.py" off >/dev/null 2>&1
    python3 "$(dirname "$0")/atajo-captura.py" quitar >/dev/null 2>&1
    python3 "$(dirname "$0")/regla-ventanas.py" quitar || true
    rm -f "$data/applications/org.islaui.widgets.desktop" "$data/applications/org.islaui.galeria.desktop" "$data/icons/hicolor/scalable/apps/islaui-galeria.svg" "$data/applications/org.islaui.isladrop.desktop" "$data/icons/hicolor/scalable/apps/islaui-widgets.svg"
    rm -rf "${data:?}/kwin/effects/islaui_stage" "${data:?}/kwin/effects/islaui_velo"
    kwriteconfig6 --file kglobalshortcutsrc --group services --group org.islaui.escenario.desktop --key _launch --delete
    rm -f "$data/applications/org.islaui.escenario.desktop" "$data/icons/hicolor/scalable/apps/islaui-escenario.svg" "$cfg/dynamic-island/escenario-en-dock"
    [ -e "$cfg/dynamic-island/dock-launchers" ] && sed -i 's/,\{0,1\}applications:org\.islaui\.escenario\.desktop//g; s/^,//' "$cfg/dynamic-island/dock-launchers"
    [ -e "$cfg/dynamic-island/dock-launchers" ] && sed -i 's/,\{0,1\}applications:org\.islaui\.ventanas\.desktop//g; s/^,//' "$cfg/dynamic-island/dock-launchers"
    if [ -e "$cfg/dynamic-island/dock-launchers" ]; then
        sed -i 's/,\{0,1\}applications:org\.islaui\.asistente\.desktop//g; s/^,//' "$cfg/dynamic-island/dock-launchers"
    fi
    systemctl --user daemon-reload
fi
