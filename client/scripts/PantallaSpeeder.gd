extends Node3D
# ============================================================
#  PANTALLA DEL SPEEDER: RADAR Y MAPA
#
#  Un instrumento de verdad sobre la columna del manillar: un SubViewport
#  que se pinta con PantallaSpeederLienzo y se pega a un cristal mirando al
#  jinete. A la izquierda el RADAR (lo que hay alrededor: la nave propia,
#  otros pilotos, cristales, yacimientos, restos, ciudades y bases); a la
#  derecha el MAPA de relieve (MapaMovil, el mismo de las pantallas de la
#  Freelancer, centrado en el speeder mientras se va montado).
#
#  En primera persona el manillar queda al borde de abajo de la vista y en
#  tercera la pantalla es un sello de correos, asi que la MISMA textura se
#  repite en la HUD, abajo a la derecha. [V] la quita y la pone; [Z]
#  cambia la escala (radar y mapa a la vez).
#
#  Solo en el speeder propio: la monta GarajeSpeeder la primera vez que se
#  sube y la enciende y apaga al subirse y bajarse (apagada, el cristal se
#  queda negro y el viewport no se pinta).
# ============================================================

const LIENZO := preload("res://scripts/PantallaSpeederLienzo.gd")
const AMBIENTE := preload("res://scripts/AmbientePlaneta.gd")
# Lo que el radar ve como mucho (la escala mayor); en una ventisca, menos
# (AmbientePlaneta.merma_radar_en, la cuenta de server/clima.js).
const TIPOS_RADAR := ["otra", "piloto", "cristal", "yacimiento", "restos", "senal", "caravana", "cavador"]

const TAM := Vector2i(560, 400)
# Sobre la columna del manillar, en el espacio del modelo (mira a -Z; el
# jinete esta detras, en +Z). Inclinada hacia los ojos del jinete.
const SITIO := Vector3(0.0, 1.405, -0.5)
const OJO := Vector3(0.0, 1.9, 0.18)
const CRISTAL := Vector2(0.22, 0.157)
const MARCO := 0.014
const BRILLO := 1.5
const HZ := 20.0

# Alcance del radar por escala; el mapa usa la misma escala en sus
# MapaMovil.ALCANCES (3, 6, 12 y 24 km de radio).
const RADAR := [750.0, 1500.0, 3000.0, 6000.0]
const HUD_ANCHO := 392.0

var speeder: Node3D = null
var garaje: Node = null
var escala := 1
var en_hud := true

var _vp: SubViewport = null
var _lienzo: Control = null
var _hud: CanvasLayer = null
var _hud_marco: Control = null
var _reloj := 0.0
var _mat_cristal: StandardMaterial3D = null
var _encendida := false
var _merma := 1.0
var _merma_reloj := 0.0


func monta(sp: Node3D, gj: Node) -> void:
	speeder = sp
	garaje = gj
	name = "PantallaSpeeder"
	_vp = SubViewport.new()
	_vp.size = TAM
	_vp.transparent_bg = false
	_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_vp.canvas_item_default_texture_filter = Viewport.DEFAULT_CANVAS_ITEM_TEXTURE_FILTER_LINEAR
	add_child(_vp)
	_lienzo = LIENZO.new()
	_lienzo.size = Vector2(TAM)
	_vp.add_child(_lienzo)
	_monta_cristal()
	_monta_hud()
	enciende(true)


func enciende(si: bool) -> void:
	_encendida = si
	set_process(si)
	set_process_unhandled_input(si)
	_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS if si else SubViewport.UPDATE_DISABLED
	_hud.visible = si
	if _mat_cristal:
		_mat_cristal.albedo_texture = _vp.get_texture() if si else null
		_mat_cristal.albedo_color = Color(BRILLO, BRILLO, BRILLO) if si else Color(0.02, 0.025, 0.03)
	if si:
		_pon_escala(escala)


