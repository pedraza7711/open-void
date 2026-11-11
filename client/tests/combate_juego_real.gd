extends SceneTree

const MANDOS := preload("res://tests/_a_los_mandos.gd")

# COMBATE CONTRA UN CRUCERO PIRATA, EN EL JUEGO REAL
#
#     COMBATE=1 COMBATE_A=180 SCRIPT=combate_juego_real VENTANA=1 FOTOS=<dir> node server/tests/carga_cliente_real.js
#
# El piloto aparece a 400 m del Crucero Pirata Beta, mirandolo. Lo fija,
# abre fuego con el laser [F1] y le lanza misiles [F2] hasta reventarlo. Por
# el camino comprueba lo que solo se ve con Main.tscn, la red y el
# servidor de verdad: que la rafaga se dibuja, que el misil sale, vuela
# serpenteando y pega, que el cargador del HUD baja, que el crucero lanza
# los suyos y salta el aviso de misil entrante, y que al caer revienta con
# restos en vez de desaparecer sin mas.

var PIRATA := (OS.get_environment("PIRATA_ID") if OS.has_environment("PIRATA_ID") else "")  # lo dice el lanzador (COMBATE=1)

var fallos := 0
var _red: Node
var _main: Node

var _rafagas_mias := 0
var _misiles_mios: Array = []
var _impactos_mios := 0
var _misiles_suyos := 0
var _muerto := false
var _max_serpenteo := 0.0


func comprueba(n: String, c: bool, d: String = "") -> void:
	if not c:
		fallos += 1
	print("  ", "OK  " if c else "MAL ", " ", n, "   ", d)


func _initialize() -> void:
	get_root().size = Vector2i(1600, 900)
	create_timer(150.0).timeout.connect(func():
		print("  MAL  el banco no termino en 150 s")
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

	_red.weapon_fired.connect(func(a, _t, _d, _s, _ar, _h):
		if a == _red.local_player_id: _rafagas_mias += 1)
	_red.missile_launched.connect(func(d):
		if str(d.get("attackerId", "")) == _red.local_player_id: _misiles_mios.append(str(d.get("id", "")))
		elif str(d.get("attackerId", "")) == PIRATA: _misiles_suyos += 1)
	_red.missile_hit.connect(func(d):
		if str(d.get("attackerId", "")) == _red.local_player_id: _impactos_mios += 1)
	_red.ship_destroyed.connect(func(id, _k):
		if id == PIRATA: _muerto = true)

	var listo := await _espera(func():
		return _main.get("local_ship_node") != null and _main.active_ships.has(PIRATA), 25.0)
	comprueba("la nave aparece con el crucero a la vista", listo)
	if not listo:
		_fin()
		return
	# Desde el 1/10/2026 el piloto arranca de pie dentro de la nave, y desde el
	# seguro de las armas (c_armamento) no se dispara sin quitarlo: a los
	# mandos y armas fuera, como haria un jugador antes de pelear.
	await MANDOS.sienta(self, _main)
	_red.send_json({"type": "c_armamento", "on": true})
	await create_timer(0.5).timeout
	comprueba("el efecto de combate esta montado", _main.combate_fx != null and _main.combate_hud != null)
	await _dura(1.0)

	# --- Fijar ---
	_red.send_lock_target(PIRATA)
	comprueba("fija al crucero", await _espera(func(): return _main.current_locked_target_id == PIRATA, 5.0))
	await _dura(0.3)
	comprueba("el HUD sabe el objetivo", _main.combate_hud.objetivo == _main.active_ships[PIRATA])
	comprueba("y el cargador lleno", _main.combate_hud.misiles == 6 and _main.combate_hud.misiles_max == 6,
		"%d / %d" % [_main.combate_hud.misiles, _main.combate_hud.misiles_max])
	await _foto("r01_fijado")

	# --- Misil, desde lejos: el laser no llega (200 m) y el misil si (900) ---
	await _toque(KEY_F2)
	comprueba("sale un misil con F2", await _espera(func(): return _misiles_mios.size() > 0, 3.0))
	var fx: Node = _main.combate_fx
	var t0 := Time.get_ticks_msec()
	var foto_en := [0.5, 1.2, 2.0]
	while _impactos_mios == 0 and Time.get_ticks_msec() - t0 < 12000:
		await process_frame
		for m in fx._misiles.values():
			_max_serpenteo = maxf(_max_serpenteo, (m["vis"] - m["base"]).length())
		var t := (Time.get_ticks_msec() - t0) / 1000.0
		if not foto_en.is_empty() and t >= foto_en[0]:
			foto_en.pop_front()
			await _foto("r04_misil_%.1fs" % t)
	var vuelo := (Time.get_ticks_msec() - t0) / 1000.0
	comprueba("el misil pega", _impactos_mios > 0, "%.1f s de vuelo" % vuelo)
	comprueba("serpentea", _max_serpenteo > 1.5, "%.1f m" % _max_serpenteo)
	await _dura(0.1)
	await _foto("r05_misil_impacto")
	await _dura(0.4)
	comprueba("el cargador del HUD baja", _main.combate_hud.misiles < 6, "%d / 6" % _main.combate_hud.misiles)

	# --- El crucero contesta con misiles ---
	var vio_entrante := false
	var t1 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t1 < 15000 and not vio_entrante:
		await process_frame
		if not fx.misiles_contra(_red.local_player_id).is_empty():
			vio_entrante = true
	comprueba("el crucero lanza misiles", _misiles_suyos > 0, str(_misiles_suyos))
	comprueba("y salta el aviso de misil entrante", vio_entrante)
	if vio_entrante:
		await _dura(0.8)
		await _foto("r06_misil_entrante")

	# --- Laser: solo si esta a tiro (200 m). Con COMBATE_A=180 lo esta. ---
	var a_tiro := await _espera(func():
		var yo = _main.get("local_ship_node")
		var el = _main.active_ships.get(PIRATA)
		return is_instance_valid(yo) and is_instance_valid(el) 			and yo.global_position.distance_to(el.global_position) < 195.0, 3.0)
	if not a_tiro:
		print("  --- el crucero esta fuera del alcance del laser: se prueba solo con misiles")
		_fin()
		return
	await _toque(KEY_F1)
	comprueba("el laser abre fuego", await _espera(func(): return _rafagas_mias > 0, 5.0), str(_rafagas_mias))
	await _dura(0.1)
	await _foto("r02_rafaga")
	await _dura(0.2)
	await _foto("r03_rafaga_impacto")

	# --- A rematarlo, con laser y misiles ---
	var t2 := Time.get_ticks_msec()
	while not _muerto and Time.get_ticks_msec() - t2 < 40000:
		await _toque(KEY_F2)
		await _espera(func(): return _muerto, 1.4)
	comprueba("el crucero cae", _muerto)
	if _muerto:
		await _dura(0.05)
		await _foto("r07_explosion_0")
		await _dura(0.3)
		await _foto("r08_explosion_1")
		await _dura(0.6)
		await _foto("r09_explosion_2")
		comprueba("revienta con restos", fx._restos.size() >= 8, str(fx._restos.size()))
	_fin()
