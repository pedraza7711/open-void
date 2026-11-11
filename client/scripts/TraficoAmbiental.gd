extends Node3D

# ============================================================
#  TRAFICO AMBIENTAL
#
#  Formaciones de Freelancer que pasan cerca del jugador en un planeta:
#  convoyes comerciales lentos, escuadrillas en V y parejas que vuelan
#  "como jugadores". Es SOLO VISUAL y solo del cliente, como el trafico
#  de luces de las ciudades (PlanetCity._add_trafico): el servidor no se
#  entera, no hay colision ni se les puede disparar. Por eso cada cliente
#  ve sus propias formaciones, y no pasa nada.
#
#  Dos bandas, segun la altitud de la camara sobre el radio base:
#
#    - ATMOSFERA (por debajo de TECHO_ATMOS): a ras de relieve, siguiendo
#      el terreno con PlanetTerrain (la misma funcion que dibuja el
#      parche) y subiendo sobre las ciudades para no atravesar torres.
#    - ORBITA (hasta TECHO_ORBITA): a radio fijo por encima de las nubes.
#
#  Cada formacion recorre un arco de circulo maximo que pasa por delante
#  de la camara. Empieza y acaba a TRAMO_* metros del punto de paso: la
#  regla del mundo es que nada aparece ni desaparece a menos de cuatro
#  kilometros de un piloto (ver npc_flota.js, Flota.alguienMira).
#
#  La nave es solo el casco exterior del .glb: el interior caminable, los
#  muebles y el tren se quedan fuera. Las mallas se comparten entre todas
#  (una plantilla estatica), asi que una formacion de cinco no carga
#  nada nuevo.
#
#  Se apaga desde el panel de ajustes (F10, PostProceso.gd), que deja el
#  valor en Engine.get_meta("trafico_ambiental").
# ============================================================

const SC := preload("res://scripts/ShipController.gd")

const MODELO := "res://assets/naves/freelancer_max.glb"
# Lo que se ve por fuera con la nave en vuelo (rampa y compuertas del tren
# cerradas forman parte del casco).
const MALLAS_CASCO := ["Freelancer_Exterior", "Freelancer_Cristales", "Freelancer_Rampa"]
const PREFIJO_COMPUERTAS := "Tren_Compuerta_"

# Ritmo: una formacion cada ESPERA_MIN..MAX segundos, como mucho
# MAX_FORMACIONES a la vez. Al llegar a un planeta, la primera antes.
const ESPERA_MIN := 20.0
const ESPERA_MAX := 40.0
const ESPERA_PRIMERA := Vector2(5.0, 10.0)
const MAX_FORMACIONES := 2

# Bandas de altitud de la camara (sobre el radio base del planeta). Las
# nubes van de ~300 a ~520 y la atmosfera acaba sobre los 950.
const TECHO_ATMOS := 1200.0
const TECHO_ORBITA := 5000.0

# Medio recorrido de cada formacion. Con un planeta de 7 km de radio y
# vuelo a pocos cientos de metros, el horizonte esta a ~2 km: en la
# atmosfera la formacion asoma por el horizonte y se pierde tras el.
const TRAMO_ATMOS := 6000.0
const TRAMO_ORBITA := 9000.0

# Alcance de dibujo de cada nave, con fundido. Lo que queda mas lejos son
# cuatro pixeles que cuestan lo mismo que una nave entera.
const ALCANCE_VISTA := 6500.0
const MARGEN_VISTA := 1500.0
# Solo las naves cercanas proyectan sombra.
const SOMBRA_HASTA := 700.0

# Seguimiento del terreno: celda del LOD y cuanto se mira por delante para
# subir antes de la montaña, no al chocar con ella.
const CELDA_TERRENO := 40.0
const MIRA_ADELANTE := 350.0
const ALTURA_MINIMA := 140.0
# Sobre una ciudad las torres llegan a ~300.
const ALTURA_SOBRE_CIUDAD := 420.0
const GRAVEDAD := 9.81
# Los penachos de la nave propia crecen hasta 1,4 con el acelerador; estas
# van siempre de crucero.
const PENACHO_CRUCERO := 1.35

var activo := true

var _main: Node
var _planeta: Node3D
var _busca_en := 0.0
var _espera := 0.0
var _banda_previa := ""
var _formaciones: Array = []
var _ciudades: Array = []   # [{n: Vector3 mundo, cos: float}]

