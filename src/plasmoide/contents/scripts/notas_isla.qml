import QtQuick
import QtQuick.Window
import QtQuick.Controls.Basic
import QtQuick.Layouts
import QtQuick.Dialogs
import QtQuick.Shapes
import QtQuick.Effects

ApplicationWindow {
    id: win
    width: eligiendo ? 820 : 920; height: eligiendo ? 520 : 620
    minimumWidth: 860; minimumHeight: 480
    visible: true
    flags: Qt.Window | Qt.FramelessWindowHint
    color: "transparent"
    title: "Notas"

    property bool eligiendo: empezarEligiendo
    property var notas: []
    property string actual: ""
    property string busca: ""
    property var borrada: null
    readonly property bool maxed: visibility === Window.Maximized || visibility === Window.FullScreen
    readonly property int r: maxed ? 0 : 18
    readonly property bool derecha: Puente.botonesDerecha()

    SystemPalette { id: pal }
    readonly property bool oscuro: pal.window.hslLightness < 0.5
    readonly property color texto: pal.windowText
    readonly property color sub: Qt.rgba(texto.r, texto.g, texto.b, 0.6)
    readonly property color suave: Qt.rgba(texto.r, texto.g, texto.b, 0.07)
    readonly property color linea: Qt.rgba(texto.r, texto.g, texto.b, 0.10)
    readonly property var colores: ["#ffd60a", "#ff9f0a", "#ff62b8", "#a98bff", "#35d6ff", "#35e0a1"]

    function cristal() { Puente.desenfocar(win, width, height, r) }
    onWidthChanged: Qt.callLater(cristal)
    onHeightChanged: Qt.callLater(cristal)
    onVisibilityChanged: Qt.callLater(cristal)

    // ---------- las notas ----------
    function buscarIndice(id) { for (var i = 0; i < notas.length; i++) if (notas[i].id === id) return i; return -1 }
    readonly property var nota: { var i = buscarIndice(actual); return i < 0 ? null : notas[i] }
    ListModel { id: lista }
    function filtradas() {
        var b = busca.toLowerCase()
        return notas.filter(n => !b || ((n.titulo || "") + " " + (n.texto || "")).toLowerCase().indexOf(b) >= 0)
                    .sort((a, c) => (c.fija ? 1 : 0) - (a.fija ? 1 : 0) || (c.cambio || 0) - (a.cambio || 0))
    }
    // se ajusta la lista sin rehacerla, para que las filas se deslicen a su sitio
    function refrescar() {
        var quiero = filtradas()
        var ids = quiero.map(n => n.id)
        for (var i = lista.count - 1; i >= 0; i--) if (ids.indexOf(lista.get(i).nid) < 0) lista.remove(i)
        for (var j = 0; j < quiero.length; j++) {
            var n = quiero[j], donde = -1
            for (var k = j; k < lista.count; k++) if (lista.get(k).nid === n.id) { donde = k; break }
            var fila = { nid: n.id, titulo: n.titulo || "", resumen: (n.texto || "").replace(/\n+/g, " ").slice(0, 90),
                         color: n.color || colores[0], fija: !!n.fija, cambio: n.cambio || 0 }
            if (donde < 0) lista.insert(j, fila)
            else { if (donde !== j) lista.move(donde, j, 1); lista.set(j, fila) }
        }
    }
    function tocar(campo, valor, sinFecha) {
        var i = buscarIndice(actual)
        if (i < 0 || notas[i][campo] === valor) return
        var copia = notas.slice()
        var n = Object.assign({}, copia[i]); n[campo] = valor
        if (!sinFecha) n.cambio = Date.now()
        copia[i] = n; notas = copia
        refrescar(); espera.restart()
    }
    function nueva() {
        busca = ""; campoBusca.text = ""
        var n = { id: Date.now().toString(36) + Math.floor(Math.random() * 1e6).toString(36),
                  titulo: "", texto: "", color: colores[notas.length % colores.length], fija: false, cambio: Date.now() }
        notas = [n].concat(notas); refrescar(); abrir(n.id); espera.restart()
        campoTitulo.forceActiveFocus()
    }
    function abrir(id) {
        actual = id
        var n = nota
        campoTitulo.text = n ? n.titulo : ""
        area.text = n ? n.texto : ""
        area.cursorPosition = area.length
        if (hallando) hallar(0)
        entraHoja.restart()
    }
    function borrar() {
        var i = buscarIndice(actual)
        if (i < 0) return
        borrada = notas[i]
        notas = notas.filter(n => n.id !== borrada.id)
        refrescar(); abrir(lista.count ? lista.get(0).nid : ""); espera.restart(); deshacerFin.restart()
    }
    function deshacer() {
        if (!borrada) return
        var n = borrada; borrada = null
        notas = [n].concat(notas); refrescar(); abrir(n.id); espera.restart()
    }
    property bool fallo: false
    property string mensaje: ""
    function avisar(t) { mensaje = t; mensajeFin.restart() }
    Timer { id: mensajeFin; interval: 3500; onTriggered: win.mensaje = "" }

    // ---------- letra, palabras, archivos ----------
    property int letra: Puente.letra()
    function cambiarLetra(paso) { letra = Math.max(11, Math.min(34, letra + paso)); Puente.guardarLetra(letra) }
    function contar(t) { var p = t.replace(/[☐☑]/g, " ").trim(); return p ? p.split(/\s+/).length : 0 }

    function importar(url) {
        var d = JSON.parse(Puente.abrirArchivo(url))
        if (d.error) { avisar(d.error); return }
        nueva()
        campoTitulo.text = d.titulo; tocar("titulo", d.titulo)
        area.text = d.texto; area.cursorPosition = 0
        area.forceActiveFocus()
    }
    function exportarA(url) {
        if (!nota) return
        var nombre = Puente.exportar(url, nota.titulo, nota.texto)
        avisar(nombre ? "Guardada como " + nombre : "No se pudo exportar la nota.")
    }
    function guardarEnCarpeta() {
        if (!nota) return
        var nombre = Puente.guardarArchivo(JSON.stringify(nota))
        avisar(nombre ? "Guardada en Documentos/Notas: " + nombre : "No se pudo guardar el archivo.")
    }
    function compartir() {
        if (!nota) return
        if (!nota.titulo && !nota.texto) avisar("Escribe algo antes de enviar la nota.")
        else if (!Puente.compartir(JSON.stringify(nota))) avisar("No se pudo abrir IslaDrop. ¿Está la isla en marcha?")
    }
    function pedirExportar() { if (nota) { dialogoGuardar.selectedFile = Puente.sugerido(nota.titulo); dialogoGuardar.open() } }

    FileDialog {
        id: dialogoAbrir
        title: "Abrir un archivo de texto"
        nameFilters: ["Texto (*.txt *.md *.markdown *.log *.csv *.ini *.conf *.sh *.py)", "Todos los archivos (*)"]
        onAccepted: win.importar(selectedFile)
    }
    FileDialog {
        id: dialogoGuardar
        title: "Exportar la nota"
        fileMode: FileDialog.SaveFile
        defaultSuffix: "txt"
        nameFilters: ["Texto (*.txt)", "Markdown (*.md)"]
        onAccepted: win.exportarA(selectedFile)
    }

    // ---------- buscar y reemplazar ----------
    property bool hallando: false
    property var hallados: []
    property int cual: -1
    function abrirHallar() {
        if (!nota) return
        hallando = true
        if (area.selectedText && area.selectedText.indexOf("\n") < 0) campoHallar.text = area.selectedText
        campoHallar.forceActiveFocus(); campoHallar.selectAll(); hallar(area.selectionStart)
    }
    function cerrarHallar() { hallando = false; area.deselect(); area.forceActiveFocus() }
    function hallar(desde) {
        var q = campoHallar.text.toLowerCase(), t = area.text.toLowerCase(), r = []
        if (hallando && q) for (var i = t.indexOf(q); i >= 0; i = t.indexOf(q, i + q.length)) r.push(i)
        hallados = r
        var k = r.findIndex(p => p >= (desde || 0))
        ir(r.length ? (k < 0 ? 0 : k) : -1)
    }
    function ir(k) {
        cual = hallados.length ? (k + hallados.length) % hallados.length : -1
        if (cual >= 0) area.select(hallados[cual], hallados[cual] + campoHallar.text.length)
        else area.deselect()
    }
    function cambiarEn(p, largo, por) { area.remove(p, p + largo); area.insert(p, por) }
    function reemplazar() {
        hallar(area.selectionStart)
        if (cual < 0) return
        var p = hallados[cual], largo = campoHallar.text.length, por = campoPor.text
        cambiarEn(p, largo, por); hallar(p + por.length)
    }
    function reemplazarTodo() {
        hallar(0)
        var n = hallados.length, largo = campoHallar.text.length, por = campoPor.text
        var copia = hallados.slice()
        for (var i = copia.length - 1; i >= 0; i--) cambiarEn(copia[i], largo, por)   // de atrás hacia delante
        hallar(0)
        if (n) avisar(n === 1 ? "1 cambio" : n + " cambios")
    }
    function guardarYa() { if (espera.running) { espera.stop(); fallo = !Puente.guardar(JSON.stringify(notas)) } }
    Timer { id: espera; interval: 500; onTriggered: win.fallo = !Puente.guardar(JSON.stringify(win.notas)) }
    Timer { id: deshacerFin; interval: 6000; onTriggered: win.borrada = null }
    onClosing: guardarYa()

    Component.onCompleted: {
        notas = JSON.parse(Puente.cargar())
        refrescar()
        if (lista.count) abrir(lista.get(0).nid)
    }

    Shortcut { sequences: [StandardKey.New]; onActivated: if (!win.eligiendo) win.nueva() }
    Shortcut { sequences: [StandardKey.Close, StandardKey.Quit]; onActivated: win.close() }
    Shortcut { sequences: [StandardKey.Find, "Ctrl+H"]; onActivated: if (!win.eligiendo) win.abrirHallar() }
    Shortcut { sequence: "Ctrl+Shift+F"; onActivated: campoBusca.forceActiveFocus() }
    Shortcut { sequences: [StandardKey.Open]; onActivated: if (!win.eligiendo) dialogoAbrir.open() }
    Shortcut { sequences: [StandardKey.Save]; onActivated: if (!win.eligiendo) win.guardarEnCarpeta() }
    Shortcut { sequence: "Ctrl+Shift+S"; onActivated: if (!win.eligiendo) win.pedirExportar() }
    Shortcut { sequences: [StandardKey.ZoomIn, "Ctrl+="]; onActivated: win.cambiarLetra(1) }
    Shortcut { sequences: [StandardKey.ZoomOut]; onActivated: win.cambiarLetra(-1) }
    Shortcut { sequence: "Escape"; enabled: win.hallando; onActivated: win.cerrarHallar() }

    // ---------- menú de edición (en lugar del genérico de Qt) ----------
    // Lo abre Puente al pedir el menú contextual; devuelve falso si ahí no hay texto
    function menuEn(x, y, conTeclado) {
        var campos = [campoHallar, campoPor, campoTitulo, campoBusca, area]
        for (var i = 0; i < campos.length; i++) {
            var c = campos[i]
            if (!c.visible || eligiendo) continue
            var donde = c === area ? area.parent.parent : c     // la nota: todo el hueco visible
            var p = donde.mapFromItem(marco, x, y)
            if (conTeclado ? !c.activeFocus : !donde.contains(p)) continue
            if (conTeclado) { var q = c.mapToItem(marco, c.cursorRectangle.x, c.cursorRectangle.y + c.cursorRectangle.height); x = q.x; y = q.y }
            c.forceActiveFocus()
            menuTexto.para(c, x, y)
            return true
        }
        if (!eligiendo) menuTexto.general(x, y)
        return false
    }

    MenuIsla {
        id: menuTexto
        oscuro: win.oscuro
        detras: marco
        toma: false     // el campo conserva el foco y lo seleccionado
        function hacer(c, que) {
            if (que === "selectAll") c.selectAll()
            else if (que === "borrar") c.remove(c.selectionStart, c.selectionEnd)
            else c[que]()
            // estos dos solo avisan al teclear
            if (c === campoTitulo) win.tocar("titulo", c.text)
            if (c === campoHallar) win.hallar(0)
        }
        function para(c, x, y) {
            var p = marco.mapToItem(menuTexto, x, y), hay = c.selectionEnd > c.selectionStart
            var fila = (t, que, atajo, activo) => ({ t: t, atajo: atajo, activo: activo, f: () => hacer(c, que) })
            abrir(p.x, p.y, [
                { t: "Cortar", g: "cortar", c: "#e0489c", f: () => hacer(c, "cut"), activo: hay },
                { t: "Copiar", g: "copiar", c: "#2f7bff", f: () => hacer(c, "copy"), activo: hay },
                { t: "Pegar", g: "pegar", c: "#8a4be8", f: () => hacer(c, "paste"), activo: c.canPaste },
                { t: "Todo", g: "todo", c: "#5a6478", f: () => hacer(c, "selectAll"), activo: c.length > 0 }
            ], [
                [fila("Deshacer", "undo", "Ctrl+Z", c.canUndo), fila("Rehacer", "redo", "Ctrl+Shift+Z", c.canRedo), fila("Eliminar", "borrar", "", hay)],
                [{ t: "Nueva nota", atajo: "Ctrl+N", f: () => win.nueva() }, { t: "Buscar en la nota", atajo: "Ctrl+F", f: () => win.abrirHallar() }]
            ])
        }
        function general(x, y) {
            var p = marco.mapToItem(menuTexto, x, y)
            abrir(p.x, p.y, [
                { t: "Nueva", g: "nota", c: "#2f7bff", f: () => win.nueva() },
                { t: "Buscar", g: "buscar", c: "#8a4be8", f: () => campoBusca.forceActiveFocus() },
                { t: "Exportar", g: "enviar", c: "#2e9d6a", f: () => win.pedirExportar(), activo: !!win.nota },
                { t: "Borrar", g: "basura", c: "#e5484d", f: () => win.borrar(), activo: !!win.nota }
            ], [
                [{ t: "Letra más grande", atajo: "Ctrl++", f: () => win.cambiarLetra(1) }, { t: "Letra más pequeña", atajo: "Ctrl+-", f: () => win.cambiarLetra(-1) }],
                [{ t: "Abrir un archivo…", atajo: "Ctrl+O", f: () => dialogoAbrir.open() }, { t: "Guardar en una carpeta", atajo: "Ctrl+S", f: () => win.guardarEnCarpeta() }]
            ])
        }
    }

    component Boton: AbstractButton {
        id: bt
        property bool principal: false
        implicitHeight: 32; leftPadding: 14; rightPadding: 14
        hoverEnabled: true
        scale: down ? 0.94 : 1
        Behavior on scale { NumberAnimation { duration: 220; easing.type: Easing.OutBack } }
        contentItem: Label { text: bt.text; color: bt.principal ? "white" : win.texto; font.weight: Font.DemiBold; horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter }
        background: Rectangle { radius: height / 2; color: bt.principal ? (bt.hovered ? "#2b93ff" : "#0a84ff") : (bt.hovered ? win.linea : win.suave) }
    }
    component Campo: TextField {
        id: cp
        color: win.texto; placeholderTextColor: win.sub
        leftPadding: 14; persistentSelection: true
        background: Rectangle { implicitHeight: 32; radius: 16; color: win.suave; border.color: cp.activeFocus ? "#0a84ff" : win.linea }
    }
    component Semaforo: Row {
        id: sem
        spacing: 8
        HoverHandler { id: sobre }
        Repeater {
            model: win.derecha ? [["#febc2e", "–", 1], ["#28c840", "+", 2], ["#ff5f57", "×", 0]] : [["#ff5f57", "×", 0], ["#febc2e", "–", 1], ["#28c840", "+", 2]]
            delegate: Rectangle {
                required property var modelData
                width: 13; height: 13; radius: 6.5
                color: win.active || sobre.hovered ? modelData[0] : win.linea
                Text { anchors.centerIn: parent; anchors.verticalCenterOffset: -0.5; visible: sobre.hovered; text: parent.modelData[1]; color: "#99000000"; font.pixelSize: 11; font.weight: Font.Bold }
                MouseArea {
                    anchors.fill: parent; anchors.margins: -3
                    onClicked: { var k = parent.modelData[2]; if (k === 0) win.close(); else if (k === 1) win.showMinimized(); else win.maxed ? win.showNormal() : win.showMaximized() }
                }
            }
        }
    }

    Rectangle {
        id: marco
        anchors.fill: parent
        radius: win.r
        color: Qt.rgba(pal.window.r, pal.window.g, pal.window.b, Puente.vidrio() / 100)
        border.width: win.maxed ? 0 : 1
        border.color: win.oscuro ? Qt.rgba(1, 1, 1, 0.16) : Qt.rgba(1, 1, 1, 0.65)

        // arrastrar el fondo mueve la ventana
        MouseArea {
            anchors.fill: parent
            DragHandler { target: null; onActiveChanged: if (active) win.startSystemMove() }
            onDoubleClicked: win.maxed ? win.showNormal() : win.showMaximized()
        }
        Semaforo { z: 3; x: win.derecha ? marco.width - width - 16 : 18; y: 17 }

        // ---------- elegir aplicación ----------
        Item {
            anchors.fill: parent
            visible: opacity > 0
            opacity: win.eligiendo ? 1 : 0
            Behavior on opacity { NumberAnimation { duration: 250 } }
            Column {
                anchors.centerIn: parent
                spacing: 28
                scale: win.eligiendo ? 1 : 0.92
                Behavior on scale { NumberAnimation { duration: 420; easing.type: Easing.OutBack } }
                Column {
                    anchors.horizontalCenter: parent.horizontalCenter
                    spacing: 6
                    Label { anchors.horizontalCenter: parent.horizontalCenter; text: "¿Dónde quieres tus notas?"; color: win.texto; font.pixelSize: 30; font.weight: Font.ExtraBold }
                    Label { anchors.horizontalCenter: parent.horizontalCenter; text: "Puedes cambiarlo cuando quieras."; color: win.sub; font.pixelSize: 15 }
                }
                Row {
                    spacing: 16
                    Repeater {
                        model: [
                            { id: "isla", nombre: "Notas de Isla", sub: "La de IslaUI. Sin cuenta y sin internet: se quedan en tu equipo.", a: "#35d6ff", b: "#6a5cff" },
                            { id: "keep", nombre: "Google Keep", sub: "Sincronizadas con tu cuenta de Google y tu teléfono.", a: "#ffd60a", b: "#ff9f0a" },
                            { id: "onenote", nombre: "OneNote", sub: "Sincronizadas con tu cuenta de Microsoft.", a: "#c77dff", b: "#7b2ff7" }
                        ]
                        delegate: AbstractButton {
                            id: ficha
                            required property var modelData
                            width: 228; height: 250
                            hoverEnabled: true
                            Accessible.name: modelData.nombre
                            scale: down ? 0.96 : hovered ? 1.04 : 1
                            Behavior on scale { NumberAnimation { duration: 320; easing.type: Easing.OutBack } }
                            background: Rectangle {
                                radius: 26; color: ficha.hovered ? win.linea : win.suave
                                border.width: Puente.elegido() === ficha.modelData.id ? 2 : 1
                                border.color: Puente.elegido() === ficha.modelData.id ? "#0a84ff" : win.linea
                            }
                            contentItem: Item {
                                Rectangle {
                                    anchors.horizontalCenter: parent.horizontalCenter; y: 20
                                    width: 84; height: 84; radius: 24
                                    gradient: Gradient {
                                        GradientStop { position: 0; color: ficha.modelData.a }
                                        GradientStop { position: 1; color: ficha.modelData.b }
                                    }
                                    Column {
                                        anchors.centerIn: parent; spacing: 8
                                        Repeater {
                                            model: [44, 44, 28]
                                            delegate: Rectangle { required property int modelData; width: modelData; height: 6; radius: 3; color: "white" }
                                        }
                                    }
                                }
                                Label { y: 126; width: parent.width; horizontalAlignment: Text.AlignHCenter; text: ficha.modelData.nombre; color: win.texto; font.pixelSize: 18; font.weight: Font.Bold }
                                Label { y: 158; x: 10; width: parent.width - 20; horizontalAlignment: Text.AlignHCenter; wrapMode: Text.WordWrap; text: ficha.modelData.sub; color: win.sub; font.pixelSize: 13 }
                            }
                            onClicked: {
                                Puente.elegir(modelData.id)
                                if (modelData.id === "isla") win.eligiendo = false
                                else cierre.start()
                            }
                        }
                    }
                }
            }
            Timer { id: cierre; interval: 250; onTriggered: win.close() }
        }

        // ---------- Notas de Isla ----------
        RowLayout {
            anchors.fill: parent
            spacing: 0
            visible: opacity > 0
            opacity: win.eligiendo ? 0 : 1
            Behavior on opacity { NumberAnimation { duration: 250 } }

            Rectangle {
                Layout.preferredWidth: 280; Layout.fillHeight: true; Layout.margins: 8
                radius: 16; color: win.suave
                ColumnLayout {
                    anchors.fill: parent; anchors.margins: 10; anchors.topMargin: 38
                    spacing: 10
                    TextField {
                        id: campoBusca
                        Layout.fillWidth: true
                        placeholderText: "Buscar"; placeholderTextColor: win.sub; color: win.texto
                        leftPadding: 14
                        background: Rectangle { implicitHeight: 32; radius: 16; color: win.suave; border.color: campoBusca.activeFocus ? "#0a84ff" : win.linea }
                        onTextChanged: { win.busca = text; win.refrescar() }
                    }
                    ListView {
                        id: vista
                        Layout.fillWidth: true; Layout.fillHeight: true
                        clip: true; spacing: 6
                        model: lista
                        boundsBehavior: Flickable.StopAtBounds
                        add: Transition { ParallelAnimation {
                            NumberAnimation { property: "opacity"; from: 0; to: 1; duration: 250 }
                            NumberAnimation { property: "scale"; from: 0.8; to: 1; duration: 380; easing.type: Easing.OutBack } } }
                        remove: Transition { NumberAnimation { property: "opacity"; to: 0; duration: 180 } }
                        displaced: Transition { NumberAnimation { properties: "y"; duration: 320; easing.type: Easing.OutCubic } NumberAnimation { properties: "opacity,scale"; to: 1; duration: 150 } }
                        move: Transition { NumberAnimation { properties: "y"; duration: 320; easing.type: Easing.OutCubic } }
                        delegate: AbstractButton {
                            id: fila
                            required property string nid
                            required property string titulo
                            required property string resumen
                            required property string color
                            required property bool fija
                            required property double cambio
                            width: vista.width; height: 66
                            hoverEnabled: true
                            background: Rectangle { radius: 12; color: win.actual === fila.nid ? "#0a84ff" : fila.hovered ? win.linea : "transparent" }
                            contentItem: Item {
                                Rectangle { x: 10; y: 12; width: 5; height: parent.height - 24; radius: 3; color: fila.color }
                                Column {
                                    x: 24; anchors.verticalCenter: parent.verticalCenter; width: parent.width - 34; spacing: 2
                                    Label { width: parent.width; elide: Text.ElideRight; text: (fila.fija ? "★ " : "") + (fila.titulo || "Sin título"); color: win.actual === fila.nid ? "white" : win.texto; font.weight: Font.DemiBold }
                                    Label { width: parent.width; elide: Text.ElideRight; textFormat: Text.PlainText
                                            text: Qt.formatDate(new Date(fila.cambio), "d MMM") + "  " + fila.resumen; color: win.actual === fila.nid ? "#d9ffffff" : win.sub; font.pixelSize: 12 }
                                }
                            }
                            onClicked: win.abrir(nid)
                        }
                    }
                    Boton { Layout.fillWidth: true; principal: true; text: "+  Nota nueva"; onClicked: win.nueva() }
                    Boton { Layout.fillWidth: true; text: "Cambiar de aplicación"; onClicked: { win.guardarYa(); win.eligiendo = true } }
                }
            }

            Item {
                Layout.fillWidth: true; Layout.fillHeight: true
                Column {
                    anchors.centerIn: parent; spacing: 14
                    visible: !win.nota
                    Label { anchors.horizontalCenter: parent.horizontalCenter; text: win.busca ? "Sin resultados" : "Aún no hay notas"; color: win.sub; font.pixelSize: 18 }
                    Boton { anchors.horizontalCenter: parent.horizontalCenter; principal: true; visible: !win.busca; text: "Escribir la primera"; onClicked: win.nueva() }
                    Boton { anchors.horizontalCenter: parent.horizontalCenter; visible: !win.busca; text: "Abrir un archivo…"; onClicked: dialogoAbrir.open() }
                }
                ColumnLayout {
                    id: hoja
                    anchors.fill: parent; anchors.margins: 18; anchors.topMargin: 12
                    visible: !!win.nota
                    spacing: 10
                    transformOrigin: Item.Center
                    ParallelAnimation {
                        id: entraHoja
                        NumberAnimation { target: hoja; property: "scale"; from: 0.96; to: 1; duration: 380; easing.type: Easing.OutBack }
                        NumberAnimation { target: hoja; property: "opacity"; from: 0; to: 1; duration: 220 }
                    }
                    RowLayout {
                        Layout.fillWidth: true
                        Layout.rightMargin: win.derecha ? 70 : 0
                        spacing: 8
                        Repeater {
                            model: win.colores
                            delegate: AbstractButton {
                                required property string modelData
                                implicitWidth: 20; implicitHeight: 20
                                Accessible.name: "Color de la nota"
                                background: Rectangle {
                                    radius: 10; color: parent.modelData
                                    border.width: win.nota && win.nota.color === parent.modelData ? 2 : 0; border.color: win.texto
                                }
                                onClicked: win.tocar("color", modelData, true)
                            }
                        }
                        Item { Layout.fillWidth: true }
                        Boton { text: "☐ Casilla"; onClicked: { area.insert(area.cursorPosition, (area.cursorPosition > 0 && area.getText(area.cursorPosition - 1, area.cursorPosition) !== "\n" ? "\n" : "") + "☐ "); area.forceActiveFocus() } }
                        Boton { text: win.nota && win.nota.fija ? "★ Fijada" : "☆ Fijar"; onClicked: win.tocar("fija", !win.nota.fija, true) }
                        Boton { text: "IslaDrop"; onClicked: win.compartir() }
                        Boton { text: "Borrar"; onClicked: win.borrar() }
                    }
                    Item {   // buscar y reemplazar
                        Layout.fillWidth: true
                        Layout.preferredHeight: win.hallando ? barraHallar.implicitHeight : 0
                        Behavior on Layout.preferredHeight { NumberAnimation { duration: 280; easing.type: Easing.OutCubic } }
                        clip: true
                        visible: win.hallando || height > 0     // oculto del todo no podría crecer
                        ColumnLayout {
                            id: barraHallar
                            width: parent.width; spacing: 6
                            RowLayout {
                                Layout.fillWidth: true; spacing: 6
                                Campo { id: campoHallar; Layout.fillWidth: true; placeholderText: "Buscar en la nota"; onTextEdited: win.hallar(0); onAccepted: win.ir(win.cual + 1) }
                                Label { Layout.preferredWidth: 46; horizontalAlignment: Text.AlignHCenter; color: win.sub; text: campoHallar.text ? (win.cual + 1) + "/" + win.hallados.length : "" }
                                Boton { text: "‹"; Accessible.name: "Anterior"; onClicked: win.ir(win.cual - 1) }
                                Boton { text: "›"; Accessible.name: "Siguiente"; onClicked: win.ir(win.cual + 1) }
                                Boton { text: "×"; Accessible.name: "Cerrar búsqueda"; onClicked: win.cerrarHallar() }
                            }
                            RowLayout {
                                Layout.fillWidth: true; spacing: 6
                                Campo { id: campoPor; Layout.fillWidth: true; placeholderText: "Reemplazar por"; onAccepted: win.reemplazar() }
                                Boton { text: "Reemplazar"; onClicked: win.reemplazar() }
                                Boton { text: "Todo"; onClicked: win.reemplazarTodo() }
                            }
                        }
                    }
                    Rectangle {
                        Layout.fillWidth: true; Layout.fillHeight: true
                        radius: 20
                        readonly property color tinta: win.nota ? win.nota.color : win.colores[0]
                        color: Qt.rgba(tinta.r, tinta.g, tinta.b, win.oscuro ? 0.10 : 0.16)
                        Behavior on color { ColorAnimation { duration: 300 } }
                        ColumnLayout {
                            anchors.fill: parent; anchors.margins: 20
                            spacing: 8
                            TextField {
                                id: campoTitulo
                                Layout.fillWidth: true
                                placeholderText: "Título"; placeholderTextColor: win.sub; color: win.texto
                                font.pixelSize: 26; font.weight: Font.ExtraBold
                                background: null; padding: 0
                                onTextEdited: win.tocar("titulo", text)
                                onAccepted: area.forceActiveFocus()
                            }
                            ScrollView {
                                Layout.fillWidth: true; Layout.fillHeight: true
                                TextArea {
                                    id: area
                                    placeholderText: "Escribe aquí…"; placeholderTextColor: win.sub; color: win.texto
                                    textFormat: TextEdit.PlainText
                                    wrapMode: TextEdit.Wrap; selectByMouse: true
                                    font.pixelSize: win.letra
                                    persistentSelection: true
                                    selectionColor: "#0a84ff"; selectedTextColor: "white"
                                    background: null; padding: 0
                                    onTextChanged: if (win.nota && text !== win.nota.texto) win.tocar("texto", text)
                                    // un clic en la casilla la marca o desmarca
                                    TapHandler {
                                        onTapped: e => {
                                            var p = area.positionAt(e.position.x, e.position.y)
                                            for (var i = p; i >= Math.max(0, p - 1); i--) {
                                                var c = area.getText(i, i + 1), q = area.positionToRectangle(i)
                                                if ((c === "☐" || c === "☑") && e.position.x >= q.x - 2 && e.position.x <= q.x + 22) {
                                                    area.remove(i, i + 1); area.insert(i, c === "☐" ? "☑" : "☐"); return
                                                }
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }
                    RowLayout {   // palabras, tamaño de letra y archivos
                        Layout.fillWidth: true
                        spacing: 6
                        Label {
                            Layout.fillWidth: true; elide: Text.ElideRight; color: win.sub; font.pixelSize: 12; leftPadding: 6
                            readonly property int palabras: win.nota ? win.contar(win.nota.texto) : 0
                            text: palabras + (palabras === 1 ? " palabra" : " palabras")
                        }
                        Boton { text: "A−"; Accessible.name: "Letra más pequeña"; enabled: win.letra > 11; opacity: enabled ? 1 : 0.4; onClicked: win.cambiarLetra(-1) }
                        Boton { text: "A+"; Accessible.name: "Letra más grande"; enabled: win.letra < 34; opacity: enabled ? 1 : 0.4; onClicked: win.cambiarLetra(1) }
                        Boton { text: "Buscar"; onClicked: win.hallando ? win.cerrarHallar() : win.abrirHallar() }
                        Boton { text: "Abrir…"; onClicked: dialogoAbrir.open() }
                        Boton { text: "Exportar…"; onClicked: win.pedirExportar() }
                        AbstractButton {   // guardar, con su icono de disquete
                            id: btGuardar
                            implicitWidth: 40; implicitHeight: 32
                            hoverEnabled: true
                            Accessible.name: "Guardar"
                            ToolTip.visible: hovered; ToolTip.delay: 500; ToolTip.text: "Guardar en Documentos/Notas (Ctrl+S)"
                            scale: down ? 0.92 : 1
                            Behavior on scale { NumberAnimation { duration: 220; easing.type: Easing.OutBack } }
                            onClicked: win.guardarEnCarpeta()
                            background: Rectangle { radius: height / 2; color: btGuardar.hovered ? "#2b93ff" : "#0a84ff" }
                            contentItem: Item {
                                Shape {
                                    anchors.centerIn: parent; width: 18; height: 18
                                    preferredRendererType: Shape.CurveRenderer
                                    ShapePath {
                                        strokeColor: "white"; strokeWidth: 1.6; fillColor: "transparent"
                                        joinStyle: ShapePath.RoundJoin; capStyle: ShapePath.RoundCap
                                        PathSvg { path: "M3 2 H13 L16 5 V15 Q16 16 15 16 H3 Q2 16 2 15 V3 Q2 2 3 2 Z M5 2 V6 H11.5 V2 M5 16 V10 H13 V16" }
                                    }
                                }
                            }
                        }
                    }
                }
                Rectangle {   // deshacer el borrado, o aviso si no se pudo guardar
                    anchors.horizontalCenter: parent.horizontalCenter
                    anchors.bottom: parent.bottom
                    anchors.bottomMargin: win.borrada || win.fallo || win.mensaje ? 62 : -60
                    Behavior on anchors.bottomMargin { NumberAnimation { duration: 380; easing.type: Easing.OutBack } }
                    width: aviso.implicitWidth + 28; height: 46; radius: 23
                    color: "#e61c1c1e"
                    visible: anchors.bottomMargin > -55
                    Row {
                        id: aviso
                        anchors.centerIn: parent; spacing: 14
                        Label { anchors.verticalCenter: parent.verticalCenter; color: "white"; text: win.fallo ? "No se pudo guardar. Revisa el espacio en disco." : win.mensaje || "Nota borrada" }
                        Boton { principal: true; visible: !win.fallo && !win.mensaje && !!win.borrada; text: "Deshacer"; onClicked: win.deshacer() }
                    }
                }
            }
        }
    }

    // bordes para cambiar el tamaño (la ventana no tiene decoración)
    Repeater {
        model: [ Qt.LeftEdge, Qt.RightEdge, Qt.TopEdge, Qt.BottomEdge, Qt.TopEdge | Qt.LeftEdge, Qt.TopEdge | Qt.RightEdge, Qt.BottomEdge | Qt.LeftEdge, Qt.BottomEdge | Qt.RightEdge ]
        delegate: MouseArea {
            required property int modelData
            readonly property bool izq: modelData & Qt.LeftEdge
            readonly property bool der: modelData & Qt.RightEdge
            readonly property bool arr: modelData & Qt.TopEdge
            readonly property bool aba: modelData & Qt.BottomEdge
            visible: !win.maxed
            width: izq || der ? 6 : win.width - 16
            height: arr || aba ? 6 : win.height - 16
            x: izq ? 0 : der ? win.width - width : 8
            y: arr ? 0 : aba ? win.height - height : 8
            cursorShape: (izq && arr) || (der && aba) ? Qt.SizeFDiagCursor : (der && arr) || (izq && aba) ? Qt.SizeBDiagCursor : izq || der ? Qt.SizeHorCursor : Qt.SizeVerCursor
            onPressed: win.startSystemResize(modelData)
        }
    }
}
