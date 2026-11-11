extends "res://scripts/PeatonesAmbiente.gd"

# ============================================================
#  SPEEDERS DE AMBIENTE
#
#  De vez en cuando pasa alguien en speeder cerca del jugador, a media
#  velocidad (85-110 km/h; el S-03 da 200), cuando la camara esta a ras de
#  suelo en campo abierto. Como los peatones (de los que hereda el planeta,
#  los sitios, la ropa precargada y el campo libre), es SOLO VISUAL y solo
#  del cliente.
#
#  El vehiculo es Speeder.gd en modo `remoto` (el mismo que pinta el de otro
#  jugador): modelo, jinete, aletas, polvo y zumbido; aqui solo se le da la
#  posicion y los angulos.
#
#  LA RUTA es un arco suave (curvatura al azar) que pasa a S_PASA de la
#  camara, desde S_APARECE antes hasta S_SIGUE despues: sin agua, sin
#  cuestas bruscas y lejos de ciudades, casas, puestos y naves posadas.
#  Va en coordenadas del planeta. Por el camino esquiva los arboles, las
#  rocas (PlanetSurface.obstaculos_cerca) y al propio jugador, apartandose
#  de lado y volviendo luego a su linea.
#
#  Se apaga con los peatones (F10): Engine.get_meta("peatones_ambiente").
# ============================================================

const SPEEDER := preload("res://scripts/Speeder.gd")

const S_ESPERA := Vector2(20.0, 45.0)
const S_ESPERA_PRIMERA := Vector2(8.0, 16.0)
const S_PROBABILIDAD := 0.5
const S_MAX := 2
const S_VELOCIDAD := Vector2(24.0, 31.0)    # m/s: 85-110 km/h
# Lo cerca que pasa de la camara (m, de lado).
const S_PASA := Vector2(12.0, 35.0)
const S_APARECE := Vector2(320.0, 400.0)
const S_SIGUE := Vector2(320.0, 420.0)
const S_BORRA := 450.0
const S_PASO := 10.0                       # m entre puntos de la ruta
const S_CURVA := 0.0012                    # rad por metro, como mucho
const S_CUESTA := 5.0                      # m de desnivel entre dos puntos
# Esquiva: lo que mira por delante, la holgura y lo mas que se aparta.
const S_MIRA := 45.0
const S_HOLGURA := 1.8
const S_APARTE_MAX := 10.0
const S_LATERAL := 6.0                     # m/s de lado, como mucho

var _speeders: Array = []
var _s_espera := 0.0
var _s_debe := false
# El glb del speeder se carga en segundo plano: el primero no da tiron.
var _modelo: Resource = null


func _ready() -> void:
	super()
	_s_espera = randf_range(S_ESPERA_PRIMERA.x, S_ESPERA_PRIMERA.y)
	ResourceLoader.load_threaded_request(SPEEDER.MODELO)


func _process(delta: float) -> void:
	if not bool(Engine.get_meta("peatones_ambiente", true)):
		_borra_speeders()
		return
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	_atiende_precarga()

	_busca_en -= delta
	if _busca_en <= 0.0 or not is_instance_valid(_planeta):
		_busca_en = 0.5
		var nuevo := _planeta_cercano(cam.global_position)
		if nuevo != _planeta:
			_borra_speeders()
			_planeta = nuevo
			_lee_sitios()
	if not is_instance_valid(_planeta):
		return

	if _modelo == null and ResourceLoader.load_threaded_get_status(SPEEDER.MODELO) == ResourceLoader.THREAD_LOAD_LOADED:
		_modelo = ResourceLoader.load_threaded_get(SPEEDER.MODELO)
	if _a_ras(cam.global_position) and _modelo != null:
		_pide_pool()
		_s_espera -= delta
		if _s_espera <= 0.0:
			_s_espera = randf_range(S_ESPERA.x, S_ESPERA.y)
			# La tirada se hace una vez: si toca y no hay ruta, se reintenta pronto.
			if _s_debe or randf() < Ajustes.f("speeders_npc_prob", S_PROBABILIDAD):
				_s_debe = false
				if _speeders.size() < Ajustes.i("speeders_npc_max", S_MAX) and not _crea_speeder(cam):
					_s_debe = true
					_s_espera = 2.0

	var i := _speeders.size() - 1
	while i >= 0:
		var g: Dictionary = _speeders[i]
		if not _mueve_speeder(g, delta, cam):
			_borra_speeder(g)
			_speeders.remove_at(i)
		i -= 1


## Para los bancos: uno ya.
func fuerza_speeder(atuendo: String = "") -> bool:
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return false
	if not is_instance_valid(_planeta):
		_planeta = _planeta_cercano(cam.global_position)
		_lee_sitios()
	if not is_instance_valid(_planeta):
		return false
	return _crea_speeder(cam, atuendo)


func num_speeders() -> int:
	return _speeders.size()


func speeders() -> Array:
	var out: Array = []
	for g in _speeders:
		out.append(g["sp"])
	return out


