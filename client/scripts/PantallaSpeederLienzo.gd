extends Control
# ============================================================
#  LIENZO DE LA PANTALLA DEL SPEEDER (PantallaSpeeder.gd)
#
#  Dos circulos con el morro arriba: el RADAR a la izquierda (contactos
#  en metros a la derecha / hacia delante del speeder, ya calculados) y el
#  MAPA de relieve a la derecha (MapaMovil: textura y capas en metros del
#  plano este/norte, que aqui se giran con el rumbo). Mismos colores que
#  las MFD de la Freelancer, para que se lea igual.
# ============================================================

const FONDO := Color(0.012, 0.025, 0.04)
const REJILLA := Color(0.09, 0.18, 0.24)
const CIAN := Color(0.45, 0.92, 1.0)
const CIAN_FLOJO := Color(0.24, 0.50, 0.60)
const BLANCO := Color(0.93, 0.97, 1.0)
const GRIS := Color(0.55, 0.64, 0.72)
const AMBAR := Color(1.0, 0.72, 0.2)
const ROJO := Color(1.0, 0.34, 0.26)
const VERDE := Color(0.42, 0.95, 0.52)
const NARANJA := Color(1.0, 0.55, 0.2)

var datos: Dictionary = {}

var _fuente: Font
var _negrita: Font


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	# La misma letra que las pantallas de la cabina (UIStyle).
	_fuente = UIStyle.FUENTE_PANTALLA
	_negrita = UIStyle.FUENTE_PANTALLA_NEGRITA


func _t(pos: Vector2, s: String, tam: int, col: Color = BLANCO, negrita := false) -> void:
	draw_string(_negrita if negrita else _fuente, pos, tr(s), HORIZONTAL_ALIGNMENT_LEFT, -1, tam, col)


func _ancho(s: String, tam: int, negrita := false) -> float:
	return (_negrita if negrita else _fuente).get_string_size(tr(s), HORIZONTAL_ALIGNMENT_LEFT, -1, tam).x


func _t_der(x: float, y: float, s: String, tam: int, col: Color = BLANCO, negrita := false) -> void:
	_t(Vector2(x - _ancho(s, tam, negrita), y), s, tam, col, negrita)


func _t_centro(x: float, y: float, s: String, tam: int, col: Color = BLANCO, negrita := false) -> void:
	_t(Vector2(x - _ancho(s, tam, negrita) * 0.5, y), s, tam, col, negrita)


static func _km(m: float) -> String:
	if m >= 10000.0:
		return Idioma.t("%d km") % int(round(m / 1000.0))
	if m >= 1000.0:
		return Idioma.t("%.1f km") % (m / 1000.0)
	return Idioma.t("%d m") % int(round(m))


func _rombo(p: Vector2, s: float, col: Color, lleno := true) -> void:
	var pts := PackedVector2Array([p + Vector2(0, -s), p + Vector2(s, 0), p + Vector2(0, s), p + Vector2(-s, 0)])
	if lleno:
		draw_colored_polygon(pts, col)
	else:
		pts.append(pts[0])
		draw_polyline(pts, col, 1.5, true)


func _flecha(p: Vector2, s: float, col: Color) -> void:
	draw_colored_polygon(PackedVector2Array([p + Vector2(0, -s * 1.6), p + Vector2(s * 0.85, s),
		p + Vector2(0, s * 0.35), p + Vector2(-s * 0.85, s)]), col)


# Un circulo (zona de una base, una ciudad) recortado al de la pantalla.
func _zona(c: Vector2, r: float, p: Vector2, rr: float, relleno: Color, borde: Color) -> void:
	if p.distance_to(c) > r + rr:
		return
	var circ := PackedVector2Array()
	var marco := PackedVector2Array()
	for k in 64:
		circ.append(p + Vector2.from_angle(TAU * float(k) / 64.0) * rr)
		marco.append(c + Vector2.from_angle(TAU * float(k) / 64.0) * r)
	if relleno.a > 0.0:
		for trozo in Geometry2D.intersect_polygons(circ, marco):
			draw_colored_polygon(trozo, relleno)
	for k in 64:
		var a0: Vector2 = circ[k]
		var a1: Vector2 = circ[(k + 1) % 64]
		if a0.distance_to(c) <= r and a1.distance_to(c) <= r:
			draw_line(a0, a1, borde, 1.5, true)


