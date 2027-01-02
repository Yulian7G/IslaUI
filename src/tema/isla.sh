#!/bin/bash
# Tema Isla para las aplicaciones de Plasma.
#   bash isla.sh probar   compila e instala, y abre Dolphin con los controles nuevos (no cambia tu sistema)
#   bash isla.sh activar  lo aplica a todo, guardando antes tus ajustes
#   bash isla.sh quitar   devuelve tus ajustes anteriores y borra el tema
set -e
here=$(cd "$(dirname "$0")" && pwd)
data="${XDG_DATA_HOME:-$HOME/.local/share}"
cfg="${XDG_CONFIG_HOME:-$HOME/.config}"
bak="$cfg/isla-tema/anterior"

keys=(
  "kdeglobals|KDE|widgetStyle"
  "kdeglobals|General|ColorScheme"
  "kwinrc|org.kde.kdecoration2|library"
  "kwinrc|org.kde.kdecoration2|theme"
  "kwinrc|org.kde.kdecoration2|ButtonsOnLeft"
  "kwinrc|org.kde.kdecoration2|ButtonsOnRight"
  "kwinrc|org.kde.kdecoration2|BorderSize"
  "kwinrc|org.kde.kdecoration2|BorderSizeAuto"
  "konsolerc|Desktop Entry|DefaultProfile"
  "kdeglobals|Icons|Theme"
  "plasmarc|Theme|name"
  "dolphinrc|General|ShowStatusBar"
  "dolphinrc|General|ShowZoomSlider"
)

# pregunta a Qt dónde van los complementos: cada distro usa una carpeta distinta
qt_dir() {
    local q d=""
    for q in qtpaths6 /usr/lib/qt6/bin/qtpaths6 /usr/lib64/qt6/bin/qtpaths6 qmake6 /usr/lib/qt6/bin/qmake6 /usr/lib64/qt6/bin/qmake6; do
        command -v "$q" >/dev/null || continue
        case "$q" in *qmake6) d=$("$q" -query "$1" 2>/dev/null) ;; *) d=$("$q" --query "$1" 2>/dev/null) ;; esac
        [ -n "$d" ] && break
    done
    echo "$d"
}
plugins() { local d; d=$(qt_dir QT_INSTALL_PLUGINS); echo "${d:-/usr/lib64/qt6/plugins}"; }
qmldir() { local d; d=$(qt_dir QT_INSTALL_QML); echo "${d:-/usr/lib64/qt6/qml}"; }
# nombre de tu distro para la marca (Fedora, Ubuntu, Arch…)
distro() {
    local n
    n=$( . "${ISLA_OSRELEASE:-/etc/os-release}" 2>/dev/null; echo "$NAME" )
    n=${n% GNU/Linux}; n=${n% Linux}
    echo "${n:-Linux}"
}
envfile="$cfg/plasma-workspace/env/isla-qml.sh"
# Plasma guarda dibujos del tema anterior; y los programas abiertos no ven el cambio hasta reiniciarse
reload_shell() {
    rm -f "${XDG_CACHE_HOME:-$HOME/.cache}"/plasma_theme_Isla*.kcache "${XDG_CACHE_HOME:-$HOME/.cache}"/plasma-svgelements*
    systemctl --user reset-failed plasma-plasmashell 2>/dev/null
    systemctl --user restart plasma-plasmashell 2>/dev/null || true
}
deco_name() { echo "org.kde.isla_$(md5sum "$here/barra/isladeco.cpp" | cut -c1-8)"; }
set_key() { kwriteconfig6 --file "$1" --group "$2" --key "$3" "$4"; }
notify() {
    busctl --user emit /KGlobalSettings org.kde.KGlobalSettings notifyChange ii 2 0 2>/dev/null || true
    busctl --user call org.kde.KWin /KWin org.kde.KWin reconfigure 2>/dev/null || true
}

check() {
    if ! command -v cmake >/dev/null || ! command -v g++ >/dev/null; then
        echo "Faltan herramientas para compilar. Ejecuta instalador.sh, que instala lo que hace falta en tu distro."
        exit 1
    fi
}

