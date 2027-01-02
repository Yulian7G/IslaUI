#!/usr/bin/env python3
"""Avisa a la Isla cuando se conecta o desconecta un dispositivo (audífonos, bocina, control, mouse, teclado, celular o laptop).

Por eventos: cuando BlueZ, PipeWire o KDE Connect avisan de un cambio revisa enseguida y un par de veces más,
porque el aviso suele llegar antes de que el cambio termine. Además, un repaso lento por si algún aviso no llega.

Modos:
  audifonos.py wait        # espera el siguiente cambio, lo imprime en JSON y termina
  audifonos.py snapshot    # imprime los dispositivos conectados ahora
  audifonos.py probar [audifonos|diadema|usb|phone|laptop|bocina|bocina-caja|bocina-mini|bocina-torre|
                       control|control2|mouse|teclado][-off] [nombre] [batería]

Idea y primera versión: Cesar Morales.
"""
from __future__ import annotations

import ctypes
import fcntl
import json
import os
import re
import select
import shutil
import signal
import subprocess
import sys
import time
from typing import Any

RUNTIME_DIR = os.environ.get("XDG_RUNTIME_DIR") or f"/tmp/islaui-{os.getuid()}"
STATE_FILE = os.path.join(RUNTIME_DIR, "islaui-audifonos-state.json")
LOCK_FILE = os.path.join(RUNTIME_DIR, "islaui-audifonos.lock")
AJUSTES = os.path.join(os.environ.get("XDG_CONFIG_HOME") or os.path.expanduser("~/.config"), "islaui", "ajustes.json")
GRACIA = 8           # un celular o laptop por Wi-Fi que se va y vuelve antes de esto no avisa
REPASO = 45          # repaso de seguridad por si un aviso no llega
TRAS_AVISO = (0.3, 2.0, 7.0)   # cuándo se revisa después de un aviso
DIARIO = os.path.join(RUNTIME_DIR, "islaui-dispositivos.log")

AUDIO_BT_UUID_PREFIXES = (
    "0000110b-",  # Audio Sink (A2DP)
    "0000110d-",  # Advanced Audio Distribution
    "0000111e-",  # Handsfree
    "00001108-",  # Headset
    "0000184e-",  # LE Audio Stream Control
    "00001853-",  # Common Audio Service (LE Audio)
)

NON_AUDIO_BT_ICONS = {
    "input-tablet",
    "phone",
    "computer",
    "printer",
    "camera-photo",
    "camera-video",
    "video-display",
    "network-wireless",
}

# pantallas que suenan: no se anuncian
PANTALLA_RE = re.compile(r"\b(hdmi|displayport|monitor|tv)\b", re.IGNORECASE)

# bocinas, por su forma: la primera que case manda
BOCINAS = (
    ("speakertower", re.compile(r"party\s?box|boombox|hyperboom|soundcore\s*rave|srs-xv|\bkaraoke\b|\btorre\b|\btower\b", re.IGNORECASE)),
    ("speakermini", re.compile(r"\bjbl\s*(go|clip)\b|\b(go|clip)\s?\d\b|soundcore\s*mini|wonderboom|echo\s+dot|srs-xb1\d", re.IGNORECASE)),
    ("speaker", re.compile(r"\b(flip|charge|xtreme|pulse)\s?\d*\b|\b(ue\s*)?(mega)?boom\s?\d?\b|soundcore\s*(flare|boom)", re.IGNORECASE)),
    ("speakerbox", re.compile(r"\b(speakers?|bocinas?|altavo(z|ces)|parlantes?|soundbar|barra\s+de\s+sonido|homepod|echo|nest\s+audio|z407)\b|"
                              r"soundcore\s*(motion|select|glow|trance|icon|[23]\b)|\bsrs-", re.IGNORECASE)),
)