func _draw() -> void:
	var r := size
	draw_rect(Rect2(Vector2.ZERO, r), FONDO)
	if datos.is_empty():
		_t_centro(r.x * 0.5, r.y * 0.5, "ARRANCANDO…", 22, CIAN_FLOJO)
		return
	# --- Cabecera: nombre, rumbo y velocidad ---
	_t(Vector2(14, 28), "S-03", 20, CIAN, true)
	_t(Vector2(66, 28), "NAV", 16, CIAN_FLOJO)
	# Ventisca: el radar ve menos (PantallaSpeeder ya ha quitado lo de lejos).
	var merma := float(datos.get("ventisca", 1.0))
	if merma < 0.95:
		_t(Vector2(112, 28), tr("VENTISCA %d%%") % roundi(merma * 100.0), 14, AMBAR, true)
	_t_centro(r.x * 0.5, 30, tr("%03d°") % (roundi(float(datos.get("rumbo", 0.0))) % 360), 26, BLANCO, true)
	_t_der(r.x - 14, 28, tr("%d km/h") % int(float(datos.get("kmh", 0.0))), 20, BLANCO, true)
	draw_line(Vector2(10, 40), Vector2(r.x - 10, 40), REJILLA, 1.0)

	var radio := 124.0
	var c_radar := Vector2(r.x * 0.25, 192)
	var c_mapa := Vector2(r.x * 0.75, 192)
	_radar(c_radar, radio)
	_mapa(c_mapa, radio)

	# --- Pie: la nave y el destino, o la parrilla ---
	draw_line(Vector2(10, r.y - 46), Vector2(r.x - 10, r.y - 46), REJILLA, 1.0)
	var nv: Dictionary = datos.get("nave", {})
	if not nv.is_empty():
		var rb := float(nv["rumbo"])
		var pf := Vector2(26, r.y - 22)
		var dir := Vector2(sin(deg_to_rad(rb)), -cos(deg_to_rad(rb)))
		draw_set_transform(pf, dir.angle() + PI * 0.5)
		_flecha(Vector2.ZERO, 9.0, VERDE)
		draw_set_transform(Vector2.ZERO)
		_t(Vector2(44, r.y - 15), tr("NAVE  ") + _km(float(nv["dist"])), 22, VERDE, true)
	var dest: Dictionary = datos.get("destino", {})
	var carga := int(datos.get("carga", 0))
	if not dest.is_empty():
		_t_der(r.x - 14, r.y - 15, "%s  %s" % [str(dest["nombre"]).substr(0, 14), _km(float(dest["dist"]))], 20, AMBAR, true)
	elif carga > 0:
		_t_der(r.x - 14, r.y - 15, tr("PARRILLA %d/40") % carga, 20, AMBAR, true)
	else:
		_t_der(r.x - 14, r.y - 15, "[Z] ESCALA  [V] HUD", 16, CIAN_FLOJO)


# ------------------------------------------------------------
#  RADAR
# ------------------------------------------------------------

