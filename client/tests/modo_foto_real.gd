extends SceneTree

# BANCO DEL MODO FOTO (Ctrl+P), en el juego de verdad:
#
#     CIUDAD=1 SCRIPT=modo_foto_real VENTANA=1 node server/tests/carga_cliente_real.js
#
# Entra como PilotoCarga sobre la ciudad, saca una captura de la vista de
# juego, entra en el modo foto con Ctrl+P, comprueba que el HUD se va y
# que W no mueve la nave, aleja la camara, toca los ajustes y dispara.
# Las capturas van a _capturas_modo_foto/ en la raiz del proyecto.

const SALIDA := "res://../_capturas_modo_foto"


func _initialize() -> void:
	get_root().size = Vector2i(1600, 900)
	_arranca.call_deferred()


func _guarda(nombre: String) -> void:
	await RenderingServer.frame_post_draw
	var img := get_root().get_texture().get_image()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(SALIDA))
	img.save_png(ProjectSettings.globalize_path(SALIDA + "/" + nombre + ".png"))
	print("  captura ", nombre)


func _tecla(k: Key, pulsada: bool, ctrl := false) -> void:
	var ev := InputEventKey.new()
	ev.keycode = k
	ev.physical_keycode = k
	ev.pressed = pulsada
	ev.ctrl_pressed = ctrl
	Input.parse_input_event(ev)


func _espera(s: float) -> void:
	await create_timer(s).timeout


func _arranca() -> void:
	var red: Node = get_root().get_node("NetworkManager")
	var main: Node = (load("res://scenes/Main.tscn") as PackedScene).instantiate()
	get_root().add_child(main)
	await _espera(0.5)
	if not red.is_connected_to_host:
		red.socket.connect_to_url(red.server_url)
	var t0 := Time.get_ticks_msec()
	while not red.is_connected_to_host and Time.get_ticks_msec() - t0 < 20000:
		await process_frame
	red.send_json({"type": "c_auth", "name": "PilotoCarga", "password": "BancoIFCS123"})
	await _espera(30.0)
	await _guarda("1_juego")

	var foto: Node = main.get_node("ModoFoto")
	var cam_juego := get_root().get_camera_3d()
	_tecla(KEY_P, true, true)
	await process_frame
	_tecla(KEY_P, false, true)
	await _espera(0.5)
	print(("OK" if ModoFoto.activo else "MAL"), " entra con Ctrl+P")
	print(("OK" if get_root().get_camera_3d() != cam_juego else "MAL"), " camara propia")
	var hud: CanvasLayer = main.get_node("CanvasLayer")
	print(("OK" if not hud.visible else "MAL"), " HUD oculto")

	# W no debe mover la nave.
	_tecla(KEY_W, true)
	await _espera(1.0)
	var fc: Node = main.get_node_or_null("FlightControls")
	if fc:
		print(("OK" if float(fc.mandos["adelante"]) == 0.0 else "MAL"), " W no mueve la nave (adelante=%s)" % fc.mandos["adelante"])
	_tecla(KEY_W, false)
	await _guarda("2_modo_foto_panel")

	# Atras y arriba, mirando a la nave.
	var nave: Node3D = main.local_ship_node
	var base: Basis = foto._base
	foto._pos = nave.global_position + base.y * 6.0 + base.z * 24.0 + base.x * 10.0
	foto._guinada += 0.4
	foto._cabeceo = -0.15
	await _espera(2.0)
	var d: float = foto._cam.global_position.distance_to(cam_juego.global_position)
	print("  camara a %.1f m de la de juego" % d)
	foto._mandos["saturacion"].value = 1.3
	foto._mandos["contraste"].value = 1.15
	foto._mandos["rejilla"].button_pressed = true
	foto._mandos["dof_fondo"].button_pressed = true
	foto._mandos["foco"].value = nave.global_position.distance_to(foto._cam.global_position)
	foto._mandos["intensidad"].value = 0.15
	await _espera(1.0)
	await _guarda("3_ajustes_rejilla")

	# Lejos: el radio lo frena.
	foto._pos = nave.global_position + base.y * 2000.0
	await _espera(3.0)
	d = foto._cam.global_position.distance_to(cam_juego.global_position)
	print(("OK" if d <= ModoFoto.RADIO + 1.0 else "MAL"), " no pasa de %d m (%.0f m)" % [ModoFoto.RADIO, d])
	foto._pos = nave.global_position + base.y * 6.0 + base.z * 24.0 + base.x * 10.0
	await _espera(2.0)

	var carpeta: String = foto.carpeta()
	var antes := DirAccess.get_files_at(carpeta).size()
	_tecla(KEY_ENTER, true)
	await process_frame
	_tecla(KEY_ENTER, false)
	await _espera(1.5)
	var ahora := DirAccess.get_files_at(carpeta)
	print(("OK" if ahora.size() == antes + 1 else "MAL"), " foto guardada en ", ProjectSettings.globalize_path(carpeta))
	if ahora.size() > 0:
		var ultima := ""
		for f in ahora:
			if f > ultima:
				ultima = f
		var img := Image.load_from_file(carpeta + "/" + ultima)
		img.save_png(ProjectSettings.globalize_path(SALIDA + "/4_la_foto.png"))

	_tecla(KEY_ESCAPE, true)
	await process_frame
	_tecla(KEY_ESCAPE, false)
	await _espera(1.0)
	print(("OK" if not ModoFoto.activo and hud.visible and get_root().get_camera_3d() == cam_juego else "MAL"), " Esc sale y lo devuelve todo")
	await _guarda("5_vuelta_al_juego")
	quit(0)
