#!/usr/bin/env python3
# Ajustes de IslaUI.  get | set <clave> <valor> | horario | actualizar
# Cada orden imprime una línea JSON con todos los ajustes.
import configparser, json, os, re, subprocess, sys, time, urllib.request, hashlib, shutil

home = os.path.expanduser("~")
cfg = os.environ.get("XDG_CONFIG_HOME") or home + "/.config"
data = os.environ.get("XDG_DATA_HOME") or home + "/.local/share"
FILE = cfg + "/islaui/ajustes.json"
MARCA = data + "/islaui/aviso-version.json"     # la última versión vista (avisos.py)
BASE = {"dockTamano": 52, "dockZoom": 0.55, "dockCristal": 0.30, "dockAnim": "salto", "dockEfecto": "onda", "dockIconos": True, "dockHover": "lupa", "acento": "", "apariencia": "oscuro", "animaciones": "isla",
        "sonidoInicio": "isla", "antesSonidoInicio": "", "antesSonidoCierre": "", "antesSonidoCierreArchivo": "", "botones": "izquierda", "claroDesde": 7, "claroHasta": 19, "repo": "Yulian7G/IslaUI", "avisos": True, "avisoDispositivos": True, "stage": False, "stageTodas": False, "ccClasico": False, "ccAnimaciones": True, "ccIconos": True, "mar": "fluido", "unidades": "metrico",
        "capturas": True, "sonidos": True, "fotosVideos": True, "dockEsquivar": False, "dockFijo": False, "esq_tl": "nada", "esq_tr": "nada", "esq_bl": "nada", "esq_br": "nada"}
# ---------- rendimiento ----------
OPCIONES = ("ahorro", "blurSuave", "animRapidas", "fondosQuietos", "sinBlur")
PERFILES = {"completo": (), "equilibrado": ("ahorro", "fondosQuietos"), "ligero": OPCIONES}
BASE.update({k: False for k in OPCIONES}, antesBlur="", antesBlurDx="", antesAnim="", antesSinBlur="", antesVidrio=0, perfilElegido=False)

def equipo(o):
    """Qué equipo es y qué perfil le conviene."""
    hilos = os.cpu_count() or 4
    cpu, gb = "", 8.0
    try:
        with open("/proc/cpuinfo") as f:
            m = re.search(r"^model name\s*:\s*(.+)$", f.read(), re.M)
        cpu = re.sub(r"\((R|TM)\)|\bCPU\b|\s+@.*$|\s+with .*Graphics$", "", m.group(1)).strip() if m else ""
        with open("/proc/meminfo") as f:
            gb = int(f.readline().split()[1]) / 1048576
    except (OSError, ValueError, IndexError):
        pass
    perfil = "ligero" if hilos <= 2 or gb <= 4.5 else "equilibrado" if hilos <= 4 or gb <= 8.5 else "completo"
    ram = next((n for n in (2, 4, 6, 8, 12, 16, 24, 32, 48, 64) if gb <= n * 1.02), round(gb))
    return {"betterblur": betterblur(), "cpu": cpu, "hilos": hilos, "ram": ram, "recomendado": perfil, "actual": perfil_de(o) if o["perfilElegido"] else ""}

def perfil_de(o):
    puestas = {k for k in OPCIONES if o[k]}
    return next((n for n, v in PERFILES.items() if set(v) == puestas), "personalizado")

def leer_kde(archivo, grupo, clave):
    try:
        return subprocess.run(["kreadconfig6", "--file", archivo, "--group", grupo, "--key", clave],
                              capture_output=True, text=True, timeout=8).stdout.strip()
    except (OSError, subprocess.TimeoutExpired):
        return ""

