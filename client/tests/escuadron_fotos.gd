extends SceneTree

# EL ESCUADRON EN EL JUEGO REAL, EN FOTOS. No prueba nada: saca capturas.
#
#     VECINO=1 ESCUADRON=1 SCRIPT=escuadron_fotos VENTANA=1 FOTOS=<dir> node server/tests/carga_cliente_real.js
#
# Entra como PilotoCarga en el espacio de Jita con la Freelancer de "Vecino"
# al lado (server/tests/_companero_cabina.js), que ya tiene escuadron con
# "Kira" (en Amamake, _companero_lejos.js) y le invita. Fotos:
#   invitacion.png   la invitacion de Vecino, con Aceptar y Rechazar
#   ficha.png        Vecino fijado: su ficha, Ficha/Invitar en el objetivo,
#                    la lista del escuadron (Kira en Amamake) y el rombo
#   formacion.png    Vecino pide formacion: la nave se pone sola en su V
#   panel_f6.png     el panel de escuadron y amigos
#   mapa.png         el mapa F4 abierto en el sistema de Kira

const MANDOS := preload("res://tests/_a_los_mandos.gd")

var _salida := ""


func _initialize() -> void:
	get_root().size = Vector2i(1600, 900)
	_salida = OS.get_environment("FOTOS")
	if _salida == "":
		_salida = "user://escuadron_fotos"
	DirAccess.make_dir_recursive_absolute(_salida)
	_arranca.call_deferred()


func _espera(s: float) -> void:
	await create_timer(s).timeout


func _foto(nombre: String) -> void:
	await process_frame
	await process_frame
	get_root().get_texture().get_image().save_png(_salida + "/" + nombre)
	print("  foto: ", _salida + "/" + nombre)


func _hasta(cond: Callable, s: float) -> bool:
	var t0 := Time.get_ticks_msec()
	while not cond.call() and Time.get_ticks_msec() - t0 < s * 1000.0:
		await process_frame
	return cond.call()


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

	var esc: Node = main.get("escuadron")
	var chat: Node = main.get_node_or_null("Chat")
	if esc == null or chat == null:
		print("  MAL  falta Escuadron.gd o Chat.gd en la escena")
		quit(1)
		return

	# A los mandos (el juego arranca con el piloto de pie en la nave: asi la
	# nave cuenta como aparcada y no puede entrar en formacion).
	if not await MANDOS.sienta(self, main):
		print("  MAL  no se sienta a los mandos")
	# Que llegue la invitacion de Vecino.
	if not await _hasta(func(): return not esc.invitacion.is_empty(), 25.0):
		print("  MAL  no llega la invitacion")
	await _espera(0.5)
	await _foto("invitacion.png")
	esc.responde(true)
	await _espera(1.0)
	chat._comando("/amigo Vecino")
	chat._comando("/amigo Kira")
	chat._al_enviar("/g ¡A la orden! Me pongo detrás.")
	await _espera(2.0)

	# Fijar la nave de Vecino: su ficha y los botones del objetivo.
	var vecino_id := ""
	for id in main.active_ships:
		var n = main.active_ships[id]
		if is_instance_valid(n) and str(n.get("ship_name")) == "Vecino":
			vecino_id = id
	if vecino_id == "":
		print("  MAL  no se ve la nave del vecino")
	else:
		main.lock_target_by_id(vecino_id)
		await _hasta(func(): return esc._ficha_panel.visible, 6.0)
		await _espera(1.0)
		await _foto("ficha.png")

	# Vecino pide formacion a los 4 s de entrar: la nave va sola a su V.
	await _hasta(func(): return str(main.get("current_formacion_id")) == vecino_id and vecino_id != "", 15.0)
	await _hasta(func(): return str(main.get("formacion_estado")) == "en_formacion", 20.0)
	await _espera(2.0)
	await _foto("formacion.png")
	print("  formacion: ", main.get("current_formacion_id"), " ", main.get("formacion_estado"))

	esc.abre_panel()
	await _espera(1.5)
	await _foto("panel_f6.png")
	esc.cierra_panel()

	esc.ir_al_sistema("Amamake")
	await _hasta(func(): return main.mapa_galactico._elegida == "Amamake", 8.0)
	await _espera(1.0)
	await _foto("mapa.png")
	main.mapa_galactico.cierra()

	print("TODO CORRECTO")
	quit(0)
