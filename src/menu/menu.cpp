// Menú del escritorio de IslaUI. La ventana emergente la abre Plasma (así se coloca y se cierra bien en
// cualquier pantalla), pero todo lo que se ve dentro lo dibuja este panel: fichas, tarjetas y submenús que
// se deslizan. Las acciones del escritorio (crear, pegar, iconos…) siguen siendo las de Plasma.
#include <QAction>
#include <QDir>
#include <QFileInfo>
#include <QIcon>
#include <QKeyEvent>
#include <QLinearGradient>
#include <QMenu>
#include <QMouseEvent>
#include <QPainter>
#include <QPainterPath>
#include <QPixmap>
#include <QPointer>
#include <QProcess>
#include <QQmlListProperty>
#include <QStandardPaths>
#include <QTimer>
#include <QVariantAnimation>
#include <QWheelEvent>
#include <QWidgetAction>

#include <functional>

#include <KConfigGroup>
#include <KPluginFactory>
#include <Plasma/Containment>
#include <Plasma/ContainmentActions>
#include <Plasma/Corona>

static void lanzar(const QString &programa, const QStringList &args)
{
    QString ruta = QStandardPaths::findExecutable(programa);
    if (ruta.isEmpty())
        ruta = QStandardPaths::findExecutable(programa, {QDir::homePath() + QStringLiteral("/.local/bin")});
    QProcess::startDetached(ruta.isEmpty() ? programa : ruta, args, QDir::homePath());
}

static void pedirIsla(const QString &orden)
{
    lanzar(QStringLiteral("busctl"), {QStringLiteral("--user"), QStringLiteral("call"), QStringLiteral("org.kde.krunner"),
                                      QStringLiteral("/org/islaui"), QStringLiteral("org.islaui.Spotlight"),
                                      QStringLiteral("Assistant"), QStringLiteral("s"), orden});
}

// símbolos blancos propios: así no dependen del tema de iconos que tengas
static QIcon glifo(int que)
{
    QPixmap lienzo(88, 88);
    lienzo.fill(Qt::transparent);
    QPainter p(&lienzo);
    p.setRenderHint(QPainter::Antialiasing);
    p.scale(4, 4);      // se dibuja sobre 22×22
    p.setPen(QPen(Qt::white, 1.8, Qt::SolidLine, Qt::RoundCap, Qt::RoundJoin));
    if (que == 0) {             // fondo: paisaje
        p.drawRoundedRect(QRectF(2, 4, 18, 14), 3.5, 3.5);
        p.drawPolyline(QPolygonF{QPointF(4, 15.5), QPointF(9, 10.5), QPointF(13, 14.5), QPointF(15.5, 12), QPointF(18.5, 15)});
        p.drawEllipse(QPointF(14.8, 8.2), 1.3, 1.3);
    } else if (que == 1) {      // widgets: cuatro piezas
        for (const QPointF &o : {QPointF(3, 3), QPointF(12.5, 3), QPointF(3, 12.5)})
            p.drawRoundedRect(QRectF(o, QSizeF(6.5, 6.5)), 2, 2);
        p.drawEllipse(QRectF(12.5, 12.5, 6.5, 6.5));
    } else if (que == 2) {      // fotos: flor de seis pétalos
        for (int i = 0; i < 6; ++i) {
            p.save();
            p.translate(11, 11);
            p.rotate(i * 60);
            p.drawEllipse(QRectF(-2.4, -9.2, 4.8, 7.4));
            p.restore();
        }
    } else {                    // ajustes: deslizadores
        const double x[] = {14, 8, 13};
        for (int i = 0; i < 3; ++i) {
            const double y = 5.5 + 5.5 * i;
            p.drawLine(QPointF(3, y), QPointF(19, y));
            p.setBrush(Qt::white);
            p.drawEllipse(QPointF(x[i], y), 2, 2);
        }
    }
    p.end();
    return QIcon(lienzo);
}

