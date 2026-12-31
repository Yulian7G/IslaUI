#!/usr/bin/env python3
"""Detector ligero y sin sondeo activo de audífonos / headsets para la Isla Dinámica.

Modos:
  audifonos.py wait                          # bloquea (0 % CPU) hasta nueva conexión o 25 s
  audifonos.py snapshot                      # imprime JSON con los dispositivos conectados ahora
  audifonos.py probar [airpods|headset|usb]  # dispara una prueba inmediata en la Isla Dinámica
"""
from __future__ import annotations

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
TEST_QUEUE_FILE = os.path.join(RUNTIME_DIR, "islaui-audifonos-test.jsonl")

AUDIO_BT_UUID_PREFIXES = (
    "0000110b-",  # Audio Sink (A2DP)
    "0000110d-",  # Advanced Audio Distribution
    "0000111e-",  # Handsfree
    "00001108-",  # Headset
    "0000184e-",  # LE Audio Stream Control
    "00001853-",  # Common Audio Service (LE Audio)
)

NON_AUDIO_BT_ICONS = {
    "input-gaming",
    "input-keyboard",
    "input-mouse",
    "input-tablet",
    "phone",
    "computer",
    "printer",
    "camera-photo",
    "camera-video",
    "video-display",
    "network-wireless",
}

SPEAKER_EXCLUDE_RE = re.compile(
    r"\b(z407|speaker|speakers|bocina|bocinas|altavoz|altavoces|parlante|parlantes|"
    r"soundbar|barra\s+de\s+sonido|homepod|echo\s+dot|nest\s+audio|boombox|megaboom|"
    r"wonderboom|charge\s+\d|flip\s+\d|xtreme\s+\d|hdmi|displayport|monitor|tv)\b",
    re.IGNORECASE,
)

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


def classify_model_kind(name: str, icon: str = "") -> str:
    """Devuelve 'earbuds' (modelo 3D AirPods Pro) o 'headset' (modelo 3D AirPods Max)."""
    if EARBUDS_RE.search(name or ""):
        return "earbuds"
    return "headset"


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
        name = str(dev.get("Alias") or dev.get("Name") or "Audífonos Bluetooth").strip()
        addr = str(dev.get("Address") or obj_path).strip()
        uuids = [str(u).lower() for u in (dev.get("UUIDs") or [])]

        if icon in NON_AUDIO_BT_ICONS:
            continue
        has_audio_uuid = any(u.startswith(AUDIO_BT_UUID_PREFIXES) for u in uuids)
        is_headphone_icon = icon in ("audio-headphones", "audio-headset")
        if not (is_headphone_icon or has_audio_uuid):
            continue
        if SPEAKER_EXCLUDE_RE.search(name) and not EARBUDS_RE.search(name):
            continue

        battery = -1
        if "org.bluez.Battery1" in ifaces:
            bat_iface = _unwrap_busctl_variant(ifaces.get("org.bluez.Battery1", {}))
            if isinstance(bat_iface, dict) and isinstance(bat_iface.get("Percentage"), (int, float)):
                battery = max(0, min(100, int(round(bat_iface["Percentage"]))))

        dev_id = f"bt:{addr}"
        found[dev_id] = {
            "id": dev_id,
            "kind": classify_model_kind(name, icon),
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
                    "kind": classify_model_kind(label, icon),
                    "name": label,
                    "battery": -1,
                    "via": "Audio",
                }
                break
        if hp_port_plugged:
            continue

        # 2) Headset / DAC de audífonos por USB recién conectado
        if bus == "usb" or ".usb-" in sname.lower():
            if WEBCAM_MIC_EXCLUDE_RE.search(desc) or SPEAKER_EXCLUDE_RE.search(desc):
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
                    "kind": classify_model_kind(desc, icon),
                    "name": desc,
                    "battery": -1,
                    "via": "USB",
                }
    return found


def scan_kdeconnect_phones() -> dict[str, dict[str, Any]]:
    """Detecta celulares/tablets y laptops/PCs conectados en IslaDrop (KDE Connect) vía D-Bus de sesión."""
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
    devs.update(scan_bluez_headphones())
    devs.update(scan_kdeconnect_phones())
    return devs


def load_saved_devices() -> dict[str, dict[str, Any]] | None:
    try:
        with open(STATE_FILE, encoding="utf-8") as f:
            data = json.load(f)
        if not isinstance(data, dict):
            return None
        devs = data.get("devices")
        if isinstance(devs, dict):
            return {str(k): v for k, v in devs.items() if isinstance(v, dict)}
        ids = data.get("ids")
        if isinstance(ids, list):
            return {
                str(k): {
                    "id": str(k),
                    "kind": "headset",
                    "name": "Audífonos",
                    "battery": -1,
                    "via": "USB" if str(k).startswith("usb:") else ("Audio" if str(k).startswith("jack:") else "Bluetooth"),
                }
                for k in ids
            }
    except (OSError, ValueError):
        pass
    return None


