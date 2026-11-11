extends SceneTree

# EL CHAT EN EL JUEGO REAL, EN FOTOS. No prueba nada: saca capturas.
#
#     VECINO=1 CHARLA=1 SCRIPT=chat_fotos VENTANA=1 FOTOS=<dir> node server/tests/carga_cliente_real.js
#
# Entra como PilotoCarga en el espacio de Jita con la Freelancer de "Vecino"
# al lado (server/tests/_companero_cabina.js), que habla por el chat: por
# cerca, por comercio y un privado que llega mientras PilotoCarga aun no ha
# entrado (queda en su buzon). Fotos:
#   chat_cerrado.png   el registro de reojo, con el aviso del buzon
#   chat_abierto.png   el campo abierto, tras contestar
#   bocadillo.png      lo que dice el vecino, sobre su nave

var _salida := ""


func _initialize() -> void:
	get_root().size = Vector2i(1600, 900)
	_salida = OS.get_environment("FOTOS")
	if _salida == "":
		_salida = "user://chat_fotos"
	DirAccess.make_dir_recursive_absolute(_salida)
	_arranca.call_deferred()


func _espera(s: float) -> void:
	await create_timer(s).timeout


func _foto(nombre: String) -> void:
	await process_frame
	await process_frame
	get_root().get_texture().get_image().save_png(_salida + "/" + nombre)
	print("  foto: ", _salida + "/" + nombre)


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

	var chat: Node = null
	for c in main.get_children():
		if c.get_script() and str(c.get_script().resource_path).ends_with("Chat.gd"):
			chat = c
	if chat == null:
		print("  MAL  no hay Chat.gd en la escena")
		quit(1)
		return

	# Que cargue el mundo y llegue algo por "cerca" (el vecino habla cada 6 s).
	await _espera(16.0)
	await _foto("chat_cerrado.png")

	chat._al_enviar("Hola, Vecino. ¿Qué llevas en la bodega?")
	await _espera(1.0)
	chat.abre("/p Vecino Recibido, paso por el muelle 3")
	await _espera(1.0)
	await _foto("chat_abierto.png")
	chat._cierra()

	# Una camara un momento mirando a la nave del vecino, con su bocadillo.
	var vecino: Node3D = null
	for id in main.active_ships:
		var n = main.active_ships[id]
		if is_instance_valid(n) and str(n.get("ship_name")) == "Vecino":
			vecino = n
	if vecino == null:
		print("  MAL  no se ve la nave del vecino")
	else:
		var t1 := Time.get_ticks_msec()
		while vecino.get_node_or_null("BocadilloChat") == null and Time.get_ticks_msec() - t1 < 8000:
			await process_frame
		var cam := Camera3D.new()
		get_root().add_child(cam)
		var arriba: Vector3 = vecino.global_basis.y
		cam.global_position = vecino.global_position + vecino.global_basis.z * -38.0 + vecino.global_basis.x * 16.0 + arriba * 9.0
		cam.look_at(vecino.global_position + arriba * 2.5, arriba)
		cam.current = true
		await _espera(0.4)
		await _foto("bocadillo.png")
		cam.queue_free()

	print("TODO CORRECTO")
	quit(0)