func _radar(c: Vector2, radio: float) -> void:
	var rango := float(datos.get("rango", 1500.0))
	draw_circle(c, radio, Color(0.0, 0.06, 0.07))
	for f in [0.333, 0.667, 1.0]:
		draw_arc(c, radio * f, 0.0, TAU, 64, REJILLA if f < 1.0 else CIAN_FLOJO, 1.5, true)
	draw_line(c - Vector2(radio, 0), c + Vector2(radio, 0), REJILLA, 1.0)
	draw_line(c - Vector2(0, radio), c + Vector2(0, radio), REJILLA, 1.0)
	# Barrido.
	var ang := fmod(Time.get_ticks_msec() / 1000.0 * 1.8, TAU)
	for i in 12:
		var a := ang - float(i) * 0.045
		draw_line(c, c + Vector2(sin(a), -cos(a)) * radio, Color(CIAN, 0.22 * (1.0 - float(i) / 12.0)), 2.0, true)

	var late := 0.5 + 0.5 * sin(Time.get_ticks_msec() / 1000.0 * 6.0)
	var dentro := 0
	for k in datos.get("contactos", []):
		var tipo := str(k["tipo"])
		var p: Vector2 = Vector2(k["p"].x, -k["p"].y) / rango
		var fuera := p.length() > 1.0
		var pos := c + (p.normalized() if fuera else p) * radio
		match tipo:
			"base":
				_zona(c, radio, c + p * radio, float(k["radio"]) / rango * radio, Color(ROJO, 0.14), Color(ROJO, 0.8))
				if fuera:
					draw_line(pos - p.normalized() * 10.0, pos, ROJO, 3.0)
				else:
					draw_rect(Rect2(pos - Vector2(5, 5), Vector2(10, 10)), ROJO)
			"ciudad":
				_zona(c, radio, c + p * radio, float(k["radio"]) / rango * radio, Color(AMBAR, 0.08), Color(AMBAR, 0.6))
				if fuera:
					draw_line(pos - p.normalized() * 10.0, pos, AMBAR, 3.0)
				else:
					_rombo(pos, 6.0, AMBAR)
			"nave":
				if fuera:
					draw_line(pos - p.normalized() * 14.0, pos, VERDE, 4.0)
					draw_circle(pos - p.normalized() * 20.0, 4.0, VERDE)
				else:
					_rombo(pos, 8.0, VERDE, false)
					_t_centro(pos.x, pos.y - 12, "NAVE", 14, VERDE, true)
			"destino":
				if fuera:
					draw_line(pos - p.normalized() * 10.0, pos, AMBAR, 2.0)
				else:
					_rombo(pos, 6.0, AMBAR, false)
			_:
				if fuera:
					continue
				dentro += 1
				match tipo:
					"otra":
						draw_colored_polygon(PackedVector2Array([pos + Vector2(0, -7), pos + Vector2(6, 5), pos + Vector2(-6, 5)]), CIAN)
					"piloto":
						draw_circle(pos, 4.0, CIAN)
						draw_arc(pos, 7.0, 0.0, TAU, 16, Color(CIAN, 0.5), 1.5, true)
					"cristal":
						_rombo(pos, 4.0, k.get("col", Color.WHITE))
					"yacimiento":
						draw_circle(pos, 4.0, AMBAR)
						draw_arc(pos, 6.0 + late * 7.0, 0.0, TAU, 24, Color(AMBAR, 1.0 - late * 0.7), 2.0, true)
					"restos":
						draw_rect(Rect2(pos - Vector2(4, 4), Vector2(8, 8)), NARANJA, false, 2.0)
						draw_line(pos - Vector2(4, 4), pos + Vector2(4, 4), NARANJA, 1.5)
					"caravana":
						draw_rect(Rect2(pos - Vector2(4, 3), Vector2(8, 6)), AMBAR)
						draw_rect(Rect2(pos - Vector2(6, 5), Vector2(12, 10)), Color(AMBAR, 0.5), false, 1.5)
					"cavador":
						# una ola (la arena que se mueve); si guarda cristales, aro ámbar
						var col_c := ROJO if bool(k.get("ataca", false)) else Color(ROJO, 0.55)
						var s_c := 5.0 + (late * 3.0 if bool(k.get("ataca", false)) else 0.0)
						draw_polyline(PackedVector2Array([pos + Vector2(-s_c, 1), pos + Vector2(-s_c * 0.5, -2),
							pos + Vector2(0, 1), pos + Vector2(s_c * 0.5, -2), pos + Vector2(s_c, 1)]), col_c, 2.0, true)
						if bool(k.get("guarda", false)):
							draw_arc(pos, 8.0, 0.0, TAU, 16, Color(AMBAR, 0.6), 1.2, true)
						# el que viene: de cerca se pierde bajo la flecha del speeder, así que se
						# marca también en el borde, en su rumbo
						if bool(k.get("ataca", false)) and p.length() > 1e-4:
							var dc := p.normalized()
							draw_line(c + dc * radio * 0.84, c + dc * radio, Color(ROJO, 0.6 + 0.4 * late), 5.0, true)
					"senal":
						var col_s: Color = k.get("col", Color(0.8, 0.6, 1.0))
						draw_arc(pos, 6.0, 0.0, TAU, 14, col_s, 2.0)
						_t(pos + Vector2(8, 5), "?", 14, col_s)
					_:
						draw_circle(pos, 3.0, GRIS)
	# El speeder, en el centro, mirando arriba.
	_flecha(c, 7.0, BLANCO)
	_t(Vector2(c.x - radio, c.y - radio - 6), "RADAR", 16, CIAN_FLOJO, true)
	_t_der(c.x + radio, c.y - radio - 6, _km(rango), 16, CIAN)
	_t(Vector2(c.x - radio, c.y + radio + 6), tr("%d CONTACTOS") % dentro, 13, GRIS)
	# aviso: algo viene por debajo de la arena
	var cav: Dictionary = datos.get("cavador", {})
	if not cav.is_empty():
		_t(Vector2(c.x - radio, c.y + radio + 24), tr("⚠ CAVADOR A %d m") % roundi(float(cav["dist"])), 15,
			Color(ROJO, 0.6 + 0.4 * late), true)


# ------------------------------------------------------------
#  MAPA (MapaMovil)
# ------------------------------------------------------------

