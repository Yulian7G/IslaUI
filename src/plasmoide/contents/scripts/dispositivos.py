#!/usr/bin/env python3
# Lo que hay conectado, para el centro de control: teléfonos (KDE Connect) y aparatos Bluetooth, con su batería.
import json, re, shutil, subprocess


def salida(*orden):
    try:
        return subprocess.run(orden, capture_output=True, text=True, timeout=3).stdout
    except Exception:
        return ""


def propiedad(ident, nombre):
    r = salida("busctl", "--user", "get-property", "org.kde.kdeconnect",
               f"/modules/kdeconnect/devices/{ident}/battery", "org.kde.kdeconnect.device.battery", nombre).split()
    return r[1] if len(r) == 2 else ""


lista = []
if shutil.which("kdeconnect-cli"):
    for linea in salida("kdeconnect-cli", "-a", "--id-name-only").splitlines():
        ident, _, nombre = linea.strip().partition(" ")
        if not re.fullmatch(r"[A-Za-z0-9_-]+", ident) or not nombre:
            continue
        carga = propiedad(ident, "charge")
        lista.append({"clase": "phone", "nombre": nombre, "id": ident, "telefono": True,
                      "bateria": int(carga) if carga.isdigit() else -1, "cargando": propiedad(ident, "isCharging") == "true"})

clases = {"audio-headset": "headset", "audio-headphones": "headset", "audio-card": "speaker", "input-mouse": "mouse",
          "input-keyboard": "keyboard", "input-gaming": "gamepad", "phone": "phone", "computer": "laptop"}
for linea in salida("bluetoothctl", "devices", "Connected").splitlines():
    partes = linea.split(" ", 2)
    if len(partes) < 3 or partes[0] != "Device" or not re.fullmatch(r"[0-9A-Fa-f:]{17}", partes[1]):
        continue
    nombre = partes[2]
    if any(d["nombre"] == nombre for d in lista):
        continue
    info = salida("bluetoothctl", "info", partes[1])
    icono = re.search(r"Icon: (\S+)", info)
    carga = re.search(r"Battery Percentage:.*\((\d+)\)", info)
    lista.append({"clase": clases.get(icono.group(1) if icono else "", "speaker"), "nombre": nombre, "id": partes[1],
                  "telefono": False, "bateria": int(carga.group(1)) if carga else -1, "cargando": False})

print(json.dumps(lista))
