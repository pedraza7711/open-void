extends RefCounted

# ============================================================
#  LOS SIMBOLOS DE LAS TRAGAPERRAS («ORBITAL 5»), DIBUJADOS
#
#  Sin texturas: cada simbolo se pinta con primitivas sobre cualquier
#  CanvasItem (la pantalla de la maquina en su SubViewport y el panel).
#  Los nombres son los del servidor (server/tragaperras.js).
#
#  Tambien estan aqui los rodillos enteros (dibuja_rodillos): la ventana de
#  5 x 3, la cinta de cada rodillo desplazada, las lineas ganadoras y los
#  rotulos; la maquina (TragaperrasMaquina.gd) lleva la cuenta del giro.
# ============================================================

const SIMBOLOS := ["chatarra", "cristal", "asteroide", "planeta", "cometa", "nave", "estrella", "agujero", "nebulosa"]
const NOMBRES := {
	"chatarra": "Chatarra", "cristal": "Cristal", "asteroide": "Asteroide", "planeta": "Planeta", "cometa": "Cometa",
	"nave": "Nave", "estrella": "Estrella", "agujero": "Agujero de gusano", "nebulosa": "Nebulosa",
}
# Las 20 lineas (la fila de cada rodillo; 0 arriba): las mismas que server/tragaperras.js (lo comprueba
# tests/tragaperras_fotos.gd).
const LINEAS := [
	[1, 1, 1, 1, 1], [0, 0, 0, 0, 0], [2, 2, 2, 2, 2], [0, 1, 2, 1, 0], [2, 1, 0, 1, 2],
	[0, 0, 1, 2, 2], [2, 2, 1, 0, 0], [1, 0, 0, 0, 1], [1, 2, 2, 2, 1], [1, 0, 1, 2, 1],
	[1, 2, 1, 0, 1], [0, 1, 1, 1, 0], [2, 1, 1, 1, 2], [0, 1, 0, 1, 0], [2, 1, 2, 1, 2],
	[1, 1, 0, 1, 1], [1, 1, 2, 1, 1], [0, 2, 0, 2, 0], [2, 0, 2, 0, 2], [0, 2, 2, 2, 0],
]
const COLOR_LINEA := [Color(1.0, 0.85, 0.2), Color(0.3, 1.0, 0.5), Color(1.0, 0.35, 0.7), Color(0.35, 0.8, 1.0),
	Color(1.0, 0.55, 0.2), Color(0.75, 0.5, 1.0)]


static func _circulo(ci: CanvasItem, c: Vector2, r: float, col: Color) -> void:
	ci.draw_circle(c, r, col)


static func _elipse(c: Vector2, rx: float, ry: float, a0: float, a1: float, n: int = 24) -> PackedVector2Array:
	var p := PackedVector2Array()
	for i in n + 1:
		var a := lerpf(a0, a1, float(i) / n)
		p.append(c + Vector2(cos(a) * rx, sin(a) * ry))
	return p


static func _estrella(c: Vector2, r1: float, r2: float, puntas: int, giro: float = -PI * 0.5) -> PackedVector2Array:
	var p := PackedVector2Array()
	for i in puntas * 2:
		var a := giro + i * PI / puntas
		var r := r1 if i % 2 == 0 else r2
		p.append(c + Vector2(cos(a), sin(a)) * r)
	return p


static func _texto(ci: CanvasItem, t: String, c: Vector2, tam: int, col: Color) -> void:
	var f := ThemeDB.fallback_font
	var w := f.get_string_size(Idioma.t(t), HORIZONTAL_ALIGNMENT_LEFT, -1, tam).x
	ci.draw_string_outline(f, c + Vector2(-w * 0.5, tam * 0.35), t, HORIZONTAL_ALIGNMENT_LEFT, -1, tam, 4, Color(0, 0, 0, 0.9))
	ci.draw_string(f, c + Vector2(-w * 0.5, tam * 0.35), Idioma.t(t), HORIZONTAL_ALIGNMENT_LEFT, -1, tam, col)


