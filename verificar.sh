#!/bin/bash
# Se ejecuta antes de armar el instalador: si algo está roto, no se genera.
cd "$(dirname "$0")" || exit 1
mal=0
for f in $(find src instalador -name '*.sh'); do
    case "$(head -1 "$f")" in *bash*) bash -n "$f" || mal=1 ;; *) sh -n "$f" || mal=1 ;; esac
done
python3 - <<'PY' || mal=1
import json, pathlib, sys
mal = 0
for f in pathlib.Path(".").rglob("*.py"):
    try: compile(f.read_text(encoding="utf-8"), str(f), "exec")
    except SyntaxError as e: print(f, e); mal = 1
for f in ("src/novedades.json", "src/plasmoide/metadata.json"):
    json.load(open(f, encoding="utf-8"))
v = json.load(open("src/plasmoide/metadata.json"))["KPlugin"]["Version"]
n = json.load(open("src/novedades.json", encoding="utf-8"))
if not any(e["version"] == v for e in n): print("Faltan las novedades de la", v); mal = 1
for e in n:
    for c in e["novedades"]:
        if not (isinstance(c, dict) and {"color", "titulo", "texto"} <= c.keys()):
            print("Novedad mal escrita en la", e["version"]); mal = 1
sys.exit(mal)
PY
lint=$(command -v qmllint-qt6 || command -v qmllint || echo /usr/lib/qt6/bin/qmllint)
if [ -x "$lint" ]; then
    r=$(find src instalador -name '*.qml' -exec "$lint" {} + 2>&1 | grep -i 'syntax\|Expected token')
    [ -z "$r" ] || { echo "$r" | head; mal=1; }
fi
# el menú de las apps en QML: Configuración se compila aparte y lleva su copia
cmp -s src/plasmoide/contents/scripts/MenuIsla.qml src/apps/configuracion/qml/MenuIsla.qml || { echo "MenuIsla.qml: la copia de Configuración no es igual"; mal=1; }
for f in pruebas/*.sh; do bash "$f" || mal=1; done
[ "$mal" = 0 ] || { echo "Hay errores: no se genera el instalador."; exit 1; }
echo "Verificación correcta"