# La plantilla del casco: [{mesh, xf, mats}], compartida por todas.
static var _plantilla: Array = []
static var _plantilla_lista := false
static var _penacho_malla: CylinderMesh
static var _penacho_mat: StandardMaterial3D


func _ready() -> void:
	_main = get_parent()
	_espera = randf_range(ESPERA_PRIMERA.x, ESPERA_PRIMERA.y)


func _process(delta: float) -> void:
	activo = bool(Engine.get_meta("trafico_ambiental", true))
	if not activo:
		if not _formaciones.is_empty():
			_borra_todas()
		return
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return

	_busca_en -= delta
	if _busca_en <= 0.0 or not is_instance_valid(_planeta):
		_busca_en = 0.5
		var nuevo := _planeta_cercano(cam.global_position)
		if nuevo != _planeta:
			# Otro planeta (o ninguno): lo de antes no pinta nada aqui.
			_borra_todas()
			_planeta = nuevo
			_lee_ciudades()

	if not is_instance_valid(_planeta):
		_banda_previa = ""
		return

	var banda := _banda(cam.global_position)
	if banda != "" and _banda_previa == "":
		_espera = randf_range(ESPERA_PRIMERA.x, ESPERA_PRIMERA.y)
	_banda_previa = banda

	if banda != "":
		_espera -= delta
		if _espera <= 0.0:
			_espera = randf_range(Ajustes.f("trafico_espera_min", ESPERA_MIN), Ajustes.f("trafico_espera_max", ESPERA_MAX))
			if _formaciones.size() < Ajustes.i("trafico_max", MAX_FORMACIONES):
				_crea_formacion(cam, banda)

	var i := _formaciones.size() - 1
	while i >= 0:
		var f: Dictionary = _formaciones[i]
		if not _mueve(f, delta, cam.global_position):
			_borra(f)
			_formaciones.remove_at(i)
		i -= 1


## Para los bancos y para probar: una formacion ya, sin esperar.
func fuerza_formacion(tipo: String = "") -> bool:
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return false
	if not is_instance_valid(_planeta):
		_planeta = _planeta_cercano(cam.global_position)
		_lee_ciudades()
	if not is_instance_valid(_planeta):
		return false
	var banda := _banda(cam.global_position)
	if banda == "":
		return false
	_crea_formacion(cam, banda, tipo)
	return true


func num_naves() -> int:
	var n := 0
	for f in _formaciones:
		n += (f["naves"] as Array).size()
	return n


# ------------------------------------------------------------
#  Planeta
# ------------------------------------------------------------

func _planeta_cercano(desde: Vector3) -> Node3D:
	if _main == null or not ("active_ships" in _main):
		return null
	var mejor: Node3D = null
	var mejor_d := INF
	for n in _main.active_ships.values():
		if not is_instance_valid(n) or str(n.get("entity_type")) != "planet":
			continue
		var d: float = (n as Node3D).global_position.distance_to(desde)
		if d < mejor_d:
			mejor_d = d
			mejor = n
	return mejor


func _radio() -> float:
	var r = _planeta.get("planet_radius")
	return float(r) if r != null else 7000.0


func _suelo(dir: Vector3) -> float:
	"""Radio del suelo (o del mar) en una direccion del MUNDO."""
	var local := (_planeta.global_transform.basis.inverse() * dir).normalized()
	var semilla = _planeta.get("terrain_seed")
	var mar = _planeta.get("sea_level")
	return PlanetTerrain.surface_radius_lod(local, _radio(),
		float(semilla) if semilla != null else 0.0,
		float(mar) if mar != null else 0.3, CELDA_TERRENO)


func _lee_ciudades() -> void:
	_ciudades.clear()
	if not is_instance_valid(_planeta):
		return
	var base := _planeta.global_transform.basis
	var red := get_node_or_null("/root/NetworkManager")
	if red == null:
		return
	for c in red.get_cities_for_planet(str(_planeta.get("player_id"))):
		if not (c is Dictionary):
			continue
		var n := (base * Vector3(float(c.get("nx", 0)), float(c.get("ny", 1)), float(c.get("nz", 0)))).normalized()
		var radio_c := float(c.get("cityRadius", 900.0)) + 300.0
		_ciudades.append({"n": n, "cos": cos(radio_c / _radio())})


func _banda(cam_pos: Vector3) -> String:
	var alt := cam_pos.distance_to(_planeta.global_position) - _radio()
	if alt < TECHO_ATMOS:
		return "atmos"
	if alt < TECHO_ORBITA:
		return "orbita"
	return ""


