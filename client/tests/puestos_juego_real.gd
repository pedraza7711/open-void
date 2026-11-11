extends SceneTree

# LOS PUESTOS DE CARGA EN EL JUEGO REAL (lado cliente)
#
#     VENTANA=1 FOTOS=<dir> node server/tests/puestos_cliente_real.js
#
# Main.tscn de verdad. El piloto empieza 40 m sobre la pista de un puesto:
#   - el puesto se monta (modelo, cubierta, colisiones);
#   - la nave baja con el IFCS (Ctrl) y se posa en la pista: el servidor la da
#     por posada EN EL PUESTO (landedPuestoId) y a la cota del plano;
#   - el piloto se baja (H), pisa la cubierta a la altura del plano y camina
#     por ella sin hundirse ni flotar.

const MANDOS := preload("res://tests/_a_los_mandos.gd")
const PatchTerrain = preload("res://scripts/PlanetTerrain.gd")

var fallos := 0
var _red: Node
var _main: Node
var _nave: Node3D
var _puesto_id := ""


func comprueba(n: String, c: bool, d: String = "") -> void:
	if not c:
		fallos += 1
	print("  ", "OK  " if c else "MAL ", " ", n, "   ", d)


func _initialize() -> void:
	_puesto_id = OS.get_environment("PUESTO_ID")
	Engine.max_fps = 60
	create_timer(200.0).timeout.connect(func():
		print("  MAL  el banco no termino en 200 s")
		quit(1))
	_arranca.call_deferred()


func _espera(cond: Callable, seg: float) -> bool:
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < seg * 1000.0:
		if cond.call():
			return true
		await process_frame
	return cond.call()


func _dura(seg: float) -> void:
	await _espera(func(): return false, seg)


func _tecla(k: Key, pulsada: bool) -> void:
	var e := InputEventKey.new()
	e.keycode = k
	e.physical_keycode = k
	e.pressed = pulsada
	Input.parse_input_event(e)


func _foto(nombre: String) -> void:
	var dir := OS.get_environment("FOTOS")
	if dir == "" or DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	get_root().get_texture().get_image().save_png(dir.path_join(nombre + ".png"))


func _fin() -> void:
	print("")
	print("TODO CORRECTO" if fallos == 0 else "%d FALLOS" % fallos)
	quit(0 if fallos == 0 else 1)


func _planeta() -> Node3D:
	var naves: Dictionary = _main.get("active_ships")
	return naves.get((OS.get_environment("PLANETA_ID") if OS.has_environment("PLANETA_ID") else "planet_G0_0_1")) if naves else null


func _suelo(p: Vector3) -> float:
	var planeta := _planeta()
	var dir := (p - planeta.global_position).normalized()
	var pu: Dictionary = _red.find_puesto(_puesto_id)
	if not pu.has("plano"):
		return _red.suelo_de_puesto(pu, dir)
	# Desde el wipe del 15/10/2026 todo puesto es un PUEBLO: sin losa, el suelo es
	# el relieve allanado a la cota del pueblo (como en pueblo_real.gd).
	var dl: Vector3 = planeta.global_transform.basis.inverse() * dir
	var R: float = planeta.planet_radius
	var r_t: float = PatchTerrain.surface_radius(dl, R, planeta.terrain_seed, planeta.sea_level)
	var pid := (OS.get_environment("PLANETA_ID") if OS.has_environment("PLANETA_ID") else "planet_G0_0_1")
	return _red.nivela_casas(_red.get_allanados_for_planet(pid), dl, R, r_t)


func _en_puesto_centro() -> Vector3:
	var pu: Dictionary = _red.find_puesto(_puesto_id)
	var n := Vector3(float(pu["nx"]), float(pu["ny"]), float(pu["nz"]))
	return _planeta().global_position + n * float(pu["deckRadius"])


func _altura(p: Vector3) -> float:
	var planeta := _planeta()
	return (p - planeta.global_position).length() - _suelo(p)


