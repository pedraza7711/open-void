extends Node
# ============================================================
#  EL SPEEDER DE LA BODEGA: SACARLO, MONTARLO Y GUARDARLO
#
#  La Freelancer lleva un speeder (Speeder.gd) en el pasillo de la bodega,
#  mirando a la rampa (ShipController.monta_speeder_bodega). A pie junto a
#  la nave posada en un planeta:
#    [J] al pie de la rampa: sale flotando de la bodega, baja la rampa y se
#        posa unos metros detras de la nave.
#    [E] junto a el: montar. Montado, [E] desmonta.
#    [J] con el speeder cerca de la rampa (montado o no): vuelve a subir y
#        se guarda.
#  Al volver a los mandos con el speeder fuera, se recoge solo (el
#  desembarco termina y con el este nodo): no se queda tirado en el
#  planeta.
#
#  PROSPECCION (ProspeccionSpeeder.gd, server/prospeccion.js): montado,
#  [R] es el escaner de superficie (yacimientos, salvamento y cristales);
#  los cristales se recogen pasando al lado y, al guardar el speeder, lo
#  que lleva la parrilla pasa a la bodega de la nave.
#
#  Vive dentro de HangarInterior (el desembarco), que le pasa el piloto a
#  pie y la nave. Los demas jugadores lo ven: se manda su estado al
#  servidor (c_speeder, 10 por segundo) y, montado, tambien la pose a pie
#  en su sitio, para que lo que va por cercania (cajas, almacen) siga al
#  jinete.
# ============================================================

const SPEEDER := preload("res://scripts/Speeder.gd")
const PROSPECCION := preload("res://scripts/ProspeccionSpeeder.gd")
const ESCANER_RECARGA := 4.0

# Recorrido de salida en coordenadas del .glb de la Freelancer (morro a -Z,
# la rampa hacia +Z, tren en y=0): parado en la bodega, se alza, avanza
# hasta el umbral, baja la rampa (umbral y 1,37 en z 17,3; suelo en
# z 23,4) y se aleja de la nave.
const BODEGA := Vector3(0.0, 1.45, 12.6)
const RUTA := [Vector3(0.0, 1.45, 12.6), Vector3(0.0, 1.9, 12.6), Vector3(0.0, 1.9, 17.0),
	Vector3(0.0, 0.45, 23.4), Vector3(0.0, 0.45, 31.0)]
const SEGUNDOS_TRAMO := [0.9, 1.6, 2.0, 1.6]
const ALCANCE_RAMPA := 9.0
const ALCANCE_MONTAR := 3.2
const ALCANCE_GUARDAR := 14.0

var hangar: Node = null
var speeder: Node3D = null
# "guardado", "saliendo", "fuera", "entrando"
var estado := "guardado"
var _t := 0.0
var _ruta: Array = []
var _tiempos: Array = []
var _linea := ""
var prospeccion: Node3D = null
## La pantalla de radar y mapa del speeder (PantallaSpeeder.gd): encendida montado.
var pantalla: Node3D = null
const PANTALLA := preload("res://scripts/PantallaSpeeder.gd")
var _escaner_listo := 0.0


func _ready() -> void:
	name = "GarajeSpeeder"
	prospeccion = PROSPECCION.new()
	prospeccion.garaje = self
	add_child(prospeccion)


func _nave() -> Node3D:
	return hangar.ship_node if hangar and is_instance_valid(hangar.ship_node) else null


func _piloto() -> CharacterBody3D:
	return hangar.fps_pilot if hangar and is_instance_valid(hangar.fps_pilot) else null


func montado() -> bool:
	return is_instance_valid(speeder) and speeder.montado


# A pie, fuera de la nave, sobre un planeta y con una Freelancer.
func _a_pie_fuera() -> bool:
	var nave := _nave()
	var p := _piloto()
	return nave != null and p != null and hangar.is_planetary and not hangar._dentro_de_nave \
		and nave.get("es_freelancer") == true and is_instance_valid(nave.get("nomad_root")) \
		and is_instance_valid(p.get("planet_node"))


