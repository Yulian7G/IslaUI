// Menús y desplegables: crecen desde donde está el puntero, con un rebote corto, y al cerrarse se
// recogen hacia el mismo sitio. Sustituye al fundido de Plasma (fadingpopups).
"use strict";


function esMenu(w) {
    if (w.canBeAnimatedByPopupOpenCloseEffect !== undefined)
        return w.canBeAnimatedByPopupOpenCloseEffect;
    return w.popupWindow || w.popupMenu || w.dropdownMenu;
}

// cuánto se corre el centro para que, encogido, quede pegado a la esquina del puntero
function hacia(w, escala) {
    var p = effects.cursorPos;
    var dx = Math.max(-w.width / 2, Math.min(w.width / 2, p.x - (w.x + w.width / 2)));
    var dy = Math.max(-w.height / 2, Math.min(w.height / 2, p.y - (w.y + w.height / 2)));
    return { value1: dx * (1 - escala), value2: dy * (1 - escala) };
}

// los globos de ayuda y demás cosas pequeñas solo se funden
function pequeno(w) { return w.tooltip || w.height < 60; }

function parar(w) {
    if (w.islaAbre) { cancel(w.islaAbre); delete w.islaAbre; }
}

function abrir(w) {
    if (effects.hasActiveFullScreenEffect || !w.visible || !esMenu(w))
        return;
    if (!effect.grab(w, Effect.WindowAddedGrabRole))
        return;
    // El cristal acompaña a la escala. Se queda puesto: si se retira al acabar el fundido (que dura menos),
    // el menú sigue creciendo sin desenfoque
    w.setData(Effect.WindowForceBlurRole, true);
    var lista = [{ type: Effect.Opacity, from: 0, curve: QEasingCurve.OutQuad, duration: animationTime(70) }];
    if (!pequeno(w)) {
        lista.push({ type: Effect.Scale, from: 0.72, curve: QEasingCurve.OutBack, duration: animationTime(300) });
        lista.push({ type: Effect.Translation, from: hacia(w, 0.72), curve: QEasingCurve.OutBack, duration: animationTime(300) });
    }
    w.islaAbre = animate({ window: w, duration: animationTime(300), animations: lista });
}

function cerrar(w) {
    if (effects.hasActiveFullScreenEffect || !w.visible || w.skipsCloseAnimation || !esMenu(w))
        return;
    if (!effect.grab(w, Effect.WindowClosedGrabRole))
        return;
    parar(w);
    w.setData(Effect.WindowForceBlurRole, true);
    // entero mientras se encoge y solo al final se apaga
    var lista = [{ type: Effect.Opacity, to: 0, curve: QEasingCurve.Linear, delay: animationTime(90), duration: animationTime(70) }];
    if (!pequeno(w)) {
        lista.push({ type: Effect.Scale, to: 0.8, curve: QEasingCurve.InCubic, duration: animationTime(160) });
        lista.push({ type: Effect.Translation, to: hacia(w, 0.8), curve: QEasingCurve.InCubic, duration: animationTime(160) });
    }
    w.islaCierra = animate({ window: w, duration: animationTime(160), animations: lista });
}

effects.windowAdded.connect(abrir);
effects.windowClosed.connect(cerrar);