# ------------------------------------------------------------
#  Ruta
# ------------------------------------------------------------

func _crea_speeder(cam: Camera3D, atuendo: String = "") -> bool:
	if not _ciudad_en(_a_local(cam.global_position)).is_empty():
		return false
	var atuendos := _elige_atuendos(1, atuendo)
	if atuendos.is_empty():
		return false
	var ruta := {}
	for intento in 12:
		ruta = _ruta_speeder(cam, intento < 8)
		if not ruta.is_empty():
			break
	if ruta.is_empty():
		return false
	var sp = SPEEDER.new()
	sp.remoto = true
	sp.add_to_group("speeder_ambiente")
	sp.top_level = true
	sp.planeta = _planeta
	add_child(sp)
	sp.name = "SpeederAmbiente"
	sp._patas = 0.0
	sp._patas_red = 0.0
	sp.pon_jinete(true, atuendos[0])
	ruta["sp"] = sp
	ruta["s"] = 0.0
	ruta["vel"] = randf_range(S_VELOCIDAD.x, S_VELOCIDAD.y)
	ruta["off"] = 0.0
	ruta["off_v"] = 0.0
	ruta["h"] = NAN
	ruta["obst"] = []
	ruta["reloj"] = 0.0
	ruta["visto"] = false
	ruta["vida"] = 0.0
	_speeders.append(ruta)
	_mueve_speeder(ruta, 0.0, cam)
	return true


func _ruta_speeder(cam: Camera3D, fuera_de_vista: bool) -> Dictionary:
	var centro := _planeta.global_position
	var cam_pos := cam.global_position
	var up := (cam_pos - centro).normalized()
	var f := -cam.global_transform.basis.z
	f = f - up * f.dot(up)
	# Casi siempre por delante de la camara, para que se vea pasar.
	if f.length_squared() < 0.0001 or randf() < 0.3:
		f = up.cross(Vector3.RIGHT if absf(up.x) < 0.9 else Vector3.FORWARD).rotated(up, randf_range(-PI, PI))
	f = f.normalized()
	var paso := cam_pos + f * randf_range(S_PASA.x, S_PASA.y)
	var t := f.rotated(up, randf_range(deg_to_rad(55.0), deg_to_rad(125.0)) * (1.0 if randf() < 0.5 else -1.0))
	var k := randf_range(-S_CURVA, S_CURVA)
	var atras := _arco(paso, t, k, -1.0, randf_range(S_APARECE.x, S_APARECE.y))
	var adelante := _arco(paso, t, k, 1.0, randf_range(S_SIGUE.x, S_SIGUE.y))
	atras.reverse()
	var puntos: Array = atras + [paso] + adelante
	var ini: Vector3 = puntos[0]
	if ini.distance_to(cam_pos) < S_APARECE.x - 70.0:
		return {}
	if fuera_de_vista and cam.is_position_in_frustum(ini):
		return {}
	# Que se pueda ir por ahi: ni agua, ni muros, ni nada construido.
	var h_ant := NAN
	var locales: Array = []
	for p in puntos:
		var n := _a_local(p).normalized()
		var h := _suelo_campo(n)
		if h <= _radio_mar() + 0.5:
			return {}
		if not is_nan(h_ant) and absf(h - h_ant) > S_CUESTA:
			return {}
		h_ant = h
		if not _campo_libre(n, centro + (p - centro).normalized() * h):
			return {}
		locales.append(n * h)
	return _ruta_de(locales, [], {"modo": "speeder", "ciudad": {}, "carril": 0.0})


func _arco(desde: Vector3, t: Vector3, k: float, signo: float, largo: float) -> Array:
	"""Puntos cada S_PASO desde `desde`, con el rumbo `t` girando k rad por
	metro (hacia atras si signo < 0), siempre tangentes al planeta."""
	var centro := _planeta.global_position
	var r0 := (desde - centro).length()
	var out: Array = []
	var p := desde
	var h := t
	var d := 0.0
	while d < largo:
		var u := (p - centro).normalized()
		h = (h - u * h.dot(u)).normalized().rotated(u, k * S_PASO * signo)
		p = centro + ((p + h * S_PASO * signo) - centro).normalized() * r0
		out.append(p)
		d += S_PASO
	return out


# ------------------------------------------------------------
#  Movimiento
# ------------------------------------------------------------

