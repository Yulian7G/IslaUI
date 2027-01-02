#!/bin/bash
# Poner y quitar el tema deja gtk.css como estaba y nunca escribe dentro del tema del usuario.
# Usa una carpeta personal de mentira y órdenes simuladas: no toca tu sesión ni pide contraseña.
raiz=$(cd "$(dirname "$0")/.." && pwd)
t=$(mktemp -d); trap 'rm -rf "${t:?}"' EXIT
mkdir -p "$t/bin" "$t/run" "$t/tema" "$t/otro"
for c in sudo systemctl busctl dbus-update-activation-environment kwriteconfig6 kreadconfig6 pgrep qtpaths6 \
         plasma-apply-colorscheme plasma-apply-desktoptheme; do
    printf '#!/bin/sh\necho "%s $*" >> "$HOME/llamadas"\n' "$c" > "$t/bin/$c"; chmod +x "$t/bin/$c"
done
isla() { env -i HOME="$t" XDG_RUNTIME_DIR="$t/run" PATH="$t/bin:/usr/bin:/bin" bash "$raiz/src/tema/isla.sh" "$1" >/dev/null 2>&1 || mal "falló isla.sh $1"; }
mal() { echo "tema-gtk: $1"; estado=1; }
estado=0
g3="$t/.config/gtk-3.0/gtk.css"; g4="$t/.config/gtk-4.0/gtk.css"
mkdir -p "${g3%/*}" "${g4%/*}" "$t/.config/isla-tema"
es() { [ "$(cat "$1")" = "$2" ] || mal "$3"; }

# gtk-4.0 es un enlace al tema y gtk-3.0 un archivo propio; dos veces, como al actualizar
echo tema > "$t/tema/gtk.css"; ln -s "$t/tema/gtk.css" "$g4"; echo propio > "$g3"
isla gtk; isla gtk
es "$t/tema/gtk.css" tema "se escribió dentro del tema"
es "$g4" "@import 'isla.css';
@import 'gtk.css.isla-enlace';" "gtk.css no importa a Isla y al tema"
echo 'kdeglobals|General|ColorScheme|' > "$t/.config/isla-tema/anterior"
isla quitar
[ "$(readlink "$g4")" = "$t/tema/gtk.css" ] || mal "no volvió el enlace"
es "$g3" propio "cambió el gtk.css propio"
grep -qx 'plasma-apply-colorscheme BreezeLight' "$t/llamadas" || mal "sin esquema guardado no volvió el de Plasma"

# una versión anterior dejó su línea dentro del tema
for orden in gtk quitar; do
    rm -f "$g4" "$g4.isla-enlace"; ln -s "$t/tema/gtk.css" "$g4"
    printf "@import 'isla.css';\ntema\n" > "$t/tema/gtk.css"
    isla "$orden"
    es "$t/tema/gtk.css" tema "$orden no limpió el tema"
done
[ -L "$g4" ] || mal "se perdió el enlace al limpiar"

# elegir otro tema o editar gtk.css con Isla puesta no se pierde
isla gtk; echo mio >> "$g4"; isla quitar
es "$g4.isla-cambios" mio "se perdió lo añadido a mano"
isla gtk; echo otro > "$t/otro/gtk.css"; ln -sf "$t/otro/gtk.css" "$g4"; isla quitar
[ "$(readlink "$g4")" = "$t/otro/gtk.css" ] || mal "no se respetó el tema elegido después"
[ ! -L "$g4.isla-enlace" ] || mal "quedó el enlace apartado"
exit $estado
