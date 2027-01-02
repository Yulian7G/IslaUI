// Estilo "Isla": controles redondeados y ventanas de cristal para las aplicaciones Qt.
// Parte del estilo Fusion (incluido en Qt) y redibuja encima los controles visibles.
#include <QIcon>
#include <QLineEdit>
#include <QSettings>
#include <QDir>
#include <QApplication>
#include <QQuickItem>
#include <QQuickWidget>
#include <QQuickWindow>
#include <QSGRendererInterface>
#include <QTimer>
#include <QStandardPaths>
#include <QApplication>
#include <QAbstractScrollArea>
#include <QAbstractItemView>
#include <QCheckBox>
#include <QComboBox>
#include <QDialog>
#include <QEvent>
#include <QFileInfo>
#include <QGraphicsView>
#include <QLinearGradient>
#include <QMainWindow>
#include <QMenu>
#include <QPainter>
#include <QPainterPath>
#include <QPaintEvent>
#include <QProxyStyle>
#include <QRadioButton>
#include <QScrollBar>
#include <QSlider>
#include <QStyleFactory>
#include <QStyleOption>
#include <QSurfaceFormat>
#include <QStylePlugin>
#include <QTabBar>
#include <QToolButton>
#include <QWindow>
#ifdef HAVE_KWS
#include <KWindowEffects>
#endif

// Mismo material que la barra y el centro de control del plasmoide
// Misma receta que tus apps: tinte (30,30,32) con la opacidad «glass» de Configuración (62 % si no existe)
static int glassAlpha()
{
    const QSettings s(QDir::homePath() + QStringLiteral("/.config/cristalsettingsrc"), QSettings::IniFormat);
    return qBound(20, s.value(QStringLiteral("glass"), 62).toInt(), 100) * 255 / 100;
}
static const int WINDOW_ALPHA = glassAlpha();
static const int MENU_ALPHA = WINDOW_ALPHA;
static const int TIP_ALPHA = qMin(255, WINDOW_ALPHA + 25);   // los globos, algo más densos: son letra pequeña
static const qreal MENU_RADIUS = 18;
// Los menús llevan el diseño del menú del escritorio: cada grupo de opciones en su tarjeta.
// Si un menú trae controles propios (como el del escritorio), no se le añade nada
static bool conTarjetas(const QWidget *w)
{
    const auto *m = qobject_cast<const QMenu *>(w);
    if (!m || !m->property("islaGlass").toBool()) return false;
    // (las opciones con submenú de KDE son QWidgetAction, pero dentro del menú no ponen ningún control)
    for (QObject *o : m->children()) {
        const auto *control = qobject_cast<QWidget *>(o);
        if (control && !control->isWindow()) return false;
    }
    return true;
}
// Modo claro: lo decide la paleta de la aplicación (cambia sin reinstalar ni reiniciar)
static bool claro() { return QGuiApplication::palette().color(QPalette::Window).lightness() > 128; }
static QColor tinta(int a) { return claro() ? QColor(0, 0, 0, a) : QColor(255, 255, 255, a); }
static QColor tinte() { return claro() ? QColor(243, 243, 247) : QColor(30, 30, 32); }
static const qreal TITLE = 38;             // alto de la barra de ventana
static const qreal RADIUS = 9;

// programas que no deben tener ventana translúcida (vídeo, OpenGL, escritorio o su propio cristal)
static bool opaqueApp()
{
    static const QStringList no = {
        "plasmashell", "kwin_wayland", "kwin_x11", "kscreenlocker_greet", "ksplashqml", "ksmserver-logout-greeter",
        "krunner", "sddm-greeter", "sddm-greeter-qt6", "konsole", "yakuake", "kinfocenter",
        "plasma-discover", "kdenlive", "haruna", "dragon", "vlc", "obs", "spectacle", "krita",
        "xdg-desktop-portal-kde", "polkit-kde-authentication-agent-1"};
    static const bool r = no.contains(QFileInfo(QCoreApplication::applicationFilePath()).fileName());
    return r;
}

static QColor alpha(QColor c, int a) { c.setAlpha(a); return c; }

static void rounded(QPainter *p, const QRectF &r, qreal rad, const QColor &fill, const QColor &line = Qt::transparent)
{
    p->save();
    p->setRenderHint(QPainter::Antialiasing);
    p->setPen(line.alpha() ? QPen(line, 1) : QPen(Qt::NoPen));
    p->setBrush(fill);
    p->drawRoundedRect(line.alpha() ? r.adjusted(.5, .5, -.5, -.5) : r, rad, rad);
    p->restore();
}

// Filo de luz en diagonal (LiquidRim.qml): fuerte arriba a la izquierda y abajo a la derecha.
// "space" es el rectángulo sobre el que se reparte el degradado.
static void liquidRim(QPainter *p, const QRectF &r, qreal rad, const QRectF &space, qreal k = 1)
{
    QLinearGradient g(space.topLeft(), space.topLeft() + QPointF(qMin(space.width(), space.height() * 2), space.height()));
    const auto white = [](qreal a) { return QColor(255, 255, 255, qBound(0, qRound(a * 255), 255)); };
    g.setColorAt(0.0, white(0.55 * k));
    g.setColorAt(0.35, white(0.55 * k * 0.12));
    g.setColorAt(0.65, white(0.35 * k * 0.10));
    g.setColorAt(1.0, white(0.35 * k));
    p->save();
    p->setRenderHint(QPainter::Antialiasing);
    p->setBrush(Qt::NoBrush);
    p->setPen(QPen(QBrush(g), 1));
    p->drawRoundedRect(r.adjusted(.6, .6, -.6, -.6), rad, rad);
    p->restore();
}

// pieza de cristal del centro de control: degradado suave, borde fino y filo de luz
static void glassShape(QPainter *p, const QRectF &r, qreal rad)
{
    QLinearGradient fill(r.topLeft(), r.bottomLeft());
    fill.setColorAt(0, QColor(255, 255, 255, 24));
    fill.setColorAt(1, QColor(255, 255, 255, 8));
    p->save();
    p->setRenderHint(QPainter::Antialiasing);
    p->setPen(QPen(tinta(31), 1));
    p->setBrush(fill);
    p->drawRoundedRect(r.adjusted(.5, .5, -.5, -.5), rad, rad);
    p->restore();
    liquidRim(p, r, rad, r, 1.45);
}

static QString toolIcon(const QWidget *w)
{
    const auto *b = qobject_cast<const QToolButton *>(w);
    return b ? b->icon().name().remove(QStringLiteral("-symbolic")) : QString();
}

