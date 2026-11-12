extends Control

# ============================================================
#  RADAR ATMOSFERICO
#
#  Aparece solo dentro de la atmosfera y sirve para lo que hasta ahora
#  no tenia solucion: encontrar una ciudad. Las ciudades no son
#  entidades del mundo, asi que no salen en la vision general, y una
#  vez cerca del planeta la curvatura ya no hace nada. Sin esto, dar
#  con un nucleo urbano dependia de verlo por la ventana.
#
#  Es un radar RELATIVO AL RUMBO: el morro apunta siempre arriba, que
#  es como se lee volando. La proyeccion se hace sobre el plano
#  horizontal LOCAL -perpendicular a la vertical del planeta-, no sobre
#  el plano XZ del mundo: a mitad de camino del ecuador ese plano no
#  tiene nada que ver con el suelo que se esta sobrevolando.
# ============================================================

const RANGO := 9000.0
const RADIO := 118.0
const MARGEN := 18.0
# Separacion respecto al borde de la pantalla.
const BORDE_PANTALLA := 20.0

# Anillos de distancia, en unidades de mundo.
const ANILLOS := [3000.0, 6000.0, 9000.0]

const COLOR_FONDO := Color(0.02, 0.05, 0.06, 0.72)
const COLOR_REJILLA := Color(0.25, 0.75, 0.65, 0.35)
const COLOR_BORDE := Color(0.35, 0.95, 0.85, 0.75)
const COLOR_NAVE := Color(0.85, 0.95, 1.0, 0.95)
const COLOR_CIUDAD := Color(1.0, 0.72, 0.20, 1.0)
const COLOR_CASA_PROPIA := Color(0.45, 1.0, 0.55, 1.0)
const COLOR_CASA_AJENA := Color(0.55, 0.75, 1.0, 0.55)
const COLOR_PUESTO := Color(0.85, 0.55, 1.0, 0.9)
const COLOR_BASE := Color(1.0, 0.22, 0.15, 1.0)
# Zona de fuego de una base (server/antiaereo.js RADIO_FUEGO)
const ZONA_FUEGO := 3200.0
const COLOR_OBJETIVO := Color(0.35, 1.0, 0.45, 1.0)
const COLOR_TEXTO := Color(0.75, 0.95, 0.92, 0.95)
const COLOR_YACIMIENTO := {
	"Feldespato": Color(1.0, 0.72, 0.25), "Corindón": Color(0.35, 0.85, 1.0),
	"Piroxeno": Color(0.85, 0.4, 1.0), "Agua Pesada": Color(0.5, 0.8, 1.0),
	"Salmuera": Color(1.0, 0.72, 0.86), "Cristal Abisal": Color(0.3, 1.0, 0.72),
	"Clatrato de Gas": Color(1.0, 0.52, 0.28),
}

var main_node: Node = null

var _ciudades: Array = []      # [{nombre, x, y, dist, fuera}]
# Viviendas cercanas -propia o ajena-, misma cuenta que las ciudades.
# Sin esto una casa en un planeta de radio 7000 es irrecuperable: no es
# una entidad del mundo, no sale en la vision general, y de cerca la
# curvatura del planeta tampoco ayuda a orientarse.
var _viviendas: Array = []     # [{nombre, mia, x, y, dist, fuera}]
# Puestos de carga: [{nombre, x, y, dist, fuera, objetivo}]. `objetivo` es el
# origen o el destino del contrato en curso (NetworkManager.puesto_objetivo).
var _puestos: Array = []
# Bases del desierto (BaseDesierto.gd): [{nombre, x, y, dist, fuera}]. Con su
# zona antiaerea dibujada a escala: es lo que hay que ver para no meterse.
var _bases: Array = []
var _nombre_cerca_casa: String = ""
var _dist_cerca_casa: float = 0.0
var _casa_cerca_es_mia: bool = false
var _nombre_cerca: String = ""
var _dist_cerca: float = 0.0
var _altitud: int = 0


