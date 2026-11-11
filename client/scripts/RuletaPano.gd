extends RefCounted
class_name RuletaPano

# ============================================================
#  EL PAÑO DE LA RULETA (europea): geometria, dibujo y clics
#
#  Lo comparten el paño de la mesa en 3D (RuletaMesa.gd lo pinta en una
#  textura) y el panel donde se apuesta (RuletaPanel.gd). Las reglas y los
#  pagos los decide el servidor (server/ruleta.js); aqui solo se sabe que
#  apuesta es cada sitio del paño, para mandarla.
#
#  En unidades de casilla (u): el cero a la izquierda (0..1 de ancho, las
#  tres filas), los numeros en doce calles de tres (x 1..13: la calle i es
#  1+3i, 2+3i, 3+3i, de abajo arriba), las columnas «2 a 1» a la derecha
#  (x 13..14), debajo las docenas (y 3..3,8) y las suertes (y 3,8..4,6).
# ============================================================

const ANCHO_U := 14.0
const ALTO_U := 4.6
const BORDE := 0.24                  # lo cerca del borde de una casilla que cuenta como borde
const ROJOS := [1, 3, 5, 7, 9, 12, 14, 16, 18, 19, 21, 23, 25, 27, 30, 32, 34, 36]
const CILINDRO := [0, 32, 15, 19, 4, 21, 2, 25, 17, 34, 6, 27, 13, 36, 11, 30, 8, 23, 10, 5, 24, 16, 33, 1, 20, 14,
	31, 9, 22, 18, 29, 7, 28, 12, 35, 3, 26]
const SUERTES := ["falta", "par", "rojo", "negro", "impar", "pasa"]
const NOMBRE_SUERTE := {"falta": "1-18", "par": "PAR", "rojo": "ROJO", "negro": "NEGRO", "impar": "IMPAR", "pasa": "19-36"}
const PAGO := {"pleno": 35, "caballo": 17, "transversal": 11, "cuadro": 8, "cuatro": 8, "seisena": 5, "docena": 2,
	"columna": 2, "rojo": 1, "negro": 1, "par": 1, "impar": 1, "falta": 1, "pasa": 1}
const NOMBRE_TIPO := {"pleno": "Pleno", "caballo": "Caballo", "transversal": "Transversal", "cuadro": "Cuadro",
	"cuatro": "Los cuatro primeros", "seisena": "Seisena", "docena": "Docena", "columna": "Columna", "rojo": "Rojo",
	"negro": "Negro", "par": "Par", "impar": "Impar", "falta": "Falta (1-18)", "pasa": "Pasa (19-36)"}

const C_PANO := Color(0.05, 0.36, 0.16)
const C_LINEA := Color(0.92, 0.9, 0.8)
const C_ROJO := Color(0.78, 0.08, 0.08)
const C_NEGRO := Color(0.06, 0.06, 0.07)
const C_VERDE := Color(0.05, 0.5, 0.22)


static func color_de(n: int) -> Color:
	if n == 0:
		return C_VERDE
	return C_ROJO if ROJOS.has(n) else C_NEGRO


static func es_rojo(n: int) -> bool:
	return ROJOS.has(n)


## La casilla de un numero (u): Rect2.
static func casilla(n: int) -> Rect2:
	if n == 0:
		return Rect2(0.0, 0.0, 1.0, 3.0)
	var i := (n - 1) / 3
	var c := (n - 1) % 3
	return Rect2(1.0 + i, 2.0 - c, 1.0, 1.0)