# ------------------------------------------------------------
#  Formaciones
# ------------------------------------------------------------

func _elige_tipo(banda: String) -> String:
	var pesos := {"convoy": 0.4, "v": 0.3, "pareja": 0.3} if banda == "atmos" \
		else {"convoy": 0.55, "v": 0.3, "pareja": 0.15}
	var r := randf()
	for t in pesos:
		r -= float(pesos[t])
		if r <= 0.0:
			return t
	return "convoy"


func _crea_formacion(cam: Camera3D, banda: String, tipo: String = "") -> void:
	if not _prepara_plantilla():
		return
	if tipo == "":
		tipo = _elige_tipo(banda)
	var centro := _planeta.global_position
	var p := cam.global_position
	var u := (p - centro).normalized()

	# Hacia donde mira la camara, en el plano del horizonte local.
	var f_h := -cam.global_transform.basis.z
	f_h = f_h - u * f_h.dot(u)
	if f_h.length_squared() < 0.0001:
		f_h = u.cross(Vector3.RIGHT if absf(u.x) < 0.9 else Vector3.FORWARD)
	f_h = f_h.normalized()
	var s_h := f_h.cross(u).normalized()

	# Punto de paso: por delante y algo a un lado.
	var paso: Vector3
	if banda == "atmos":
		paso = p + f_h * randf_range(500.0, 1600.0) + s_h * randf_range(-700.0, 700.0)
	else:
		paso = p + f_h * randf_range(900.0, 2500.0) + s_h * randf_range(-1500.0, 1500.0)
	var q := (paso - centro).normalized()

	# Rumbo: en la atmosfera, los convoyes (y a veces los demas) van hacia
	# una ciudad, que es lo que parece una ruta comercial. Si no, cruzando
	# la vista de la camara, que es como mas se luce una formacion.
	var t := Vector3.ZERO
	if banda == "atmos" and not _ciudades.is_empty() and (tipo == "convoy" or randf() < 0.35):
		var destino: Vector3 = (_ciudades[randi() % _ciudades.size()] as Dictionary)["n"]
		t = destino - q * destino.dot(q)
		if t.length_squared() < 0.0004:
			t = Vector3.ZERO
		elif randf() < 0.5:
			t = -t   # la mitad salen de la ciudad en vez de ir a ella
	if t == Vector3.ZERO:
		var ang := randf_range(deg_to_rad(50.0), deg_to_rad(130.0)) * (1.0 if randf() < 0.5 else -1.0)
		if randf() < 0.25:
			ang = randf_range(-PI, PI)
		t = f_h.rotated(u, ang)
		t = t - q * t.dot(q)
	t = t.normalized()
	var eje := q.cross(t).normalized()

	var f := {
		"tipo": tipo, "banda": banda, "q": q, "eje": eje, "tiempo": 0.0,
		"naves": [], "rp": 0.0, "vr": 0.0, "cada_sombra": 0.0,
	}
	var dist_cam := p.distance_to(centro)
	match tipo:
		"convoy":
			f["vel"] = randf_range(110.0, 170.0) if banda == "atmos" else randf_range(160.0, 240.0)
			f["amp"] = 0.0
			f["w"] = 0.0
		"v":
			f["vel"] = randf_range(230.0, 330.0)
			f["amp"] = randf_range(40.0, 90.0)
			f["w"] = randf_range(0.10, 0.16)
		_:
			f["vel"] = randf_range(280.0, 400.0)
			f["amp"] = randf_range(120.0, 200.0)
			f["w"] = randf_range(0.16, 0.24)

	var tramo := TRAMO_ATMOS if banda == "atmos" else TRAMO_ORBITA
	if banda == "atmos":
		var h_cam := dist_cam - _suelo(u)
		f["h"] = clampf(h_cam + randf_range(-80.0, 220.0), ALTURA_MINIMA, 900.0)
		f["rc"] = _suelo(q) + float(f["h"])
	else:
		f["rc"] = maxf(dist_cam + randf_range(-400.0, 500.0), _radio() + 900.0)
	f["theta"] = -tramo / float(f["rc"])
	f["theta_fin"] = tramo / float(f["rc"])
	f["r"] = float(f["rc"])
	if banda == "atmos":
		var d0: Vector3 = q.rotated(eje, float(f["theta"]))
		f["r"] = _suelo(d0) + float(f["h"])
	f["rp"] = float(f["r"])

	# Huecos de la formacion, en metros: x a la derecha, y arriba, z adelante.
	var huecos: Array = [Vector3.ZERO]
	match tipo:
		"convoy":
			var n := randi_range(3, 5)
			for i in range(1, n):
				huecos.append(Vector3(22.0 if i % 2 == 1 else -22.0, randf_range(-4.0, 4.0), -70.0 * i))
		"v":
			var n := randi_range(3, 5)
			for i in range(1, n):
				var k := ceilf(i / 2.0)
				var lado := 1.0 if i % 2 == 1 else -1.0
				huecos.append(Vector3(55.0 * k * lado, -4.0 * k, -45.0 * k))
		_:
			huecos.append(Vector3(40.0, 3.0, -35.0))

	# Cada formacion es de una compañia: la mitad de serie y el resto con
	# una librea de PinturaNave.TRAFICO.
	var librea := {}
	if randf() < 0.5:
		librea = PinturaNave.librea(PinturaNave.TRAFICO.keys().pick_random())
	for i in huecos.size():
		var nave := _nueva_nave(i == 0)
		if not librea.is_empty():
			PinturaNave.pinta(nave["nodo"], librea)
		PinturaNave.pon_matricula(nave["nodo"], "CL-%04d" % randi_range(0, 9999))
		nave["hueco"] = huecos[i]
		nave["fase"] = randf_range(0.0, TAU)
		(f["naves"] as Array).append(nave)
	_formaciones.append(f)