func _ready() -> void:
	var ancho := RADIO * 2.0 + MARGEN * 2.0
	var alto := RADIO * 2.0 + MARGEN * 2.0 + 26.0
	custom_minimum_size = Vector2(ancho, alto)
	size = custom_minimum_size
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false

	# El radar se coloca a si mismo, abajo a la izquierda.
	#
	# Hacerlo desde fuera dependia de que su tamaño minimo ya estuviera
	# propagado, y no lo estaba: con set_anchors_and_offsets_preset se
	# quedaba en y=700 sobre un alto de 298, es decir fuera por abajo.
	# Antes de eso, fijar `position` con el ancla abajo lo dejaba en
	# y=-318, fuera por arriba, porque `position` es relativa a la
	# esquina SUPERIOR del padre. Con los margenes puestos a mano y las
	# medidas propias no hay nada que propagar.
	anchor_left = 0.0
	anchor_top = 1.0
	anchor_right = 0.0
	anchor_bottom = 1.0
	offset_left = BORDE_PANTALLA
	offset_top = -alto - BORDE_PANTALLA
	offset_right = BORDE_PANTALLA + ancho
	offset_bottom = -BORDE_PANTALLA


func _process(_delta: float) -> void:
	var nave := _nave_local()
	if nave == null or not nave.is_in_atmosphere:
		visible = false
		return
	visible = true
	_recalcular(nave)
	queue_redraw()


func _nave_local() -> Node3D:
	if main_node == null:
		return null
	var n = main_node.local_ship_node
	return n if is_instance_valid(n) else null


# Planeta mas cercano a la nave, con su lista de ciudades.
func _planeta_cercano(pos: Vector3) -> Node3D:
	if main_node == null:
		return null
	var mejor: Node3D = null
	var mejor_d := INF
	for id in main_node.active_ships:
		var n = main_node.active_ships[id]
		if not is_instance_valid(n) or n.entity_type != "planet":
			continue
		var d: float = pos.distance_to(n.global_position)
		if d < mejor_d:
			mejor_d = d
			mejor = n
	return mejor


