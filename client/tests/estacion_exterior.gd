extends SceneTree

# LA ESTACION ABANDONADA VISTA DESDE FUERA (con ventana)
#
#     ESTACION=1 NIVEL=2 SCRIPT=estacion_exterior VENTANA=1 FOTOS=<dir> \
#         node server/tests/carga_cliente_real.js
#
# La refineria (assets/estacion_refineria.glb) apagada y a la deriva donde
# esta el evento: fotos desde tres sitios con una camara propia, que el
# modelo este montado y la nave del piloto no, y que se sigue entrando con H.

var fallos := 0
var _red: Node
var _main: Node


func comprueba(n: String, c: bool, d: String = "") -> void:
	if not c:
		fallos += 1
	print("  ", "OK  " if c else "MAL ", " ", n, "   ", d)


func _initialize() -> void:
	get_root().size = Vector2i(1600, 900)
	create_timer(120.0).timeout.connect(func():
		print("  MAL  el banco no termino en 120 s")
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
	if dir == "" or DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	get_root().get_texture().get_image().save_png(dir.path_join(nombre + ".png"))


func _toque(k: Key) -> void:
	for pulsada in [true, false]:
		var e := InputEventKey.new()
		e.keycode = k
		e.physical_keycode = k
		e.pressed = pulsada
		Input.parse_input_event(e)
		await process_frame
		await process_frame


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
		return n != null and n.prediccion.activa and _main.estacion_cercana() != null, 25.0)
	comprueba("la nave aparece junto a la estacion", lista)
	if not lista:
		_fin()
		return
	var est: Node3D = _main.estacion_cercana()
	await _dura(1.5)
	var ext := est.find_child("EstacionAbandonadaExterior", true, false)
	comprueba("la estacion abandonada es la refineria", ext != null and ext.get_child_count() > 0)
	var visibles := 0
	for mi in est.find_children("*", "MeshInstance3D", true, false):
		if mi.is_visible_in_tree() and not (ext and ext.is_ancestor_of(mi)):
			visibles += 1
	comprueba("  y no se ve la nave de antes", visibles == 0, "%d mallas de fuera del modelo" % visibles)

	# Tres vistas con una camara propia (la del juego sigue siendo la de la nave).
	var cam := Camera3D.new()
	cam.far = 20000.0
	get_root().add_child(cam)
	var centro: Vector3 = est.global_position
	var n := 1
	for desde in [Vector3(260, 60, 220), Vector3(-170, -40, 120), Vector3(90, 150, -140)]:
		cam.global_position = centro + desde
		cam.look_at(centro, Vector3.UP)
		cam.make_current()
		await _dura(0.8)
		await _foto("exterior_%d" % n)
		n += 1
	cam.queue_free()
	await _dura(0.5)

	await _toque(KEY_H)
	var dentro := await _espera(func(): return _main.estacion_sesion != null, 6.0)
	comprueba("con H se sigue entrando", dentro)
	_fin()


func _fin() -> void:
	print("")
	print("TODO CORRECTO" if fallos == 0 else "%d FALLOS" % fallos)
	quit(0 if fallos == 0 else 1)