def poner_kde(o, activo, marca, archivo, grupo, clave, valor):
    """Cambia un ajuste de KDE guardando el de antes; al quitarlo vuelve como estaba."""
    base = ["kwriteconfig6", "--notify", "--file", archivo, "--group", grupo, "--key", clave]
    if activo:
        antes = leer_kde(archivo, grupo, clave)
        if not o[marca]:
            o[marca] = antes or "-"
        try:
            if antes and float(antes) <= float(valor):
                return                 # ya estaba igual o más ligero
        except ValueError:
            pass
        run(*base, valor)
    elif o[marca]:
        run(*base, "--delete") if o[marca] == "-" else run(*base, o[marca])
        o[marca] = ""

def sonido_inicio(o, quitar=False):
    """Sonidos de entrar y salir. Los de IslaUI los tocan sus pantallas (la de inicio y el menú de apagado) y el de
    Plasma se calla: un aviso de salida solo con sonido hace que Plasma espere unos segundos antes de cerrar.
    Con «plasma» o al desinstalar vuelve todo como estaba."""
    puede = not quitar and os.path.isdir(data + "/islaui/arranque") and bool(shutil.which("pw-play") or shutil.which("paplay"))
    modo = o["sonidoInicio"] if puede else "plasma"
    plasma_evento(o, "startkde", "Action", "antesSonidoInicio", None if modo == "plasma" else "")
    # sin el menú de IslaUI, el de entrada sigue siendo el suyo pero al salir se queda el de Plasma
    salida = None if modo == "isla" and not os.path.isdir(data + "/islaui/bloqueo") else {"isla": "", "no": ""}.get(modo)
    plasma_evento(o, "exitkde", "Action", "antesSonidoCierre", salida)
    plasma_evento(o, "exitkde", "Sound", "antesSonidoCierreArchivo", None)

def plasma_evento(o, evento, clave, marca, valor):
    """Pone un valor en los avisos de Plasma guardando el que tenías; con None lo devuelve."""
    archivo, grupo = "plasma_workspace.notifyrc", "Event/" + evento
    base = ["kwriteconfig6", "--file", archivo, "--group", grupo, "--key", clave]
    if valor is not None:
        if not o[marca]:
            c = configparser.ConfigParser(interpolation=None, strict=False)
            c.optionxform = str
            try:
                c.read(cfg + "/" + archivo, encoding="utf-8")
            except (configparser.Error, UnicodeError):
                pass
            o[marca] = "=" + c.get(grupo, clave) if c.has_option(grupo, clave) else "-"
        run(*base, valor)
    elif o[marca]:
        run(*base, "--delete") if o[marca] == "-" else run(*base, o[marca][1:])
        o[marca] = ""

def betterblur(orden=None):
    """Estado de Better Blur DX ("" si no está instalado); con orden, lo apaga o enciende."""
    if orden:
        script = data + "/islaui/betterblur.sh"
        if os.path.exists(script):
            run("bash", script, orden)
    try:
        with open(data + "/islaui/betterblur") as f:
            return f.read().strip()
    except OSError:
        return ""

def rendimiento(o):
    """Aplica en KDE lo que no es de la barra: desenfoque y animaciones de las ventanas."""
    antes = (o["antesBlur"], o["antesBlurDx"], o["antesAnim"])
    if os.path.exists(data + "/islaui/betterblur") or o["antesBlurDx"]:
        poner_kde(o, o["blurSuave"], "antesBlurDx", "kwinrc", "Effect-better-blur-dx", "BlurStrength", "4")
    poner_kde(o, o["blurSuave"], "antesBlur", "kwinrc", "Effect-blur", "BlurStrength", "4")
    poner_kde(o, o["animRapidas"], "antesAnim", "kdeglobals", "KDE", "AnimationDurationFactor", "0.5")
    # sin desenfoque: se apaga el efecto de KWin y las ventanas pasan a casi opacas para que se lean
    ya = bool(o["antesSinBlur"])
    poner_kde(o, o["sinBlur"], "antesSinBlur", "kwinrc", "Plugins", "blurEnabled", "false")
    if o["sinBlur"] != ya:
        if o["sinBlur"]:
            o["antesVidrio"] = glass()
            glass(max(o["antesVidrio"], 92))
        elif o["antesVidrio"]:
            glass(o["antesVidrio"])
        run("busctl", "--user", "call", "org.kde.KWin", "/Effects", "org.kde.kwin.Effects",
            "unloadEffect" if o["sinBlur"] else "loadEffect", "s", "blur")
        run("busctl", "--user", "call", "org.kde.KWin", "/KWin", "org.kde.KWin", "reconfigure")
    if antes != (o["antesBlur"], o["antesBlurDx"], o["antesAnim"]):
        run("busctl", "--user", "call", "org.kde.KWin", "/Effects", "org.kde.kwin.Effects", "reconfigureEffect", "s", "better_blur_dx")
        run("busctl", "--user", "call", "org.kde.KWin", "/Effects", "org.kde.kwin.Effects", "reconfigureEffect", "s", "blur")
        run("busctl", "--user", "call", "org.kde.KWin", "/KWin", "org.kde.KWin", "reconfigure")

