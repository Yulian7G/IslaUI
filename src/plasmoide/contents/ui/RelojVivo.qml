// El icono de Reloj con la hora de verdad. Mismo dibujo que scripts/reloj.svg (lienzo de 64).
// Avanza una vez por segundo y solo mientras se ve: no gasta gráfica en reposo.
import QtQuick

Item {
    id: reloj
    property var ahora: new Date()
    property real giro: 0            // vueltas de más de las agujas, al abrir la app
    readonly property real u: Math.min(width, height) / 56   // sin margen: como reloj.svg

    Timer {
        running: reloj.visible
        repeat: true
        triggeredOnStart: true
        interval: 1000
        onTriggered: {
            reloj.ahora = new Date()
            interval = 1005 - reloj.ahora.getMilliseconds()     // cambia a la vez que el segundo real
        }
    }

    component Aguja: Rectangle {
        property real largo: 10
        property real grosor: 2
        property real cola: 0
        property real angulo: 0
        width: grosor * reloj.u
        height: (largo + cola) * reloj.u
        radius: width / 2
        x: 32 * reloj.u - width / 2
        y: (32 - largo) * reloj.u
        antialiasing: true
        transform: Rotation { origin.x: width / 2; origin.y: largo * reloj.u; angle: angulo }
    }

    Item {
        x: -4 * reloj.u; y: x
        Image {
            width: 64 * reloj.u; height: width
            sourceSize: Qt.size(192, 192)
            smooth: true; mipmap: true
            source: "data:image/svg+xml;utf8," + encodeURIComponent("<svg xmlns='http://www.w3.org/2000/svg' viewBox='0 0 64 64' width='192' height='192'><defs><linearGradient id='t' x1='0' y1='0' x2='0' y2='1'><stop offset='0' stop-color='#3a3a3e'/><stop offset='1' stop-color='#111113'/></linearGradient></defs><path d='M27.969 4.000L36.031 4.000C42.932 4.000 46.383 4.000 50.098 5.175C54.154 6.651 57.349 9.846 58.825 13.902C60.000 17.617 60.000 21.068 60.000 27.969L60.000 36.031C60.000 42.932 60.000 46.383 58.825 50.098C57.349 54.154 54.154 57.349 50.098 58.825C46.383 60.000 42.932 60.000 36.031 60.000L27.969 60.000C21.068 60.000 17.617 60.000 13.902 58.825C9.846 57.349 6.651 54.154 5.175 50.098C4.000 46.383 4.000 42.932 4.000 36.031L4.000 27.969C4.000 21.068 4.000 17.617 5.175 13.902C6.651 9.846 9.846 6.651 13.902 5.175C17.617 4.000 21.068 4.000 27.969 4.000Z' fill='url(#t)'/><defs><linearGradient id='islaLuz' x1='0' y1='0' x2='0' y2='1'><stop offset='0' stop-color='#ffffff' stop-opacity='0.16'/><stop offset='0.5' stop-color='#ffffff' stop-opacity='0'/></linearGradient><linearGradient id='islaFilo' x1='0' y1='0' x2='0' y2='1'><stop offset='0' stop-color='#ffffff' stop-opacity='0.62'/><stop offset='0.4' stop-color='#ffffff' stop-opacity='0.1'/><stop offset='0.7' stop-color='#ffffff' stop-opacity='0.06'/><stop offset='1' stop-color='#ffffff' stop-opacity='0.34'/></linearGradient></defs><path d='M27.969 4.000L36.031 4.000C42.932 4.000 46.383 4.000 50.098 5.175C54.154 6.651 57.349 9.846 58.825 13.902C60.000 17.617 60.000 21.068 60.000 27.969L60.000 36.031C60.000 42.932 60.000 46.383 58.825 50.098C57.349 54.154 54.154 57.349 50.098 58.825C46.383 60.000 42.932 60.000 36.031 60.000L27.969 60.000C21.068 60.000 17.617 60.000 13.902 58.825C9.846 57.349 6.651 54.154 5.175 50.098C4.000 46.383 4.000 42.932 4.000 36.031L4.000 27.969C4.000 21.068 4.000 17.617 5.175 13.902C6.651 9.846 9.846 6.651 13.902 5.175C17.617 4.000 21.068 4.000 27.969 4.000Z' fill='url(#islaLuz)'/><path d='M28.026 4.392L35.974 4.392C42.779 4.392 46.182 4.392 49.845 5.550C53.844 7.006 56.994 10.156 58.450 14.155C59.608 17.818 59.608 21.221 59.608 28.026L59.608 35.974C59.608 42.779 59.608 46.182 58.450 49.845C56.994 53.844 53.844 56.994 49.845 58.450C46.182 59.608 42.779 59.608 35.974 59.608L28.026 59.608C21.221 59.608 17.818 59.608 14.155 58.450C10.156 56.994 7.006 53.844 5.550 49.845C4.392 46.182 4.392 42.779 4.392 35.974L4.392 28.026C4.392 21.221 4.392 17.818 5.550 14.155C7.006 10.156 10.156 7.006 14.155 5.550C17.818 4.392 21.221 4.392 28.026 4.392Z' fill='none' stroke='url(#islaFilo)' stroke-width='0.784'/></svg>")
        }
        Rectangle {
            x: 11 * reloj.u; y: x
            width: 42 * reloj.u; height: width; radius: width / 2
            color: "#fbfbfd"
            antialiasing: true
        }
        Repeater {
            model: 12
            Item {
                required property int index
                x: 32 * reloj.u; y: x
                rotation: index * 30
                Rectangle {
                    readonly property bool cuarto: parent.index % 3 === 0
                    width: (cuarto ? 2 : 1) * reloj.u
                    height: (cuarto ? 3.5 : 2) * reloj.u
                    x: -width / 2; y: -19 * reloj.u
                    radius: width / 2
                    color: cuarto ? "#1c1c1e" : "#8e8e93"
                    antialiasing: true
                }
            }
        }
        Aguja { largo: 11; grosor: 3.4; color: "#1c1c1e"; angulo: (reloj.ahora.getHours() % 12 + reloj.ahora.getMinutes() / 60) * 30 + reloj.giro * 360 }
        Aguja { largo: 16; grosor: 2.4; color: "#1c1c1e"; angulo: (reloj.ahora.getMinutes() + reloj.ahora.getSeconds() / 60) * 6 + reloj.giro * 720 }
        Aguja { largo: 17; cola: 4; grosor: 1.2; color: "#ff9f0a"; angulo: reloj.ahora.getSeconds() * 6 }
        Rectangle {
            width: 5 * reloj.u; height: width; radius: width / 2
            x: 32 * reloj.u - width / 2; y: x
            color: "#ff9f0a"
            antialiasing: true
        }
    }
}
