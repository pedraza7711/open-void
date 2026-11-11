extends SceneTree

# EL PILOTO SENTADO, EN EL JUEGO REAL (con ventana)
#
#     SCRIPT=piloto_sentado_real VENTANA=1 FOTOS=<dir> node server/tests/carga_cliente_real.js
#
# Se sienta como un jugador (E junto al asiento) y comprueba que en la
# cabina de la Freelancer hay un cuerpo (PilotoSentado.gd): sin cabeza en
# primera persona, con ella desde fuera, manos en las palancas y palancas
# que se mueven con los mandos. Fotos:
#   01_cabina        la vista de siempre, al frente
#   02_abajo         mirando abajo: piernas, brazos, manos en las palancas
#   03_mano_der      mirando la mano derecha
#   04_alabeo        mirando abajo con A pulsada (alabeo a la izquierda)
#   05_asiento       el ojo adelantado con las flechas: el tronco se inclina
#   07_pulsa         la mano izquierda pulsando LUCES CABINA en la placa lateral
#   06_fuera         vista de persecucion de cerca: el piloto tras el cristal

const MANDOS := preload("res://tests/_a_los_mandos.gd")

var fallos := 0
var _red: Node
var _main: Node
var _nave: Node3D
var _cam: Camera3D


func comprueba(n: String, c: bool, d: String = "") -> void:
	if not c:
		fallos += 1
	print("  ", "OK  " if c else "MAL ", " ", n, "   ", d)


func _initialize() -> void:
	get_root().size = Vector2i(1600, 900)
	create_timer(240.0).timeout.connect(func():
		print("  MAL  el banco no termino en 240 s")
		quit(1))
	_arranca.call_deferred()


func _espera(cond: Callable, seg: float) -> bool:
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < seg * 1000.0:
		if cond.call():
			return true
		await process_frame
	return cond.call()


func _dura(seg: float) -> void:
	await _espera(func(): return false, seg)


# Mira hacia (guinada, cabeceo) en radianes, sosteniendolo: la camara
# devuelve la vista al frente sola si nadie la sujeta.
func _mira(guinada: float, cabeceo: float, seg: float) -> void:
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < seg * 1000.0:
		_cam.set("_look_yaw", guinada)
		_cam.set("_look_pitch", cabeceo)
		await process_frame


func _tecla(k: Key, pulsada: bool) -> void:
	var e := InputEventKey.new()
	e.keycode = k
	e.physical_keycode = k
	e.pressed = pulsada
	Input.parse_input_event(e)


func _foto(nombre: String) -> void:
	var dir := OS.get_environment("FOTOS")
	if dir == "" or DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	get_root().get_texture().get_image().save_png(dir.path_join(nombre + ".png"))


func _fin() -> void:
	print("")
	print("TODO CORRECTO" if fallos == 0 else "%d FALLOS" % fallos)
	quit(0 if fallos == 0 else 1)


func _cabeza_oculta(p) -> bool:
	return p._cara != null and (p._cara as GeometryInstance3D).cast_shadow \
		== GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY


# Distancia de la camara a los ojos del piloto (PilotoSentado.ojos: los
# calcula el modificador antes de encoger el cuello en primera persona).
func _ojos_a_camara(p) -> float:
	await _dura(0.2)
	return p.to_global(p.ojos).distance_to(_cam.global_position)