# iconos propios; todo lo que no esté aquí sale del tema que ya usabas
install_icons() {
    local prev dir="$data/icons/Isla"
    prev=$(sed -n 's/^kdeglobals|Icons|Theme|//p' "$bak" 2>/dev/null || true)
    [ -n "$prev" ] || prev=$(kreadconfig6 --file kdeglobals --group Icons --key Theme)
    { [ -n "$prev" ] && [ "$prev" != Isla ]; } || prev=breeze-dark
    rm -rf "${dir:?}"; mkdir -p "$dir"
    cp -r "$here"/iconos/* "$dir/"
    cp -r "$dir/places/symbolic" "$dir/places/symbolic2x"
    cp -r "$dir/apps/scalable" "$dir/apps/scalable2x"
    rm -f "${XDG_CACHE_HOME:-$HOME/.cache}/icon-cache.kcache"   # KDE guarda los iconos viejos aquí
    {
        printf '[Icon Theme]\nName=Isla\nComment=Iconos del tema Isla\nInherits=%s,breeze-dark,hicolor\nFollowsColorScheme=true\n' "$prev"
        printf 'Directories=places/symbolic,places/symbolic2x,places/scalable,actions/symbolic,apps/scalable,apps/scalable2x\n\n'
        printf '[places/scalable]\nSize=64\nMinSize=32\nMaxSize=512\nType=Scalable\nContext=Places\n\n'
        printf '[places/symbolic]\nSize=22\nMinSize=16\nMaxSize=24\nType=Scalable\nContext=Places\n\n'
        printf '[places/symbolic2x]\nSize=22\nScale=2\nMinSize=16\nMaxSize=24\nType=Scalable\nContext=Places\n\n'
        printf '[apps/scalable]\nSize=22\nMinSize=16\nMaxSize=256\nType=Scalable\nContext=Applications\n\n'
        printf '[apps/scalable2x]\nSize=22\nScale=2\nMinSize=16\nMaxSize=256\nType=Scalable\nContext=Applications\n\n'
        printf '[actions/symbolic]\nSize=22\nMinSize=16\nMaxSize=48\nType=Scalable\nContext=Actions\n'
    } > "$dir/index.theme"
}

gtk_css_limpiar() { [ ! -f "$1" ] || sed -i --follow-symlinks "/^@import 'isla.css';$/d" "$1" || true; }
# semáforo en las apps GTK (no pasan por la barra de KWin)
gtk_css() {
    local v f
    for v in gtk-3.0 gtk-4.0; do
        mkdir -p "$cfg/$v"; f="$cfg/$v/gtk.css"
        # muchos temas ponen aquí un enlace a su carpeta: se aparta y se importa, para no escribir dentro del tema
        if [ -L "$f" ]; then
            gtk_css_limpiar "$f"      # versiones anteriores sí escribían
            mv -f "$f" "$f.isla-enlace"
            [ ! -e "$f.isla-enlace" ] || echo "@import 'gtk.css.isla-enlace';" > "$f"
        fi
        touch "$f"
        if [ $v = gtk-3.0 ]; then cp "$here/gtk/isla-gtk3.css" "$cfg/$v/isla.css"
        else cp "$here/gtk/isla-gtk.css" "$cfg/$v/isla.css"; fi
        grep -qF "@import 'isla.css';" "$f" || { { echo "@import 'isla.css';"; cat "$f"; } > "$f.isla" && cat "$f.isla" > "$f"; rm -f "$f.isla"; }
    done
}

# Chrome: tema GTK propio (solo para él) y su lanzador apuntando a ese tema
sysapps="${ISLA_SYSAPPS:-/usr/share/applications}"
chrome_theme() {
    local n f found=""
    mkdir -p "$data/themes/Isla-Chrome/gtk-3.0" "$data/applications"
    cp "$here/gtk/chrome-theme.css" "$data/themes/Isla-Chrome/gtk-3.0/gtk.css"
    for n in google-chrome.desktop com.google.Chrome.desktop; do
        f="$data/applications/$n"
        if [ ! -e "$f" ]; then
            [ -e "$sysapps/$n" ] || continue
            cp "$sysapps/$n" "$f"; touch "$f.isla-nuevo"
        fi
        found=1
        grep -q "GTK_THEME=Isla-Chrome" "$f" && continue
        [ -e "$f.isla-nuevo" ] || cp "$f" "$f.isla-bak"
        sed -i 's#^Exec=\("[^"]*"\|[^ ]*\)#Exec=env GTK_THEME=Isla-Chrome \1 --gtk-version=3#' "$f"
    done
    command -v kbuildsycoca6 >/dev/null && kbuildsycoca6 >/dev/null 2>&1 || true
    [ -n "$found" ] || { echo "No encontré el lanzador de Google Chrome (¿es un Flatpak?). Avísame."; return 1; }
}
chrome_remove() {
    local n f
    for n in google-chrome.desktop com.google.Chrome.desktop; do
        f="$data/applications/$n"
        if [ -e "$f.isla-nuevo" ]; then rm -f "$f" "$f.isla-nuevo"
        elif [ -e "$f.isla-bak" ]; then mv "$f.isla-bak" "$f"; fi
    done
    rm -rf "$data/themes/Isla-Chrome"
}

# IslaUI: logo, «Acerca de este sistema» y pantalla de inicio de sesión (todo en tu carpeta, sin contraseña)
marca_prev="$cfg/isla-tema/splash-anterior"
# pantalla de arranque propia: se compila en tu carpeta y la lanza systemd al entrar
arranque_instalar() {
    local build dest="$data/islaui/arranque" unit="$cfg/systemd/user/islaui-arranque.service"
    command -v cmake >/dev/null || return 1
    build=$(mktemp -d)
    { cmake -S "$here/arranque" -B "$build" -DCMAKE_BUILD_TYPE=Release && cmake --build "$build"; } >/dev/null || { rm -rf "${build:?}"; return 1; }
    mkdir -p "$dest/images" "$(dirname "$unit")"
    rm -f "$dest/islaui-arranque" "$dest/Despedida.qml"
    cp "$build/islaui-arranque" "$here/arranque/Arranque.qml" "$here/arranque/Escena.qml" "$here/arranque/Cubierta.qml" "$here/../bloqueo/files/Adios.qml" "$dest/"
    cp "$here"/arranque/images/* "$dest/images/"
    cp "$here"/arranque/sounds/*.ogg "$dest/"
    rm -rf "${build:?}"
    sed "s#@BIN@#\"$dest/islaui-arranque\"#" "$here/arranque/islaui-arranque.service" > "$unit"
    systemctl --user daemon-reload && systemctl --user enable islaui-arranque.service
}
marca() {
    mkdir -p "$data/icons/hicolor/scalable/apps" "$data/islaui" "$data/plasma/look-and-feel" "$(dirname "$marca_prev")"
    cp "$here/marca/islaui.svg" "$data/icons/hicolor/scalable/apps/islaui.svg"
    cp "$here/marca/islaui.svg" "$data/islaui/islaui.svg"
    cp "$here/../plasmoide/contents/icons/marca/logo.png" "$data/islaui/logo.png"
    set_key kcm-about-distrorc General LogoPath "$data/islaui/logo.png"
    set_key kcm-about-distrorc General Name IslaUI
    set_key kcm-about-distrorc General Version "$(sed -n 's/.*"Version": *"\([^"]*\)".*/\1/p' "$here/../plasmoide/metadata.json")"
    set_key kcm-about-distrorc General Variant "Basada en $(distro) y KDE Plasma"
    [ -e "$marca_prev" ] || printf '%s\n%s\n' "$(kreadconfig6 --file ksplashrc --group KSplash --key Theme)" "$(kreadconfig6 --file ksplashrc --group KSplash --key Engine)" > "$marca_prev"
    rm -rf "$data/plasma/look-and-feel/org.islaui.desktop"
    if arranque_instalar; then
        # la de Plasma se cierra al segundo: se apaga y sale la de IslaUI
        set_key ksplashrc KSplash Theme None
        set_key ksplashrc KSplash Engine none
        # su sonido sustituye al de Plasma (se elige en Configuración)
        python3 "$here/../plasmoide/contents/scripts/ajustes.py" sonidoinicio >/dev/null || true
    else
        echo "No se pudo preparar la pantalla propia; se usa la versión básica."
        cp -r "$here/marca/org.islaui.desktop" "$data/plasma/look-and-feel/"
        cp "$here/arranque/Escena.qml" "$data/plasma/look-and-feel/org.islaui.desktop/contents/splash/"
        mkdir -p "$data/plasma/look-and-feel/org.islaui.desktop/contents/splash/images"
        cp "$here"/arranque/images/* "$data/plasma/look-and-feel/org.islaui.desktop/contents/splash/images/"
        set_key ksplashrc KSplash Theme org.islaui.desktop
        set_key ksplashrc KSplash Engine KSplashQML
    fi
}
marca_quitar() {
    local k t e
    python3 "$here/../plasmoide/contents/scripts/ajustes.py" sonidoinicio quitar >/dev/null 2>&1 || true
    systemctl --user disable islaui-arranque.service 2>/dev/null || true
    rm -f "$cfg/systemd/user/islaui-arranque.service"
    if [ -e "$marca_prev" ]; then
        { read -r t; read -r e; } < "$marca_prev"
        if [ -n "$t" ]; then set_key ksplashrc KSplash Theme "$t"; else kwriteconfig6 --file ksplashrc --group KSplash --key Theme --delete; fi
        if [ -n "$e" ]; then set_key ksplashrc KSplash Engine "$e"; else kwriteconfig6 --file ksplashrc --group KSplash --key Engine --delete; fi
        for k in LogoPath Name Version Variant; do kwriteconfig6 --file kcm-about-distrorc --group General --key $k --delete; done
        rm -f "$marca_prev"
    fi
    # solo lo que puso «marca»: en esa carpeta también viven tus notas, tus listas y el estado del bloqueo
    rm -rf "$data/plasma/look-and-feel/org.islaui.desktop" "$data/islaui/arranque"
    rm -f "$data/islaui/islaui.svg" "$data/islaui/logo.png" "$data/icons/hicolor/scalable/apps/islaui.svg"
}

install_files() {
    check
    local build; build=$(mktemp -d)
    echo "Compilando los controles…"
    cmake -S "$here/estilo" -B "$build" -DCMAKE_BUILD_TYPE=Release >/dev/null
    cmake --build "$build" >/dev/null
    echo "Compilando la barra de ventana…"
    cmake -S "$here/barra" -B "$build/barra" -DCMAKE_BUILD_TYPE=Release >/dev/null
    cmake --build "$build/barra" >/dev/null
    echo "Se pide tu contraseña para instalar el estilo y la barra:"
    sudo install -Dm755 "$build/libisla.so" "$(plugins)/styles/libisla.so"
    # nombre distinto en cada versión: así KWin carga la nueva sin reiniciar (no suelta la que ya tiene)
    sudo sh -c 'rm -f "$1"/org.kde.isla*.so' _ "$(plugins)/org.kde.kdecoration3"
    sudo install -Dm755 "$build/barra/org.kde.isla.so" "$(plugins)/org.kde.kdecoration3/$(deco_name).so"
    rm -rf "${build:?}"
    sudo sh -c 'rm -rf "$1/Isla"; mkdir -p "$1/Isla" && cp "$2"/* "$1/Isla/" && chmod -R a+rX "$1/Isla"' _ "$(qmldir)" "$here/qml/Isla"
    mkdir -p "$data/plasma/desktoptheme"
    rm -rf "$data/plasma/desktoptheme/Isla"
    cp -r "$here/plasma/Isla" "$data/plasma/desktoptheme/"
    mkdir -p "$data/color-schemes" "$data/konsole"
    cp "$here/colores/Isla.colors" "$here/colores/IslaCristal.colors" "$here/colores/IslaClaro.colors" "$data/color-schemes/"
    cp "$here/konsole/Isla.colorscheme" "$here/konsole/Isla.profile" "$data/konsole/"
}

case "$1" in
probar)
    install_files
    echo "Abriendo Dolphin con los controles nuevos. Cierra la ventana cuando termines de mirar."
    QT_STYLE_OVERRIDE=isla dolphin --new-window >/dev/null 2>&1 || echo "Dolphin se cerró con error: no actives el tema y avísame."
    ;;
activar)
    install_files
    # guarda el valor original de cada ajuste; si ya había copia, solo añade lo que falte
    mkdir -p "$(dirname "$bak")"; touch "$bak"
    for k in "${keys[@]}"; do
        grep -qF "$k|" "$bak" && continue
        IFS='|' read -r f g n <<<"$k"
        printf '%s|%s\n' "$k" "$(kreadconfig6 --file "$f" --group "$g" --key "$n")" >> "$bak"
    done
    install_icons
    gtk_css
    # si Isla ya estaba puesto, hay que cambiar y volver para que lea los colores nuevos
    plasma-apply-colorscheme BreezeDark >/dev/null 2>&1 || true
    plasma-apply-colorscheme Isla >/dev/null
    set_key kdeglobals KDE widgetStyle isla
    set_key kwinrc org.kde.kdecoration2 library "$(deco_name)"
    set_key kwinrc org.kde.kdecoration2 theme Isla
    # el lado del semáforo se elige en Configuración de Isla
    if [ "$(cat "$cfg/islaui/botones" 2>/dev/null)" = derecha ]; then
        set_key kwinrc org.kde.kdecoration2 ButtonsOnLeft ""
        set_key kwinrc org.kde.kdecoration2 ButtonsOnRight IAX
    else
        set_key kwinrc org.kde.kdecoration2 ButtonsOnLeft XIA
        set_key kwinrc org.kde.kdecoration2 ButtonsOnRight ""
    fi
    set_key kwinrc org.kde.kdecoration2 BorderSize None
    set_key kwinrc org.kde.kdecoration2 BorderSizeAuto false
    set_key konsolerc "Desktop Entry" DefaultProfile Isla.profile
    set_key kdeglobals Icons Theme Isla
    # barra de estado de Dolphin a todo el ancho, con su deslizador de tamaño
    set_key dolphinrc General ShowStatusBar FullWidth
    set_key dolphinrc General ShowZoomSlider true
    # logo de IslaUI en fastfetch (si ya tenías tu configuración, se guarda)
    mkdir -p "$HOME/.local/share/islaui" "$cfg/fastfetch" "$cfg/isla-tema"
    cp "$here/fastfetch/islaui.txt" "$HOME/.local/share/islaui/"
    rm -f "$HOME/.local/share/islaui/islaui.png"
    ff="$cfg/fastfetch/config.jsonc"
    if [ -f "$ff" ] && ! grep -q "fastfetch de IslaUI" "$ff"; then cp "$ff" "$cfg/isla-tema/fastfetch-anterior.jsonc"; fi
    cp "$here/fastfetch/config.jsonc" "$ff"
    plasma-apply-desktoptheme Isla >/dev/null 2>&1 || set_key plasmarc Theme name Isla
    mkdir -p "$(dirname "$envfile")"
    echo 'export QT_QUICK_CONTROLS_STYLE=Isla' > "$envfile"
    # los Flatpak no tienen el estilo Isla dentro de su caja: sin esto, los de Qt Quick se cierran al abrir
    command -v flatpak >/dev/null && flatpak override --user --unset-env=QT_QUICK_CONTROLS_STYLE || true
    notify
    ISLA_PLUGINS="$(plugins)" sh "$here/../menu/menu.sh" poner || echo "@@AVISO No se pudo instalar el menú del escritorio: sigue el de Plasma"
    reload_shell
    echo "Tema activado. Cierra sesión y vuelve a entrar para que las aplicaciones tomen los controles nuevos."
    ;;
gtk)
    install_icons
    gtk_css
    echo "Listo. Cierra y vuelve a abrir las apps GTK."
    ;;
marca)
    marca
    echo "Listo. IslaUI aparece en «Acerca de este sistema» y en la pantalla de inicio al entrar."
    ;;
arranque)
    # ver la pantalla de arranque sin cerrar sesión
    exec "$data/islaui/arranque/islaui-arranque"
    ;;
chrome)
    if pgrep -x chrome >/dev/null; then echo "Chrome sigue abierto. Ciérralo del todo (menú ⋮ > Salir) y repite."; exit 1; fi
    python3 "$here/gtk/chrome-color.py" poner
    gtk_css
    chrome_theme
    echo "Listo. Cierra Chrome del todo, ábrelo de nuevo y en Configuración > Aspecto elige «Usar GTK»."
    ;;
quitar)
    ISLA_PLUGINS="$(plugins)" sh "$here/../menu/menu.sh" quitar
    marca_quitar
    if grep -qs "fastfetch de IslaUI" "$cfg/fastfetch/config.jsonc"; then
        rm -f "$cfg/fastfetch/config.jsonc"
        [ -f "$cfg/isla-tema/fastfetch-anterior.jsonc" ] && mv "$cfg/isla-tema/fastfetch-anterior.jsonc" "$cfg/fastfetch/config.jsonc"
    fi
    rm -f "$HOME/.local/share/islaui/islaui.txt" "$HOME/.local/share/islaui/islaui.png"
    pgrep -x chrome >/dev/null || python3 "$here/gtk/chrome-color.py" quitar
    chrome_remove
    for v in gtk-3.0 gtk-4.0; do
        rm -f "$cfg/$v/isla.css"
        f="$cfg/$v/gtk.css"
        gtk_css_limpiar "$f"
        if [ -L "$f.isla-enlace" ]; then
            # si después elegiste otro tema, manda ese; lo que añadiste a mano queda en gtk.css.isla-cambios
            if [ -L "$f" ]; then rm -f "$f.isla-enlace"
            else
                [ ! -f "$f" ] || sed -i "/^@import 'gtk.css.isla-enlace';$/d" "$f"
                [ ! -s "$f" ] || mv -f "$f" "$f.isla-cambios"
                mv -f "$f.isla-enlace" "$f"
            fi
        fi
    done
    if [ -e "$bak" ]; then
        while IFS='|' read -r f g n v; do
            if [ "$n" = ColorScheme ]; then
                plasma-apply-colorscheme "${v:-BreezeLight}" >/dev/null || true
            elif [ "$f" = plasmarc ]; then
                plasma-apply-desktoptheme "${v:-default}" >/dev/null 2>&1 || true
            elif [ -n "$v" ]; then
                set_key "$f" "$g" "$n" "$v"
            else
                kwriteconfig6 --file "$f" --group "$g" --key "$n" --delete
            fi
        done < "$bak"
        rm -f "$bak"
        notify
    fi
    echo "Se pide tu contraseña para borrar el estilo:"
    rm -f "$envfile"
    # la sesión abierta aún recuerda el estilo Isla: sin olvidarlo, Plasma busca un módulo ya borrado
    # y arranca sin paneles (pantalla en negro) hasta reiniciar
    unset QT_QUICK_CONTROLS_STYLE QT_STYLE_OVERRIDE
    dbus-update-activation-environment QT_QUICK_CONTROLS_STYLE=org.kde.desktop >/dev/null 2>&1 || true
    systemctl --user unset-environment QT_QUICK_CONTROLS_STYLE QT_STYLE_OVERRIDE 2>/dev/null || true
    sudo rm -f "$(plugins)/styles/libisla.so"
    sudo rm -rf "$(qmldir)/Isla"
    sudo sh -c 'rm -f "$1"/org.kde.isla*.so' _ "$(plugins)/org.kde.kdecoration3"
    rm -f "$data/color-schemes/Isla.colors" "$data/color-schemes/IslaClaro.colors" "$data/color-schemes/IslaCristal.colors" "$data/konsole/Isla.colorscheme" "$data/konsole/Isla.profile"
    rm -rf "$data/aurorae/themes/Isla" "$data/icons/Isla" "$data/plasma/desktoptheme/Isla"
    reload_shell
    echo "Listo: tus ajustes anteriores están de vuelta. Cierra sesión y vuelve a entrar."
    ;;
ajustes)
    # abre Preferencias con todo lo nuevo, sin cerrar sesión
    killall systemsettings 2>/dev/null || true
    QT_STYLE_OVERRIDE=isla QT_QUICK_CONTROLS_STYLE=Isla QSG_RHI_BACKEND=vulkan systemsettings >"$HOME/isla-ajustes.log" 2>&1 || echo "Preferencias se cerró con error: mándame ~/isla-ajustes.log"
    ;;
discover)
    # abre Discover con todo lo nuevo, sin cerrar sesión
    killall plasma-discover 2>/dev/null || true
    sleep 1
    QT_STYLE_OVERRIDE=isla QT_QUICK_CONTROLS_STYLE=Isla plasma-discover >"$HOME/isla-discover.log" 2>&1 || echo "Discover se cerró con error: mándame ~/isla-discover.log"
    ;;
*)
    echo "Uso: bash isla.sh probar | activar | quitar | ajustes | discover"; exit 1 ;;
esac
