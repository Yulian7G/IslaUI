#!/usr/bin/env python3
"""Respaldo de los ajustes de IslaUI.

    respaldo.py guardar          crea IslaUI-ajustes-<fecha>.zip en Descargas
    respaldo.py buscar           dice cuál es el respaldo más reciente de Descargas
    respaldo.py restaurar <zip>  lo aplica y reinicia la barra

Solo entran los archivos de la lista: nunca claves de IA ni datos personales."""
import glob, json, os, subprocess, sys, time, zipfile

import ajustes

cfg, data = ajustes.cfg, ajustes.data
ARCHIVOS = ("islaui/ajustes.json", "islaui/botones", "islaui/notas", "islaui/widgets.json", "islaui/reloj.json",
            "dynamic-island/dock-launchers", "dynamic-island/dock-off", "dynamic-island/menu-global",
            "dynamicislandrc", "cristalsettingsrc", "terminal-isla.json", "tahoe-files/config.json")
# propios de cada equipo: lo que KDE tenía antes de IslaUI no viaja en el respaldo
DEL_EQUIPO = ("antesBlur", "antesBlurDx", "antesAnim", "antesSinBlur", "antesVidrio")


def descargas():
    try:
        d = subprocess.run(["xdg-user-dir", "DOWNLOAD"], capture_output=True, text=True, timeout=5).stdout.strip()
        if d and d != os.path.expanduser("~") and os.path.isdir(d):
            return d
    except (OSError, subprocess.TimeoutExpired):
        pass
    return os.path.expanduser("~/Descargas")


def empaquetar(destino):
    presentes = [a for a in ARCHIVOS if os.path.isfile(os.path.join(cfg, a))]
    os.makedirs(os.path.dirname(destino), exist_ok=True)
    with zipfile.ZipFile(destino, "w", zipfile.ZIP_DEFLATED) as z:
        z.writestr("islaui-respaldo.json", json.dumps({"formato": 1, "version": ajustes.version()}))
        for a in presentes:
            z.write(os.path.join(cfg, a), a)
    return len(presentes)


def guardar():
    base = os.path.join(descargas(), "IslaUI-ajustes-" + time.strftime("%Y-%m-%d"))
    destino, n = base + ".zip", 2
    while os.path.lexists(destino):
        destino, n = "%s-%d.zip" % (base, n), n + 1
    if not empaquetar(destino):
        os.remove(destino)
        return {"error": "Todavía no hay ajustes que guardar."}
    return {"archivo": os.path.basename(destino)}


def buscar():
    hay = sorted(glob.glob(os.path.join(glob.escape(descargas()), "IslaUI-ajustes-*.zip")), key=os.path.getmtime)
    return {"ruta": hay[-1], "archivo": os.path.basename(hay[-1])} if hay else {}


def restaurar(ruta):
    try:
        z = zipfile.ZipFile(ruta)
        if json.loads(z.read("islaui-respaldo.json"))["formato"] != 1:
            raise ValueError
        # solo nombres de la lista (nada de rutas raras) y de tamaño razonable
        nuevos = {i.filename: z.read(i) for i in z.infolist() if i.filename in ARCHIVOS and i.file_size < 2_000_000}
    except (OSError, ValueError, KeyError, zipfile.BadZipFile):
        return {"error": "Ese archivo no es un respaldo de IslaUI."}
    antes = ajustes.load()
    empaquetar(os.path.join(data, "islaui", "antes-de-restaurar.zip"))
    for nombre, contenido in nuevos.items():
        destino = os.path.join(cfg, nombre)
        os.makedirs(os.path.dirname(destino), exist_ok=True)
        with open(destino + ".nuevo", "wb") as f:
            f.write(contenido)
        os.replace(destino + ".nuevo", destino)
    # aplicar en KDE lo que no basta con escribir en el archivo
    o = ajustes.load()
    o.update({k: antes[k] for k in DEL_EQUIPO})
    ajustes.rendimiento(o)
    ajustes.save(o)
    ajustes.run("sh", os.path.join(os.path.dirname(os.path.abspath(__file__)), "ventanas.sh"), "poner")
    ajustes.run("python3", os.path.join(os.path.dirname(os.path.abspath(__file__)), "reloj_motor.py"), "programar")
    try:      # el instalador puede haber puesto los botones sin anotarlo en los ajustes
        with open(os.path.join(cfg, "islaui", "botones")) as f:
            o["botones"] = "derecha" if f.read().strip() == "derecha" else "izquierda"
        ajustes.save(o)
    except OSError:
        pass
    ajustes.botones(o["botones"])
    ajustes.appearance(o)
    if o["acento"]:
        ajustes.run("plasma-apply-colorscheme", "--accent-color", o["acento"])
    return {"restaurado": len(nuevos)}


def main(args):
    if args == ["guardar"]:
        r = guardar()
    elif args == ["buscar"]:
        r = buscar()
    elif len(args) == 2 and args[0] == "restaurar":
        r = restaurar(args[1])
        if "restaurado" in r:      # la barra, el dock y los widgets leen todo al arrancar
            subprocess.Popen(["sh", "-c", "sleep 1; systemctl --user restart plasma-plasmashell"],
                             start_new_session=True, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    else:
        print(__doc__)
        return 2
    print(json.dumps(r))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