ACCIONES = ("nada", "mission", "escritorio", "bloquear", "stage", "spotlight")

def run(*cmd):
    try:
        return subprocess.run(cmd, capture_output=True, text=True, timeout=20).returncode == 0
    except (OSError, subprocess.TimeoutExpired):
        return False

def load():
    try:
        with open(FILE) as f:
            return {**BASE, **{k: v for k, v in json.load(f).items() if k in BASE}}
    except (OSError, ValueError):
        return dict(BASE)

def save(o):
    os.makedirs(os.path.dirname(FILE), exist_ok=True)
    with open(FILE + ".nuevo", "w") as f:
        json.dump(o, f)
    os.replace(FILE + ".nuevo", FILE)

def glass(value=None):
    """Opacidad de las ventanas (20-100), la que leen el estilo y la barra de título."""
    path = cfg + "/cristalsettingsrc"
    ini = configparser.ConfigParser(interpolation=None)
    ini.optionxform = str
    try:
        ini.read(path)
    except configparser.Error:
        return 62
    if value is None:
        try:
            return int(ini.get("General", "glass", fallback=62))
        except ValueError:
            return 62
    if not ini.has_section("General"):
        ini.add_section("General")
    ini.set("General", "glass", str(max(20, min(100, int(value)))))
    with open(path, "w") as f:
        ini.write(f, space_around_delimiters=False)

def botones(lado):
    """Semáforo a la izquierda o a la derecha: barra de KWin (y con ella GTK y Chrome) y apps de Isla."""
    os.makedirs(cfg + "/islaui", exist_ok=True)
    with open(cfg + "/islaui/botones", "w") as f:
        f.write(lado + "\n")
    izq, der = ("", "IAX") if lado == "derecha" else ("XIA", "")
    for clave, valor in (("ButtonsOnLeft", izq), ("ButtonsOnRight", der)):
        run("kwriteconfig6", "--notify", "--file", "kwinrc", "--group", "org.kde.kdecoration2", "--key", clave, valor)
    run("busctl", "--user", "call", "org.kde.KWin", "/KWin", "org.kde.KWin", "reconfigure")

# ---------- varios monitores ----------
def plasma(js):
    """Ejecuta un guion dentro de Plasma y devuelve lo que imprima."""
    try:
        r = subprocess.run(["busctl", "--user", "--json=short", "call", "org.kde.plasmashell", "/PlasmaShell",
                            "org.kde.PlasmaShell", "evaluateScript", "s", js], capture_output=True, text=True, timeout=20)
        return json.loads(r.stdout)["data"][0]
    except (OSError, ValueError, LookupError, subprocess.TimeoutExpired):
        return ""

# La pantalla 0 de Plasma es la principal. La isla puede estar en un escritorio o en un panel.
JS_BASE = """var id = "org.local.dynamicisland";
var ds = desktopsForActivity(currentActivity()), ps = panels();
"""