func _recalcular(nave: Node3D) -> void:
	_ciudades.clear()
	_viviendas.clear()
	_puestos.clear()
	_bases.clear()
	_nombre_cerca = ""
	_dist_cerca = 0.0
	_nombre_cerca_casa = ""
	_dist_cerca_casa = 0.0
	_altitud = nave.altitude

	var planeta := _planeta_cercano(nave.global_position)
	if planeta == null:
		return

	var net := get_node_or_null("/root/NetworkManager")
	if net == null:
		return
	var lista: Array = net.get_cities_for_planet(planeta.player_id)
	var casas: Array = net.get_houses_for_planet(planeta.player_id)
	var puestos: Array = net.get_puestos_for_planet(planeta.player_id)
	var bases: Array = net.get_bases_for_planet(planeta.player_id)
	if lista.size() == 0 and casas.size() == 0 and puestos.size() == 0 and bases.size() == 0:
		return

	var centro := planeta.global_position
	var pos := nave.global_position

	# --- Base local: vertical del planeta y rumbo horizontal ---
	var arriba := (pos - centro).normalized()
	# El nodo de la nave solo lleva guiñada; el cabeceo vive en el pivote
	# visual. Para un radar horizontal eso es justo lo que interesa.
	var morro: Vector3 = nave.global_transform.basis.z
	morro = morro - arriba * morro.dot(arriba)
	if morro.length_squared() < 0.000001:
		# Volando en vertical pura el rumbo no esta definido; se usa
		# cualquier tangente estable para que el radar no parpadee.
		var semilla := Vector3.UP if absf(arriba.y) < 0.9 else Vector3.RIGHT
		morro = semilla - arriba * semilla.dot(arriba)
	morro = morro.normalized()
	# El orden del producto vectorial NO es indiferente y no es evidente:
	# medido proyectando puntos conocidos con la camara de persecucion
	# real, arriba.cross(morro) cae a la IZQUIERDA de la pantalla. Con ese
	# orden el radar saldria en espejo y mandaria al piloto al lado
	# contrario, que es peor que no tener radar.
	var derecha := morro.cross(arriba).normalized()

	var mejor_d := INF
	for c in lista:
		if not (c is Dictionary):
			continue
		var dir := Vector3(
			float(c.get("nx", 0.0)),
			float(c.get("ny", 0.0)),
			float(c.get("nz", 0.0))
		).normalized()
		var p_ciudad: Vector3 = centro + dir * float(c.get("deckRadius", 7000.0))

		var v: Vector3 = p_ciudad - pos
		# Solo la componente sobre el suelo: la diferencia de altura no
		# es distancia a recorrer.
		var vh: Vector3 = v - arriba * v.dot(arriba)
		var dist: float = vh.length()

		var ex: float = vh.dot(derecha)
		var ey: float = vh.dot(morro)

		_ciudades.append({
			"nombre": str(c.get("name", "?")),
			"x": ex,
			"y": ey,
			"dist": dist,
			"fuera": dist > Ajustes.f("radar_alcance", RANGO),
		})

		if dist < mejor_d:
			mejor_d = dist
			_nombre_cerca = str(c.get("name", "?"))
			_dist_cerca = dist

	var objetivo := str(net.get("puesto_objetivo")) if net.get("puesto_objetivo") != null else ""
	for pu in puestos:
		if not (pu is Dictionary):
			continue
		var dir_p := Vector3(float(pu.get("nx", 0.0)), float(pu.get("ny", 0.0)),
			float(pu.get("nz", 0.0))).normalized()
		var vp: Vector3 = centro + dir_p * float(pu.get("deckRadius", 7000.0)) - pos
		var vhp: Vector3 = vp - arriba * vp.dot(arriba)
		_puestos.append({
			"nombre": str(pu.get("nombre", "?")),
			"x": vhp.dot(derecha),
			"y": vhp.dot(morro),
			"dist": vhp.length(),
			"fuera": vhp.length() > Ajustes.f("radar_alcance", RANGO),
			"objetivo": str(pu.get("id", "")) == objetivo and objetivo != "",
		})

	for ba in bases:
		if not (ba is Dictionary):
			continue
		var dir_b := Vector3(float(ba.get("nx", 0.0)), float(ba.get("ny", 0.0)),
			float(ba.get("nz", 0.0))).normalized()
		var vb: Vector3 = centro + dir_b * float(ba.get("deckRadius", 7000.0)) - pos
		var vhb: Vector3 = vb - arriba * vb.dot(arriba)
		_bases.append({
			"nombre": str(ba.get("nombre", "Base")),
			"x": vhb.dot(derecha),
			"y": vhb.dot(morro),
			"dist": vhb.length(),
			"fuera": vhb.length() > Ajustes.f("radar_alcance", RANGO) + Ajustes.f("antiaereo_fuego", ZONA_FUEGO),
		})

	var mejor_d_casa := INF
	for h in casas:
		if not (h is Dictionary):
			continue
		var dir_h := Vector3(
			float(h.get("nx", 0.0)),
			float(h.get("ny", 0.0)),
			float(h.get("nz", 0.0))
		).normalized()
		var p_casa: Vector3 = centro + dir_h * float(h.get("deckRadius", 7000.0))

		var vc: Vector3 = p_casa - pos
		var vhc: Vector3 = vc - arriba * vc.dot(arriba)
		var dist_c: float = vhc.length()

		var mia: bool = bool(h.get("mio", false))
		var nombre: String = "Tu casa" if mia else (tr("Casa de ") + str(h.get("ownerName", "?")))

		_viviendas.append({
			"nombre": nombre,
			"mia": mia,
			"x": vhc.dot(derecha),
			"y": vhc.dot(morro),
			"dist": dist_c,
			"fuera": dist_c > Ajustes.f("radar_alcance", RANGO),
		})

		if dist_c < mejor_d_casa:
			mejor_d_casa = dist_c
			_nombre_cerca_casa = nombre
			_dist_cerca_casa = dist_c
			_casa_cerca_es_mia = mia


