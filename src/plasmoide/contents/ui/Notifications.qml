import QtQuick
import QtQml
import org.kde.notificationmanager as NotificationManager
Item {
    id: nroot
    property var host
    property var items: ({})

    NotificationManager.Notifications {
        id: notifModel
        showExpired: false; showDismissed: false; showJobs: false
        groupMode: NotificationManager.Notifications.GroupDisabled
    }

    // «No molestar»: el de la isla o el de Plasma, con las mismas excepciones que las tarjetas de Plasma
    NotificationManager.Settings { id: plasma }
    function inhibited() {
        return nroot.host.dnd || plasma.notificationsInhibitedUntil.getTime() > Date.now() || plasma.notificationsInhibitedByApplication
               || (plasma.inhibitNotificationsWhenFullscreen && plasma.fullscreenFocused)
               || (plasma.inhibitNotificationsWhenScreensMirrored && plasma.screensMirrored)
    }
    function silenced(m) {
        if (!inhibited()) return false
        if (m.urgency === NotificationManager.Notifications.CriticalUrgency && plasma.criticalPopupsInDoNotDisturbMode) return false
        return plasma.doNotDisturbPopupWhitelistedApplications.indexOf(m.desktopEntry) < 0
            && plasma.doNotDisturbPopupWhitelistedServices.indexOf(m.notifyRcName) < 0
    }

    function behaviorOf(d) {
        return d.resident ? NotificationManager.Notifications.None : NotificationManager.Notifications.Close
    }
    // Acción por nombre ("default" = tocar la notificación). Devuelve true si el servicio la ejecutó.
    function invoke(nid, name) {
        var d = items[nid]
        if (!d) return false
        var idx = notifModel.index(d.row, 0)
        if (name === "default") {
            if (!d.hasDefault) return false
            notifModel.invokeDefaultAction(idx, behaviorOf(d))
            return true
        }
        notifModel.invokeAction(idx, name, behaviorOf(d))
        return true
    }
    function reply(nid, text) {
        var d = items[nid]
        if (!d) return false
        notifModel.reply(notifModel.index(d.row, 0), text, behaviorOf(d))
        return true
    }
    function dismiss(nid) {
        var d = items[nid]
        if (d) notifModel.close(notifModel.index(d.row, 0))
    }

    Instantiator {
        model: notifModel
        delegate: QtObject {
            id: d
            property int row: index
            property int nid: model.notificationId
            property bool resident: !!model.resident
            property bool hasDefault: !!model.hasDefaultAction
            property bool ready: false
            property string sig: (model.summary || "") + "\u0001" + (model.body || "") + "\u0001" + (model.updated ? model.updated.getTime() : 0)
            // Las apps como Telegram reutilizan el mismo id al llegar un mensaje nuevo: hay que mostrar también las actualizaciones
            onSigChanged: if (ready) push(true)
            function push(isUpdate) {
                if (!nroot.host) return
                var quiet = nroot.silenced(model)
                if (!isUpdate) {
                    var c = model.created
                    var fresh = c ? (Date.now() - c.getTime()) < 4000 : nroot.host.startupDone
                    if (!fresh) return
                    // Plasma deja el sonido a quien dibuja la tarjeta (antes de Plasma 6.4 no lo entrega: hints no existe)
                    if (!quiet) nroot.host.notificationSound(model.hints)
                }
                var names = model.actionNames || [], labels = model.actionLabels || []
                var acts = []
                for (var i = 0; i < names.length; i++)
                    if (names[i] && names[i] !== "default" && labels[i]) acts.push({ "id": names[i], "label": labels[i] })
                nroot.host.pushNotification(model.summary, model.body, model.applicationIconName || "",
                                            model.applicationName || "", model.desktopEntry || "", model.iconName || "",
                                            { "key": nid, "silenced": quiet, "actions": acts, "urls": (model.urls || []).map(String), "hasDefault": !!model.hasDefaultAction,
                                              "hasReply": !!model.hasReplyAction,
                                              "replyLabel": model.replyActionLabel || "",
                                              "replyHint": model.replyPlaceholderText || "",
                                              "replySubmit": model.replySubmitButtonText || "" })
            }
            Component.onCompleted: {
                nroot.items[nid] = d
                push(false)
                ready = true
            }
            Component.onDestruction: if (nroot.items[nid] === d) delete nroot.items[nid]
        }
    }
}