def resoluciones():
    """Resolución real de cada monitor según su posición. Plasma da la medida ya escalada
    (un 4K al 200 % le parece 1920×1080), así que se pregunta a kscreen."""
    res = {}
    try:
        r = subprocess.run(["kscreen-doctor", "-j"], capture_output=True, text=True, timeout=8)
        for o in json.loads(r.stdout)["outputs"]:
            if not o.get("enabled") or not o.get("connected", True):
                continue
            for m in o.get("modes", []):
                if str(m.get("id")) == str(o.get("currentModeId")):
                    an, al = m["size"]["width"], m["size"]["height"]
                    if o.get("rotation") in (2, 8):      # en vertical
                        an, al = al, an
                    res[(o["pos"]["x"], o["pos"]["y"])] = "%d×%d" % (an, al)
    except (OSError, ValueError, LookupError, TypeError, subprocess.TimeoutExpired):
        pass
    return res

def monitores():
    salida = plasma(JS_BASE + """var actual = -1;
ds.concat(ps).forEach(function (c) { if (actual < 0 && c.widgets(id).length) actual = c.screen });
for (var i = 0; i < screenCount; i++) { var g = screenGeometry(i); print("m " + i + " " + g.width + " " + g.height + " " + g.x + " " + g.y + "\\n") }
print("a " + actual + "\\n");""")
    lista, actual, reales = [], 0, resoluciones()
    for linea in salida.split("\n"):
        v = linea.split()
        if len(v) == 6 and v[0] == "m":
            lista.append({"n": int(v[1]), "medida": reales.get((int(v[4]), int(v[5])), "%s×%s" % (v[2], v[3]))})
        elif len(v) == 2 and v[0] == "a":
            actual = int(v[1])
    return {"monitores": lista, "monitor": actual}

def mover(n):
    """Pasa la isla (con su dock) a otra pantalla. Primero se pone en la nueva y luego se quita de la vieja."""
    if monitores()["monitor"] != n:
        # avisa a la isla para que se recoja con su animación (la nueva recibe el mismo aviso y llega rebotando)
        run("busctl", "--user", "call", "org.kde.krunner", "/org/islaui", "org.islaui.Spotlight", "Assistant",
            "s", "@mudanza:%d" % int(time.time() * 1000))
        time.sleep(0.62)
    plasma(JS_BASE + """var n = %d;
var enPanel = ps.filter(function (p) { return p.widgets(id).length });
if (n < screenCount && enPanel.length) enPanel[0].screen = n;
else {
    var destino = ds.filter(function (d) { return d.screen === n })[0];
    if (destino) {
        if (!destino.widgets(id).length) destino.addWidget(id);
        ds.forEach(function (d) { if (d.screen !== n) d.widgets(id).forEach(function (w) { w.remove() }) });
    }
}""" % n)

def themed():
    return os.path.exists(data + "/color-schemes/IslaClaro.colors")

def scheme(light):
    want = "IslaClaro" if light else "Isla"
    try:
        current = subprocess.run(["kreadconfig6", "--file", "kdeglobals", "--group", "General", "--key", "ColorScheme"],
                                 capture_output=True, text=True).stdout.strip()
    except OSError:
        return
    if themed() and current != want and current.startswith("Isla"):      # otro esquema elegido por ti: no se toca
        run("plasma-apply-colorscheme", want)
        run("busctl", "--user", "call", "org.kde.KWin", "/KWin", "org.kde.KWin", "reconfigure")

def appearance(o):
    mode = o["apariencia"]
    if mode == "auto":
        hour = time.localtime().tm_hour
        scheme(o["claroDesde"] <= hour < o["claroHasta"])
    else:
        scheme(mode == "claro")

def version():
    try:
        with open(os.path.join(os.path.dirname(__file__), "..", "..", "metadata.json")) as f:
            return json.load(f)["KPlugin"]["Version"]
    except (OSError, ValueError, KeyError):
        return "?"