## La apuesta que hay en el punto `p` (u) del paño: {tipo, numeros} o {}.
static func apuesta_en(p: Vector2) -> Dictionary:
	if p.x < 0.0 or p.y < 0.0 or p.x >= ANCHO_U or p.y >= ALTO_U:
		return {}
	if p.y >= 3.8:
		if p.x < 1.0 or p.x >= 13.0:
			return {}
		return {"tipo": SUERTES[int((p.x - 1.0) / 2.0)], "numeros": []}
	if p.y >= 3.0:
		if p.x < 1.0 or p.x >= 13.0:
			return {}
		return {"tipo": "docena", "numeros": [int((p.x - 1.0) / 4.0) + 1]}
	if p.x >= 13.0:
		return {"tipo": "columna", "numeros": [3 - int(p.y)]}
	if p.x < 1.0:
		return {"tipo": "pleno", "numeros": [0]}
	var fx := p.x - 1.0
	var i := int(fx)
	var r := int(p.y)
	var c := 2 - r
	var dx := fx - i
	var dy := p.y - r
	var n := 1 + 3 * i + c
	var izq := dx < BORDE
	var der := dx > 1.0 - BORDE and i < 11
	var arriba := dy < BORDE and r > 0
	var abajo := dy > 1.0 - BORDE
	# Por el borde de abajo del paño de numeros: la calle (o dos calles).
	if abajo and r == 2:
		if izq:
			return {"tipo": "cuatro", "numeros": [0, 1, 2, 3]} if i == 0 else {"tipo": "seisena", "numeros": _seis(i - 1)}
		if der:
			return {"tipo": "seisena", "numeros": _seis(i)}
		return {"tipo": "transversal", "numeros": [1 + 3 * i, 2 + 3 * i, 3 + 3 * i]}
	var hor := 0          # -1: con el de abajo (c-1), +1: con el de arriba (c+1)
	if abajo and r < 2:
		hor = -1
	elif arriba:
		hor = 1
	var ver := 0          # -1: con la calle anterior, +1: con la siguiente
	if izq:
		ver = -1
	elif der:
		ver = 1
	if hor != 0 and ver != 0:
		var c2 := c + hor
		if ver < 0 and i == 0:
			var trio := [0, mini(c, c2) + 1, maxi(c, c2) + 1]
			return {"tipo": "transversal", "numeros": trio}
		var i2 := i + ver
		var a := 1 + 3 * mini(i, i2) + mini(c, c2)
		return {"tipo": "cuadro", "numeros": [a, a + 1, a + 3, a + 4]}
	if ver != 0:
		if ver < 0 and i == 0:
			return {"tipo": "caballo", "numeros": [0, n]}
		var m := n + 3 * ver
		return {"tipo": "caballo", "numeros": [mini(n, m), maxi(n, m)]}
	if hor != 0:
		var m2 := n + hor
		return {"tipo": "caballo", "numeros": [mini(n, m2), maxi(n, m2)]}
	return {"tipo": "pleno", "numeros": [n]}


static func _seis(i: int) -> Array:
	var a := 1 + 3 * i
	return [a, a + 1, a + 2, a + 3, a + 4, a + 5]


## Donde va la ficha de una apuesta (u).
static func sitio(tipo: String, numeros: Array) -> Vector2:
	match tipo:
		"docena":
			return Vector2(1.0 + (int(numeros[0]) - 1) * 4.0 + 2.0, 3.4)
		"columna":
			return Vector2(13.5, 2.5 - (int(numeros[0]) - 1))
		"falta", "par", "rojo", "negro", "impar", "pasa":
			return Vector2(1.0 + SUERTES.find(tipo) * 2.0 + 1.0, 4.2)
		"transversal":
			if int(numeros[0]) == 0:
				return Vector2(1.0, 2.0 if int(numeros[1]) == 1 else 1.0)
			return Vector2(1.5 + (int(numeros[0]) - 1) / 3, 3.0)
		"seisena":
			return Vector2(2.0 + (int(numeros[0]) - 1) / 3, 3.0)
		"cuatro":
			return Vector2(1.0, 3.0)
	var suma := Vector2.ZERO
	var k := 0
	var con_cero := false
	for n in numeros:
		if int(n) == 0:
			con_cero = true
			continue
		suma += casilla(int(n)).get_center()
		k += 1
	var p := suma / maxf(k, 1)
	if con_cero:
		p.x = 1.0
	return p


## Lo que se lee de una apuesta: "Caballo 17-20 · paga 17 a 1".
static func describe(tipo: String, numeros: Array) -> String:
	var t: String = NOMBRE_TIPO.get(tipo, tipo)
	match tipo:
		"docena":
			t += " %s" % ["1-12", "13-24", "25-36"][int(numeros[0]) - 1]
		"columna":
			t += " %d" % int(numeros[0])
		"pleno", "caballo", "transversal", "cuadro", "seisena":
			t += " " + "-".join(numeros.map(func(n): return str(int(n))))
	return Idioma.t("%s  ·  paga %d a 1") % [t, int(PAGO.get(tipo, 0))]


