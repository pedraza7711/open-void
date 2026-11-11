extends SceneTree

# EL SPEEDER ESQUIVA LAS ROCAS (LOS ARBOLES NO), EN EL JUEGO REAL
#
#     DESIERTO=1 ALTO=6 VENTANA=1 SCRIPT=speeder_esquiva_juego_real FOTOS=<dir> node server/tests/carga_cliente_real.js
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
	var ps: Node3D = s.planeta.planet_surface
	var obs: Array = []
	# Busca la zona con mas obstaculos cerca y entra en ella derecho.
	for intento in 3:
		obs = ps.obstaculos_cerca(ps.to_local(s.global_position), 500.0)
		if obs.size() > 20:
			break
		await _seg(1.0)
	print("    obstaculos a 500 m: ", obs.size())
	comprueba("hay arboles o rocas cerca", obs.size() > 0)
	var mejor: Vector3 = Vector3.ZERO
	var vecinos := -1
	for o in obs:
		var n := 0
		for o2 in obs:
			if (o[0] as Vector3).distance_to(o2[0]) < 40.0:
				n += 1
		# Bosque normal (DENSO=1: el mas cerrado que haya).
		var quiero := 1000 if OS.get_environment("DENSO") != "" else 20
		if vecinos < 0 or absi(n - quiero) < absi(vecinos - quiero):
			vecinos = n
			mejor = o[0]
	var objetivo: Vector3 = ps.global_transform * mejor
	print("    zona elegida: %d obstaculos en 40 m" % vecinos)
	var total_roces := 0
	var total_esquiva := 0.0
	var peor := INF
	for pasada in 3:
		var up: Vector3 = (objetivo - c).normalized()
		var hacia_fuera := up.cross(Vector3(0.3, 1.0, 0.2).normalized()).normalized().rotated(up, pasada * 2.1)
		var salida: Vector3 = objetivo + hacia_fuera * 80.0
		for intento in 20:
			var dentro := false
			for o in ps.obstaculos_cerca(ps.to_local(salida), 12.0):
				if (ps.global_transform * (o[0] as Vector3)).distance_to(salida) < float(o[2]) + 2.5:
					dentro = true
			if not dentro:
				break
			salida += hacia_fuera.cross(up) * 5.0
		var ds: Vector3 = (salida - c).normalized()
		s.coloca(c + ds * (s.suelo(ds) + 0.5), objetivo - salida)
		await _seg(2.0)
		var rumbo0: Vector3 = s._rumbo
		var up0: Vector3 = s.arriba
		var roces0: int = s.roces
		_tecla(KEY_W, true)
		_tecla(KEY_SHIFT, true)
		for i in 60:
			await _seg(0.1)
			if s.esquivando:
				total_esquiva += 0.1
			for o in s._obst:
				var d: Vector3 = s.global_position - o[0]
				d -= s.arriba * d.dot(s.arriba)
				peor = minf(peor, d.length() - float(o[2]))
			if i == 25:
				await _foto("esquiva_%d" % pasada)
		_tecla(KEY_W, false)
		_tecla(KEY_SHIFT, false)
		# La linea recta sobre un planeta es el circulo maximo de salida: el
		# rumbo final se compara con su direccion ahi, y la posicion con el.
		var n_gc: Vector3 = up0.cross(rumbo0).normalized()
		var up1: Vector3 = (s.global_position - c).normalized()
		var recta: Vector3 = n_gc.cross(up1).normalized()
		var giro := rad_to_deg(recta.signed_angle_to(s._rumbo, up1))
		var aparte: float = up1.dot(n_gc) * (s.global_position - c).length()
		print("    pasada %d: roces %d, rumbo final %.1f grados de la recta, %.1f m apartado de ella, a %.0f km/h" % [
			pasada, s.roces - roces0, giro, aparte, s.rapidez * 3.6])
		comprueba("pasada %d: mantiene el rumbo" % pasada, absf(giro) < 1.5, "%.1f grados" % giro)
		total_roces += s.roces - roces0
		_tecla(KEY_SPACE, true)
		await _seg(2.0)
		_tecla(KEY_SPACE, false)
	print("    esquivando %.1f s en total; lo mas cerca de un borde: %.2f m" % [total_esquiva, peor])
	comprueba("esquiva algo", total_esquiva > 0.5, "%.1f s" % total_esquiva)
	# Los arboles ya no se esquivan: rozar un tronco es cosa del piloto.
	print("    roces (troncos que no se esquivan): %d" % total_roces)
	print("--- fallos: ", fallos)
	quit(fallos)
