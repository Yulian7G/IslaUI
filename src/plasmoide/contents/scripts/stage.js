// IslaStage de IslaUI (se carga en KWin): deja en escena la app que usas, centrada,
// y guarda las demás de esa pantalla; la columna de la izquierda las muestra.
var PANTALLAS = [];     // las que tienen columna (lo escribe stage.sh)
var JUNTAS = [];        // apps marcadas: se quedan a la vista junto a las demás (lo escribe stage.sh)
var ACOMODAR = false;   // recién marcadas: ponerlas lado a lado
function marcada(w) {
    var limpio = function (t) { return String(t || "").toLowerCase().replace(/\.desktop$/, ""); };
    var a = limpio(w.desktopFileName), b = limpio(w.resourceClass);
    return JUNTAS.some(function (j) { var k = limpio(j); return k === a || k === b; });
}
function enColumna(salida) {
    if (!PANTALLAS.length || !salida || !salida.geometry) return true;
    return PANTALLAS.some(function (p) { return Math.abs(salida.geometry.x - p.x) < 2 && Math.abs(salida.geometry.y - p.y) < 2; });
}
function ventana(w) {
    return w && w.normalWindow && !w.skipTaskbar && !w.deleted;
}
function aqui(w) {
    return w.onAllDesktops || w.desktops.length === 0 || w.desktops.indexOf(workspace.currentDesktop) >= 0;
}
function centrar(w) {
    if (w.fullScreen || !w.moveable || w.move || w.resize) return;
    var a = workspace.clientArea(KWin.PlacementArea, w);
    var g = w.frameGeometry;
    // una ventana maximizada ya ocupa el escenario (la columna tiene su sitio reservado)
    if (g.width >= a.width - 2 && g.height >= a.height - 2) return;
    // en la pantalla de la columna se centra sin meterse debajo de ella
    var o = w.output && w.output.geometry;
    if (o && PANTALLAS.length && enColumna(w.output) && a.x < o.x + 176)
        a = { x: o.x + 176, y: a.y, width: a.width - (o.x + 176 - a.x), height: a.height };
    var ancho = w.resizeable ? Math.min(g.width, a.width) : g.width;
    var alto = w.resizeable ? Math.min(g.height, a.height) : g.height;
    w.frameGeometry = {
        x: Math.round(a.x + Math.max(0, (a.width - ancho) / 2)),
        y: Math.round(a.y + Math.max(0, (a.height - alto) / 2)),
        width: ancho, height: alto
    };
}
function escena(activa) {
    if (!ventana(activa)) return;              // escritorio, barra, Faro: no cambian la escena
    if (!enColumna(activa.output)) return;
    var lista = workspace.windowList();
    for (var i = 0; i < lista.length; i++) {
        var w = lista[i];
        if (w === activa || !ventana(w) || !aqui(w) || w.minimized || !w.minimizable) continue;
        if (w.output !== activa.output) continue;   // cada pantalla tiene su escena
        if (w.resourceClass.toString() === activa.resourceClass.toString()) continue;   // misma app: juntas
        if (marcada(w)) continue;
        w.minimized = true;
    }
    // una marcada se queda donde está: centrarla taparía a las otras
    if (!activa.transient && !marcada(activa)) centrar(activa);
}
// las marcadas de cada pantalla, una ventana por app, en columnas (o en dos filas si son más de tres)
function acomodar() {
    var grupos = [], lista = workspace.windowList();
    for (var i = 0; i < lista.length; i++) {
        var w = lista[i];
        if (!ventana(w) || !aqui(w) || !marcada(w) || !w.output || !enColumna(w.output)) continue;
        if (w.minimized) w.minimized = false;
        var g = null;
        for (var k = 0; k < grupos.length; k++) if (grupos[k].salida === w.output) g = grupos[k];
        if (!g) { g = { salida: w.output, apps: [], ventanas: [] }; grupos.push(g); }
        var app = w.resourceClass.toString();
        if (g.apps.indexOf(app) < 0) { g.apps.push(app); g.ventanas.push(w); }
    }
    grupos.forEach(function (g) {
        var n = g.ventanas.length;
        if (n < 2) return;
        var a = workspace.clientArea(KWin.PlacementArea, g.ventanas[0]), o = g.salida.geometry;
        if (PANTALLAS.length && a.x < o.x + 176) a = { x: o.x + 176, y: a.y, width: a.width - (o.x + 176 - a.x), height: a.height };
        var filas = n > 3 ? 2 : 1, cols = Math.ceil(n / filas), sep = 10;
        g.ventanas.forEach(function (w, i) {
            if (w.fullScreen || !w.moveable || !w.resizeable) return;
            if (w.setMaximize) w.setMaximize(false, false);
            var fila = Math.floor(i / cols), enFila = Math.min(cols, n - fila * cols);
            var ancho = (a.width - sep * (enFila + 1)) / enFila, alto = (a.height - sep * (filas + 1)) / filas;
            w.frameGeometry = { x: Math.round(a.x + sep + (i - fila * cols) * (ancho + sep)), y: Math.round(a.y + sep + fila * (alto + sep)),
                                width: Math.round(ancho), height: Math.round(alto) };
        });
    });
}
workspace.windowActivated.connect(escena);
if (ACOMODAR) acomodar();
escena(workspace.activeWindow);