// Cápsula de un botón; si es «atrás» junto a «adelante», las dos mitades forman una sola
static void drawCapsule(QPainter *p, const QStyleOption *o, const QWidget *w, QRectF pill, const QColor &fill, const QColor &line)
{
    const QString name = toolIcon(w);
    const bool prev = name == QLatin1String("go-previous"), next = name == QLatin1String("go-next");
    const QWidget *par = w->parentWidget();
    const QRect g = w->geometry();
    const bool joined = (prev && toolIcon(par->childAt(g.right() + 3, g.center().y())) == QLatin1String("go-next"))
        || (next && toolIcon(par->childAt(g.left() - 3, g.center().y())) == QLatin1String("go-previous"));
    if (!joined) {
        rounded(p, pill, pill.height() / 2, fill, line);
        return;
    }
    const qreal extra = pill.height();
    if (prev)
        pill.setRight(o->rect.x() + o->rect.width());
    else
        pill.setLeft(o->rect.x());
    p->save();
    p->setClipRect(pill, Qt::IntersectClip);
    rounded(p, prev ? pill.adjusted(0, 0, extra, 0) : pill.adjusted(-extra, 0, 0, 0), pill.height() / 2, fill, line);
    if (next)
        p->fillRect(QRectF(pill.left(), pill.top() + 6, 1, pill.height() - 12), line);
    p->restore();
}

static void chevron(QPainter *p, const QPointF &c, const QColor &col, bool up)
{
    p->save();
    p->setRenderHint(QPainter::Antialiasing);
    p->setPen(QPen(col, 1.6, Qt::SolidLine, Qt::RoundCap, Qt::RoundJoin));
    const qreal d = up ? -1 : 1;
    const QPointF pts[3] = {c + QPointF(-3.5, -1.5 * d), c + QPointF(0, 2 * d), c + QPointF(3.5, -1.5 * d)};
    p->drawPolyline(pts, 3);
    p->restore();
}

static bool insideClass(const QWidget *w, const char *cls)
{
    for (; w; w = w->parentWidget())
        if (w->inherits(cls)) return true;
    return false;
}

static bool glassTop(const QWidget *w) { return w && w->window()->property("islaGlass").toBool(); }

// forma de la ventana de cristal: esquinas inferiores redondeadas (arriba las pone la barra de título)
static QPainterPath windowShape(const QWidget *w)
{
    const QRectF r = w->rect();
    // las esquinas inferiores las redondea el borde de la decoración; los diálogos sin marco no lo necesitan
    const qreal k = 0;
    QPainterPath p;
    p.moveTo(r.left(), r.top());
    p.lineTo(r.right(), r.top());
    p.lineTo(r.right(), r.bottom() - k);
    p.quadTo(r.right(), r.bottom(), r.right() - k, r.bottom());
    p.lineTo(r.left() + k, r.bottom());
    p.quadTo(r.left(), r.bottom(), r.left(), r.bottom() - k);
    p.closeSubpath();
    return p;
}

// Preferencias pinta fondos opacos desde QML. Se buscan por su color y se dejan como velo de cristal.
static bool isDiscover();

// también reconoce los tipos QML que derivan de un rectángulo (tarjetas, etc.)
static bool isRectangle(const QMetaObject *m)
{
    for (; m; m = m->superClass())
        if (QByteArray(m->className()).contains("Rectangle"))
            return true;
    return false;
}

static void setIfDifferent(QObject *o, const char *name, const QVariant &v)
{
    if (o->property(name) != v)
        o->setProperty(name, v);
}

// Una animación «Behavior on color» volvería a empezar en cada fotograma y la tarjeta se quedaría opaca
static void stopBehaviors(QObject *o)
{
    for (QObject *child : o->children())
        if (QByteArray(child->metaObject()->className()).contains("Behavior"))
            setIfDifferent(child, "enabled", false);
}

static bool isDarkNeutral(const QColor &c) { return c.alpha() > 100 && c.lightness() < 90 && c.hslSaturation() < 70; }

static int clearBackgrounds(QQuickItem *item)
{
    const QByteArray cls = item->metaObject()->className();
    if (cls.contains("Overlay"))           // diálogos y menús flotantes conservan su fondo
        return 0;
    if (cls.contains("Separator")) {     // sin líneas divisorias
        item->setOpacity(0);
        return 0;
    }
    int n = 0;
    const bool cardBackground = cls.contains("CardBackground");
    if (cardBackground) {   // tarjetas: velo claro; el resalte al pasar el ratón sale de este mismo color
        setIfDifferent(item, "defaultColor", tinta(14));
        setIfDifferent(item, "borderColor", tinta(26));
        setIfDifferent(item, "radius", 18.0);
    }
    // avisos (amarillo, azul…): del color liso a un vidrio teñido y redondeado
    if (cls.contains("InlineMessage"))
        if (auto *back = item->property("background").value<QQuickItem *>()) {
            QColor tint = back->property("color").value<QColor>();
            if (tint.isValid() && tint.alpha() == 255) {
                tint.setAlpha(60);
                back->setProperty("color", tint);
                back->setProperty("radius", 14.0);
            }
        }
    // tarjetas de «Obtener nuevos…»: en reposo llevan velo; al pasar el cursor, su azul
    if (cls.contains("ShadowedRectangle")) {
        stopBehaviors(item);
        if (isDarkNeutral(item->property("color").value<QColor>())) {
            item->setProperty("color", tinta(14));
            item->setProperty("radius", 18.0);
        }
    }
    // y su relleno interior, sea cual sea el gris que tenga en ese momento
    if (item->parentItem() && QByteArray(item->parentItem()->metaObject()->className()).contains("ShadowedRectangle")
        && isRectangle(item->metaObject()) && isDarkNeutral(item->property("color").value<QColor>())) {
        QColor c = item->property("color").value<QColor>();
        c.setAlpha(0);
        item->setProperty("color", c);
    }
    if (cls.startsWith("Badge"))   // contadores en rojo, como en macOS
    {
        setIfDifferent(item, "customColor", QColor(255, 69, 58));
        // sin aro (Kirigami lo mezcla y sale verdoso)
        if (auto *back = item->property("background").value<QQuickItem *>())
            if (auto *border = back->property("border").value<QObject *>())
                setIfDifferent(border, "width", 0);
    }
    if (cls == "Icon" && isDiscover() && item->width() <= 32 && item->mapToScene(QPointF()).x() < 80) {
        // solo la barra lateral de Discover: sus dibujos de línea se cambian por mosaicos
        const QString name = item->property("source").toString();
        const char *tile = name == QLatin1String("view-list-details") ? "isla-instalado"
            : name.startsWith(QLatin1String("update-")) ? "isla-actualizar"
            : name == QLatin1String("configure") ? "isla-ajustes"
            : name == QLatin1String("help-about") || name == QLatin1String("help-feedback") ? "isla-acerca" : nullptr;
        if (tile)
            item->setProperty("source", QString::fromLatin1(tile));
    }
    const QVariant v = item->property("color");
    if (!cardBackground && v.userType() == QMetaType::QColor) {
        const QColor c = v.value<QColor>();
        const QRgb rgb = c.rgb() & 0xffffff;
        // los fondos de Isla.colors: ventana, vista, cabecera y sus alternos. Se quitan del todo:
        // así queda el mismo cristal que pinta la ventana, igual que la barra de título
        if (c.alpha() > 0 && (rgb == 0x1e1e1e || rgb == 0x1c1c1c || rgb == 0x202020 || rgb == 0x282828 || rgb == 0x222222)
            && isRectangle(item->metaObject())) {
            // las tarjetas conservan un velo claro, como los grupos de la app propia
            const bool card = item->width() > 180 && item->width() < 600 && item->height() > 90 && item->height() < 300;
            item->setProperty("color", card ? tinta(14) : QColor(c.red(), c.green(), c.blue(), 0));
            if (card)
                item->setProperty("radius", 18.0);
            ++n;
        }
    }
    // Discover tiñe la cabecera de cada aplicación con el color de su icono: recuadro opaco y oscuro
    if (!cardBackground && isDiscover() && item->width() > 500 && item->height() > 60 && v.userType() == QMetaType::QColor
        && isRectangle(item->metaObject())) {
        const QColor c = item->property("color").value<QColor>();
        if (c.alpha() == 255 && c.lightness() < 80) {
            // conserva un poco del tinte del icono, como vidrio de color
            item->setProperty("color", QColor(qMin(255, c.red() * 3), qMin(255, c.green() * 3), qMin(255, c.blue() * 3), 22));
            item->setProperty("radius", 18.0);
            ++n;
        }
    }
    for (QQuickItem *child : item->childItems())
        n += clearBackgrounds(child);
    return n;
}

