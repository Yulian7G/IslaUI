#!/usr/bin/env python3
# Clima actual para Dynamic Island (Open-Meteo, sin clave). Ubicación: dynamicislandrc [Weather] lat/lon,
# o aproximada por IP la primera vez. Salida: temp=24 / code=3 / day=1
import os, sys, json, time, subprocess, urllib.request, socket

# Solo IPv4: si la red tiene IPv6 roto, evita esperas largas antes de reintentar
_gai = socket.getaddrinfo
def _gai4(host, *a, **k):
    r = [x for x in _gai(host, *a, **k) if x[0] == socket.AF_INET]
    return r or _gai(host, *a, **k)
socket.getaddrinfo = _gai4

HOME = os.path.expanduser("~")
CACHE = os.path.join(os.environ.get("XDG_CACHE_HOME") or os.path.join(HOME, ".cache"), "dynamic-island")
os.makedirs(CACHE, exist_ok=True)
CONF = os.path.join(os.environ.get("XDG_CONFIG_HOME") or os.path.join(HOME, ".config"), "dynamic-island")
F_MANUAL = os.path.join(CONF, "ubicacion.json")   # lugar elegido por el usuario (persistente)
F_LOC = os.path.join(CACHE, "location.json")
F_WX = os.path.join(CACHE, "weather.json")
GEO = os.environ.get("DI_GEO_API", "https://ipwho.is/")
API = os.environ.get("DI_WEATHER_API", "https://api.open-meteo.com/v1/forecast")

def get(url):
    req = urllib.request.Request(url, headers={"User-Agent": "dynamic-island-plasmoid"})
    with urllib.request.urlopen(req, timeout=8) as r:
        return json.loads(r.read().decode())

def kread(key):
    try:
        return subprocess.run(["kreadconfig6", "--file", "dynamicislandrc", "--group", "Weather", "--key", key],
                              capture_output=True, text=True, timeout=3).stdout.strip()
    except Exception:
        return ""

BEACON = os.environ.get("DI_BEACON_API", "https://api.beacondb.net/v1/geolocate")

def post(url, obj):
    req = urllib.request.Request(url, data=json.dumps(obj).encode(),
                                 headers={"User-Agent": "dynamic-island-plasmoid", "Content-Type": "application/json"})
    with urllib.request.urlopen(req, timeout=8) as r:
        return json.loads(r.read().decode())

def sysbus(*args, timeout=4):
    r = subprocess.run(["busctl", "--system", "--json=short", *args], capture_output=True, text=True, timeout=timeout)
    return json.loads(r.stdout) if r.returncode == 0 and r.stdout.strip() else None

def geoclue():
    """Ubicación del sistema (GeoClue, la misma que usa Plasma). Puede no estar autorizada: entonces devuelve None."""
    cl = None
    try:
        r = sysbus("call", "org.freedesktop.GeoClue2", "/org/freedesktop/GeoClue2/Manager",
                   "org.freedesktop.GeoClue2.Manager", "GetClient")
        cl = r["data"][0]
        I = "org.freedesktop.GeoClue2.Client"
        subprocess.run(["busctl", "--system", "set-property", "org.freedesktop.GeoClue2", cl, I, "DesktopId", "s", "org.kde.plasmashell"],
                       capture_output=True, timeout=3)
        subprocess.run(["busctl", "--system", "set-property", "org.freedesktop.GeoClue2", cl, I, "RequestedAccuracyLevel", "u", "6"],
                       capture_output=True, timeout=3)
        st = subprocess.run(["busctl", "--system", "call", "org.freedesktop.GeoClue2", cl, I, "Start"], capture_output=True, timeout=4)
        if st.returncode != 0:
            return None
        for _ in range(12):
            time.sleep(0.5)
            loc = sysbus("get-property", "org.freedesktop.GeoClue2", cl, I, "Location")
            path = (loc or {}).get("data", ["/"])[0] if loc else "/"
            if path and path != "/":
                L = "org.freedesktop.GeoClue2.Location"
                la = sysbus("get-property", "org.freedesktop.GeoClue2", path, L, "Latitude")["data"][0]
                lo = sysbus("get-property", "org.freedesktop.GeoClue2", path, L, "Longitude")["data"][0]
                return float(la), float(lo)
    except Exception:
        return None
    finally:
        if cl:
            try:
                subprocess.run(["busctl", "--system", "call", "org.freedesktop.GeoClue2", cl, "org.freedesktop.GeoClue2.Client", "Stop"],
                               capture_output=True, timeout=3)
            except Exception:
                pass
    return None