## Dibuja el paño en `ci` dentro de `marco` (pixeles). `fichas`: [{tipo, numeros, cantidad, mia}];
## `resalta`: numero ganador (-1 ninguno); `foco`: la apuesta bajo el raton ({} ninguna).
static func dibuja(ci: CanvasItem, marco: Rect2, fichas: Array = [], resalta: int = -1, foco: Dictionary = {}) -> void:
	var u := minf(marco.size.x / ANCHO_U, marco.size.y / ALTO_U)
	var o := marco.position + (marco.size - Vector2(ANCHO_U, ALTO_U) * u) * 0.5
	var px := func(r: Rect2) -> Rect2:
		return Rect2(o + r.position * u, r.size * u)
	var fuente := ThemeDB.fallback_font
	ci.draw_rect(Rect2(o, Vector2(ANCHO_U, ALTO_U) * u), C_PANO)
	var grueso := maxf(1.0, u * 0.03)
	# Los numeros.
	for n in 37:
		var r: Rect2 = px.call(casilla(n))
		var dentro := r.grow(-u * 0.08)
		if n == 0:
			ci.draw_rect(dentro, C_VERDE)
		else:
			ci.draw_rect(dentro, color_de(n))
		if n == resalta:
			ci.draw_rect(r.grow(-u * 0.03), Color(1.0, 0.85, 0.2), false, maxf(2.0, u * 0.08))
		ci.draw_rect(r, C_LINEA, false, grueso)
		var txt := str(n)
		var tam := int(u * 0.42)
		var ancho := fuente.get_string_size(Idioma.t(txt), HORIZONTAL_ALIGNMENT_LEFT, -1, tam).x
		ci.draw_string(fuente, r.get_center() + Vector2(-ancho * 0.5, tam * 0.35), Idioma.t(txt), HORIZONTAL_ALIGNMENT_LEFT, -1, tam, Color(1, 1, 1))
	# Columnas, docenas, suertes.
	for k in 3:
		var r2: Rect2 = px.call(Rect2(13.0, 2.0 - k, 1.0, 1.0))
		ci.draw_rect(r2, C_LINEA, false, grueso)
		_texto(ci, fuente, r2, "2 a 1", int(u * 0.3))
		var rd: Rect2 = px.call(Rect2(1.0 + k * 4.0, 3.0, 4.0, 0.8))
		ci.draw_rect(rd, C_LINEA, false, grueso)
		_texto(ci, fuente, rd, ["1ª 12", "2ª 12", "3ª 12"][k], int(u * 0.34))
	for k in 6:
		var rs: Rect2 = px.call(Rect2(1.0 + k * 2.0, 3.8, 2.0, 0.8))
		ci.draw_rect(rs, C_LINEA, false, grueso)
		var s: String = SUERTES[k]
		if s == "rojo" or s == "negro":
			var rombo := rs.get_center()
			var h := Vector2(u * 0.5, 0.0)
			var v := Vector2(0.0, u * 0.28)
			ci.draw_colored_polygon(PackedVector2Array([rombo - h, rombo - v, rombo + h, rombo + v]), C_ROJO if s == "rojo" else C_NEGRO)
		else:
			_texto(ci, fuente, rs, NOMBRE_SUERTE[s], int(u * 0.3))
	# Lo que esta bajo el raton.
	if not foco.is_empty():
		var nums: Array = foco.get("numeros", [])
		if str(foco["tipo"]) in ["pleno", "caballo", "transversal", "cuadro", "cuatro", "seisena"]:
			for n in nums:
				ci.draw_rect((px.call(casilla(int(n))) as Rect2).grow(-u * 0.05), Color(1, 1, 0.6, 0.35))
		var sp: Vector2 = sitio(str(foco["tipo"]), nums)
		ci.draw_circle(o + sp * u, u * 0.16, Color(1, 1, 0.7, 0.6))
	# Las fichas.
	for f in fichas:
		var sp2: Vector2 = sitio(str(f.get("tipo", "")), f.get("numeros", []))
		var c := o + sp2 * u
		var col := Color(1.0, 0.78, 0.15) if bool(f.get("mia", false)) else Color(0.35, 0.6, 1.0)
		ci.draw_circle(c, u * 0.22, Color(0, 0, 0, 0.5))
		ci.draw_circle(c, u * 0.19, col)
		ci.draw_arc(c, u * 0.14, 0.0, TAU, 24, Color(1, 1, 1, 0.9), maxf(1.0, u * 0.03))
		var t := _corta(int(f.get("cantidad", 0)))
		var tam2 := int(u * 0.2)
		var an := fuente.get_string_size(Idioma.t(t), HORIZONTAL_ALIGNMENT_LEFT, -1, tam2).x
		ci.draw_string(fuente, c + Vector2(-an * 0.5, tam2 * 0.35), Idioma.t(t), HORIZONTAL_ALIGNMENT_LEFT, -1, tam2, Color(0, 0, 0))