// ventanas sueltas de un módulo de Preferencias (Mando de juego, Teclado en pantalla…)
static bool isKcmShell() { return QCoreApplication::applicationName().startsWith(QLatin1String("kcmshell")); }

static bool isSettings() { return QCoreApplication::applicationName() == QLatin1String("systemsettings"); }

static void glassQuick(QQuickWidget *q)
{
    q->setAttribute(Qt::WA_AlwaysStackOnTop);
    q->setClearColor(Qt::transparent);
    // se limpia justo antes de dibujar cada fotograma: una página nueva nunca llega a verse opaca
    QObject::connect(q->quickWindow(), &QQuickWindow::beforeSynchronizing, q, [q] {
        const int n = clearBackgrounds(q->quickWindow()->contentItem());
        if (n && !q->property("islaLogged").toBool()) {
            q->setProperty("islaLogged", true);   // para el registro
            qWarning("isla: %d fondos de cristal; controles=%s motor=%s api=%d", n, qgetenv("QT_QUICK_CONTROLS_STYLE").constData(),
                     qgetenv("QSG_RHI_BACKEND").constData(), int(q->quickWindow()->rendererInterface()->graphicsApi()));
        }
    }, Qt::DirectConnection);
}

// Discover es una ventana QML entera (sin widgets): su cristal se pone directamente en ella
static bool isDiscover()
{
    return QFileInfo(QCoreApplication::applicationFilePath()).fileName() == QLatin1String("plasma-discover");
}

// ventanas «Obtener nuevos…»: dentro de Plasma o de Preferencias son un diálogo; aparte, un programa propio
static bool isNewStuff(const QWidget *w) { return w && w->inherits("KNSWidgets::Dialog"); }
static bool isQmlApp()
{
    return isDiscover() || QFileInfo(QCoreApplication::applicationFilePath()).fileName() == QLatin1String("knewstuff-dialog6");
}

static void glassWindow(QQuickWindow *win)
{
    // justo antes de cada fotograma y en el hilo de la interfaz
    QObject::connect(win, &QQuickWindow::afterAnimating, win, [win] {
        const QColor glass(tinte().red(), tinte().green(), tinte().blue(), WINDOW_ALPHA);   // el mismo de la barra de título
        if (win->color() != glass)
            win->setColor(glass);
        clearBackgrounds(win->contentItem());
    });
#ifdef HAVE_KWS
    KWindowEffects::enableBlurBehind(win, true);
#endif
    win->update();
}

class IslaStyle : public QProxyStyle
{
    Q_OBJECT
public:
    IslaStyle() : QProxyStyle(QStyleFactory::create("fusion")) {}

    using QProxyStyle::polish;
    // Preferencias pinta sus fondos en QML con los colores del esquema: solo a ella se le da uno translúcido
    void polish(QApplication *app) override
    {
        QProxyStyle::polish(app);
        if (isQmlApp()) {
            QQuickWindow::setDefaultAlphaBuffer(true);   // antes de que cree su ventana
            app->installEventFilter(this);
        }
        if (QCoreApplication::applicationName() != QLatin1String("systemsettings") && !isKcmShell())
            return;
        // si no heredaron la variable del tema, sus controles saldrían con el estilo básico de Qt
        if (qEnvironmentVariableIsEmpty("QT_QUICK_CONTROLS_STYLE"))
            qputenv("QT_QUICK_CONTROLS_STYLE", "Isla");
        // con OpenGL su barra lateral no se redibuja bien en una ventana translúcida; con Vulkan sí
        if (!qEnvironmentVariableIsSet("QSG_RHI_BACKEND"))
            qputenv("QSG_RHI_BACKEND", "vulkan");
        const QString scheme = QStandardPaths::locate(QStandardPaths::GenericDataLocation, "color-schemes/IslaCristal.colors");
        if (!scheme.isEmpty())
            app->setProperty("KDE_COLOR_SCHEME_PATH", scheme);
    }

