extends SceneTree

# PARA JUGARLA A MANO: no prueba nada, solo te deja delante de la estacion.
#
#     ESTACION=1 NIVEL=3 JUGAR=1 SCRIPT=estacion_jugar VENTANA=1 node server/tests/carga_cliente_real.js
#
# Arranca el juego, entra como PilotoCarga (la nave parada a 100 m de una
# estacion abandonada) y te da los mandos: [H] para acoplarte y a jugar.
# Se cierra cerrando la ventana.

func _initialize() -> void:
	get_root().size = Vector2i(1600, 900)
	_arranca.call_deferred()


func _arranca() -> void:
	var red: Node = get_root().get_node("NetworkManager")
	var main: Node = (load("res://scenes/Main.tscn") as PackedScene).instantiate()
	get_root().add_child(main)
	await create_timer(0.5).timeout
	if not red.is_connected_to_host:
		red.socket.connect_to_url(red.server_url)
	var t0 := Time.get_ticks_msec()
	while not red.is_connected_to_host and Time.get_ticks_msec() - t0 < 20000:
		await process_frame
	red.send_json({"type": "c_auth", "name": "PilotoCarga", "password": "BancoIFCS123"})
	print("Listo: acercate si hace falta, para la nave y pulsa [H] para entrar en la estacion.")
