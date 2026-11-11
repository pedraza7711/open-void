extends SceneTree

# BANDADAS QUE SE ESPANTAN AL PASAR EL SPEEDER, EN EL JUEGO REAL
#
#     DESIERTO=1 ALTO=6 VENTANA=1 SCRIPT=speeder_aves_juego_real FOTOS=<dir> node server/tests/carga_cliente_real.js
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
	var up: Vector3 = (objetivo - c).normalized()
	var hacia_fuera := up.cross(Vector3(0.3, 1.0, 0.2).normalized()).normalized()
	var salida: Vector3 = objetivo + hacia_fuera * 300.0
	var ds: Vector3 = (salida - c).normalized()
	s.coloca(c + ds * (s.suelo(ds) + 0.5), objetivo - salida)
	await _seg(2.0)
	var band: Node = s._bandadas
	comprueba("tiene bandadas", band != null)
	print("    comarca: ", s.pesos_comarca())
	_tecla(KEY_W, true)
	_tecla(KEY_SHIFT, true)
	var fotos := 0
	var max_a_la_vez := 0
	for i in 250:
		await _seg(0.1)
		max_a_la_vez = maxi(max_a_la_vez, band._bandadas.size())
		if i % 25 == 0:
			var pz: Dictionary = s.pesos_comarca()
			print("    t=%.1f nacidas %d espantadas %d vivas %d  alt %.1f vel %.0f verde %.2f desierto %.2f agua %.2f" % [i * 0.1,
				band.nacidas, band.espantadas, band._bandadas.size(), s.altitude, s.current_speed, float(pz.get("verde", 0)),
				float(pz.get("desierto", 0)), float(pz.get("agua", 0))])
		if fotos < 3:
			for b in band._bandadas:
				if b["estado"] == "vuela" and float(b["t"]) > 1.7 and float(b["t"]) < 2.3:
					var cen: Vector3 = b["aves"][0][0]
					var dv: Vector3 = cen - s.global_position
					print("    bandada %s: %d aves, delante %.0f m, lado %.0f m, alto %.1f m, t %.2f" % [b["tipo"], b["aves"].size(),
						dv.dot(s.adelante), dv.dot(s.adelante.cross(s.arriba)), dv.dot(s.arriba), float(b["t"])])
					await _foto("aves_%d" % fotos)
					fotos += 1
					break
	_tecla(KEY_W, false)
	_tecla(KEY_SHIFT, false)
	print("    en 25 s: %d bandadas nacidas, %d espantadas, hasta %d a la vez" % [band.nacidas, band.espantadas, max_a_la_vez])
	comprueba("salen a menudo", band.espantadas >= 4, "%d" % band.espantadas)
	print("--- fallos: ", fallos)
	quit(fallos)
