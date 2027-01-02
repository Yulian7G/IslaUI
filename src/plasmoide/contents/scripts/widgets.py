#!/usr/bin/env python3
# Widgets del escritorio.  get | set <lista en base64> | sys | extra | fondo oscuro|claro
import base64, json, os, re, shutil, sys, time, urllib.parse
cfg = os.environ.get("XDG_CONFIG_HOME") or os.path.expanduser("~") + "/.config"
FILE = cfg + "/islaui/widgets.json"
def wallpaper(dark):
    """Imagen del fondo de la primera pantalla (complemento «Imagen» o «Presentación»)."""
    groups, cur = {}, ""
    try:
        with open(cfg + "/plasma-org.kde.plasma.desktop-appletsrc", encoding="utf-8", errors="replace") as f:
            for line in f:
                line = line.strip()
                if line.startswith("["):
                    cur = line
                elif "=" in line:
                    k, v = line.split("=", 1)
                    groups.setdefault(cur, {})[k] = v
    except OSError:
        return ""
    found = []
    for g, keys in groups.items():
        m = re.fullmatch(r"\[Containments\]\[(\d+)\]", g)
        if not m or "wallpaperplugin" not in keys:
            continue
        conf = groups.get("%s[Wallpaper][%s][General]" % (g, keys["wallpaperplugin"]), {})
        screen = keys.get("lastScreen", "0")
        if keys["wallpaperplugin"] in ("org.kde.image", "org.kde.slideshow"):
            # sin Image guardada, Plasma usa la del tema
            path = conf.get("Image", "") or ("/usr/share/wallpapers/Next/" if keys["wallpaperplugin"] == "org.kde.image" else "")
            if path:
                found.append((screen != "0", int(m.group(1)), path))
    if not found:
        return ""
    path = sorted(found)[0][2]
    if path.startswith("file://"):
        path = urllib.parse.unquote(path[7:])
    if os.path.isdir(path):       # paquete de fondo: se toma la imagen más grande
        for sub in (["contents/images_dark"] if dark else []) + ["contents/images"]:
            d = os.path.join(path, sub)
            if os.path.isdir(d):
                def area(n):
                    r = re.match(r"(\d+)x(\d+)", n)
                    return int(r.group(1)) * int(r.group(2)) if r else 0
                names = sorted(os.listdir(d), key=area)
                if names:
                    path = os.path.join(d, names[-1])
                    break
    return "file://" + urllib.parse.quote(path) if os.path.isfile(path) else ""
if len(sys.argv) > 2 and sys.argv[1] == "set":
    items = json.loads(base64.b64decode(sys.argv[2]))
    os.makedirs(os.path.dirname(FILE), exist_ok=True)
    with open(FILE + ".nuevo", "w") as f:
        json.dump(items, f)
    os.replace(FILE + ".nuevo", FILE)
elif len(sys.argv) > 1 and sys.argv[1] == "fondo":
    print(wallpaper(len(sys.argv) > 2 and sys.argv[2] == "oscuro"))
elif len(sys.argv) > 1 and sys.argv[1] == "extra":
    # lo que enseñan los widgets de Notas y de Reloj mundial: solo se lee, nunca se escribe
    import datetime as dt, zoneinfo
    def leer(ruta, vacio):
        try:
            with open(ruta, encoding="utf-8") as f:
                return json.load(f)
        except (OSError, ValueError):
            return vacio
    datos = os.environ.get("XDG_DATA_HOME") or os.path.expanduser("~/.local/share")
    notas = [n for n in leer(datos + "/islaui/notas-isla.json", []) if isinstance(n, dict)]
    nota = max(notas, key=lambda n: n.get("cambio", 0) or 0) if notas else None
    nombres = {"Mexico_City": "Ciudad de México", "New_York": "Nueva York", "Los_Angeles": "Los Ángeles", "London": "Londres",
               "Paris": "París", "Tokyo": "Tokio", "Berlin": "Berlín", "Rome": "Roma", "Bogota": "Bogotá", "Cancun": "Cancún",
               "Moscow": "Moscú", "Seoul": "Seúl", "Sao_Paulo": "São Paulo", "Shanghai": "Pekín", "Sydney": "Sídney"}
    reloj = leer(cfg + "/islaui/reloj.json", {})
    zonas = (reloj.get("ciudades") if isinstance(reloj, dict) else None) or ["America/New_York", "Europe/Madrid", "Asia/Tokyo"]
    ahora = dt.datetime.now(dt.timezone.utc)
    ciudades = []
    for z in zonas[:4]:
        try:
            desfase = int(ahora.astimezone(zoneinfo.ZoneInfo(z)).utcoffset().total_seconds() // 60)
        except (KeyError, ValueError, OSError):
            continue
        corto = z.rsplit("/", 1)[-1]
        ciudades.append({"nombre": nombres.get(corto, corto.replace("_", " ")), "desfase": desfase})
    print(json.dumps({"nota": {"titulo": str(nota.get("titulo", ""))[:80], "texto": str(nota.get("texto", ""))[:600]} if nota else None,
                      "ciudades": ciudades}))
elif len(sys.argv) > 1 and sys.argv[1] == "sys":
    def cpu():
        with open("/proc/stat") as f:
            v = [int(x) for x in f.readline().split()[1:9]]
        return sum(v), v[3] + v[4]
    a = cpu(); time.sleep(0.35); b = cpu()
    mem = {}
    with open("/proc/meminfo") as f:
        for line in f:
            k, v = line.split(":"); mem[k] = int(v.split()[0])
    used = mem["MemTotal"] - mem["MemAvailable"]
    d = shutil.disk_usage(os.path.expanduser("~"))
    print(json.dumps({"cpu": round(100 * (1 - (b[1] - a[1]) / max(1, b[0] - a[0]))), "ram": round(100 * used / mem["MemTotal"]),
                      "ramUsed": round(used / 1048576, 1), "ramTotal": round(mem["MemTotal"] / 1048576),
                      "disk": round(100 * d.used / d.total)}))
else:
    try:
        with open(FILE) as f:
            print(json.dumps(json.load(f)))
    except (OSError, ValueError):
        print("[]")