def save_devices(devs: dict[str, dict[str, Any]]) -> None:
    try:
        os.makedirs(RUNTIME_DIR, exist_ok=True)
        tmp = STATE_FILE + ".tmp"
        with open(tmp, "w", encoding="utf-8") as f:
            json.dump({"devices": devs, "ids": sorted(devs.keys()), "ts": time.time()}, f)
        os.replace(tmp, STATE_FILE)
    except OSError:
        pass


def pop_test_event() -> dict[str, Any] | None:
    if not os.path.exists(TEST_QUEUE_FILE):
        return None
    try:
        with open(TEST_QUEUE_FILE, encoding="utf-8") as f:
            lines = [ln.strip() for ln in f if ln.strip()]
        if not lines:
            os.remove(TEST_QUEUE_FILE)
            return None
        first = json.loads(lines[0])
        rest = lines[1:]
        if rest:
            with open(TEST_QUEUE_FILE, "w", encoding="utf-8") as f:
                f.write("\n".join(rest) + "\n")
        else:
            os.remove(TEST_QUEUE_FILE)
        if isinstance(first, dict):
            return first
    except (OSError, ValueError):
        try:
            os.remove(TEST_QUEUE_FILE)
        except OSError:
            pass
    return None


def detect_new_connection() -> dict[str, Any] | None:
    test_ev = pop_test_event()
    if test_ev is not None:
        return test_ev

    prev = load_saved_devices()
    now = current_devices()
    if prev is None:
        # Primera ejecución en la sesión: registrar lo ya conectado sin disparar falso aviso al arrancar
        save_devices(now)
        return None

    added = [dev_id for dev_id in now if dev_id not in prev]
    if added:
        picked = dict(now[added[0]])
        # En Bluetooth la interfaz Battery1 a veces tarda ~350 ms tras Connected=true
        if picked["id"].startswith("bt:") and picked.get("battery", -1) < 0:
            time.sleep(0.42)
            refreshed = scan_bluez_headphones().get(picked["id"])
            if refreshed and refreshed.get("battery", -1) >= 0:
                picked["battery"] = refreshed["battery"]
            else:
                fb = _upower_bt_battery_fallback(picked.get("name", ""))
                if fb >= 0:
                    picked["battery"] = fb
            now = current_devices()

        save_devices(now)
        picked["event"] = "connected"
        return picked

    removed = [dev_id for dev_id in prev if dev_id not in now]
    if removed:
        gone = dict(prev[removed[0]])
        save_devices(now)
        gone["battery"] = -1
        gone["event"] = "disconnected"
        return gone

    if set(now.keys()) != set(prev.keys()):
        save_devices(now)
    return None


def wait_for_event(timeout_s: float = 8.0) -> None:
    ev = detect_new_connection()
    if ev is not None:
        print(json.dumps(ev, ensure_ascii=False), flush=True)
        return

    procs: list[subprocess.Popen[str]] = []
    env = dict(os.environ, LC_ALL="C.UTF-8", LANGUAGE="C")
    stdbuf_bin = shutil.which("stdbuf")

    def cleanup(*_args: Any) -> None:
        for p in procs:
            try:
                p.terminate()
            except OSError:
                pass
        for p in procs:
            try:
                p.wait(timeout=0.3)
            except Exception:
                try:
                    p.kill()
                except OSError:
                    pass

    signal.signal(signal.SIGTERM, lambda *_a: (cleanup(), sys.exit(0)))
    signal.signal(signal.SIGINT, lambda *_a: (cleanup(), sys.exit(0)))

    try:
        cmds = [
            ["pactl", "subscribe"],
            ["dbus-monitor", "--system", "--profile", "type='signal',sender='org.bluez'"],
            ["dbus-monitor", "--session", "--profile", "type='signal',path_namespace='/modules/kdeconnect'"],
        ]
        for raw_cmd in cmds:
            cmd = [stdbuf_bin, "-oL"] + raw_cmd if stdbuf_bin else raw_cmd
            try:
                p = subprocess.Popen(
                    cmd,
                    env=env,
                    stdout=subprocess.PIPE,
                    stderr=subprocess.DEVNULL,
                    text=True,
                    bufsize=1,
                )
                procs.append(p)
            except OSError:
                pass

        deadline = time.monotonic() + timeout_s
        delayed_recheck_at: float | None = None
        while True:
            ev = pop_test_event()
            if ev is not None:
                print(json.dumps(ev, ensure_ascii=False), flush=True)
                return

            now_m = time.monotonic()
            rem = deadline - now_m
            if rem <= 0:
                ev = detect_new_connection()
                if ev is not None:
                    print(json.dumps(ev, ensure_ascii=False), flush=True)
                return

            wait_s = min(0.8, rem)
            if delayed_recheck_at is not None:
                wait_s = min(wait_s, max(0.02, delayed_recheck_at - now_m))

            fds = [p.stdout for p in procs if p.stdout is not None and p.poll() is None]
            if not fds:
                time.sleep(min(0.8, rem))
                ev = detect_new_connection()
                if ev is not None:
                    print(json.dumps(ev, ensure_ascii=False), flush=True)
                    return
                continue

            ready, _, _ = select.select(fds, [], [], wait_s)
            relevant = False
            if ready:
                for rfd in ready:
                    line = rfd.readline()
                    if not line:
                        continue
                    low = line.lower()
                    if low.startswith("#"):
                        continue
                    if any(
                        k in low
                        for k in (
                            "sink",
                            "card",
                            "propertieschanged",
                            "interfacesadded",
                            "interfacesremoved",
                            "linkschanged",
                            "devicevisibilitychanged",
                            "pairstatechanged",
                            "deviceadded",
                            "deviceremoved",
                        )
                    ):
                        relevant = True
                if relevant:
                    time.sleep(0.14)
                    ev = detect_new_connection()
                    if ev is not None:
                        print(json.dumps(ev, ensure_ascii=False), flush=True)
                        return
                    delayed_recheck_at = time.monotonic() + 0.85
            elif delayed_recheck_at is not None and time.monotonic() >= delayed_recheck_at:
                delayed_recheck_at = None
                ev = detect_new_connection()
                if ev is not None:
                    print(json.dumps(ev, ensure_ascii=False), flush=True)
                    return
    finally:
        cleanup()


