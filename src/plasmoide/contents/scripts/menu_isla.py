"""El menú de IslaUI para las apps hechas con QtWidgets (Archivos y Terminal).

Se arma un QMenu como siempre y se muestra con mostrar(): arriba van las fichas de la app, y debajo las
acciones en tarjetas, con submenús que se deslizan. Es el mismo dibujo que el menú del escritorio
(src/menu/menu.cpp); las apps en QML usan MenuIsla.qml."""
from PyQt6.QtCore import QByteArray, QEasingCurve, QPoint, QPointF, QRect, QRectF, Qt, QTimer, QVariantAnimation
from PyQt6.QtGui import QColor, QGuiApplication, QLinearGradient, QPainter, QPen, QPolygonF
from PyQt6.QtSvg import QSvgRenderer
from PyQt6.QtWidgets import QMenu, QWidget, QWidgetAction

ANCHO = 316
AZUL = QColor(47, 123, 255, 225)

# símbolos blancos propios, sobre 24×24: así no dependen del tema de iconos que tengas
GLIFOS = {
    "carpeta": "M3 7a2 2 0 0 1 2-2h4l2 2h8a2 2 0 0 1 2 2v8a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2zM12 11v5M9.5 13.5h5",
    "abrir": "M3 7a2 2 0 0 1 2-2h4l2 2h8a2 2 0 0 1 2 2v1M3 7v10a2 2 0 0 0 2 2h13l3-8H7l-4 8",
    "pestana": "M3 6a2 2 0 0 1 2-2h14a2 2 0 0 1 2 2v12a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2zM3 9h18M11 4v5",
    "ventana": "M3 6a2 2 0 0 1 2-2h14a2 2 0 0 1 2 2v12a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2zM3 9h18M12 12v5M9.5 14.5h5",
    "terminal": "M3 6a2 2 0 0 1 2-2h14a2 2 0 0 1 2 2v12a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2zM7 9l3 3-3 3M12.5 15h4",
    "info": "M12 3a9 9 0 1 0 0 18 9 9 0 0 0 0-18zM12 11v5.5M12 7.6v.1",
    "lapiz": "M4 20l1-4L16 5l3 3L8 19zM14 7l3 3",
    "basura": "M4 7h16M10 7V4h4v3M6 7l1 13h10l1-13M10 11v5M14 11v5",
    "copiar": "M9 9h11v11H9zM5 15H4V4h11v1",
    "pegar": "M9 4h6v3H9zM9 5.5H6v15h12v-15h-3M9 12h6M9 16h4",
    "buscar": "M10.5 4a6.5 6.5 0 1 0 0 13 6.5 6.5 0 0 0 0-13zM15.5 15.5L20 20",
    "todo": "M4 8V4h4M16 4h4v4M20 16v4h-4M8 20H4v-4M8 12h8",
}


def _glifo(p, nombre, centro, lado):
    svg = ('<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none" stroke="white" stroke-width="1.9" '
           'stroke-linecap="round" stroke-linejoin="round"><path d="%s"/></svg>' % GLIFOS[nombre])
    QSvgRenderer(QByteArray(svg.encode())).render(p, QRectF(centro.x() - lado / 2, centro.y() - lado / 2, lado, lado))


def _limpio(t):
    return t.split("\t")[0].replace("&&", "\x01").replace("&", "").replace("\x01", "&")


def _atajo(a):
    if "\t" in a.text():
        return a.text().split("\t", 1)[1]
    return a.shortcut().toString()


class _Pieza:
    def __init__(self, tipo, zona, accion=None, ficha=None):
        self.tipo, self.zona, self.accion, self.ficha = tipo, zona, accion, ficha


class _Pagina:
    def __init__(self):
        self.piezas, self.tarjetas, self.controles = [], [], []
        self.titulo, self.cabeza = "", 0
        self.corrido = self.recorrido = 0.0


