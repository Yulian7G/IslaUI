// Pantalla de arranque de IslaUI y, con «despedida», la capa que queda al salir
#include <QDir>
#include <QElapsedTimer>
#include <QFile>
#include <QGuiApplication>
#include <QJsonDocument>
#include <QJsonObject>
#include <QProcess>
#include <QQmlApplicationEngine>
#include <QQuickWindow>
#include <QStandardPaths>
#include <QTimer>

// El sonido de inicio, salvo que en los ajustes se haya elegido el de Plasma o ninguno.
// Se lanza aparte para que termine de sonar aunque la pantalla ya se haya cerrado.
static void sonar(const QString &archivo)
{
    QFile ajustes(QStandardPaths::writableLocation(QStandardPaths::GenericConfigLocation) + QStringLiteral("/islaui/ajustes.json"));
    if (ajustes.open(QIODevice::ReadOnly)
        && QJsonDocument::fromJson(ajustes.readAll()).object().value(QStringLiteral("sonidoInicio")).toString(QStringLiteral("isla")) != QStringLiteral("isla"))
        return;
    QString reproductor = QStandardPaths::findExecutable(QStringLiteral("pw-play"));
    // con la sesión cargando, un margen de audio amplio evita que el sonido se entrecorte
    QString margen = QStringLiteral("--latency=250ms");
    if (reproductor.isEmpty()) {
        reproductor = QStandardPaths::findExecutable(QStringLiteral("paplay"));
        margen = QStringLiteral("--latency-msec=250");
    }
    if (!reproductor.isEmpty() && QFile::exists(archivo))
        QProcess::startDetached(QStringLiteral("systemd-run"),
                                {QStringLiteral("--user"), QStringLiteral("--collect"), QStringLiteral("--quiet"),
                                 QStringLiteral("--slice=session.slice"), QStringLiteral("--property=CPUWeight=900"), reproductor, margen, archivo});
}

// ¿Ya está plasmashell en marcha?
static bool hayPlasma()
{
    const QStringList procesos = QDir(QStringLiteral("/proc")).entryList(QDir::Dirs | QDir::NoDotAndDotDot);
    for (const QString &p : procesos) {
        QFile f(QStringLiteral("/proc/") + p + QStringLiteral("/comm"));
        if (p.at(0).isDigit() && f.open(QIODevice::ReadOnly) && f.readAll().startsWith("plasmashell"))
            return true;
    }
    return false;
}

// Tiempo de procesador ocupado y total, de /proc/stat
static std::pair<qint64, qint64> procesador()
{
    QFile f(QStringLiteral("/proc/stat"));
    if (!f.open(QIODevice::ReadOnly))
        return {0, 0};
    const QList<QByteArray> v = f.readLine().simplified().split(' ');
    qint64 total = 0;
    for (int i = 1; i < v.size() && i <= 8; ++i)
        total += v[i].toLongLong();
    const qint64 quieto = v.size() > 5 ? v[4].toLongLong() + v[5].toLongLong() : 0;
    return {total - quieto, total};
}

int main(int argc, char **argv)
{
    QQuickWindow::setDefaultAlphaBuffer(true);
    QGuiApplication app(argc, argv);
    const bool adios = argc > 1 && qstrcmp(argv[1], "despedida") == 0;
    QQmlApplicationEngine motor;
    motor.load(QUrl::fromLocalFile(app.applicationDirPath() + (adios ? QStringLiteral("/Cubierta.qml") : QStringLiteral("/Arranque.qml"))));
    if (motor.rootObjects().isEmpty())
        return 1;
    if (adios) {
        // dura lo que tarde el equipo; el tope es por si algo cancela la salida
        QTimer::singleShot(120000, &app, &QCoreApplication::quit);
        return app.exec();
    }
    QObject *raiz = motor.rootObjects().first();
    // La animación y el sonido esperan a que Plasma termine lo pesado; si no, se entrecortan.
    // Empiezan con el escritorio cargado y el procesador desahogado, o a los 6 segundos como mucho.
    QElapsedTimer reloj;
    reloj.start();
    auto antes = procesador();
    qint64 plasma = -1;
    int calmas = 0;
    QTimer vigia;
    QObject::connect(&vigia, &QTimer::timeout, &app, [&] {
        const auto ahora = procesador();
        const double uso = ahora.second > antes.second ? double(ahora.first - antes.first) / double(ahora.second - antes.second) : 0;
        antes = ahora;
        if (plasma < 0 && hayPlasma())
            plasma = reloj.elapsed();
        calmas = uso < 0.35 ? calmas + 1 : 0;
        if (reloj.elapsed() < 6000 && (plasma < 0 || reloj.elapsed() - plasma < 2000 || calmas < 3))
            return;
        vigia.stop();
        qInfo("IslaUI: empieza a los %lld ms (plasmashell visto a los %lld), procesador al %d %%", reloj.elapsed(), plasma, int(uso * 100));
        raiz->setProperty("calma", true);
        sonar(app.applicationDirPath() + QStringLiteral("/inicio.ogg"));
    });
    // el sonido, ya leído del disco para cuando toque
    if (QFile previo(app.applicationDirPath() + QStringLiteral("/inicio.ogg")); previo.open(QIODevice::ReadOnly))
        previo.readAll();
    vigia.start(250);
    // pase lo que pase, nunca se queda tapando el escritorio
    QTimer::singleShot(18000, &app, &QCoreApplication::quit);
    return app.exec();
}