def trigger_preview(preset: str, custom_name: str = "", custom_bat: str = "", custom_ev: str = "") -> None:
    raw = (preset or "airpods").strip().lower()
    ev = "connected"
    if raw in ("desconectar", "disconnect", "off", "out"):
        ev = "disconnected"
        raw = (custom_name or "airpods").strip().lower()
        custom_name = ""
    elif raw.endswith("-off") or raw.endswith("-out") or raw.endswith("_off"):
        ev = "disconnected"
        raw = raw.rsplit("-", 1)[0].rsplit("_", 1)[0]
    elif custom_ev.strip().lower() in ("disconnected", "desconectar", "off", "out"):
        ev = "disconnected"

    if raw in ("headset", "max", "diadema", "headphones"):
        kind = "headset"
        name = custom_name or "AirPods Max"
        bat = -1 if ev == "disconnected" else (int(custom_bat) if custom_bat.lstrip("-").isdigit() else 94)
        via = "Bluetooth"
    elif raw in ("phone", "iphone", "celular", "movil", "móvil", "isladrop", "telefono", "teléfono"):
        kind = "phone"
        name = custom_name or "iPhone 17"
        bat = -1 if ev == "disconnected" else (int(custom_bat) if custom_bat.lstrip("-").isdigit() else 84)
        via = "IslaDrop"
    elif raw in ("laptop", "macbook", "portatil", "portátil", "pc", "thinkpad", "notebook", "computadora"):
        kind = "laptop"
        name = custom_name or "Laptop"
        bat = -1 if ev == "disconnected" else (int(custom_bat) if custom_bat.lstrip("-").isdigit() else 78)
        via = "IslaDrop"
    elif raw in ("usb", "cable", "jack", "wired"):
        kind = "headset"
        name = custom_name or "Audífonos Studio"
        bat = -1 if ev == "disconnected" else (int(custom_bat) if custom_bat.lstrip("-").isdigit() else -1)
        via = "USB" if raw == "usb" else "Audio"
    else:
        kind = "earbuds"
        name = custom_name or "AirPods Pro"
        bat = -1 if ev == "disconnected" else (int(custom_bat) if custom_bat.lstrip("-").isdigit() else 88)
        via = "Bluetooth"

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
    if r.returncode != 0:
        os.makedirs(RUNTIME_DIR, exist_ok=True)
        payload = {"event": ev, "kind": kind, "name": name, "battery": bat, "via": via}
        with open(TEST_QUEUE_FILE, "a", encoding="utf-8") as f:
            f.write(json.dumps(payload, ensure_ascii=False) + "\n")
    print(json.dumps({"ok": True, "event": ev, "kind": kind, "name": name, "battery": bat, "via": via}, ensure_ascii=False))


def main() -> None:
    cmd = sys.argv[1] if len(sys.argv) > 1 else "snapshot"
    if cmd == "wait":
        wait_for_event(8.0)
    elif cmd == "probar":
        preset = sys.argv[2] if len(sys.argv) > 2 else "airpods"
        cname = sys.argv[3] if len(sys.argv) > 3 else ""
        cbat = sys.argv[4] if len(sys.argv) > 4 else ""
        cev = sys.argv[5] if len(sys.argv) > 5 else ""
        trigger_preview(preset, cname, cbat, cev)
    else:
        print(json.dumps(current_devices(), indent=2, ensure_ascii=False))


if __name__ == "__main__":
    main()