## Un simbolo centrado en `c`, que cabe en un cuadrado de lado 2r. `brillo` (0..1) lo enciende (premio).
static func dibuja(ci: CanvasItem, s: String, c: Vector2, r: float, brillo: float = 0.0) -> void:
	if brillo > 0.0:
		ci.draw_circle(c, r * 0.98, Color(1.0, 0.9, 0.4, 0.25 * brillo))
	match s:
		"chatarra":
			# Un engranaje oxidado con un tornillo.
			var p := PackedVector2Array()
			for i in 40:
				var a := i * TAU / 40.0
				var rr := r * (0.72 if (i / 2) % 2 == 0 else 0.56)
				p.append(c + Vector2(cos(a), sin(a)) * rr)
			ci.draw_colored_polygon(p, Color(0.55, 0.42, 0.32))
			ci.draw_circle(c, r * 0.42, Color(0.66, 0.52, 0.4))
			ci.draw_circle(c, r * 0.2, Color(0.15, 0.12, 0.1))
			ci.draw_line(c + Vector2(-r * 0.12, 0), c + Vector2(r * 0.12, 0), Color(0.5, 0.45, 0.4), r * 0.06)
			ci.draw_circle(c + Vector2(r * 0.3, -r * 0.25), r * 0.07, Color(0.75, 0.35, 0.15, 0.8))
		"cristal":
			# Un cristal de mineral, con facetas.
			var top := c + Vector2(0, -r * 0.8)
			var bot := c + Vector2(0, r * 0.8)
			var izq := c + Vector2(-r * 0.5, -r * 0.1)
			var der := c + Vector2(r * 0.5, -r * 0.1)
			var mi := c + Vector2(-r * 0.12, -r * 0.05)
			ci.draw_colored_polygon(PackedVector2Array([top, der, bot, izq]), Color(0.2, 0.75, 0.95))
			ci.draw_colored_polygon(PackedVector2Array([top, mi, izq]), Color(0.65, 0.95, 1.0))
			ci.draw_colored_polygon(PackedVector2Array([top, der, mi]), Color(0.35, 0.85, 1.0))
			ci.draw_colored_polygon(PackedVector2Array([izq, mi, bot]), Color(0.12, 0.5, 0.8))
			ci.draw_polyline(PackedVector2Array([top, der, bot, izq, top]), Color(0.85, 1.0, 1.0), r * 0.04, true)
			ci.draw_colored_polygon(_estrella(c + Vector2(r * 0.35, -r * 0.55), r * 0.14, r * 0.04, 4, 0.0), Color(1, 1, 1))
		"asteroide":
			var p2 := PackedVector2Array()
			var ruido := [0.86, 0.7, 0.92, 0.78, 0.66, 0.88, 0.95, 0.72, 0.8, 0.9, 0.68, 0.84]
			for i in ruido.size():
				var a := i * TAU / ruido.size()
				p2.append(c + Vector2(cos(a) * 1.1, sin(a) * 0.9) * r * 0.7 * float(ruido[i]))
			ci.draw_colored_polygon(p2, Color(0.45, 0.36, 0.3))
			ci.draw_circle(c + Vector2(-r * 0.2, -r * 0.15), r * 0.16, Color(0.32, 0.25, 0.21))
			ci.draw_circle(c + Vector2(r * 0.28, r * 0.12), r * 0.11, Color(0.32, 0.25, 0.21))
			ci.draw_circle(c + Vector2(-r * 0.05, r * 0.3), r * 0.07, Color(0.32, 0.25, 0.21))
			ci.draw_arc(c + Vector2(-r * 0.2, -r * 0.15), r * 0.16, PI * 0.9, PI * 1.9, 10, Color(0.62, 0.52, 0.44), r * 0.03)
		"planeta":
			var col := Color(0.25, 0.75, 0.55)
			ci.draw_polyline(_elipse(c, r * 0.85, r * 0.26, PI, TAU), Color(0.95, 0.8, 0.5), r * 0.07, true)
			ci.draw_circle(c, r * 0.5, col)
			ci.draw_circle(c + Vector2(r * 0.12, r * 0.12), r * 0.38, col.darkened(0.25))
			ci.draw_circle(c + Vector2(-r * 0.12, -r * 0.14), r * 0.3, col.lightened(0.15))
			ci.draw_circle(c + Vector2(-r * 0.2, -r * 0.05), r * 0.1, Color(0.2, 0.5, 0.85))
			ci.draw_polyline(_elipse(c, r * 0.85, r * 0.26, 0.0, PI), Color(1.0, 0.88, 0.6), r * 0.07, true)
		"cometa":
			var cab := c + Vector2(r * 0.35, -r * 0.35)
			var dir := Vector2(-1.0, 1.0).normalized()
			var perp := Vector2(dir.y, -dir.x)
			var cola := PackedVector2Array([cab + perp * r * 0.24, cab + dir * r * 1.2 + perp * r * 0.05,
				cab + dir * r * 1.2 - perp * r * 0.05, cab - perp * r * 0.24])
			ci.draw_polygon(cola, PackedColorArray([Color(0.6, 0.85, 1.0, 0.9), Color(0.4, 0.6, 1.0, 0.0),
				Color(0.4, 0.6, 1.0, 0.0), Color(0.6, 0.85, 1.0, 0.9)]))
			ci.draw_circle(cab, r * 0.26, Color(0.75, 0.92, 1.0))
			ci.draw_circle(cab, r * 0.17, Color(1, 1, 1))
		"nave":
			# Una nave de carga ligera vista desde arriba, con el morro arriba.
			var casco := PackedVector2Array([c + Vector2(0, -r * 0.82), c + Vector2(r * 0.2, -r * 0.3), c + Vector2(r * 0.72, r * 0.35),
				c + Vector2(r * 0.66, r * 0.55), c + Vector2(r * 0.2, r * 0.42), c + Vector2(r * 0.14, r * 0.62),
				c + Vector2(-r * 0.14, r * 0.62), c + Vector2(-r * 0.2, r * 0.42), c + Vector2(-r * 0.66, r * 0.55),
				c + Vector2(-r * 0.72, r * 0.35), c + Vector2(-r * 0.2, -r * 0.3)])
			ci.draw_colored_polygon(casco, Color(0.85, 0.86, 0.9))
			ci.draw_colored_polygon(PackedVector2Array([c + Vector2(r * 0.2, -r * 0.3), c + Vector2(r * 0.72, r * 0.35),
				c + Vector2(r * 0.66, r * 0.55), c + Vector2(r * 0.2, r * 0.42)]), Color(1.0, 0.5, 0.15))
			ci.draw_colored_polygon(PackedVector2Array([c + Vector2(-r * 0.2, -r * 0.3), c + Vector2(-r * 0.72, r * 0.35),
				c + Vector2(-r * 0.66, r * 0.55), c + Vector2(-r * 0.2, r * 0.42)]), Color(1.0, 0.5, 0.15))
			ci.draw_colored_polygon(_elipse(c + Vector2(0, -r * 0.28), r * 0.1, r * 0.2, 0.0, TAU, 16), Color(0.2, 0.6, 0.95))
			ci.draw_circle(c + Vector2(-r * 0.08, r * 0.7), r * 0.08, Color(0.5, 0.85, 1.0))
			ci.draw_circle(c + Vector2(r * 0.08, r * 0.7), r * 0.08, Color(0.5, 0.85, 1.0))
		"estrella":
			ci.draw_circle(c, r * 0.62, Color(1.0, 0.8, 0.2, 0.18))
			ci.draw_colored_polygon(_estrella(c, r * 0.8, r * 0.36, 5), Color(1.0, 0.78, 0.15))
			ci.draw_colored_polygon(_estrella(c, r * 0.5, r * 0.22, 5), Color(1.0, 0.95, 0.55))
		"agujero":
			# El comodin: un agujero de gusano con su disco.
			for i in 6:
				var k := 6 - i
				ci.draw_arc(c, r * (0.25 + k * 0.1), 0.0, TAU, 32, Color(0.6 + k * 0.05, 0.2, 1.0, 0.25 + i * 0.1), r * 0.07, true)
			ci.draw_circle(c, r * 0.3, Color(0.02, 0.0, 0.05))
			ci.draw_arc(c, r * 0.3, 0.0, TAU, 32, Color(1.0, 0.7, 1.0), r * 0.04, true)
			_texto(ci, "COMODÍN", c + Vector2(0, r * 0.78), int(r * 0.26), Color(1.0, 0.75, 1.0))
		"nebulosa":
			# El scatter: una nube de gas con estrellas.
			ci.draw_circle(c + Vector2(-r * 0.25, -r * 0.1), r * 0.45, Color(0.9, 0.3, 0.7, 0.55))
			ci.draw_circle(c + Vector2(r * 0.25, -r * 0.2), r * 0.38, Color(0.4, 0.4, 1.0, 0.55))
			ci.draw_circle(c + Vector2(r * 0.05, r * 0.22), r * 0.4, Color(1.0, 0.5, 0.4, 0.5))
			ci.draw_circle(c, r * 0.22, Color(1.0, 0.85, 0.95, 0.6))
			for e: Vector2 in [Vector2(-0.4, -0.45), Vector2(0.45, 0.3), Vector2(0.1, -0.5), Vector2(-0.3, 0.4)]:
				ci.draw_colored_polygon(_estrella(c + e * r, r * 0.1, r * 0.03, 4, 0.0), Color(1, 1, 1))
			_texto(ci, "GRATIS", c + Vector2(0, r * 0.78), int(r * 0.26), Color(1.0, 0.8, 0.95))
		_:
			ci.draw_circle(c, r * 0.3, Color(0.4, 0.4, 0.4))