struct Grupos {
    QList<QAction *> escritorio;    // crear, pegar, deshacer, iconos…
    QList<QAction *> herramientas;  // terminal, edición y lo que aporte el fondo
    QList<QAction *> sistema;       // bloquear, apagar, pantalla (botones de abajo)
};

static QString limpio(QString t)
{
    t = t.section(QLatin1Char('\t'), 0, 0);
    t.replace(QLatin1String("&&"), QLatin1String("\x01"));
    t.remove(QLatin1Char('&'));
    return t.replace(QLatin1Char('\x01'), QLatin1Char('&'));
}

class Panel : public QWidget
{
public:
    Panel(std::function<Grupos()> de, QWidget *parent)
        : QWidget(parent), m_de(std::move(de))
    {
        setMouseTracking(true);
        setFocusPolicy(Qt::StrongFocus);
        m_entrada.setStartValue(0.0);
        m_entrada.setEndValue(1.0);
        m_entrada.setDuration(420);
        m_desliz.setDuration(260);
        m_desliz.setEasingCurve(QEasingCurve::OutCubic);
        QObject::connect(&m_entrada, &QVariantAnimation::valueChanged, this, [this] { update(); });
        QObject::connect(&m_desliz, &QVariantAnimation::valueChanged, this, [this] { update(); });
        QObject::connect(&m_desliz, &QVariantAnimation::finished, this, [this] { m_anterior = {}; update(); });
        cargar();
    }

    QSize sizeHint() const override { return QSize(Ancho, m_alto); }

protected:
    void showEvent(QShowEvent *e) override
    {
        QWidget::showEvent(e);
        m_pila.clear();
        cargar();
        m_entrada.stop();
        m_entrada.start();
        setFocus();
    }

    void paintEvent(QPaintEvent *) override
    {
        QPainter p(this);
        p.setRenderHint(QPainter::Antialiasing);
        const bool volando = m_desliz.state() == QAbstractAnimation::Running;
        const double t = volando ? m_desliz.currentValue().toDouble() : 1.0;
        if (volando) {
            // la página que se va sale hacia un lado mientras la nueva entra por el otro
            p.save();
            p.setOpacity(1.0 - t);
            p.translate(-m_sentido * Ancho * 0.45 * t, 0);
            pintar(p, m_anterior, false);
            p.restore();
            p.translate(m_sentido * Ancho * 0.45 * (1.0 - t), 0);
            p.setOpacity(t);
        }
        pintar(p, m_pagina, true);
    }

