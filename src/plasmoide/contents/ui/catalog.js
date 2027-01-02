.pragma library
// Cada widget y sus variantes: [nombre, ancho, alto]
var kinds = [["clock", "Reloj"], ["calendar", "Calendario"], ["weather", "Clima"], ["battery", "Batería"],
             ["music", "Música"], ["system", "Sistema"], ["photo", "Fotos"], ["progress", "Progreso"],
             ["world", "Reloj mundial"], ["note", "Notas"], ["apps", "Accesos"], ["count", "Cuenta atrás"], ["moon", "Luna"]]
// Tres formas que encajan entre sí en la rejilla: pequeño (158×158), barra (330×72) y grande
// (330×158, o 330×330 el doble de alto)
var variants = {
    "clock": [["Digital", 330, 158], ["Analógico", 158, 158], ["Vertical", 158, 158]],
    "calendar": [["Mes", 330, 330], ["Hoy", 158, 158]],
    "weather": [["Clásico", 158, 158], ["Panorámico", 330, 158], ["Barra", 330, 72], ["Por horas", 330, 158], ["Semana", 330, 330]],
    "battery": [["Anillo", 158, 158], ["Barra", 330, 72]],
    "music": [["Mediana", 330, 158], ["Grande", 330, 330], ["Pequeña", 158, 158]],
    "system": [["Anillos", 330, 158], ["Memoria", 158, 158], ["Disco", 330, 72]],
    "photo": [["Cuadrada", 158, 158], ["Panorámica", 330, 158], ["Grande", 330, 330]],
    "progress": [["Año", 330, 158], ["Hoy", 158, 158]],
    "world": [["Ciudades", 330, 158], ["Una ciudad", 158, 158]],
    "note": [["Cuadrada", 158, 158], ["Ancha", 330, 158]],
    "apps": [["Barra", 330, 72], ["Cuadrícula", 158, 158]],
    "count": [["Fin de semana", 158, 158], ["Año nuevo", 158, 158]],
    "moon": [["Fase", 158, 158]],
    // solo en el centro de control
    "ccCal": [["Grande", 330, 330]], "ccWx": [["Grande", 330, 158]], "ccDev": [["Grande", 330, 158]]
}
// la variante de ese widget que mide justo eso (-1: no tiene)
function variantFor(kind, w, h) {
    var l = variants[kind] || []
    for (var i = 0; i < l.length; i++) if (l[i][1] === w && l[i][2] === h) return i
    return -1
}
// la siguiente variante; en una pila solo las de la misma medida
function nextVariant(kind, v, stacked) {
    var l = variants[kind] || variants.clock
    for (var i = 1; i < l.length; i++) {
        var j = (v + i) % l.length
        if (!stacked || (l[j][1] === l[v][1] && l[j][2] === l[v][2])) return j
    }
    return v
}
// las tarjetas que se sueltan, con la medida de la pila que las recibe (null: alguna no la tiene)
function fit(cards, w, h) {
    var out = []
    for (var i = 0; i < cards.length; i++) {
        var c = cards[i], s = size(c.kind, c.v)
        var v = s[0] === w && s[1] === h ? c.v : variantFor(c.kind, w, h)
        if (v < 0) return null
        out.push({ kind: c.kind, v: v, src: c.src || "" })
    }
    return out
}
function size(kind, v) { var l = variants[kind] || variants.clock; var x = l[v] || l[0]; return [x[1], x[2]] }
function name(kind, v) { var l = variants[kind] || variants.clock; return (l[v] || l[0])[0] }
