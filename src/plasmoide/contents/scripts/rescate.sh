#!/bin/sh
# Modo rescate: si la isla deja de responder y no queda ningún panel (o Plasma no levanta),
# devuelve un panel para que nadie se quede solo con el fondo. Va aparte de Plasma a propósito.
# Uso: rescate.sh poner|quitar|vigilar|restaurar
cfg="${XDG_CONFIG_HOME:-$HOME/.config}"
data="${XDG_DATA_HOME:-$HOME/.local/share}"
aqui=$(cd "$(dirname "$0")" && pwd)
latido="${XDG_CACHE_HOME:-$HOME/.cache}/islaui/latido"   # la isla lo toca cada 10 s
rc="$cfg/plasma-org.kde.plasma.desktop-appletsrc"
antes="$cfg/dynamic-island/appletsrc.antes"
unidad="$cfg/systemd/user/islaui-rescate.service"
boton="$data/applications/org.islaui.restaurar.desktop"   # «Restaurar IslaUI», en el menú y en el panel de rescate

guion() {   # imprime lo que diga Plasma; falla si Plasma no contesta
    r=$(busctl --user --timeout=10 --json=short call org.kde.plasmashell /PlasmaShell org.kde.PlasmaShell evaluateScript s "$1" 2>/dev/null) || return 1
    printf '%s' "$r" | sed -n 's/.*"data":\["\([^"\\]*\).*/\1/p'
}
contar() { guion 'print(panels().length)'; }

avisar() {
    mkdir -p "$data/islaui"
    echo "$(date '+%F %T') $1" >> "$data/islaui/rescate.log"
    f=$(sh "$aqui/reporte.sh" 2>/dev/null)
    notify-send -a IslaUI -u critical "IslaUI: modo rescate" "$1${f:+ Se guardó un reporte en $f}" 2>/dev/null || true
}

arrancar_plasma() { systemctl --user reset-failed plasma-plasmashell 2>/dev/null; systemctl --user "$1" plasma-plasmashell 2>/dev/null; }

# el margen de iconos cambia un componente del escritorio: si Plasma falla, es lo primero que se quita
sin_margen() { sh "$data/plasma/plasmoids/org.local.dynamicisland/contents/scripts/margen-escritorio.sh" quitar >/dev/null 2>&1 || true; }

restaurar() {   # Plasma no se sostiene: vuelve la configuración de antes de IslaUI
    sin_margen
    [ -e "$antes" ] || { arrancar_plasma restart; return; }
    grep -q 'org.local.dynamicisland' "$rc" 2>/dev/null || { arrancar_plasma restart; return; }
    systemctl --user stop plasma-plasmashell 2>/dev/null
    cp "$rc" "$cfg/dynamic-island/appletsrc.roto" 2>/dev/null
    cp "$antes" "$rc"
    arrancar_plasma start
    sleep 8
    avisar "La isla hacía fallar a Plasma: volvió tu escritorio de antes."
}

# la ventanita del centro: un clic y vuelve la isla. No se acepta con el teclado
preguntar() {
    python3 "$aqui/preguntar.py" 2>/dev/null && volver
}

