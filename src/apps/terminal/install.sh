#!/bin/sh
# Terminal Isla, en tu usuario y sin contraseña. Usa el motor de terminal de Archivos de Isla.
set -e
cd "$(dirname "$0")"
data="${XDG_DATA_HOME:-$HOME/.local/share}"
bin="$HOME/.local/bin"
app="$data/terminal-isla"
python3 -c "import PyQt6.QtWidgets, PyQt6.QtSvg" 2>/dev/null || { echo "Falta el paquete python3-pyqt6"; exit 1; }
mkdir -p "$app" "$bin" "$data/applications" "$data/icons/hicolor/scalable/apps"
install -m 755 terminal_isla.py "$app/terminal_isla.py"
install -m 644 cristal.py islaui-terminal.svg ../archivos/terminal_core.py ../../plasmoide/contents/scripts/menu_isla.py "$app/"
rm -rf "${app:?}/vendor" && cp -r ../archivos/vendor "$app/vendor"
install -m 644 islaui-terminal.svg "$data/icons/hicolor/scalable/apps/islaui-terminal.svg"
printf '#!/bin/sh\nexec python3 "%s/terminal_isla.py" "$@"\n' "$app" > "$bin/terminal-isla"
chmod 755 "$bin/terminal-isla"
sed "s|^Exec=terminal-isla|Exec=$bin/terminal-isla|" terminal-isla.desktop > "$data/applications/terminal-isla.desktop"