func _monta_cristal() -> void:
	var modelo: Node3D = speeder.get("modelo")
	var padre: Node3D = modelo if modelo else speeder
	var soporte := Node3D.new()
	soporte.name = "PantallaNav"
	padre.add_child(soporte)
	# Mirando a los ojos del jinete: su +Z (la cara del cristal) hacia el.
	var hacia := (OJO - SITIO).normalized()
	var x := Vector3.RIGHT
	var y := hacia.cross(x).normalized()
	soporte.transform = Transform3D(Basis(x, y, hacia), SITIO)

	var caja := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(CRISTAL.x + MARCO * 2.0, CRISTAL.y + MARCO * 2.0, 0.03)
	caja.mesh = bm
	var mc := StandardMaterial3D.new()
	mc.albedo_color = Color(0.07, 0.075, 0.085)
	mc.metallic = 0.6
	mc.roughness = 0.45
	caja.material_override = mc
	caja.position = Vector3(0.0, 0.0, -0.016)
	soporte.add_child(caja)

	# Brazo hasta la columna.
	var brazo := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.016
	cm.bottom_radius = 0.02
	cm.height = 0.11
	brazo.mesh = cm
	brazo.material_override = mc
	brazo.position = Vector3(0.0, -0.06, -0.06)
	brazo.rotation = Vector3(deg_to_rad(-35.0), 0.0, 0.0)
	soporte.add_child(brazo)

	var cristal := MeshInstance3D.new()
	cristal.name = "Cristal"
	var qm := QuadMesh.new()
	qm.size = CRISTAL
	cristal.mesh = qm
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_texture = _vp.get_texture()
	m.albedo_color = Color(BRILLO, BRILLO, BRILLO)
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	cristal.material_override = m
	_mat_cristal = m
	cristal.position = Vector3(0.0, 0.0, 0.0005)
	soporte.add_child(cristal)


func _monta_hud() -> void:
	_hud = CanvasLayer.new()
	_hud.name = "HudPantallaSpeeder"
	_hud.layer = 1
	add_child(_hud)
	var alto := HUD_ANCHO * float(TAM.y) / float(TAM.x)
	var marco := PanelContainer.new()
	marco.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var caja := StyleBoxFlat.new()
	caja.bg_color = Color(0.02, 0.03, 0.04, 0.85)
	caja.border_color = Color(0.45, 0.92, 1.0, 0.45)
	caja.set_border_width_all(1)
	caja.set_corner_radius_all(6)
	caja.set_content_margin_all(4)
	marco.add_theme_stylebox_override("panel", caja)
	marco.anchor_left = 1.0
	marco.anchor_right = 1.0
	marco.anchor_top = 1.0
	marco.anchor_bottom = 1.0
	marco.offset_left = -HUD_ANCHO - 8.0 - 18.0
	marco.offset_right = -18.0
	marco.offset_top = -alto - 8.0 - 18.0
	marco.offset_bottom = -18.0
	_hud.add_child(marco)
	var tr := TextureRect.new()
	tr.texture = _vp.get_texture()
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_SCALE
	tr.custom_minimum_size = Vector2(HUD_ANCHO, alto)
	tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	marco.add_child(tr)
	_hud_marco = marco
	_hud_marco.visible = en_hud


func _pon_escala(i: int) -> void:
	escala = clampi(i, 0, RADAR.size() - 1)
	var mapa := get_tree().get_first_node_in_group("mapa_movil")
	if mapa and mapa.zoom != escala:
		mapa.zoom = escala
		mapa.acerca(0)


func _unhandled_input(evento: InputEvent) -> void:
	if speeder == null or not bool(speeder.get("montado")):
		return
	if evento is InputEventKey and evento.pressed and not evento.echo:
		if evento.keycode == KEY_Z:
			_pon_escala((escala + 1) % RADAR.size())
			get_viewport().set_input_as_handled()
		elif evento.keycode == KEY_V:
			en_hud = not en_hud
			_hud_marco.visible = en_hud
			get_viewport().set_input_as_handled()