MANDO_RE = re.compile(r"xbox|dualsense|dualshock|playstation|wireless controller|8bitdo|pro controller|gamepad|joy-?con|stadia|gamesir", re.IGNORECASE)
# los de palancas parejas
MANDO_PAREJO_RE = re.compile(r"dualsense|dualshock|playstation|\bps[345]\b|^wireless controller$", re.IGNORECASE)


def clase_mando(name: str) -> str:
    if "xbox" not in name.lower() and MANDO_PAREJO_RE.search(name.strip()):
        return "gamepad2"
    return "gamepad"


def clase_bocina(name: str) -> str:
    for kind, patron in BOCINAS:
        if patron.search(name or ""):
            return kind
    return ""


EARBUDS_RE = re.compile(
    r"(\bairpods?\d*(?!\s*max)\b|\bbuds?\d*\b|\bearbuds?\d*\b|\bearpods?\d*\b|\bpods?\d*\b|\btws\b|"
    r"\bwf-\d+|\blinkbuds\w*\b|\bfreebuds\w*\b|\bgalaxy\s*buds\w*\b|\bredmi\s*buds\w*\b|"
    r"\bpixel\s*buds\w*\b|\bnothing\s*ear\w*\b|\bjabra\s*elite\b|\bbeats\s*fit\b|"
    r"\bpowerbeats\w*\b|\bstudio\s*buds\w*\b|\bin-?ear\b|\bintraural)",
    re.IGNORECASE,
)

USB_HEADSET_INCLUDE_RE = re.compile(
    r"(headset|headphone|auricular|aud[ií]fono|earphone|earbud|airpod|buds|pods|"
    r"hyperx|razer|arctis|steelseries|corsair|astro\s*a\d|logitech\s*g|cloud\s*(ii|iii|alpha|stinger)|"
    r"blackshark|kraken|barracuda|epos|sennheiser|jabra|plantronics|poly\b|sony|bose)",
    re.IGNORECASE,
)

WEBCAM_MIC_EXCLUDE_RE = re.compile(
    r"(webcam|camera|c920|c922|c270|brio|yeti\s*nano|quadcast|solocast|seiren|elgato\s*wave)",
    re.IGNORECASE,
)


# nombres que delatan una diadema; BlueZ dice «audio-headset» tanto para diadema como para botón
DIADEMA_RE = re.compile(
    r"(headset|headphone|diadema|over.?ear|on.?ear|\blife\s?q\d|\bspace\s?(one|q45)\b|\bmax\b|\bwh-|\bhd\s?\d{3}|\bqc\s?\d|quietcomfort|\btune\s?[5-7]\d0|"
    r"\blive\s?[4-7]\d0|\bsolo\s?\d|\bstudio\s?(3|pro)\b|hyperx|arctis|kraken|blackshark|barracuda|corsair|cloud\s?(ii|iii|alpha|stinger))",
    re.IGNORECASE,
)


def classify_model_kind(name: str, bluetooth: bool = False) -> str:
    """'earbuds' o 'headset'. Por Bluetooth lo normal son los de botón, salvo que el nombre diga diadema;
    por cable o USB es al revés."""
    if EARBUDS_RE.search(name or ""):
        return "earbuds"
    if DIADEMA_RE.search(name or ""):
        return "headset"
    return "earbuds" if bluetooth else "headset"


def clase_bluetooth(name: str, icon: str, clase: int, uuids: list[str]) -> str:
    """Qué dibujo le toca a un aparato Bluetooth conectado; vacío si no se anuncia."""
    if icon in NON_AUDIO_BT_ICONS:
        return ""
    if icon == "input-gaming" or (MANDO_RE.search(name) and not icon.startswith("audio")):
        return clase_mando(name)
    if icon in ("input-mouse", "input-keyboard"):
        return "mouse" if icon == "input-mouse" else "keyboard"
    audio = icon in ("audio-headphones", "audio-headset", "audio-card") or any(u.startswith(AUDIO_BT_UUID_PREFIXES) for u in uuids)
    if not audio or PANTALLA_RE.search(name):
        return ""
    if EARBUDS_RE.search(name):
        return "earbuds"
    bocina = clase_bocina(name)
    if bocina:
        return bocina
    # sin pista en el nombre: lo que el propio aparato dice ser (clase 0x04, tipo 5 = altavoz)
    altavoz = icon == "audio-card" or ((clase >> 8) & 0x1F == 4 and (clase >> 2) & 0x3F == 5)
    if altavoz and not DIADEMA_RE.search(name):
        return "speakerbox"
    return classify_model_kind(name, bluetooth=True)