func _mapa(c: Vector2, radio: float) -> void:
	var mapa = datos.get("mapa")
	var sp: Node3D = datos.get("speeder")
	draw_circle(c, radio, Color(0.02, 0.04, 0.05))
	if mapa == null or not is_instance_valid(mapa) or sp == null:
		_t_centro(c.x, c.y, "SIN MAPA", 18, CIAN_FLOJO)
		return
	var alc: float = mapa.alcance()
	var h := deg_to_rad(float(datos.get("rumbo", 0.0)))
	var capas: Dictionary = mapa.capas(sp)
	var a_plano := func(v: Vector2) -> Vector2:
		return Vector2(v.x * cos(h) + v.y * sin(h), -v.x * sin(h) + v.y * cos(h))
	var a_pantalla := func(q: Vector2) -> Vector2:
		var sx := q.x * cos(h) - q.y * sin(h)
		var sy := q.x * sin(h) + q.y * cos(h)
		return c + Vector2(sx, -sy) / alc * radio
	if mapa.textura != null and not mapa.marco_textura.is_empty():
		var ofs: Vector2 = capas["textura_ofs"]
		var a_tex: float = float(mapa.marco_textura.get("alcance", alc))
		var pts := PackedVector2Array()
		var uvs := PackedVector2Array()
		for k in 64:
			var ang := TAU * float(k) / 64.0
			var v := Vector2(cos(ang), sin(ang))
			pts.append(c + v * radio)
			var q: Vector2 = a_plano.call(Vector2(v.x, -v.y) * alc) - ofs
			uvs.append(Vector2(0.5 + q.x / (2.0 * a_tex), 0.5 - q.y / (2.0 * a_tex)))
		draw_polygon(pts, PackedColorArray([Color(1, 1, 1, 0.95)]), uvs, mapa.textura)
	else:
		_t_centro(c.x, c.y + 40, "LEYENDO RELIEVE…", 14, CIAN_FLOJO)
	draw_arc(c, radio * 0.5, 0.0, TAU, 64, Color(REJILLA, 0.8), 1.0, true)
	draw_arc(c, radio, 0.0, TAU, 64, CIAN_FLOJO, 1.5, true)
	# Norte.
	var pn: Vector2 = a_pantalla.call(Vector2(0, alc * 0.9))
	_t_centro(pn.x, pn.y + 6, "N", 16, CIAN, true)
	for ba in capas.get("bases", []):
		var pb: Vector2 = a_pantalla.call(ba["p"])
		_zona(c, radio, pb, float(ba["radio"]) / alc * radio, Color(ROJO, 0.16), Color(ROJO, 0.9))
		if pb.distance_to(c) <= radio:
			draw_rect(Rect2(pb - Vector2(4, 4), Vector2(8, 8)), ROJO)
	for ci in capas.get("ciudades", []):
		var p: Vector2 = a_pantalla.call(ci["p"])
		var rr: float = maxf(float(ci["radio"]) / alc * radio, 4.0)
		if p.distance_to(c) > radio + rr:
			continue
		_zona(c, radio, p, rr, Color(0, 0, 0, 0), AMBAR)
		if p.distance_to(c) <= radio - 10.0:
			_t_centro(p.x, p.y - rr - 4, str(ci["nombre"]), 13, AMBAR, true)
	# Pueblos y puestos: punto lleno; los del mar, anillo.
	for pu in capas.get("puestos", []):
		var pp: Vector2 = a_pantalla.call(pu["p"])
		if pp.distance_to(c) > radio:
			continue
		var rp := maxf(float(pu["radio"]) / alc * radio, 3.5)
		if bool(pu["mar"]):
			draw_arc(pp, rp, 0.0, TAU, 20, CIAN, 2.0, true)
		else:
			draw_circle(pp, rp, CIAN)
		if pp.distance_to(c) <= radio - 10.0:
			_t_centro(pp.x, pp.y - rp - 4, str(pu["nombre"]), 12, CIAN)
	var dest: Dictionary = capas.get("destino", {})
	if not dest.is_empty():
		var p: Vector2 = a_pantalla.call(dest["p"])
		if p.distance_to(c) > radio:
			p = c + (p - c).normalized() * radio
		draw_dashed_line(c, p, Color(AMBAR, 0.7), 1.5, 6.0, true)
		_rombo(p, 6.0, AMBAR)
	# La nave propia.
	var np: Vector3 = datos.get("nave_pos", Vector3.INF)
	if np != Vector3.INF:
		var q2: Vector2 = mapa.a_plano(np, sp.global_position)
		if q2 != Vector2.INF:
			var p2: Vector2 = a_pantalla.call(q2)
			if p2.distance_to(c) > radio:
				p2 = c + (p2 - c).normalized() * radio
				draw_circle(p2, 5.0, VERDE)
			else:
				_rombo(p2, 7.0, VERDE, false)
	_flecha(c, 7.0, BLANCO)
	_t(Vector2(c.x - radio, c.y - radio - 6), "MAPA", 16, CIAN_FLOJO, true)
	_t_der(c.x + radio, c.y - radio - 6, _km(alc), 16, CIAN)