    void mouseMoveEvent(QMouseEvent *e) override
    {
        const int i = en(e->position());
        if (i != m_sobre) {
            m_sobre = i;
            update();
        }
        e->accept();
    }
    void leaveEvent(QEvent *) override
    {
        m_sobre = -1;
        update();
    }
    void mousePressEvent(QMouseEvent *e) override
    {
        m_pulsado = en(e->position());
        update();
        e->accept();
    }
    void mouseReleaseEvent(QMouseEvent *e) override
    {
        const int i = en(e->position());
        // sin pulsación previa: también vale mantener el botón derecho, arrastrar y soltar
        const bool vale = i >= 0 && (i == m_pulsado || (m_pulsado < 0 && e->button() == Qt::RightButton && m_entrada.currentTime() > 250));
        m_pulsado = -1;
        update();
        e->accept();
        if (vale)
            activar(i);
    }
    void wheelEvent(QWheelEvent *e) override
    {
        if (m_pagina.recorrido > 0) {
            m_pagina.corrido = qBound(0.0, m_pagina.corrido - e->angleDelta().y() / 3.0, m_pagina.recorrido);
            update();
        }
        e->accept();
    }
    void keyPressEvent(QKeyEvent *e) override
    {
        const int n = m_pagina.piezas.size();
        if ((e->key() == Qt::Key_Down || e->key() == Qt::Key_Up) && n) {
            const int paso = e->key() == Qt::Key_Down ? 1 : -1;
            int i = m_sobre < 0 ? (paso > 0 ? -1 : n) : m_sobre;
            for (int k = 0; k < n; ++k) {
                i = (i + paso + n) % n;
                if (activa(m_pagina.piezas[i]))
                    break;
            }
            m_sobre = i;
            // que la fila elegida quede a la vista
            const QRectF r = m_pagina.piezas[i].zona;
            if (m_pagina.recorrido > 0)
                m_pagina.corrido = qBound(0.0, qBound(r.bottom() + 10 - height(), m_pagina.corrido, r.top() - 46), m_pagina.recorrido);
            update();
        } else if ((e->key() == Qt::Key_Return || e->key() == Qt::Key_Enter || e->key() == Qt::Key_Space || e->key() == Qt::Key_Right) && m_sobre >= 0) {
            activar(m_sobre);
        } else if (e->key() == Qt::Key_Left && !m_pila.isEmpty()) {
            volver();
        } else {
            QWidget::keyPressEvent(e);
        }
    }

private:
    static constexpr int Ancho = 316;
    enum Tipo { Ficha, Fila, Redondo, Atras };
    struct Pieza {
        Tipo tipo;
        QRectF zona;
        QPointer<QAction> accion;
        QString texto, atajo;
        QColor color;
        int ficha = -1;
    };
    struct Pagina {
        QList<Pieza> piezas;
        QList<QRectF> tarjetas;
        QString titulo;
        double corrido = 0, recorrido = 0;
    };

    void cargar()
    {
        const Grupos g = m_de();
        Pagina p;
        static const struct { const char *texto; const char *color; } fichas[] = {
            {"Fondo", "#2f7bff"}, {"Widgets", "#8a4be8"}, {"Fotos", "#e0489c"}, {"Ajustes", "#5a6478"}};
        const double lado = (Ancho - 16 - 3 * 8) / 4.0;
        for (int i = 0; i < 4; ++i)
            p.piezas << Pieza{Ficha, QRectF(8 + i * (lado + 8), 8, lado, 70), nullptr, QString::fromUtf8(fichas[i].texto), {},
                              QColor(QString::fromLatin1(fichas[i].color)), i};
        double y = 88;
        for (const auto &lista : {g.escritorio, g.herramientas})
            y = tarjeta(p, lista, y);
        const double ancho = (Ancho - 16 - 16) / 3.0;
        int i = 0;
        for (QAction *a : g.sistema)
            p.piezas << Pieza{Redondo, QRectF(8 + i++ * (ancho + 8), y, ancho, 52), a, limpio(a->text()), {}, {}, -1};
        m_alto = int(y + 52 + 8);
        m_pagina = p;
        m_sobre = m_pulsado = -1;
        setFixedSize(Ancho, m_alto);
        update();
    }

    // una tarjeta con una fila por acción; devuelve dónde empieza la siguiente
    static double tarjeta(Pagina &p, const QList<QAction *> &lista, double y)
    {
        double fin = y + 4;
        for (QAction *a : lista) {
            if (!a || a->isSeparator() || !a->isVisible() || a->text().isEmpty())
                continue;
            p.piezas << Pieza{Fila, QRectF(12, fin, Ancho - 24, 32), a, limpio(a->text()), a->shortcut().toString(QKeySequence::NativeText), {}, -1};
            fin += 32;
        }
        if (fin == y + 4)
            return y;
        p.tarjetas << QRectF(8, y, Ancho - 16, fin + 4 - y);
        return fin + 4 + 8;
    }

    static bool activa(const Pieza &z) { return z.tipo == Ficha || z.tipo == Atras || (z.accion && z.accion->isEnabled()); }