# La isla quedó asignada a un monitor que no está conectado: pasa a la pantalla principal
a_la_vista() {
    r=$(guion 'var id = "org.local.dynamicisland";
var con = desktops().concat(panels()).filter(function (c) { return c.widgets(id).length > 0 });
if (con.length && !con.some(function (c) { return c.screen >= 0 && c.screen < screenCount })) {
    var p = panels().filter(function (p) { return p.widgets(id).length > 0 })[0];
    var d = desktopsForActivity(currentActivity()).filter(function (d) { return d.screen === 0 })[0];
    if (p) { p.screen = 0; print("movida") }
    else if (d) {
        d.addWidget(id);
        con.forEach(function (c) { c.widgets(id).forEach(function (w) { w.remove() }) });
        print("movida");
    }
}') || return 1
    [ "$r" = movida ]
}

rescatar() {
    if a_la_vista; then return 0; fi
    if n=$(contar); then
        [ "$n" = 0 ] || return 0       # hay panel: se puede usar el equipo, no se toca nada
        # un parón largo (equipo muy cargado): si la isla vuelve a latir, no hace falta rescatar
        t=$(stat -c %Y "$latido" 2>/dev/null || echo 0)
        sleep "${ISLAUI_CONFIRMA:-12}"
        if [ "$(stat -c %Y "$latido" 2>/dev/null || echo 0)" != "$t" ]; then
            mkdir -p "$data/islaui"
            echo "$(date '+%F %T') La isla se detuvo un momento y volvió sola." >> "$data/islaui/rescate.log"
            return 0
        fi
        guion 'var p = new Panel; p.location = "bottom"; p.height = 44;
p.addWidget("org.kde.plasma.kickoff");
var t = p.addWidget("org.kde.plasma.icontasks");
t.currentConfigGroup = ["General"]; t.writeConfig("launchers", ["applications:org.islaui.restaurar.desktop"]);
["org.kde.plasma.marginsseparator", "org.kde.plasma.systemtray", "org.kde.plasma.digitalclock"].forEach(function (w) { p.addWidget(w) })' >/dev/null
        avisar "La isla no respondía: se puso un panel abajo. Para volver, pulsa «Restaurar IslaUI» en él."
        preguntar &                    # aparte: la vigilancia sigue mientras la ventana está abierta
    else
        sleep "${ISLAUI_ESPERA:-30}"
        contar >/dev/null && return 0      # solo iba lento (equipo modesto, recién encendido)
        sin_margen
        arrancar_plasma restart
        sleep "${ISLAUI_ESPERA:-30}"
        contar >/dev/null || restaurar
    fi
}

# vuelve a poner la isla; el panel solo se quita cuando ya se la ve
volver() {
    desde=$(date +%s)
    guion 'var id = "org.local.dynamicisland", ds = desktopsForActivity(currentActivity());
if (!ds.concat(panels()).some(function (c) { return c.widgets(id).length > 0 }))
    (ds.filter(function (d) { return d.screen === 0 })[0] || ds[0]).addWidget(id)' >/dev/null || { arrancar_plasma restart; sleep 10; }
    i=0
    while [ "$i" -lt "${ISLAUI_INTENTOS:-45}" ]; do
        if [ "$(stat -c %Y "$latido" 2>/dev/null || echo 0)" -ge "$desde" ]; then
            guion 'panels().forEach(function (p) { p.remove() })' >/dev/null
            notify-send -a IslaUI "IslaUI" "La isla está de vuelta." 2>/dev/null
            return 0
        fi
        i=$((i + 1)); sleep 1
    done
    notify-send -a IslaUI -u critical "IslaUI" "La isla no llegó a mostrarse: se deja tu panel." 2>/dev/null
    return 1
}

vigilar() {
    paso=${ISLAUI_PASO:-5}
    previo=""; fallos=0; vueltas=0; base=""
    sleep "${ISLAUI_GRACIA:-45}"
    while sleep "$paso"; do
        # solo dentro de una sesión de Plasma
        busctl --user status org.kde.KWin >/dev/null 2>&1 || { fallos=0; continue; }
        # tres reinicios de Plasma en unos cinco minutos: se está cayendo una y otra vez
        r=$(systemctl --user show plasma-plasmashell -p NRestarts --value 2>/dev/null); r=${r:-0}
        if [ -z "$base" ] || [ "$vueltas" -ge 60 ]; then base=$r; vueltas=0; fi
        vueltas=$((vueltas + 1))
        if [ $((r - base)) -ge 3 ]; then restaurar; base=""; continue; fi
        ahora=$(stat -c %Y "$latido" 2>/dev/null || echo 0)
        if [ "$ahora" != "$previo" ]; then previo=$ahora; fallos=0; continue; fi
        fallos=$((fallos + 1))
        [ "$fallos" -ge 4 ] || continue          # unos 20 s sin señales
        rescatar
        fallos=0
    done
}

case "${1:-}" in
poner)
    mkdir -p "$data/islaui" "$(dirname "$unidad")"
    # se copia aparte y se renombra: el guion puede estar ejecutándose
    for g in rescate.sh reporte.sh preguntar.py; do cp "$aqui/$g" "$data/islaui/$g.nuevo" && mv "$data/islaui/$g.nuevo" "$data/islaui/$g"; done
    mkdir -p "$data/applications"
    cat > "$boton" <<BOTON
[Desktop Entry]
Type=Application
Name=Restaurar IslaUI
Comment=Vuelve a poner la isla y el dock
Exec=sh "$data/islaui/rescate.sh" restaurar
Icon=view-refresh
Terminal=false
Categories=Settings;
BOTON
    kbuildsycoca6 >/dev/null 2>&1 || true
    cat > "$unidad" <<UNIDAD
[Unit]
Description=IslaUI: rescate del escritorio
PartOf=graphical-session.target
After=graphical-session.target

[Service]
ExecStart=/bin/sh "$data/islaui/rescate.sh" vigilar
Restart=on-failure

[Install]
WantedBy=graphical-session.target
UNIDAD
    systemctl --user daemon-reload 2>/dev/null
    systemctl --user enable islaui-rescate.service 2>/dev/null ;;
quitar)
    systemctl --user disable --now islaui-rescate.service 2>/dev/null
    rm -f "$unidad" "$boton" "$data/islaui/rescate.sh" "$data/islaui/preguntar.py" "$data/islaui/rescate.log" "$latido"
    systemctl --user daemon-reload 2>/dev/null || true ;;
vigilar) vigilar ;;
restaurar) volver ;;
pantalla)   # tras instalar: esperar a Plasma y asegurar que la isla esté en un monitor conectado
    i=0
    while [ "$i" -lt 20 ] && ! contar >/dev/null; do i=$((i + 1)); sleep 1; done
    sleep 2; a_la_vista || true ;;
*) echo "Uso: rescate.sh poner|quitar|vigilar|restaurar"; exit 1 ;;
esac