func _draw() -> void:
	var c := Vector2(MARGEN + RADIO, MARGEN + RADIO)

	# --- Esfera del radar ---
	draw_circle(c, RADIO, COLOR_FONDO)
	for r in ANILLOS:
		var rr: float = (r / Ajustes.f("radar_alcance", RANGO)) * RADIO
		if rr <= RADIO + 0.5:
			draw_arc(c, rr, 0.0, TAU, 48, COLOR_REJILLA, 1.0, true)
	draw_arc(c, RADIO, 0.0, TAU, 64, COLOR_BORDE, 2.0, true)

	# Cruceta: adelante, atras y costados.
	draw_line(c + Vector2(-RADIO, 0), c + Vector2(RADIO, 0), COLOR_REJILLA, 1.0)
	draw_line(c + Vector2(0, -RADIO), c + Vector2(0, RADIO), COLOR_REJILLA, 1.0)

	# --- La nave, siempre en el centro y mirando arriba ---
	var morro := c + Vector2(0, -11)
	var ala_i := c + Vector2(-7, 7)
	var ala_d := c + Vector2(7, 7)
	draw_colored_polygon(PackedVector2Array([morro, ala_d, c + Vector2(0, 3), ala_i]), COLOR_NAVE)

	var fuente := ThemeDB.fallback_font
	var tam := 13

	# --- Ciudades ---
	for d in _ciudades:
		var dist: float = d["dist"]
		var escala: float = (minf(dist, Ajustes.f("radar_alcance", RANGO)) / Ajustes.f("radar_alcance", RANGO)) * RADIO
		var dirv := Vector2(d["x"], -d["y"])
		if dirv.length() > 0.0001:
			dirv = dirv.normalized()
		var p: Vector2 = c + dirv * escala

		if d["fuera"]:
			# Fuera de alcance: se marca en el borde con un triangulo, para
			# que siga indicando el rumbo aunque no quepa la distancia.
			var perp := Vector2(-dirv.y, dirv.x)
			var punta: Vector2 = c + dirv * (RADIO - 3.0)
			draw_colored_polygon(PackedVector2Array([
				punta,
				punta - dirv * 9.0 + perp * 5.0,
				punta - dirv * 9.0 - perp * 5.0,
			]), Color(COLOR_CIUDAD, 0.65))
		else:
			draw_rect(Rect2(p - Vector2(4, 4), Vector2(8, 8)), COLOR_CIUDAD)
			draw_rect(Rect2(p - Vector2(6, 6), Vector2(12, 12)), COLOR_CIUDAD, false, 1.0)
			draw_string(fuente, p + Vector2(9, 4), str(d["nombre"]),
				HORIZONTAL_ALIGNMENT_LEFT, -1, tam - 1, COLOR_CIUDAD)

	# --- Viviendas: un triangulo de tejado, no el cuadrado de ciudad,
	# para que no se confundan de un vistazo. La propia en verde, las
	# ajenas atenuadas -son solo referencia, no un destino habitual-.
	for d in _viviendas:
		var dist_c: float = d["dist"]
		var escala_c: float = (minf(dist_c, Ajustes.f("radar_alcance", RANGO)) / Ajustes.f("radar_alcance", RANGO)) * RADIO
		var dirc := Vector2(d["x"], -d["y"])
		if dirc.length() > 0.0001:
			dirc = dirc.normalized()
		var pc: Vector2 = c + dirc * escala_c
		var col_casa: Color = COLOR_CASA_PROPIA if d["mia"] else COLOR_CASA_AJENA

		if d["fuera"]:
			var perp_c := Vector2(-dirc.y, dirc.x)
			var punta_c: Vector2 = c + dirc * (RADIO - 3.0)
			draw_colored_polygon(PackedVector2Array([
				punta_c,
				punta_c - dirc * 9.0 + perp_c * 5.0,
				punta_c - dirc * 9.0 - perp_c * 5.0,
			]), Color(col_casa, 0.65))
		else:
			draw_colored_polygon(PackedVector2Array([
				pc + Vector2(0, -6), pc + Vector2(6, 1), pc + Vector2(-6, 1),
			]), col_casa)
			draw_rect(Rect2(pc + Vector2(-4, 1), Vector2(8, 5)), col_casa)
			if d["mia"]:
				draw_string(fuente, pc + Vector2(9, 4), str(d["nombre"]),
					HORIZONTAL_ALIGNMENT_LEFT, -1, tam - 1, col_casa)

	# --- Puestos de carga: un rombo. El del contrato en curso, en verde y
	# con su nombre siempre; los demas, con nombre solo si estan cerca.
	for d in _puestos:
		var dist_p: float = d["dist"]
		var dirp := Vector2(d["x"], -d["y"])
		if dirp.length() > 0.0001:
			dirp = dirp.normalized()
		var col_p: Color = COLOR_OBJETIVO if d["objetivo"] else COLOR_PUESTO
		if d["fuera"]:
			if not d["objetivo"]:
				continue
			var perp_p := Vector2(-dirp.y, dirp.x)
			var punta_p: Vector2 = c + dirp * (RADIO - 3.0)
			draw_colored_polygon(PackedVector2Array([
				punta_p, punta_p - dirp * 11.0 + perp_p * 6.0, punta_p - dirp * 11.0 - perp_p * 6.0,
			]), col_p)
			continue
		var pp: Vector2 = c + dirp * (minf(dist_p, Ajustes.f("radar_alcance", RANGO)) / Ajustes.f("radar_alcance", RANGO)) * RADIO
		draw_colored_polygon(PackedVector2Array([
			pp + Vector2(0, -6), pp + Vector2(6, 0), pp + Vector2(0, 6), pp + Vector2(-6, 0),
		]), col_p)
		if d["objetivo"] or dist_p < 3000.0:
			draw_string(fuente, pp + Vector2(9, 4), str(d["nombre"]),
				HORIZONTAL_ALIGNMENT_LEFT, -1, tam - 1, col_p)

	# --- Bases enemigas: la zona de fuego a escala (circulo rojo) y un
	# rombo tachado en el centro. Siempre con nombre: es un aviso.
	var late_b := 0.55 + 0.45 * sin(Time.get_ticks_msec() / 1000.0 * 4.0)
	for d in _bases:
		if d["fuera"]:
			continue
		var dirb := Vector2(d["x"], -d["y"])
		var dist_b: float = d["dist"]
		var pb: Vector2 = c + (dirb.normalized() if dirb.length() > 0.0001 else Vector2.ZERO) * (minf(dist_b, Ajustes.f("radar_alcance", RANGO) * 1.3) / Ajustes.f("radar_alcance", RANGO)) * RADIO
		var rz := Ajustes.f("antiaereo_fuego", ZONA_FUEGO) / Ajustes.f("radar_alcance", RANGO) * RADIO
		draw_arc(pb, rz, 0.0, TAU, 40, Color(COLOR_BASE.r, COLOR_BASE.g, COLOR_BASE.b, 0.35 + 0.35 * late_b), 2.0)
		draw_circle(pb, rz, Color(COLOR_BASE.r, COLOR_BASE.g, COLOR_BASE.b, 0.10))
		if dist_b <= Ajustes.f("radar_alcance", RANGO):
			draw_colored_polygon(PackedVector2Array([
				pb + Vector2(0, -7), pb + Vector2(7, 0), pb + Vector2(0, 7), pb + Vector2(-7, 0),
			]), COLOR_BASE)
			draw_line(pb + Vector2(-4, -4), pb + Vector2(4, 4), Color.BLACK, 2.0)
			draw_line(pb + Vector2(-4, 4), pb + Vector2(4, -4), Color.BLACK, 2.0)
			draw_string(fuente, pb + Vector2(10, 4), str(d["nombre"]) + tr(" · antiaérea"),
				HORIZONTAL_ALIGNMENT_LEFT, -1, tam - 1, COLOR_BASE)

	# --- Yacimientos: solo muy cerca (DetectorYacimientos, RADAR_DESDE),
	# para que haya que buscarlos. Un aro que late, del color del mineral.
	var det = main_node.get("detector_yacimientos") if main_node else null
	if det:
		var late := 0.5 + 0.5 * sin(Time.get_ticks_msec() / 1000.0 * 6.0)
		for d in det.en_radar:
			var dist_y: float = d["dist"]
			var diry := Vector2(d["x"], -d["y"])
			if diry.length() > 0.0001:
				diry = diry.normalized()
			var py: Vector2 = c + diry * maxf((minf(dist_y, Ajustes.f("radar_alcance", RANGO)) / Ajustes.f("radar_alcance", RANGO)) * RADIO, 14.0)
			var col_y: Color = COLOR_YACIMIENTO.get(str(d["mineral"]), Color(1.0, 0.85, 0.3))
			draw_circle(py, 3.5, col_y)
			draw_arc(py, 6.0 + late * 4.0, 0.0, TAU, 20, Color(col_y, 0.9 - late * 0.6), 2.0, true)
			draw_string(fuente, py + Vector2(10, 4), tr(("🌊 " if d.get("marino", false) else "⛏ ") + _formatea(dist_y)),
				HORIZONTAL_ALIGNMENT_LEFT, -1, tam - 1, col_y)

	# --- Cardumenes (Cardumenes.gd): una mancha azul que se mueve.
	var car = main_node.get("cardumenes") if main_node else null
	if car:
		for d in car.en_radar:
			var dist_c: float = d["dist"]
			var dirc := Vector2(d["x"], -d["y"])
			if dirc.length() > 0.0001:
				dirc = dirc.normalized()
			var pc: Vector2 = c + dirc * maxf((minf(dist_c, Ajustes.f("radar_alcance", RANGO)) / Ajustes.f("radar_alcance", RANGO)) * RADIO, 14.0)
			var col_c := Color(0.45, 0.8, 1.0, 0.95)
			draw_circle(pc, 4.0, Color(col_c, 0.35))
			draw_arc(pc, 5.5, 0.0, TAU, 16, col_c, 1.5, true)
			draw_string(fuente, pc + Vector2(9, 4), tr("🐟 " + _formatea(dist_c)),
				HORIZONTAL_ALIGNMENT_LEFT, -1, tam - 1, col_c)

	# --- Salvamento (Salvamento.gd): un rombo del color del incidente.
	var sal = main_node.get("salvamento") if main_node else null
	if sal:
		for d in sal.en_radar:
			var dist_s: float = d["dist"]
			var dirs := Vector2(d["x"], -d["y"])
			if dirs.length() > 0.0001:
				dirs = dirs.normalized()
			var ps: Vector2 = c + dirs * maxf((minf(dist_s, Ajustes.f("radar_alcance", RANGO)) / Ajustes.f("radar_alcance", RANGO)) * RADIO, 14.0)
			var col_s: Color = sal.COLOR_RADAR.get(str(d["tipo"]), Color.WHITE)
			draw_colored_polygon(PackedVector2Array([ps + Vector2(0, -6), ps + Vector2(6, 0), ps + Vector2(0, 6), ps + Vector2(-6, 0)]), col_s)
			draw_string(fuente, ps + Vector2(9, 4), str(sal.ICONO.get(str(d["tipo"]), "")) + " " + _formatea(dist_s),
				HORIZONTAL_ALIGNMENT_LEFT, -1, tam - 1, col_s)

	# --- Señales de los hitos (Senales.gd): una mancha del color de su firma, tanto mayor cuanto
	# menos se sabe donde esta; identificada, un punto con su icono y su nombre.
	var sen = main_node.get("senales") if main_node else null
	if sen:
		var late_s := 0.5 + 0.5 * sin(Time.get_ticks_msec() / 1000.0 * 2.5)
		var alc := Ajustes.f("radar_alcance", RANGO)
		for d in sen.en_radar:
			var dist_n: float = d["dist"]
			var dirn := Vector2(d["x"], -d["y"])
			if dirn.length() > 0.0001:
				dirn = dirn.normalized()
			var pn: Vector2 = c + dirn * maxf((minf(dist_n, alc) / alc) * RADIO, 14.0)
			var col_n: Color = sen.FIRMA_COLOR.get(str(d["firma"]), Color.WHITE)
			if bool(d["identificado"]):
				draw_circle(pn, 4.0, col_n)
				draw_string(fuente, pn + Vector2(9, 4), tr("%s %s · %s" % [sen.KIT_ICONO.get(str(d["kit"]), "✦"), str(d["nombre"]), _formatea(dist_n)]),
					HORIZONTAL_ALIGNMENT_LEFT, -1, tam - 1, col_n)
			else:
				var rr := clampf(float(d["err"]) / alc * RADIO, 5.0, 26.0)
				draw_circle(pn, rr, Color(col_n, 0.12 + 0.1 * late_s))
				draw_arc(pn, rr, 0.0, TAU, 18, Color(col_n, 0.6), 1.2, true)
				draw_string(fuente, pn + Vector2(rr + 4, 4), tr("? " + _formatea(dist_n)), HORIZONTAL_ALIGNMENT_LEFT, -1, tam - 1, col_n)

	# --- Caravanas de los caminos (CaravanasPlaneta.gd): un cuadradito ambar con su tipo.
	var alc_c := Ajustes.f("radar_alcance", RANGO)
	for cp in get_tree().get_nodes_in_group("caravanas_planeta"):
		for d in cp.en_radar:
			var dist_v: float = d["dist"]
			if dist_v > alc_c:
				continue
			var dirv := Vector2(d["x"], -d["y"])
			if dirv.length() > 0.0001:
				dirv = dirv.normalized()
			var pv: Vector2 = c + dirv * maxf((dist_v / alc_c) * RADIO, 10.0)
			var col_v := Color(1.0, 0.72, 0.28, 0.95)
			draw_rect(Rect2(pv - Vector2(3.5, 3.5), Vector2(7, 7)), col_v)
			draw_rect(Rect2(pv - Vector2(5.5, 5.5), Vector2(11, 11)), Color(col_v, 0.5), false, 1.0)
			if dist_v < 2500.0:
				draw_string(fuente, pv + Vector2(8, 4), tr("🚚 " + _formatea(dist_v)), HORIZONTAL_ALIGNMENT_LEFT, -1, tam - 2, col_v)

	# --- Pie de datos ---
	var y := MARGEN + RADIO * 2.0 + 17.0
	var texto := tr("ATMÓSFERA · alt %d") % _altitud
	if _nombre_cerca != "":
		texto += tr("   ·   %s a %s") % [_nombre_cerca, _formatea(_dist_cerca)]
	else:
		texto += "   ·   sin núcleos detectados"
	if _nombre_cerca_casa != "" and _casa_cerca_es_mia:
		texto += tr("   ·   🏠 %s") % _formatea(_dist_cerca_casa)
	draw_string(fuente, Vector2(MARGEN - 6, y), tr(texto),
		HORIZONTAL_ALIGNMENT_LEFT, -1, tam, COLOR_TEXTO)


func _formatea(d: float) -> String:
	if d >= 1000.0:
		return tr("%.1f km") % (d / 1000.0)
	return tr("%d m") % int(d)
