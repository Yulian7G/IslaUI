#!/bin/sh
# Voz del asistente (Beta, solo habla; no escucha): voz.sh limpiar | motor | quitar
data="${XDG_DATA_HOME:-$HOME/.local/share}/islaui"
unit="${XDG_CONFIG_HOME:-$HOME/.config}/systemd/user/islaui-voz.service"
venv="$data/voz"

# versiones anteriores dejaban el micrófono escuchando «Oye Isla»: se apaga
if [ -e "$unit" ]; then
    systemctl --user disable --now islaui-voz.service >/dev/null 2>&1
    rm -f "$unit" "$data/wake.py"
    systemctl --user daemon-reload
    echo "«Oye Isla» desactivado."
fi
if [ "$1" = quitar ]; then
    rm -rf "${venv:?}"
    exit 0
fi
# los reconocedores de voz ya no se usan: se libera su espacio
rm -rf "${venv:?}/whisper" "${venv:?}/vosk-model-small-es-0.42"
[ "$1" = motor ] || exit 0
mkdir -p "$data"
[ -x "$venv/bin/pip" ] || python3 -m venv "$venv" || { echo "No se pudo crear el entorno (en Debian/Ubuntu instala python3-venv)"; exit 1; }
# la voz que responde: Edge (natural, por internet) y Piper de respaldo (en el equipo)
voice="es_MX-claude-high"
habla="$venv/habla"
if ! "$habla/bin/python" -c 'import edge_tts, miniaudio, piper, onnxruntime' >/dev/null 2>&1 || [ ! -s "$venv/$voice.onnx" ] || [ ! -s "$venv/$voice.onnx.json" ]; then
    echo "Instalando la voz del asistente…"
    # usa su propio Python 3.13: Piper aún no existe para los más nuevos
    # versiones y huellas fijas: se instala lo mismo que se probó
    url="https://huggingface.co/rhasspy/piper-voices/resolve/8d2c956a41f53fda9e69322732b123196795ab29/es/es_MX/claude/high/$voice"
    get() {   # get <archivo> <sha256>
        [ -s "$venv/$1" ] || { curl -fsSL --retry 2 -o "$venv/$1.part" "$url${1#"$voice"}" \
            && echo "$2  $venv/$1.part" | sha256sum -c --status && mv "$venv/$1.part" "$venv/$1"; } \
            || { rm -f "$venv/$1.part"; return 1; }
    }
    if "$venv/bin/pip" install --quiet uv==0.14.0 \
        && { [ -x "$habla/bin/python" ] || "$venv/bin/uv" venv --quiet --python 3.13 "$habla"; } \
        && "$venv/bin/uv" pip install --quiet --python "$habla/bin/python" edge-tts==7.4.3 miniaudio==1.73; then
        echo "Voz natural instalada."
        echo "Descargando la voz de respaldo (puede tardar unos minutos)…"
        "$venv/bin/uv" pip install --quiet --python "$habla/bin/python" piper-tts==1.9.3 \
            && get "$voice.onnx.json" 1afc81f703c0e4cb3b4d7c0dca096b8b54a98806807f0170cf5eb5557723c12d \
            && get "$voice.onnx" 3ef40a71ea63852cd8ab7e6fa7d2ecdcfa67a0b47c9c48e3f10e02ee02083ea0 \
            && echo "Voz de respaldo instalada." || echo "No se pudo instalar la voz de respaldo."
    else
        echo "No se pudo instalar la voz; se usará la del sistema."
    fi
fi