class _Panel(QWidget):
    def __init__(self, origen, fichas, lienzo, tinta, tope):
        super().__init__(lienzo)
        self.origen, self.fichas, self.lienzo, self.tope = origen, fichas, lienzo, tope
        self.tinta = QColor(tinta)
        self.elegida = None
        self.pila, self.anterior, self.sentido = [], None, 1
        self.sobre = self.pulsado = -1
        self.ancho = ANCHO
        for a in origen.actions():
            if not a.isSeparator() and not isinstance(a, QWidgetAction):
                self.ancho = max(self.ancho, min(420, self.fontMetrics().horizontalAdvance(a.text()) + 90))
        self.setMouseTracking(True)
        self.setFocusPolicy(Qt.FocusPolicy.StrongFocus)
        self.entrada = QVariantAnimation(self)
        self.entrada.setStartValue(0.0)
        self.entrada.setEndValue(1.0)
        self.entrada.setDuration(420)
        self.desliz = QVariantAnimation(self)
        self.desliz.setStartValue(0.0)
        self.desliz.setEndValue(1.0)
        self.desliz.setDuration(260)
        self.desliz.setEasingCurve(QEasingCurve.Type.OutCubic)
        self.entrada.valueChanged.connect(lambda _: self.update())
        self.desliz.valueChanged.connect(lambda _: self.update())
        self.desliz.finished.connect(self._colocar)
        self.pagina = self._principal()
        self.setFixedSize(self.ancho, self.alto)
        self._colocar()
        self.entrada.start()

    # ── contenido
    def _principal(self):
        pg = _Pagina()
        y = 8.0
        if self.fichas:
            n = len(self.fichas)
            lado = (self.ancho - 16 - (n - 1) * 8) / n
            for i, f in enumerate(self.fichas):
                pg.piezas.append(_Pieza("ficha", QRectF(8 + i * (lado + 8), 8, lado, 70), ficha=f))
            y = 88.0
        pg.cabeza = y
        fin = self._tarjetas(pg, self.origen.actions(), y)
        self.alto = int(min(fin, self.tope))
        pg.recorrido = max(0.0, fin - self.alto)
        return pg

    def _tarjetas(self, pg, acciones, y):
        grupo = []
        for a in list(acciones) + [None]:
            if a is None or a.isSeparator():
                y = self._tarjeta(pg, grupo, y)
                grupo = []
            elif a.isVisible() and (a.text() or isinstance(a, QWidgetAction)):
                grupo.append(a)
        return y

    def _tarjeta(self, pg, grupo, y):
        if not grupo:
            return y
        fin = y + 4
        for a in grupo:
            control = a.defaultWidget() if isinstance(a, QWidgetAction) else None
            if control is not None:
                pg.controles.append((control, fin))
                fin += max(32, control.sizeHint().height(), control.minimumHeight())
            else:
                pg.piezas.append(_Pieza("fila", QRectF(12, fin, self.ancho - 24, 32), a))
                fin += 32
        pg.tarjetas.append(QRectF(8, y, self.ancho - 16, fin + 4 - y))
        return fin + 4 + 8

    def _colocar(self):
        """Los controles propios de la app (las etiquetas de color) van dentro de su tarjeta."""
        self.anterior = None
        for control, y in self.pagina.controles:
            control.setParent(self)
            arriba = int(y - self.pagina.corrido)
            control.setGeometry(12, arriba, self.ancho - 24, max(32, control.minimumHeight()))
            control.setVisible(arriba >= self.pagina.cabeza and arriba < self.alto - 16)
        self.update()

    def _esconder_controles(self):
        for control, _ in self.pagina.controles:
            control.hide()

    # ── dibujo
    def paintEvent(self, _):
        p = QPainter(self)
        p.setRenderHint(QPainter.RenderHint.Antialiasing)
        if self.anterior is not None and self.desliz.state() == QVariantAnimation.State.Running:
            t = float(self.desliz.currentValue())
            p.save()
            p.setOpacity(1.0 - t)
            p.translate(-self.sentido * self.ancho * 0.45 * t, 0)
            self._pintar(p, self.anterior, False)
            p.restore()
            p.translate(self.sentido * self.ancho * 0.45 * (1.0 - t), 0)
            p.setOpacity(t)
        self._pintar(p, self.pagina, True)

    def _velo(self, a):
        c = QColor(self.tinta)
        c.setAlpha(a)
        return c

    def _pintar(self, p, pg, actual):
        avance = float(self.entrada.currentValue()) if self.entrada.state() == QVariantAnimation.State.Running else 1.0
        curva = QEasingCurve(QEasingCurve.Type.OutBack)

        def llegada(y):
            return curva.valueForProgress(min(1.0, max(0.0, (avance - y / 900.0) / 0.55)))

        base = p.opacity()
        p.save()
        if pg.recorrido > 0:
            p.setClipRect(QRectF(0, pg.cabeza - 2, self.ancho, self.alto - pg.cabeza))
        p.translate(0, -pg.corrido)
        for r in pg.tarjetas:
            k = llegada(min(r.top(), 500))
            p.setOpacity(base * min(1.0, max(0.0, k)))
            c = r.translated(0, (1 - k) * 14)
            p.setBrush(self._velo(18))
            p.setPen(QPen(self._velo(30), 1))
            p.drawRoundedRect(c.adjusted(.5, .5, -.5, -.5), 14, 14)
        for i, z in enumerate(pg.piezas):
            if z.tipo != "fila":
                continue
            k = llegada(min(z.zona.top(), 500))
            p.save()
            p.setOpacity(base * min(1.0, max(0.0, k)) * (1.0 if self._activa(z) else 0.38))
            p.translate(0, (1 - k) * 14)
            self._fila(p, z, actual and i == self.sobre)
            p.restore()
        p.restore()
        for i, z in enumerate(pg.piezas):
            sobre = actual and i == self.sobre
            if z.tipo == "ficha":
                p.save()
                k = llegada(z.zona.top())
                p.setOpacity(base * min(1.0, max(0.0, k)))
                p.translate(0, (1 - k) * 14)
                self._ficha(p, z, sobre, sobre and i == self.pulsado, k)
                p.restore()
            elif z.tipo == "atras":
                p.setPen(Qt.PenStyle.NoPen)
                p.setBrush(self._velo(55 if sobre else 28))
                p.drawEllipse(z.zona)
                p.setPen(QPen(self.tinta, 1.8, Qt.PenStyle.SolidLine, Qt.PenCapStyle.RoundCap, Qt.PenJoinStyle.RoundJoin))
                c = z.zona.center()
                p.drawPolyline(QPolygonF([c + QPointF(2.5, -5), c + QPointF(-3, 0), c + QPointF(2.5, 5)]))
                f = self.font()
                f.setBold(True)
                p.setFont(f)
                p.drawText(QRectF(48, 8, self.ancho - 96, 30), Qt.AlignmentFlag.AlignCenter, pg.titulo)
                p.setFont(self.font())

    def _ficha(self, p, z, sobre, hundida, k):
        texto, glifo, color = z.ficha[0], z.ficha[1], QColor(z.ficha[2])
        activa = self._activa(z)
        if not activa:
            p.setOpacity(p.opacity() * 0.4)
        escala = (0.92 if hundida else 1.07 if sobre and activa else 1.0) * (0.7 + 0.3 * k)
        c = QPointF(z.zona.center().x(), z.zona.top() + 24)
        r = QRectF(c.x() - 24 * escala, c.y() - 24 * escala, 48 * escala, 48 * escala)
        g = QLinearGradient(r.topLeft(), r.bottomLeft())
        g.setColorAt(0, color.lighter(128))
        g.setColorAt(1, color)
        filo = QLinearGradient(r.topLeft(), r.bottomRight())
        for pos, a in ((0, 220), (.45, 40), (1, 130)):
            filo.setColorAt(pos, QColor(255, 255, 255, a))
        p.setBrush(g)
        pluma = QPen(filo, 1.2)
        p.setPen(pluma)
        p.drawRoundedRect(r, r.width() * .3, r.width() * .3)
        _glifo(p, glifo, c, 24 * escala)
        f = self.font()
        if f.pointSizeF() > 0:
            f.setPointSizeF(f.pointSizeF() * 0.84)
        else:       # la app da la letra en píxeles
            f.setPixelSize(max(9, round(f.pixelSize() * 0.84)))
        p.setFont(f)
        p.setPen(self.tinta)
        p.drawText(QRectF(z.zona.left() - 4, z.zona.top() + 52, z.zona.width() + 8, 18), Qt.AlignmentFlag.AlignCenter, texto)
        p.setFont(self.font())

    def _fila(self, p, z, sobre):
        a, r = z.accion, z.zona
        if sobre:
            p.setPen(Qt.PenStyle.NoPen)
            p.setBrush(AZUL)
            p.drawRoundedRect(r, 10, 10)
        tinta = QColor("white") if sobre else self.tinta
        icono = QRect(int(r.left() + 9), int(r.center().y() - 8), 17, 17)
        if a.isCheckable() and a.isChecked():
            p.setPen(QPen(tinta, 2, Qt.PenStyle.SolidLine, Qt.PenCapStyle.RoundCap, Qt.PenJoinStyle.RoundJoin))
            cy = icono.center().y()
            p.drawPolyline(QPolygonF([QPointF(icono.left() + 3, cy), QPointF(icono.left() + 7, cy + 4),
                                      QPointF(icono.right() - 2, cy - 4)]))
        elif not a.icon().isNull():
            a.icon().paint(p, icono)
        sub, atajo = a.menu() is not None, _atajo(a)
        derecha = 26 if sub else p.fontMetrics().horizontalAdvance(atajo) + 18 if atajo else 10
        p.setPen(tinta)
        hueco = r.adjusted(35, 0, -derecha, 0)
        p.drawText(hueco, Qt.AlignmentFlag.AlignVCenter | Qt.AlignmentFlag.AlignLeft,
                   p.fontMetrics().elidedText(_limpio(a.text()), Qt.TextElideMode.ElideRight, int(hueco.width())))
        if sub:
            p.setPen(QPen(tinta, 1.6, Qt.PenStyle.SolidLine, Qt.PenCapStyle.RoundCap, Qt.PenJoinStyle.RoundJoin))
            c = QPointF(r.right() - 14, r.center().y())
            p.drawPolyline(QPolygonF([c + QPointF(-2.5, -4.5), c + QPointF(2.5, 0), c + QPointF(-2.5, 4.5)]))
        elif atajo:
            p.setPen(QColor(255, 255, 255, 200) if sobre else self._velo(120))
            p.drawText(r.adjusted(0, 0, -10, 0), Qt.AlignmentFlag.AlignVCenter | Qt.AlignmentFlag.AlignRight, atajo)

    # ── ratón y teclado
    def _activa(self, z):
        if z.tipo == "atras":
            return True
        if z.tipo == "ficha":
            return len(z.ficha) < 5 or bool(z.ficha[4])
        return z.accion.isEnabled()

    def _en(self, punto):
        for i, z in enumerate(self.pagina.piezas):
            fila = z.tipo == "fila"
            q = punto + QPointF(0, self.pagina.corrido) if fila else punto
            if z.zona.contains(q) and self._activa(z) and (not fila or punto.y() >= self.pagina.cabeza - 2):
                return i
        return -1

    def mouseMoveEvent(self, e):
        i = self._en(e.position())
        if i != self.sobre:
            self.sobre = i
            self.update()
        e.accept()

    def leaveEvent(self, _):
        self.sobre = -1
        self.update()

    def mousePressEvent(self, e):
        self.pulsado = self._en(e.position())
        self.update()
        e.accept()

    def mouseReleaseEvent(self, e):
        i = self._en(e.position())
        vale = i >= 0 and (i == self.pulsado or (self.pulsado < 0 and e.button() == Qt.MouseButton.RightButton
                                                  and self.entrada.currentTime() > 250))
        self.pulsado = -1
        self.update()
        e.accept()
        if vale:
            self.activar(i)

    def wheelEvent(self, e):
        if self.pagina.recorrido > 0:
            self.pagina.corrido = min(self.pagina.recorrido, max(0.0, self.pagina.corrido - e.angleDelta().y() / 3.0))
            self._colocar()
        e.accept()

    def keyPressEvent(self, e):
        k, piezas = e.key(), self.pagina.piezas
        if k in (Qt.Key.Key_Down, Qt.Key.Key_Up) and piezas:
            paso = 1 if k == Qt.Key.Key_Down else -1
            i = self.sobre if self.sobre >= 0 else (-1 if paso > 0 else len(piezas))
            for _ in piezas:
                i = (i + paso) % len(piezas)
                if self._activa(piezas[i]):
                    break
            self.sobre = i
            r = piezas[i].zona
            if piezas[i].tipo == "fila" and self.pagina.recorrido > 0:
                c = min(max(self.pagina.corrido, r.bottom() + 10 - self.alto), r.top() - self.pagina.cabeza)
                self.pagina.corrido = min(self.pagina.recorrido, max(0.0, c))
                self._colocar()
            self.update()
        elif k in (Qt.Key.Key_Return, Qt.Key.Key_Enter, Qt.Key.Key_Space, Qt.Key.Key_Right) and self.sobre >= 0:
            self.activar(self.sobre)
        elif k == Qt.Key.Key_Left and self.pila:
            self.volver()
        else:
            e.ignore()      # Escape lo atiende el menú y se cierra

    # ── acciones
    def _deslizar(self, nueva, sentido):
        self._esconder_controles()
        self.anterior, self.pagina, self.sentido = self.pagina, nueva, sentido
        self.sobre = self.pulsado = -1
        self.desliz.stop()
        self.desliz.start()
        self.update()

    def entrar(self, accion):
        menu = accion.menu()
        menu.aboutToShow.emit()     # algunos se llenan justo antes de abrirse
        pg = _Pagina()
        pg.titulo, pg.cabeza = _limpio(accion.text()), 46.0
        pg.piezas.append(_Pieza("atras", QRectF(10, 9, 28, 28)))
        fin = self._tarjetas(pg, menu.actions(), 46.0)
        pg.recorrido = max(0.0, fin - self.alto)
        # el menú no cambia de tamaño al vuelo: un submenú largo se desplaza con la rueda
        self.pila.append(self.pagina)
        self._deslizar(pg, 1)

    def volver(self):
        self._deslizar(self.pila.pop(), -1)

    def activar(self, i):
        z = self.pagina.piezas[i]
        if z.tipo == "atras":
            self.volver()
        elif z.tipo == "ficha":
            self.elegida = z.ficha[3]
            self.lienzo.close()
        elif z.accion.menu() is not None:
            self.entrar(z.accion)
        else:
            self.elegida = z.accion.trigger
            self.lienzo.close()


