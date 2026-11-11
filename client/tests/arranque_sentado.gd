extends SceneTree

# AL ENTRAR AL JUEGO, SENTADO EN LA SILLA DEL PILOTO (MainManager._arranca_junto_al_asiento)
#
#     SCRIPT=arranque_sentado node server/tests/carga_cliente_real.js
#     DE_PIE_AL_ENTRAR=1 SCRIPT=arranque_sentado ...   -> lo de antes (debe FALLAR)
#
# Main.tscn de verdad: tras el login, sin tocar nada, el piloto tiene que
# quedar a los mandos (sin interior montado), en vista de cabina y con los
# mandos de vuelo encendidos.

var fallos := 0
var _red: Node
var _main: Node


func comprueba(n: String, c: bool, d: String = "") -> void:
	if not c:
		fallos += 1
	print("  ", "OK  " if c else "MAL ", " ", n, "   ", d)


func _initialize() -> void:
	Engine.max_fps = 60
	create_timer(90.0).timeout.connect(func():
		print("  MAL  el banco no termino en 90 s")
		quit(1))
	_arranca.call_deferred()


func _espera(cond: Callable, seg: float) -> bool:
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < seg * 1000.0:
		if cond.call():
			return true
		await process_frame
	return cond.call()


func _fin() -> void:
	print("")
	print("TODO CORRECTO" if fallos == 0 else "%d FALLOS" % fallos)
	quit(0 if fallos == 0 else 1)


func _arranca() -> void:
	_red = get_root().get_node("NetworkManager")
	_main = (load("res://scenes/Main.tscn") as PackedScene).instantiate()
	get_root().add_child(_main)
	await _espera(func(): return false, 0.5)
	if not _red.is_connected_to_host:
		_red.socket.connect_to_url(_red.server_url)
	comprueba("conecta", await _espera(func(): return _red.is_connected_to_host, 20.0))
	_red.send_json({"type": "c_auth", "name": "PilotoSentado", "password": "BancoSentado123"})
	var nave_lista := await _espera(func():
		var n = _main.get("local_ship_node")
		return n != null and _main.get("active_ships").get(_red.local_player_id) == n, 25.0)
	comprueba("aparece la nave", nave_lista)
	if not nave_lista:
		_fin()
		return
	var nave: Node = _main.get("local_ship_node")
	var clase := str(nave.get("ship_model"))
	var NI = load("res://scripts/NaveInterior.gd")
	comprueba("la nave tiene asiento", not NI.asiento(clase).is_empty(), clase)
	var cam = _main.get("camera")
	# El arranque espera 1 s y a que se monte el casco; con margen.
	var listo := await _espera(func(): return bool(cam.cockpit_mode) or _main.get("current_hangar_node") != null, 10.0)
	await _espera(func(): return false, 2.0)
	comprueba("decide algo al entrar", listo)
	comprueba("no se mete de pie dentro", _main.get("current_hangar_node") == null)
	comprueba("vista de cabina", bool(cam.cockpit_mode))
	comprueba("a los mandos", _main.a_los_mandos())
	var fc = _main.get("flight_controls")
	comprueba("mandos de vuelo encendidos", fc != null and bool(fc.get("is_enabled")))
	# FOTOS=<dir> con VENTANA=1: lo que ve el jugador al entrar.
	var dir := OS.get_environment("FOTOS")
	if dir != "" and DisplayServer.get_name() != "headless":
		await _espera(func(): return false, 3.0)
		await RenderingServer.frame_post_draw
		get_root().get_texture().get_image().save_png(dir.path_join("arranque_sentado.png"))
	_fin()