def _run_capture(cmd: list[str], timeout: float = 2.5) -> str:
    env = dict(os.environ, LC_ALL="C.UTF-8", LANGUAGE="C")
    try:
        r = subprocess.run(cmd, env=env, capture_output=True, text=True, timeout=timeout)
        return r.stdout if r.returncode == 0 else ""
    except (OSError, subprocess.TimeoutExpired):
        return ""


def _unwrap_busctl_variant(val: Any) -> Any:
    """Desenvuelve variantes {type, data} del formato --json=short de busctl."""
    if isinstance(val, dict) and "type" in val and "data" in val and len(val) == 2:
        return _unwrap_busctl_variant(val["data"])
    if isinstance(val, list):
        return [_unwrap_busctl_variant(x) for x in val]
    if isinstance(val, dict):
        return {k: _unwrap_busctl_variant(v) for k, v in val.items()}
    return val


def scan_bluez_headphones() -> dict[str, dict[str, Any]]:
    """Lee dispositivos de audio Bluetooth conectados y su batería directamente de org.bluez."""
    out = _run_capture(
        [
            "busctl",
            "--system",
            "--json=short",
            "call",
            "org.bluez",
            "/",
            "org.freedesktop.DBus.ObjectManager",
            "GetManagedObjects",
        ],
        timeout=2.5,
    )
    if not out.strip():
        return {}
    try:
        payload = json.loads(out)
        objects = payload.get("data", [{}])[0]
    except (ValueError, IndexError, KeyError, TypeError):
        return {}

    found: dict[str, dict[str, Any]] = {}
    if not isinstance(objects, dict):
        return found

    for obj_path, ifaces in objects.items():
        if not isinstance(ifaces, dict) or "org.bluez.Device1" not in ifaces:
            continue
        dev = _unwrap_busctl_variant(ifaces.get("org.bluez.Device1", {}))
        if not isinstance(dev, dict) or not dev.get("Connected"):
            continue

        icon = str(dev.get("Icon") or "").strip().lower()
        name = str(dev.get("Alias") or dev.get("Name") or "Dispositivo Bluetooth").strip()
        addr = str(dev.get("Address") or obj_path).strip()
        uuids = [str(u).lower() for u in (dev.get("UUIDs") or [])]

        kind = clase_bluetooth(name, icon, int(dev.get("Class") or 0), uuids)
        if not kind:
            continue

        battery = -1
        if "org.bluez.Battery1" in ifaces:
            bat_iface = _unwrap_busctl_variant(ifaces.get("org.bluez.Battery1", {}))
            if isinstance(bat_iface, dict) and isinstance(bat_iface.get("Percentage"), (int, float)):
                battery = max(0, min(100, int(round(bat_iface["Percentage"]))))

        dev_id = f"bt:{addr}"
        found[dev_id] = {
            "id": dev_id,
            "kind": kind,
            "name": name,
            "battery": battery,
            "via": "Bluetooth",
        }
    return found


def _upower_bt_battery_fallback(name: str) -> int:
    """Respaldo por si la batería se reporta en UPower y no en org.bluez.Battery1."""
    raw = _run_capture(["upower", "-d"], timeout=2.0)
    if not raw or not name:
        return -1
    needle = name.lower()
    for block in raw.split("\n\n"):
        if needle in block.lower():
            m = re.search(r"percentage:\s*(\d+)%", block, re.IGNORECASE)
            if m:
                return max(0, min(100, int(m.group(1))))
    return -1