    int en(const QPointF &punto) const
    {
        for (int i = 0; i < m_pagina.piezas.size(); ++i) {
            const Pieza &z = m_pagina.piezas[i];
            const QPointF q = z.tipo == Atras ? punto : punto + QPointF(0, m_pagina.corrido);
            if (z.zona.contains(q) && activa(z) && (z.tipo == Atras || !m_pagina.recorrido || punto.y() > 44))
                return i;
        }
        return -1;
    }

    void pintar(QPainter &p, const Pagina &pg, bool actual)
    {
        const QColor tinta = palette().color(QPalette::WindowText);
        const auto velo = [&tinta](int a) { QColor c = tinta; c.setAlpha(a); return c; };
        const double avance = m_entrada.state() == QAbstractAnimation::Running ? m_entrada.currentValue().toDouble() : 1.0;
        // cada pieza sale un poco después de la de arriba
        const auto llegada = [avance](double y) {
            static const QEasingCurve curva(QEasingCurve::OutBack);
            return curva.valueForProgress(qBound(0.0, (avance - y / 900.0) / 0.55, 1.0));
        };
        const double base = p.opacity();

        p.save();
        if (pg.recorrido > 0)
            p.setClipRect(QRectF(0, 44, Ancho, height() - 44));
        p.translate(0, -pg.corrido);
        p.setPen(Qt::NoPen);
        for (const QRectF &r : pg.tarjetas) {
            const double k = llegada(r.top());
            p.setOpacity(base * qBound(0.0, k, 1.0));
            const QRectF c = r.translated(0, (1 - k) * 14);
            p.setBrush(velo(18));
            p.setPen(QPen(velo(30), 1));
            p.drawRoundedRect(c.adjusted(.5, .5, -.5, -.5), 14, 14);
        }
        for (int i = 0; i < pg.piezas.size(); ++i) {
            const Pieza &z = pg.piezas[i];
            if (z.tipo == Atras)
                continue;
            const double k = llegada(z.zona.top());
            const bool sobre = actual && i == m_sobre, hundida = sobre && i == m_pulsado;
            p.save();
            p.setOpacity(base * qBound(0.0, k, 1.0) * (activa(z) ? 1.0 : 0.38));
            p.translate(0, (1 - k) * 14);
            if (z.tipo == Ficha)
                ficha(p, z, tinta, sobre, hundida, k);
            else if (z.tipo == Fila)
                fila(p, z, velo, sobre);
            else
                redondo(p, z, velo, sobre, hundida);
            p.restore();
        }
        p.restore();

        for (int i = 0; i < pg.piezas.size(); ++i) {
            const Pieza &z = pg.piezas[i];
            if (z.tipo != Atras)
                continue;
            p.setOpacity(base);
            p.setPen(Qt::NoPen);
            p.setBrush(velo(actual && i == m_sobre ? 55 : 28));
            p.drawEllipse(z.zona);
            p.setPen(QPen(tinta, 1.8, Qt::SolidLine, Qt::RoundCap, Qt::RoundJoin));
            const QPointF c = z.zona.center();
            p.drawPolyline(QPolygonF{c + QPointF(2.5, -5), c + QPointF(-3, 0), c + QPointF(2.5, 5)});
            QFont f = font();
            f.setBold(true);
            p.setFont(f);
            p.drawText(QRectF(48, 8, Ancho - 96, 30), Qt::AlignCenter, pg.titulo);
            p.setFont(font());
        }
    }

