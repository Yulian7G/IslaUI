// Pide a KWin el desenfoque solo detrás de las piezas de cristal de una ventana.
#include <KWindowEffects>
#include <QGuiApplication>
#include <QPainterPath>
#include <QQmlExtensionPlugin>
#include <QQuickItem>
#include <QQuickWindow>
#include <QRegion>
#include <QScreen>
#include <QWindow>
#include <cstring>
#include <qqml.h>

class Blur : public QObject
{
    Q_OBJECT
public:
    static bool isRealScreen(QScreen *s)
    {
        return s && !s->name().isEmpty()
            && s->geometry().width() >= 64
            && s->geometry().height() >= 64;
    }

    static QScreen *findTargetScreen(QWindow *win, const QString &screenName)
    {
        const QList<QScreen *> screens = QGuiApplication::screens();
        if (!screenName.isEmpty()) {
            for (QScreen *s : screens) {
                if (isRealScreen(s) && s->name() == screenName)
                    return s;
            }
        }
        if (win && isRealScreen(win->screen()))
            return win->screen();
        for (QScreen *s : screens) {
            if (isRealScreen(s))
                return s;
        }
        return nullptr;
    }

    // Fija la ventana (y su superficie wl-layer-shell si aplica) al monitor indicado por nombre.
    // Devuelve false si todavía no existe ninguna pantalla real (p. ej. monitor suspendido / placeholder).
    Q_INVOKABLE bool pinScreen(QObject *obj, const QString &screenName)
    {
        auto *win = qobject_cast<QWindow *>(obj);
        if (!win)
            return false;
        QScreen *target = findTargetScreen(win, screenName);
        if (!target)
            return false;
        if (win->screen() != target)
            win->setScreen(target);
        for (QObject *child : win->children()) {
            if (child && std::strcmp(child->metaObject()->className(), "LayerShellQt::Window") == 0) {
                if (child->metaObject()->indexOfProperty("wantsToBeOnActiveScreen") >= 0)
                    child->setProperty("wantsToBeOnActiveScreen", false);
                else if (child->metaObject()->indexOfProperty("screenConfiguration") >= 0)
                    child->setProperty("screenConfiguration", 0);
                child->setProperty("screen", QVariant::fromValue(target));
            }
        }
        return true;
    }

    Q_INVOKABLE bool needsRemap(QObject *obj, const QString &screenName)
    {
        auto *win = qobject_cast<QWindow *>(obj);
        if (!win)
            return false;
        QScreen *target = findTargetScreen(win, screenName);
        if (!target)
            return false;
        QScreen *cur = win->screen();
        if (!isRealScreen(cur) || cur->name() != target->name())
            return true;
        for (QObject *child : win->children()) {
            if (child && std::strcmp(child->metaObject()->className(), "LayerShellQt::Window") == 0) {
                QScreen *ls = child->property("screen").value<QScreen *>();
                if (!isRealScreen(ls) || ls->name() != target->name())
                    return true;
            }
        }
        return false;
    }

    // cada elemento: [x, y, ancho, alto, radio, recorteX, recorteY, recorteAncho, recorteAlto]
    Q_INVOKABLE void apply(QQuickItem *item, const QVariantList &rects)
    {
        if (!item || !item->window())
            return;
        QRegion region;
        for (const QVariant &v : rects) {
            const QVariantList r = v.toList();
            if (r.size() < 9)
                continue;
            QPainterPath path;
            path.addRoundedRect(QRectF(r[0].toDouble(), r[1].toDouble(), r[2].toDouble(), r[3].toDouble()), r[4].toDouble(), r[4].toDouble());
            const QRect clip = QRectF(r[5].toDouble(), r[6].toDouble(), r[7].toDouble(), r[8].toDouble()).toAlignedRect();
            region += QRegion(path.toFillPolygon().toPolygon()) & clip;
        }
        // una región vacía significaría "toda la ventana", así que en ese caso se desactiva
        KWindowEffects::enableBlurBehind(item->window(), !region.isEmpty(), region);
    }
};

class IslaBlurPlugin : public QQmlExtensionPlugin
{
    Q_OBJECT
    Q_PLUGIN_METADATA(IID QQmlExtensionInterface_iid)
public:
    void registerTypes(const char *uri) override { qmlRegisterType<Blur>(uri, 1, 0, "Blur"); }
};

#include "plugin.moc"