def scan_wired_and_usb_headphones() -> dict[str, dict[str, Any]]:
    """Detecta audífonos por jack 3.5 mm (puerto headphones disponible/activo) y headsets USB."""
    raw_sinks = _run_capture(["pactl", "-f", "json", "list", "sinks"], timeout=2.5)
    if not raw_sinks.strip():
        return {}
    try:
        sinks = json.loads(raw_sinks)
    except ValueError:
        return {}

    found: dict[str, dict[str, Any]] = {}
    if not isinstance(sinks, list):
        return found

    for s in sinks:
        if not isinstance(s, dict):
            continue
        sname = str(s.get("name") or "")
        if "bluez" in sname.lower():
            continue  # Bluetooth ya se gestiona con mayor precisión y batería por BlueZ
        props = s.get("properties") or {}
        desc = str(
            props.get("device.product.name")
            or props.get("node.nick")
            or s.get("description")
            or "Audífonos"
        ).strip()
        bus = str(props.get("device.bus") or "").lower()
        ff = str(props.get("device.form_factor") or "").lower()
        icon = str(props.get("device.icon_name") or "").lower()
        active_port = str(s.get("active_port") or "").lower()
        ports = s.get("ports") or []

        # 1) Conector jack analógico de audífonos enchufado
        hp_port_plugged = False
        for p in ports:
            if not isinstance(p, dict):
                continue
            pname = str(p.get("name") or "").lower()
            pavail = str(p.get("availability") or "").lower()
            if ("headphone" in pname or "headset" in pname) and (
                pavail == "available" or (pname == active_port and pavail != "not available")
            ):
                hp_port_plugged = True
                dev_id = f"jack:{sname}:{pname}"
                label = desc if USB_HEADSET_INCLUDE_RE.search(desc) else "Audífonos"
                found[dev_id] = {
                    "id": dev_id,
                    "kind": classify_model_kind(label),
                    "name": label,
                    "battery": -1,
                    "via": "Audio",
                }
                break
        if hp_port_plugged:
            continue

        # 2) Headset / DAC de audífonos por USB recién conectado
        if bus == "usb" or ".usb-" in sname.lower():
            if (WEBCAM_MIC_EXCLUDE_RE.search(desc) or MANDO_RE.search(desc) or PANTALLA_RE.search(desc)
                    or clase_bocina(desc)):
                continue
            is_usb_hp = (
                ff in ("headset", "headphone", "hands-free")
                or "headset" in icon
                or "headphone" in icon
                or bool(USB_HEADSET_INCLUDE_RE.search(desc))
            )
            if is_usb_hp:
                dev_id = f"usb:{sname}"
                found[dev_id] = {
                    "id": dev_id,
                    "kind": classify_model_kind(desc),
                    "name": desc,
                    "battery": -1,
                    "via": "USB",
                }
    return found