func _arranca() -> void:
	_red = get_root().get_node("NetworkManager")
	_main = (load("res://scenes/Main.tscn") as PackedScene).instantiate()
	get_root().add_child(_main)
	await _dura(0.5)
	if not _red.is_connected_to_host:
		_red.socket.connect_to_url(_red.server_url)
	var con := await _espera(func(): return _red.is_connected_to_host, 20.0)
	comprueba("conecta", con)
	_red.send_json({"type": "c_auth", "name": "PilotoPuesto", "password": "BancoIFCS123"})
	var lista := await _espera(func():
		var n = _main.get("local_ship_node")
		return n != null and n.prediccion.activa and _planeta() != null, 25.0)
	_nave = _main.get("local_ship_node")
	comprueba("la nave aparece volando sobre el planeta", lista)
	if not lista:
		_fin()
		return
	# Se arranca de pie dentro de la nave: hay que sentarse para volar.
	comprueba("se sienta a los mandos", await MANDOS.sienta(self, _main))

	print("--- El puesto se monta ---")
	comprueba("el servidor manda la distribucion de los cinco tipos", _red.puestos_modelos.size() == 5,
		str(_red.puestos_modelos.keys()))
	comprueba("el planeta trae sus diez puestos (o mas)", _red.get_puestos_for_planet((OS.get_environment("PLANETA_ID") if OS.has_environment("PLANETA_ID") else "planet_G0_0_1")).size() >= 10)
	var montado := await _espera(func():
		var pc = _planeta().get("planet_puestos")
		return pc != null and pc.nodo_de(_puesto_id) != null, 20.0)
	comprueba("el puesto se construye al acercarse", montado)
	var nodo: Node3D = _planeta().planet_puestos.nodo_de(_puesto_id) if montado else null
	if nodo != null:
		# Un pueblo (PuebloDesierto / pueblos de la nieve), no la plataforma de antes.
		comprueba("es un pueblo, sin losa", nodo.get_node_or_null("Pueblo") != null and nodo.get_node_or_null("Cubierta") == null)
		var est := nodo.find_child("Estructura", true, false)
		comprueba("con colision de edificios", est != null and est.get_child_count() > 20,
			"%d cajas" % (est.get_child_count() if est else 0))
		comprueba("balizas de la pista encontradas", (nodo.get_meta("balizas", []) as Array).size() >= 8,
			str((nodo.get_meta("balizas", []) as Array).size()))
		comprueba("luces de bahia encontradas", (nodo.get_meta("luces_bahia", {}) as Dictionary).size() >= 1)
		# El origen del pueblo (y=0 del holder) esta a la cota del allanado.
		var p_holder := nodo.global_position
		comprueba("el pueblo esta a ras del suelo allanado", absf(_altura(p_holder)) < 0.3,
			"%.3f m" % _altura(p_holder))
	await _dura(1.0)
	await _foto("puesto_aire")
	# Vista de conjunto: una camara de foto en el marco del puesto.
	if nodo != null and OS.get_environment("FOTOS") != "":
		var cam_prev := get_root().get_camera_3d()
		var cam := Camera3D.new()
		nodo.add_child(cam)
		cam.far = 20000.0
		cam.position = Vector3(55.0, 32.0, 85.0)
		cam.look_at(nodo.to_global(Vector3(0.0, 0.0, 12.0)), nodo.global_transform.basis.y)
		cam.current = true
		await _dura(0.8)
		await _foto("puesto_vista")
		cam.position = Vector3(-12.0, 3.0, 40.0)
		cam.look_at(nodo.to_global(Vector3(2.0, 1.0, 10.0)), nodo.global_transform.basis.y)
		await _dura(0.5)
		await _foto("puesto_muelle")
		cam.current = false
		cam.queue_free()
		if cam_prev:
			cam_prev.current = true

	print("--- Aterrizaje en la pista ---")
	comprueba("empieza en el aire", _altura(_nave.global_position) > 25.0, "%.1f m" % _altura(_nave.global_position))
	# Como lo haria un piloto: nivelar (J) y modo precision (B, B), y bajar.
	_tecla(KEY_J, true)
	await process_frame
	_tecla(KEY_J, false)
	await _espera(func(): return bool(_nave.ifcs_estado.get("nivelar", false)), 2.0)
	for k in range(2):
		_tecla(KEY_B, true)
		await process_frame
		_tecla(KEY_B, false)
		await _dura(0.3)
	await _dura(2.0)
	_tecla(KEY_CTRL, true)
	var t_baja := Time.get_ticks_msec()
	var ultimo := 0
	while not _nave.is_landed and Time.get_ticks_msec() - t_baja < 45000:
		await process_frame
		if Time.get_ticks_msec() - ultimo > 3000:
			ultimo = Time.get_ticks_msec()
			print("  medida bajando: altura sobre el suelo %.2f m, v %.1f m/s, modo %s" % [
				_altura(_nave.global_position), _nave.prediccion.velocidad().length(), str(_nave.ifcs_estado.get("modo", ""))])
	var posada: bool = _nave.is_landed
	_tecla(KEY_CTRL, false)
	comprueba("se posa", posada, "altura %.2f m" % _altura(_nave.global_position))
	await _dura(1.0)
	comprueba("el servidor la da posada EN EL PUESTO", _nave.landed_puesto_id == _puesto_id, _nave.landed_puesto_id)
	await _foto("puesto_posada")

	print("--- A pie por el pueblo ---")
	_tecla(KEY_H, true)
	await process_frame
	_tecla(KEY_H, false)
	var a_pie := await _espera(func():
		var h = _main.get("current_hangar_node")
		return h != null and h.get("fps_pilot") != null and is_instance_valid(h.fps_pilot), 10.0)
	comprueba("se baja de la nave", a_pie)
	if not a_pie:
		_fin()
		return
	var hangar = _main.current_hangar_node
	if bool(hangar._dentro_de_nave):
		# El explorador tiene bodega: se baja DENTRO y sale por la escotilla
		await _dura(1.0)
		var ni: Node3D = hangar._nave_interior
		hangar.fps_pilot.setup_orientation(ni.global_transform.basis.y, ni.to_global(Vector3(0.4, 0.05, 0.0)), ni.to_global(Vector3(-2.0, 0.05, 0.0)))
		await _espera(func(): return bool(hangar._near_salida_interior), 3.0)
		_tecla(KEY_E, true)
		await process_frame
		await process_frame
		_tecla(KEY_E, false)
		comprueba("sale por la escotilla", await _espera(func(): return not bool(hangar._dentro_de_nave), 5.0))
	var piloto: CharacterBody3D = _main.current_hangar_node.fps_pilot
	await _dura(1.5)
	var h0 := _altura(piloto.global_position)
	comprueba("de pie sobre el suelo del pueblo", absf(h0) < 0.35, "pies a %.3f m del plano" % h0)
	# De lado respecto a la nave: al pie de la rampa se esta cerca del borde
	# de la plataforma (la pista esta fuera, lejos del muelle) y de frente
	# esta el casco, que ya no se atraviesa. Aqui se mide andar SOBRE la
	# cubierta, asi que se va en paralelo a la nave, hacia el lado del
	# centro del puesto.
	var a_nave: Vector3 = _main.local_ship_node.global_position - piloto.global_position
	var lado: Vector3 = piloto.up_direction.cross(a_nave).normalized()
	if lado.dot(_en_puesto_centro() - piloto.global_position) < 0.0:
		lado = -lado
	piloto.setup_orientation(piloto.up_direction, piloto.global_position, piloto.global_position + lado * 10.0)
	var p0 := piloto.global_position
	_tecla(KEY_W, true)
	var peor := 0.0
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 3000:
		await process_frame
		peor = maxf(peor, absf(_altura(piloto.global_position)))
	_tecla(KEY_W, false)
	var andado := piloto.global_position.distance_to(p0)
	comprueba("camina", andado > 3.0, "%.1f m" % andado)
	comprueba("sin hundirse ni flotar al caminar", peor < 0.35, "peor %.3f m" % peor)
	await _foto("puesto_a_pie")
	# Mirar hacia atras para ver la nave y el edificio.
	var e := InputEventMouseMotion.new()
	e.relative = Vector2(900, 60)
	get_root().push_input(e)
	await _dura(0.6)
	await _foto("puesto_a_pie_2")
	_fin()
