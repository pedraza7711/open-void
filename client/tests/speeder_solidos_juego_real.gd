extends SceneTree

# EL SPEEDER NO ATRAVIESA NAVES NI EDIFICIOS, EN EL JUEGO REAL
#
#     DESIERTO=1 ALTO=6 VENTANA=1 SCRIPT=speeder_solidos_juego_real FOTOS=<dir> node server/tests/carga_cliente_real.js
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
	var espacio := s.get_world_3d().direct_space_state
	# --- Contra la Freelancer posada, de frente y a toda velocidad ---
	var centro_nave: Vector3 = raiz.global_transform * Vector3(0.0, 3.0, 0.0)
	var up: Vector3 = (centro_nave - c).normalized()
	var salida: Vector3 = raiz.global_transform * Vector3(-70.0, 0.0, 6.0)
	var ds: Vector3 = (salida - c).normalized()
	for pasada in 2:
		var dsal: Vector3 = (raiz.global_transform * Vector3(-70.0 if pasada == 0 else 70.0, 0.0, 6.0 - pasada * 10.0) - c).normalized()
		s.coloca(c + dsal * (s.suelo(dsal) + 0.5), centro_nave - (c + dsal * s.suelo(dsal)))
		await _seg(1.0)
		var dentro := 0
		var choques0: int = s.choques
		_tecla(KEY_W, true)
		_tecla(KEY_SHIFT, true)
		for i in 70:
			await _seg(0.1)
			for h in [0.8, 1.5]:
				var q := PhysicsPointQueryParameters3D.new()
				q.position = s.global_position + s.arriba * h
				q.collision_mask = 16
				var hits := espacio.intersect_point(q, 1)
				if not hits.is_empty():
					dentro += 1
					if dentro <= 4:
						print("      dentro en %s (h %.1f), choca con %s, vel %.0f km/h, chocando %s" % [
							str(raiz.global_transform.affine_inverse() * s.global_position), h,
							str(hits[0]["collider"].name), s.rapidez * 3.6, str(s._chocando)])
			if pasada == 0 and i == 12:
				await _foto("solidos_nave")
		_tecla(KEY_W, false)
		_tecla(KEY_SHIFT, false)
		_tecla(KEY_SPACE, true)
		await _seg(1.5)
		_tecla(KEY_SPACE, false)
		print("    nave, pasada %d: dentro del casco %d veces, esquivando, choques %d" % [pasada, dentro, s.choques - choques0])
		comprueba("nave, pasada %d: no se mete en el casco" % pasada, dentro == 0, "%d" % dentro)
	# --- Por una ciudad ---
	var pid := str(s.planeta.player_id)
	var datos: Dictionary = red.planet_cities.get(pid, {})
	var ciudad: Dictionary = {}
	var mejor := INF
	for cc in datos.get("cities", []):
		var nc := Vector3(float(cc["nx"]), float(cc["ny"]), float(cc["nz"])).normalized()
		var dd := nc.distance_to(s.arriba)
		if dd < mejor:
			mejor = dd
			ciudad = cc
	comprueba("hay una ciudad", not ciudad.is_empty())
	var ncity := Vector3(float(ciudad["nx"]), float(ciudad["ny"]), float(ciudad["nz"])).normalized()
	var lado_c := ncity.cross(Vector3(0.3, 1.0, 0.2).normalized()).normalized()
	var afuera := (c + ncity * float(s.planeta.planet_radius) + lado_c * 650.0 - c).normalized()
	s.coloca(c + afuera * (s.suelo(afuera) + 0.5), -lado_c)
	await _seg(6.0)
	var edif := 0
	for o in s._obst:
		if float(o[2]) > 2.5:
			edif += 1
	print("    obstaculos grandes cerca (edificios y rocas): ", edif)
	for k in 3:
		var qq := PhysicsShapeQueryParameters3D.new()
		qq.shape = s._caja_choque
		qq.collision_mask = s.MASCARA_SOLIDOS
		qq.exclude = s._propios
		qq.transform = Transform3D(Basis(s.adelante.cross(s.arriba).normalized(), s.arriba, -s.adelante),
			s.global_position + s.arriba * (s.CAJA_SUELO + s.CAJA_TAM.y * 0.5))
		for r in espacio.intersect_shape(qq, 6):
			var col: Object = r["collider"]
			print("      toca: ", col.name, " ", col.get_path() if col is Node else "", " capa ", col.get("collision_layer"))
		print("    vel %.1f, pos %s, choques %d" % [s.rapidez, str(s.global_position), s.choques])
		await _seg(0.5)
	var dentro_e := 0
	var esq := 0.0
	_tecla(KEY_W, true)
	for i in 160:
		await _seg(0.1)
		if s.esquivando:
			esq += 0.1
		for o in s._obst:
			if float(o[2]) < 4.0:
				continue
			var d: Vector3 = s.global_position - o[0]
			d -= s.arriba * d.dot(s.arriba)
			if d.length() < float(o[2]) * 0.6:
				dentro_e += 1
		if i == 40 or i == 90:
			await _foto("solidos_ciudad_%d" % i)
	_tecla(KEY_W, false)
	print("    ciudad: esquivando %.1f s, dentro de un edificio %d veces" % [esq, dentro_e])
	comprueba("ciudad: no atraviesa edificios", dentro_e == 0, "%d" % dentro_e)
	print("--- fallos: ", fallos)
	quit(fallos)