def scan_usb_gamepads() -> dict[str, dict[str, Any]]:
    """Controles por cable o con adaptador USB. Los virtuales (Steam) y los sensores no cuentan."""
    try:
        with open(os.environ.get("ISLAUI_INPUT") or "/proc/bus/input/devices", encoding="utf-8", errors="replace") as f:
            bloques = f.read().split("\n\n")
    except OSError:
        return {}
    found: dict[str, dict[str, Any]] = {}
    for b in bloques:
        ident = re.search(r"^I: Bus=0003 Vendor=(\w{4}) Product=(\w{4})", b, re.M)
        name = re.search(r'^N: Name="(.*)"', b, re.M)
        teclas = re.search(r"^B: KEY=(.+)$", b, re.M)
        if not (ident and name and teclas and re.search(r"^H: Handlers=.*\bjs\d", b, re.M)):
            continue
        if re.search(r"^S: Sysfs=/devices/virtual/", b, re.M):
            continue
        # tiene que tener botones de mando o de palanca (algunos teclados también salen como «js»)
        ancho = 16 if sys.maxsize > 2 ** 32 else 8
        bits = int("".join(w.zfill(ancho) for w in teclas.group(1).split()), 16)
        if not ((bits >> 0x130) & 1 or (bits >> 0x120) & 1):
            continue
        visto = name.group(1).replace("Sony Interactive Entertainment ", "").strip() or "Control"
        if re.search(r"motion|sensor|touchpad|mouse|keyboard", visto, re.IGNORECASE):
            continue
        phys = re.search(r"^P: Phys=([^/\n]*)", b, re.M)
        vendor = ident.group(1).lower()
        dev_id = "pad:%s:%s:%s" % (vendor, ident.group(2), phys.group(1) if phys else "")
        kind = "gamepad2" if vendor == "054c" else ("gamepad" if vendor == "045e" else clase_mando(visto))
        found[dev_id] = {"id": dev_id, "kind": kind, "name": visto, "battery": -1, "via": "USB"}
    return found


def scan_kdeconnect_phones() -> dict[str, dict[str, Any]]:
    """Detecta celulares/tablets y laptops/PCs conectados en IslaDrop (KDE Connect) vía D-Bus de sesión."""
    activo = _run_capture(["busctl", "--user", "call", "org.freedesktop.DBus", "/org/freedesktop/DBus",
                           "org.freedesktop.DBus", "NameHasOwner", "s", "org.kde.kdeconnect"], timeout=2.0)
    if "true" not in activo:
        return {}
    ids_out = _run_capture(["kdeconnect-cli", "-a", "--id-only"], timeout=2.0)
    if not ids_out.strip():
        return {}

    found: dict[str, dict[str, Any]] = {}
    for raw_id in ids_out.splitlines():
        dev_uid = raw_id.strip()
        if not dev_uid or not re.match(r"^[A-Za-z0-9_-]+$", dev_uid):
            continue
        obj_path = f"/modules/kdeconnect/devices/{dev_uid}"
        props_out = _run_capture(
            [
                "busctl",
                "--user",
                "--json=short",
                "call",
                "org.kde.kdeconnect",
                obj_path,
                "org.freedesktop.DBus.Properties",
                "GetAll",
                "s",
                "org.kde.kdeconnect.device",
            ],
            timeout=2.0,
        )
        if not props_out.strip():
            continue
        try:
            props = _unwrap_busctl_variant(json.loads(props_out).get("data", [{}])[0])
        except (ValueError, IndexError, KeyError, TypeError):
            continue
        if not isinstance(props, dict):
            continue
        if not props.get("isReachable", True) or not props.get("isPaired", True):
            continue
        dtype = str(props.get("type") or "").strip().lower()
        if dtype in ("phone", "smartphone", "tablet"):
            kind = "phone"
        elif dtype in ("laptop", "desktop", "pc", "computer"):
            kind = "laptop"
        else:
            continue
        name = str(props.get("name") or ("Laptop" if kind == "laptop" else "Celular")).strip()

        battery = -1
        bat_out = _run_capture(
            [
                "busctl",
                "--user",
                "--json=short",
                "get-property",
                "org.kde.kdeconnect",
                f"{obj_path}/battery",
                "org.kde.kdeconnect.device.battery",
                "charge",
            ],
            timeout=1.5,
        )
        if bat_out.strip():
            try:
                val = _unwrap_busctl_variant(json.loads(bat_out).get("data"))
                if isinstance(val, (int, float)) and val >= 0:
                    battery = max(0, min(100, int(round(val))))
            except (ValueError, KeyError, TypeError):
                pass

        dev_id = f"kdeconnect:{dev_uid}"
        found[dev_id] = {
            "id": dev_id,
            "kind": kind,
            "name": name,
            "battery": battery,
            "via": "IslaDrop",
        }
    return found