## Los rodillos: `m` es la maquina (TragaperrasMaquina.gd: cintas, posiciones, ganadoras, rotulos).
## `caja` es el rectangulo de la ventana 5 x 3 en el CanvasItem.
static func dibuja_rodillos(ci: CanvasItem, m, caja: Rect2, t: float) -> void:
	var ancho := caja.size.x / 5.0
	var alto := caja.size.y / 3.0
	var r := minf(ancho, alto) * 0.46
	ci.draw_rect(caja.grow(6.0), Color(0.75, 0.6, 0.25))
	for i in 5:
		var col := Rect2(caja.position + Vector2(i * ancho, 0.0), Vector2(ancho, caja.size.y))
		ci.draw_rect(col.grow_individual(-2.0, 0.0, -2.0, 0.0), Color(0.03, 0.04, 0.1))
		ci.draw_rect(Rect2(col.position, Vector2(col.size.x, col.size.y * 0.12)), Color(0, 0, 0, 0.25))
	var brillo: Dictionary = m.celdas_premio(t)
	for i in 5:
		var cinta: Array = m.cintas[i]
		var pos: float = m.pos[i]
		var k0 := int(floor(pos)) - 1
		for k in range(k0, k0 + 5):
			var y := (pos - k) * alto + 2.0 * alto
			if y < -alto or y > caja.size.y:
				continue
			var s := str(cinta[posmod(k, cinta.size())])
			var fila := int(round(y / alto))
			var b := float(brillo.get(Vector2i(i, fila), 0.0)) if absf(y - fila * alto) < 0.01 else 0.0
			dibuja(ci, s, caja.position + Vector2((i + 0.5) * ancho, y + alto * 0.5), r, b)
	# Lo que asoma por arriba y por abajo, tapado; las sombras del cristal curvo.
	var oro := Color(0.75, 0.6, 0.25)
	ci.draw_rect(Rect2(caja.position - Vector2(6, alto + 6), Vector2(caja.size.x + 12, alto + 6)), oro)
	ci.draw_rect(Rect2(caja.position + Vector2(-6, caja.size.y), Vector2(caja.size.x + 12, alto + 6)), oro)
	ci.draw_rect(caja.grow(3.0), Color(1.0, 0.85, 0.45), false, 2.0)
	for i in 5:
		var x := caja.position.x + i * ancho
		ci.draw_rect(Rect2(Vector2(x, caja.position.y), Vector2(ancho, alto * 0.35)), Color(0, 0, 0, 0.35))
		ci.draw_rect(Rect2(Vector2(x, caja.end.y - alto * 0.35), Vector2(ancho, alto * 0.35)), Color(0, 0, 0, 0.35))
		if i > 0:
			ci.draw_line(Vector2(x, caja.position.y), Vector2(x, caja.end.y), Color(0.75, 0.6, 0.25), 3.0)
	# Las lineas ganadoras, de una en una.
	var linea: Dictionary = m.linea_que_se_ve(t)
	if not linea.is_empty():
		var pts := PackedVector2Array()
		for i in 5:
			var f := int((linea["filas"] as Array)[i])
			pts.append(caja.position + Vector2((i + 0.5) * ancho, (f + 0.5) * alto))
		var c: Color = COLOR_LINEA[int(linea["linea"]) % COLOR_LINEA.size()]
		ci.draw_polyline(pts, Color(0, 0, 0, 0.6), 9.0, true)
		ci.draw_polyline(pts, c, 5.0, true)
		for i in int(linea["n"]):
			var f2 := int((linea["filas"] as Array)[i])
			ci.draw_rect(Rect2(caja.position + Vector2(i * ancho + 4, f2 * alto + 4), Vector2(ancho - 8, alto - 8)), c, false, 4.0)
