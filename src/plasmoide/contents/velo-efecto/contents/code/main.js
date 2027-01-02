// Funde el fondo desenfocado del centro de control. Lo hace KWin porque es el único que puede
// desvanecer también el desenfoque: una aplicación solo puede ponerlo o quitarlo de golpe.
// La ventana del fondo se reconoce porque es de plasmashell y de tipo "splash".
function esElFondo(w) {
    return w.splash === true && String(w.windowClass).indexOf("plasmashell") !== -1;
}
effects.windowAdded.connect(function (w) {
    if (!esElFondo(w)) return;
    w.setData(Effect.WindowAddedGrabRole, effect);
    w.islaEntrada = animate({
        window: w, duration: animationTime(340),
        animations: [{ type: Effect.Opacity, from: 0.0, to: 1.0, curve: QEasingCurve.InOutSine }]
    });
});
effects.windowClosed.connect(function (w) {
    if (!esElFondo(w)) return;
    w.setData(Effect.WindowClosedGrabRole, effect);
    if (w.islaEntrada) { cancel(w.islaEntrada); w.islaEntrada = null; }
    animate({
        window: w, duration: animationTime(300),
        animations: [{ type: Effect.Opacity, from: 1.0, to: 0.0, curve: QEasingCurve.InOutSine }]
    });
});