    void polish(QWidget *w) override
    {
        QProxyStyle::polish(w);
        if (auto *q = qobject_cast<QQuickWidget *>(w)) {
            q->installEventFilter(this);   // al mostrarse ya se sabe en qué ventana quedó
            prepareQuick(q);
        }
        // buscadores: lupa a la izquierda (el texto de ayuda se pone después de crear el campo)
        if (auto *edit = qobject_cast<QLineEdit *>(w)) {
            QTimer::singleShot(0, edit, [edit] {
                const QString hint = edit->placeholderText();
                const bool search = hint.startsWith(QLatin1String("Busc")) || hint.startsWith(QLatin1String("Search"))
                    || hint.startsWith(QLatin1String("Filtr"));
                if (search && edit->actions().isEmpty())
                    edit->addAction(QIcon::fromTheme(QStringLiteral("search-symbolic"), QIcon::fromTheme(QStringLiteral("edit-find"))),
                                    QLineEdit::LeadingPosition);
            });
        }
        // globos de ayuda: cápsula de cristal
        if (w->inherits("QTipLabel")) {
            w->setAttribute(Qt::WA_TranslucentBackground);
            w->setProperty("islaTip", true);
            w->installEventFilter(this);
            recreate(w);
        }
        const bool menu = qobject_cast<QMenu *>(w);
        if (menu) {
            // solo antes de mostrarla: con la ventana ya en pantalla no se puede cambiar
            if (!w->isVisible()) {
                w->setAttribute(Qt::WA_TranslucentBackground);
                w->setProperty("islaGlass", true);
                w->installEventFilter(this);
                recreate(w);
            }
        } else if ((!opaqueApp() || isNewStuff(w)) && w->isWindow() && (qobject_cast<QMainWindow *>(w) || qobject_cast<QDialog *>(w))
                   && !w->isVisible() && !w->testAttribute(Qt::WA_TranslucentBackground)
                   && !w->testAttribute(Qt::WA_PaintOnScreen) && !(w->windowFlags() & Qt::FramelessWindowHint)) {
            w->setAttribute(Qt::WA_TranslucentBackground);
            w->setProperty("islaGlass", true);
            w->installEventFilter(this);
            recreate(w);
        }
        // Konsole ya hace translúcida su ventana, pero rellena opaco lo que rodea a la terminal
        if (w->isWindow() && qobject_cast<QMainWindow *>(w) && QCoreApplication::applicationName() == QLatin1String("konsole")
            && !w->property("islaGlass").toBool()) {
            w->setProperty("islaGlass", true);
            w->installEventFilter(this);
        }
        // barra lateral flotante y barra de estado en forma de cápsula
        // la lista lateral se mete dentro de su panel
        if (qobject_cast<QAbstractItemView *>(w) && insideClass(w->parentWidget(), "QDockWidget")) {
            w->setProperty("islaSide", true);
            w->installEventFilter(this);
            insetSide(w);
        }
        // Gwenview rellena opacas sus páginas; se revisa al mostrarse, cuando ya se sabe en qué ventana están
        if (isGwenviewPage(w))
            w->installEventFilter(this);
        // lo que va dentro de la barra de estado no pinta fondo (si no, tapa la cápsula)
        if (insideClass(w->parentWidget(), "DolphinStatusBar"))
            w->setAutoFillBackground(false);
        if (w->inherits("QDockWidget") || w->inherits("DolphinStatusBar")) {
            w->setProperty("islaCard", true);
            w->setAutoFillBackground(false);
            w->installEventFilter(this);
        }
        // las listas dentro de una ventana de cristal dejan ver el fondo
        if (auto *area = qobject_cast<QAbstractScrollArea *>(w)) {
            QWidget *top = w->window();
            if (top && top->property("islaGlass").toBool() && !qobject_cast<QGraphicsView *>(w)
                && !QByteArray(w->metaObject()->className()).contains("Terminal") && area->viewport())
                area->viewport()->setAutoFillBackground(false);
            // Dolphin pinta él mismo las filas alternas: sobre el cristal se veían como franjas negras
            if (top && top->property("islaGlass").toBool()) {
                QPalette suave = area->palette();
                QColor velo = suave.color(QPalette::Text);
                velo.setAlpha(10);
                suave.setColor(QPalette::AlternateBase, velo);
                area->setPalette(suave);
            }
        }
        // Dolphin dibuja sus archivos en un QGraphicsView metido dentro de KItemListContainer
        if (auto *view = qobject_cast<QGraphicsView *>(w)) {
            QWidget *top = w->window();
            if (top && top->property("islaGlass").toBool() && w->parentWidget() && w->parentWidget()->inherits("KItemListContainer")
                && view->viewport())
                view->viewport()->setAutoFillBackground(false);
        }
        if (qobject_cast<QScrollBar *>(w) || qobject_cast<QTabBar *>(w) || qobject_cast<QToolButton *>(w)
            || qobject_cast<QAbstractButton *>(w) || qobject_cast<QComboBox *>(w) || qobject_cast<QSlider *>(w))
            w->setAttribute(Qt::WA_Hover);
        if (qobject_cast<QScrollBar *>(w))
            w->setAttribute(Qt::WA_OpaquePaintEvent, false);
    }

    // Qt 6 crea la ventana (opaca) antes de llamar a polish(). Como aún no se ha mostrado, se
    // descarta esa superficie y se vuelve a crear con canal alfa al mostrarla.
    static void recreate(QWidget *w)
    {
        QWindow *win = w->windowHandle();
        if (!win || !win->handle())
            return;
        QSurfaceFormat f = win->requestedFormat();
        f.setAlphaBufferSize(8);
        win->destroy();
        win->setFormat(f);
    }

    static bool isGwenviewPage(QWidget *w)
    {
        return w->inherits("Gwenview::StartMainPage") || (w->parentWidget() && w->parentWidget()->inherits("Gwenview::BrowseMainPage"));
    }

    static void insetSide(QWidget *w)
    {
        struct Access : QAbstractScrollArea { using QAbstractScrollArea::setViewportMargins; };
        if (auto *scroll = qobject_cast<QAbstractScrollArea *>(w))
            (scroll->*static_cast<void (QAbstractScrollArea::*)(int, int, int, int)>(&Access::setViewportMargins))(12, 8, 9, 14);
        // la lista no pinta fondo propio: se ve el panel y el cristal
        auto *area = qobject_cast<QAbstractScrollArea *>(w);
        if (area && area->viewport() && glassTop(w))
            area->viewport()->setAutoFillBackground(false);
    }

    void unpolish(QWidget *w) override
    {
        w->setProperty("islaSide", false);
        if (w->property("islaCard").toBool()) {
            w->removeEventFilter(this);
            w->setProperty("islaCard", false);
        }
        if (w->property("islaGlass").toBool()) {
            w->removeEventFilter(this);
            w->setProperty("islaGlass", false);
        }
        QProxyStyle::unpolish(w);
    }

    // el contenido QML de una ventana translúcida debe prepararse, o sale un recuadro negro
    static void prepareQuick(QQuickWidget *q)
    {
        if (q->property("islaQuick").toBool())
            return;
        if (isSettings() || isKcmShell() || isNewStuff(q->window()) || q->window()->property("islaGlass").toBool()) {
            q->setProperty("islaQuick", true);
            glassQuick(q);
        }
    }

