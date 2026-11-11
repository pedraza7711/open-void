extends SceneTree

# SPEEDERS DE AMBIENTE, EN EL JUEGO REAL (scripts/SpeedersAmbiente.gd)
#
#     DESIERTO=1 ALTO=6 VENTANA=1 SCRIPT=speeders_ambiente_juego_real FOTOS=<dir> node server/tests/carga_cliente_real.js
#
# PilotoCarga se posa, baja a pie y se aparta de la nave. Se fuerzan unos
# speeders con jinete y se mira que pasen cerca, a media velocidad, a ras
# de suelo (levitando) y que se borren al irse.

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
	# Sin peatones por medio: aqui solo cuentan los speeders.
	var amb: Node = _main.get_node("SpeedersAmbiente")
	var peat: Node = _main.get_node("PeatonesAmbiente")
	peat.set_process(false)
	amb.set_process(false)
	await _seg(3.0)
	_main.dock_in_hangar()
	await _seg(3.0)
	var hi: Node = _main.get("current_hangar_node")
	hi._sale_por_escotilla()
	await _seg(2.0)
	var p: CharacterBody3D = hi.get("fps_pilot")
	var raiz: Node3D = nave.nomad_root
	var arriba: Vector3 = p.up_direction
	var fuera: Vector3 = raiz.global_transform * Vector3(25.0, 0.0, 45.0)
	p.global_position = fuera + arriba * 0.5
	p.setup_orientation(arriba, fuera, raiz.global_transform * Vector3(60.0, 0.0, 120.0))
	await _seg(2.0)
	amb.set_process(true)
	# La ropa y el glb, en segundo plano.
	t0 = Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 30000 and (amb._pool.is_empty() or amb._modelo == null):
		await _seg(0.25)
	comprueba("ropa y modelo cargados", not amb._pool.is_empty() and amb._modelo != null, "%d atuendos" % amb._pool.size())
	amb.set_process(false)

	var pasadas := 0
	var nfoto := 0
	for vuelta in 4:
		var ok: bool = amb.fuerza_speeder()
		comprueba("speeder %d creado" % vuelta, ok)
		if not ok:
			continue
		var sp: Node3D = amb.speeders()[amb.speeders().size() - 1]
		var g: Dictionary = amb._speeders[amb._speeders.size() - 1]
		var cam := get_root().get_viewport().get_camera_3d()
		var d0: float = sp.global_position.distance_to(cam.global_position)
		var d_min := INF
		var hueco_max := 0.0
		var hueco_min := INF
		var vels: Array = []
		var antes: Vector3 = sp.global_position
		var foto_hecha := false
		amb.set_process(true)
		var t := 0.0
		while is_instance_valid(sp) and t < 40.0:
			await process_frame
			var dt := get_root().get_process_delta_time()
			t += dt
			if not is_instance_valid(sp):
				break
			var c: Vector3 = amb._planeta.global_position
			var dir: Vector3 = (sp.global_position - c).normalized()
			var suelo: float = amb._suelo_campo(amb._planeta.global_transform.basis.inverse() * dir)
			var hueco: float = (sp.global_position - c).length() - suelo
			hueco_max = maxf(hueco_max, hueco)
			hueco_min = minf(hueco_min, hueco)
			if dt > 0.0:
				vels.append(sp.global_position.distance_to(antes) / dt)
			antes = sp.global_position
			var d: float = sp.global_position.distance_to(cam.global_position)
			var d_antes := d_min
			d_min = minf(d_min, d)
			# En el punto mas cercano: cuando empieza a alejarse.
			if not foto_hecha and d_antes < 45.0 and d > d_antes + 0.3:
				# Que la camara lo mire.
				p.setup_orientation(p.up_direction, p.global_position, sp.global_position)
				await process_frame
				await _foto("speeder_%d" % nfoto)
				nfoto += 1
				foto_hecha = true
		vels.sort()
		var v_med: float = vels[vels.size() / 2] if not vels.is_empty() else 0.0
		print("    speeder %d: sale a %.0f m, pasa a %.1f m, %.0f km/h, hueco %.2f..%.2f m, off %.1f, dura %.1f s" % [
			vuelta, d0, d_min, v_med * 3.6, hueco_min, hueco_max, float(g["off"]), t])
		comprueba("sale lejos", d0 > 230.0, "%.0f m" % d0)
		comprueba("pasa cerca", d_min < 60.0, "%.1f m" % d_min)
		comprueba("no atropella", d_min > 3.0, "%.1f m" % d_min)
		comprueba("media velocidad", v_med * 3.6 > 75.0 and v_med * 3.6 < 125.0, "%.0f km/h" % (v_med * 3.6))
		comprueba("levita sin meterse en el suelo", hueco_min > 0.2 and hueco_max < 2.5, "%.2f..%.2f" % [hueco_min, hueco_max])
		comprueba("se borra al irse", not is_instance_valid(sp))
		amb.set_process(false)
		if d_min < 60.0:
			pasadas += 1
	comprueba("pasan", pasadas >= 3, "%d de 4" % pasadas)
	print("--- fallos: ", fallos)
	quit(fallos)
