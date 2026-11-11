extends SceneTree

const MANDOS := preload("res://tests/_a_los_mandos.gd")

# ZOOM DE COMBATE, EN EL JUEGO REAL
#
#     COMBATE=1 COMBATE_A=180 SCRIPT=zoom_juego_real VENTANA=1 FOTOS=<dir> node server/tests/carga_cliente_real.js
#
# El piloto aparece a 180 m del Crucero Pirata Beta, mirandolo, y lo fija.
# Con Main.tscn, la red y el servidor de verdad se comprueba que el camino
# entero funciona: la reticula se pone en rojo en CombateHUD, el HUD se lo
# pasa a la camara de verdad y la camara cierra el campo; y que al dejar de
# estar en rojo se abre. Con FOTOS, el antes y el despues del mismo
# encuadre.

var PIRATA := (OS.get_environment("PIRATA_ID") if OS.has_environment("PIRATA_ID") else "")  # lo dice el lanzador (COMBATE=1)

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
	var hud: Control = _main.combate_hud
	var cam: Camera3D = _main.camera
	var base: float = cam._fov_normal
	await _dura(1.0)
	_red.send_lock_target(PIRATA)
	comprueba("fija al crucero", await _espera(func(): return _main.current_locked_target_id == PIRATA, 5.0))

	# --- La reticula se pone en rojo y la camara se cierra ---
	var rojo := await _espera(func(): return hud._rojo, 10.0)
	comprueba("la reticula se pone en rojo apuntando al crucero", rojo)
	if not rojo:
		_fin()
		return
	# Medio segundo en rojo (o casi: la punteria puede salirse un instante).
	var t0 := Time.get_ticks_msec()
	var en_rojo := 0
	var cuadros := 0
	while Time.get_ticks_msec() - t0 < 600:
		await process_frame
		cuadros += 1
		if hud._rojo:
			en_rojo += 1
	# Informativo: nadie corrige la punteria y el crucero se mueve.
	print("  medida: en rojo %d de %d fotogramas" % [en_rojo, cuadros])
	comprueba("y la camara de verdad cierra el campo", cam.fov < base * 0.65,
		"%.1f -> %.1f grados" % [base, cam.fov])
	var cerrado: float = cam.fov
	await _foto("zoom_con")

	# --- El mismo encuadre sin zoom: se corta el aviso del HUD ---
	hud.set_process(false)
	var t1 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t1 < 2500:
		cam.zoom_combate(false, null)
		await process_frame
	comprueba("sin el rojo vuelve al campo normal", absf(cam.fov - base) < 0.1, "%.1f grados" % cam.fov)
	await _foto("zoom_sin")
	hud.set_process(true)
	comprueba("con el crucero en el cuadro", not cam.is_position_behind(_main.active_ships[PIRATA].global_position))
	print("  medida: campo normal %.1f, con zoom %.1f (%.0f %%)" % [base, cerrado, 100.0 * cerrado / base])

	# --- El blanco desaparece mientras se le apunta (lo derriban) ---
	# El HUD tenia guardada la nave en rojo y se la pasaba a la camara: con
	# la nave ya borrada, Godot da error, el _process del HUD se corta antes
	# de repintar y la mira y la ultima marca se quedan congeladas en
	# pantalla para siempre.
	await _espera(func(): return hud._rojo, 5.0)
	var crucero: Node3D = _main.active_ships[PIRATA]
	_main.active_ships.erase(PIRATA)
	if _main.current_locked_target_id == PIRATA:
		_main.current_locked_target_id = ""
	crucero.free()
	# Se cuentan los repintados: el reloj del HUD avanza antes del error y
	# no lo ve.
	var repintados := [0]
	hud.draw.connect(func(): repintados[0] += 1)
	await _dura(1.0)
	comprueba("el HUD se sigue repintando cuando el blanco desaparece", repintados[0] > 20,
		"%d repintados en 1 s" % repintados[0])
	await _dura(1.5)
	comprueba("y el zoom se abre sin blanco", absf(cam.fov - base) < 0.1, "%.1f grados" % cam.fov)
	_fin()