def newer(a, b):
    nums = lambda v: [int(n) for n in re.findall(r"\d+", v)]
    return nums(a) > nums(b)

def latest(repo):
    """Etiqueta de la última versión publicada, o "" si no se pudo saber."""
    try:
        req = urllib.request.Request("https://api.github.com/repos/%s/releases/latest" % repo,
                                     headers={"User-Agent": "IslaUI", "Accept": "application/vnd.github+json"})
        with urllib.request.urlopen(req, timeout=12) as r:
            return str(json.load(r)["tag_name"])
    except Exception:
        pass
    # un repositorio privado solo se ve con tu sesión: se pregunta a la herramienta de GitHub si la tienes
    try:
        r = subprocess.run(["gh", "api", "repos/%s/releases/latest" % repo, "-q", ".tag_name"],
                           capture_output=True, text=True, timeout=12)
        return r.stdout.strip() if r.returncode == 0 else ""
    except (OSError, subprocess.TimeoutExpired):
        return ""

def en_beta():
    """Si lo instalado salió de una versión de prueba (lo marca publicar.sh beta)."""
    try:
        with open(os.path.join(os.path.dirname(__file__), "..", "..", "metadata.json")) as f:
            return bool(json.load(f).get("X-IslaUI-Beta"))
    except (OSError, ValueError):
        return False

def ultima_beta(repo):
    """Etiqueta de la versión de prueba más nueva, o "" si no hay."""
    lista = None
    try:
        req = urllib.request.Request("https://api.github.com/repos/%s/releases?per_page=20" % repo,
                                     headers={"User-Agent": "IslaUI", "Accept": "application/vnd.github+json"})
        with urllib.request.urlopen(req, timeout=12) as r:
            lista = json.load(r)
    except Exception:
        try:
            r = subprocess.run(["gh", "api", "repos/%s/releases?per_page=20" % repo],
                               capture_output=True, text=True, timeout=12)
            lista = json.loads(r.stdout) if r.returncode == 0 else None
        except (OSError, ValueError, subprocess.TimeoutExpired):
            pass
    mejor = ""
    for v in lista if isinstance(lista, list) else []:
        tag = str(v.get("tag_name", ""))
        if v.get("prerelease") and not v.get("draft") and (not mejor or newer(tag.split("-")[0], mejor.split("-")[0])):
            mejor = tag
    return mejor

def toca(estable):
    """Si esa versión estable se te ofrece: es más nueva, o es la final de la beta que probaste."""
    base = estable.split("-")[0]
    # «v1.6-beta» no es la final de la 1.6: a quien ya la tiene no se le vuelve a ofrecer
    return newer(base, version()) or (en_beta() and "-beta" not in estable and not newer(version(), base))

def buscar(repo):
    """(etiqueta, es_beta) de lo que se puede instalar. ("", False) si estás al día; (None, False) sin respuesta."""
    estable = latest(repo)
    # quien probó una beta también recibe la versión final del mismo número
    if estable and toca(estable):
        return estable, "-beta" in estable      # beta abierta: llega como actualización, pero se dice que es beta
    beta = ultima_beta(repo)
    if beta and newer(beta.split("-")[0], version()):
        return beta, True
    return ("" if estable or beta else None), False