func _mueve(f: Dictionary, delta: float, cam_pos: Vector3) -> bool:
	"""Avanza la formacion. Devuelve false cuando ha terminado su tramo."""
	if not is_instance_valid(_planeta):
		return false
	var centro := _planeta.global_position
	var q: Vector3 = f["q"]
	var eje: Vector3 = f["eje"]
	var vel: float = f["vel"]
	var r: float = f["r"]
	f["tiempo"] = float(f["tiempo"]) + delta
	var tt: float = f["tiempo"]
	f["theta"] = float(f["theta"]) + vel * delta / r
	if float(f["theta"]) > float(f["theta_fin"]):
		return false

	var dir: Vector3 = q.rotated(eje, float(f["theta"]))
	var tangente := eje.cross(dir).normalized()
	var derecha := tangente.cross(dir).normalized()

	# Altura: a radio fijo en orbita; en la atmosfera, sobre el suelo, con
	# la mirada puesta por delante. Sube deprisa y baja despacio.
	var objetivo: float = f["rc"]
	if f["banda"] == "atmos":
		var adelante: Vector3 = q.rotated(eje, float(f["theta"]) + MIRA_ADELANTE / r)
		var suelo := maxf(_suelo(dir), _suelo(adelante))
		var h: float = f["h"]
		for c in _ciudades:
			if dir.dot(c["n"]) > float(c["cos"]):
				h = maxf(h, ALTURA_SOBRE_CIUDAD)
				break
		objetivo = suelo + h
	var k := 1.6 if objetivo > r else 0.4
	r = lerpf(r, objetivo, 1.0 - exp(-k * delta))
	f["r"] = r
	# Velocidad vertical (suavizada) para cabecear al subir y bajar.
	var vr := (r - float(f["rp"])) / maxf(delta, 0.0001)
	f["rp"] = r
	f["vr"] = lerpf(float(f["vr"]), vr, 1.0 - exp(-3.0 * delta))

	# Serpenteo lateral: los convoyes van rectos, las parejas bailan.
	var amp: float = f["amp"]
	var w: float = f["w"]
	var lat := amp * sin(w * tt)
	var lat_v := amp * w * cos(w * tt)
	var lat_a := -amp * w * w * sin(w * tt)

	var lider := centro + dir * r + derecha * lat
	var morro := (tangente * vel + derecha * lat_v + dir * float(f["vr"])).normalized()
	# Alabeo de un viraje coordinado: la vertical se inclina hacia el
	# lado al que se gira.
	var alabeo := clampf(atan(lat_a / GRAVEDAD), -0.8, 0.8)
	var lado_plano := morro.cross(dir).normalized()
	var arriba_plano := lado_plano.cross(morro).normalized()
	var base_plana := Basis(-lado_plano, arriba_plano, morro)

	var mira_sombra := false
	f["cada_sombra"] = float(f["cada_sombra"]) - delta
	if float(f["cada_sombra"]) <= 0.0:
		f["cada_sombra"] = 0.5
		mira_sombra = true

	for nave in f["naves"]:
		var nodo: Node3D = nave["nodo"]
		var fase: float = nave["fase"]
		var hueco: Vector3 = nave["hueco"]
		if f["tipo"] == "pareja" and hueco != Vector3.ZERO:
			# El punto cambia de lado de vez en cuando, cruzando por encima.
			var s := clampf(sin(tt * 0.12 + fase) * 3.0, -1.0, 1.0)
			hueco = Vector3(hueco.x * s, hueco.y + (1.0 - absf(s)) * 18.0, hueco.z)
		# Nadie vuela clavado en su hueco.
		hueco += Vector3(sin(tt * 0.7 + fase) * 3.0, sin(tt * 0.9 + fase * 2.0) * 2.0, sin(tt * 0.5 + fase) * 4.0)
		var pos := lider + base_plana * hueco
		var a := alabeo + sin(tt * 0.8 + fase) * 0.04
		var arriba := (arriba_plano * cos(a) + lado_plano * sin(a))
		arriba = (arriba - morro * arriba.dot(morro)).normalized()
		var lado := arriba.cross(morro).normalized()
		nodo.global_transform = Transform3D(Basis(lado, arriba, morro).orthonormalized(), pos)

		# Penachos con un poco de vida.
		var pulso := 1.0 + sin(tt * 23.0 + fase) * 0.06
		for pe in nave["penachos"]:
			(pe as Node3D).scale = Vector3.ONE * SC.PENACHO_FREELANCER * PENACHO_CRUCERO * pulso
		if nave["luz"] != null:
			(nave["luz"] as OmniLight3D).light_energy = 2.0 + sin(tt * 25.0) * 0.3

		if mira_sombra:
			var sombra := GeometryInstance3D.SHADOW_CASTING_SETTING_ON \
				if pos.distance_to(cam_pos) < SOMBRA_HASTA else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			for m in nave["mallas"]:
				if (m as GeometryInstance3D).cast_shadow != sombra:
					(m as GeometryInstance3D).cast_shadow = sombra
	return true