    void ficha(QPainter &p, const Pieza &z, const QColor &tinta, bool sobre, bool hundida, double k)
    {
        const double escala = (hundida ? 0.92 : sobre ? 1.07 : 1.0) * (0.7 + 0.3 * k);
        const QPointF c(z.zona.center().x(), z.zona.top() + 24);
        const QRectF r(c.x() - 24 * escala, c.y() - 24 * escala, 48 * escala, 48 * escala);
        QLinearGradient g(r.topLeft(), r.bottomLeft());
        g.setColorAt(0, z.color.lighter(128));
        g.setColorAt(1, z.color);
        QLinearGradient filo(r.topLeft(), r.bottomRight());
        filo.setColorAt(0, QColor(255, 255, 255, 220));
        filo.setColorAt(.45, QColor(255, 255, 255, 40));
        filo.setColorAt(1, QColor(255, 255, 255, 130));
        p.setBrush(g);
        p.setPen(QPen(QBrush(filo), 1.2));
        p.drawRoundedRect(r, r.width() * .3, r.width() * .3);
        const double lado = 24 * escala;
        glifo(z.ficha).paint(&p, QRectF(c.x() - lado / 2, c.y() - lado / 2, lado, lado).toRect());
        QFont f = font();
        f.setPointSizeF(f.pointSizeF() * 0.84);
        p.setFont(f);
        p.setPen(tinta);
        p.drawText(QRectF(z.zona.left() - 4, z.zona.top() + 52, z.zona.width() + 8, 18), Qt::AlignCenter, z.texto);
        p.setFont(font());
    }

    template<typename V>
    void fila(QPainter &p, const Pieza &z, V velo, bool sobre)
    {
        if (sobre) {
            p.setPen(Qt::NoPen);
            p.setBrush(QColor(47, 123, 255, 225));
            p.drawRoundedRect(z.zona, 10, 10);
        }
        const QColor tinta = sobre ? QColor(Qt::white) : velo(255);
        const QRectF r = z.zona;
        const QRect icono(int(r.left() + 9), int(r.center().y() - 8), 17, 17);
        if (z.accion && z.accion->isCheckable() && z.accion->isChecked()) {
            p.setPen(QPen(tinta, 2, Qt::SolidLine, Qt::RoundCap, Qt::RoundJoin));
            p.drawPolyline(QPolygonF{QPointF(icono.left() + 3, icono.center().y()), QPointF(icono.left() + 7, icono.center().y() + 4),
                                     QPointF(icono.right() - 2, icono.center().y() - 4)});
        } else if (z.accion) {
            z.accion->icon().paint(&p, icono);
        }
        const bool sub = z.accion && z.accion->menu<QMenu *>();
        const double derecha = sub ? 26 : z.atajo.isEmpty() ? 10 : p.fontMetrics().horizontalAdvance(z.atajo) + 18;
        p.setPen(tinta);
        const QRectF hueco = r.adjusted(35, 0, -derecha, 0);
        p.drawText(hueco, Qt::AlignVCenter | Qt::AlignLeft, p.fontMetrics().elidedText(z.texto, Qt::ElideRight, int(hueco.width())));
        if (sub) {
            p.setPen(QPen(tinta, 1.6, Qt::SolidLine, Qt::RoundCap, Qt::RoundJoin));
            const QPointF c(r.right() - 14, r.center().y());
            p.drawPolyline(QPolygonF{c + QPointF(-2.5, -4.5), c + QPointF(2.5, 0), c + QPointF(-2.5, 4.5)});
        } else if (!z.atajo.isEmpty()) {
            p.setPen(sobre ? QColor(255, 255, 255, 200) : velo(120));
            p.drawText(r.adjusted(0, 0, -10, 0), Qt::AlignVCenter | Qt::AlignRight, z.atajo);
        }
    }

    template<typename V>
    void redondo(QPainter &p, const Pieza &z, V velo, bool sobre, bool hundida)
    {
        const QPointF c(z.zona.center().x(), z.zona.top() + 18);
        const double radio = hundida ? 16 : sobre ? 19 : 17.5;
        p.setPen(QPen(velo(45), 1));
        p.setBrush(sobre ? QBrush(QColor(47, 123, 255, 225)) : QBrush(velo(24)));
        p.drawEllipse(c, radio, radio);
        if (z.accion)
            z.accion->icon().paint(&p, QRect(int(c.x() - 9), int(c.y() - 9), 18, 18));
        QFont f = font();
        f.setPointSizeF(f.pointSizeF() * 0.8);
        p.setFont(f);
        p.setPen(velo(210));
        p.drawText(QRectF(z.zona.left() - 6, z.zona.top() + 37, z.zona.width() + 12, 16), Qt::AlignCenter, z.texto);
        p.setFont(font());
    }