func _pie_rampa() -> Vector3:
	var raiz: Node3D = _nave().nomad_root
	return raiz.global_transform * Vector3(0.0, 0.0, 24.0)


# Distancia en horizontal, con la vertical del planeta (la nave puede estar
# posada en una pendiente, y el suelo de detras de la rampa, mucho mas abajo).
func _dist(a: Vector3, b: Vector3) -> float:
	var up: Vector3 = _nave().global_transform.basis.y.normalized()
	var pl = _piloto().get("planet_node") if _piloto() else null
	if pl is Node3D and is_instance_valid(pl):
		up = (b - (pl as Node3D).global_position).normalized()
	var d := a - b
	return (d - up * d.dot(up)).length()


# Texto para la HUD (HangarInterior._update_prompt lo añade al suyo).
func linea() -> String:
	return _linea


func _calcula_linea() -> String:
	if montado():
		var t := tr("🏍  %d km/h   ·   [E] bajarse   ·   [C] cámara   ·   [R] escáner   ·   [Z] escala") % int(absf(speeder.rapidez) * 3.6)
		if prospeccion:
			t += "   ·   " + prospeccion.linea()
		if _dist(speeder.global_position, _pie_rampa()) < ALCANCE_GUARDAR and _a_pie_fuera_montado():
			t += "   ·   [J] guardarlo en la bodega"
		return t
	if not _a_pie_fuera():
		return ""
	var p := _piloto().global_position
	if estado == "guardado" and _dist(p, _pie_rampa()) < ALCANCE_RAMPA:
		if _nave().get("rampa_cerrada") == true:
			return "🏍  Speeder en la bodega · abre la rampa para sacarlo"
		return "🏍  [J] Sacar el speeder de la bodega"
	if estado == "fuera" and is_instance_valid(speeder):
		var cerca := _dist(p, speeder.global_position) < ALCANCE_MONTAR
		var t2 := ""
		if cerca:
			t2 = "🏍  [E] Montar en el speeder"
		if _dist(speeder.global_position, _pie_rampa()) < ALCANCE_GUARDAR \
				and _dist(p, _pie_rampa()) < ALCANCE_GUARDAR:
			t2 += ("   ·   " if t2 != "" else "🏍  ") + tr("[J] Guardar el speeder")
		return t2
	return ""


func _a_pie_fuera_montado() -> bool:
	var nave := _nave()
	return nave != null and nave.get("es_freelancer") == true and is_instance_valid(nave.get("nomad_root")) \
		and nave.get("rampa_cerrada") != true


const INTERVALO_RED := 0.1
var _reloj_red := 0.0
var _avisado_fuera := false


func _process(delta: float) -> void:
	if estado == "saliendo" or estado == "entrando":
		_guia(delta)
	_manda_red(delta)
	var l := _calcula_linea()
	if l != _linea:
		_linea = l
		hangar._update_prompt()
	elif montado():
		_linea = l
		hangar.prompt_label.text = l


func _manda_red(delta: float) -> void:
	var red := get_node_or_null("/root/NetworkManager")
	if red == null:
		return
	_reloj_red -= delta
	if is_instance_valid(speeder):
		if _reloj_red > 0.0:
			return
		_reloj_red = INTERVALO_RED
		red.send_speeder(speeder.estado_red())
		_avisado_fuera = true
		if speeder.montado:
			red.send_foot_pose(speeder.global_position + speeder.arriba * 0.9, speeder.adelante, speeder.arriba)
	elif _avisado_fuera:
		red.send_speeder({})
		_avisado_fuera = false


# [E] del piloto a pie: si esta junto al speeder, monta. Devuelve si lo uso.
func interactua() -> bool:
	if estado != "fuera" or not is_instance_valid(speeder) or montado() or not _a_pie_fuera():
		return false
	if _dist(_piloto().global_position, speeder.global_position) > ALCANCE_MONTAR:
		return false
	_monta()
	return true