func _borra(f: Dictionary) -> void:
	for nave in f["naves"]:
		var nodo: Node3D = nave["nodo"]
		if is_instance_valid(nodo):
			remove_child(nodo)
			nodo.queue_free()


func _borra_todas() -> void:
	for f in _formaciones:
		_borra(f)
	_formaciones.clear()


# ------------------------------------------------------------
#  La nave
# ------------------------------------------------------------

func _nueva_nave(lider: bool) -> Dictionary:
	var raiz := Node3D.new()
	raiz.name = "Ambiental"
	add_child(raiz)
	# Medio giro sobre Y: el .glb mira a -Z y el juego, a +Z (igual que
	# ShipController.monta_freelancer, sin la bajada de nave posada).
	var casco := Node3D.new()
	casco.transform = Transform3D(Basis(Vector3(-1, 0, 0), Vector3(0, 1, 0), Vector3(0, 0, -1)), Vector3.ZERO)
	raiz.add_child(casco)
	var mallas: Array = []
	for p in _plantilla:
		var mi := MeshInstance3D.new()
		mi.mesh = p["mesh"]
		mi.name = p["nombre"]
		mi.transform = p["xf"]
		var mats: Array = p["mats"]
		for i in mats.size():
			if mats[i] != null:
				mi.set_surface_override_material(i, mats[i])
		_rango_vista(mi)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		casco.add_child(mi)
		mallas.append(mi)

	var penachos: Array = []
	for donde in SC.TOBERAS_FREELANCER:
		var pe := MeshInstance3D.new()
		pe.mesh = _penacho_malla
		pe.set_surface_override_material(0, _penacho_mat)
		pe.position = donde
		# Como en ShipController._monta_penachos: tumbado 90 grados sobre X
		# para que el cono se estreche hacia la cola.
		pe.rotation_degrees = Vector3(90.0, 0.0, 0.0)
		pe.scale = Vector3.ONE * SC.PENACHO_FREELANCER
		pe.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_rango_vista(pe)
		raiz.add_child(pe)
		penachos.append(pe)

	var luz: OmniLight3D = null
	if lider:
		luz = OmniLight3D.new()
		luz.light_color = Color(0.35, 0.7, 1.0)
		luz.light_energy = 2.0
		luz.omni_range = 60.0
		luz.shadow_enabled = false
		luz.position = Vector3(0.0, 1.55, -18.5)
		luz.distance_fade_enabled = true
		luz.distance_fade_begin = 1500.0
		luz.distance_fade_length = 500.0
		raiz.add_child(luz)
	return {"nodo": raiz, "mallas": mallas, "penachos": penachos, "luz": luz}