    void deslizar(const Pagina &nueva, int sentido)
    {
        m_anterior = m_pagina;
        m_pagina = nueva;
        m_sentido = sentido;
        m_sobre = m_pulsado = -1;
        m_desliz.stop();
        m_desliz.setStartValue(0.0);
        m_desliz.setEndValue(1.0);
        m_desliz.start();
        update();
    }

    void entrar(QAction *accion)
    {
        QMenu *menu = accion->menu<QMenu *>();
        // «Crear nuevo» y compañía se llenan justo antes de abrirse
        QMetaObject::invokeMethod(menu, "aboutToShow", Qt::DirectConnection);
        Pagina p;
        p.titulo = limpio(accion->text());
        p.piezas << Pieza{Atras, QRectF(10, 9, 28, 28), nullptr, {}, {}, {}, -1};
        double y = 46;
        QList<QAction *> grupo;
        for (QAction *a : menu->actions()) {
            if (a->isSeparator()) {
                y = tarjeta(p, grupo, y);
                grupo.clear();
            } else {
                grupo << a;
            }
        }
        y = tarjeta(p, grupo, y);
        // el menú no cambia de tamaño al vuelo: si no cabe, se desplaza con la rueda
        p.recorrido = qMax(0.0, y - height());
        m_pila << m_pagina;
        deslizar(p, 1);
    }

    void volver()
    {
        const Pagina antes = m_pila.takeLast();
        deslizar(antes, -1);
    }

    void cerrar()
    {
        for (QWidget *w = parentWidget(); w; w = w->parentWidget())
            if (auto *menu = qobject_cast<QMenu *>(w)) {
                menu->close();
                return;
            }
    }

    void activar(int i)
    {
        const Pieza z = m_pagina.piezas.value(i);
        if (z.tipo == Atras) {
            volver();
            return;
        }
        if (z.tipo == Ficha) {
            cerrar();
            if (z.ficha == 0)
                lanzar(QStringLiteral("cristal-settings"), {QStringLiteral("fondo")});
            else if (z.ficha == 1)
                pedirIsla(QStringLiteral("@widgets"));
            else if (z.ficha == 2)
                pedirIsla(QStringLiteral("@galeria"));
            else
                lanzar(QStringLiteral("cristal-settings"), {});
            return;
        }
        QPointer<QAction> a = z.accion;
        if (!a || !a->isEnabled())
            return;
        if (a->menu<QMenu *>()) {
            entrar(a);
            return;
        }
        cerrar();
        // con el menú ya cerrado: así los diálogos que abra la acción no quedan debajo
        QTimer::singleShot(0, a.data(), [a] {
            if (a)
                a->trigger();
        });
    }

    std::function<Grupos()> m_de;
    Pagina m_pagina, m_anterior;
    QList<Pagina> m_pila;
    QVariantAnimation m_entrada, m_desliz;
    int m_sobre = -1, m_pulsado = -1, m_sentido = 1, m_alto = 200;
};

class Lienzo : public QWidgetAction
{
public:
    Lienzo(std::function<Grupos()> de, QObject *parent)
        : QWidgetAction(parent), m_de(std::move(de))
    {
    }

protected:
    QWidget *createWidget(QWidget *parent) override { return new Panel(m_de, parent); }

private:
    std::function<Grupos()> m_de;
};

