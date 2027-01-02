#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""Reloj de IslaUI: reloj mundial, alarmas, cronómetro y temporizadores.

Uso: reloj_isla.py
Lo tuyo vive en ~/.config/islaui/reloj.json; no sale de tu equipo.
"""
import datetime as dt
import json
import os
import sys
import time
import zoneinfo

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)

from PyQt6.QtCore import QEvent, QFileSystemWatcher, QLockFile, QObject, QRect, QTimer, QUrl, pyqtSignal, pyqtSlot  # noqa: E402
from PyQt6.QtGui import QGuiApplication, QIcon  # noqa: E402
from PyQt6.QtNetwork import QLocalServer, QLocalSocket  # noqa: E402
from PyQt6.QtQml import QQmlApplicationEngine  # noqa: E402

import reloj_motor as motor  # noqa: E402
from cristal import XDG_CONFIG, KWinGlass, cristal_glass_default  # noqa: E402

# nombres en español de las ciudades más buscadas; las demás salen con el nombre de su zona horaria
CIUDADES = {
    "America/Mexico_City": "Ciudad de México", "America/Cancun": "Cancún", "America/Tijuana": "Tijuana",
    "America/Monterrey": "Monterrey", "America/New_York": "Nueva York", "America/Los_Angeles": "Los Ángeles",
    "America/Chicago": "Chicago", "America/Denver": "Denver", "America/Toronto": "Toronto",
    "America/Vancouver": "Vancouver", "America/Bogota": "Bogotá", "America/Lima": "Lima",
    "America/Santiago": "Santiago de Chile", "America/Argentina/Buenos_Aires": "Buenos Aires",
    "America/Sao_Paulo": "São Paulo", "America/Caracas": "Caracas", "America/Havana": "La Habana",
    "America/Guatemala": "Guatemala", "America/Panama": "Panamá", "America/Costa_Rica": "San José (Costa Rica)",
    "America/Santo_Domingo": "Santo Domingo", "America/Montevideo": "Montevideo", "America/La_Paz": "La Paz",
    "America/Guayaquil": "Quito y Guayaquil", "Europe/Madrid": "Madrid", "Europe/London": "Londres",
    "Europe/Paris": "París", "Europe/Berlin": "Berlín", "Europe/Rome": "Roma", "Europe/Lisbon": "Lisboa",
    "Europe/Amsterdam": "Ámsterdam", "Europe/Brussels": "Bruselas", "Europe/Zurich": "Zúrich",
    "Europe/Moscow": "Moscú", "Europe/Istanbul": "Estambul", "Europe/Athens": "Atenas",
    "Europe/Stockholm": "Estocolmo", "Africa/Cairo": "El Cairo", "Africa/Johannesburg": "Johannesburgo",
    "Asia/Tokyo": "Tokio", "Asia/Seoul": "Seúl", "Asia/Shanghai": "Pekín y Shanghái", "Asia/Hong_Kong": "Hong Kong",
    "Asia/Singapore": "Singapur", "Asia/Bangkok": "Bangkok", "Asia/Kolkata": "Nueva Delhi y Bombay",
    "Asia/Dubai": "Dubái", "Asia/Jerusalem": "Jerusalén", "Asia/Manila": "Manila",
    "Australia/Sydney": "Sídney", "Pacific/Auckland": "Auckland", "Pacific/Honolulu": "Honolulú",
}


REGIONES = {"America": "América", "Europe": "Europa", "Africa": "África", "Asia": "Asia", "Australia": "Australia",
            "Pacific": "Pacífico", "Atlantic": "Atlántico", "Indian": "Océano Índico", "Antarctica": "Antártida", "Arctic": "Ártico"}


def nombre_de(zona):
    return CIUDADES.get(zona) or zona.rsplit("/", 1)[-1].replace("_", " ")


def desfase(zona, ahora=None):
    """Minutos respecto a UTC en este momento."""
    ahora = ahora or dt.datetime.now(dt.timezone.utc)
    try:
        return int(ahora.astimezone(zoneinfo.ZoneInfo(zona)).utcoffset().total_seconds() // 60)
    except (zoneinfo.ZoneInfoNotFoundError, ValueError, OSError):
        return 0


def sin_acentos(t):
    return t.lower().translate(str.maketrans("áéíóúüñ", "aeiouun"))


def limpiar(d, ahora=None):
    """Quita lo que ya pasó: alarmas de una vez que no sonaron y temporizadores terminados."""
    ahora = ahora or time.time()
    for a in d["alarmas"]:
        if a.get("activa") and not a.get("dias") and a.get("fecha", 0) < ahora - 60:
            a["activa"] = False
    d["temporizadores"] = [t for t in d["temporizadores"]
                           if t.get("resto") or t.get("hasta", 0) > ahora - motor.SONANDO_MAX - 60]


class Puente(QObject):
    cambiado = pyqtSignal()      # el archivo cambió (lo tocó una alarma al sonar, o la isla)

    def __init__(self):
        super().__init__()
        self.kwin = KWinGlass()
        os.makedirs(os.path.dirname(motor.ARCHIVO), exist_ok=True)
        self.vigia = QFileSystemWatcher([os.path.dirname(motor.ARCHIVO)])
        self.visto = motor.leer(motor.ARCHIVO)
        self.vigia.directoryChanged.connect(self._mirar)

    def _mirar(self, _ruta):
        ahora = motor.leer(motor.ARCHIVO)
        if ahora != self.visto:
            self.visto = ahora
            self.cambiado.emit()

    def _listo(self, d):
        self.visto = motor.leer(motor.ARCHIVO)
        motor.aplicar(d)

    @pyqtSlot(result=str)
    def estado(self):
        return json.dumps(motor.cargar())

    # ---------- reloj mundial ----------
    @pyqtSlot(str, result=str)
    def buscarCiudades(self, texto):
        b = sin_acentos(texto.strip())
        todas = sorted((z for z in zoneinfo.available_timezones() if "/" in z and not z.startswith(("Etc/", "SystemV/", "posix/", "right/"))),
                       key=lambda z: (z not in CIUDADES, sin_acentos(nombre_de(z))))
        hallar = [z for z in todas if not b or b in sin_acentos(nombre_de(z)) or b in sin_acentos(z.replace("_", " "))]
        return json.dumps([{"zona": z, "nombre": nombre_de(z), "region": REGIONES.get(z.split("/")[0], "")} for z in hallar[:60]])

    @pyqtSlot(result=str)
    def relojes(self):
        ahora = dt.datetime.now(dt.timezone.utc)
        local = int(ahora.astimezone().utcoffset().total_seconds() // 60)
        return json.dumps({"local": local, "ciudades": [
            {"zona": z, "nombre": nombre_de(z), "desfase": desfase(z, ahora)} for z in motor.cargar()["ciudades"]]})

    @pyqtSlot(str)
    def ponerCiudad(self, zona):
        with motor.cambiar() as d:
            if zona not in d["ciudades"]:
                d["ciudades"].append(zona)

    @pyqtSlot(str)
    def quitarCiudad(self, zona):
        with motor.cambiar() as d:
            d["ciudades"] = [z for z in d["ciudades"] if z != zona]

    # ---------- alarmas ----------
    @pyqtSlot(str)
    def guardarAlarma(self, texto):
        a = json.loads(texto)
        dias = sorted({int(x) for x in a.get("dias", []) if 0 <= int(x) < 7})
        nueva = {"id": a.get("id") or motor.nuevo_id(), "hora": "%02d:%02d" % (int(a["h"]) % 24, int(a["m"]) % 60),
                 "dias": dias, "etiqueta": str(a.get("etiqueta", "")).strip()[:60], "activa": True, "pospuesta": 0}
        if not dias:
            nueva["fecha"] = motor.proxima(nueva["hora"], []).timestamp()
        with motor.cambiar() as d:
            d["alarmas"] = [x for x in d["alarmas"] if x["id"] != nueva["id"]] + [nueva]
            d["alarmas"].sort(key=lambda x: x["hora"])
        self._listo(d)

    @pyqtSlot(str, bool)
    def activarAlarma(self, ident, si):
        with motor.cambiar() as d:
            a = motor.buscar(d["alarmas"], ident)
            if a:
                a["activa"], a["pospuesta"] = si, 0
                if si and not a.get("dias"):
                    a["fecha"] = motor.proxima(a["hora"], []).timestamp()
        self._listo(d)

    @pyqtSlot(str)
    def borrarAlarma(self, ident):
        with motor.cambiar() as d:
            d["alarmas"] = [x for x in d["alarmas"] if x["id"] != ident]
        self._listo(d)

    # ---------- temporizadores ----------
    @pyqtSlot(int, str)
    def temporizador(self, segundos, etiqueta):
        if segundos <= 0:
            return
        with motor.cambiar() as d:
            d["temporizadores"].append({"id": motor.nuevo_id(), "total": segundos, "hasta": time.time() + segundos,
                                        "resto": 0, "etiqueta": etiqueta.strip()[:60]})
        self._listo(d)

    @pyqtSlot(str, str)
    def orden(self, que, ident):
        motor.orden(que, ident)
        self.visto = motor.leer(motor.ARCHIVO)

    # ---------- cronómetro ----------
    @pyqtSlot(str)
    def guardarCrono(self, texto):
        with motor.cambiar() as d:
            d["crono"] = json.loads(texto)
        self.visto = motor.leer(motor.ARCHIVO)

    # ---------- ventana ----------
    @pyqtSlot(result=int)
    def vidrio(self):
        return cristal_glass_default()

    @pyqtSlot(result=bool)
    def botonesDerecha(self):
        try:
            with open(os.path.join(XDG_CONFIG, "islaui", "botones"), encoding="utf-8") as f:
                return f.read().startswith("derecha")
        except OSError:
            return False

    @pyqtSlot(QObject, int, int, int)
    def desenfocar(self, ventana, ancho, alto, radio):
        if ventana is None:
            return
        self.kwin.apply(ventana, QRect(0, 0, ancho, alto), radio, True)
        ventana.requestUpdate()


class SinMenu(QObject):
    """En los campos de texto no sale el menú genérico de Qt (los atajos siguen funcionando)."""

    def eventFilter(self, obj, ev):
        return ev.type() == QEvent.Type.ContextMenu


def main():
    app = QGuiApplication(sys.argv)
    app.setApplicationName("Reloj")
    app.setDesktopFileName("org.islaui.reloj")
    app.setWindowIcon(QIcon.fromTheme("islaui-reloj", QIcon(os.path.join(HERE, "reloj.svg"))))

    canal = "islaui-reloj-%d" % os.getuid()
    candado = QLockFile(os.path.join(os.environ.get("XDG_RUNTIME_DIR") or "/tmp", canal + ".lock"))
    candado.setStaleLockTime(0)
    if not candado.tryLock(300):
        s = QLocalSocket()
        s.connectToServer(canal)
        if s.waitForConnected(1500):
            s.write(b"mostrar")
            s.waitForBytesWritten(1000)
        return 0
    QLocalServer.removeServer(canal)
    servidor = QLocalServer()
    servidor.listen(canal)

    with motor.cambiar() as d:
        limpiar(d)
    motor.programar(d)

    puente = Puente()
    qml = QQmlApplicationEngine()
    qml.rootContext().setContextProperty("Puente", puente)
    qml.load(QUrl.fromLocalFile(os.path.join(HERE, "reloj_isla.qml")))
    if not qml.rootObjects():
        return 1
    ventana = qml.rootObjects()[0]
    sin_menu = SinMenu(ventana)
    ventana.installEventFilter(sin_menu)

    def otro():
        s = servidor.nextPendingConnection()

        def atender():
            s.readAll()
            ventana.show()
            ventana.raise_()
            ventana.requestActivate()
        s.readyRead.connect(atender)
    servidor.newConnection.connect(otro)
    app.aboutToQuit.connect(lambda: ventana.metaObject().invokeMethod(ventana, "guardarYa"))
    QTimer.singleShot(80, lambda: ventana.metaObject().invokeMethod(ventana, "cristal"))
    return app.exec()


if __name__ == "__main__":
    sys.exit(main())