func _rango_vista(g: GeometryInstance3D) -> void:
	g.visibility_range_end = ALCANCE_VISTA
	g.visibility_range_end_margin = MARGEN_VISTA
	g.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF


static func _prepara_plantilla() -> bool:
	if _plantilla_lista:
		return not _plantilla.is_empty()
	_plantilla_lista = true

	_penacho_malla = CylinderMesh.new()   # el de Ship.tscn
	_penacho_malla.top_radius = 0.30
	_penacho_malla.bottom_radius = 0.03
	_penacho_malla.height = 1.7
	_penacho_mat = StandardMaterial3D.new()
	_penacho_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_penacho_mat.albedo_color = Color(0.35, 0.75, 1.0, 0.55)
	_penacho_mat.emission_enabled = true
	_penacho_mat.emission = Color(0.15, 0.6, 1.0)
	_penacho_mat.emission_energy_multiplier = 1.8

	if not ResourceLoader.exists(MODELO):
		return false
	var escena := load(MODELO) as PackedScene
	if escena == null:
		return false
	var inst := escena.instantiate() as Node3D
	if inst == null:
		return false
	PinturaNave.aplica(inst)
	_pose_de_vuelo(inst)
	for m in inst.find_children("*", "MeshInstance3D", true, false):
		var mi := m as MeshInstance3D
		if mi.mesh == null:
			continue
		if not (String(mi.name) in MALLAS_CASCO or String(mi.name).begins_with(PREFIJO_COMPUERTAS)):
			continue
		# Transformada relativa a la raiz del .glb.
		var xf := mi.transform
		var padre := mi.get_parent()
		while padre != null and padre != inst:
			if padre is Node3D:
				xf = (padre as Node3D).transform * xf
			padre = padre.get_parent()
		var mats: Array = []
		for i in mi.mesh.get_surface_count():
			mats.append(mi.get_surface_override_material(i))
		_plantilla.append({"mesh": mi.mesh, "xf": xf, "mats": mats, "nombre": String(mi.name)})
	inst.free()
	print("[TraficoAmbiental] plantilla del casco: ", _plantilla.size(), " mallas")
	return not _plantilla.is_empty()


static func _pose_de_vuelo(inst: Node) -> void:
	"""Pone cada pieza animada en el fotograma 0 (rampa y tren cerrados).

	El .glb trae una animacion por objeto, y cada una con pistas de todos:
	solo la suya se mueve. Como en ShipController.fusiona_animacion_tren,
	para cada ruta se toma la pista con mas claves."""
	var mejores := {}
	for ap in inst.find_children("*", "AnimationPlayer", true, false):
		var raiz: Node = (ap as AnimationPlayer).get_node_or_null((ap as AnimationPlayer).root_node)
		if raiz == null:
			continue
		for nombre in (ap as AnimationPlayer).get_animation_list():
			var anim := (ap as AnimationPlayer).get_animation(nombre)
			for t in anim.get_track_count():
				var tipo := anim.track_get_type(t)
				if tipo != Animation.TYPE_POSITION_3D and tipo != Animation.TYPE_ROTATION_3D \
						and tipo != Animation.TYPE_SCALE_3D:
					continue
				var clave := str(anim.track_get_path(t)) + "|" + str(tipo)
				var claves := anim.track_get_key_count(t)
				if claves == 0:
					continue
				if not mejores.has(clave) or claves > int(mejores[clave]["claves"]):
					mejores[clave] = {"anim": anim, "t": t, "tipo": tipo, "claves": claves, "raiz": raiz}
	for clave in mejores:
		var m: Dictionary = mejores[clave]
		var anim: Animation = m["anim"]
		var t: int = m["t"]
		var nodo := (m["raiz"] as Node).get_node_or_null(NodePath(String(anim.track_get_path(t)).get_slice(":", 0))) as Node3D
		if nodo == null:
			continue
		match int(m["tipo"]):
			Animation.TYPE_POSITION_3D:
				nodo.position = anim.position_track_interpolate(t, 0.0)
			Animation.TYPE_ROTATION_3D:
				nodo.quaternion = anim.rotation_track_interpolate(t, 0.0)
			Animation.TYPE_SCALE_3D:
				nodo.scale = anim.scale_track_interpolate(t, 0.0)
