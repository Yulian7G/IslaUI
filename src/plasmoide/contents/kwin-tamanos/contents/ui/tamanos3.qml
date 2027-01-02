// Chromium (Keep, OneNote) se pone su propio tamaño después de abrir y pisa la regla de KWin.
// Aquí se guarda el tamaño de cada app de Isla y se vuelve a aplicar cuando la ventana ya cargó.
import QtQuick
import QtCore
import org.kde.kwin

Item {
    id: raiz

    Settings {
        id: memoria
        location: StandardPaths.writableLocation(StandardPaths.GenericConfigLocation) + "/islaui/ventanas.conf"
        property string geometrias: "{}"
    }

    function clave(w) {
        if (!w || !w.normalWindow || w.transient) return ""
        var c = String(w.resourceClass || "")
        if (["org.islaui.notas", "org.islaui.musica", "org.islaui.reloj", "tahoe-files", "terminal-isla", "io.github.cristal.settings"].indexOf(c) >= 0) return c
        var m = c.match(/^(?:chrome|chromium|brave|msedge|vivaldi)-(keep\.google\.com|www\.onenote\.com)__/)
        if (m) return m[1]
        return c === "plasmashell" && String(w.caption) === "Fotos de Isla" ? "fotos" : ""
    }
    function leer() { try { return JSON.parse(memoria.geometrias) || {} } catch (e) { return {} } }

    // maximizada, a pantalla completa o minimizada no es el tamaño que el usuario eligió
    function guardar(w, k) {
        if (w.fullScreen || w.minimized) return
        var g = w.frameGeometry, p = w.output ? w.output.geometry : null
        if (g.width < 200 || g.height < 150 || (p && g.width >= p.width - 2 && g.height >= p.height * 0.85)) return
        if (!p) return
        // el sitio se guarda como proporción dentro de su pantalla (0 = pegada a un lado, 1 = al otro)
        function parte(hueco, libre) { return libre > 0 ? Math.max(0, Math.min(1, hueco / libre)) : 0.5 }
        var todo = leer()
        todo[k] = { rx: parte(g.x - p.x, p.width - g.width), ry: parte(g.y - p.y, p.height - g.height),
                    w: Math.round(g.width), h: Math.round(g.height) }
        memoria.geometrias = JSON.stringify(todo)
        memoria.sync()
    }

    // siempre en la pantalla donde se acaba de abrir: nunca se la lleva a otro monitor
    function aplicar(w, g, salida) {
        if (w.fullScreen || w.move || w.resize || !salida) return
        var p = salida.geometry
        var an = Math.min(g.w, p.width), al = Math.min(g.h, p.height)
        var rx = g.rx === undefined ? 0.5 : g.rx, ry = g.ry === undefined ? 0.5 : g.ry
        w.frameGeometry = Qt.rect(Math.round(p.x + rx * (p.width - an)), Math.round(p.y + ry * (p.height - al)), an, al)
    }

    Component {
        id: guardian
        QtObject {
            id: yo
            property var ventana
            property string clave
            property var meta: null        // lo que había guardado al abrir
            property var salida: null      // pantalla en la que se abrió
            property int vuelta: 0
            property bool lista: false

            property Timer paso: Timer {
                interval: 120
                repeat: true
                running: true
                onTriggered: {
                    var w = yo.ventana
                    if (!w) { stop(); return }
                    // se insiste un momento: el navegador recoloca su ventana al terminar de cargar
                    if (yo.meta && !w.move && !w.resize) raiz.aplicar(w, yo.meta, yo.salida)
                    else yo.meta = null
                    interval = 250
                    if (++yo.vuelta >= 6) { stop(); yo.lista = true }
                }
            }
            property Connections cambios: Connections {
                target: yo.ventana
                function onInteractiveMoveResizeFinished() {
                    yo.meta = null; yo.lista = true
                    raiz.guardar(yo.ventana, yo.clave)
                }
                function onClosed() {
                    if (yo.lista) raiz.guardar(yo.ventana, yo.clave)
                    yo.paso.stop()
                    yo.destroy(1000)
                }
            }
        }
    }

    function vigilar(w) {
        var k = clave(w)
        if (k) guardian.createObject(raiz, { ventana: w, clave: k, meta: leer()[k] || null, salida: w.output })
    }

    Connections {
        target: Workspace
        function onWindowAdded(w) { raiz.vigilar(w) }
    }
    // las que ya estaban abiertas al cargar el script solo se vigilan, no se mueven
    Component.onCompleted: {
        var ya = Workspace.windows
        for (var i = 0; i < ya.length; i++) {
            var k = clave(ya[i])
            if (k) guardian.createObject(raiz, { ventana: ya[i], clave: k, vuelta: 6 })
        }
    }
}
