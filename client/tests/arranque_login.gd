extends SceneTree

# EL ARRANQUE JUNTO AL ASIENTO ESPERA AL LOGIN
#
#     SCRIPT=arranque_login VENTANA=1 FOTOS=<dir> node server/tests/carga_cliente_real.js
#
# Al conectar, el servidor ya da una nave provisional y manda el mundo. Antes
# el juego metia al piloto en ella junto al asiento con el login todavia
# delante: el panel quedaba escondido (a pie no se ve el HUD) y reaparecia al
# sentarse en los mandos. Ahora:
#   - sin iniciar sesion, el piloto no entra en la nave y el login sigue ahi;
#   - al iniciar sesion, el login desaparece y aparece de pie junto al asiento;
#   - sentado en los mandos, el login no vuelve.

var fallos := 0
var _red: Node
var _main: Node


func comprueba(n: String, c: bool, d: String = "") -> void:
	if not c:
		fallos += 1
	print("  ", "OK  " if c else "MAL ", " ", n, "   ", d)


func _initialize() -> void:
	Engine.max_fps = 60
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


func _login() -> Node:
	return _main.get_node_or_null("CanvasLayer/HUD/LoginPanel")


func _hangar() -> Node:
	return _main.get("current_hangar_node")


func _arranca() -> void:
	_red = get_root().get_node("NetworkManager")
	_main = (load("res://scenes/Main.tscn") as PackedScene).instantiate()
	get_root().add_child(_main)
	await _dura(0.5)
	if not _red.is_connected_to_host:
		_red.socket.connect_to_url(_red.server_url)
	comprueba("conecta", await _espera(func(): return _red.is_connected_to_host, 20.0))
	var provisional := await _espera(func(): return _main.get("local_ship_node") != null, 15.0)
	comprueba("el servidor ya da una nave antes del login", provisional)
	await _dura(4.0)
	comprueba("sin iniciar sesion no se entra en la nave", _hangar() == null)
	comprueba("y el login sigue delante", _login() != null and _login().is_visible_in_tree())
	await _foto("arranque_antes_del_login")

	_red.send_json({"type": "c_auth", "name": "PilotoCarga", "password": "BancoIFCS123"})
	var dentro := await _espera(func(): return _hangar() != null and bool(_hangar()._dentro_de_nave), 15.0)
	comprueba("tras el login, de pie dentro de la nave", dentro)
	comprueba("el login se ha ido", await _espera(func(): return _login() == null, 3.0))
	if dentro:
		var h := _hangar()
		var d: Vector3 = h._asiento["donde"]
		var p: Vector3 = h._nave_interior.to_local(h.fps_pilot.global_position)
		comprueba("junto al asiento", p.distance_to(d) < 2.5, "%s (asiento %s)" % [p, d])
	await _dura(1.0)
	await _foto("arranque_junto_al_asiento")

	if dentro:
		_hangar()._sientate()
		var sentado := await _espera(func(): return _hangar() == null or not bool(_hangar()._dentro_de_nave), 10.0)
		await _dura(2.0)
		comprueba("se sienta en los mandos", sentado)
		comprueba("y el login no vuelve", _login() == null)
		await _foto("arranque_sentado")
	print("")
	print("TODO CORRECTO" if fallos == 0 else "%d FALLOS" % fallos)
	quit(0 if fallos == 0 else 1)