class MenuIsla : public Plasma::ContainmentActions
{
    Q_OBJECT
public:
    MenuIsla(QObject *parent, const QVariantList &args)
        : Plasma::ContainmentActions(parent, args)
    {
        m_lienzo = new Lienzo([this] { return grupos(); }, this);
        m_relleno = new QAction(this);
        m_relleno->setVisible(false);
        m_terminal = nueva(QStringLiteral("Abrir terminal"), QStringLiteral("utilities-terminal"), [] {
            const bool isla = QFileInfo::exists(QDir::homePath() + QStringLiteral("/.local/bin/terminal-isla"));
            lanzar(isla ? QStringLiteral("terminal-isla") : QStringLiteral("konsole"), {});
        });
        m_bloquear = nueva(QStringLiteral("Bloquear"), QStringLiteral("system-lock-screen"), [] {
            lanzar(QStringLiteral("loginctl"), {QStringLiteral("lock-session")});
        });
        m_salir = nueva(QStringLiteral("Apagar"), QStringLiteral("system-shutdown"), [] {
            lanzar(QStringLiteral("busctl"), {QStringLiteral("--user"), QStringLiteral("call"), QStringLiteral("org.kde.LogoutPrompt"),
                                              QStringLiteral("/LogoutPrompt"), QStringLiteral("org.kde.LogoutPrompt"), QStringLiteral("promptAll")});
        });
        m_pantalla = nueva(QStringLiteral("Pantalla"), QStringLiteral("preferences-desktop-display"), [] {
            lanzar(QStringLiteral("systemsettings"), {QStringLiteral("kcm_kscreen")});
        });
        QTimer::singleShot(4000, this, [this] { usarNuestroSelector(); });
    }

    QList<QAction *> contextualActions() override
    {
        usarNuestroSelector();
        // Con una sola entrada Plasma no abre el menú: la ejecuta. Por eso va otra, que no se ve.
        return {m_lienzo, m_relleno};
    }

private:
    // «Escritorio e imagen de fondo» (Ctrl+Mayús+D y el modo de edición) abre el selector de IslaUI
    void usarNuestroSelector()
    {
        Plasma::Containment *c = containment();
        QAction *a = c ? c->internalAction(QStringLiteral("configure")) : nullptr;
        if (!a || a == m_cambiada)
            return;
        m_cambiada = a;
        QObject::disconnect(a, &QAction::triggered, nullptr, nullptr);
        connect(a, &QAction::triggered, this, [] { lanzar(QStringLiteral("cristal-settings"), {QStringLiteral("fondo")}); });
    }

    Grupos grupos()
    {
        Grupos g;
        Plasma::Containment *c = containment();
        g.sistema = {m_bloquear, m_salir, m_pantalla};
        g.herramientas = {m_terminal};
        if (!c)
            return g;
        g.escritorio = c->contextualActions();
        if (c->corona())
            if (QAction *editar = c->corona()->action(QStringLiteral("edit mode")))
                g.herramientas << editar;
        // p. ej. «siguiente imagen» si el fondo es un pase de diapositivas
        if (auto *fondo = c->property("wallpaperGraphicsObject").value<QObject *>()) {
            auto extra = fondo->property("contextualActions").value<QQmlListProperty<QAction>>();
            if (extra.count && extra.at)
                for (qsizetype i = 0; i < extra.count(&extra); ++i)
                    g.herramientas << extra.at(&extra, i);
        }
        return g;
    }

    template<typename F>
    QAction *nueva(const QString &texto, const QString &icono, F hacer)
    {
        auto *a = new QAction(QIcon::fromTheme(icono), texto, this);
        connect(a, &QAction::triggered, this, hacer);
        return a;
    }

    Lienzo *m_lienzo = nullptr;
    QAction *m_relleno = nullptr;
    QAction *m_terminal = nullptr, *m_bloquear = nullptr, *m_salir = nullptr, *m_pantalla = nullptr;
    QPointer<QAction> m_cambiada;
};

K_PLUGIN_CLASS_WITH_JSON(MenuIsla, "menu.json")

#include "menu.moc"
