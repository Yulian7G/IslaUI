import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts
import Cristal
import CristalBackend

// Ethernet y Wi‑Fi con nmcli: detección automática de adaptadores, conexión y detalles.
Column {
    id: w
    spacing: 14
    property bool hasWifi: Theme.hasWifi
    property bool on: hasWifi && Backend.run("nmcli", ["radio", "wifi"]).trim() === "enabled"
    property var eths: []
    property var ethProfiles: []
    property var nets: []
    property var known: []
    property int scanId: -1
    property int actId: -1
    property string busy: ""
    property string msg: ""

    // nmcli -t separa con ':' y escapa '\:'
    function splitT(l) {
        var out = [], cur = ""
        for (var i = 0; i < l.length; i++) {
            if (l[i] === "\\" && i + 1 < l.length) { cur += l[++i]; continue }
            if (l[i] === ":") { out.push(cur); cur = ""; continue }
            cur += l[i]
        }
        out.push(cur)
        return out
    }
    function readDeviceShow(dev) {
        var out = Backend.run("nmcli", [
            "-t", "-f",
            "GENERAL.STATE,GENERAL.CONNECTION,GENERAL.HWADDR,WIRED-PROPERTIES.CARRIER,CAPABILITIES.SPEED,IP4.ADDRESS,IP4.GATEWAY,IP4.DNS",
            "device", "show", dev
        ])
        var info = { dev: dev, active: false, conn: "", mac: "", carrier: false, speed: "", ip4: "", gateway: "", dns: [] }
        out.split("\n").forEach(function (l) {
            if (!l) return
            var idx = l.indexOf(":")
            if (idx < 0) return
            var k = l.substring(0, idx)
            var v = splitT(l.substring(idx + 1)).join(":")
            if (k === "GENERAL.STATE") info.active = v.indexOf("100") === 0
            else if (k === "GENERAL.CONNECTION") info.conn = (v && v !== "--") ? v : ""
            else if (k === "GENERAL.HWADDR") info.mac = v
            else if (k === "WIRED-PROPERTIES.CARRIER") info.carrier = (v === "on")
            else if (k === "CAPABILITIES.SPEED") info.speed = v
            else if (k.indexOf("IP4.ADDRESS") === 0 && !info.ip4) info.ip4 = v
            else if (k === "IP4.GATEWAY" && v && v !== "--") info.gateway = v
            else if (k.indexOf("IP4.DNS") === 0 && v) info.dns.push(v)
        })
        info.dnsText = info.dns.join(", ")
        return info
    }
    function scan(rescanWifi) {
        var devsRaw = Backend.run("nmcli", ["-t", "-f", "DEVICE,TYPE,STATE", "device"]).split("\n").map(splitT)
        var wifiFound = false, ethList = []
        devsRaw.forEach(function (d) {
            if (d[1] === "wifi") wifiFound = true
            else if (d[1] === "ethernet" && d[2] !== "unmanaged" && d[0]) ethList.push(readDeviceShow(d[0]))
        })
        hasWifi = wifiFound
        Theme.hasWifi = wifiFound
        Theme.hasEthernet = ethList.length > 0
        eths = ethList

        var conns = Backend.run("nmcli", ["-t", "-f", "NAME,TYPE,DEVICE", "connection", "show"]).split("\n").map(splitT)
        known = conns.filter(p => p[1] === "802-11-wireless").map(p => p[0])
        ethProfiles = conns.filter(p => p[1] === "802-3-ethernet").map(p => ({ name: p[0], active: !!(p[2] && p[2] !== "--") }))

        if (!wifiFound || !on) { nets = []; return }
        scanId = Backend.runAsync("nmcli", ["-t", "-f", "IN-USE,SSID,SECURITY,SIGNAL", "device", "wifi", "list", "--rescan", rescanWifi ? "auto" : "no"])
    }
    function toggleEth(d) {
        if (!d || busy) return
        busy = d.dev; msg = ""
        actId = Backend.runAsync("nmcli", ["-w", "2", "device", d.active ? "disconnect" : "connect", d.dev])
    }
    function activateEthProfile(name) {
        if (!name || busy) return
        busy = name; msg = ""
        actId = Backend.runAsync("nmcli", ["connection", "up", "id", name])
    }
    function connectTo(n, pass) {
        busy = n.ssid; msg = ""
        if (n.active) actId = Backend.runAsync("nmcli", ["connection", "down", "id", n.ssid])
        else if (known.indexOf(n.ssid) >= 0) actId = Backend.runAsync("nmcli", ["connection", "up", "id", n.ssid])
        else if (pass !== undefined) actId = Backend.runAsync("nmcli", ["device", "wifi", "connect", n.ssid, "password", pass])
        else actId = Backend.runAsync("nmcli", ["device", "wifi", "connect", n.ssid])
    }

    Connections {
        target: Backend
        function onProcessFinished(id, code, out) {
            if (id === w.scanId) {
                var seen = {}, list = []
                out.split("\n").forEach(function (l) {
                    var p = w.splitT(l)
                    if (p.length < 4 || !p[1] || seen[p[1]]) return
                    seen[p[1]] = 1
                    list.push({ active: p[0] === "*", ssid: p[1], secure: p[2] !== "" && p[2] !== "--", signal: parseInt(p[3]) || 0 })
                })
                list.sort((a, b) => (b.active - a.active) || (b.signal - a.signal))
                w.nets = list
            } else if (id === w.actId) {
                w.busy = ""
                w.msg = code === 0 ? "" : "No se pudo completar la acción: " + out.trim().split("\n").pop()
                w.scan(false)
            }
        }
    }
    Component.onCompleted: scan(true)
    Timer { interval: 5000; running: w.visible && (w.on || w.eths.length > 0); repeat: true; onTriggered: w.scan(false) }

    // ================= ETHERNET =================
    Label { visible: w.eths.length > 0 && w.hasWifi; text: "Ethernet"; color: Theme.text; font.weight: Font.DemiBold; leftPadding: 6 }
    Repeater {
        model: w.eths
        delegate: Card {
            width: parent.width
            TextRow {
                width: parent.width; first: true
                icon: "c-ethernet"
                label: modelData.conn || ("Ethernet (" + modelData.dev + ")")
                sub: modelData.active
                    ? ("Conectado" + (modelData.speed && modelData.speed !== "unknown" ? " · " + modelData.speed : ""))
                    : (modelData.carrier ? "Cable conectado · Desconectado" : "Cable desconectado")
                BusyIndicator { visible: w.busy === modelData.dev; implicitWidth: 22; implicitHeight: 22; running: visible }
                GSwitch {
                    checked: modelData.active
                    enabled: (modelData.carrier || modelData.active) && w.busy !== modelData.dev
                    onToggled: w.toggleEth(modelData)
                }
            }
            TextRow {
                width: parent.width
                icon: modelData.active ? "g-ethernet" : "g-ethernet-off"
                label: "Adaptador " + modelData.dev
                sub: modelData.mac ? "MAC: " + modelData.mac : ""
                Label {
                    text: modelData.active ? "Enlace activo" : (modelData.carrier ? "Inactivo" : "Sin cable")
                    color: modelData.active ? Theme.accent : Theme.sub
                }
            }
            TextRow {
                visible: !!modelData.ip4
                width: parent.width
                label: "Dirección IPv4"
                sub: (modelData.gateway ? "Puerta de enlace: " + modelData.gateway : "")
                   + (modelData.dnsText ? (modelData.gateway ? " · DNS: " : "DNS: ") + modelData.dnsText : "")
                Label {
                    text: modelData.ip4
                    color: Theme.text
                    font.weight: Font.Medium
                }
            }
        }
    }

    Label { visible: w.ethProfiles.length > 1; text: "Perfiles por cable"; color: Theme.text; font.weight: Font.DemiBold; leftPadding: 6 }
    Card {
        width: parent.width
        visible: w.ethProfiles.length > 1
        Repeater {
            model: w.ethProfiles
            delegate: TextRow {
                width: parent.width
                first: index === 0
                icon: modelData.active ? "g-ethernet" : "g-ethernet-off"
                label: modelData.name
                sub: modelData.active ? "Perfil activo" : "Perfil guardado"
                clickable: !modelData.active && !w.busy
                onClicked: w.activateEthProfile(modelData.name)
                BusyIndicator { visible: w.busy === modelData.name; implicitWidth: 22; implicitHeight: 22; running: visible }
                Label {
                    visible: w.busy !== modelData.name
                    text: modelData.active ? "Activa" : "Conectar"
                    color: modelData.active ? Theme.sub : Theme.accent
                }
            }
        }
    }

    // ================= WI‑FI =================
    Label { visible: w.hasWifi && w.eths.length > 0; text: "Wi‑Fi"; color: Theme.text; font.weight: Font.DemiBold; leftPadding: 6 }
    Card {
        width: parent.width
        visible: w.hasWifi
        TextRow {
            width: parent.width; first: true
            icon: "c-wifi"
            label: "Wi‑Fi"
            sub: w.on ? (w.nets.length && w.nets[0].active ? "Conectado a " + w.nets[0].ssid : "Activado") : "Desactivado"
            GSwitch {
                checked: w.on
                onToggled: {
                    Backend.run("nmcli", ["radio", "wifi", checked ? "on" : "off"])
                    w.on = checked
                    scanDelay.start()
                }
            }
        }
    }
    Timer { id: scanDelay; interval: 1500; onTriggered: w.scan(true) }

    Card {
        width: parent.width
        visible: !w.hasWifi && w.eths.length === 0
        TextRow {
            width: parent.width; first: true
            icon: "g-ethernet-off"
            label: "Sin adaptadores de red"
            sub: "No se detectó ninguna interfaz Ethernet ni Wi‑Fi."
        }
    }

    Label { visible: !!w.msg; text: w.msg; color: "#e5484d"; leftPadding: 8; width: parent.width; wrapMode: Text.WordWrap }

    Label { visible: w.hasWifi && w.on; text: "Redes disponibles"; color: Theme.text; font.weight: Font.DemiBold; leftPadding: 6 }
    Card {
        width: parent.width
        visible: w.hasWifi && w.on
        TextRow {
            visible: w.nets.length === 0
            width: parent.width; first: true
            label: "Buscando redes…"
            BusyIndicator { implicitWidth: 22; implicitHeight: 22; running: true }
        }
        Repeater {
            model: w.nets
            delegate: TextRow {
                width: parent.width
                first: index === 0
                icon: "g-wifi-" + (modelData.signal > 75 ? 4 : modelData.signal > 50 ? 3 : modelData.signal > 25 ? 2 : 1) + (modelData.secure ? "-lock" : "")
                label: modelData.ssid
                sub: modelData.active ? "Conectada" : (w.known.indexOf(modelData.ssid) >= 0 ? "Guardada" : (modelData.secure ? "Protegida" : "Abierta"))
                clickable: true
                onClicked: {
                    if (!modelData.active && modelData.secure && w.known.indexOf(modelData.ssid) < 0) { pw.net = modelData; pw.open() }
                    else w.connectTo(modelData)
                }
                BusyIndicator { visible: w.busy === modelData.ssid; implicitWidth: 22; implicitHeight: 22; running: visible }
                Label { text: modelData.active ? "Desconectar" : "Conectar"; color: Theme.accent; visible: w.busy !== modelData.ssid }
            }
        }
    }

    Popup {
        id: pw
        property var net: ({})
        x: (w.width - width) / 2
        y: 60
        modal: true
        width: 360
        padding: 20
        onOpened: pass.forceActiveFocus()
        background: Rectangle { radius: 16; color: Theme.popup; border.color: Theme.line }
        contentItem: Column {
            spacing: 12
            Label { text: "Contraseña de «" + (pw.net.ssid || "") + "»"; color: Theme.text; font.weight: Font.Bold; width: parent.width; wrapMode: Text.WordWrap }
            TextField {
                id: pass
                width: parent.width
                echoMode: TextInput.Password
                color: Theme.text
                placeholderText: "Contraseña"
                background: Rectangle { radius: 8; color: Theme.ctl; border.color: pass.activeFocus ? Theme.accent : Theme.line }
                Keys.onReturnPressed: ok.clicked()
            }
            Row {
                anchors.right: parent.right
                spacing: 8
                GButton { text: "Cancelar"; onClicked: { pass.text = ""; pw.close() } }
                GButton { id: ok; text: "Conectar"; primary: true; enabled: pass.text.length >= 8
                          onClicked: { w.connectTo(pw.net, pass.text); pass.text = ""; pw.close() } }
            }
        }
    }
}