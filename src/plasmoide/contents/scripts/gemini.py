#!/usr/bin/env python3
# El asistente de IslaUI. Lo básico se resuelve en el equipo (basico.py); lo demás, con Gemini o ChatGPT.
#   status | setkey <gemini|chatgpt|cider> | ask <texto en base64> | voz | hush | reset
# Beta: solo texto. No abre el micrófono; las respuestas sí se leen en voz alta.
# Cada orden imprime una línea JSON.
import base64, json, os, re, signal, socket, subprocess, sys, time, urllib.error, urllib.request

cfg = os.path.join(os.environ.get("XDG_CONFIG_HOME") or os.path.expanduser("~/.config"), "islaui")
run = os.path.join(os.environ.get("XDG_RUNTIME_DIR") or cfg, "islaui-gemini")
SAY, MUTE, PEND = run + "/hablando.pid", cfg + "/sin-voz", run + "/para-ia"
KEY, MODEL = cfg + "/gemini.key", cfg + "/gemini-model"
OKEY, OMODEL, PROV = cfg + "/openai.key", cfg + "/openai-model", cfg + "/ia"
NAMES = {"gemini": "Gemini", "chatgpt": "ChatGPT"}
here = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, here)
sys.dont_write_bytecode = True
import basico
HIST = run + "/charla.json"
API = "https://generativelanguage.googleapis.com/v1beta/models/%s:generateContent"