    bool eventFilter(QObject *o, QEvent *e) override
    {
        if (e->type() == QEvent::Show)
            if (auto *q = qobject_cast<QQuickWidget *>(o))
                prepareQuick(q);
        if (e->type() == QEvent::Show) {
            auto *win = qobject_cast<QQuickWindow *>(o);
            if (win && (win->type() == Qt::Window || win->type() == Qt::Dialog) && !win->property("islaGlass").toBool() && isQmlApp()) {
                win->setProperty("islaGlass", true);
                glassWindow(win);
            }
        }
        auto *w = qobject_cast<QWidget *>(o);
        // la foto abierta conserva su fondo: solo las páginas de inicio y de carpetas
        if (w && e->type() == QEvent::Show && isGwenviewPage(w) && w->window()->property("islaGlass").toBool())
            w->setAutoFillBackground(false);
        if (w && w->property("islaTip").toBool() && (e->type() == QEvent::Show || e->type() == QEvent::Resize)) {
            QPainterPath path;
            path.addRoundedRect(w->rect(), 11, 11);
            blur(w, QRegion(path.toFillPolygon().toPolygon()));
        }
        if (w && (e->type() == QEvent::Show || e->type() == QEvent::Resize || e->type() == QEvent::LayoutRequest)
            && w->inherits("DolphinStatusBar")) {
            // el área desplazable interna de Dolphin es la que pinta el recuadro oscuro
            for (QWidget *child : w->findChildren<QWidget *>())
                if (child->autoFillBackground())
                    child->setAutoFillBackground(false);
        }
        if (w && e->type() == QEvent::Show && w->property("islaSide").toBool())
            insetSide(w);
        if (w && e->type() == QEvent::Paint && w->property("islaCard").toBool() && glassTop(w)) {
            QPainter p(w);
            p.setClipRegion(static_cast<QPaintEvent *>(e)->region());
            const QColor fg = w->palette().color(QPalette::WindowText);
            if (w->inherits("QDockWidget"))
                // como la barra lateral de la app de Preferencias: panel tenue y borde apenas visible
                rounded(&p, QRectF(w->rect()).adjusted(6, 2, -3, -7), 15, tinta(12), tinta(26));
            else {
                // barra de estado: no se pinta nada, ni el recuadro de Dolphin
                return true;
            }
        }
        if (w && w->property("islaGlass").toBool() && !qobject_cast<QMenu *>(w)) {
            if (e->type() == QEvent::Paint) {
                QPainter p(w);
                p.setClipRegion(static_cast<QPaintEvent *>(e)->region());
                p.setRenderHint(QPainter::Antialiasing);
                // se sustituye lo que hubiera (no se suma): la opacidad queda igual a la de la barra de título
                p.setCompositionMode(QPainter::CompositionMode_Source);
                p.fillPath(windowShape(w), alpha(tinte(), WINDOW_ALPHA));
            } else if (e->type() == QEvent::Show || e->type() == QEvent::Resize) {
                blur(w, QRegion(windowShape(w).toFillPolygon().toPolygon()));
            }
        } else if (w && qobject_cast<QMenu *>(w) && (e->type() == QEvent::Show || e->type() == QEvent::Resize)) {
            QPainterPath path;
            path.addRoundedRect(w->rect(), MENU_RADIUS, MENU_RADIUS);
            blur(w, QRegion(path.toFillPolygon().toPolygon()));
        }
        return QProxyStyle::eventFilter(o, e);
    }

    static void blur(QWidget *w, const QRegion &region)
    {
#ifdef HAVE_KWS
        if (w->windowHandle())
            KWindowEffects::enableBlurBehind(w->windowHandle(), true, region);
#else
        Q_UNUSED(w) Q_UNUSED(region)
#endif
    }

    int pixelMetric(PixelMetric m, const QStyleOption *o, const QWidget *w) const override
    {
        switch (m) {
        case PM_ToolTipLabelFrameWidth: return 7;
        case PM_ScrollBarExtent: return 11;
        case PM_ScrollBarSliderMin: return 32;
        case PM_MenuPanelWidth: return 1;
        case PM_MenuHMargin: return conTarjetas(w) ? 10 : 6;
        case PM_MenuVMargin: return conTarjetas(w) ? 8 : 6;
        case PM_ButtonShiftHorizontal:
        case PM_ButtonShiftVertical: return 0;
        case PM_IndicatorWidth:
        case PM_IndicatorHeight:
        case PM_ExclusiveIndicatorWidth:
        case PM_ExclusiveIndicatorHeight: return 17;
        case PM_SliderLength: return 34;
        case PM_ToolBarItemSpacing: return 0;
        case PM_SliderControlThickness: return 24;
        case PM_SliderThickness: return 24;
        default: return QProxyStyle::pixelMetric(m, o, w);
        }
    }

    int styleHint(StyleHint h, const QStyleOption *o, const QWidget *w, QStyleHintReturn *r) const override
    {
        if (h == SH_EtchDisabledText || h == SH_DitherDisabledText) return 0;
        if (h == SH_UnderlineShortcut) return 0;
        if (h == SH_ToolTipLabel_Opacity) return 255;
        return QProxyStyle::styleHint(h, o, w, r);
    }

    QSize sizeFromContents(ContentsType t, const QStyleOption *o, const QSize &s, const QWidget *w) const override
    {
        QSize r = QProxyStyle::sizeFromContents(t, o, s, w);
        if (t == CT_ComboBox) r.rwidth() += 8;
        if (t == CT_PushButton || t == CT_ComboBox || t == CT_LineEdit) r.setHeight(qMax(r.height(), 30));
        if (t == CT_MenuItem) {
            const auto *mi = qstyleoption_cast<const QStyleOptionMenuItem *>(o);
            if (mi && mi->menuItemType != QStyleOptionMenuItem::Separator) r.setHeight(qMax(r.height(), 30));
            else if (mi && mi->text.isEmpty() && conTarjetas(w)) r.setHeight(12);   // el hueco entre tarjetas
        }
        if (t == CT_ItemViewItem) r.setHeight(qMax(r.height(), 28));
        return r;
    }

