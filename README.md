<div align="center">

<img src="instalador/islaui.svg" width="130" alt="Logo de IslaUI">

# IslaUI

### Tu escritorio Plasma, de cristal líquido

Una isla dinámica, un dock propio, centro de control y aplicaciones a juego para **KDE Plasma 6**.<br>
Creado por **Julian G**.

![KDE Plasma 6.3+](https://img.shields.io/badge/KDE_Plasma-6.3%2B-1d99f3?style=flat-square)
![Wayland](https://img.shields.io/badge/sesión-Wayland-5e5ce6?style=flat-square)
![Licencia GPL](https://img.shields.io/badge/licencia-GPL--2.0--or--later-30d158?style=flat-square)

## [⬇ Descargar instalador.sh](https://github.com/Yulian7G/IslaUI/releases/latest/download/instalador.sh)

[Instalar](#-instalar-en-3-pasos) · [Qué trae](#-qué-trae) · [Así se ve](#-así-se-ve) · [Requisitos](#-requisitos) · [Desinstalar](#-desinstalar) · [Privacidad](#-privacidad)

<img src="docs/escritorio.jpg" alt="El escritorio de IslaUI con barra, widgets y dock">

</div>

> [!IMPORTANT]
> **En equipos modestos no vas a tener una buena experiencia.**
> IslaUI usa cristal, desenfoque y animaciones que exigen a la tarjeta gráfica. Con 4 GB de memoria, procesadores básicos (Celeron, Pentium, Atom) o gráficas antiguas funciona, pero puede haber tirones, sobre todo al mover ventanas y en la app de Música. El perfil **Ligero** ayuda, pero no iguala a un equipo más potente.

## 🚀 Instalar en 3 pasos

1. **[Descarga `instalador.sh`](https://github.com/Yulian7G/IslaUI/releases/latest/download/instalador.sh)**.
2. Abre tu carpeta de Descargas, haz clic derecho en un espacio vacío y elige **Abrir terminal aquí**.
3. Escribe esto, pulsa Intro y sigue las pantallas:

   ```bash
   bash instalador.sh
   ```

Puedes elegir qué partes instalar. Antes de instalar paquetes se te pregunta.

**Para actualizar:** Configuración de Isla → Actualizaciones de IslaUI → Descargar e instalar.

## ✨ Qué trae

### El escritorio

| | |
|---|---|
| 🏝️ **Isla dinámica** | Música, avisos, temporizadores y copias de archivos en una píldora |
| 🎛️ **Centro de control** | Wi‑Fi, Bluetooth, brillo, volumen y batería a un clic |
| 🚢 **Dock propio** | Rebote, ampliación, papelera y orden al arrastrar |
| 🔦 **Faro** | El buscador de Isla: pulsa **Alt+Espacio** o empieza a escribir en el escritorio |
| 🧩 **Widgets** | Reloj, calendario, clima, batería, música, fotos y más |
| 🪟 **IslaStage y Mission Control** | Ordena tus ventanas y escritorios de un vistazo |
| 💎 **Cristal líquido** | El mismo material en la barra, los menús y las ventanas |

### Las aplicaciones de Isla

| | |
|---|---|
| 🎵 **Música** *(1.6)* | Portadas, listas, favoritos y vista de CD, con controles en la isla |
| 📁 **Archivos** | Pestañas, vista previa y terminal |
| 🖼️ **Fotos** | Álbumes, videos, capturas y editor |
| ⚙️ **Configuración** | Los ajustes de Plasma y de IslaUI en una ventana de cristal |
| ⌨️ **Terminal** | Pestañas, colores a elegir y cursor animado |
| 📝 **Notas** *(1.6)* | Notas propias, o abre Google Keep u OneNote |

<details>
<summary><b>Más funciones y cómo usarlas</b></summary>

<br>

- **Capturas:** Win + Impr Pant. La imagen queda flotando: arrástrala, anótala, envíala o bórrala. Para copiar desde el editor hace falta `wl-clipboard`.
- **IslaDrop:** envía archivos a tu teléfono soltándolos sobre la píldora. Necesita KDE Connect en los dos.
- **Temporizadores:** escribe `timer 10`, `timer 90 s` o `timer 1 h` en Faro.
- **Portapapeles:** el botón junto a la búsqueda de Faro muestra el texto copiado.
- **Convertir con clic derecho** *(1.6)*: imágenes a JPG o PNG y videos a MP4.
- **Respaldo de ajustes** *(1.6)*: Configuración → IslaUI → Sistema.
- **IslaStage:** Meta+Mayús+E o desde el Centro de control. Con varios monitores, elige en Configuración → IslaUI → Sistema si usa solo el de IslaUI o todos.
- **Mission Control y esquinas activas:** Configuración → IslaUI → Escritorio. Si KWin ya usa una esquina, quítale ahí su acción en Preferencias del sistema.
- **Bloqueo y apagado de cristal:** se eligen en el instalador. El bloqueo propio es experimental.
- **Pantalla de arranque:** unos 5 segundos, un clic la salta. Para verla sin cerrar sesión: `~/.local/share/islaui/arranque/islaui-arranque`

</details>

<details>
<summary><b>Asistente (Beta)</b></summary>

<br>

Pulsa **Meta+Mayús+Espacio**, o **Ctrl+Intro** en Faro. Le escribes y contesta en voz alta; no usa el micrófono.

- Sin inteligencia artificial: hora, clima, volumen, brillo, música y abrir aplicaciones.
- Con inteligencia artificial, solo si la pides («pregúntale a la IA…» o «pregúntale a Gemini…»). Necesita tu propia clave de [Gemini](https://aistudio.google.com/apikey) o de la [API de OpenAI](https://platform.openai.com/api-keys), que se paga aparte de ChatGPT Plus.
- Voz natural: es opcional, se marca en el instalador y ocupa unos 400 MB. Sin ella usa la voz del sistema.
- Voz: di «voz de hombre», «voz de mujer», «voz local» o «no hables».
- Música: «pon música de Zoé» reproduce en [Cider](https://cider.sh) (activa su API en Ajustes → Conectividad) o abre YouTube Music. Si Cider pide token: `python3 ~/.local/share/plasma/plasmoids/org.local.dynamicisland/contents/scripts/gemini.py setkey cider`

</details>

## 👀 Así se ve

![La isla con música y el centro de control](docs/isla-y-centro.jpg)

| Faro | Archivos |
|:---:|:---:|
| ![Faro, el buscador de Isla](docs/faro.jpg) | ![Archivos de Isla](docs/archivos.jpg) |
| **Configuración** | **Terminal** |
| ![Configuración de Isla](docs/configuracion.jpg) | ![Terminal Isla](docs/terminal.jpg) |

<div align="center">
<img src="docs/bienvenida.png" width="600" alt="Bienvenida del instalador">
</div>

## 💻 Requisitos

- **KDE Plasma 6.3 o más nuevo**, en sesión Wayland.
- Internet la primera vez y tu contraseña.
- Recomendado: 8 GB de memoria o más.

| Sistema | Estado |
|---|---|
| Fedora KDE | ✅ Aquí se desarrolla y se usa |
| CachyOS | ✅ En uso por usuarios (Plasma 6.8.4) |
| Garuda Linux | ✅ En uso por usuarios (Plasma 6.8.4) |
| Kubuntu 25.04+, KDE neon, Debian 13 | 🧪 Admitido, sin probar |
| Arch y otras derivadas, openSUSE Tumbleweed | 🧪 Admitido, sin probar |
| Kinoite, Bazzite, SteamOS y otros inmutables | ❌ Todavía no |

> [!WARNING]
> IslaUI se ha usado en **muy pocos equipos**. Modifica tu escritorio: guarda una copia de lo importante antes de instalar.

### Rendimiento

El instalador recomienda un perfil: **Completo**, **Equilibrado** o **Ligero**. Cámbialo cuando quieras en **Configuración de Isla → IslaUI → Rendimiento**. La app de Música además se ajusta sola, y puedes elegirlo en su icono de la bandeja.

## 🧹 Desinstalar

Abre otra vez el instalador y pulsa **«Desinstalar IslaUI»**. Devuelve tu tema y el escritorio que tenías antes de colocar la barra (se pierden los cambios de paneles posteriores). Los paquetes instalados se quedan.

## 🔒 Privacidad

IslaUI no tiene servidores propios ni telemetría. Algunas funciones usan servicios de terceros:

| Función | Qué se envía |
|---|---|
| Ubicación automática del clima | Primero GeoClue. Si no responde, las **redes Wi‑Fi cercanas** (identificador y señal) a [beaconDB](https://beacondb.net); como último recurso, tu IP a [ipwho.is](https://ipwho.is) |
| Clima, ciudades y nombre del lugar | [Open-Meteo](https://open-meteo.com), [Nominatim](https://nominatim.org) o [BigDataCloud](https://www.bigdatacloud.com) |
| Preguntas a la IA | El texto, a Google u OpenAI. Con clave gratuita, Google puede usarlo para mejorar y personas pueden revisarlo: no le cuentes nada sensible |
| Voz del asistente | El texto de la respuesta, a Microsoft mediante [edge-tts](https://github.com/rany2/edge-tts) (no oficial). Sin internet usa [Piper](https://github.com/OHF-Voice/piper1-gpl) en tu equipo |
| Aviso de versiones | Consulta GitHub cada 30 minutos; se apaga en Actualizaciones de IslaUI |

Si eliges tu ciudad a mano, deja de detectar la ubicación. Tu clave de Gemini se guarda en `~/.config/islaui/gemini.key`.

## ❓ Si algo falla

- **Después de una actualización grande de Plasma:** ejecuta el instalador otra vez.
- **Reportar un problema:** Configuración de Isla → IslaUI → Sistema.
- **Chrome con «Usar GTK»:** algunos interruptores se ven de un azul apagado.
- **Una app Flatpak se cierra al abrir:**
  `flatpak override --user --env=QT_QUICK_CONTROLS_STYLE=org.kde.desktop ID_DE_LA_APP`
- El registro de la instalación queda en `~/islaui-instalador.log`.

## 🛠️ Para quien quiera ver el código

```bash
bash instalador.sh --extraer IslaUI-src   # sacar el código sin instalar
bash construir.sh                         # generar instalador.sh
```

**Versiones:** la *estable* es la que se ofrece en Actualizaciones. Las marcadas como *Pre-release* en GitHub son betas y pueden fallar.

## 🤝 Colaboradores

- Cesar Morales ([@cesarmoralesb20005-ctrl](https://github.com/cesarmoralesb20005-ctrl)): varios monitores, pantallas de 1366×768, escaneo Wi-Fi, IslaDrop, iconos del escritorio y pantalla de bloqueo.
- luis1558: descubrió y analizó los tirones del dock al ampliar los iconos.

## 📄 Licencia y marcas

[GPL-2.0-or-later](LICENSE). © 2026 Julian G.

Archivos y Terminal usan [pyte](https://github.com/selectel/pyte) (LGPL-3.0) y [wcwidth](https://github.com/jquast/wcwidth) (MIT); sus licencias están en `src/apps/archivos/vendor/licencias`.

IslaUI es un proyecto independiente, inspirado en el diseño de otros sistemas. No está afiliado ni respaldado por Apple, KDE, Fedora ni Google; sus nombres y marcas pertenecen a sus dueños.