def notas(repo, tag):
    """Lo que trae esa versión (y las que te saltaste), leído del novedades.json publicado con ella."""
    datos = None
    try:
        req = urllib.request.Request("https://raw.githubusercontent.com/%s/%s/src/novedades.json" % (repo, tag),
                                     headers={"User-Agent": "IslaUI"})
        with urllib.request.urlopen(req, timeout=12) as r:
            datos = json.load(r)
    except Exception:
        try:
            r = subprocess.run(["gh", "api", "-H", "Accept: application/vnd.github.raw",
                                "repos/%s/contents/src/novedades.json?ref=%s" % (repo, tag)],
                               capture_output=True, text=True, timeout=12)
            datos = json.loads(r.stdout) if r.returncode == 0 else None
        except (OSError, ValueError, subprocess.TimeoutExpired):
            pass
    try:
        destino = tag.split("-")[0].lstrip("v")
        hasta = [v for v in datos if not newer(v["version"], destino)]
        # de beta a la final del mismo número no hay nada «más nuevo»: se enseña lo de esa versión
        lista = [v for v in hasta if newer(v["version"], version())] or [v for v in hasta if not newer(destino, v["version"])]
        cosas = [{k: str(n.get(k, "")) for k in ("titulo", "texto", "color")}
                 for v in reversed(lista) for n in v.get("novedades", [])]
        cuidado = str(next((v["aviso"] for v in reversed(lista) if v.get("aviso")), ""))
        return {"cosas": cosas, "cuidado": cuidado, "de": destino}
    except Exception:
        return {}

def descargar(repo, tag=""):
    """Baja el instalador de la última versión y comprueba que llegó entero. Devuelve (ruta, error)."""
    dest = os.path.join(os.environ.get("XDG_CACHE_HOME") or os.path.expanduser("~/.cache"), "islaui")
    os.makedirs(dest, mode=0o700, exist_ok=True)
    ruta = os.path.join(dest, "instalador.sh")
    if os.path.exists(ruta):
        os.remove(ruta)
    huella = ""
    try:
        cual = "tags/" + tag if tag else "latest"
        req = urllib.request.Request("https://api.github.com/repos/%s/releases/%s" % (repo, cual),
                                     headers={"User-Agent": "IslaUI", "Accept": "application/vnd.github+json"})
        with urllib.request.urlopen(req, timeout=20) as r:
            a = next(a for a in json.load(r)["assets"] if a["name"] == "instalador.sh")
        huella = a.get("digest") or ""
        req = urllib.request.Request(a["browser_download_url"], headers={"User-Agent": "IslaUI"})
        with urllib.request.urlopen(req, timeout=60) as r, open(ruta, "wb") as f:
            shutil.copyfileobj(r, f)
    except Exception:
        # repositorio privado: con tu sesión de GitHub
        try:
            subprocess.run(["gh", "release", "download", *([tag] if tag else []), "-R", repo, "-p", "instalador.sh", "-O", ruta, "--clobber"],
                           capture_output=True, timeout=180, check=True)
        except Exception:
            return "", "No se pudo descargar. Revisa tu conexión y vuelve a intentarlo."
    try:
        with open(ruta, "rb") as f:
            datos = f.read()
    except OSError:
        datos = b""
    if not datos.startswith(b"#!/bin/bash") or b"\n__CARGA__\n" not in datos or (
            huella.startswith("sha256:") and hashlib.sha256(datos).hexdigest() != huella[7:]):
        return "", "La descarga llegó incompleta. Vuelve a intentarlo."
    if b"--silencioso" not in datos.split(b"\n__CARGA__\n")[0]:
        return "", "Esa versión publicada es antigua y no sabe actualizarse desde aquí."
    return ruta, ""

CACHE = os.path.join(os.environ.get("XDG_CACHE_HOME") or os.path.expanduser("~/.cache"), "islaui")
ESTADO = os.path.join(CACHE, "actualizacion.json")

def actualizar_en_segundo_plano(ruta):
    """Aparte de Plasma y de Configuración: ambos pueden reiniciarse mientras se actualiza."""
    os.makedirs(CACHE, mode=0o700, exist_ok=True)
    with open(ESTADO, "w", encoding="utf-8") as f:
        json.dump({"estado": "instalando", "paso": 0, "total": 0, "texto": "Preparando…", "desde": time.time()}, f)
    orden = ["bash", ruta, "--silencioso"]
    if shutil.which("systemd-run"):
        env = ["--setenv=%s=%s" % (k, os.environ[k]) for k in
               ("WAYLAND_DISPLAY", "DISPLAY", "XAUTHORITY", "XDG_CURRENT_DESKTOP") if os.environ.get(k)]
        if subprocess.run(["systemd-run", "--user", "--collect", "--quiet", "--unit=islaui-actualizacion",
                           *env, "--", *orden]).returncode == 0:
            return
    subprocess.Popen(orden, start_new_session=True, stdin=subprocess.DEVNULL,
                     stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)

