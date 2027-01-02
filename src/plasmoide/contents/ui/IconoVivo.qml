// Los iconos de las apps de Isla, por capas, para animarlos al abrir cada una.
// Quietos son el mismo dibujo que sus .svg; no gastan nada mientras no se mueven.
import QtQuick
import QtQuick.Shapes
import "capas.js" as Capas

Item {
    id: icono
    property string app: ""          // reloj, musica, notas, archivos, terminal, ajustes, galeria, buscar o una de KDE (capas.js)
    property bool temaIsla: false    // los de KDE solo se animan si el dock está usando los iconos de Isla
    readonly property bool deKde: Capas.KDE[app] !== undefined
    readonly property int lienzo: deKde ? 100 : app === "buscar" || app === "ajustes" ? 100 : app === "galeria" ? 512 : app === "musica" || app === "notas" ? 64 : 22
    readonly property real borde: app === "reloj" || deKde ? 0 : (lienzo === 512 ? 16 : lienzo === 64 ? 4 : lienzo === 100 ? 0 : 0.5)   // margen del dibujo que se recorta
    readonly property real u: Math.min(width, height) / (lienzo - 2 * borde)
    property real t: 1               // avance de la animación: 0 al abrir, 1 en reposo

    function animar() { paso.restart() }
    NumberAnimation { id: paso; target: icono; property: "t"; from: 0; to: 1; duration: icono.app === "archivos" ? 1150 : icono.app === "dolphin" ? 1900 : 1400 }

    // qué app de Isla es, según su identidad o la ruta de su .desktop ("" si no es ninguna)
    function cual(texto) {
        var m = String(texto).match(/org\.islaui\.(reloj|musica|notas|galeria)\b|(tahoe-files|terminal-isla|io\.github\.cristal\.settings)/)
        if (m) return m[1] || ({ "tahoe-files": "archivos", "terminal-isla": "terminal", "io.github.cristal.settings": "ajustes" })[m[2]]
        if (!temaIsla) return ""
        var k = String(texto).match(/\borg\.kde\.(discover|spectacle|konsole|dolphin|kate|kwrite|kcalc|kalk|gwenview)\b|\b(systemsettings)\b/)
        return !k ? "" : k[2] ? "sistema" : k[1] === "kcalc" || k[1] === "kalk" ? "calculadora" : k[1]
    }

    readonly property var capas: ({
        brillo100: "<defs><linearGradient id='islaLuz' x1='0' y1='0' x2='0' y2='1'><stop offset='0' stop-color='#ffffff' stop-opacity='0.16'/><stop offset='0.5' stop-color='#ffffff' stop-opacity='0'/></linearGradient><linearGradient id='islaFilo' x1='0' y1='0' x2='0' y2='1'><stop offset='0' stop-color='#ffffff' stop-opacity='0.62'/><stop offset='0.4' stop-color='#ffffff' stop-opacity='0.1'/><stop offset='0.7' stop-color='#ffffff' stop-opacity='0.06'/><stop offset='1' stop-color='#ffffff' stop-opacity='0.34'/></linearGradient></defs><path d='M42.803 0.000L57.197 0.000C69.522 0.000 75.685 0.000 82.318 2.098C89.561 4.734 95.266 10.439 97.902 17.682C100.000 24.315 100.000 30.478 100.000 42.803L100.000 57.197C100.000 69.522 100.000 75.685 97.902 82.318C95.266 89.561 89.561 95.266 82.318 97.902C75.685 100.000 69.522 100.000 57.197 100.000L42.803 100.000C30.478 100.000 24.315 100.000 17.682 97.902C10.439 95.266 4.734 89.561 2.098 82.318C0.000 75.685 0.000 69.522 0.000 57.197L0.000 42.803C0.000 30.478 0.000 24.315 2.098 17.682C4.734 10.439 10.439 4.734 17.682 2.098C24.315 0.000 30.478 0.000 42.803 0.000Z' fill='url(#islaLuz)'/><path d='M42.903 0.700L57.097 0.700C69.249 0.700 75.325 0.700 81.866 2.768C89.007 5.367 94.633 10.993 97.232 18.134C99.300 24.675 99.300 30.751 99.300 42.903L99.300 57.097C99.300 69.249 99.300 75.325 97.232 81.866C94.633 89.007 89.007 94.633 81.866 97.232C75.325 99.300 69.249 99.300 57.097 99.300L42.903 99.300C30.751 99.300 24.675 99.300 18.134 97.232C10.993 94.633 5.367 89.007 2.768 81.866C0.700 75.325 0.700 69.249 0.700 57.097L0.700 42.903C0.700 30.751 0.700 24.675 2.768 18.134C5.367 10.993 10.993 5.367 18.134 2.768C24.675 0.700 30.751 0.700 42.903 0.700Z' fill='none' stroke='url(#islaFilo)' stroke-width='1.400'/>",
        brillo512: "<defs><linearGradient id='islaLuz' x1='0' y1='0' x2='0' y2='1'><stop offset='0' stop-color='#ffffff' stop-opacity='0.16'/><stop offset='0.5' stop-color='#ffffff' stop-opacity='0'/></linearGradient><linearGradient id='islaFilo' x1='0' y1='0' x2='0' y2='1'><stop offset='0' stop-color='#ffffff' stop-opacity='0.62'/><stop offset='0.4' stop-color='#ffffff' stop-opacity='0.1'/><stop offset='0.7' stop-color='#ffffff' stop-opacity='0.06'/><stop offset='1' stop-color='#ffffff' stop-opacity='0.34'/></linearGradient></defs><path d='M221.453 16.000L290.547 16.000C349.707 16.000 379.286 16.000 411.127 26.068C445.892 38.722 473.278 66.108 485.932 100.873C496.000 132.714 496.000 162.293 496.000 221.453L496.000 290.547C496.000 349.707 496.000 379.286 485.932 411.127C473.278 445.892 445.892 473.278 411.127 485.932C379.286 496.000 349.707 496.000 290.547 496.000L221.453 496.000C162.293 496.000 132.714 496.000 100.873 485.932C66.108 473.278 38.722 445.892 26.068 411.127C16.000 379.286 16.000 349.707 16.000 290.547L16.000 221.453C16.000 162.293 16.000 132.714 26.068 100.873C38.722 66.108 66.108 38.722 100.873 26.068C132.714 16.000 162.293 16.000 221.453 16.000Z' fill='url(#islaLuz)'/><path d='M221.936 19.360L290.064 19.360C348.395 19.360 377.560 19.360 408.955 29.287C443.234 41.764 470.236 68.766 482.713 103.045C492.640 134.440 492.640 163.605 492.640 221.936L492.640 290.064C492.640 348.395 492.640 377.560 482.713 408.955C470.236 443.234 443.234 470.236 408.955 482.713C377.560 492.640 348.395 492.640 290.064 492.640L221.936 492.640C163.605 492.640 134.440 492.640 103.045 482.713C68.766 470.236 41.764 443.234 29.287 408.955C19.360 377.560 19.360 348.395 19.360 290.064L19.360 221.936C19.360 163.605 19.360 134.440 29.287 103.045C41.764 68.766 68.766 41.764 103.045 29.287C134.440 19.360 163.605 19.360 221.936 19.360Z' fill='none' stroke='url(#islaFilo)' stroke-width='6.720'/>",
        galFondo: "<defs><linearGradient id='s' x1='0' y1='0' x2='0' y2='1'><stop offset='0' stop-color='#2f8cff'/><stop offset='1' stop-color='#a6e6ff'/></linearGradient></defs><path d='M221.453 16.000L290.547 16.000C349.707 16.000 379.286 16.000 411.127 26.068C445.892 38.722 473.278 66.108 485.932 100.873C496.000 132.714 496.000 162.293 496.000 221.453L496.000 290.547C496.000 349.707 496.000 379.286 485.932 411.127C473.278 445.892 445.892 473.278 411.127 485.932C379.286 496.000 349.707 496.000 290.547 496.000L221.453 496.000C162.293 496.000 132.714 496.000 100.873 485.932C66.108 473.278 38.722 445.892 26.068 411.127C16.000 379.286 16.000 349.707 16.000 290.547L16.000 221.453C16.000 162.293 16.000 132.714 26.068 100.873C38.722 66.108 66.108 38.722 100.873 26.068C132.714 16.000 162.293 16.000 221.453 16.000Z' fill='url(#s)'/>",
        galNoche: "<path d='M221.453 16.000L290.547 16.000C349.707 16.000 379.286 16.000 411.127 26.068C445.892 38.722 473.278 66.108 485.932 100.873C496.000 132.714 496.000 162.293 496.000 221.453L496.000 290.547C496.000 349.707 496.000 379.286 485.932 411.127C473.278 445.892 445.892 473.278 411.127 485.932C379.286 496.000 349.707 496.000 290.547 496.000L221.453 496.000C162.293 496.000 132.714 496.000 100.873 485.932C66.108 473.278 38.722 445.892 26.068 411.127C16.000 379.286 16.000 349.707 16.000 290.547L16.000 221.453C16.000 162.293 16.000 132.714 26.068 100.873C38.722 66.108 66.108 38.722 100.873 26.068C132.714 16.000 162.293 16.000 221.453 16.000Z' fill='#16245c'/>",
        galSol: "<circle cx='356' cy='152' r='58' fill='#ffd60a'/>",
        galAtras: "<path d='M16 331.86L270 250Q292 236 314 250L496 331.86L496.000 290.547C496.000 349.707 496.000 379.286 485.932 411.127C473.278 445.892 445.892 473.278 411.127 485.932C379.286 496.000 349.707 496.000 290.547 496.000L221.453 496.000C162.293 496.000 132.714 496.000 100.873 485.932C66.108 473.278 38.722 445.892 26.068 411.127C16.000 379.286 16.000 349.707 16.000 290.547Z' fill='#2a8f63'/>",
        galFrente: "<defs><linearGradient id='m' x1='0' y1='0' x2='0' y2='1'><stop offset='0' stop-color='#43cf7a'/><stop offset='1' stop-color='#1f9d57'/></linearGradient></defs><path d='M16 331.86L150 206Q180 178 210 206L350 344Q372 362 394 346L426 320Q444 308 462 320L496 346L496 331.86L496.000 290.547C496.000 349.707 496.000 379.286 485.932 411.127C473.278 445.892 445.892 473.278 411.127 485.932C379.286 496.000 349.707 496.000 290.547 496.000L221.453 496.000C162.293 496.000 132.714 496.000 100.873 485.932C66.108 473.278 38.722 445.892 26.068 411.127C16.000 379.286 16.000 349.707 16.000 290.547Z' fill='url(#m)'/>",
        buscFondo: "<defs><linearGradient id='f' x1='0' y1='0' x2='1' y2='1'><stop offset='0' stop-color='#6a5cff' stop-opacity='1'/><stop offset='0.55' stop-color='#c24fd8' stop-opacity='1'/><stop offset='1' stop-color='#ff7a59' stop-opacity='1'/></linearGradient><linearGradient id='v' x1='0' y1='0' x2='1' y2='1'><stop offset='0' stop-color='#ffffff' stop-opacity='0.75'/><stop offset='0.45' stop-color='#ffffff' stop-opacity='0.14'/><stop offset='1' stop-color='#ffffff' stop-opacity='0.42'/></linearGradient><linearGradient id='m' x1='0' y1='0' x2='1' y2='1'><stop offset='0' stop-color='#ffffff' stop-opacity='1'/><stop offset='1' stop-color='#e6dcff' stop-opacity='1'/></linearGradient></defs><path d='M42.803 0.000L57.197 0.000C69.522 0.000 75.685 0.000 82.318 2.098C89.561 4.734 95.266 10.439 97.902 17.682C100.000 24.315 100.000 30.478 100.000 42.803L100.000 57.197C100.000 69.522 100.000 75.685 97.902 82.318C95.266 89.561 89.561 95.266 82.318 97.902C75.685 100.000 69.522 100.000 57.197 100.000L42.803 100.000C30.478 100.000 24.315 100.000 17.682 97.902C10.439 95.266 4.734 89.561 2.098 82.318C0.000 75.685 0.000 69.522 0.000 57.197L0.000 42.803C0.000 30.478 0.000 24.315 2.098 17.682C4.734 10.439 10.439 4.734 17.682 2.098C24.315 0.000 30.478 0.000 42.803 0.000Z' fill='url(#f)'/>",
        buscLupa: "<defs><linearGradient id='f' x1='0' y1='0' x2='1' y2='1'><stop offset='0' stop-color='#6a5cff' stop-opacity='1'/><stop offset='0.55' stop-color='#c24fd8' stop-opacity='1'/><stop offset='1' stop-color='#ff7a59' stop-opacity='1'/></linearGradient><linearGradient id='v' x1='0' y1='0' x2='1' y2='1'><stop offset='0' stop-color='#ffffff' stop-opacity='0.75'/><stop offset='0.45' stop-color='#ffffff' stop-opacity='0.14'/><stop offset='1' stop-color='#ffffff' stop-opacity='0.42'/></linearGradient><linearGradient id='m' x1='0' y1='0' x2='1' y2='1'><stop offset='0' stop-color='#ffffff' stop-opacity='1'/><stop offset='1' stop-color='#e6dcff' stop-opacity='1'/></linearGradient></defs><path d='M59.500 59.500L76 76' stroke='url(#m)' stroke-width='11' stroke-linecap='round' fill='none'/><circle cx='43' cy='43' r='23' fill='url(#v)' stroke='#fff' stroke-width='4'/><path d='M29 39Q32 29 43 27' stroke='#fff' stroke-width='3' stroke-linecap='round' fill='none' opacity='.9'/>",
        brillo64: "<defs><linearGradient id='islaLuz' x1='0' y1='0' x2='0' y2='1'><stop offset='0' stop-color='#ffffff' stop-opacity='0.16'/><stop offset='0.5' stop-color='#ffffff' stop-opacity='0'/></linearGradient><linearGradient id='islaFilo' x1='0' y1='0' x2='0' y2='1'><stop offset='0' stop-color='#ffffff' stop-opacity='0.62'/><stop offset='0.4' stop-color='#ffffff' stop-opacity='0.1'/><stop offset='0.7' stop-color='#ffffff' stop-opacity='0.06'/><stop offset='1' stop-color='#ffffff' stop-opacity='0.34'/></linearGradient></defs><path d='M27.969 4.000L36.031 4.000C42.932 4.000 46.383 4.000 50.098 5.175C54.154 6.651 57.349 9.846 58.825 13.902C60.000 17.617 60.000 21.068 60.000 27.969L60.000 36.031C60.000 42.932 60.000 46.383 58.825 50.098C57.349 54.154 54.154 57.349 50.098 58.825C46.383 60.000 42.932 60.000 36.031 60.000L27.969 60.000C21.068 60.000 17.617 60.000 13.902 58.825C9.846 57.349 6.651 54.154 5.175 50.098C4.000 46.383 4.000 42.932 4.000 36.031L4.000 27.969C4.000 21.068 4.000 17.617 5.175 13.902C6.651 9.846 9.846 6.651 13.902 5.175C17.617 4.000 21.068 4.000 27.969 4.000Z' fill='url(#islaLuz)'/><path d='M28.026 4.392L35.974 4.392C42.779 4.392 46.182 4.392 49.845 5.550C53.844 7.006 56.994 10.156 58.450 14.155C59.608 17.818 59.608 21.221 59.608 28.026L59.608 35.974C59.608 42.779 59.608 46.182 58.450 49.845C56.994 53.844 53.844 56.994 49.845 58.450C46.182 59.608 42.779 59.608 35.974 59.608L28.026 59.608C21.221 59.608 17.818 59.608 14.155 58.450C10.156 56.994 7.006 53.844 5.550 49.845C4.392 46.182 4.392 42.779 4.392 35.974L4.392 28.026C4.392 21.221 4.392 17.818 5.550 14.155C7.006 10.156 10.156 7.006 14.155 5.550C17.818 4.392 21.221 4.392 28.026 4.392Z' fill='none' stroke='url(#islaFilo)' stroke-width='0.784'/>",
        brillo22: "<defs><linearGradient id='islaLuz' x1='0' y1='0' x2='0' y2='1'><stop offset='0' stop-color='#ffffff' stop-opacity='0.16'/><stop offset='0.5' stop-color='#ffffff' stop-opacity='0'/></linearGradient><linearGradient id='islaFilo' x1='0' y1='0' x2='0' y2='1'><stop offset='0' stop-color='#ffffff' stop-opacity='0.62'/><stop offset='0.4' stop-color='#ffffff' stop-opacity='0.1'/><stop offset='0.7' stop-color='#ffffff' stop-opacity='0.06'/><stop offset='1' stop-color='#ffffff' stop-opacity='0.34'/></linearGradient></defs><path d='M9.489 0.500L12.511 0.500C15.100 0.500 16.394 0.500 17.787 0.940C19.308 1.494 20.506 2.692 21.060 4.213C21.500 5.606 21.500 6.900 21.500 9.489L21.500 12.511C21.500 15.100 21.500 16.394 21.060 17.787C20.506 19.308 19.308 20.506 17.787 21.060C16.394 21.500 15.100 21.500 12.511 21.500L9.489 21.500C6.900 21.500 5.606 21.500 4.213 21.060C2.692 20.506 1.494 19.308 0.940 17.787C0.500 16.394 0.500 15.100 0.500 12.511L0.500 9.489C0.500 6.900 0.500 5.606 0.940 4.213C1.494 2.692 2.692 1.494 4.213 0.940C5.606 0.500 6.900 0.500 9.489 0.500Z' fill='url(#islaLuz)'/><path d='M9.510 0.647L12.490 0.647C15.042 0.647 16.318 0.647 17.692 1.081C19.191 1.627 20.373 2.809 20.919 4.308C21.353 5.682 21.353 6.958 21.353 9.510L21.353 12.490C21.353 15.042 21.353 16.318 20.919 17.692C20.373 19.191 19.191 20.373 17.692 20.919C16.318 21.353 15.042 21.353 12.490 21.353L9.510 21.353C6.958 21.353 5.682 21.353 4.308 20.919C2.809 20.373 1.627 19.191 1.081 17.692C0.647 16.318 0.647 15.042 0.647 12.490L0.647 9.510C0.647 6.958 0.647 5.682 1.081 4.308C1.627 2.809 2.809 1.627 4.308 1.081C5.682 0.647 6.958 0.647 9.510 0.647Z' fill='none' stroke='url(#islaFilo)' stroke-width='0.294'/>",
        musicaFondo: "<defs><linearGradient id='t' x1='0' y1='0' x2='0' y2='1'><stop offset='0' stop-color='#ff6b81'/><stop offset='1' stop-color='#fa2d55'/></linearGradient></defs><path d='M27.969 4.000L36.031 4.000C42.932 4.000 46.383 4.000 50.098 5.175C54.154 6.651 57.349 9.846 58.825 13.902C60.000 17.617 60.000 21.068 60.000 27.969L60.000 36.031C60.000 42.932 60.000 46.383 58.825 50.098C57.349 54.154 54.154 57.349 50.098 58.825C46.383 60.000 42.932 60.000 36.031 60.000L27.969 60.000C21.068 60.000 17.617 60.000 13.902 58.825C9.846 57.349 6.651 54.154 5.175 50.098C4.000 46.383 4.000 42.932 4.000 36.031L4.000 27.969C4.000 21.068 4.000 17.617 5.175 13.902C6.651 9.846 9.846 6.651 13.902 5.175C17.617 4.000 21.068 4.000 27.969 4.000Z' fill='url(#t)'/>",
        musicaNota: "<path fill='#fff' d='M26 18.5 46 14v27.5a6.5 5.6 0 1 1-3-4.7V23.2l-14 3.2v19.1a6.5 5.6 0 1 1-3-4.7z'/>",
        notasFondo: "<defs><linearGradient id='t' x1='0' y1='0' x2='0' y2='1'><stop offset='0' stop-color='#ffe066'/><stop offset='1' stop-color='#ffb800'/></linearGradient></defs><path d='M27.969 4.000L36.031 4.000C42.932 4.000 46.383 4.000 50.098 5.175C54.154 6.651 57.349 9.846 58.825 13.902C60.000 17.617 60.000 21.068 60.000 27.969L60.000 36.031C60.000 42.932 60.000 46.383 58.825 50.098C57.349 54.154 54.154 57.349 50.098 58.825C46.383 60.000 42.932 60.000 36.031 60.000L27.969 60.000C21.068 60.000 17.617 60.000 13.902 58.825C9.846 57.349 6.651 54.154 5.175 50.098C4.000 46.383 4.000 42.932 4.000 36.031L4.000 27.969C4.000 21.068 4.000 17.617 5.175 13.902C6.651 9.846 9.846 6.651 13.902 5.175C17.617 4.000 21.068 4.000 27.969 4.000Z' fill='url(#t)'/><rect x='13' y='13' width='38' height='38' rx='7' fill='#fffdf4'/>",
        archFondo: "<defs><linearGradient id='t' x1='0' y1='0' x2='0' y2='1'><stop offset='0' stop-color='#6fd3ff'/><stop offset='1' stop-color='#2f6bf0'/></linearGradient></defs><path d='M9.489 0.500L12.511 0.500C15.100 0.500 16.394 0.500 17.787 0.940C19.308 1.494 20.506 2.692 21.060 4.213C21.500 5.606 21.500 6.900 21.500 9.489L21.500 12.511C21.500 15.100 21.500 16.394 21.060 17.787C20.506 19.308 19.308 20.506 17.787 21.060C16.394 21.500 15.100 21.500 12.511 21.500L9.489 21.500C6.900 21.500 5.606 21.500 4.213 21.060C2.692 20.506 1.494 19.308 0.940 17.787C0.500 16.394 0.500 15.100 0.500 12.511L0.500 9.489C0.500 6.900 0.500 5.606 0.940 4.213C1.494 2.692 2.692 1.494 4.213 0.940C5.606 0.500 6.900 0.500 9.489 0.500Z' fill='url(#t)'/>",
        archDetras: "<path d='M4.2 7.1Q4.2 5.6 5.7 5.6H8.5Q9.2 5.6 9.7 6.1L10.7 7.1H16.3Q17.8 7.1 17.8 8.6V10H4.2Z' fill='#fff' fill-opacity='.6'/>",
        archFrente: "<rect x='4.2' y='8.8' width='13.6' height='7.8' rx='1.6' fill='#fff'/>",
        termFondo: "<defs><linearGradient id='t' x1='0' y1='0' x2='0' y2='1'><stop offset='0' stop-color='#3b4054'/><stop offset='1' stop-color='#14161f'/></linearGradient></defs><path d='M9.489 0.500L12.511 0.500C15.100 0.500 16.394 0.500 17.787 0.940C19.308 1.494 20.506 2.692 21.060 4.213C21.500 5.606 21.500 6.900 21.500 9.489L21.500 12.511C21.500 15.100 21.500 16.394 21.060 17.787C20.506 19.308 19.308 20.506 17.787 21.060C16.394 21.500 15.100 21.500 12.511 21.500L9.489 21.500C6.900 21.500 5.606 21.500 4.213 21.060C2.692 20.506 1.494 19.308 0.940 17.787C0.500 16.394 0.500 15.100 0.500 12.511L0.500 9.489C0.500 6.900 0.500 5.606 0.940 4.213C1.494 2.692 2.692 1.494 4.213 0.940C5.606 0.500 6.900 0.500 9.489 0.500Z' fill='url(#t)'/>",
        termFlecha: "<defs><linearGradient id='p' x1='0' y1='0' x2='1' y2='1'><stop offset='0' stop-color='#5ee7ff'/><stop offset='.55' stop-color='#4f86ff'/><stop offset='1' stop-color='#b35cf0'/></linearGradient></defs><path d='M5.2 6.8L9.6 10.6L5.2 14.4' fill='none' stroke='url(#p)' stroke-width='2.1' stroke-linecap='round' stroke-linejoin='round'/>",
        confFondo: "<defs><linearGradient id='f' x1='0' y1='0' x2='0' y2='1'><stop offset='0' stop-color='#5b606b' stop-opacity='1'/><stop offset='1' stop-color='#24262c' stop-opacity='1'/></linearGradient><linearGradient id='m' gradientUnits='userSpaceOnUse' x1='16' y1='16' x2='84' y2='84'><stop offset='0' stop-color='#f7f9fc' stop-opacity='1'/><stop offset='0.5' stop-color='#b9c0cc' stop-opacity='1'/><stop offset='1' stop-color='#e4e8ef' stop-opacity='1'/></linearGradient></defs><path d='M42.803 0.000L57.197 0.000C69.522 0.000 75.685 0.000 82.318 2.098C89.561 4.734 95.266 10.439 97.902 17.682C100.000 24.315 100.000 30.478 100.000 42.803L100.000 57.197C100.000 69.522 100.000 75.685 97.902 82.318C95.266 89.561 89.561 95.266 82.318 97.902C75.685 100.000 69.522 100.000 57.197 100.000L42.803 100.000C30.478 100.000 24.315 100.000 17.682 97.902C10.439 95.266 4.734 89.561 2.098 82.318C0.000 75.685 0.000 69.522 0.000 57.197L0.000 42.803C0.000 30.478 0.000 24.315 2.098 17.682C4.734 10.439 10.439 4.734 17.682 2.098C24.315 0.000 30.478 0.000 42.803 0.000Z' fill='url(#f)'/>",
        confEngrane: "<defs><linearGradient id='f' x1='0' y1='0' x2='0' y2='1'><stop offset='0' stop-color='#5b606b' stop-opacity='1'/><stop offset='1' stop-color='#24262c' stop-opacity='1'/></linearGradient><linearGradient id='m' gradientUnits='userSpaceOnUse' x1='16' y1='16' x2='84' y2='84'><stop offset='0' stop-color='#f7f9fc' stop-opacity='1'/><stop offset='0.5' stop-color='#b9c0cc' stop-opacity='1'/><stop offset='1' stop-color='#e4e8ef' stop-opacity='1'/></linearGradient></defs><path d='M77.00 50.00L83.91 52.49L83.02 58.11L75.68 58.34L73.38 63.50L78.12 69.11L74.54 73.53L68.07 70.06L63.50 73.38L64.80 80.61L59.49 82.65L55.61 76.41L50.00 77.00L47.51 83.91L41.89 83.02L41.66 75.68L36.50 73.38L30.89 78.12L26.47 74.54L29.94 68.07L26.62 63.50L19.39 64.80L17.35 59.49L23.59 55.61L23.00 50.00L16.09 47.51L16.98 41.89L24.32 41.66L26.62 36.50L21.88 30.89L25.46 26.47L31.93 29.94L36.50 26.62L35.20 19.39L40.51 17.35L44.39 23.59L50.00 23.00L52.49 16.09L58.11 16.98L58.34 24.32L63.50 26.62L69.11 21.88L73.53 25.46L70.06 31.93L73.38 36.50L80.61 35.20L82.65 40.51L76.41 44.39ZM31 50a19 19 0 1 0 38 0a19 19 0 1 0 -38 0Z' fill='url(#m)' fill-rule='evenodd'/><path d='M50 50L50.00 29.00' stroke='url(#m)' stroke-width='5'/><path d='M50 50L68.19 60.50' stroke='url(#m)' stroke-width='5'/><path d='M50 50L31.81 60.50' stroke='url(#m)' stroke-width='5'/><circle cx='50' cy='50' r='6.500' fill='url(#m)'/>"
    })
    function tramo(a, b) { return Math.max(0, Math.min(1, (t - a) / (b - a))) }
    function suave(x) { return x * x * (3 - 2 * x) }
    // llega pasándose un poco y se asienta
    function salta(x) { var y = x - 1; return x <= 0 ? 0 : 1 + 2.7 * y * y * y + 1.7 * y * y }
    readonly property bool moviendo: t > 0 && t < 1      // lo que solo existe durante la animación

    component Nota: Item {           // una corchea suelta (lienzo de 64)
        property color tinta: "#ffffff"
        Rectangle { x: 0; y: 6 * icono.u; width: 5 * icono.u; height: 4 * icono.u; radius: height / 2; color: parent.tinta; antialiasing: true }
        Rectangle { x: 3.8 * icono.u; y: -1 * icono.u; width: 1.4 * icono.u; height: 9 * icono.u; color: parent.tinta; antialiasing: true }
        Rectangle { x: 4 * icono.u; y: -1 * icono.u; width: 4 * icono.u; height: 2.2 * icono.u; radius: height / 2; color: parent.tinta; rotation: 25; antialiasing: true }
    }

    component Capa: Image {
        property string nombre: ""
        property int lado: 22
        anchors.fill: parent
        sourceSize: Qt.size(160, 160)
        smooth: true; mipmap: true
        source: "data:image/svg+xml;utf8," + encodeURIComponent("<svg xmlns='http://www.w3.org/2000/svg' viewBox='0 0 " + lado + " " + lado + "' width='160' height='160'>" + icono.capas[nombre] + "</svg>")
    }

    component Pieza: Image {      // una pieza de un icono de KDE
        property string app: ""
        property string nombre: ""
        anchors.fill: parent
        sourceSize: Qt.size(160, 160)
        smooth: true; mipmap: true
        source: "data:image/svg+xml;utf8," + encodeURIComponent("<svg xmlns='http://www.w3.org/2000/svg' viewBox='" + Capas.KDE[app].caja + "' width='160' height='160'>" + Capas.KDE[app].defs + Capas.KDE[app].piezas[nombre] + "</svg>")
    }

    Loader {
        anchors { fill: parent; margins: -icono.borde * icono.u }
        sourceComponent: ({ discover: discover, spectacle: spectacle, konsole: konsole, dolphin: dolphin, kate: kate, kwrite: kwrite,
                            calculadora: calculadora, gwenview: gwenview, sistema: sistema, reloj: reloj, musica: musica, notas: notas, archivos: archivos, terminal: terminal, ajustes: ajustes, galeria: galeria, buscar: buscar })[icono.app]
    }

    // las agujas dan una vuelta y al final suena como un despertador
    Component {
        id: reloj
        Item {
            id: despertador
            readonly property real suena: icono.tramo(0.56, 0.96)
            readonly property real fuerza: Math.sin(Math.PI * suena)
            readonly property real v: width / 56
            RelojVivo {
                anchors.fill: parent
                giro: icono.suave(icono.tramo(0, 0.62))
                rotation: Math.sin(despertador.suena * 14 * Math.PI) * 11 * despertador.fuerza
                scale: 1 + 0.06 * despertador.fuerza
            }
            Repeater {
                model: [{ x: 3, y: 9, g: -55 }, { x: 9, y: 2.5, g: -35 }, { x: 47, y: 2.5, g: 35 }, { x: 53, y: 9, g: 55 }]
                Rectangle {
                    required property var modelData
                    required property int index
                    visible: despertador.fuerza > 0.05
                    opacity: despertador.fuerza * (Math.floor(despertador.suena * 12 + index) % 2 === 0 ? 1 : 0.45)
                    x: (modelData.x - 1.3) * despertador.v; y: (modelData.y - 3.5) * despertador.v
                    width: 2.6 * despertador.v; height: 7 * despertador.v; radius: width / 2
                    rotation: modelData.g
                    color: "#ffd60a"
                    antialiasing: true
                }
            }
        }
    }

    // sale un disco girando, la nota baila encima y van volando otras notas
    Component {
        id: musica
        Item {
            id: fiesta
            readonly property real disco: icono.salta(icono.tramo(0, 0.24)) - icono.suave(icono.tramo(0.8, 1))
            Capa { nombre: "musicaFondo"; lado: 64 }
            Item {
                visible: fiesta.disco > 0.02
                x: (32 - 23) * icono.u; y: x
                width: 46 * icono.u; height: width
                scale: fiesta.disco
                rotation: icono.t * 900
                Rectangle { anchors.fill: parent; radius: width / 2; color: "#17161c"; antialiasing: true }
                Repeater {
                    model: [0.82, 0.64]
                    Rectangle {
                        required property real modelData
                        anchors.centerIn: parent; width: parent.width * modelData; height: width; radius: width / 2
                        color: "transparent"; border.width: 0.6 * icono.u; border.color: "#46434f"; antialiasing: true
                    }
                }
                Rectangle { anchors.centerIn: parent; width: 20 * icono.u; height: width; radius: width / 2; color: "#ffd60a"; antialiasing: true }
                Rectangle { x: 21.5 * icono.u; y: 3 * icono.u; width: 3 * icono.u; height: 9 * icono.u; radius: width / 2; color: "#66ffffff"; antialiasing: true }
            }
            Capa {
                id: notaBaila
                nombre: "musicaNota"; lado: 64
                readonly property real baile: Math.abs(Math.sin(icono.t * 4 * Math.PI)) * Math.sin(Math.PI * icono.t)
                transform: Translate { y: -notaBaila.baile * 5 * icono.u }
                scale: 1 - 0.2 * Math.max(0, Math.min(1, fiesta.disco))
                rotation: Math.sin(icono.t * 6 * Math.PI) * 12 * (icono.moviendo ? 1 - icono.t : 0)
            }
            Repeater {
                model: [{ x: 12, dx: -7, sale: 0.16, tinta: "#ffffff" }, { x: 46, dx: 8, sale: 0.3, tinta: "#fff3a0" }, { x: 40, dx: -4, sale: 0.46, tinta: "#ffffff" }, { x: 16, dx: 5, sale: 0.56, tinta: "#fff3a0" }]
                Nota {
                    required property var modelData
                    readonly property real vuelo: icono.tramo(modelData.sale, modelData.sale + 0.4)
                    visible: vuelo > 0 && vuelo < 1
                    opacity: Math.min(1, 3 * Math.sin(Math.PI * vuelo))
                    x: (modelData.x + modelData.dx * vuelo + 3 * Math.sin(vuelo * 3 * Math.PI)) * icono.u
                    y: (38 - 32 * vuelo) * icono.u
                    tinta: modelData.tinta
                }
            }
            Capa { nombre: "brillo64"; lado: 64 }
        }
    }

    // un lápiz escribe los renglones uno tras otro y al final cae una palomita
    Component {
        id: notas
        Item {
            id: hojaNota
            readonly property var largos: [24, 24, 15]
            function hecho(i) { return icono.t >= 1 ? 1 : icono.tramo(0.06 + i * 0.2, 0.24 + i * 0.2) }
            Capa { nombre: "notasFondo"; lado: 64 }
            Repeater {
                model: 3
                Rectangle {
                    required property int index
                    readonly property real va: hojaNota.hecho(index)
                    visible: va > 0
                    x: 18.4 * icono.u; y: (22.4 + index * 8) * icono.u
                    width: (3.2 + hojaNota.largos[index] * va) * icono.u; height: 3.2 * icono.u
                    radius: height / 2
                    color: "#8a7a45"
                    antialiasing: true
                }
            }
            Capa { nombre: "brillo64"; lado: 64 }
            Item {   // el lápiz: su punta va al final del renglón que se está escribiendo
                id: lapiz
                readonly property int en: icono.t < 0.26 ? 0 : icono.t < 0.46 ? 1 : 2
                readonly property real va: hojaNota.hecho(en)
                visible: icono.moviendo && icono.t < 0.8
                opacity: Math.min(1, icono.t / 0.06) * (1 - icono.tramo(0.68, 0.8))
                x: (21.6 + hojaNota.largos[en] * va + 8 * icono.tramo(0.66, 0.8)) * icono.u
                y: (24 + en * 8 - 8 * icono.tramo(0.66, 0.8) + Math.sin(icono.t * 44 * Math.PI) * 0.9) * icono.u
                rotation: 38
                Rectangle { x: -1.9 * icono.u; y: -4.6 * icono.u; width: 3.8 * icono.u; height: width; rotation: 45; color: "#f2c894"; antialiasing: true }
                Rectangle { x: -0.8 * icono.u; y: -1.6 * icono.u; width: 1.6 * icono.u; height: width; radius: width / 2; color: "#3a3226"; antialiasing: true }
                Rectangle { x: -3 * icono.u; y: -21 * icono.u; width: 6 * icono.u; height: 17 * icono.u; color: "#ff7a45"; antialiasing: true }
                Rectangle { x: -3 * icono.u; y: -25 * icono.u; width: 6 * icono.u; height: 4.4 * icono.u; radius: 1.6 * icono.u; color: "#ff6b9a"; antialiasing: true }
                Rectangle { x: -3 * icono.u; y: -21.4 * icono.u; width: 6 * icono.u; height: 1.8 * icono.u; color: "#d9dde6"; antialiasing: true }
            }
            Rectangle {   // palomita
                readonly property real sale: icono.salta(icono.tramo(0.7, 0.86)) - icono.suave(icono.tramo(0.92, 1))
                visible: icono.moviendo && sale > 0.02
                x: 36 * icono.u; y: 36 * icono.u
                width: 20 * icono.u; height: width; radius: width / 2
                scale: sale
                color: "#30c35b"; border.width: 1.6 * icono.u; border.color: "#ffffff"
                antialiasing: true
                Rectangle { x: 5 * icono.u; y: 10 * icono.u; width: 6 * icono.u; height: 2.6 * icono.u; radius: height / 2; color: "#ffffff"; rotation: 45; antialiasing: true }
                Rectangle { x: 7.4 * icono.u; y: 8.6 * icono.u; width: 10 * icono.u; height: 2.6 * icono.u; radius: height / 2; color: "#ffffff"; rotation: -50; antialiasing: true }
            }
        }
    }

    // la carpeta toma impulso, lanza tres hojas en abanico, las recoge y rebota al cerrarse
    Component {
        id: archivos
        Item {
            id: carpeta
            readonly property real abre: icono.suave(icono.tramo(0.1, 0.3)) - icono.suave(icono.tramo(0.7, 0.84))
            // aplastón: uno al tomar impulso y otro, más corto, cuando las hojas caen dentro
            readonly property real golpe: Math.sin(Math.PI * icono.tramo(0, 0.2)) + 0.75 * Math.sin(Math.PI * icono.tramo(0.8, 1))
            transform: Scale {
                origin.x: 11 * icono.u; origin.y: 16.6 * icono.u
                xScale: 1 + 0.12 * carpeta.golpe; yScale: 1 - 0.14 * carpeta.golpe
            }
            Capa { nombre: "archFondo" }
            Capa { nombre: "archDetras" }
            // el interior de la carpeta, que se ve al abrirla
            Rectangle {
                visible: carpeta.abre > 0.01
                x: 4.2 * icono.u; y: 9.2 * icono.u; width: 13.6 * icono.u; height: 7.4 * icono.u
                radius: 1.6 * icono.u
                color: "#a9d2fb"
                antialiasing: true
            }
            Repeater {
                model: [{ lado: -1, tinta: "#ffd60a", sale: 0.16 }, { lado: 1, tinta: "#43cf7a", sale: 0.2 }, { lado: 0, tinta: "#ff6b81", sale: 0.24 }]
                Rectangle {
                    id: hoja
                    required property var modelData
                    // sube pasándose un poco (rebote) y baja acelerando
                    readonly property real subida: icono.tramo(modelData.sale, modelData.sale + 0.26) - 1
                    readonly property real fuera: icono.t <= modelData.sale ? 0
                        : (1 + 2.7 * subida * subida * subida + 1.7 * subida * subida) - Math.pow(icono.tramo(0.62, 0.8), 2)
                    visible: fuera > 0.02
                    x: (8.5 + modelData.lado * 3.6 * fuera) * icono.u
                    y: (9.4 - (modelData.lado === 0 ? 4.8 : 3.4) * fuera) * icono.u
                    width: 5 * icono.u; height: 6.4 * icono.u
                    radius: icono.u
                    color: modelData.tinta
                    border.color: "#ffffff"; border.width: 0.4 * icono.u
                    rotation: modelData.lado * 24 * fuera
                    antialiasing: true
                    Repeater {
                        model: 2
                        Rectangle {
                            required property int index
                            x: 1.1 * icono.u; y: (1.4 + index * 1.5) * icono.u
                            width: (2.8 - index * 0.8) * icono.u; height: 0.7 * icono.u
                            radius: height / 2
                            color: "#ffffff"
                            antialiasing: true
                        }
                    }
                }
            }
            // quieta es el mismo dibujo del icono; al abrirse la tapa se inclina hacia el frente:
            // la base no se mueve y el borde de arriba baja y se ladea, dejando ver el interior
            Capa { nombre: "archFrente"; visible: carpeta.abre <= 0.01 }
            Shape {
                anchors.fill: parent
                visible: carpeta.abre > 0.01
                preferredRendererType: Shape.CurveRenderer
                ShapePath {
                    id: tapa
                    readonly property real u: icono.u
                    readonly property real arriba: 8.8 + 2.4 * carpeta.abre
                    readonly property real abierto: 2.2 * carpeta.abre      // cuánto se inclina el borde de arriba
                    strokeColor: "transparent"
                    fillGradient: LinearGradient {
                        x1: 0; y1: tapa.arriba * tapa.u; x2: 0; y2: 16.6 * tapa.u
                        GradientStop { position: 0; color: "#ffffff" }
                        GradientStop { position: 1; color: Qt.rgba(1 - 0.18 * carpeta.abre, 1 - 0.09 * carpeta.abre, 1, 1) }
                    }
                    startX: (5.8 + abierto) * u; startY: arriba * u
                    PathLine { x: (16.2 + tapa.abierto) * tapa.u; y: tapa.arriba * tapa.u }
                    PathQuad { x: (17.8 + tapa.abierto) * tapa.u; y: (tapa.arriba + 1.6) * tapa.u; controlX: (17.9 + tapa.abierto) * tapa.u; controlY: tapa.arriba * tapa.u }
                    PathLine { x: 17.8 * tapa.u; y: 15 * tapa.u }
                    PathQuad { x: 16.2 * tapa.u; y: 16.6 * tapa.u; controlX: 17.8 * tapa.u; controlY: 16.6 * tapa.u }
                    PathLine { x: 5.8 * tapa.u; y: 16.6 * tapa.u }
                    PathQuad { x: 4.2 * tapa.u; y: 15 * tapa.u; controlX: 4.2 * tapa.u; controlY: 16.6 * tapa.u }
                    PathLine { x: (4.2 + tapa.abierto) * tapa.u; y: (tapa.arriba + 1.6) * tapa.u }
                    PathQuad { x: (5.8 + tapa.abierto) * tapa.u; y: tapa.arriba * tapa.u; controlX: (4.1 + tapa.abierto) * tapa.u; controlY: tapa.arriba * tapa.u }
                }
            }
            Capa { nombre: "brillo22" }
        }
    }

    // se teclea una orden, la pantalla sube y va saliendo la respuesta en colores
    Component {
        id: terminal
        Item {
            id: consola
            readonly property int letras: icono.moviendo && icono.t < 0.86 ? Math.min(3, Math.floor(icono.tramo(0.06, 0.3) * 4)) : 0
            readonly property real sube: icono.suave(icono.tramo(0.32, 0.46)) - icono.suave(icono.tramo(0.84, 0.98))
            Capa { nombre: "termFondo" }
            Item {
                anchors.fill: parent
                transform: Translate { y: -3.6 * consola.sube * icono.u }
                Capa { nombre: "termFlecha" }
                Repeater {
                    model: 3
                    Rectangle {
                        required property int index
                        visible: index < consola.letras
                        x: (11.2 + index * 2.1) * icono.u; y: 9.6 * icono.u
                        width: 1.4 * icono.u; height: 2 * icono.u
                        radius: 0.5 * icono.u
                        color: "#ffffff"
                        antialiasing: true
                    }
                }
                Rectangle {
                    visible: consola.sube < 0.5
                    x: (11.2 + consola.letras * 2.1) * icono.u
                    y: 13.6 * icono.u
                    width: (6 - consola.letras * 1.4) * icono.u; height: 2 * icono.u
                    radius: height / 2
                    color: "#ffffff"
                    antialiasing: true
                }
            }
            Repeater {
                model: [{ y: 12.6, w: 11.6, tinta: "#43e07a", sale: 0.42 }, { y: 15, w: 7.6, tinta: "#ffd60a", sale: 0.52 }, { y: 17.4, w: 9.6, tinta: "#5ee7ff", sale: 0.62 }]
                Rectangle {
                    required property var modelData
                    readonly property real va: icono.tramo(modelData.sale, modelData.sale + 0.14)
                    visible: icono.moviendo && va > 0
                    opacity: 1 - icono.tramo(0.82, 0.94)
                    x: 5.2 * icono.u; y: modelData.y * icono.u
                    width: modelData.w * va * icono.u; height: 1.4 * icono.u
                    radius: height / 2
                    color: modelData.tinta
                    antialiasing: true
                }
            }
            Capa { nombre: "brillo22" }
        }
    }

    // el engrane se hace a un lado, aparece otro, giran conectados y vuelve a quedar solo
    Component {
        id: ajustes
        Item {
            id: maquina
            readonly property real par: icono.suave(icono.tramo(0, 0.22)) - icono.suave(icono.tramo(0.76, 1))
            // 480° = cuatro vueltas de sus tres radios: termina igual que empezó
            readonly property real giro: icono.t >= 1 ? 0 : 480 * icono.suave(icono.t)
            Capa { nombre: "confFondo"; lado: 100 }
            Capa {
                nombre: "confEngrane"; lado: 100
                rotation: maquina.giro
                scale: 1 - 0.25 * maquina.par
                transform: Translate { x: -9.5 * maquina.par * icono.u; y: -9.5 * maquina.par * icono.u }
            }
            Capa {
                nombre: "confEngrane"; lado: 100
                visible: maquina.par > 0.02
                rotation: -maquina.giro * 1.5 + 11
                scale: 0.5 * maquina.par
                transform: Translate { x: 21 * maquina.par * icono.u; y: 21 * maquina.par * icono.u }
            }
            Capa { nombre: "brillo100"; lado: 100 }
        }
    }

    // caen tres fotos una sobre otra, se guardan y vuelve a amanecer en el paisaje
    Component {
        id: galeria
        Item {
            id: amanecer
            readonly property real sube: !icono.moviendo ? 1 : icono.t < 0.68 ? 1 - icono.suave(icono.tramo(0, 0.18)) : icono.suave(icono.tramo(0.68, 1))
            Capa { nombre: "galFondo"; lado: 512 }
            Capa { nombre: "galNoche"; lado: 512; opacity: 0.6 * (1 - amanecer.sube) }
            Capa {
                nombre: "galSol"; lado: 512
                transform: Translate { x: -46 * (1 - amanecer.sube) * icono.u; y: 215 * (1 - amanecer.sube) * icono.u }
            }
            Capa { nombre: "galAtras"; lado: 512 }
            Capa { nombre: "galFrente"; lado: 512 }
            Repeater {
                model: [{ g: -14, dx: -48, sale: 0.06, cielo: "#ff9f6b", monte: "#8a4fc9" }, { g: 12, dx: 50, sale: 0.18, cielo: "#8fd8ff", monte: "#2fa864" }, { g: -3, dx: 0, sale: 0.3, cielo: "#ff7ab0", monte: "#4356c9" }]
                Rectangle {
                    id: foto
                    required property var modelData
                    readonly property real cae: icono.salta(icono.tramo(modelData.sale, modelData.sale + 0.2))
                    readonly property real seVa: icono.suave(icono.tramo(0.64, 0.8))
                    visible: icono.moviendo && cae > 0 && seVa < 1
                    opacity: Math.min(1, cae * 3) * (1 - seVa)
                    x: (256 - 120 + modelData.dx) * icono.u; y: (256 - 136 - 170 * (1 - cae)) * icono.u
                    width: 240 * icono.u; height: 272 * icono.u
                    radius: 22 * icono.u
                    rotation: modelData.g * cae
                    scale: 1 - 0.5 * seVa
                    color: "#ffffff"; border.width: 3 * icono.u; border.color: "#22000000"
                    antialiasing: true
                    Rectangle {
                        x: 20 * icono.u; y: x; width: 200 * icono.u; height: 190 * icono.u; radius: 10 * icono.u; color: foto.modelData.cielo; clip: true
                        Rectangle { x: 124 * icono.u; y: 28 * icono.u; width: 44 * icono.u; height: width; radius: width / 2; color: "#fff3a0" }
                        Rectangle { x: 20 * icono.u; y: 118 * icono.u; width: 130 * icono.u; height: width; rotation: 45; color: foto.modelData.monte; antialiasing: true }
                    }
                }
            }
            Capa { nombre: "brillo512"; lado: 512 }
        }
    }

    // la lupa da una vuelta, lanza un haz de luz que barre el icono y saltan destellos
    Component {
        id: buscar
        Item {
            id: lupa
            readonly property real giro: icono.suave(icono.tramo(0, 0.6)) * 2 * Math.PI
            readonly property real radio: Math.sin(icono.tramo(0, 0.6) * Math.PI)
            readonly property real luz: icono.moviendo ? Math.sin(Math.PI * icono.tramo(0.22, 0.98)) : 0
            Capa { nombre: "buscFondo"; lado: 100 }
            Shape {
                anchors.fill: parent
                visible: lupa.luz > 0.01
                opacity: Math.min(1, lupa.luz * 1.6)
                preferredRendererType: Shape.CurveRenderer
                rotation: 0
                transform: Rotation { origin.x: 43 * icono.u; origin.y: 43 * icono.u; angle: -80 + 380 * icono.suave(icono.tramo(0.22, 0.98)) }
                ShapePath {
                    strokeColor: "transparent"
                    fillGradient: LinearGradient {
                        x1: 43 * icono.u; y1: 43 * icono.u; x2: 88 * icono.u; y2: 43 * icono.u
                        GradientStop { position: 0; color: "#f2ffffff" }
                        GradientStop { position: 1; color: "#00ffffff" }
                    }
                    startX: 43 * icono.u; startY: 43 * icono.u
                    PathLine { x: 84 * icono.u; y: 25 * icono.u }
                    PathQuad { x: 84 * icono.u; y: 61 * icono.u; controlX: 93 * icono.u; controlY: 43 * icono.u }
                }
            }
            Capa {
                nombre: "buscLupa"; lado: 100
                scale: 1 + 0.12 * lupa.radio
                transform: Translate { x: Math.sin(lupa.giro) * 9 * lupa.radio * icono.u; y: (1 - Math.cos(lupa.giro)) * -6.5 * lupa.radio * icono.u }
            }
            Repeater {
                model: [{ x: 74, y: 24, sale: 0.36 }, { x: 24, y: 76, sale: 0.54 }, { x: 80, y: 50, sale: 0.68 }]
                Item {
                    required property var modelData
                    readonly property real brilla: Math.sin(Math.PI * icono.tramo(modelData.sale, modelData.sale + 0.28))
                    visible: icono.moviendo && brilla > 0.02
                    x: modelData.x * icono.u; y: modelData.y * icono.u
                    scale: brilla
                    rotation: 90 * brilla
                    Rectangle { x: -0.9 * icono.u; y: -9 * icono.u; width: 1.8 * icono.u; height: 18 * icono.u; radius: width / 2; color: "#ffffff"; antialiasing: true }
                    Rectangle { x: -9 * icono.u; y: -0.9 * icono.u; width: 18 * icono.u; height: 1.8 * icono.u; radius: height / 2; color: "#ffffff"; antialiasing: true }
                }
            }
            Capa { nombre: "brillo100"; lado: 100 }
        }
    }

    // ---- apps de KDE (cada pieza es la del icono del tema; quietas forman el mismo dibujo) ----

    // caen cosas dentro de la bolsa y ella rebota con cada una
    Component {
        id: discover
        Item {
            id: tienda
            function golpe(en) { return Math.sin(Math.PI * icono.tramo(en, en + 0.14)) }
            readonly property real rebote: golpe(0.3) + golpe(0.5) + golpe(0.7)
            Pieza { app: "discover"; nombre: "fondo" }
            Item {
                anchors.fill: parent
                transform: Scale { origin.x: 50 * icono.u; origin.y: 86 * icono.u; xScale: 1 + 0.1 * tienda.rebote; yScale: 1 - 0.1 * tienda.rebote }
                Pieza { app: "discover"; nombre: "asa" }
                Repeater {
                    model: [{ x: 36, sale: 0.06, tinta: "#ffd60a", r: 0.5 }, { x: 50, sale: 0.26, tinta: "#ff5f8f", r: 0.18 }, { x: 64, sale: 0.46, tinta: "#43e07a", r: 0.3 }]
                    Rectangle {
                        required property var modelData
                        readonly property real cae: icono.tramo(modelData.sale, modelData.sale + 0.26)
                        visible: icono.moviendo && cae > 0 && cae < 1
                        x: (modelData.x - 9) * icono.u; y: (-6 + 44 * cae * cae) * icono.u
                        width: 18 * icono.u; height: width; radius: width * modelData.r
                        rotation: 220 * cae
                        color: modelData.tinta; border.width: 1.6 * icono.u; border.color: "#ffffff"
                        antialiasing: true
                    }
                }
                Pieza { app: "discover"; nombre: "bolsa" }
            }
            Pieza { app: "discover"; nombre: "brillo" }
        }
    }

    // las esquinas se cierran sobre el objetivo, dispara el destello y vuelven
    Component {
        id: spectacle
        Item {
            id: camara
            readonly property real cierra: icono.salta(icono.tramo(0, 0.3)) - icono.suave(icono.tramo(0.62, 0.9))
            readonly property real destello: icono.moviendo ? Math.sin(Math.PI * icono.tramo(0.36, 0.66)) : 0
            Pieza { app: "spectacle"; nombre: "fondo" }
            Repeater {
                model: [{ p: "e1", x: 1, y: 1 }, { p: "e2", x: -1, y: 1 }, { p: "e3", x: -1, y: -1 }, { p: "e4", x: 1, y: -1 }]
                Pieza {
                    required property var modelData
                    app: "spectacle"; nombre: modelData.p
                    transform: Translate { x: modelData.x * 9 * camara.cierra * icono.u; y: modelData.y * 9 * camara.cierra * icono.u }
                }
            }
            Pieza { app: "spectacle"; nombre: "lente"; scale: 1 - 0.18 * Math.sin(Math.PI * icono.tramo(0.26, 0.48)) }
            Rectangle {
                visible: camara.destello > 0.01
                anchors.centerIn: parent
                width: (20 + 80 * camara.destello) * icono.u; height: width; radius: width * 0.4
                color: "#ffffff"; opacity: 0.85 * camara.destello
            }
            Pieza { app: "spectacle"; nombre: "brillo" }
        }
    }

    // teclea, y la ventana se llena con la respuesta
    Component {
        id: konsole
        Item {
            id: consolaK
            readonly property real sube: icono.suave(icono.tramo(0.34, 0.48)) - icono.suave(icono.tramo(0.84, 0.98))
            readonly property int letras: icono.moviendo && icono.t < 0.86 ? Math.min(3, Math.floor(icono.tramo(0.06, 0.3) * 4)) : 0
            Pieza { app: "konsole"; nombre: "fondo" }
            Pieza { app: "konsole"; nombre: "ventana" }
            Item {
                anchors.fill: parent
                transform: Translate { y: -11 * consolaK.sube * icono.u }
                Pieza { app: "konsole"; nombre: "flecha" }
                Repeater {
                    model: 3
                    Rectangle {
                        required property int index
                        visible: index < consolaK.letras
                        x: (46 + index * 8) * icono.u; y: 42 * icono.u
                        width: 5.5 * icono.u; height: 8 * icono.u; radius: 1.6 * icono.u
                        color: "#ffffff"; antialiasing: true
                    }
                }
                Pieza { app: "konsole"; nombre: "cursor"; visible: consolaK.letras === 0 && consolaK.sube < 0.5 }
            }
            Repeater {
                model: [{ y: 55, w: 46, tinta: "#43e07a", sale: 0.44 }, { y: 63, w: 30, tinta: "#ffd60a", sale: 0.54 }, { y: 71, w: 38, tinta: "#5ee7ff", sale: 0.64 }]
                Rectangle {
                    required property var modelData
                    readonly property real va: icono.tramo(modelData.sale, modelData.sale + 0.14)
                    visible: icono.moviendo && va > 0
                    opacity: 1 - icono.tramo(0.82, 0.94)
                    x: 27 * icono.u; y: modelData.y * icono.u
                    width: modelData.w * va * icono.u; height: 5 * icono.u; radius: height / 2
                    color: modelData.tinta; antialiasing: true
                }
            }
            Pieza { app: "konsole"; nombre: "brillo" }
        }
    }

    // el delfín sale entero de donde está la cabeza del icono, salta, se zambulle en la carpeta y la
    // cabeza vuelve a asomar en su sitio
    Component {
        id: dolphin
        Item {
            id: mar
            readonly property real salto: icono.tramo(0.08, 0.7)
            readonly property real impulso: Math.sin(Math.PI * icono.tramo(0, 0.14))     // se agacha antes de saltar
            readonly property bool fuera: icono.moviendo && icono.t < 0.7
            readonly property real asoma: !icono.moviendo ? 1 : icono.salta(icono.tramo(0.72, 0.94))
            readonly property real choque: Math.sin(Math.PI * icono.tramo(0.56, 0.78))
            Pieza { app: "dolphin"; nombre: "fondo" }
            Rectangle {   // el delfín es blanco: mientras salta, el fondo se vuelve agua para que se vea
                anchors.fill: parent
                radius: width * 0.3
                opacity: icono.moviendo ? icono.suave(icono.tramo(0.04, 0.2)) - icono.suave(icono.tramo(0.76, 0.96)) : 0
                visible: opacity > 0
                gradient: Gradient {
                    GradientStop { position: 0; color: "#123a8c" }
                    GradientStop { position: 1; color: "#3ea0ff" }
                }
            }
            Pieza { app: "dolphin"; nombre: "detras" }
            Pieza {
                app: "dolphin"; nombre: "frente"
                transform: Scale { origin.x: 50 * icono.u; origin.y: 86 * icono.u; xScale: 1 + 0.07 * mar.choque; yScale: 1 - 0.08 * mar.choque }
            }
            // todo lo que queda por debajo de la carpeta no se ve: así parece que sale de dentro
            // Al salir tampoco asoma por la izquierda de la carpeta; ya en el aire, sí
            Item {
                id: hueco
                readonly property real izq: mar.fuera ? 19 - 79 * icono.suave(Math.max(0, Math.min(1, (mar.salto - 0.09) / 0.12))) : -60
                x: izq * icono.u; y: -90 * icono.u
                width: (160 - izq) * icono.u; height: (90 + 81) * icono.u
                clip: true
                Item {   // el punto de apoyo es el centro de la cabeza, en el mismo sitio que en el icono
                    visible: mar.fuera
                    x: (46 + 40 * mar.salto - hueco.izq) * icono.u
                    y: (90 + 6 * mar.impulso + (mar.salto < 0.5 ? 68.6 - 52.6 * Math.sin(Math.PI * mar.salto)
                                                               : 16 + 134 * Math.pow(2 * mar.salto - 1, 2))) * icono.u
                    rotation: 128 * mar.salto
                    scale: 1 - 0.3 * Math.sin(Math.PI * mar.salto)      // en el aire se achica para verse entero
                    Image {
                        width: 118.72 * icono.u; height: width
                        x: -0.6698 * width; y: -0.2453 * height
                        sourceSize: Qt.size(320, 320)
                        smooth: true; mipmap: true
                        opacity: 0.9                  // como la cabeza del icono
                        readonly property string cabeza: Capas.KDE.dolphin.piezas.delfin.match(/ d="([^"]+)"/)[1]
                        source: "data:image/svg+xml;utf8," + encodeURIComponent("<svg xmlns='http://www.w3.org/2000/svg' viewBox='-39 21 106 106' width='320' height='320'><g fill='#ffffff'>"
                            + "<path stroke='#ffffff' stroke-width='1.200' stroke-linejoin='round' d='M10.500 55.500L7.900 58C4 62 1 66-1 70C-6 66-14 65-20 68C-14 71-9 75-8 81C-10 86-13 90-17 93C-23 91-29 92-34 96C-28 97-23 99-20 101C-21 106-19 111-15 115C-12 110-10 104-9 99C0 95 8 90 15 86C15 93 12 99 6 103C18 102 26 93 29 81C36 74 40.500 66 41.100 57.950L40.800 55.500Z'/>"
                            + "<path d='" + cabeza + "'/></g></svg>")
                    }
                }
                Item {   // la cabeza de siempre; al final vuelve a subir desde dentro
                    x: -hueco.izq * icono.u; y: 90 * icono.u
                    width: 100 * icono.u; height: width
                    Pieza {
                        app: "dolphin"; nombre: "delfin"
                        visible: !mar.fuera
                        transform: Translate { x: -20 * (1 - mar.asoma) * icono.u; y: 34 * (1 - mar.asoma) * icono.u }
                    }
                }
            }
            Repeater {   // salpicaduras al salir y al zambullirse
                model: [{ x: 38, y: 62, dx: -20, dy: 16, sale: 0.1 }, { x: 46, y: 58, dx: -4, dy: 24, sale: 0.11 }, { x: 56, y: 62, dx: 16, dy: 14, sale: 0.12 },
                        { x: 74, y: 66, dx: -14, dy: 18, sale: 0.56 }, { x: 80, y: 68, dx: -1, dy: 26, sale: 0.57 }, { x: 86, y: 66, dx: 12, dy: 16, sale: 0.58 }]
                Rectangle {
                    required property var modelData
                    readonly property real vuela: icono.tramo(modelData.sale, modelData.sale + 0.24)
                    visible: icono.moviendo && vuela > 0 && vuela < 1
                    x: (modelData.x + modelData.dx * vuela - 3.5) * icono.u
                    y: (modelData.y - modelData.dy * 4 * vuela * (1 - vuela) + 8 * vuela * vuela) * icono.u
                    width: 7 * icono.u; height: width; radius: width / 2
                    scale: 1 - 0.6 * vuela
                    color: "#bfe6ff"; border.width: 1.2 * icono.u; border.color: "#ffffff"
                    antialiasing: true
                }
            }
            Pieza { app: "dolphin"; nombre: "brillo" }
        }
    }

    // el lápiz vuelve a escribir los renglones
    Component {
        id: kate
        Item {
            id: escribe
            function hecho(i) { return icono.t >= 1 ? 1 : icono.tramo(0.08 + i * 0.22, 0.28 + i * 0.22) }
            Pieza { app: "kate"; nombre: "fondo" }
            Pieza { app: "kate"; nombre: "hoja" }
            Repeater {
                model: 3
                Pieza {
                    required property int index
                    app: "kate"; nombre: "r" + (index + 1)
                    visible: escribe.hecho(index) > 0
                    transform: Scale { origin.x: 28 * icono.u; xScale: Math.max(0.01, escribe.hecho(index)) }
                }
            }
            Pieza {
                id: pluma
                app: "kate"; nombre: "lapiz"
                readonly property int en: icono.t < 0.3 ? 0 : icono.t < 0.52 ? 1 : 2
                readonly property real va: escribe.hecho(en)
                readonly property real fuera: icono.moviendo ? icono.suave(icono.tramo(0, 0.08)) - icono.suave(icono.tramo(0.74, 0.96)) : 0
                // la punta del dibujo está en (36, 71): se lleva al final del renglón
                transform: Translate {
                    x: (28 + [22, 32, 16][pluma.en] * pluma.va - 36) * pluma.fuera * icono.u
                    y: (31 + pluma.en * 9 - 71 + Math.sin(icono.t * 40 * Math.PI) * 1.6) * pluma.fuera * icono.u
                }
            }
            Pieza { app: "kate"; nombre: "brillo" }
        }
    }

    // se escriben cuatro renglones y el cursor parpadea
    Component {
        id: kwrite
        Item {
            id: texto_
            function hecho(i) { return icono.t >= 1 ? 1 : icono.tramo(0.06 + i * 0.17, 0.21 + i * 0.17) }
            Pieza { app: "kwrite"; nombre: "fondo" }
            Pieza { app: "kwrite"; nombre: "hoja" }
            Repeater {
                model: 4
                Pieza {
                    required property int index
                    app: "kwrite"; nombre: "r" + (index + 1)
                    visible: texto_.hecho(index) > 0
                    transform: Scale { origin.x: 31 * icono.u; xScale: Math.max(0.01, texto_.hecho(index)) }
                }
            }
            Pieza {
                id: cursorK
                app: "kwrite"; nombre: "cursor"
                readonly property int en: Math.max(0, Math.min(3, Math.floor((icono.t - 0.06) / 0.17)))
                readonly property real fuera: icono.moviendo ? 1 - icono.suave(icono.tramo(0.76, 0.9)) : 0
                visible: !icono.moviendo || icono.t < 0.74 || Math.floor(icono.t * 20) % 2 === 0
                transform: Translate {
                    x: (31 + [30, 38, 34, 22][cursorK.en] * texto_.hecho(cursorK.en) + 2 - 57) * cursorK.fuera * icono.u
                    y: (29 + cursorK.en * 11 - 64) * cursorK.fuera * icono.u
                }
            }
            Pieza { app: "kwrite"; nombre: "brillo" }
        }
    }

    // las teclas se pulsan una tras otra y al final saltan juntas
    Component {
        id: calculadora
        Item {
            Pieza { app: "calculadora"; nombre: "fondo" }
            Repeater {
                model: [{ p: "k1", x: 32.5, y: 32.5, en: 0.04 }, { p: "k2", x: 67.5, y: 32.5, en: 0.18 }, { p: "k3", x: 32.5, y: 67.5, en: 0.32 }, { p: "k4", x: 67.5, y: 67.5, en: 0.46 }]
                Item {
                    id: tecla
                    required property var modelData
                    readonly property real pulsa: Math.sin(Math.PI * icono.tramo(modelData.en, modelData.en + 0.2))
                    readonly property real todas: Math.sin(Math.PI * icono.tramo(0.7, 0.96))
                    anchors.fill: parent
                    transform: Scale {
                        origin.x: tecla.modelData.x * icono.u; origin.y: tecla.modelData.y * icono.u
                        xScale: 1 - 0.24 * tecla.pulsa + 0.16 * tecla.todas; yScale: xScale
                    }
                    Pieza { app: "calculadora"; nombre: tecla.modelData.p }
                    Rectangle {
                        visible: icono.moviendo && tecla.pulsa > 0.01
                        x: (tecla.modelData.x - 15.5) * icono.u; y: (tecla.modelData.y - 15.5) * icono.u
                        width: 31 * icono.u; height: width; radius: 11 * icono.u
                        color: "#ffb340"; opacity: 0.65 * tecla.pulsa
                    }
                }
            }
            Pieza { app: "calculadora"; nombre: "brillo" }
        }
    }

    // la foto de atrás se abre en abanico y en la de delante vuelve a salir el sol
    Component {
        id: gwenview
        Item {
            id: album
            readonly property real abre: icono.salta(icono.tramo(0, 0.3)) - icono.suave(icono.tramo(0.72, 1))
            readonly property real hundido: icono.moviendo ? icono.suave(icono.tramo(0, 0.2)) - icono.suave(icono.tramo(0.34, 0.76)) : 0
            Pieza { app: "gwenview"; nombre: "fondo" }
            Pieza {
                app: "gwenview"; nombre: "atras"
                transform: [
                    Rotation { origin.x: 40 * icono.u; origin.y: 70 * icono.u; angle: -16 * album.abre },
                    Translate { x: -5 * album.abre * icono.u; y: -4 * album.abre * icono.u }
                ]
            }
            Item {
                anchors.fill: parent
                transform: [
                    Rotation { origin.x: 56 * icono.u; origin.y: 80 * icono.u; angle: 7 * album.abre },
                    Translate { x: 3 * album.abre * icono.u }
                ]
                Pieza { app: "gwenview"; nombre: "marco" }
                Pieza { app: "gwenview"; nombre: "sol"; transform: Translate { x: -14 * album.hundido * icono.u; y: 24 * album.hundido * icono.u } }
                Pieza { app: "gwenview"; nombre: "montes" }
                Pieza { app: "gwenview"; nombre: "borde" }
            }
            Pieza { app: "gwenview"; nombre: "brillo" }
        }
    }

    // el símbolo toma impulso hacia atrás, gira dos vueltas y se asienta
    Component {
        id: sistema
        Item {
            Pieza { app: "sistema"; nombre: "fondo" }
            Pieza {
                app: "sistema"; nombre: "simbolo"
                rotation: !icono.moviendo ? 0 : icono.t < 0.2 ? -45 * icono.suave(icono.tramo(0, 0.2)) : -45 + 765 * icono.salta(icono.tramo(0.2, 0.95))
                scale: 1 + 0.16 * Math.sin(Math.PI * icono.tramo(0.2, 0.95))
            }
            Pieza { app: "sistema"; nombre: "brillo" }
        }
    }
}
