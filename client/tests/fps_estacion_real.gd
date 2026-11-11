extends SceneTree

# EL FPS DENTRO DE UNA ESTACION ABANDONADA, EN EL JUEGO DE VERDAD
#
#     ESTACION=1 NIVEL=1 SEMILLA=99 NAVES_TEST_SIN_ENEMIGOS=1 SCRIPT=fps_estacion_real VENTANA=1 \
#         FOTOS=<dir> node server/tests/carga_cliente_real.js
#
# Entra con [H] y mira el arma del piloto (la pistola del kit inicial): que
# hay FPS con brazos y no la malla suelta de antes, que los brazos llevan la
# ropa del atuendo, que apuntar centra la mira, que disparar y recargar
# animan, y que pegado a una pared el arma se recoge en vez de atravesarla.

var fallos := 0
var _red: Node
var _main: Node


func comprueba(n: String, c: bool, d: String = "") -> void:
	if not c:
		fallos += 1
	print("  ", "OK  " if c else "MAL ", " ", n, "   ", d)


func _initialize() -> void:
	get_root().size = Vector2i(1600, 900)
	create_timer(200.0).timeout.connect(func():
		print("  MAL  el banco no termino en 200 s")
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


func _foto(nombre: String) -> void:
	var dir := OS.get_environment("FOTOS")
	if dir == "":
		return
	await RenderingServer.frame_post_draw
	get_root().get_texture().get_image().save_png(dir.path_join(nombre + ".png"))


func _toque(k: Key) -> void:
	var e := InputEventKey.new()
	e.keycode = k
	e.physical_keycode = k
	e.pressed = true
	Input.parse_input_event(e)
	await process_frame
	await process_frame
	e = e.duplicate()
	e.pressed = false
	Input.parse_input_event(e)
	await process_frame


func _boton_derecho(pulsado: bool) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_RIGHT
	e.pressed = pulsado
	Input.parse_input_event(e)


func _arranca() -> void:
	_red = get_root().get_node("NetworkManager")
	_main = (load("res://scenes/Main.tscn") as PackedScene).instantiate()
	get_root().add_child(_main)
	await _dura(0.5)
	if not _red.is_connected_to_host:
		_red.socket.connect_to_url(_red.server_url)
	await _espera(func(): return _red.is_connected_to_host, 20.0)
	_red.send_json({"type": "c_auth", "name": "PilotoCarga", "password": "BancoIFCS123"})
	await _espera(func():
		var n = _main.get("local_ship_node")
		return n != null and n.prediccion.activa, 25.0)
	await _espera(func(): return _main.estacion_cercana() != null, 10.0)
	await _dura(1.0)
	await _toque(KEY_H)
	var dentro := await _espera(func(): return _main.estacion_sesion != null, 6.0)
	comprueba("entra en la estacion", dentro)
	if not dentro:
		quit(1)
		return
	var ses: Node = _main.estacion_sesion
	var arma: Node3D = ses.arma
	await _espera(func(): return arma.arma != "", 6.0)
	comprueba("lleva arma", arma.arma != "", arma.arma)
	comprueba("el arma se ve con el FPS (brazos), no la malla suelta", arma.vm != null and arma._malla == null)
	var vm: Node3D = arma.vm
	await _espera(func(): return vm._ropa.size() > 0, 6.0)
	comprueba("los brazos llevan ropa del atuendo", vm._ropa.size() > 0, "%d mallas: %s" % [vm._ropa.size(),
		", ".join(vm._ropa.map(func(m): return String(m.name)))])
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	ses.piloto.is_mouse_captured = true
	await _dura(1.2)
	await _foto("fps_00_reposo")
	_boton_derecho(true)
	await _dura(0.6)
	comprueba("con el boton derecho apunta", vm.apuntando and vm._ads > 0.9)
	await _foto("fps_01_apuntando")
	if arma.cargador == 0:
		arma.recarga()
		await _dura(float(arma.ficha.get("recarga", 1.4)) + 0.6)
	var c0: int = arma.cargador
	arma._ultimo = -10.0
	arma.dispara()
	await _dura(0.03)
	await _foto("fps_02_disparo_apuntando")
	_boton_derecho(false)
	await _dura(0.6)
	arma._ultimo = -10.0
	arma.dispara()
	await _dura(0.05)
	await _foto("fps_03_disparo_cadera")
	comprueba("disparar gasta", arma.cargador < c0, "%d -> %d" % [c0, arma.cargador])
	await _dura(0.5)
	arma.recarga()
	await _dura(float(arma.ficha.get("recarga", 1.4)) * 0.55)
	await _foto("fps_04_recarga")
	await _dura(1.5)
	# Pegado a una pared: se busca la mas cercana y se mira de frente a 0,35 m
	var p: CharacterBody3D = ses.piloto
	var est: Node3D = ses.estacion
	var mejor := INF
	var punto := Vector3.ZERO
	var normal := Vector3.ZERO
	var o: Vector3 = p.camera.global_position
	for k in range(16):
		var ang := TAU * k / 16.0
		var d := Vector3(cos(ang), 0, sin(ang))
		var q := PhysicsRayQueryParameters3D.create(o, o + d * 6.0, int(est.CAPA))
		var r := p.get_world_3d().direct_space_state.intersect_ray(q)
		if not r.is_empty() and o.distance_to(r["position"]) < mejor:
			mejor = o.distance_to(r["position"])
			punto = r["position"]
			normal = r["normal"]
	if mejor < INF:
		var pie := punto + normal * 0.45
		pie.y = p.global_position.y
		p.setup_orientation(Vector3.UP, pie, punto + Vector3(0, p.global_position.y - punto.y, 0))
		p.pitch = 0.0
		p._update_rotations()
		await _dura(1.0)
		comprueba("pegado a la pared, el arma se recoge", vm._pegado > 0.5, "%.2f" % vm._pegado)
		await _foto("fps_05_pared")
	# Correr
	p.usar_mando = true
	print("")
	print("TODO CORRECTO" if fallos == 0 else "%d FALLOS" % fallos)
	quit(0 if fallos == 0 else 1)