def current_devices() -> dict[str, dict[str, Any]]:
    devs = scan_wired_and_usb_headphones()
    devs.update(scan_usb_gamepads())
    devs.update(scan_bluez_headphones())
    devs.update(scan_kdeconnect_phones())
    return devs


def leer_estado() -> tuple[dict[str, Any] | None, dict[str, Any]]:
    try:
        with open(STATE_FILE, encoding="utf-8") as f:
            data = json.load(f)
        devs, ausentes = data["devices"], data.get("ausentes", {})
        if isinstance(devs, dict) and isinstance(ausentes, dict):
            return devs, ausentes
    except (OSError, ValueError, KeyError, TypeError):
        pass
    return None, {}


def guardar_estado(devs: dict[str, Any], ausentes: dict[str, Any]) -> None:
    try:
        os.makedirs(RUNTIME_DIR, exist_ok=True)
        with open(STATE_FILE + ".tmp", "w", encoding="utf-8") as f:
            json.dump({"devices": devs, "ausentes": ausentes}, f)
        os.replace(STATE_FILE + ".tmp", STATE_FILE)
    except OSError:
        pass


def comparar(prev, ausentes, ahora_hay, reloj):
    """Devuelve (aviso o None, conectados, ausentes). Un aviso cada vez: lo demás queda para la siguiente."""
    if prev is None:          # lo que ya estaba al empezar no se anuncia
        return None, dict(ahora_hay), {}
    prev, ausentes = dict(prev), dict(ausentes)
    for i in list(ausentes):
        if i in ahora_hay:    # volvió antes de tiempo: como si nada
            prev[i] = ahora_hay[i]
            del ausentes[i]
    for i in list(prev):
        if i not in ahora_hay and prev[i].get("via") == "IslaDrop":
            ausentes[i] = [prev.pop(i), reloj]
    for i in ahora_hay:
        if i not in prev:
            prev[i] = ahora_hay[i]
            return dict(ahora_hay[i], event="connected"), prev, ausentes
        prev[i] = ahora_hay[i]
    for i in list(prev):
        if i not in ahora_hay:
            return dict(prev.pop(i), battery=-1, event="disconnected"), prev, ausentes
    for i, (info, desde) in list(ausentes.items()):
        if reloj - desde >= GRACIA:
            del ausentes[i]
            return dict(info, battery=-1, event="disconnected"), prev, ausentes
    return None, prev, ausentes


def revisar() -> dict[str, Any] | None:
    prev, ausentes = leer_estado()
    ev, devs, ausentes = comparar(prev, ausentes, current_devices(), time.time())
    # la batería por Bluetooth a veces llega un momento después de conectar
    if ev and ev["event"] == "connected" and ev["id"].startswith("bt:") and ev.get("battery", -1) < 0:
        time.sleep(0.42)
        otra = scan_bluez_headphones().get(ev["id"], {}).get("battery", -1)
        ev["battery"] = otra if otra >= 0 else _upower_bt_battery_fallback(ev.get("name", ""))
    guardar_estado(devs, ausentes)
    return ev


def anotar(texto: str) -> None:
    """Las últimas cosas que pasaron, para saber qué falló si un aviso no sale."""
    try:
        try:
            with open(DIARIO, encoding="utf-8") as f:
                lineas = f.read().splitlines()[-60:]
        except OSError:
            lineas = []
        with open(DIARIO, "w", encoding="utf-8") as f:
            f.write("\n".join(lineas + [time.strftime("%H:%M:%S ") + texto]) + "\n")
    except OSError:
        pass


def activado() -> bool:
    try:
        with open(AJUSTES, encoding="utf-8") as f:
            return json.load(f).get("avisoDispositivos", True) is not False
    except (OSError, ValueError, AttributeError):
        return True