func _arranca() -> void:
	_red = get_root().get_node("NetworkManager")
	_main = (load("res://scenes/Main.tscn") as PackedScene).instantiate()
	get_root().add_child(_main)
	await _dura(0.5)
	if not _red.is_connected_to_host:
		_red.socket.connect_to_url(_red.server_url)
	comprueba("conecta", await _espera(func(): return _red.is_connected_to_host, 20.0))
	_red.send_json({"type": "c_auth", "name": "PilotoCarga", "password": "BancoIFCS123"})
	var lista := await _espera(func():
		var n = _main.get("local_ship_node")
		return n != null and n.prediccion.activa, 25.0)
	_nave = _main.get("local_ship_node")
	comprueba("la nave aparece", lista)
	if not lista:
		_fin()
		return
	_cam = _main.get("camera")

	var dentro := await _espera(func():
		var h = _main.get("current_hangar_node")
		return h != null and bool(h._dentro_de_nave), 10.0)
	await _dura(0.5)
	var p = _nave.get("piloto_sentado")
	comprueba("de pie dentro, el asiento esta vacio", dentro and (p == null or not p.visible))
	comprueba("se sienta a los mandos", await MANDOS.sienta(self, _main))
	comprueba("y aparece sentado", await _espera(func():
		var q = _nave.get("piloto_sentado")
		return q != null and q.visible and q._esq != null, 10.0))
	p = _nave.get("piloto_sentado")
	if p == null:
		_fin()
		return
	if not _cam.cockpit_mode:
		_cam.pon_vista_cabina(true)
	await _dura(1.5)
	comprueba("en cabina: primera persona y sin cabeza", p.primera_persona and _cabeza_oculta(p))
	await _foto("01_cabina")

	await _mira(0.0, -1.0, 1.2)
	await _foto("02_abajo")
	await _mira(-0.75, -0.8, 1.2)
	await _foto("03_mano_der")

	var base: Transform3D = p.palanca_der.transform
	_tecla(KEY_A, true)
	await _mira(0.0, -1.0, 1.0)
	await _foto("04_alabeo")
	var girada: Transform3D = p.palanca_der.transform
	comprueba("con A la palanca derecha se inclina", base.basis.y.angle_to(girada.basis.y) > deg_to_rad(8.0),
		"%.1f grados" % rad_to_deg(base.basis.y.angle_to(girada.basis.y)))
	# La pose con los modificadores solo se puede leer al terminar de
	# aplicarlos (skeleton_updated); despues el esqueleto vuelve a la toma.
	var mano := [Vector3.INF, Vector3.INF]
	var lee := func():
		mano[0] = p._esq.global_transform * p._esq.get_bone_global_pose(p._esq.find_bone("RightHand")).origin
		mano[1] = p.palanca_der.global_transform * Vector3(0, 0.12, 0)
	p._esq.skeleton_updated.connect(lee)
	await _dura(0.2)
	p._esq.skeleton_updated.disconnect(lee)
	_tecla(KEY_A, false)
	comprueba("  y la mano va con ella", mano[0].distance_to(mano[1]) < 0.12, "%.3f m" % mano[0].distance_to(mano[1]))

	# LA CAMARA EN LOS OJOS. A cero, y con el asiento acomodado con las
	# flechas (arriba y adelante): el asiento, el piloto y las palancas se
	# mueven con la camara, y sus ojos siguen donde ella.
	await _mira(0.0, 0.0, 1.0)
	var lejos := await _ojos_a_camara(p)
	comprueba("con el asiento como estaba guardado, la camara esta en sus ojos", lejos < 0.04, "%.3f m" % lejos)
	var asiento_antes: Vector3 = p.asiento.global_position
	# Por mueve_asiento() y no fijando el valor: asi se aplican los topes.
	for i in 90:
		_cam.mueve_asiento(1.0 / 60.0, Vector3(0.0, 1.0, 1.0))
		await process_frame
	await _mira(0.0, 0.0, 0.6)
	var movido: float = p.asiento.global_position.distance_to(asiento_antes)
	comprueba("las flechas mueven el asiento de verdad", movido > 0.15, "%.3f m" % movido)
	comprueba("  hasta el tope de la Freelancer (no se mete en el pedestal)", _cam._asiento.z <= 0.1801,
		str(_cam._asiento))
	lejos = await _ojos_a_camara(p)
	comprueba("  y la camara sigue en sus ojos", lejos < 0.04, "%.3f m" % lejos)
	await _mira(0.0, -0.9, 1.0)
	await _foto("05_asiento")
	_cam.set("_asiento", Vector3.ZERO)
	await _dura(0.3)

	# PULSAR CON LA MANO: el mismo camino que la tecla o el clic
	# (accion_cabina). Las luces de cabina: no cambian nada del vuelo.
	var luces_antes = _nave.estado_cabina().get("luces_cabina")
	_nave.accion_cabina("luces_cabina")
	comprueba("al pulsar un boton, la mano va", p.pulsando())
	var boton: Node3D = null
	for b in _nave._consola.find_children("Boton_*", "Node3D", false, false):
		if str(b.get_meta("boton_cabina", "")) == "luces_cabina":
			boton = b
	var punta := [INF]
	var lee_punta := func():
		var e: Skeleton3D = p._esq
		# La yema: la falange distal prolongada (su hueso nace en el nudillo).
		var dis: Vector3 = e.get_bone_global_pose(e.find_bone("LeftIndexDistal")).origin
		var med: Vector3 = e.get_bone_global_pose(e.find_bone("LeftIndexIntermediate")).origin
		var tip: Vector3 = e.global_transform * (dis + (dis - med) * 0.8)
		punta[0] = minf(punta[0], tip.distance_to(boton.global_position))
	p._esq.skeleton_updated.connect(lee_punta)
	await _mira(0.95, -0.75, p.PULSA_IDA + p.PULSA_TOQUE * 0.5)
	await _foto("07_pulsa")
	await _dura(0.6)
	p._esq.skeleton_updated.disconnect(lee_punta)
	comprueba("  y el dedo llega a la tecla", punta[0] < 0.035, "%.3f m" % punta[0])
	comprueba("  y vuelve a la palanca", not p.pulsando())
	comprueba("  la accion se hizo (luces de cabina cambiadas)",
		_nave.estado_cabina().get("luces_cabina") != luces_antes)
	_nave.accion_cabina("luces_cabina")
	await _dura(0.8)

	_cam.pon_vista_cabina(false)
	var antes: float = _cam.distance
	_cam.distance = 16.0
	await _mira(2.6, -0.25, 2.0)
	comprueba("desde fuera tiene cabeza", not p.primera_persona and not _cabeza_oculta(p))
	await _foto("06_fuera")
	_cam.distance = antes
	_fin()
