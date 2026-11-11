extends SceneTree

const MANDOS := preload("res://tests/_a_los_mandos.gd")

# CAÑONES APUNTADOS CONTRA UN CRUCERO PIRATA, EN EL JUEGO REAL
#
#     COMBATE=1 COMBATE_A=180 SCRIPT=canones_juego_real VENTANA=1 FOTOS=<dir> node server/tests/carga_cliente_real.js
#
# El piloto aparece a 180 m del Crucero Pirata Beta. Lo fija (para que el
# HUD pinte su punto de adelanto), pone el piloto automatico hacia el -asi
# el morro lo encara sin manos- y mantiene el clic izquierdo. Comprueba lo
# que solo se ve con Main.tscn, la red y el servidor de verdad: que el clic
# dispara, que el proyectil
# propio se dibuja al instante, que el servidor lo acepta y pega, y que el
# crucero contesta con sus torretas.

var PIRATA := (OS.get_environment("PIRATA_ID") if OS.has_environment("PIRATA_ID") else "")  # lo dice el lanzador (COMBATE=1)

var fallos := 0
var _red: Node
var _main: Node
var _mios := 0
var _impactos := 0
var _suyos := 0
var _ecos := 0
var _rechazos: Dictionary = {}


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


func _gatillo(pulsado: bool) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_LEFT
	e.pressed = pulsado
	e.position = Vector2(800, 450)
	Input.parse_input_event(e)


func _fin() -> void:
	_gatillo(false)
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
	_red.disparo.connect(func(d):
		if str(d.get("attackerId", "")) == PIRATA: _suyos += 1
		elif str(d.get("attackerId", "")) == _red.local_player_id: _ecos += 1)
	_red.disparo_rechazado.connect(func(_c, motivo):
		_rechazos[motivo] = int(_rechazos.get(motivo, 0)) + 1)
	_red.disparo_impacto.connect(func(d):
		if str(d.get("attackerId", "")) == _red.local_player_id and str(d.get("targetId", "")) == PIRATA: _impactos += 1)

	var listo := await _espera(func():
		return _main.get("local_ship_node") != null and _main.active_ships.has(PIRATA), 25.0)
	comprueba("la nave aparece con el crucero cerca", listo)
	if not listo:
		_fin()
		return
	# Desde el 1/10/2026 el piloto arranca de pie dentro de la nave, y desde el
	# seguro de las armas (c_armamento) no se dispara sin quitarlo: a los
	# mandos y armas fuera, como haria un jugador antes de pelear.
	await MANDOS.sienta(self, _main)
	_red.send_json({"type": "c_armamento", "on": true})
	await create_timer(0.5).timeout
	comprueba("los cañones estan montados", _main.canones != null)
	await _dura(1.0)
	_red.send_lock_target(PIRATA)
	await _espera(func(): return _main.current_locked_target_id == PIRATA, 5.0)
	_red.send_approach(PIRATA)
	await _dura(2.0)

	var fc = _main.flight_controls
	comprueba("el raton esta en modo vuelo", fc != null and fc.mouse_captured)
	comprueba("y se puede disparar", _main.canones.puede_disparar())
	await _foto("c01_mira")

	# --- Gatillo ---
	# El piloto automatico no encara el punto de adelanto de un crucero que
	# se mueve: se abre la asistencia para que la cadena entera -adelanto,
	# compensacion de retardo, impacto- se pruebe sin pilotar a mano.
	_main.canones.cono_asistencia = deg_to_rad(15.0)
	_gatillo(true)
	var fx: Node = _main.combate_fx
	var t0 := Time.get_ticks_msec()
	var max_balas := 0
	var fotos := [0.4, 1.5, 4.0]
	while Time.get_ticks_msec() - t0 < 12000:
		await process_frame
		var propias := 0
		for k in fx._balas:
			if str(k).begins_with("c"):
				propias += 1
		max_balas = maxi(max_balas, propias)
		var t := (Time.get_ticks_msec() - t0) / 1000.0
		if not fotos.is_empty() and t >= fotos[0]:
			fotos.pop_front()
			await _foto("c02_fuego_%.1fs" % t)
	_gatillo(false)
	comprueba("mantener el clic dispara", max_balas >= 2, "%d proyectiles propios a la vez" % max_balas)
	comprueba("el servidor acepta los disparos", _ecos > 10, "%d ecos, rechazos: %s" % [_ecos, str(_rechazos)])
	comprueba("pegan al crucero", _impactos > 0, "%d impactos" % _impactos)
	comprueba("el crucero contesta con torretas", _suyos > 0, "%d disparos" % _suyos)
	# Mas que la vida de un proyectil (0,9 s): los que fallan vuelan hasta el final.
	await _dura(1.2)
	comprueba("soltar el clic deja de disparar", fx._balas.keys().filter(func(k): return str(k).begins_with("c")).is_empty())
	_fin()