# qué líneas de cada vigilante significan que algo se conectó o se fue (el volumen no cuenta)
VIGILANTES = (
    (["pactl", "subscribe"], re.compile(rb"'(new|remove|change)' on card #|'(new|remove)' on sink #")),
    (["gdbus", "monitor", "--system", "--dest", "org.bluez"],
     re.compile(rb"'Connected'|Interfaces(Added|Removed).*org\.bluez\.Device1")),
    (["udevadm", "monitor", "--udev", "--subsystem-match=input"], re.compile(rb"(add|remove)\s+\S+/js\d+")),
    (["gdbus", "monitor", "--session", "--dest", "org.kde.kdeconnect"],
     re.compile(rb"reachableChanged|deviceVisibilityChanged|pairStateChanged|deviceAdded|deviceRemoved|deviceListChanged|is owned by")),
)


def _morir_con_el_padre() -> None:
    try:
        ctypes.CDLL(None).prctl(1, signal.SIGTERM)      # PR_SET_PDEATHSIG
    except (OSError, AttributeError):
        pass


def relevo():
    """Uno solo a la vez: si quedó uno de antes (reinicio de Plasma), se le pide que termine."""
    os.makedirs(RUNTIME_DIR, exist_ok=True)
    f = open(LOCK_FILE, "a+")
    for _ in range(30):
        try:
            fcntl.flock(f, fcntl.LOCK_EX | fcntl.LOCK_NB)
            break
        except OSError:
            f.seek(0)
            try:
                os.kill(int(f.read() or 0) or os.getpid(), signal.SIGTERM)
            except (ValueError, OSError):
                pass
            time.sleep(0.1)
    else:
        return None
    f.seek(0)
    f.truncate()
    f.write(str(os.getpid()))
    f.flush()
    return f


def wait_for_event() -> None:
    signal.signal(signal.SIGTERM, lambda *_a: sys.exit(0))
    candado = relevo()
    if candado is None or not activado():
        return
    env = dict(os.environ, LC_ALL="C.UTF-8", LANGUAGE="C")
    stdbuf = shutil.which("stdbuf")
    procs: dict[int, tuple[subprocess.Popen, re.Pattern, bytearray]] = {}

    def mostrar(ev) -> bool:
        if ev is None:
            return False
        print(json.dumps(ev, ensure_ascii=False), flush=True)
        anotar("%s: %s (%s)" % (ev["event"], ev.get("name"), ev.get("via")))
        return True

    try:
        for cmd, patron in VIGILANTES:
            try:
                p = subprocess.Popen([stdbuf, "-oL"] + cmd if stdbuf else cmd, env=env, stdout=subprocess.PIPE,
                                     stderr=subprocess.DEVNULL, preexec_fn=_morir_con_el_padre)
            except OSError:
                anotar("no se pudo abrir: " + cmd[0])
                continue
            procs[p.stdout.fileno()] = (p, patron, bytearray())
        # los vigilantes ya escuchan: lo que cambie desde ahora no se pierde
        if mostrar(revisar()):
            return
        ahora = time.time()
        citas = [ahora + t for t in TRAS_AVISO[1:]]      # algo pudo quedar a medias justo antes de volver a empezar
        repaso = ahora + REPASO
        while procs:
            _prev, ausentes = leer_estado()
            fines = [d + GRACIA for _i, d in ausentes.values()]
            espera = max(0.05, min([repaso] + citas + fines) - time.time())
            listos, _, _ = select.select(list(procs), [], [], espera)
            for fd in listos:
                p, patron, resto = procs[fd]
                trozo = os.read(fd, 4096)
                if not trozo:
                    anotar("se cerró: " + " ".join(p.args[-3:]))
                    return          # la barra vuelve a llamar en un rato
                resto += trozo
                *lineas, cola = bytes(resto).split(b"\n")
                resto[:] = cola
                if any(patron.search(x) for x in lineas):
                    citas = [time.time() + t for t in TRAS_AVISO]
            ahora = time.time()
            if ahora >= repaso:
                if not activado() or not os.path.exists(os.path.abspath(__file__)):
                    return
            elif not any(t <= ahora for t in citas + fines):
                continue
            citas = [t for t in citas if t > ahora]
            repaso = ahora + REPASO
            if mostrar(revisar()):
                return
    finally:
        for p, _patron, _resto in procs.values():
            p.terminate()