def out(**kw):
    speak = kw.get("text") if kw.get("ok") else kw.get("error")
    if basic:
        kw["basic"] = True
    if speak and what == "ask" and not os.path.exists(MUTE):
        # la voz va en otro proceso: así la respuesta aparece sin esperar a que termine de hablar
        subprocess.Popen([sys.executable, os.path.abspath(__file__), "say", base64.b64encode(speak[:600].encode()).decode()],
                         start_new_session=True, stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    print(json.dumps(kw))
    sys.exit()

VENV = (os.environ.get("XDG_DATA_HOME") or os.path.expanduser("~/.local/share")) + "/islaui/voz"
VPREF = cfg + "/voz"
VOICE, PY, SOCK = VENV + "/es_MX-claude-high.onnx", VENV + "/habla/bin/python", run + "/habla.sock"

def natural():
    """¿Está instalado el entorno de voz (Edge y Piper)?"""
    return os.path.exists(PY)

def send(text):
    try:
        with socket.socket(socket.AF_UNIX) as c:
            c.settimeout(2)
            c.connect(SOCK)
            c.sendall(text.encode())
        return True
    except OSError:
        return False

def warm():
    """Carga la voz por adelantado (si ya está cargada, el proceso nuevo se cierra solo)."""
    if natural():
        log = open(run + "/habla.log", "a")        # «w» borraba los errores en cada escucha
        return subprocess.Popen([PY, here + "/habla.py", SOCK, VOICE, VPREF], start_new_session=True,
                                stdin=subprocess.DEVNULL, stdout=log, stderr=log)

def hush():
    """Deja de hablar."""
    send("")
    try:
        group = int(open(SAY).read())
        os.remove(SAY)                            # solo existe si se usó la voz del sistema
    except (OSError, ValueError):
        return
    try:
        subprocess.run(["spd-say", "-C"], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, timeout=3)
    except (OSError, subprocess.TimeoutExpired):
        pass
    try:
        if group > 1 and group != os.getpgrp():
            os.killpg(group, signal.SIGTERM)
    except OSError:
        pass

def note(msg):
    with open(run + "/habla.log", "a") as f:
        f.write(time.strftime("%H:%M:%S ") + msg + "\n")

def say(text):
    """Dice el texto. Devuelve con qué voz."""
    text = re.sub(r"https?://\S+|[«»*#`_]", " ", text).replace("°", " grados").replace("%", " por ciento")
    if natural():
        if send(text):
            return "natural"
        daemon = warm()
        for _ in range(60):
            time.sleep(0.05)
            if send(text):
                return "natural"
            if daemon is None or daemon.poll() not in (None, 0):
                break
    with open(SAY, "w") as f:
        f.write(str(os.getpgrp()))
    for cmd in (["spd-say", "-w", "-l", "es", "--", text], ["espeak-ng", "-v", "es-419", "--", text]):
        try:
            if subprocess.run(cmd, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL).returncode == 0:
                return "la del sistema"
        except OSError:
            pass
    return "ninguna"

def read(path):
    try:
        return open(path).read().strip()
    except OSError:
        return ""

def keyof(prov):
    if prov == "chatgpt":
        return os.environ.get("OPENAI_API_KEY") or read(OKEY)
    return os.environ.get("GEMINI_API_KEY") or read(KEY)

def provider():
    want = read(PROV) or "chatgpt"
    other = "chatgpt" if want == "gemini" else "gemini"
    return want if keyof(want) or not keyof(other) else other

def write(path, text, mode=0o600):
    os.makedirs(cfg, exist_ok=True)
    fd = os.open(path, os.O_WRONLY | os.O_CREAT | os.O_TRUNC, mode)
    os.write(fd, text.encode())
    os.close(fd)
    os.chmod(path, mode)

def setkey(prov):
    if prov == "cider":
        r = subprocess.run(["kdialog", "--title", "Asistente de IslaUI", "--password",
                            "Pega el token de Cider (se guarda solo en este equipo):"], capture_output=True, text=True)
        if r.returncode == 0:
            write(cfg + "/cider.key", r.stdout.strip())
        out(ok=r.returncode == 0, error="")
    try:
        r = subprocess.run(["kdialog", "--title", "Asistente de IslaUI", "--password",
                            "Pega tu clave de la API de %s (se guarda solo en este equipo):" % NAMES[prov]], capture_output=True, text=True)
    except FileNotFoundError:
        out(ok=False, error="Falta kdialog")
    key = r.stdout.strip()
    if r.returncode or not key:
        out(ok=False, error="")
    write(OKEY if prov == "chatgpt" else KEY, key)
    write(PROV, prov)
    out(ok=True)

# ---- lo único que el asistente puede hacer en el equipo ----
def tool(name, desc, props):
    return {"name": name, "description": desc, "parameters": {"type": "OBJECT", "properties": props, "required": list(props)}}

TOOLS = [
    tool("abrir_app", "Abre una aplicación instalada.", {"nombre": {"type": "STRING"}}),
    tool("abrir_web", "Abre una dirección http o https en el navegador. Úsala también para buscar en Google datos recientes.", {"url": {"type": "STRING"}}),
    tool("volumen", "Pone el volumen en un porcentaje.", {"porcentaje": {"type": "INTEGER"}}),
    tool("brillo", "Pone el brillo de la pantalla en un porcentaje.", {"porcentaje": {"type": "INTEGER"}}),
    tool("musica", "Controla lo que suena: play-pause, next o previous.", {"accion": {"type": "STRING"}}),
]

def do(name, args):
    def call(*cmd):
        try:
            ok = subprocess.run(cmd, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, timeout=10).returncode == 0
        except (OSError, subprocess.TimeoutExpired):
            ok = False
        return {"resultado": "hecho" if ok else "no se pudo"}
    try:
        if name == "abrir_app":
            here = os.path.dirname(os.path.abspath(__file__))
            groups = json.loads(subprocess.check_output([sys.executable, here + "/apps.py"], timeout=20))
            want = str(args.get("nombre", "")).lower().strip()
            apps = [a for g in groups for a in g["apps"]]
            found = [a for a in apps if a["name"].lower() == want] or [a for a in apps if want and want in a["name"].lower()]
            if not found:
                return {"resultado": "no hay ninguna aplicación con ese nombre"}
            subprocess.run([sys.executable, here + "/apps.py", "run", found[0]["path"]], timeout=20)
            return {"resultado": "abierta " + found[0]["name"]}
        if name == "abrir_web":
            url = str(args.get("url", ""))
            if not re.match(r"https?://", url):
                return {"resultado": "solo direcciones http o https"}
            return call("xdg-open", url)
        if name in ("volumen", "brillo"):
            n = max(0 if name == "volumen" else 1, min(100, int(args.get("porcentaje", 50))))
            return call("wpctl", "set-volume", "@DEFAULT_AUDIO_SINK@", "%d%%" % n) if name == "volumen" else call("brightnessctl", "set", "%d%%" % n)
        if name == "musica" and args.get("accion") in ("play-pause", "next", "previous"):
            return call("sh", os.path.join(os.path.dirname(os.path.abspath(__file__)), "reproductor.sh"), args["accion"])
    except Exception as e:
        return {"resultado": "error: %s" % type(e).__name__}
    return {"resultado": "no disponible"}

def request(model, key, body):
    r = urllib.request.Request(API % model, data=json.dumps(body).encode(),
                               headers={"Content-Type": "application/json", "x-goog-api-key": key})
    with urllib.request.urlopen(r, timeout=25) as f:
        return json.load(f)

def ask_any(models, key, body):
    """Si un modelo está saturado, reintenta y pasa al siguiente. Devuelve (respuesta, modelo)."""
    last = None
    for attempt, model in enumerate(models):
        try:
            return request(model, key, body), model
        except urllib.error.HTTPError as e:
            if e.code not in (404, 429, 500, 502, 503, 504):
                raise
            last = e
            if attempt + 1 < len(models):
                time.sleep(0.8)
    raise last

def history():
    try:
        return json.load(open(HIST)) if time.time() - os.path.getmtime(HIST) < 300 else []
    except Exception:
        return []

def remember(said, text):
    old = history() + [{"role": "user", "parts": [{"text": said}]}, {"role": "model", "parts": [{"text": text}]}]
    with open(HIST, "w") as f:
        json.dump(old[-12:], f)

def system_prompt():
    return ("Eres el asistente de IslaUI, un escritorio Linux con KDE Plasma. Responde en el idioma del usuario, "
            "breve y natural (una a tres frases salvo que pidan más), sin Markdown. Usa las funciones para actuar en el equipo. "
            "Si no se entiende la petición, dilo; no la inventes. "
            "No tienes acceso en vivo a internet: si piden algo reciente, abre una búsqueda. Fecha y hora: " + time.strftime("%d/%m/%Y %H:%M"))

def chatgpt(said, heard):
    key = keyof("chatgpt")
    models = [read(OMODEL) or "gpt-6-luna", "gpt-5.4-mini"]
    items = [{"role": "assistant" if h["role"] == "model" else "user", "content": h["parts"][0]["text"]} for h in history()]
    items.append({"role": "user", "content": said})
    tools = [{"type": "function", "name": t["name"], "description": t["description"],
              "parameters": {"type": "object", "required": t["parameters"]["required"],
                             "properties": {k: {"type": v["type"].lower()} for k, v in t["parameters"]["properties"].items()}}}
             for t in TOOLS]
    done, text = [], ""
    try:
        for _ in range(4):
            body = {"instructions": system_prompt(), "input": items, "tools": tools, "store": False,
                    "include": ["reasoning.encrypted_content"]}
            for i, model in enumerate(models):
                r = urllib.request.Request("https://api.openai.com/v1/responses", data=json.dumps(dict(body, model=model)).encode(),
                                           headers={"Content-Type": "application/json", "Authorization": "Bearer " + key})
                try:
                    with urllib.request.urlopen(r, timeout=30) as f:
                        reply = json.load(f)
                    models = [model]
                    break
                except urllib.error.HTTPError as e:
                    if e.code not in (404, 500, 502, 503, 504) or i + 1 == len(models):
                        raise
            output = reply.get("output") or []
            items += output
            calls = [o for o in output if o.get("type") == "function_call"]
            if not calls:
                text = "".join(c.get("text", "") for o in output if o.get("type") == "message"
                               for c in o.get("content", []) if c.get("type") == "output_text").replace("**", "").strip()
                break
            for c in calls:
                result = do(c["name"], json.loads(c.get("arguments") or "{}"))
                done.append(result["resultado"])
                items.append({"type": "function_call_output", "call_id": c["call_id"], "output": json.dumps(result)})
    except urllib.error.HTTPError as e:
        if done:
            out(ok=True, heard=heard, text="; ".join(done).capitalize() + ".")
        try:
            detail = json.load(e)["error"]["message"]
        except Exception:
            detail = ""
        msg = {401: "La clave de ChatGPT no es válida.", 429: "Sin saldo o demasiadas peticiones en tu cuenta de la API de OpenAI."}.get(
            e.code, "ChatGPT respondió con error %d. %s" % (e.code, detail[:160]))
        out(ok=False, heard=heard, nokey=e.code == 401, error=msg)
    except (urllib.error.URLError, TimeoutError, OSError, ValueError):
        out(ok=False, heard=heard, error="No hay conexión con ChatGPT.")
    if not text:
        out(ok=False, heard=heard, error="ChatGPT no devolvió texto.")
    remember(said, text)
    out(ok=True, heard=heard, text=text)

def handle(said, part, heard=""):
    """said: lo que se dijo, en texto. part: lo que se manda a Gemini. La IA solo se usa si se pide."""
    low = basico.limpio(said)
    if re.fullmatch(r"(callate|silencio por favor|deja de hablar)", low):
        print(json.dumps({"ok": True, "heard": heard, "text": "Vale."}))
        sys.exit()
    if re.fullmatch(r"(no hables|sin voz|desactiva la voz)", low):
        write(MUTE, "1")
        out(ok=True, heard=heard, text="Dejo de hablar. Di «habla» para volver.")
    for voz, order, reply in (("jorge", r"(usa |pon )?(la )?voz (de hombre|masculina|de jorge)", "Ahora hablo como Jorge."),
                              ("dalia", r"(usa |pon )?(la )?voz (de mujer|femenina|de dalia)", "Ahora hablo como Dalia."),
                              ("local", r"(usa |pon )?(la )?voz (local|sin internet|de piper)", "Ahora uso la voz local.")):
        if re.fullmatch(order, low):
            write(VPREF, voz)
            out(ok=True, heard=heard, text=reply)
    if re.fullmatch(r"(habla|activa la voz|con voz)", low):
        try:
            os.remove(MUTE)
        except OSError:
            pass
        out(ok=True, heard=heard, text="Voz activada.")
    for prov, names in (("chatgpt", r"chat ?gpt|chat ge pe te|chat"), ("gemini", r"gemini|yeminai|geminis")):
        if re.fullmatch(r"(usa|usar|cambia a|cambiar a) (%s)" % names, low):
            write(PROV, prov)
            if keyof(prov):
                out(ok=True, heard=heard, text="Ahora uso %s." % NAMES[prov])
            out(ok=False, heard=heard, nokey=True, error="")
    if re.fullmatch(r"(cambia|cambiar|poner|pon) (la |mi )?clave", low):
        out(ok=False, heard=heard, nokey=True, error="")
    asked = re.match(r"^\W*(?:oye\s+isla\W+)?(?:(?:preg[uú]nta(?:le)?|dile|consulta(?:le)?)\s+(?:a\s+|al\s+|con\s+)?)?"
                     r"(?:la\s+)?(ia|i\.a\.|inteligencia artificial|g[eé]minis?|yeminai|chat\s?g\s?p\s?t|chat\s?(?:ge|je)\s?pe\s?te)\b[\s,:.?]*(.*)$",
                     said, re.IGNORECASE | re.DOTALL)
    try:
        pending = read(PEND) if time.time() - os.path.getmtime(PEND) < 60 else ""
        os.remove(PEND)
    except OSError:
        pending = ""
    prov, question = provider(), said
    if asked:
        name = asked.group(1).lower()
        if name.startswith("chat"):
            prov = "chatgpt"
        elif name.startswith(("g", "y")):
            prov = "gemini"
        question = asked.group(2).strip()
        if not question:
            write(PEND, prov)
            out(ok=True, heard=heard, text="¿Qué le pregunto?")
    else:
        local = basico.answer(said) if said else None
        if local:
            out(ok=True, heard=heard, text=local)
        if not pending:
            out(ok=True, heard=heard, askai=said, text="No sé responder eso sin IA. Di «pregúntale a la IA» o toca el botón.")
        prov = pending
    if not keyof(prov):
        out(ok=False, heard=heard, nokey=True, error="Para eso necesito la clave de %s." % NAMES[prov])
    if prov == "chatgpt":
        chatgpt(question, heard)
    generate({"text": question} if "text" in part else part, question, heard)

def generate(part, said, heard):
    key = keyof("gemini")
    # el preferido dos veces y después los de reserva
    first = read(MODEL) or "gemini-flash-latest"
    models = [first, first] + [m for m in ("gemini-3.5-flash-lite", "gemini-3.8-flash") if m != first]
    done = []
    old, system = history(), system_prompt()
    turns = old + [{"role": "user", "parts": [part]}]
    try:
        for _ in range(4):
            reply, model = ask_any(models, key, {"systemInstruction": {"parts": [{"text": system}]}, "contents": turns,
                                         "tools": [{"functionDeclarations": TOOLS}]})
            models = [model, model]          # la charla en curso sigue con el mismo modelo
            content = (reply.get("candidates") or [{}])[0].get("content") or {}
            parts = content.get("parts") or []
            turns.append(content)          # tal cual: lleva las firmas que la API pide de vuelta
            calls = [p["functionCall"] for p in parts if "functionCall" in p]
            if not calls:
                break
            answers = []
            for c in calls:
                r = {"name": c["name"], "response": do(c["name"], c.get("args") or {})}
                done.append(r["response"]["resultado"])
                if c.get("id"):
                    r["id"] = c["id"]
                answers.append({"functionResponse": r})
            turns.append({"role": "user", "parts": answers})
        text = "".join(p.get("text", "") for p in parts if not p.get("thought")).replace("**", "").strip()
    except urllib.error.HTTPError as e:
        if done:       # la acción ya se hizo: no hay que presentarlo como fallo
            out(ok=True, heard=heard, text="; ".join(done).capitalize() + ".")
        try:
            detail = json.load(e)["error"]["message"]
        except Exception:
            detail = ""
        msg = {503: "Gemini está saturado ahora mismo. Inténtalo en un momento.",
               429: "Llegaste al límite de tu clave. Prueba en un momento.", 403: "Tu clave no tiene permiso.",
               404: "No encontré un modelo de Gemini disponible."}.get(e.code, "Gemini respondió con error %d. %s" % (e.code, detail[:160]))
        out(ok=False, nokey=e.code in (401, 403) or "API key" in detail, error=msg)
    except (urllib.error.URLError, TimeoutError, OSError):
        out(ok=False, error="No hay conexión con Gemini.")
    if not text:
        out(ok=False, error="Gemini no devolvió texto.")
    remember(said or "(mensaje de voz)", text)    # se guardan solo las frases, no el audio
    out(ok=True, heard=heard, text=text)

what, basic = "", False
os.umask(0o077)
os.makedirs(run, exist_ok=True)
what = sys.argv[1] if len(sys.argv) > 1 else "status"
if what in ("ask", "hush"):
    hush()
if what == "say":
    say(base64.b64decode(sys.argv[2]).decode("utf-8", "replace"))
elif what == "voz":
    if not natural():
        print("La voz natural NO está instalada. Vuelve a ejecutar el instalador (parte «Voz natural del asistente»)")
    hush()
    used = run + "/motor.txt"
    try:
        os.remove(used)
    except OSError:
        pass
    since = time.time()
    result = say("Hola, soy el asistente de Isla U I. Así es como sueno.")
    if result == "natural":
        for _ in range(150):
            if read(used):
                break
            time.sleep(0.1)
        result = {"Edge": "Edge (Microsoft)", "Piper": "Piper (respaldo local)"}.get(read(used), "ninguna")
    print("Estás oyendo:", result)
    for line in [l for l in read(run + "/habla.log").split("\n") if "sonar" in l][-4:]:
        print(" ", line)
    if result != "Edge (Microsoft)" and read(run + "/habla.log"):
        print("Detalle:", read(run + "/habla.log")[-1500:])
elif what == "hush":
    out(ok=True)
elif what == "status":
    out(ok=True, nokey=not keyof(provider()))
elif what == "setkey":
    setkey(sys.argv[2] if sys.argv[2:] in (["chatgpt"], ["cider"]) else "gemini")
elif what == "ask":
    said = base64.b64decode(sys.argv[2]).decode("utf-8", "replace")
    handle(said, {"text": said})
elif what == "reset":
    try:
        os.remove(HIST)
    except OSError:
        pass
    out(ok=True)
