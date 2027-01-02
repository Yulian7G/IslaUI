#!/usr/bin/env python3
# Salidas de sonido y volumen por app, con PipeWire:  list | salida <id> | volumen <id> <0-1> | silencio <id>
import json, subprocess, sys

def orden(*a):
    return subprocess.run(a, capture_output=True, text=True, timeout=8).stdout

def lista():
    try:
        datos = json.loads(orden("pw-dump"))
    except (ValueError, OSError, subprocess.TimeoutExpired):
        datos = []
    salidas, apps, elegida = [], [], ""
    for o in datos:
        meta = o.get("metadata")
        if meta:
            for m in meta:
                if m.get("key") == "default.audio.sink" and isinstance(m.get("value"), dict):
                    elegida = m["value"].get("name", "")
        info = o.get("info") or {}
        p = info.get("props") or {}
        clase = p.get("media.class")
        if clase not in ("Audio/Sink", "Stream/Output/Audio"):
            continue
        prm = ((info.get("params") or {}).get("Props") or [{}])[0]
        canales = prm.get("channelVolumes") or [prm.get("volume", 1.0)]
        dato = {"id": o["id"], "volumen": round(min(1.0, max(0.0, max(canales)) ** (1 / 3)), 3), "silencio": bool(prm.get("mute"))}
        if clase == "Audio/Sink":
            dato["nombre"] = p.get("node.description") or p.get("node.nick") or p.get("node.name") or "Salida"
            dato["nodo"] = p.get("node.name", "")
            salidas.append(dato)
        else:
            dato["nombre"] = p.get("application.name") or p.get("media.name") or p.get("node.name") or "Aplicación"
            dato["icono"] = p.get("application.icon-name") or p.get("application.process.binary") or ""
            # los sonidos de aviso duran un instante: no son una app que ajustar
            if p.get("media.role") not in ("Notification", "event"):
                apps.append(dato)
    for s in salidas:
        s["actual"] = s.pop("nodo") == elegida
    print(json.dumps({"salidas": salidas, "apps": apps}, ensure_ascii=False))

def main():
    que = sys.argv[1] if len(sys.argv) > 1 else "list"
    ident = sys.argv[2] if len(sys.argv) > 2 else ""
    if que != "list" and not ident.isdigit():
        return
    if que == "salida":
        orden("wpctl", "set-default", ident)
    elif que == "volumen" and len(sys.argv) > 3:
        orden("wpctl", "set-volume", ident, "%.2f" % max(0.0, min(1.0, float(sys.argv[3]))))
    elif que == "silencio":
        orden("wpctl", "set-mute", ident, "toggle")
    lista()

main()
