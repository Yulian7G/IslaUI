#!/usr/bin/env python3
# Las ventanas de IslaUI las crea plasmashell y el dock las mostraba como «Plasma».
# Esta regla de KWin les da su propia identidad (nombre e icono):  regla-ventanas.py poner | quitar [notas]
# También junta con «Notas» las ventanas de Google Keep y OneNote que abre el navegador.
import configparser, filecmp, os, shutil, subprocess, sys

PATH = (os.environ.get("XDG_CONFIG_HOME") or os.path.expanduser("~/.config")) + "/kwinrulesrc"
# regla: (descripción, identidad que recibe, cómo se reconoce la ventana)
REGLAS = {
    "islaui-fotos": ("Fotos de Isla", "org.islaui.galeria",
                     (("title", "Fotos de Isla"), ("titlematch", "2"), ("wmclass", "plasmashell"), ("wmclassmatch", "2"))),
    "islaui-notas": ("Notas en el navegador", "org.islaui.notas",
                     (("wmclass", r"^(chrome|chromium|brave|msedge|vivaldi)-(keep[.]google[.]com__|www[.]onenote[.]com__notebooks)-.*$"),
                      ("wmclassmatch", "3"))),
}
# KWin recuerda si quedó maximizada. El sitio NO va en la regla: es una coordenada de todo el escritorio y
# devolvía la ventana al monitor de antes; del sitio y el tamaño se encarga el script islaui-tamanos.
RECORDAR = (("maximizehorizrule", "4"), ("maximizevertrule", "4"), ("types", "1"))
APPS = {"notasapp": ("Notas", "org.islaui.notas"), "musica": ("Música", "org.islaui.musica"),
        "reloj": ("Reloj", "org.islaui.reloj"),
        "archivos": ("Archivos de Isla", "tahoe-files"), "terminal": ("Terminal Isla", "terminal-isla"),
        "ajustes": ("Configuración de Isla", "io.github.cristal.settings")}
for _id, (_nombre, _clase) in APPS.items():
    REGLAS["islaui-" + _id] = (_nombre, None, (("wmclass", _clase), ("wmclassmatch", "1")))

# «quitar» a secas es apagar Faro o las apps: lo demás solo se va al desinstalar («quitar todo»)
QUITAR = {"islaui-notas"} if sys.argv[2:] == ["notas"] else {"islaui-reloj"} if sys.argv[2:] == ["reloj"] else set(REGLAS) if sys.argv[2:] == ["todo"] else {"islaui-fotos"}
QUITANDO = sys.argv[1:2] == ["quitar"]
CAMBIAN = QUITAR if QUITANDO else set(REGLAS)

ini = configparser.RawConfigParser(strict=False, delimiters=("=",), comment_prefixes=("#",))
ini.optionxform = str
ini.read(PATH, encoding="utf-8")
if not ini.has_section("General"):
    ini.add_section("General")
VIEJAS = ("islaui-archivos",)   # reglas que ya no se usan: se borran
# KWin reciente guarda la lista en «Order» y el antiguo en «rules». Hay que juntar las dos: al ver
# «rules», KWin borra toda regla que no esté ahí (se perderían las del usuario).
previas = (ini.get("General", "rules", fallback="") + "," + ini.get("General", "Order", fallback="")).split(",")
ids = [i for i in dict.fromkeys(previas) if i and i not in CAMBIAN and i not in VIEJAS]
for rid in VIEJAS:
    ini.remove_section(rid)
for rid, (titulo, app, ventana) in REGLAS.items():
    if rid not in CAMBIAN:
        continue
    if QUITANDO:
        ini.remove_section(rid)
        continue
    if not ini.has_section(rid):        # si ya existe se conserva: ahí guarda KWin posición y tamaño
        ini.add_section(rid)
    identidad = (("desktopfile", app), ("desktopfilerule", "2")) if app else ()
    ini.remove_option(rid, "sizerule")   # del tamaño se encarga el script islaui-tamanos
    ini.remove_option(rid, "size")
    ini.remove_option(rid, "positionrule")   # lo que dejaron versiones anteriores
    ini.remove_option(rid, "position")
    for k, v in (("Description", "IslaUI: " + titulo), *ventana, *identidad, *RECORDAR):
        ini.set(rid, k, v)
    ids.append(rid)
ini.set("General", "rules", ",".join(ids))
ini.set("General", "count", str(len(ids)))
ini.remove_option("General", "Order")   # KWin la vuelve a escribir a partir de «rules»
os.makedirs(os.path.dirname(PATH), exist_ok=True)
with open(PATH + ".nuevo", "w", encoding="utf-8") as f:
    ini.write(f, space_around_delimiters=False)
os.replace(PATH + ".nuevo", PATH)


def llamar(*orden):
    subprocess.run(orden, capture_output=True)


def guion_tamanos():
    """El script de KWin que devuelve a cada app su tamaño: se instala aquí y se va con «quitar todo»."""
    origen = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "kwin-tamanos")
    datos = os.environ.get("XDG_DATA_HOME") or os.path.expanduser("~/.local/share")
    destino = os.path.join(datos, "kwin", "scripts", "islaui-tamanos")
    quitar = QUITANDO and sys.argv[2:] == ["todo"]
    if QUITANDO and not quitar:
        return
    archivos = ("metadata.json", os.path.join("contents", "ui", "tamanos3.qml"))
    cambia = quitar or not all(os.path.isfile(os.path.join(destino, a)) and
                               filecmp.cmp(os.path.join(origen, a), os.path.join(destino, a), False) for a in archivos)
    try:
        if quitar:
            shutil.rmtree(destino, ignore_errors=True)
        elif cambia:
            shutil.copytree(origen, destino, dirs_exist_ok=True)
            # cada versión lleva otro nombre: KWin guarda en memoria el archivo ya leído
            for n in ("main.qml", "tamanos2.qml"):
                viejo = os.path.join(destino, "contents", "ui", n)
                if os.path.exists(viejo):
                    os.remove(viejo)
        llamar("kwriteconfig6", "--file", "kwinrc", "--group", "Plugins", "--key", "islaui-tamanosEnabled",
               "false" if quitar else "true")
    except OSError:
        return
    if cambia:   # KWin no vuelve a leer un script ya cargado
        llamar("busctl", "--user", "call", "org.kde.KWin", "/Scripting", "org.kde.kwin.Scripting",
               "unloadScript", "s", "islaui-tamanos")


guion_tamanos()
llamar("busctl", "--user", "call", "org.kde.KWin", "/KWin", "org.kde.KWin", "reconfigure")
llamar("busctl", "--user", "call", "org.kde.KWin", "/Scripting", "org.kde.kwin.Scripting", "start")