def trigger_preview(preset: str, custom_name: str = "", custom_bat: str = "", custom_ev: str = "") -> None:
    raw = (preset or "audifonos").strip().lower()
    ev = "connected"
    if raw in ("desconectar", "disconnect", "off", "out"):
        ev = "disconnected"
        raw = (custom_name or "audifonos").strip().lower()
        custom_name = ""
    elif raw.endswith("-off") or raw.endswith("-out") or raw.endswith("_off"):
        ev = "disconnected"
        raw = raw[:-4]
    elif custom_ev.strip().lower() in ("disconnected", "desconectar", "off", "out"):
        ev = "disconnected"

    nuevos = {
        "bocina": ("speaker", "Bocina"), "bocina-caja": ("speakerbox", "Bocina"), "bocina-mini": ("speakermini", "Bocina mini"),
        "bocina-torre": ("speakertower", "Bocina de fiesta"), "control": ("gamepad", "Control"), "xbox": ("gamepad", "Control Xbox"),
        "control2": ("gamepad2", "Control"), "playstation": ("gamepad2", "DualSense"), "mouse": ("mouse", "Mouse"),
        "teclado": ("keyboard", "Teclado"),
    }
    if raw in nuevos:
        (kind, name), bat, via = nuevos[raw], 80, "Bluetooth"
    elif raw in ("headset", "diadema", "headphones"):
        kind, name, bat, via = "headset", "Diadema", 94, "Bluetooth"
    elif raw in ("phone", "celular", "movil", "móvil", "telefono", "teléfono"):
        kind, name, bat, via = "phone", "Celular", 84, "IslaDrop"
    elif raw in ("laptop", "portatil", "portátil", "pc"):
        kind, name, bat, via = "laptop", "Laptop", 78, "IslaDrop"
    elif raw in ("usb", "cable", "jack"):
        kind, name, bat, via = "headset", "Audífonos", -1, "USB" if raw == "usb" else "Audio"
    else:
        kind, name, bat, via = "earbuds", "Audífonos", 88, "Bluetooth"
    name = custom_name or name
    if custom_bat.isdigit():
        bat = int(custom_bat)
    if ev == "disconnected":
        bat = -1

    order = f"@audifonos:{kind}|{name}|{bat}|{via}|{ev}"
    r = subprocess.run(
        [
            "busctl",
            "--user",
            "call",
            "org.kde.krunner",
            "/org/islaui",
            "org.islaui.Spotlight",
            "Assistant",
            "s",
            order,
        ],
        capture_output=True,
        text=True,
        timeout=2.5,
    )
    print(json.dumps({"ok": r.returncode == 0, "event": ev, "kind": kind, "name": name, "battery": bat, "via": via}, ensure_ascii=False))


def main() -> None:
    cmd = sys.argv[1] if len(sys.argv) > 1 else "snapshot"
    if cmd == "wait":
        wait_for_event()
    elif cmd == "probar":
        preset = sys.argv[2] if len(sys.argv) > 2 else "audifonos"
        cname = sys.argv[3] if len(sys.argv) > 3 else ""
        cbat = sys.argv[4] if len(sys.argv) > 4 else ""
        cev = sys.argv[5] if len(sys.argv) > 5 else ""
        trigger_preview(preset, cname, cbat, cev)
    else:
        print(json.dumps(current_devices(), indent=2, ensure_ascii=False))


if __name__ == "__main__":
    main()