def wifi_location():
    """Posición por las redes Wi-Fi cercanas (como hace GeoClue), mucho más exacta que la IP."""
    try:
        out = subprocess.run(["nmcli", "-t", "-f", "BSSID,SIGNAL", "dev", "wifi", "list"], capture_output=True, text=True, timeout=6).stdout
        aps = []
        for l in out.splitlines():
            l = l.replace("\\:", "|")
            parts = l.rsplit(":", 1)
            if len(parts) == 2 and parts[0].count("|") == 5:
                try:
                    aps.append({"macAddress": parts[0].replace("|", ":"), "signalStrength": int(parts[1]) // 2 - 100})
                except ValueError:
                    pass
        if len(aps) < 2:
            return None
        r = post(BEACON, {"considerIp": False, "wifiAccessPoints": aps[:25]})
        loc = r["location"]
        if r.get("accuracy", 99999) > 5000:
            return None
        return float(loc["lat"]), float(loc["lng"])
    except Exception:
        return None

def place_name(lat, lon):
    name = ""
    try:
        r = get("https://nominatim.openstreetmap.org/reverse?format=json&zoom=12&accept-language=es&lat=%s&lon=%s" % (lat, lon))
        a = r.get("address", {})
        name = a.get("village") or a.get("town") or a.get("city") or a.get("municipality") or a.get("suburb") or a.get("county") or a.get("state") or ""
    except Exception:
        name = ""
    if not name:
        try:
            r = get("https://api.bigdatacloud.net/data/reverse-geocode-client?latitude=%s&longitude=%s&localityLanguage=es" % (lat, lon))
            name = r.get("city") or r.get("locality") or r.get("principalSubdivision") or ""
        except Exception:
            name = ""
    return name

def locate():
    """-> (lat, lon, ciudad, fuente). Cada 30 min se vuelve a calcular para seguirte si cambias de lugar."""
    try:
        m = json.load(open(F_MANUAL))
        return float(m["lat"]), float(m["lon"]), m.get("city", ""), "manual"
    except Exception:
        pass
    la, lo = kread("lat"), kread("lon")
    try:
        if la and lo:
            return float(la), float(lo), kread("city"), "manual"
    except ValueError:
        pass
    try:
        d = json.load(open(F_LOC))
        if time.time() - d["t"] < 600 and d.get("city"):
            return d["lat"], d["lon"], d["city"], d.get("src", "")
    except Exception:
        d = {}
    pos, src, hint = geoclue(), "geoclue", ""
    if not pos:
        pos, src = wifi_location(), "wifi"
    if not pos:
        try:
            g = get(GEO)
            pos, src, hint = (float(g["latitude"]), float(g["longitude"])), "ip", g.get("city", "")
        except Exception:
            pos = None
    if not pos:
        if d.get("lat") is not None:
            return d["lat"], d["lon"], d.get("city", ""), d.get("src", "")
        raise RuntimeError("sin ubicación")
    lat, lon = pos
    # En IP el nombre lo da el propio proveedor; con coordenadas precisas se consulta el lugar exacto
    name = place_name(lat, lon) if src != "ip" else (hint or place_name(lat, lon))
    if not name and d.get("city") and abs(d.get("lat", 0) - lat) < 0.05 and abs(d.get("lon", 0) - lon) < 0.05:
        name = d["city"]
    json.dump({"t": time.time(), "lat": lat, "lon": lon, "city": name, "src": src}, open(F_LOC, "w"))
    return lat, lon, name, src

def show(d):
    print(json.dumps(d, ensure_ascii=False, separators=(",", ":")))

def clear_cache():
    for f in (F_LOC, F_WX):
        try: os.remove(f)
        except OSError: pass

if len(sys.argv) > 2 and sys.argv[1] == "search":
    import urllib.parse
    try:
        r = get("https://geocoding-api.open-meteo.com/v1/search?count=6&language=es&format=json&name=" + urllib.parse.quote(" ".join(sys.argv[2:])))
        for x in r.get("results", []):
            print("\t".join([str(x.get("name", "")).replace("\t", " "), str(x.get("admin1", "")), str(x.get("country", "")),
                            str(x["latitude"]), str(x["longitude"])]))
    except Exception:
        pass
    sys.exit(0)
if len(sys.argv) > 4 and sys.argv[1] == "set":
    os.makedirs(CONF, exist_ok=True)
    json.dump({"lat": float(sys.argv[2]), "lon": float(sys.argv[3]), "city": " ".join(sys.argv[4:])}, open(F_MANUAL, "w"), ensure_ascii=False)
    clear_cache()
    sys.exit(0)
if len(sys.argv) > 1 and sys.argv[1] == "auto":
    try: os.remove(F_MANUAL)
    except OSError: pass
    clear_cache()
    sys.exit(0)

if len(sys.argv) > 1 and sys.argv[1] == "debug":
    for f in (F_LOC, F_WX):
        try: os.remove(f)
        except OSError: pass
    try: print("lugar elegido:", open(F_MANUAL).read())
    except OSError: print("lugar elegido: ninguno (automático)")
    g = geoclue(); print("GeoClue:", g if g else "no disponible o sin autorización")
    try:
        n = subprocess.run(["nmcli", "-t", "-f", "BSSID,SIGNAL", "dev", "wifi", "list"], capture_output=True, text=True, timeout=6).stdout.strip().splitlines()
        print("Redes Wi-Fi vistas:", len(n))
    except Exception as e:
        print("nmcli error:", e)
    w = wifi_location(); print("Wi-Fi (beaconDB):", w if w else "sin resultado")
    try:
        ip = get(GEO); print("IP:", ip.get("latitude"), ip.get("longitude"), ip.get("city"))
    except Exception as e:
        print("IP: error", e)
    pos = g or w
    if pos:
        print("Nombre del lugar:", place_name(*pos) or "(no se pudo obtener)")
    sys.exit(0)

def unidades():
    """«metrico» (°C, km/h) o «ingles» (°F, mph), según Configuración."""
    base = os.environ.get("XDG_CONFIG_HOME") or os.path.join(HOME, ".config")
    try:
        return "ingles" if json.load(open(os.path.join(base, "islaui", "ajustes.json"))).get("unidades") == "ingles" else "metrico"
    except Exception:
        return "metrico"

U = unidades()
try:
    c = json.load(open(F_WX))
    if time.time() - c["t"] < 600 and "hourly" in c and c.get("city") and c.get("u", "metrico") == U and not os.environ.get("DI_FORCE"):
        show(c); sys.exit(0)
except Exception:
    c = None
try:
    lat, lon, city, src = locate()
    q = ("%s?latitude=%s&longitude=%s&timezone=auto&forecast_days=4&forecast_hours=7"
         "&current=temperature_2m,apparent_temperature,relative_humidity_2m,wind_speed_10m,weather_code,is_day"
         "&hourly=temperature_2m,weather_code,is_day,precipitation_probability"
         "&daily=weather_code,temperature_2m_max,temperature_2m_min,precipitation_probability_max") % (API, lat, lon)
    if U == "ingles":
        q += "&temperature_unit=fahrenheit&wind_speed_unit=mph"
    w = get(q)
    cur, hr, dy = w["current"], w["hourly"], w["daily"]
    hourly = []
    for i in range(1, min(7, len(hr["time"]))):
        hourly.append({"h": hr["time"][i][11:13], "t": round(hr["temperature_2m"][i]), "c": hr["weather_code"][i],
                       "d": hr["is_day"][i], "p": (hr.get("precipitation_probability") or [0] * 99)[i] or 0})
    daily = []
    for i in range(len(dy["time"])):
        daily.append({"date": dy["time"][i], "max": round(dy["temperature_2m_max"][i]), "min": round(dy["temperature_2m_min"][i]),
                      "c": dy["weather_code"][i], "p": (dy.get("precipitation_probability_max") or [0] * 9)[i] or 0})
    d = {"t": time.time(), "u": U, "temp": round(cur["temperature_2m"]), "code": cur["weather_code"], "day": cur.get("is_day", 1),
         "feels": round(cur.get("apparent_temperature", cur["temperature_2m"])), "hum": round(cur.get("relative_humidity_2m", 0)),
         "wind": round(cur.get("wind_speed_10m", 0)), "city": city, "src": src, "hourly": hourly, "daily": daily}
    json.dump(d, open(F_WX, "w"))
    show(d)
except Exception:
    if c: show(c)