    void drawPrimitive(PrimitiveElement pe, const QStyleOption *o, QPainter *p, const QWidget *w) const override
    {
        const QPalette &pal = o->palette;
        const QColor fg = pal.color(QPalette::WindowText), accent = pal.color(QPalette::Highlight);
        const bool on = o->state & State_Enabled, hover = on && (o->state & State_MouseOver);
        const bool down = o->state & State_Sunken, checked = o->state & State_On;
        const QRectF r = o->rect;
        // barra de estado de Dolphin: sin recuadro, va directa sobre el cristal de la ventana
        if (w && w->inherits("DolphinStatusBar") && (pe == PE_Widget || pe == PE_Frame))
            return;
        switch (pe) {
        case PE_PanelTipLabel: {
            const bool glass = w && w->property("islaTip").toBool();
            rounded(p, r, glass ? 11 : 0, glass ? alpha(tinte(), TIP_ALPHA) : pal.color(QPalette::ToolTipBase), tinta(40));
            return;
        }
        case PE_IndicatorTabClose: {
            // × redonda en las pestañas
            const bool over = o->state & (State_Raised | State_MouseOver);
            const QPointF c = r.center();
            p->save();
            p->setRenderHint(QPainter::Antialiasing);
            p->setPen(Qt::NoPen);
            p->setBrush(alpha(fg, down ? 70 : over ? 45 : 0));
            p->drawEllipse(c, 8, 8);
            p->setPen(QPen(alpha(fg, over ? 235 : 150), 1.4, Qt::SolidLine, Qt::RoundCap));
            p->drawLine(c + QPointF(-3, -3), c + QPointF(3, 3));
            p->drawLine(c + QPointF(-3, 3), c + QPointF(3, -3));
            p->restore();
            return;
        }
        case PE_PanelButtonCommand: {
            const auto *b = qstyleoption_cast<const QStyleOptionButton *>(o);
            const bool def = b && (b->features & QStyleOptionButton::DefaultButton);
            const bool flat = b && (b->features & QStyleOptionButton::Flat);
            QColor c = (def || checked) ? accent : alpha(fg, down ? 60 : hover ? 46 : 31);
            if ((def || checked) && (down || hover)) c = down ? accent.darker(115) : accent.lighter(108);
            if (flat && !down && !hover && !checked) return;
            const qreal pill = (r.height() - 2) / 2;
            rounded(p, r.adjusted(1, 1, -1, -1), pill, c, (def || checked) ? QColor(Qt::transparent) : alpha(fg, 26));
            if (o->state & State_HasFocus && o->state & State_KeyboardFocusChange)
                rounded(p, r, r.height() / 2, Qt::transparent, accent);
            return;
        }
        case PE_PanelButtonTool:
            if (hover || down || checked)
                rounded(p, r.adjusted(1, 1, -1, -1), (r.height() - 2) / 2, alpha(fg, checked || down ? 46 : 31));
            return;
        case PE_FrameButtonTool:
        case PE_FrameDefaultButton:
        case PE_FrameFocusRect:
        case PE_PanelToolBar:
        case PE_PanelStatusBar:
        case PE_FrameStatusBarItem:
        case PE_IndicatorToolBarSeparator:
        case PE_IndicatorDockWidgetResizeHandle:
        case PE_FrameTabBarBase:
        case PE_FrameDockWidget:
            return;
        case PE_PanelLineEdit: {
            const auto *f = qstyleoption_cast<const QStyleOptionFrame *>(o);
            if (f && f->lineWidth <= 0) return;           // campo sin marco (dentro de otro control)
            const bool focus = o->state & State_HasFocus;
            const QRectF box = r.adjusted(1, 1, -1, -1);
            rounded(p, box, box.height() / 2, alpha(fg, 31), alpha(fg, 26));
            if (focus)
                rounded(p, box, box.height() / 2, Qt::transparent, alpha(accent, 170));
            return;
        }
        case PE_FrameLineEdit:
            return;
        case PE_Frame:
            if (isSettings()) return;
            if (w && qobject_cast<const QAbstractScrollArea *>(w) && w->window()->property("islaGlass").toBool()) return;
            rounded(p, r, RADIUS, Qt::transparent, alpha(fg, 24));
            return;
        case PE_FrameGroupBox:
            rounded(p, r, 12, alpha(fg, 10), alpha(fg, 22));
            return;
        case PE_FrameTabWidget:
            if (const auto *t = qstyleoption_cast<const QStyleOptionTabWidgetFrame *>(o))
                if (t->lineWidth <= 0 || glassTop(w)) return;
            rounded(p, r, 12, alpha(fg, 8), alpha(fg, 20));
            return;
        case PE_PanelMenu: {
            const bool glass = w && w->property("islaGlass").toBool();
            QColor c = pal.color(QPalette::Window);
            if (glass) c = alpha(tinte(), MENU_ALPHA);
            rounded(p, r, glass ? MENU_RADIUS : 0, c, alpha(fg, 36));
            if (conTarjetas(w)) {
                const auto *menu = static_cast<const QMenu *>(w);
                QRect grupo;
                const auto tarjeta = [&] {
                    if (!grupo.isNull())
                        rounded(p, QRectF(grupo).adjusted(-5, -3, 5, 3), 13, alpha(fg, 18), alpha(fg, 30));
                    grupo = QRect();
                };
                for (QAction *a : menu->actions()) {
                    if (!a->isVisible()) continue;
                    const QRect zona = menu->actionGeometry(a);
                    // una raya cierra la tarjeta; una columna nueva, también
                    if (a->isSeparator() || (!grupo.isNull() && zona.x() != grupo.x())) tarjeta();
                    if (!a->isSeparator() && !zona.isEmpty()) grupo = grupo.united(zona);
                }
                tarjeta();
            }
            return;
        }
        case PE_FrameMenu:
            return;
        case PE_PanelItemViewRow:
            return;                                        // sin filas alternas
        case PE_PanelItemViewItem: {
            const bool sel = o->state & State_Selected;
            const QRectF box = r.adjusted(2, 1, -2, -1);
            if (const auto *v = qstyleoption_cast<const QStyleOptionViewItem *>(o))
                if (v->backgroundBrush.style() != Qt::NoBrush) p->fillRect(v->rect, v->backgroundBrush);
            // barra lateral: selección clara y neutra, como en tus apps
            const bool lateral = w && w->inherits("KFilePlacesView");
            if (sel) rounded(p, box, lateral ? 9 : RADIUS, lateral ? alpha(fg, 30) : accent);
            else if (hover) rounded(p, box, RADIUS, alpha(fg, 20));
            return;
        }
        case PE_IndicatorCheckBox:
        case PE_IndicatorItemViewItemCheck: {
            const bool partial = o->state & State_NoChange;
            const QRectF box = r.adjusted(1, 1, -1, -1);
            rounded(p, box, 5, (checked || partial) ? (on ? accent : alpha(accent, 110)) : alpha(fg, hover ? 40 : 24),
                    (checked || partial) ? QColor(Qt::transparent) : alpha(fg, 70));
            p->save();
            p->setRenderHint(QPainter::Antialiasing);
            p->setPen(QPen(Qt::white, 2, Qt::SolidLine, Qt::RoundCap, Qt::RoundJoin));
            if (partial)
                p->drawLine(QPointF(box.left() + 4, box.center().y()), QPointF(box.right() - 4, box.center().y()));
            else if (checked) {
                const QPointF tick[3] = {{box.left() + box.width() * .24, box.top() + box.height() * .53},
                                         {box.left() + box.width() * .43, box.top() + box.height() * .72},
                                         {box.left() + box.width() * .77, box.top() + box.height() * .30}};
                p->drawPolyline(tick, 3);
            }
            p->restore();
            return;
        }
        case PE_IndicatorRadioButton: {
            p->save();
            p->setRenderHint(QPainter::Antialiasing);
            p->setPen(checked ? QPen(Qt::NoPen) : QPen(alpha(fg, 80), 1));
            p->setBrush(checked ? accent : alpha(fg, hover ? 40 : 24));
            p->drawEllipse(r.adjusted(1.5, 1.5, -1.5, -1.5));
            if (checked) { p->setPen(Qt::NoPen); p->setBrush(Qt::white); p->drawEllipse(r.center(), 3, 3); }
            p->restore();
            return;
        }
        default:
            QProxyStyle::drawPrimitive(pe, o, p, w);
        }
    }

