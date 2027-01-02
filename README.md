[README.md](https://github.com/user-attachments/files/37097341/README.md)
<div align="center">

<img src="docs/iconos/isla.png" width="140" alt="Logo de IslaUI">

# IslaUI

### Transforma tu aburrido escritorio

Una isla dinámica, un dock propio, un centro de control a pantalla completa y aplicaciones a juego para **KDE Plasma 6**.<br>
Creado por **Julian G**.

![KDE Plasma 6.3+](https://img.shields.io/badge/KDE_Plasma-6.3%2B-1d99f3?style=flat-square)
![Wayland](https://img.shields.io/badge/sesión-Wayland-5e5ce6?style=flat-square)
![Licencia GPL](https://img.shields.io/badge/licencia-GPL--2.0--or--later-30d158?style=flat-square)

## [⬇ Descargar instalador.sh](https://github.com/Yulian7G/IslaUI/releases/latest/download/instalador.sh)

[Instalar](#-instalar-en-3-pasos) · [Centro de control](#-centro-de-control) · [Qué trae](#-qué-trae) · [Así se ve](#-así-se-ve) · [Requisitos](#-requisitos) · [Desinstalar](#-desinstalar) · [Privacidad](#-privacidad)

<img src="docs/escritorio.jpg" alt="El escritorio de IslaUI con la isla, la barra, los widgets y el dock">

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

## 🎛️ Centro de control

<div align="center">
<img src="docs/centro-de-control.jpg" alt="El centro de control de IslaUI: notificaciones, widgets y controles a pantalla completa">
</div>

Se abre a pantalla completa, con el fondo desenfocado: las notificaciones a la izquierda, tus widgets al centro y los controles a la derecha.

- **A tu manera:** cambia de sitio los controles, elige si cada uno es círculo o píldora y coloca los widgets donde quieras; suelta uno sobre otro para hacer una pila.
- **Con vida:** cada control se posa en su sitio y cada icono hace su propio gesto.
- **Sin salir de él:** datos y clave de tu Wi‑Fi, redes ocultas, compartir internet, aparatos Bluetooth con su batería, salida de sonido, volumen por aplicación, luz nocturna y grabación de pantalla.
- **¿Prefieres el clásico?** En Configuración → IslaUI → Centro de control eliges entre el nuevo y la tarjeta bajo la barra, y puedes apagar las animaciones.

<div align="center">
<img src="docs/paneles.png" alt="Los paneles de Wi-Fi, Bluetooth y Sonido">
</div>

## ✨ Qué trae

### El escritorio

| | | |
|:---:|---|---|
| <img src="docs/iconos/isla.png" width="44" alt=""> | **Isla dinámica** | Música, avisos, temporizadores y copias de archivos en una píldora |
| <img src="docs/iconos/faro.png" width="44" alt=""> | **Faro** | El buscador de Isla: pulsa **Alt+Espacio** o empieza a escribir en el escritorio |
| <img src="docs/iconos/widgets.png" width="44" alt=""> | **Widgets** | Reloj, calendario, clima por horas y por semana, batería, música, fotos, reloj mundial, notas, accesos a apps, cuenta atrás, luna y más |
| <img src="docs/iconos/stage.png" width="44" alt=""> | **IslaStage y Mission Control** | Ordena tus ventanas y escritorios de un vistazo, y deja varias a la vista a la vez |
| <img src="docs/iconos/asistente.png" width="44" alt=""> | **Asistente** *(Beta)* | Le escribes y contesta en voz alta |

Además: un **dock propio** con rebote, ampliación, papelera y orden al arrastrar, y el mismo **cristal líquido** en la barra, los menús y las ventanas.

### Las aplicaciones de Isla

| | | |
|:---:|---|---|
| <img src="docs/iconos/musica.png" width="44" alt=""> | **Música** | Portadas, listas, favoritos, ecualizador y vista de CD, con controles en la isla |
| <img src="docs/iconos/archivos.png" width="44" alt=""> | **Archivos** | Pestañas, vista previa y terminal |
| <img src="docs/iconos/fotos.png" width="44" alt=""> | **Fotos** | Álbumes, videos, capturas y editor |
| <img src="docs/iconos/configuracion.png" width="44" alt=""> | **Configuración** | Los ajustes de Plasma y de IslaUI en una ventana de cristal |
| <img src="docs/iconos/terminal.png" width="44" alt=""> | **Terminal** | Pestañas, colores a elegir y cursor animado |
| <img src="docs/iconos/notas.png" width="44" alt=""> | **Notas** | Notas propias, o abre Google Keep u OneNote |
| <img src="docs/iconos/reloj.png" width="44" alt=""> | **Reloj** | Reloj mundial, alarmas, cronómetro y temporizadores. Las alarmas no encienden ni despiertan el equipo |

<details>
<summary><b>Más funciones y cómo usarlas</b></summary>

<br>

- **Capturas:** Win + Impr Pant. La imagen queda flotando: arrástrala, anótala, envíala o bórrala. Para copiar desde el editor hace falta `wl-clipboard`.
- **IslaDrop:** envía archivos a tu teléfono soltándolos sobre la píldora. Necesita KDE Connect en los dos.
- **Avisos de dispositivos:** al conectar o desconectar audífonos, bocinas, controles, mouse, teclado, o tu celular o laptop por KDE Connect, la píldora lo muestra con una animación y la batería. Se apagan en Configuración → Isla → Sistema.
- **Temporizadores:** escribe `timer 10`, `timer 90 s` o `timer 1 h` en Faro.
- **Portapapeles:** el botón junto a la búsqueda de Faro muestra el texto copiado.
- **Convertir con clic derecho**: imágenes a JPG o PNG y videos a MP4.
- **Respaldo de ajustes**: Configuración → IslaUI → Sistema.
- **Fondos propios:** un selector en Configuración → Fondo de pantalla. El mar animado puede ir fluido, en ahorro o quieto (Configuración → IslaUI → Rendimiento).
- **Unidades del clima:** °C y km/h o °F y millas, en Configuración → IslaUI → Escritorio.
- **Menú del escritorio**: clic derecho con accesos de IslaUI. Necesita el paquete de desarrollo de libplasma; sin él queda el menú de Plasma.
- **Iconos con vida**: los de las apps de IslaUI se animan al abrirlas, y las apps de KDE tienen iconos nuevos.
- **IslaStage:** Meta+Mayús+E o desde el Centro de control. Marca la casilla de una miniatura y esa ventana se queda junto a la que estás usando. Con varios monitores, elige en Configuración → IslaUI → Sistema si usa solo el de IslaUI o todos.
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

## 🖼️ Fondos propios

Hechos para IslaUI, en 4K. El mar también viene animado, oscuro o claro.

<div align="center">
<img src="docs/fondos.png" alt="Los fondos de IslaUI: islas de cristal, faro, auroras y más">
</div>

## 👀 Así se ve

| Faro, el buscador | Archivos |
|:---:|:---:|
| ![Faro, el buscador de Isla](docs/faro.jpg) | ![Archivos de Isla](docs/archivos.jpg) |
| **Pantalla de bloqueo** | **Apagar y reiniciar** |
| ![La pantalla de bloqueo con el reloj sobre el mar](docs/bloqueo.jpg) | ![La pantalla para apagar y reiniciar deslizando](docs/apagar.jpg) |

<div align="center">
<sub>Las imágenes del centro de control, sus paneles y la pantalla de bloqueo son vistas con datos de ejemplo.</sub>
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
| Debian 13 y Debian forky/sid | ✅ En uso por un colaborador (ThinkPad T480 y PC de escritorio) |
| Kubuntu 25.04+, KDE neon | 🧪 Admitido, sin probar |
| Arch y otras derivadas, openSUSE Tumbleweed | 🧪 Admitido, sin probar |
| Kinoite, Bazzite, SteamOS y otros inmutables | ❌ Todavía no |

> [!WARNING]
> IslaUI se ha usado en **muy pocos equipos**. Modifica tu escritorio: guarda una copia de lo importante antes de instalar.

### Rendimiento

El instalador recomienda un perfil: **Completo**, **Equilibrado** o **Ligero**. Cámbialo cuando quieras en **Configuración de Isla → IslaUI → Rendimiento**. La app de Música además se ajusta sola, y puedes elegirlo en su icono de la bandeja.

## 🧹 Desinstalar

Abre otra vez el instalador y pulsa **«Desinstalar IslaUI»**. Devuelve tu tema y el escritorio que tenías antes de colocar la barra (se pierden los cambios de paneles posteriores). Los paquetes instalados se quedan, y también tus notas y tus listas de Música, en `~/.local/share/islaui`.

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

- Cesar Morales ([@cesarmoralesb20005-ctrl](https://github.com/cesarmoralesb20005-ctrl)): varios monitores, pantallas de 1366×768, escaneo Wi-Fi, IslaDrop, iconos del escritorio, pantalla de bloqueo y la idea de los avisos de dispositivos.
- RhoBus: desinstalación sin pérdida de datos, tema GTK y voz opcional del asistente.
- KDE: el delfín del icono de Dolphin es de [Dolphin](https://invent.kde.org/system/dolphin) (LGPL-3.0; Alessandro Longo y Darshan Phaldesai).
- luis1558: descubrió y analizó los tirones del dock al ampliar los iconos.

## 📄 Licencia y marcas

[GPL-2.0-or-later](LICENSE). © 2026 Julian G.

Archivos y Terminal usan [pyte](https://github.com/selectel/pyte) (LGPL-3.0) y [wcwidth](https://github.com/jquast/wcwidth) (MIT); sus licencias están en `src/apps/archivos/vendor/licencias`.

IslaUI es un proyecto independiente, inspirado en el diseño de otros sistemas. No está afiliado ni respaldado por Apple, KDE, Fedora ni Google; sus nombres y marcas pertenecen a sus dueños.
