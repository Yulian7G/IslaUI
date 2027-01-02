#!/usr/bin/env bash
# Instalador de "Archivos" (Tahoe Files) para Fedora KDE — instalación por usuario, sin root
set -e
cd "$(dirname "$0")"
PREFIX="${XDG_DATA_HOME:-$HOME/.local/share}"
BIN="$HOME/.local/bin"
APPDIR="$PREFIX/tahoe-files"

echo "==> Comprobando dependencias…"
# Este instalador NO instala ni actualiza paquetes del sistema: solo comprueba y avisa.
FALTA=""
python3 -c "import PyQt6.QtWidgets, PyQt6.QtSvg" 2>/dev/null || FALTA="$FALTA python3-pyqt6"
! command -v rpm >/dev/null || rpm -q kf6-kwindowsystem >/dev/null 2>&1 || FALTA="$FALTA kf6-kwindowsystem"
if [ -n "$FALTA" ]; then
    echo
    echo "    Faltan paquetes:$FALTA"
    echo "    Primero actualiza el sistema completo y luego instálalos:"
    echo "        sudo dnf upgrade --refresh && sudo dnf install$FALTA"
    echo "    (instalar paquetes de Qt sin actualizar todo puede dejar Plasma con versiones mezcladas)"
    exit 1
fi
QTLIB=$(python3 -c "from PyQt6.QtCore import QLibraryInfo as L; print(L.path(L.LibraryPath.LibrariesPath))" 2>/dev/null || true)
case "$QTLIB" in
    /usr/lib*) ;;
    *) echo "    Aviso: python3 carga un PyQt6 de pip ($QTLIB); funcionará, pero sin desenfoque."
       echo "    Para el vidrio: pip uninstall PyQt6 PyQt6-Qt6 PyQt6-sip" ;;
esac
OPT=""
command -v ffmpegthumbnailer >/dev/null || OPT="$OPT ffmpegthumbnailer"
rpm -q kio-fuse >/dev/null 2>&1 || OPT="$OPT kio-fuse"
rpm -q kio-admin >/dev/null 2>&1 || OPT="$OPT kio-admin"
command -v kioclient >/dev/null || OPT="$OPT kde-cli-tools"
command -v pdftoppm >/dev/null || OPT="$OPT poppler-utils"
[ -n "$OPT" ] && echo "    Opcional (miniaturas, carpetas de red/teléfonos y modo administrador): sudo dnf upgrade --refresh && sudo dnf install$OPT"

echo "==> Copiando archivos…"
mkdir -p "$APPDIR" "$BIN" "$PREFIX/applications" "$PREFIX/icons/hicolor/scalable/apps"
install -m 755 tahoe_files.py "$APPDIR/tahoe_files.py"
install -m 644 terminal_core.py "$APPDIR/terminal_core.py"
install -m 644 ../../plasmoide/contents/scripts/menu_isla.py "$APPDIR/menu_isla.py"
install -m 644 ../../plasmoide/contents/scripts/musica_biblioteca.py "$APPDIR/musica_biblioteca.py"
rm -rf "$APPDIR/vendor" && cp -r vendor "$APPDIR/vendor"
install -m 644 islaui-archivos.svg "$PREFIX/icons/hicolor/scalable/apps/islaui-archivos.svg"
rm -f "$PREFIX/icons/hicolor/scalable/apps/tahoe-files.svg" "$APPDIR/tahoe-files.svg"
install -m 644 islaui-archivos.svg "$APPDIR/islaui-archivos.svg"
touch "$PREFIX/icons/hicolor" 2>/dev/null || true
cat > "$BIN/tahoe-files" <<LAUNCH
#!/usr/bin/env bash
exec python3 "$APPDIR/tahoe_files.py" "\$@"
LAUNCH
chmod 755 "$BIN/tahoe-files"
sed "s|^Exec=tahoe-files|Exec=$BIN/tahoe-files|; s|^Exec=env TAHOE_FILES_NEW_INSTANCE=1 tahoe-files|Exec=env TAHOE_FILES_NEW_INSTANCE=1 $BIN/tahoe-files|" \
    tahoe-files.desktop > "$PREFIX/applications/tahoe-files.desktop"
update-desktop-database "$PREFIX/applications" 2>/dev/null || true
kbuildsycoca6 >/dev/null 2>&1 || true

if [ "$1" = "--default" ]; then
    xdg-mime default tahoe-files.desktop inode/directory
    xdg-mime default tahoe-files.desktop x-directory/normal
    # que «Mostrar en carpeta» (Firefox, etc.) abra Archivos aunque esté cerrado
    mkdir -p "$PREFIX/dbus-1/services"
    printf '[D-BUS Service]\nName=org.freedesktop.FileManager1\nExec=%s --dbus-activation\n' "$BIN/tahoe-files" \
        > "$PREFIX/dbus-1/services/org.freedesktop.FileManager1.service"
    echo "==> Establecido como gestor de archivos predeterminado."
fi

echo
echo "Listo. Abre «Archivos» desde el lanzador de aplicaciones o ejecuta: tahoe-files"
echo "Para usarlo como gestor predeterminado:  ./install.sh --default"