def mostrar(origen, fichas, punto, tinta=None, desenfocar=None):
    """Abre el menú en «punto» (coordenadas de pantalla) y espera a que se cierre.

    origen: un QMenu con las acciones. fichas: hasta cuatro (texto, glifo, color, función[, activa]).
    desenfocar: función (ventana, rectángulo, radio) para las apps que ponen el cristal ellas mismas."""
    lienzo = QMenu(origen.parentWidget())
    lienzo.setObjectName("IslaMenu")        # la hoja de estilo de cada app lo redondea
    lienzo.setAttribute(Qt.WidgetAttribute.WA_TranslucentBackground)
    def cristal():
        # antes del primer cuadro: si el desenfoque llega después, la animación de entrada empieza nítida
        lienzo.ensurePolished()
        lienzo.winId()
        v = lienzo.windowHandle()
        if v:
            r = lienzo.rect() if lienzo.isVisible() else QRect(QPoint(0, 0), lienzo.sizeHint())
            desenfocar(v, r.adjusted(1, 1, -1, -1), 20)
    if desenfocar:
        lienzo.aboutToShow.connect(cristal)
        lienzo.aboutToShow.connect(lambda: QTimer.singleShot(0, cristal))
    pantalla = QGuiApplication.screenAt(punto) or QGuiApplication.primaryScreen()
    tope = int(pantalla.availableGeometry().height() * 0.85) if pantalla else 700
    tinta = tinta or origen.palette().windowText().color()
    panel = _Panel(origen, fichas, lienzo, tinta, tope)
    envoltura = QWidgetAction(lienzo)
    envoltura.setDefaultWidget(panel)
    lienzo.addAction(envoltura)
    panel.setFocus()
    lienzo.exec(punto)
    elegida = panel.elegida
    # los controles prestados vuelven a su sitio, para que sigan vivos con su menú
    for pg in [panel.pagina] + panel.pila:
        for control, _ in pg.controles:
            control.hide()
            control.setParent(origen)
    lienzo.deleteLater()
    if elegida:
        elegida()       # con el menú ya cerrado: los diálogos no quedan debajo
