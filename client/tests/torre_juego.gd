extends SceneTree

# TORRE DE CONTROL Y NAVEGACION, EN EL JUEGO REAL
#
#     CIUDAD=1 ALTO=1500 SCRIPT=torre_juego VENTANA=1 FOTOS=<dir> node server/tests/carga_cliente_real.js
#
# La nave aparece 1500 m sobre el hangar de la primera ciudad de Jita Prime:
# dentro del espacio de su torre. Comprueba:
#   - la torre llama al entrar (contacto) con la ciudad en la frase;
#   - Ctrl+T pide pista y la torre autoriza;
#   - con la autorizacion se monta el pasillo sobre esa ciudad;
#   - las voces de Cintia llegan (si F5 esta encendido) y se guardan;
#   - en cabina, el HUD del cristal esta activo y el mapa tiene relieve.
# Y saca fotos de la cabina y del pasillo.

var fallos := 0
var _red: Node
var _main: Node
var _nave: Node3D
var _fotos := ""


func comprueba(n: String, c: bool, d: String = "") -> void:
	if not c:
		fallos += 1
	print("  ", "OK  " if c else "MAL ", " ", n, "   ", d)


func _initialize() -> void:
	get_root().size = Vector2i(1600, 900)
	_fotos = OS.get_environment("FOTOS")
	create_timer(300.0).timeout.connect(func():
		print("  MAL  el banco no termino en 300 s")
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
	await RenderingServer.frame_post_draw
	var dir := _fotos if _fotos != "" else ProjectSettings.globalize_path("user://shots")
	DirAccess.make_dir_recursive_absolute(dir)
	var ruta := dir.path_join("torre_%s.png" % nombre)
	get_root().get_texture().get_image().save_png(ruta)
	print("  foto ", ruta)


func _tecla(k: Key, pulsada: bool, ctrl := false) -> void:
	var e := InputEventKey.new()
	e.keycode = k
	e.physical_keycode = k
	e.pressed = pulsada
	e.ctrl_pressed = ctrl
	Input.parse_input_event(e)


func _arranca() -> void:
	_red = get_root().get_node("NetworkManager")
	_main = (load("res://scenes/Main.tscn") as PackedScene).instantiate()
	get_root().add_child(_main)
	await create_timer(0.5).timeout
	if not _red.is_connected_to_host:
		_red.socket.connect_to_url(_red.server_url)
	await _espera(func(): return _red.is_connected_to_host, 20.0)
	_red.send_json({"type": "c_auth", "name": "PilotoCarga", "password": "BancoIFCS123"})
	var hay_nave := await _espera(func():
		var n = _main.active_ships.get(_red.local_player_id)
		return n != null and is_instance_valid(n), 30.0)
	comprueba("la nave aparece", hay_nave)
	if not hay_nave:
		quit(1)
		return
	_nave = _main.active_ships.get(_red.local_player_id)
	var torre := get_root().find_child("TorreControl", true, false)
	comprueba("hay torre en el cliente", torre != null)
	if torre == null:
		quit(1)
		return

	print("--- Contacto ---")
	var contacto := await _espera(func(): return str(torre.ultimo.get("momento", "")) == "contacto", 25.0)
	comprueba("la torre llama al entrar en su espacio", contacto, str(torre.ultimo.get("momento", "")))
	var texto := ""
	for p in torre.ultimo.get("partes", []):
		texto += str(p.get("texto", "")) + " "
	comprueba("la llamada nombra la torre de la ciudad", texto.contains("torre de"), texto)
	comprueba("el estado dice que estamos en zona", bool(torre.estado.get("enZona", false)), str(torre.estado))
	await _dura(2.0)
	await _foto("1_contacto_fuera")

	print("--- Pedir pista (Ctrl+T) ---")
	_tecla(KEY_T, true, true)
	await process_frame
	_tecla(KEY_T, false, true)
	var autorizado := await _espera(func(): return bool(torre.estado.get("autorizado", false)), 15.0)
	comprueba("Ctrl+T: la torre autoriza", autorizado, str(torre.ultimo.get("momento", "")))
	var pasillo := get_root().find_child("PasilloAproximacion", true, false)
	var activo := await _espera(func(): return pasillo != null and pasillo.activo(), 10.0)
	comprueba("con autorizacion se enciende el pasillo", activo)

	print("--- Cabina ---")
	# El juego arranca de pie dentro de la nave: primero, a los mandos.
	await (load("res://tests/_a_los_mandos.gd")).sienta(self, _main)
	if not bool(_nave.get("_en_cabina")):
		_tecla(KEY_C, true)
		await process_frame
		_tecla(KEY_C, false)
	var cabina := await _espera(func(): return bool(_nave.get("_en_cabina")), 5.0)
	comprueba("en cabina", cabina)
	var hud := get_root().find_child("HudCristal", true, false)
	var hud_ok := await _espera(func(): return hud != null and hud.activo(), 8.0)
	comprueba("el HUD del cristal esta activo", hud_ok)
	await _dura(3.0)
	await _foto("2_cabina_hud")

	print("--- Voces ---")
	# Las piezas se graban en F5 la primera vez: se da un rato y se pide otra cosa.
	await _dura(12.0)
	_tecla(KEY_T, true, true)
	await process_frame
	_tecla(KEY_T, false, true)
	await _espera(func(): return str(torre.ultimo.get("momento", "")) == "ya_autorizado", 10.0)
	await _dura(4.0)
	var con_voz := 0
	for p in torre.ultimo.get("partes", []):
		if str(p.get("archivo", "")) != "":
			con_voz += 1
	var bajadas := DirAccess.get_files_at("user://torre/").size() if DirAccess.dir_exists_absolute("user://torre/") else 0
	comprueba("la torre habla con voz (F5)", con_voz > 0, "%d piezas con audio, %d archivos en cache" % [con_voz, bajadas])

	print("--- Mapa ---")
	var mapa := get_root().find_child("MapaMovil", true, false)
	var con_mapa := await _espera(func(): return mapa != null and mapa.textura != null, 30.0)
	comprueba("el mapa tiene relieve", con_mapa)

	# Mirando hacia la puerta del pasillo (Alt sostenido).
	var e := InputEventKey.new()
	e.keycode = KEY_ALT
	e.physical_keycode = KEY_ALT
	e.pressed = true
	Input.parse_input_event(e)
	await _dura(2.5)
	await _foto("3_cabina_mira_pasillo")
	e = e.duplicate()
	e.pressed = false
	Input.parse_input_event(e)
	await _dura(1.0)

	print("FALLOS: ", fallos)
	quit(1 if fallos else 0)
