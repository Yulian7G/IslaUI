#!/bin/bash
# Desinstalar no borra lo tuyo y devuelve el menú de apagado de tu tema.
# Usa una carpeta personal de mentira y órdenes simuladas: no toca tu sesión ni pide contraseña.
raiz=$(cd "$(dirname "$0")/.." && pwd)
t=$(mktemp -d); trap 'rm -rf "${t:?}"' EXIT
mkdir -p "$t/bin" "$t/run"
for c in sudo systemctl busctl dbus-update-activation-environment kwriteconfig6 kreadconfig6 pgrep qtpaths6 \
         plasmashell plasma-apply-colorscheme plasma-apply-desktoptheme; do
    printf '#!/bin/sh\nexit 0\n' > "$t/bin/$c"; chmod +x "$t/bin/$c"
done
datos="$t/.local/share/islaui"; tema="$t/.local/share/plasma/look-and-feel/mio/contents/logout"
mkdir -p "$datos/arranque" "$datos/bloqueo" "$tema"
tuyo="notas-isla.json notas-isla.json.bak notas-isla-archivos.json musica.json antes-de-restaurar.zip"
for f in $tuyo; do echo "$f" > "$datos/$f"; done
echo original > "$tema/Logout.qml.antes"; echo islaui > "$tema/Logout.qml"
echo "${tema%/contents/logout}" > "$datos/bloqueo/menu-en-tema"

# el mismo orden que motor.sh desinstalar
for orden in tema/isla.sh bloqueo/bloqueo.sh; do
    env -i HOME="$t" XDG_RUNTIME_DIR="$t/run" PATH="$t/bin:/usr/bin:/bin" bash "$raiz/src/$orden" quitar >/dev/null 2>&1 \
        || { echo "desinstalar: falló $orden quitar"; exit 1; }
done

mal=0
for f in $tuyo; do [ "$(cat "$datos/$f" 2>/dev/null)" = "$f" ] || { echo "desinstalar: se perdió $f"; mal=1; }; done
[ "$(cat "$tema/Logout.qml")" = original ] || { echo "desinstalar: tu tema se quedó con el menú de apagado de IslaUI"; mal=1; }
[ ! -e "$datos/arranque" ] && [ ! -e "$datos/bloqueo" ] || { echo "desinstalar: quedaron restos"; mal=1; }
exit $mal
