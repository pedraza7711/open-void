extends SceneTree

const MANDOS := preload("res://tests/_a_los_mandos.gd")

# [F3] FIJAR AL ENEMIGO MAS CERCANO, EN EL JUEGO REAL
#
#     COMBATE=1 COMBATE_DOS=1 COMBATE_A=180 SCRIPT=f3_juego_real VENTANA=1 FOTOS=<dir> node server/tests/carga_cliente_real.js
#
# El lanzador busca un sistema con dos piratas (el crucero, a 180 m, y otro
# a un par de km) y una patrulla de la guardia, que no es enemiga. Se pulsa F3 de
# verdad (evento de teclado) y se mira lo que dice el SERVIDOR que esta
# fijado: primero el mas cercano, luego el siguiente, luego vuelta al
# primero; la guardia nunca.

# Los ids, del lanzador (server/tests/carga_cliente_real.js, COMBATE_DOS=1).
var BETA := OS.get_environment("PIRATA_ID")
var ALFA := OS.get_environment("PIRATA2_ID")
var GUARDIA := OS.get_environment("GUARDIA_ID")

var fallos := 0
var _red: Node
var _main: Node


func comprueba(n: String, c: bool, d: String = "") -> void:
	if not c:
		fallos += 1
	print("  ", "OK  " if c else "MAL ", " ", n, "   ", d)


func _initialize() -> void:
	get_root().size = Vector2i(1600, 900)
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


func _dura(seg: float) -> void:
	await _espera(func(): return false, seg)


func _foto(nombre: String) -> void:
	var dir := OS.get_environment("FOTOS")
	if dir == "" or DisplayServer.get_name() == "headless":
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
	var s := InputEventKey.new()
	s.keycode = k
	s.physical_keycode = k
	s.pressed = false
	Input.parse_input_event(s)
	await process_frame


func _fin() -> void:
	print("")
	print("TODO CORRECTO" if fallos == 0 else "%d FALLOS" % fallos)
	quit(0 if fallos == 0 else 1)


## Pulsa F3 y espera a que el servidor confirme un objetivo distinto del de antes.
func _f3() -> String:
	var antes: String = _main.current_locked_target_id
	await _toque(KEY_F3)
	await _espera(func(): return _main.current_locked_target_id != antes, 3.0)
	return _main.current_locked_target_id


func _dist(id: String) -> float:
	return _main.local_ship_node.global_position.distance_to(_main.active_ships[id].global_position)


func _arranca() -> void:
	var dir := OS.get_environment("FOTOS")
	if dir != "":
		DirAccess.make_dir_recursive_absolute(dir)
	_red = get_root().get_node("NetworkManager")
	_main = (load("res://scenes/Main.tscn") as PackedScene).instantiate()
	get_root().add_child(_main)
	await _dura(0.5)
	if not _red.is_connected_to_host:
		_red.socket.connect_to_url(_red.server_url)
	comprueba("conecta", await _espera(func(): return _red.is_connected_to_host, 20.0))
	_red.send_json({"type": "c_auth", "name": "PilotoCarga", "password": "BancoIFCS123"})

	var listo := await _espera(func():
		return _main.get("local_ship_node") != null and _main.active_ships.has(BETA) \
			and _main.active_ships.has(ALFA) and _main.bandos.has(GUARDIA), 25.0)
	comprueba("la nave aparece con los dos piratas y la guardia", listo)
	if not listo:
		_fin()
		return
	# Desde el 1/10/2026 el piloto arranca de pie dentro de la nave, y desde el
	# seguro de las armas (c_armamento) no se dispara sin quitarlo: a los
	# mandos y armas fuera, como haria un jugador antes de pelear.
	await MANDOS.sienta(self, _main)
	_red.send_json({"type": "c_armamento", "on": true})
	await create_timer(0.5).timeout
	await _dura(1.0)
	# Con la faccion vacia tambien "no es enemiga": se exige que llegue la suya.
	comprueba("la guardia llega con su bando y no cuenta como enemiga",
		_main.bandos.get(GUARDIA, {}).get("faccion", "") == "guardia" and not _main.es_enemigo(GUARDIA),
		str(_main.bandos.get(GUARDIA, {})))
	var lista: Array = _main.enemigos_cercanos().map(func(e): return e["id"])
	comprueba("los enemigos, del mas cercano al mas lejano", lista.slice(0, 2) == [BETA, ALFA],
		"%s (%d m y %d m)" % [str(lista), int(_dist(BETA)), int(_dist(ALFA))])

	var primero := await _f3()
	comprueba("F3 fija al mas cercano", primero == BETA, primero)
	await _dura(0.3)
	await _foto("f3_1_cercano")
	var segundo := await _f3()
	comprueba("otra vez F3: el siguiente", segundo == ALFA, segundo)
	await _dura(0.3)
	await _foto("f3_2_siguiente")
	if lista.size() == 2:
		var tercero := await _f3()
		comprueba("y otra vez vuelve al primero", tercero == BETA, tercero)
	comprueba("nunca fija a la guardia", _main.current_locked_target_id != GUARDIA)
	_fin()