func _unhandled_input(evento: InputEvent) -> void:
	if not (evento is InputEventKey and evento.pressed and not evento.echo):
		return
	if evento.keycode == KEY_E and montado():
		_desmonta()
		get_viewport().set_input_as_handled()
	elif evento.keycode == KEY_R and montado():
		_escanea()
		get_viewport().set_input_as_handled()
	elif evento.keycode == KEY_J:
		if estado == "guardado" and _a_pie_fuera() and _nave().get("rampa_cerrada") != true \
				and _dist(_piloto().global_position, _pie_rampa()) < ALCANCE_RAMPA:
			_saca()
			get_viewport().set_input_as_handled()
		elif estado == "fuera" and is_instance_valid(speeder) and _a_pie_fuera_montado() \
				and _dist(speeder.global_position, _pie_rampa()) < ALCANCE_GUARDAR \
				and (montado() or _dist(_piloto().global_position, _pie_rampa()) < ALCANCE_GUARDAR):
			if montado():
				_desmonta()
			_guarda()
			get_viewport().set_input_as_handled()


# ------------------------------------------------------------
#  Sacar y guardar: el recorrido por la rampa
# ------------------------------------------------------------

func _saca() -> void:
	var nave := _nave()
	speeder = SPEEDER.new()
	hangar.add_child(speeder)
	speeder.planeta = _piloto().planet_node
	speeder.piloto = _piloto()
	speeder.nave = nave
	if nave and nave.has_method("librea_efectiva"):
		speeder.pon_pintura(nave.librea_efectiva())
	speeder.guiado = true
	_pon_en_bodega(nave, false)
	var raiz: Node3D = nave.nomad_root
	_ruta = []
	for v in RUTA:
		_ruta.append(raiz.global_transform * v)
	_tiempos = SEGUNDOS_TRAMO.duplicate()
	_t = 0.0
	estado = "saliendo"
	_coloca_guiado(_ruta[0])


func _guarda() -> void:
	var raiz: Node3D = _nave().nomad_root
	# Se alza donde esta, va de culo hasta el pie de la rampa (asi entra
	# mirando a la salida) y hace la salida al reves.
	_ruta = [speeder.global_position, speeder.global_position + speeder.arriba * 0.45]
	var vuelta := RUTA.duplicate()
	vuelta.reverse()
	for v in vuelta:
		_ruta.append(raiz.global_transform * v)
	var tramo := clampf(_ruta[1].distance_to(_ruta[2]) / 6.0, 0.8, 3.0)
	_tiempos = [0.5, tramo, 1.6, 2.0, 1.6, 0.9]
	_desde = speeder.adelante
	_t = 0.0
	speeder.guiado = true
	estado = "entrando"


var _desde := Vector3.FORWARD


func _coloca_guiado(p: Vector3) -> void:
	var raiz: Node3D = _nave().nomad_root
	speeder.arriba = raiz.global_transform.basis.y.normalized()
	speeder.adelante = raiz.global_transform.basis.z.normalized()
	speeder.global_position = p
	speeder._orienta(get_process_delta_time())


func _guia(delta: float) -> void:
	if not is_instance_valid(speeder) or _nave() == null or not is_instance_valid(_nave().nomad_root):
		_termina_guiado()
		return
	_t += delta
	var acumulado := 0.0
	var i := 0
	while i < _tiempos.size() and _t > acumulado + _tiempos[i]:
		acumulado += _tiempos[i]
		i += 1
	if i >= _tiempos.size() or i + 1 >= _ruta.size():
		_termina_guiado()
		return
	var u := smoothstep(0.0, 1.0, (_t - acumulado) / _tiempos[i])
	var p: Vector3 = (_ruta[i] as Vector3).lerp(_ruta[i + 1], u)
	if estado == "entrando" and i <= 1:
		# Alzarse y acercarse a la rampa girando hasta mirar hacia fuera.
		var raiz: Node3D = _nave().nomad_root
		speeder.arriba = speeder.arriba.slerp(raiz.global_transform.basis.y.normalized(), u if i == 1 else 0.0)
		if i == 1:
			speeder.adelante = _desde.slerp(raiz.global_transform.basis.z.normalized(), u).normalized()
		speeder.global_position = p
		speeder._orienta(delta)
		return
	_coloca_guiado(p)