func _mueve_speeder(g: Dictionary, delta: float, cam: Camera3D) -> bool:
	var sp = g["sp"]
	if not is_instance_valid(_planeta) or not is_instance_valid(sp):
		return false
	var vel: float = g["vel"]
	g["s"] = float(g["s"]) + vel * delta
	var s: float = g["s"]
	var total: float = g["total"]
	if s >= total:
		return false
	# Todo en coordenadas del planeta.
	var p_l: Vector3 = _muestra(g, s)[0]
	var p_del: Vector3 = _muestra(g, minf(s + 8.0, total))[0]
	var p_atr: Vector3 = _muestra(g, maxf(s - 8.0, 0.0))[0]
	var up_l := p_l.normalized()
	var dir_l := p_del - p_atr
	dir_l = (dir_l - up_l * dir_l.dot(up_l)).normalized()
	var der_l := dir_l.cross(up_l).normalized()

	_esquiva_speeder(g, p_l, dir_l, der_l, _a_local(cam.global_position), delta)
	var off: float = g["off"]
	var q_l := p_l + der_l * off
	var n_l := q_l.normalized()
	var objetivo := _suelo_campo(n_l) + SPEEDER.LEVITA
	var h: float = g["h"]
	if is_nan(h) or delta <= 0.0:
		h = objetivo
	else:
		# Sube y baja con el relieve, suave; nunca se mete en el suelo.
		h = maxf(lerpf(h, objetivo, 1.0 - exp(-8.0 * delta)), objetivo - 0.05)
	g["h"] = h

	var base := _planeta.global_transform.basis
	var arriba := (base * n_l).normalized()
	var ade_l := dir_l + der_l * (float(g["off_v"]) / maxf(vel, 1.0))
	var ade := base * ade_l
	ade = (ade - arriba * ade.dot(arriba)).normalized()
	var antes: Vector3 = sp.adelante
	sp.global_position = _a_mundo(n_l * h)
	sp.arriba = arriba
	sp.adelante = ade
	sp.rapidez = vel
	if delta > 0.0:
		var giro_real := antes.signed_angle_to(ade, arriba) / delta
		var k := 1.0 - exp(-4.0 * delta)
		sp._giro = lerpf(sp._giro, clampf(giro_real / SPEEDER.GIRO_RAPIDO, -1.0, 1.0), k)
		sp._alabeo = lerpf(sp._alabeo, -clampf(giro_real / 1.2, -1.0, 1.0) * SPEEDER.ALABEO_MAX * clampf(vel / 30.0, 0.0, 1.0), k)
		var frente := _suelo_campo((q_l + dir_l * 2.2).normalized())
		var detras := _suelo_campo((q_l - dir_l * 1.8).normalized())
		sp._cabeceo = lerpf(sp._cabeceo, clampf(atan2(frente - detras, 4.0), -0.6, 0.6), 1.0 - exp(-5.0 * delta))

	# Se borra lejos, una vez ha pasado (o si se queda colgado mucho rato).
	var d := (sp.global_position as Vector3).distance_to(cam.global_position)
	if d < S_BORRA - 60.0:
		g["visto"] = true
	g["vida"] = float(g["vida"]) + delta
	if d > S_BORRA * 2.0:
		return false
	if d > S_BORRA and (bool(g["visto"]) or float(g["vida"]) > 60.0):
		return false
	return true


func _esquiva_speeder(g: Dictionary, p_l: Vector3, dir_l: Vector3, der_l: Vector3, cam_l: Vector3, delta: float) -> void:
	"""Mueve `off` (metros a la derecha de la ruta) para librar lo que haya
	delante en su linea: arboles, rocas y el jugador."""
	g["reloj"] = float(g["reloj"]) - delta
	if float(g["reloj"]) <= 0.0:
		g["reloj"] = 0.25
		var lista: Array = []
		var ps = _planeta.get("planet_surface")
		if ps is Node3D and is_instance_valid(ps) and ps.has_method("obstaculos_cerca"):
			var xf: Transform3D = (ps as Node3D).global_transform
			var centro_w := _a_mundo(p_l + dir_l * S_MIRA * 0.5)
			for o in ps.obstaculos_cerca(xf.affine_inverse() * centro_w, S_MIRA * 0.6 + 10.0):
				lista.append([_a_local(xf * (o[0] as Vector3)), float(o[1])])
		g["obst"] = lista
	var obst: Array = (g["obst"] as Array) + [[cam_l, 4.0]]
	# Por orden de cercania a lo largo de la ruta.
	var delante: Array = []
	for o in obst:
		var dd: Vector3 = (o[0] as Vector3) - p_l
		var a := dd.dot(dir_l)
		if a > -3.0 and a < S_MIRA:
			delante.append([a, dd.dot(der_l), float(o[1]) + S_HOLGURA])
	delante.sort_custom(func(x, y): return x[0] < y[0])
	var off: float = g["off"]
	var quiere := 0.0
	for o in delante:
		var l: float = o[1]
		var libra: float = o[2]
		if absf(l - quiere) < libra:
			quiere = l - libra if off <= l else l + libra
	quiere = clampf(quiere, -S_APARTE_MAX, S_APARTE_MAX)
	var v_quiere := clampf((quiere - off) * 2.5, -S_LATERAL, S_LATERAL)
	g["off_v"] = lerpf(float(g["off_v"]), v_quiere, 1.0 - exp(-6.0 * delta))
	g["off"] = off + float(g["off_v"]) * delta


func _borra_speeder(g: Dictionary) -> void:
	var sp = g["sp"]
	if is_instance_valid(sp):
		remove_child(sp)
		sp.queue_free()


func _borra_speeders() -> void:
	for g in _speeders:
		_borra_speeder(g)
	_speeders.clear()
