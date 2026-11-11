extends SceneTree

# LA SENSACION DE VELOCIDAD EN PRIMERA PERSONA, EN EL JUEGO REAL
#
#     DESIERTO=1 ALTO=6 VENTANA=1 SCRIPT=speeder_velocidad_juego_real FOTOS=<dir> node server/tests/carga_cliente_real.js
#
# PilotoCarga se posa en el desierto, sale por la rampa, saca el speeder
# ([J]), lo monta ([E]), corre a ras de suelo, gira, frena y vuelve a
# guardarlo en la bodega. Comprueba que levita a su altura, que alcanza
# velocidad y que al final vuelve a estar en la bodega.

var _main: Node = null
var fallos := 0
var _fotos := ""


func _initialize() -> void:
	get_root().size = Vector2i(1280, 720)
	_arranca.call_deferred()


func _seg(s: float) -> void:
	await create_timer(s).timeout


func comprueba(n: String, c: bool, d: String = "") -> void:
	if not c:
		fallos += 1
	print("  ", "OK  " if c else "MAL ", " ", n, "   ", d)


func _foto(nombre: String) -> void:
	if _fotos == "":
		return
	await RenderingServer.frame_post_draw
	get_root().get_texture().get_image().save_png(_fotos.path_join(nombre + ".png"))
	print("    foto ", nombre)


func _tecla(k: Key, si: bool) -> void:
	var e := InputEventKey.new()
	e.keycode = k
	e.physical_keycode = k
	e.pressed = si
	Input.parse_input_event(e)


func _arranca() -> void:
	_fotos = OS.get_environment("FOTOS")
	if _fotos != "":
		DirAccess.make_dir_recursive_absolute(_fotos)
	var red: Node = get_root().get_node("NetworkManager")
	_main = (load("res://scenes/Main.tscn") as PackedScene).instantiate()
	get_root().add_child(_main)
	await _seg(0.5)
	if not red.is_connected_to_host:
		red.socket.connect_to_url(red.server_url)
	var t0 := Time.get_ticks_msec()
	while not red.is_connected_to_host and Time.get_ticks_msec() - t0 < 20000:
		await process_frame
	red.send_json({"type": "c_auth", "name": "PilotoCarga", "password": "BancoIFCS123"})
	var nave: Node3D = null
	t0 = Time.get_ticks_msec()
	var pedido := false
	while Time.get_ticks_msec() - t0 < 60000:
		await _seg(0.5)
		nave = _main.get("local_ship_node")
		if not pedido and is_instance_valid(nave) and Time.get_ticks_msec() - t0 > 4000:
			red.send_land()
			pedido = true
		if is_instance_valid(nave) and bool(nave.get("is_landed")):
			break
	comprueba("posada", is_instance_valid(nave) and bool(nave.get("is_landed")))
	comprueba("speeder en la bodega", is_instance_valid(nave.get("speeder_bodega")))
	await _seg(3.0)
	_main.dock_in_hangar()
	await _seg(3.0)
	var hi: Node = _main.get("current_hangar_node")
	hi._sale_por_escotilla()
	await _seg(2.0)
	var p: CharacterBody3D = hi.get("fps_pilot")
	var g: Node = hi.get("_garaje")
	comprueba("hay garaje", g != null)
	if g == null:
		quit(1)
		return
	var arriba: Vector3 = p.up_direction
	var pie: Vector3 = g._pie_rampa()
	var raiz: Node3D = nave.nomad_root
	var fuera: Vector3 = raiz.global_transform * Vector3(7.5, 0.0, 21.0)
	p.global_position = fuera + arriba * 0.3
	p.setup_orientation(arriba, fuera, raiz.global_transform * Vector3(0.0, 1.0, 22.0))
	await _seg(1.0)
	print("    linea: ", g.linea())
	comprueba("ofrece sacarlo", g.linea().contains("[J]"), g.linea())
	_tecla(KEY_J, true)
	await _seg(0.05)
	_tecla(KEY_J, false)
	await _seg(2.6)
	comprueba("saliendo", g.estado == "saliendo", g.estado)
	await _foto("1_sale_por_la_rampa")
	await _seg(4.0)
	comprueba("fuera", g.estado == "fuera", g.estado)
	var s: Node3D = g.speeder
	await _seg(1.5)
	var c: Vector3 = s.planeta.global_position
	var hueco: float = (s.global_position - c).length() - s._suelo_en(s.global_position)
	comprueba("posado en sus patines", absf(hueco) < 0.25, "%.2f m" % hueco)
	comprueba("bodega vacia", not nave.speeder_bodega.visible)
	# Junto al speeder, mirandolo.
	var lado: Vector3 = s.punto_bajada()
	p.global_position = lado
	p.setup_orientation(s.arriba, lado, s.global_position)
	await _seg(0.8)
	await _foto("2_aparcado")
	comprueba("ofrece montar", g.linea().contains("[E]"), g.linea())
	comprueba("monta", g.interactua())
	await _seg(1.5)
	hueco = (s.global_position - c).length() - s._suelo_en(s.global_position)
	comprueba("levita", absf(hueco - s.LEVITA) < 0.15, "%.2f m" % hueco)
	_tecla(KEY_C, true)
	await _seg(0.05)
	_tecla(KEY_C, false)
	await _seg(1.0)
	comprueba("primera persona", s.primera_persona)
	await _foto("vel_0_parado")
	comprueba("parado, sin efecto", s.fuerza_velocidad < 0.02, "%.2f" % s.fuerza_velocidad)
	_tecla(KEY_W, true)
	var medio := false
	for i in 80:
		await _seg(0.1)
		if not medio and s.rapidez * 3.6 > 115.0:
			medio = true
			print("    a %.0f km/h: efecto %.2f" % [s.rapidez * 3.6, s.fuerza_velocidad])
			await _foto("vel_1_medio")
			_tecla(KEY_SHIFT, true)
	await _seg(1.5)
	print("    a %.0f km/h: efecto %.2f" % [s.rapidez * 3.6, s.fuerza_velocidad])
	await _foto("vel_2_tope")
	comprueba("a 200 km/h, efecto a tope", s.fuerza_velocidad > 0.9, "%.2f" % s.fuerza_velocidad)
	# Gira la cabeza: el punto de fuga sigue al camino, no a la mirada.
	var fuga0: Vector2 = s._punto_fuga()
	s._mira = Vector2(0.6, 0.0)
	await _seg(0.2)
	var fuga1: Vector2 = s._punto_fuga()
	await _foto("vel_3_cabeza_girada")
	comprueba("al girar la cabeza, la fuga se queda en el camino", absf(fuga1.x - fuga0.x) > 0.2, "%s -> %s" % [fuga0, fuga1])
	s._mira = Vector2.ZERO
	await _seg(0.2)
	_tecla(KEY_C, true)
	await _seg(0.05)
	_tecla(KEY_C, false)
	await _seg(1.5)
	comprueba("en tercera persona, sin efecto", s.fuerza_velocidad < 0.05, "%.2f" % s.fuerza_velocidad)
	_tecla(KEY_W, false)
	_tecla(KEY_SHIFT, false)
	print("--- fallos: ", fallos)
	quit(fallos)