    void drawControl(ControlElement ce, const QStyleOption *o, QPainter *p, const QWidget *w) const override
    {
        const QPalette &pal = o->palette;
        const QColor fg = pal.color(QPalette::WindowText), accent = pal.color(QPalette::Highlight);
        const QRectF r = o->rect;
        switch (ce) {
        // cabecera de columnas: sin barra gris. Sustituye (no suma) con el mismo color de la ventana,
        // así las filas que pasan por debajo al desplazarse no se transparentan
        case CE_HeaderSection:
        case CE_HeaderEmptyArea:
            if (glassTop(w)) {
                p->save();
                p->setCompositionMode(QPainter::CompositionMode_Source);
                p->fillRect(o->rect, alpha(tinte(), WINDOW_ALPHA));
                p->setCompositionMode(QPainter::CompositionMode_SourceOver);
                if (o->state & (State_MouseOver | State_Sunken))
                    rounded(p, r.adjusted(2, 2, -2, -3), RADIUS, alpha(fg, o->state & State_Sunken ? 34 : 18));
                p->fillRect(QRect(o->rect.left(), o->rect.bottom(), o->rect.width(), 1), alpha(fg, 24));
                p->restore();
                return;
            }
            break;
        case CE_ComboBoxLabel:
            // aire a la izquierda: en una cápsula el texto quedaba pegado a la curva
            if (const auto *cb = qstyleoption_cast<const QStyleOptionComboBox *>(o)) {
                QStyleOptionComboBox inner(*cb);
                inner.rect.adjust(8, 0, 0, 0);
                QProxyStyle::drawControl(ce, &inner, p, w);
                return;
            }
            break;
        case CE_ToolBar:
        case CE_MenuBarEmptyArea:
        case CE_MenuEmptyArea:
        case CE_Splitter:
            return;
        case CE_ShapedFrame:
            if (isSettings()) return;
            if (w && w->inherits("DolphinStatusBar")) return;
            if (const auto *f = qstyleoption_cast<const QStyleOptionFrame *>(o)) {
                if (f->frameShape == QFrame::HLine || f->frameShape == QFrame::VLine) {
                    const bool h = f->frameShape == QFrame::HLine;
                    p->fillRect(h ? QRectF(r.left(), r.center().y(), r.width(), 1) : QRectF(r.center().x(), r.top(), 1, r.height()), alpha(fg, 26));
                    return;
                }
            }
            break;
        case CE_MenuBarItem: {
            const auto *mi = qstyleoption_cast<const QStyleOptionMenuItem *>(o);
            if (!mi) break;
            if (o->state & (State_Selected | State_Sunken)) rounded(p, r.adjusted(1, 2, -1, -2), 7, alpha(fg, 34));
            drawItemText(p, o->rect, Qt::AlignCenter | Qt::TextShowMnemonic | Qt::TextHideMnemonic, pal, o->state & State_Enabled, mi->text, QPalette::WindowText);
            return;
        }
        case CE_MenuItem: {
            const auto *mi = qstyleoption_cast<const QStyleOptionMenuItem *>(o);
            if (!mi) break;
            if (mi->menuItemType == QStyleOptionMenuItem::Separator && mi->text.isEmpty()) {
                if (!conTarjetas(w))
                    p->fillRect(QRectF(r.left() + 8, r.center().y(), r.width() - 16, 1), alpha(fg, 30));
                return;
            }
            const bool sel = (o->state & State_Selected) && (o->state & State_Enabled);
            if (sel) rounded(p, r, qMin(10.0, r.height() / 2.0), accent);
            // Fusion dibuja texto, icono, atajo y marcas; se le quita su propio resaltado
            QStyleOptionMenuItem copy(*mi);
            copy.state &= ~State_Selected;
            if (sel) {
                copy.palette.setColor(QPalette::Text, Qt::white);
                copy.palette.setColor(QPalette::WindowText, Qt::white);
                copy.palette.setColor(QPalette::ButtonText, Qt::white);
            }
            QProxyStyle::drawControl(ce, &copy, p, w);
            return;
        }
        case CE_TabBarTabShape: {
            const bool sel = o->state & State_Selected;
            const QRectF pill = r.adjusted(2, 3, -2, -3);
            if (sel) glassShape(p, pill, pill.height() / 2);
            else if (o->state & State_MouseOver) rounded(p, pill, pill.height() / 2, alpha(fg, 20));
            return;
        }
        case CE_ProgressBarGroove:
            rounded(p, r.adjusted(0, r.height() / 2 - 3, 0, -(r.height() / 2 - 3)), 3, alpha(fg, 34));
            return;
        case CE_ProgressBarContents:
            if (const auto *b = qstyleoption_cast<const QStyleOptionProgressBar *>(o)) {
                const qreal range = qreal(b->maximum) - b->minimum;
                if (range <= 0 || !(b->state & State_Horizontal)) break;   // indeterminada o vertical: como Fusion
                const qreal f = qBound(0.0, (b->progress - b->minimum) / range, 1.0);
                if (f > 0) rounded(p, QRectF(r.left(), r.center().y() - 3, qMax(6.0, r.width() * f), 6), 3, accent);
                return;
            }
            break;
        default:
            break;
        }
        QProxyStyle::drawControl(ce, o, p, w);
    }

    QRect subControlRect(ComplexControl cc, const QStyleOptionComplex *o, SubControl sc, const QWidget *w) const override
    {
        if (cc == CC_ScrollBar) {
            const auto *s = qstyleoption_cast<const QStyleOptionSlider *>(o);
            if (s) {
                const bool h = s->orientation == Qt::Horizontal;
                const int len = h ? s->rect.width() : s->rect.height();
                const qint64 range = qint64(s->maximum) - s->minimum;
                int size = len;
                if (range > 0) size = qBound(qMin(32, len), int(qint64(s->pageStep) * len / (range + s->pageStep)), len);
                const int pos = sliderPositionFromValue(s->minimum, s->maximum, s->sliderPosition, len - size, s->upsideDown);
                auto along = [&](int from, int l) { return h ? QRect(from, 0, l, s->rect.height()) : QRect(0, from, s->rect.width(), l); };
                switch (sc) {
                case SC_ScrollBarSlider: return visualRect(s->direction, s->rect, along(pos, size));
                case SC_ScrollBarGroove: return s->rect;
                case SC_ScrollBarSubPage: return visualRect(s->direction, s->rect, along(0, pos));
                case SC_ScrollBarAddPage: return visualRect(s->direction, s->rect, along(pos + size, len - pos - size));
                default: return QRect();                  // sin botones de flechas
                }
            }
        }
        return QProxyStyle::subControlRect(cc, o, sc, w);
    }