func _process(delta: float) -> void:
	if speeder == null or not is_instance_valid(speeder):
		return
	# En carrera, la copia de la HUD se quita: manda el marcador de la carrera
	# (CarreraHUD). El cristal del manillar sigue encendido.
	var ver := en_hud and not bool(speeder.get("modo_carrera"))
	if _hud_marco.visible != ver:
		_hud_marco.visible = ver
	_reloj -= delta
	if _reloj > 0.0:
		return
	_reloj = 1.0 / HZ
	_lienzo.datos = _datos()
	_lienzo.queue_redraw()


# ------------------------------------------------------------
#  Lo que se pinta
# ------------------------------------------------------------

func _datos() -> Dictionary:
	var arriba: Vector3 = speeder.arriba
	var morro: Vector3 = speeder.adelante
	morro = (morro - arriba * morro.dot(arriba)).normalized()
	var der := morro.cross(arriba).normalized()
	var yo: Vector3 = speeder.global_position
	var rango: float = RADAR[escala]
	var cont: Array = []
	var a_plano := func(p: Vector3) -> Vector2:
		var v := p - yo
		return Vector2(v.dot(der), v.dot(morro))
	var main := get_node_or_null("/root/Main")
	var red := get_node_or_null("/root/NetworkManager")

	# La nave propia: siempre, aunque quede lejos (es a donde se vuelve).
	var nave: Node3D = garaje._nave() if garaje and garaje.has_method("_nave") else null
	var nave_info := {}
	if nave:
		var q: Vector2 = a_plano.call(nave.global_position)
		cont.append({"p": q, "tipo": "nave"})
		nave_info = {"dist": q.length(), "rumbo": fposmod(rad_to_deg(atan2(q.x, q.y)), 360.0)}

	# Otros pilotos: sus naves y, si van montados, sus speeders.
	if main and red:
		for id in main.active_ships:
			var n = main.active_ships[id]
			if n == null or not is_instance_valid(n) or n == nave:
				continue
			if str(n.get("entity_type")) == "planet":
				continue
			var q2: Vector2 = a_plano.call(n.global_position)
			if q2.length() < rango * 3.0:
				cont.append({"p": q2, "tipo": "otra"})
			var sr = n.get("speeder_remoto")
			if sr is Node3D and is_instance_valid(sr) and bool(sr.get("montado")):
				cont.append({"p": a_plano.call((sr as Node3D).global_position), "tipo": "piloto"})
	# Los speeders de ambiente (SpeedersAmbiente): moteros que pasan.
	for s in get_tree().get_nodes_in_group("speeder_ambiente"):
		if s is Node3D and is_instance_valid(s):
			cont.append({"p": a_plano.call((s as Node3D).global_position), "tipo": "piloto"})

	# Las caravanas de los caminos (CaravanasPlaneta: la cabeza de cada una).
	for cv in get_tree().get_nodes_in_group("caravana"):
		if cv is Node3D and is_instance_valid(cv):
			cont.append({"p": a_plano.call((cv as Node3D).global_position), "tipo": "caravana"})

	# Cavadores de dunas (CavadoresPlaneta): el radar del speeder los oye bajo la arena. Los que
	# guardan cristales van marcados; los que vienen a por algo, en rojo y latiendo.
	var cavador := {}
	for cv in get_tree().get_nodes_in_group("cavador"):
		if cv is Node3D and is_instance_valid(cv):
			var qc: Vector2 = a_plano.call((cv as Node3D).global_position)
			var ataca := not str(cv.get("estado")) in ["acecha", "vuelve", "huye"]
			cont.append({"p": qc, "tipo": "cavador", "ataca": ataca, "guarda": bool(cv.get("guarda"))})
			if ataca and (cavador.is_empty() or qc.length() < float(cavador["dist"])):
				cavador = {"dist": qc.length()}

	# Cristales de los afloramientos (ProspeccionSpeeder).
	var prosp = garaje.get("prospeccion") if garaje else null
	if prosp != null and is_instance_valid(prosp):
		for k in prosp._cristales:
			var c: Dictionary = prosp._cristales[k]
			cont.append({"p": a_plano.call(c["pos"]), "tipo": "cristal", "col": prosp.COLOR_MINERAL.get(str(c.get("mineral", "")), Color.WHITE)})

	# Yacimientos (DetectorYacimientos, ya en el marco del speeder) y restos.
	if main:
		var det = main.get("detector_yacimientos")
		if det != null:
			for y in det.en_radar:
				cont.append({"p": a_plano.call(y["pos"]), "tipo": "yacimiento"})
		var sal = main.get("salvamento")
		if sal != null:
			for r in sal.en_radar:
				cont.append({"p": Vector2(float(r["x"]), float(r["y"])), "tipo": "restos"})
		var sen = main.get("senales")
		if sen != null:
			for r in sen.en_radar:
				cont.append({"p": Vector2(float(r["x"]), float(r["y"])), "tipo": "senal",
					"col": sen.FIRMA_COLOR.get(str(r["firma"]), Color.WHITE)})

	# Ciudades y bases del planeta.
	var pl: Node3D = speeder.get("planeta")
	if red and pl and is_instance_valid(pl):
		var pid := str(pl.get("player_id")) if pl.get("player_id") != null else ""
		if pid != "":
			for c in red.get_cities_for_planet(pid):
				if c is Dictionary:
					var dn := Vector3(float(c.get("nx", 0)), float(c.get("ny", 1)), float(c.get("nz", 0))).normalized()
					if dn.dot(arriba) > 0.0:
						cont.append({"p": a_plano.call(pl.global_position + dn * float(c.get("deckRadius", 7000.0))),
							"tipo": "ciudad", "radio": float(c.get("cityRadius", 900.0))})
			if red.has_method("get_bases_for_planet"):
				for b in red.get_bases_for_planet(pid):
					if b is Dictionary:
						var bn := Vector3(float(b.get("nx", 0)), float(b.get("ny", 1)), float(b.get("nz", 0))).normalized()
						if bn.dot(arriba) > 0.0:
							cont.append({"p": a_plano.call(pl.global_position + bn * float(b.get("deckRadius", 7000.0))),
								"tipo": "base", "radio": 3200.0})

	# El destino de la navegacion (pasillo, ruta, contrato).
	var mapa := get_tree().get_first_node_in_group("mapa_movil")
	var dest := {}
	if mapa:
		var d: Dictionary = mapa.destino(yo)
		if not d.is_empty():
			var qd: Vector2 = a_plano.call(d["pos"])
			cont.append({"p": qd, "tipo": "destino"})
			dest = {"nombre": str(d["nombre"]), "dist": qd.length()}

	# La ventisca ciega el radar: lo que detecta (no la nave propia, las
	# ciudades ni el destino, que van por el mapa) solo hasta su alcance.
	var ahora_s := Time.get_ticks_msec() / 1000.0
	if ahora_s >= _merma_reloj:
		_merma_reloj = ahora_s + 1.0
		_merma = AMBIENTE.merma_radar_en(pl, yo) if pl and is_instance_valid(pl) else 1.0
	if _merma < 0.999:
		var alcance: float = float(RADAR[RADAR.size() - 1]) * _merma
		cont = cont.filter(func(x): return not (str(x["tipo"]) in TIPOS_RADAR) or (x["p"] as Vector2).length() <= alcance)

	var rumbo := 0.0
	if mapa:
		rumbo = mapa.rumbo(speeder)
	var carga := 0
	if red and red.get("speeder_carga_total") != null:
		carga = int(red.speeder_carga_total)
	return {
		"rango": rango,
		"ventisca": _merma,
		"contactos": cont,
		"nave": nave_info,
		"destino": dest,
		"rumbo": rumbo,
		"kmh": absf(float(speeder.get("rapidez"))) * 3.6,
		"carga": carga,
		"cavador": cavador,
		"mapa": mapa,
		"speeder": speeder,
		"nave_pos": nave.global_position if nave else Vector3.INF,
	}