func _termina_guiado() -> void:
	if estado == "saliendo":
		estado = "fuera"
		if is_instance_valid(speeder):
			speeder.coloca(speeder.global_position, speeder.adelante)
			speeder.guiado = false
	elif estado == "entrando":
		estado = "guardado"
		if is_instance_valid(speeder):
			speeder.queue_free()
		speeder = null
		_pon_en_bodega(_nave(), true)
		# Lo que trae la parrilla, a la bodega.
		var red := get_node_or_null("/root/NetworkManager")
		if red and int(red.speeder_carga_total) > 0:
			red.send_speeder_descarga()
	hangar._update_prompt()


func _pon_en_bodega(nave: Node3D, si: bool) -> void:
	if nave == null:
		return
	var m = nave.get("speeder_bodega")
	if m is Node3D and is_instance_valid(m):
		(m as Node3D).visible = si


# ------------------------------------------------------------
#  Montar y desmontar
# ------------------------------------------------------------

func _monta() -> void:
	var p := _piloto()
	p.process_mode = Node.PROCESS_MODE_DISABLED
	p.visible = false
	speeder.monta_jinete()
	# La pantalla de radar y mapa del manillar (y su copia en la HUD).
	if pantalla == null or not is_instance_valid(pantalla):
		pantalla = PANTALLA.new()
		speeder.add_child(pantalla)
		pantalla.monta(speeder, self)
	pantalla.enciende(true)
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	hangar._update_prompt()


func _desmonta() -> void:
	var p := _piloto()
	speeder.desmonta_jinete()
	if pantalla != null and is_instance_valid(pantalla):
		pantalla.enciende(false)
	if p == null:
		return
	var pos: Vector3 = speeder.punto_bajada()
	if is_instance_valid(speeder.planeta):
		var c: Vector3 = speeder.planeta.global_position
		var dir := (pos - c).normalized()
		pos = c + dir * (speeder.suelo(dir) + 0.1)
	p.global_position = pos
	p.velocity = Vector3.ZERO
	p.up_direction = speeder.arriba
	p.process_mode = Node.PROCESS_MODE_INHERIT
	p.visible = true
	if p.has_method("setup_orientation"):
		p.setup_orientation(speeder.arriba, pos, pos + speeder.adelante * 5.0)
	if p.get("camera") is Camera3D:
		(p.camera as Camera3D).make_current()
	hangar._update_prompt()


# El escaner de superficie del speeder: lo que diria el de la nave (el
# yacimiento y el incidente de salvamento mas cercanos) mas los cristales.
func _escanea() -> void:
	var ahora := Time.get_ticks_msec() / 1000.0
	var main: Node = hangar.main_manager if hangar else null
	if main == null:
		return
	if ahora < _escaner_listo:
		main.avisa(tr("📡 Escáner del speeder recargando: %ds") % int(ceil(_escaner_listo - ahora)))
		return
	_escaner_listo = ahora + ESCANER_RECARGA
	var partes: Array = []
	var det = main.get("detector_yacimientos")
	if det:
		partes.append(det.escaneo())
	var salv = main.get("salvamento")
	if salv:
		partes.append(salv.escaneo())
	if prospeccion:
		partes.append(prospeccion.escaneo())
	partes = partes.filter(func(t): return str(t) != "")
	if partes.is_empty():
		partes = ["📡 Nada a la vista del escáner de superficie"]
	for t in partes:
		main.avisa(t)
	var noticias = main.get("noticias")
	if noticias:
		for t in partes:
			noticias.anuncia(t)


func _exit_tree() -> void:
	# Se acaba el desembarco (vuelta a los mandos): el speeder vuelve a la
	# bodega.
	if is_instance_valid(speeder):
		speeder.queue_free()
	if _avisado_fuera:
		var red := get_node_or_null("/root/NetworkManager")
		if red:
			red.send_speeder({})
	_pon_en_bodega(_nave(), true)
