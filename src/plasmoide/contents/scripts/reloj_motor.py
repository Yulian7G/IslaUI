#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""El motor de Reloj: guarda alarmas y temporizadores y los programa en systemd, para que suenen
aunque la app esté cerrada. No necesita Qt.

Uso: reloj_motor.py sonar <id> | orden pausar|seguir|quitar <id> | programar | isla | quitar
"""
import contextlib
import datetime as dt
import fcntl
import json
import os
import shutil
import subprocess
import sys
import threading
import time
import uuid

CFG = os.environ.get("XDG_CONFIG_HOME") or os.path.expanduser("~/.config")
ARCHIVO = os.path.join(CFG, "islaui", "reloj.json")
UNIDADES = os.path.join(CFG, "systemd", "user")
PREFIJO = "islaui-reloj-"
DIAS = ("Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun")     # 0 = lunes
POSPONER = 9 * 60
SONANDO_MAX = 120      # lo que se espera una respuesta al aviso
SONIDO = {"alarma": 45, "temporizador": 15}      # si nadie toca nada, el sonido se calla solo
YO = os.path.abspath(__file__)


def nuevo_id():
    return uuid.uuid4().hex[:10]


def vacio():
    return {"alarmas": [], "temporizadores": [], "ciudades": [], "crono": {"inicio": 0, "suma": 0, "vueltas": []}}


def cargar():
    try:
        with open(ARCHIVO, encoding="utf-8") as f:
            d = json.load(f)
        return {k: d.get(k, v) if isinstance(d.get(k, v), type(v)) else v for k, v in vacio().items()}
    except FileNotFoundError:
        return vacio()
    except (OSError, ValueError, AttributeError):
        # un archivo dañado no se pisa: se aparta
        with contextlib.suppress(OSError):
            os.replace(ARCHIVO, ARCHIVO + ".dañado")
        return vacio()


def guardar(d):
    os.makedirs(os.path.dirname(ARCHIVO), exist_ok=True)
    with open(ARCHIVO + ".nuevo", "w", encoding="utf-8") as f:
        json.dump(d, f, ensure_ascii=False, indent=1)
    os.replace(ARCHIVO + ".nuevo", ARCHIVO)


@contextlib.contextmanager
def cambiar():
    """Leer, cambiar y guardar sin que dos procesos se pisen (la app y una alarma sonando)."""
    os.makedirs(os.path.dirname(ARCHIVO), exist_ok=True)
    with open(ARCHIVO + ".candado", "w") as c:
        fcntl.flock(c, fcntl.LOCK_EX)
        d = cargar()
        yield d
        guardar(d)


def proxima(hora, dias, ahora=None):
    """Momento (datetime local) en que toca sonar. Sin días: la primera vez que llegue esa hora."""
    ahora = ahora or dt.datetime.now()
    h, m = (int(x) for x in hora.split(":"))
    for i in range(8):
        t = (ahora + dt.timedelta(days=i)).replace(hour=h, minute=m, second=0, microsecond=0)
        if t > ahora and (not dias or t.weekday() in dias):
            return t
    return None


def buscar(lista, ident):
    return next((x for x in lista if x.get("id") == ident), None)


# ---------- systemd ----------
def systemctl(*orden):
    with contextlib.suppress(OSError, subprocess.TimeoutExpired):
        subprocess.run(["systemctl", "--user", *orden], capture_output=True, timeout=20)


def cuando(t):
    return t.strftime("%Y-%m-%d %H:%M:%S")


def deseadas(d, ahora=None):
    """{nombre de unidad: (OnCalendar, id)} según lo guardado."""
    ahora = ahora or dt.datetime.now()
    u = {}
    for a in d["alarmas"]:
        if a.get("pospuesta", 0) > ahora.timestamp():
            u[PREFIJO + a["id"] + "-p"] = (cuando(dt.datetime.fromtimestamp(a["pospuesta"])), a["id"])
        if not a.get("activa"):
            continue
        if a.get("dias"):
            u[PREFIJO + a["id"]] = ("%s *-*-* %s:00" % (",".join(DIAS[i] for i in sorted(a["dias"])), a["hora"]), a["id"])
        elif a.get("fecha", 0) > ahora.timestamp():
            u[PREFIJO + a["id"]] = (cuando(dt.datetime.fromtimestamp(a["fecha"])), a["id"])
    for t in d["temporizadores"]:
        if not t.get("resto") and t.get("hasta", 0) > ahora.timestamp():
            u[PREFIJO + t["id"]] = (cuando(dt.datetime.fromtimestamp(t["hasta"])), t["id"])
    return u


def texto_timer(cal):
    return ("[Unit]\nDescription=Reloj de IslaUI\n\n[Timer]\nOnCalendar=%s\nAccuracySec=1s\n\n"
            "[Install]\nWantedBy=timers.target\n") % cal


def texto_servicio(ident):
    ruta = YO.replace("\\", "\\\\").replace('"', '\\"').replace("%", "%%")
    return ('[Unit]\nDescription=Reloj de IslaUI\n\n[Service]\nType=exec\n'
            'ExecStart=/usr/bin/env python3 "%s" sonar %s\n') % (ruta, ident)


def leer(ruta):
    try:
        with open(ruta, encoding="utf-8") as f:
            return f.read()
    except OSError:
        return None


def programar(d=None):
    """Deja en systemd exactamente lo que hay guardado; solo toca lo que cambió."""
    d = d or cargar()
    quiero = deseadas(d)
    hay = set()
    if os.path.isdir(UNIDADES):
        hay = {n[:-6] for n in os.listdir(UNIDADES) if n.startswith(PREFIJO) and n.endswith(".timer")}
    sobran = [n for n in hay if n not in quiero]
    for n in sobran:
        systemctl("disable", "--now", n + ".timer")
        for ext in (".timer", ".service"):
            with contextlib.suppress(OSError):
                os.remove(os.path.join(UNIDADES, n + ext))
    cambiadas = []
    for n, (cal, ident) in quiero.items():
        rt, rs = os.path.join(UNIDADES, n + ".timer"), os.path.join(UNIDADES, n + ".service")
        t, s = texto_timer(cal), texto_servicio(ident)
        if leer(rt) == t and leer(rs) == s:
            continue
        os.makedirs(UNIDADES, exist_ok=True)
        for ruta, texto in ((rt, t), (rs, s)):
            with open(ruta, "w", encoding="utf-8") as f:
                f.write(texto)
        cambiadas.append(n + ".timer")
    if sobran or cambiadas:
        systemctl("daemon-reload")
    for n in cambiadas:
        systemctl("enable", n)
        systemctl("restart", n)


# ---------- la isla ----------
def para_isla(d, ahora=None):
    ahora = ahora or time.time()
    return [{"id": t["id"], "total": t["total"], "hasta": int(t.get("hasta", 0) * 1000), "resto": int(t.get("resto", 0) * 1000)}
            for t in d["temporizadores"] if t.get("resto") or t.get("hasta", 0) > ahora]


def avisar_isla(d=None):
    d = d or cargar()
    with contextlib.suppress(OSError, subprocess.TimeoutExpired):
        subprocess.run(["busctl", "--user", "--timeout=3", "call", "org.kde.krunner", "/org/islaui",
                        "org.islaui.Spotlight", "Assistant", "s", "@reloj:" + json.dumps(para_isla(d))],
                       capture_output=True, timeout=6)


def aplicar(d):
    programar(d)
    avisar_isla(d)


# ---------- órdenes ----------
def orden(que, ident, ahora=None):
    ahora = ahora or time.time()
    with cambiar() as d:
        t = buscar(d["temporizadores"], ident)
        if t is None:
            pass
        elif que == "pausar" and not t.get("resto"):
            t["resto"] = max(1, t["hasta"] - ahora)
        elif que == "seguir" and t.get("resto"):
            t["hasta"], t["resto"] = ahora + t["resto"], 0
        elif que == "quitar":
            d["temporizadores"].remove(t)
    aplicar(d)


def tocar_sonido(parar, segundos):
    base = "/usr/share/sounds/freedesktop/stereo/"
    ruta = next((base + n for n in ("alarm-clock-elapsed.oga", "complete.oga") if os.path.exists(base + n)), "")
    reproductor = shutil.which("pw-play") or shutil.which("paplay")
    fin = time.monotonic() + segundos
    while ruta and reproductor and not parar.is_set() and time.monotonic() < fin:
        p = subprocess.Popen([reproductor, ruta], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        while p.poll() is None:
            if parar.wait(0.1) or time.monotonic() >= fin:
                p.terminate()
        parar.wait(0.6)


def preguntar(titulo, texto, posponer):
    """Muestra el aviso y espera. Devuelve «posponer» o «detener»."""
    args = ["notify-send", "-a", "Reloj", "-i", "islaui-reloj", "-u", "critical", "--wait", "-A", "detener=Detener"]
    if posponer:
        args += ["-A", "posponer=Posponer 9 min"]
    try:
        r = subprocess.run(args + [titulo, texto], capture_output=True, text=True, timeout=SONANDO_MAX)
        if r.returncode == 0:
            return r.stdout.strip() or "detener"
    except (OSError, subprocess.TimeoutExpired):
        return "detener"
    # notify-send antiguo, sin botones: aviso simple y el sonido corto
    with contextlib.suppress(OSError):
        subprocess.run(["notify-send", "-a", "Reloj", "-i", "islaui-reloj", "-u", "critical", titulo, texto])
    time.sleep(8)
    return "detener"


def sonar(ident, ahora=None):
    ahora = ahora or time.time()
    with cambiar() as d:
        a = buscar(d["alarmas"], ident)
        t = buscar(d["temporizadores"], ident)
        if a:
            a["pospuesta"] = 0
            if not a.get("dias"):
                a["activa"] = False
    if a:
        titulo, texto = a.get("etiqueta") or "Alarma", a["hora"]
    elif t and not t.get("resto"):
        titulo, texto = t.get("etiqueta") or "Temporizador", "¡Tiempo!"
    else:
        return
    parar = threading.Event()
    hilo = threading.Thread(target=tocar_sonido, args=(parar, SONIDO["alarma" if a else "temporizador"]), daemon=True)
    hilo.start()
    respuesta = preguntar(titulo, texto, bool(a))
    parar.set()
    hilo.join(3)
    with cambiar() as d:
        a2 = buscar(d["alarmas"], ident)
        if a2 and respuesta == "posponer":
            a2["pospuesta"] = time.time() + POSPONER
        t2 = buscar(d["temporizadores"], ident)
        if t2:
            d["temporizadores"].remove(t2)
    aplicar(d)


def quitar():
    """Al desinstalar: fuera las unidades; tus alarmas y ciudades se quedan guardadas."""
    programar(vacio())


def main(args):
    if args[:1] == ["sonar"] and len(args) == 2:
        sonar(args[1])
    elif args[:1] == ["orden"] and len(args) == 3:
        orden(args[1], args[2])
    elif args == ["programar"]:
        programar()
    elif args == ["isla"]:
        if para_isla(cargar()):
            avisar_isla()
    elif args == ["quitar"]:
        quitar()
    else:
        print(__doc__)
        return 2
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