def avance():
    """Cómo va la actualización; si el proceso murió sin terminar, se dice."""
    try:
        with open(ESTADO, encoding="utf-8") as f:
            e = json.load(f)
    except (OSError, ValueError):
        return {"estado": "nada"}
    if e.get("estado") == "instalando":
        pid = e.get("pid")
        muerto = not os.path.exists("/proc/%d" % pid) if pid else time.time() - e.get("desde", 0) > 90
        if muerto:
            e.update(estado="error", texto="La actualización se interrumpió. Vuelve a intentarlo.")
    return e

def out(o, **extra):
    print(json.dumps({**o, "ventanas": glass(), "version": version(), "en_beta": en_beta(), "tema": themed(), "arranque": os.path.isdir(data + "/islaui/arranque"),
                      "bloqueo": os.path.isdir(data + "/islaui/bloqueo"), **extra}))

def main():
    what = sys.argv[1] if len(sys.argv) > 1 else "get"
    o = load()
    if what == "set" and len(sys.argv) == 4:
        key, value = sys.argv[2], sys.argv[3]
        if key == "monitor" and value.isdigit():
            mover(int(value))
            return out(o)
        if key == "ventanas":
            glass(value)
        elif key == "bloqueo":
            script = data + "/islaui/bloqueo/bloqueo.sh"
            if value == "0" and os.path.exists(script):
                run("bash", script, "quitar")
        elif key == "mar" and value in ("fluido", "ahorro", "quieto"):
            o[key] = value
            # se guarda en el fondo de cada escritorio, lo tenga puesto o no
            plasma("for (const d of desktops()) { d.currentConfigGroup = ['Wallpaper', 'org.local.isla.mar', 'General']; "
                   "d.writeConfig('movimiento', '" + value + "'); d.reloadConfig(); }")
        elif key == "unidades" and value in ("metrico", "ingles"):
            o[key] = value
        elif key in ("ccClasico", "ccAnimaciones", "ccIconos", "stage", "stageTodas", "capturas", "sonidos", "fotosVideos", "avisos", "avisoDispositivos", "dockEsquivar", "dockFijo", "dockIconos") + OPCIONES:
            o[key] = value == "1"
            if key == "capturas" and value != "1":
                run("python3", os.path.join(os.path.dirname(os.path.abspath(__file__)), "capturas.py"), "off")
        elif key.startswith("esq_") and key in BASE and value in ACCIONES:
            o[key] = value
        elif key in ("dockTamano", "claroDesde", "claroHasta"):
            o[key] = int(float(value))
        elif key in ("dockZoom", "dockCristal"):
            o[key] = round(max(0.0, min(1.0, float(value))), 2)
        elif key == "acento" and re.fullmatch(r"#[0-9a-fA-F]{6}", value):
            o[key] = value
            run("plasma-apply-colorscheme", "--accent-color", value)
        elif key == "dockAnim" and value in ("brincos", "flotar", "salto", "gelatina"):
            o[key] = value
        elif key == "dockEfecto" and value in ("onda", "destello", "nada"):
            o[key] = value
        elif key == "sonidoInicio" and value in ("isla", "plasma", "no"):
            o[key] = value
            sonido_inicio(o)
        elif key == "dockHover" and value in ("lupa", "ola", "vivo", "luz"):
            o[key] = value
        elif key == "apariencia" and value in ("oscuro", "claro", "auto"):
            o[key] = value
        elif key == "animaciones" and value in ("isla", "plasma"):
            o[key] = value
            save(o)      # ventanas.sh lee la elección del archivo
            run("sh", os.path.join(os.path.dirname(os.path.abspath(__file__)), "ventanas.sh"), "poner")
        elif key == "botones" and value in ("izquierda", "derecha"):
            o[key] = value
            botones(value)
        elif key == "repo" and re.fullmatch(r"([\w.-]+/[\w.-]+)?", value):
            o[key] = value
        if key in OPCIONES:
            o["perfilElegido"] = True
            rendimiento(o)
        save(o)
        if key == "apariencia":
            appearance(o)
        out(o)
    elif what == "perfil" and len(sys.argv) == 3 and sys.argv[2] in PERFILES:
        o.update({k: k in PERFILES[sys.argv[2]] for k in OPCIONES})
        o["perfilElegido"] = True
        rendimiento(o)
        save(o)
        out(o)
    elif what == "sonidoinicio":
        sonido_inicio(o, sys.argv[2:] == ["quitar"])
        save(o)
        out(o)
    elif what == "betterblur" and len(sys.argv) == 3:
        betterblur("encender" if sys.argv[2] == "1" else "apagar")
        out(o)
    elif what == "monitores":
        print(json.dumps(monitores()))
    elif what == "equipo":
        print(json.dumps(equipo(o)))
    elif what == "horario":
        if o["apariencia"] == "auto":
            appearance(o)
        out(o)
    elif what == "actualizar":
        if not o["repo"]:
            return out(o, aviso="Escribe antes tu repositorio (usuario/proyecto).")
        tag, beta = buscar(o["repo"])
        if tag is None:
            return out(o, aviso="No pude consultar GitHub (¿el repositorio tiene alguna versión publicada?).")
        if beta:
            return out(o, aviso="Se encontró una versión de prueba (beta): %s" % tag, prueba=True, **notas(o["repo"], tag),
                       pagina="https://github.com/%s/releases/tag/%s" % (o["repo"], tag))
        if tag:
            # nada se descarga hasta que pulses «Descargar e instalar»
            return out(o, aviso="Hay una versión nueva: %s" % tag, **notas(o["repo"], tag),
                       pagina="https://github.com/%s/releases/latest" % o["repo"])
        out(o, aviso="Tienes la última versión.")
    elif what == "instalar":      # «instalar beta» solo llega tras aceptar el aviso
        if avance().get("estado") == "instalando":
            return out(o, actualizando=True)
        tag = ""
        if sys.argv[2:] == ["beta"]:
            tag, beta = buscar(o["repo"]) if o["repo"] else ("", False)
            if not beta:
                return out(o, aviso="Esa versión de prueba ya no está. Vuelve a buscar.")
        ruta, error = descargar(o["repo"], tag) if o["repo"] else ("", "Falta el repositorio.")
        if error:
            return out(o, aviso=error)
        actualizar_en_segundo_plano(ruta)
        out(o, actualizando=True)
    elif what == "pendiente":     # la versión nueva que ya se avisó, para enseñarla sin buscar otra vez
        try:
            with open(MARCA, encoding="utf-8") as f:
                tag = json.load(f).get("tag", "")
        except (OSError, ValueError):
            tag = ""
        if tag and o["repo"] and toca(tag):
            return print(json.dumps({"aviso": "Hay una versión nueva: %s" % tag, **notas(o["repo"], tag), "prueba": "-beta" in tag, "pagina": "https://github.com/%s/releases/latest" % o["repo"]}))
        print("{}")
    elif what == "avance":
        print(json.dumps(avance()))
    elif what in ("novedades", "novedades-vistas"):
        ruta = data + "/islaui/novedades-pendientes.json"
        try:
            if what == "novedades-vistas":
                os.remove(ruta)
                return print("{}")
            with open(ruta, encoding="utf-8") as f:
                print(json.dumps(json.load(f)))
        except (OSError, ValueError):
            print("{}")
    else:
        out(o)

if __name__ == "__main__":
    main()