## Pixeles -> unidades del paño dibujado en `marco`.
static func a_unidades(marco: Rect2, p: Vector2) -> Vector2:
	var u := minf(marco.size.x / ANCHO_U, marco.size.y / ALTO_U)
	var o := marco.position + (marco.size - Vector2(ANCHO_U, ALTO_U) * u) * 0.5
	return (p - o) / u


static func _texto(ci: CanvasItem, fuente: Font, r: Rect2, t: String, tam: int) -> void:
	var an := fuente.get_string_size(Idioma.t(t), HORIZONTAL_ALIGNMENT_LEFT, -1, tam).x
	ci.draw_string(fuente, r.get_center() + Vector2(-an * 0.5, tam * 0.35), Idioma.t(t), HORIZONTAL_ALIGNMENT_LEFT, -1, tam, C_LINEA)


static func _corta(n: int) -> String:
	if n >= 1000:
		return (Idioma.t("%.1fk") % (n / 1000.0)).replace(".0k", "k")
	return str(n)


## La cara del cilindro (la rueda de numeros), para una textura: el sector k es CILINDRO[k], centrado en
## el angulo k * TAU / 37 (en sentido de x hacia y de la imagen).
static func dibuja_cilindro(ci: CanvasItem, centro: Vector2, radio: float) -> void:
	var seg := TAU / 37.0
	var fuente := ThemeDB.fallback_font
	ci.draw_circle(centro, radio, Color(0.35, 0.2, 0.08))
	for k in 37:
		var a0 := k * seg - seg * 0.5
		var pts := PackedVector2Array([centro + Vector2.from_angle(a0) * radio * 0.6, centro + Vector2.from_angle(a0) * radio * 0.97,
			centro + Vector2.from_angle(a0 + seg * 0.5) * radio * 0.97, centro + Vector2.from_angle(a0 + seg) * radio * 0.97,
			centro + Vector2.from_angle(a0 + seg) * radio * 0.6])
		ci.draw_colored_polygon(pts, color_de(CILINDRO[k]))
		ci.draw_line(centro + Vector2.from_angle(a0) * radio * 0.6, centro + Vector2.from_angle(a0) * radio * 0.97, Color(0.85, 0.75, 0.4), 2.0)
		# El numero, de pie hacia fuera.
		var t := str(CILINDRO[k])
		var tam := int(radio * 0.075)
		var an := fuente.get_string_size(Idioma.t(t), HORIZONTAL_ALIGNMENT_LEFT, -1, tam).x
		ci.draw_set_transform(centro + Vector2.from_angle(k * seg) * radio * 0.89, k * seg + PI * 0.5, Vector2.ONE)
		ci.draw_string(fuente, Vector2(-an * 0.5, tam * 0.35), Idioma.t(t), HORIZONTAL_ALIGNMENT_LEFT, -1, tam, Color(1, 1, 1))
		ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	ci.draw_arc(centro, radio * 0.6, 0.0, TAU, 96, Color(0.85, 0.75, 0.4), 3.0)
	ci.draw_arc(centro, radio * 0.97, 0.0, TAU, 96, Color(0.85, 0.75, 0.4), 3.0)
	ci.draw_circle(centro, radio * 0.58, Color(0.45, 0.27, 0.1))
	for k in 4:
		ci.draw_line(centro, centro + Vector2.from_angle(k * PI * 0.5) * radio * 0.5, Color(0.8, 0.7, 0.35), 4.0)
	ci.draw_circle(centro, radio * 0.12, Color(0.85, 0.75, 0.4))