    void drawComplexControl(ComplexControl cc, const QStyleOptionComplex *o, QPainter *p, const QWidget *w) const override
    {
        const QPalette &pal = o->palette;
        const QColor fg = pal.color(QPalette::WindowText), accent = pal.color(QPalette::Highlight);
        const bool on = o->state & State_Enabled, hover = on && (o->state & State_MouseOver);
        const QRectF r = o->rect;
        switch (cc) {
        case CC_ToolButton:
            // en las barras de herramientas cada botón es una cápsula de cristal
            if (w && insideClass(w->parentWidget(), "QToolBar") && !insideClass(w, "KUrlNavigator")) {
                const QRectF pill = r.adjusted(2, 2, -2, -2);
                drawCapsule(p, o, w, pill, alpha(fg, hover && on ? 46 : 31), alpha(fg, 26));
                // la flechita de "tiene menú" caía en la esquina, fuera de la cápsula: se quita
                if (const auto *t = qstyleoption_cast<const QStyleOptionToolButton *>(o)) {
                    QStyleOptionToolButton plain(*t);
                    plain.features &= ~QStyleOptionToolButton::HasMenu;
                    // en los botones partidos la flecha va más adentro, lejos de la curva
                    const bool split = plain.subControls & SC_ToolButtonMenu;
                    plain.subControls &= ~SC_ToolButtonMenu;
                    QProxyStyle::drawComplexControl(cc, &plain, p, w);
                    if (split) {
                        const QRectF m = subControlRect(cc, o, SC_ToolButtonMenu, w);
                        chevron(p, QPointF(m.center().x() - 4, m.center().y()), alpha(fg, 200), false);
                    }
                    return;
                }
            }
            break;
        case CC_ScrollBar: {
            const QRectF s = subControlRect(cc, o, SC_ScrollBarSlider, w);
            const auto *so = qstyleoption_cast<const QStyleOptionSlider *>(o);
            if (!so || so->maximum <= so->minimum) return;
            const qreal in = hover ? 2 : 3.5;
            const QRectF k = s.adjusted(in, in, -in, -in);
            rounded(p, k, qMin(k.width(), k.height()) / 2, alpha(fg, hover ? 130 : 75));
            return;
        }
        case CC_Slider: {
            const auto *s = qstyleoption_cast<const QStyleOptionSlider *>(o);
            if (!s) break;
            const QRectF g = subControlRect(cc, o, SC_SliderGroove, w), h = subControlRect(cc, o, SC_SliderHandle, w);
            const QPointF c = h.center();
            if (s->orientation == Qt::Horizontal) {
                const QRectF line(g.left(), g.center().y() - 3, g.width(), 6);
                rounded(p, line, 3, alpha(fg, 41));
                QRectF full = line;
                if (s->upsideDown) full.setLeft(c.x()); else full.setRight(c.x());
                rounded(p, full, 3, accent);
            } else {
                const QRectF line(g.center().x() - 3, g.top(), 6, g.height());
                rounded(p, line, 3, alpha(fg, 41));
                QRectF full = line;
                if (s->upsideDown) full.setTop(c.y()); else full.setBottom(c.y());
                rounded(p, full, 3, accent);
            }
            const bool flat = s->orientation == Qt::Horizontal;
            const bool held = (s->activeSubControls & SC_SliderHandle) && (o->state & State_Sunken);
            QSizeF k = held ? QSizeF(34, 24) : QSizeF(28, 18);
            if (!flat) k.transpose();
            const QRectF knob(c.x() - k.width() / 2, c.y() - k.height() / 2, k.width(), k.height());
            const qreal rk = qMin(k.width(), k.height()) / 2;
            p->save();
            p->setRenderHint(QPainter::Antialiasing);
            if (held) {
                p->setPen(QPen(QColor(255, 255, 255, 190), 1.2));
                p->setBrush(QColor(255, 255, 255, 40));
                p->drawRoundedRect(knob, rk, rk);
                p->setPen(Qt::NoPen);
                p->setBrush(QColor(255, 255, 255, 55));
                p->drawRoundedRect(QRectF(knob.x() + 4, knob.y() + 2, knob.width() - 8, knob.height() * 0.3), 3, 3);
            } else {
                p->setPen(QPen(QColor(0, 0, 0, 55), 1));
                p->setBrush(on ? QColor(250, 250, 252) : QColor(140, 140, 146));
                p->drawRoundedRect(knob, rk, rk);
            }
            p->restore();
            return;
        }
        case CC_ComboBox: {
            const auto *c = qstyleoption_cast<const QStyleOptionComboBox *>(o);
            if (!c) break;
            const bool focus = o->state & State_HasFocus;
            if (c->frame)
                rounded(p, r.adjusted(1, 1, -1, -1), (r.height() - 2) / 2, alpha(fg, hover ? 46 : 31),
                        focus && c->editable ? accent : alpha(fg, 26));
            const QRectF a = subControlRect(cc, o, SC_ComboBoxArrow, w);
            chevron(p, a.center(), alpha(fg, on ? 200 : 90), false);
            return;
        }
        case CC_SpinBox: {
            const auto *s = qstyleoption_cast<const QStyleOptionSpinBox *>(o);
            if (!s) break;
            if (s->frame) rounded(p, r.adjusted(1, 1, -1, -1), RADIUS, alpha(fg, 18), (o->state & State_HasFocus) ? accent : alpha(fg, 30));
            if (s->buttonSymbols != QAbstractSpinBox::NoButtons) {
                chevron(p, QRectF(subControlRect(cc, o, SC_SpinBoxUp, w)).center(), alpha(fg, (s->stepEnabled & QAbstractSpinBox::StepUpEnabled) ? 210 : 80), true);
                chevron(p, QRectF(subControlRect(cc, o, SC_SpinBoxDown, w)).center(), alpha(fg, (s->stepEnabled & QAbstractSpinBox::StepDownEnabled) ? 210 : 80), false);
            }
            return;
        }
        default:
            break;
        }
        QProxyStyle::drawComplexControl(cc, o, p, w);
    }
};

class IslaPlugin : public QStylePlugin
{
    Q_OBJECT
    Q_PLUGIN_METADATA(IID QStyleFactoryInterface_iid FILE "isla.json")
public:
    QStyle *create(const QString &key) override
    {
        return key.compare(QLatin1String("isla"), Qt::CaseInsensitive) == 0 ? new IslaStyle : nullptr;
    }
};
#include "isla.moc"
