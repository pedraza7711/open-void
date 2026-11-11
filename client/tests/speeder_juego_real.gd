extends SceneTree

# EL SPEEDER DE LA BODEGA, EN EL JUEGO REAL
#
#     DESIERTO=1 ALTO=6 VENTANA=1 SCRIPT=speeder_juego_real FOTOS=<dir> node server/tests/carga_cliente_real.js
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
	# A todo gas, con turbo, 9 s.
	var inicio: Vector3 = s.global_position
	_tecla(KEY_W, true)
	await _seg(3.0)
	await _foto("3_acelera")
	_tecla(KEY_SHIFT, true)
	var max_v := 0.0
	var huecos: Array = []
	for i in 12:
		await _seg(0.5)
		max_v = maxf(max_v, s.rapidez)
		huecos.append((s.global_position - c).length() - s._suelo_en(s.global_position))
	await _foto("4_turbo")
	print("    velocidad max %.1f m/s (%.0f km/h), recorrido %.0f m" % [max_v, max_v * 3.6,
		s.global_position.distance_to(inicio)])
	print("    alturas sobre el suelo: ", huecos.map(func(h): return snappedf(h, 0.01)))
	comprueba("corre a 200 km/h, no mas", max_v > 50.0 and max_v < 56.0, "%.1f m/s" % max_v)
	_tecla(KEY_SHIFT, false)
	# Curva a la izquierda.
	var antes: Vector3 = s.adelante
	_tecla(KEY_A, true)
	await _seg(1.2)
	await _foto("5_curva")
	await _seg(0.8)
	_tecla(KEY_A, false)
	var giro := rad_to_deg(antes.signed_angle_to(s.adelante, s.arriba))
	comprueba("gira a la izquierda", giro > 30.0, "%.0f grados" % giro)
	# Primera persona.
	_tecla(KEY_C, true)
	await _seg(0.05)
	_tecla(KEY_C, false)
	await _seg(1.5)
	await _foto("6_primera_persona")
	_tecla(KEY_C, true)
	await _seg(0.05)
	_tecla(KEY_C, false)
	# Frenar.
	_tecla(KEY_W, false)
	_tecla(KEY_SPACE, true)
	await _seg(3.0)
	_tecla(KEY_SPACE, false)
	comprueba("frena", absf(s.rapidez) < 3.0, "%.1f m/s" % s.rapidez)
	# De vuelta junto a la nave (se lleva el speeder cerca de la rampa) y
	# a guardarlo.
	var junto: Vector3 = raiz.global_transform * Vector3(-3.0, 0.5, 33.0)
	var dj: Vector3 = (junto - c).normalized()
	s.coloca(c + dj * (s.suelo(dj) + 0.5), raiz.global_transform.basis.z)
	await _seg(1.5)
	print("    junto a la rampa: %.1f m, rampa_cerrada=%s, pos %s, quiero %s" % [s.global_position.distance_to(g._pie_rampa()),
		str(nave.get("rampa_cerrada")), str(s.global_position), str(raiz.global_transform * Vector3(-3.0, 0.5, 33.0))])
	comprueba("ofrece guardarlo", g.linea().contains("[J]"), g.linea())
	_tecla(KEY_J, true)
	await _seg(0.05)
	_tecla(KEY_J, false)
	await _seg(0.5)
	comprueba("se baja al guardarlo", p.visible and not s.montado)
	await _seg(3.0)
	await _foto("7_entra")
	await _seg(6.0)
	comprueba("guardado", g.estado == "guardado", g.estado)
	comprueba("vuelve a la bodega", nave.speeder_bodega.visible)
	print("--- fallos: ", fallos)
	quit(fallos)
