#include <fcntl.h>
#include <unistd.h>
#include <QFile>
#include <QIcon>
#include <QJsonDocument>
#include <QJsonObject>
// Ventana del instalador de IslaUI: carga Main.qml, pide el desenfoque a KWin y ejecuta motor.sh
#include <QGuiApplication>
#include <QPainterPath>
#include <QProcess>
#include <QQmlApplicationEngine>
#include <QQmlContext>
#include <QQuickWindow>
#include <QStandardPaths>
#ifdef HAVE_KWS
#include <KWindowEffects>
#endif

class Motor : public QObject
{
    Q_OBJECT
    Q_PROPERTY(bool hayChrome READ hayChrome CONSTANT)
    Q_PROPERTY(bool instalado READ instalado CONSTANT)
    Q_PROPERTY(bool tieneVoz READ tieneVoz CONSTANT)
    Q_PROPERTY(QString sistema READ sistema CONSTANT)
    Q_PROPERTY(QString distro READ distro CONSTANT)
    Q_PROPERTY(QString actualizar READ actualizar CONSTANT)
    Q_PROPERTY(QString equipo READ equipo CONSTANT)
    Q_PROPERTY(QString version READ version CONSTANT)
public:
    explicit Motor(const QString &dir) : m_dir(dir)
    {
        m_proc.setProcessChannelMode(QProcess::MergedChannels);
        connect(&m_proc, &QProcess::readyReadStandardOutput, this, [this] {
            while (m_proc.canReadLine())
                Q_EMIT linea(QString::fromUtf8(m_proc.readLine()).trimmed());
        });
        connect(&m_proc, &QProcess::finished, this, [this](int code, QProcess::ExitStatus st) {
            Q_EMIT fin(st == QProcess::NormalExit ? code : 1);
        });
    }
    bool hayChrome() const { return !QStandardPaths::findExecutable("google-chrome-stable").isEmpty(); }
    // hay algo de IslaUI puesto: el widget o la copia de tus ajustes anteriores
    bool instalado() const
    {
        const QString datos = QStandardPaths::writableLocation(QStandardPaths::GenericDataLocation);
        const QString conf = QStandardPaths::writableLocation(QStandardPaths::GenericConfigLocation);
        return QFile::exists(datos + "/plasma/plasmoids/org.local.dynamicisland/metadata.json")
            || QFile::exists(conf + "/isla-tema/anterior") || QFile::exists(conf + "/isla-tema/splash-anterior");
    }
    bool tieneVoz() const
    {
        return QFile::exists(QStandardPaths::writableLocation(QStandardPaths::GenericDataLocation) + "/islaui/voz/habla");
    }
    QString sistema() const { return qEnvironmentVariable("ISLAUI_SISTEMA", "Fedora"); }
    QString distro() const { return qEnvironmentVariable("ISLAUI_DISTRO", "Linux"); }
    // partes a reinstalar cuando se abre desde «Actualizaciones de IslaUI»
    QString actualizar() const { return qEnvironmentVariable("ISLAUI_ACTUALIZAR").simplified(); }
    // qué equipo es y qué perfil de rendimiento le conviene (JSON de ajustes.py)
    QString equipo() const { return qEnvironmentVariable("ISLAUI_EQUIPO"); }
    // la versión que se va a instalar, leída de lo que viene dentro
    QString version() const
    {
        QFile f(m_dir + "/src/plasmoide/metadata.json");
        if (!f.open(QIODevice::ReadOnly))
            return {};
        const QJsonObject o = QJsonDocument::fromJson(f.readAll()).object();
        const QString v = o.value("KPlugin").toObject().value("Version").toString();
        return o.value("X-IslaUI-Beta").toBool() ? v + " beta" : v;
    }
    Q_INVOKABLE void ejecutar(const QStringList &args)
    {
        if (m_proc.state() == QProcess::NotRunning)
            m_proc.start("bash", QStringList{m_dir + "/instalador/motor.sh"} + args);
    }
    // entrega la contraseña (o la cancelación) a sudo; no se guarda en ningún sitio
    Q_INVOKABLE void clave(const QString &tuberia, const QString &texto, bool aceptar)
    {
        // sin bloqueo: si nadie espera al otro lado, no se hace nada
        const int fd = ::open(QFile::encodeName(tuberia).constData(), O_WRONLY | O_NONBLOCK);
        if (fd < 0)
            return;
        QByteArray linea = aceptar ? "s" + texto.toUtf8() + "\n" : QByteArray("n\n");
        [[maybe_unused]] auto escrito = ::write(fd, linea.constData(), size_t(linea.size()));
        ::close(fd);
        linea.fill(0);
    }
    Q_INVOKABLE bool ocupado() const { return m_proc.state() != QProcess::NotRunning; }
    Q_INVOKABLE void cerrarSesion()
    {
        QProcess::startDetached("busctl", {"--user", "call", "org.kde.Shutdown", "/Shutdown", "org.kde.Shutdown", "logout"});
    }
Q_SIGNALS:
    void linea(const QString &texto);
    void fin(int codigo);
private:
    QString m_dir;
    QProcess m_proc;
};

int main(int argc, char **argv)
{
    QQuickWindow::setDefaultAlphaBuffer(true);
    QGuiApplication app(argc, argv);
    app.setApplicationName("islaui-setup");
    app.setDesktopFileName("org.islaui.instalador");
    const QString dir = argc > 1 ? QString::fromLocal8Bit(argv[1]) : QStringLiteral(".");
    app.setWindowIcon(QIcon(dir + "/instalador/islaui.svg"));
    Motor motor(dir);
    QQmlApplicationEngine engine;
    engine.rootContext()->setContextProperty("motor", &motor);
    engine.load(QUrl::fromLocalFile(dir + "/instalador/Main.qml"));
    if (engine.rootObjects().isEmpty())
        return 1;
    if (auto *win = qobject_cast<QQuickWindow *>(engine.rootObjects().first())) {
#ifdef HAVE_KWS
        auto blur = [win] {
            QPainterPath p;
            p.addRoundedRect(QRectF(0, 0, win->width(), win->height()), 28, 28);
            KWindowEffects::enableBlurBehind(win, true, QRegion(p.toFillPolygon().toPolygon()));
        };
        QObject::connect(win, &QWindow::widthChanged, win, blur);
        QObject::connect(win, &QWindow::heightChanged, win, blur);
        win->show();
        blur();
#endif
    }
    return app.exec();
}
#include "main.moc"
