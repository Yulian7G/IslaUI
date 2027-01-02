.pragma library
// La rejilla de los widgets: todos miden lo mismo según su forma (pequeño, barra o grande), caen en
// casillas y no se enciman. Soltar uno sobre otro los junta en una pila.
var G = 14, PX = 172, PY = 86

function primera(o, paso) { return o - Math.floor(o / paso) * paso }
// la casilla más cercana a v que quepa entre 0 y max
function casilla(v, o, paso, max) {
    var lo = primera(o, paso), hi = lo + Math.max(0, Math.floor((max - lo) / paso)) * paso
    return Math.max(lo, Math.min(hi, lo + Math.round((v - lo) / paso) * paso))
}
function choca(a, b) { return a.x < b.x + b.w + G - 1 && a.x + a.w + G - 1 > b.x && a.y < b.y + b.h + G - 1 && a.y + a.h + G - 1 > b.y }
// el hueco libre más cercano a (x, y), o null si no queda ninguno. g = { ox, oy, w, h }: origen de la rejilla y tamaño del sitio
function libre(otros, x, y, w, h, g) {
    var mejor = null, menor = 0
    for (var cy = primera(g.oy, PY); cy + h <= g.h; cy += PY)
        for (var cx = primera(g.ox, PX); cx + w <= g.w; cx += PX) {
            var r = { x: cx, y: cy, w: w, h: h }
            if (otros.some(function (o) { return choca(r, o) })) continue
            var d = (cx - x) * (cx - x) + (cy - y) * (cy - y)
            if (mejor === null || d < menor) { mejor = { x: cx, y: cy }; menor = d }
        }
    return mejor
}
// dónde quedaría r al soltarlo: encima de otro (para apilar) y el hueco libre más cercano (o null)
function soltar(otros, r, g) {
    var cx = r.x + r.w / 2, cy = r.y + r.h / 2, encima = null
    otros.forEach(function (o) { if (encima === null && cx >= o.x && cx <= o.x + o.w && cy >= o.y && cy <= o.y + o.h) encima = o })
    var p = libre(otros, casilla(r.x, g.ox, PX, g.w - r.w), casilla(r.y, g.oy, PY, g.h - r.h), r.w, r.h, g)
    return { encima: encima, sitio: p }
}
