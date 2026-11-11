extends SceneTree

# LA PESCA EN EL JUEGO REAL (lado cliente)
#
#     node server/tests/pesca_cliente_real.js
#     VENTANA=1 FOTOS=<dir> node server/tests/pesca_cliente_real.js
#
# Main.tscn de verdad, con la red de arrastre montada:
#   - llegan los bancos de Jita Prime I y Cardumenes.gd los dibuja cerca;
#   - a 30 m sobre uno: avisa, sale en el radar y el escaneo lo da debajo;
#   - a ras de agua entran peces (s_pesca_pulso) y el HUD lo dice.
# El servidor de pruebas pone la velocidad minima de pesca a 0, y el banco
# deja la nave suspendida con un poco de mando lateral para que no se pose.

const MANDOS := preload("res://tests/_a_los_mandos.gd")
const PRESUMIR := preload("res://tests/_presumir.gd")
const TERRENO := preload("res://scripts/PlanetTerrain.gd")
var PLANETA := (OS.get_environment("PLANETA_ID") if OS.has_environment("PLANETA_ID") else "planet_G0_0_1")  # el planeta lo dice el lanzador (antes, planet_jita_1)

var fallos := 0
var _red: Node
var _main: Node
var _dir := ""
var _pulsos: Array = []
var _seq := 100000


func comprueba(n: String, c: bool, d: String = "") -> void:
	if not c:
		fallos += 1
	print("  ", "OK  " if c else "MAL ", " ", n, "   ", d)


func _initialize() -> void:
	Engine.max_fps = 60
	_dir = OS.get_environment("FOTOS")
	if _dir != "":
		DirAccess.make_dir_recursive_absolute(_dir)
	create_timer(170.0).timeout.connect(func():
		print("  MAL  el banco no termino en 170 s")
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


func _foto(nombre: String) -> void:
	if _dir == "":
		return
	if PRESUMIR.activo() and nombre != "hud":
		PRESUMIR.oculta_hud(self)
	await process_frame
	await process_frame
	get_root().get_texture().get_image().save_png(_dir.path_join(nombre + ".png"))


func _fin() -> void:
	print("")
	print("TODO CORRECTO" if fallos == 0 else "%d FALLOS" % fallos)
	quit(0 if fallos == 0 else 1)


# El banco mas al sol, para que se vea en las fotos (de noche no se ve
# nada), y entre los que estan de dia el de mas peces. Despues, siempre ese.
var _id_banco := ""
func _banco(car: Node, nave: Node3D) -> Dictionary:
	var lista: Array = car._bancos_ahora(nave.global_position)
	for x in lista:
		if _id_banco != "" and str(x["b"].get("id", "")) == _id_banco:
			return x
	var sol := Vector3.ZERO
	for l in get_root().find_children("*", "DirectionalLight3D", true, false):
		if (l as DirectionalLight3D).visible:
			sol = (l as Node3D).global_transform.basis.z
			break
	var mejor: Dictionary = {}
	var mp := -INF
	for x in lista:
		var luz := (x["n"] as Vector3).dot(sol) if sol != Vector3.ZERO else 0.0
		var puntos := luz * 1000.0 + float(x["b"].get("restante", 0))
		if puntos > mp:
			mp = puntos
			mejor = x
	if not mejor.is_empty():
		_id_banco = str(mejor["b"].get("id", ""))
	return mejor


# Pone la nave a `alto` m sobre el agua del banco (mensaje de banco del servidor).
func _sobre(x: Dictionary, alto: float) -> Vector3:
	var pl: Node3D = x["planeta"]
	var n: Vector3 = x["n"]
	var r := float(pl.planet_radius)
	var suelo := TERRENO.surface_radius(n, r, float(pl.terrain_seed), float(pl.sea_level))
	return pl.global_position + n * (suelo + alto)


func _tp(p: Vector3) -> void:
	_red.send_json({"type": "c_prueba_tp", "x": p.x, "y": p.y, "z": p.z})


# Suspendida: mando lateral a un lado y al otro, para no contar como quieta.
func _suspende(seg: float) -> void:
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < seg * 1000.0:
		_seq += 1
		var lado := 0.06 if (int((Time.get_ticks_msec() - t0) / 1000) % 2) == 0 else -0.06
		_red.send_json({"type": "c_flight_input", "strafe": lado, "seq": _seq})
		await _dura(0.1)


func _camara_lado(x: Dictionary, nave: Node3D, lejos: float, alto: float, giro := 0.0) -> Camera3D:
	var cam := get_root().get_viewport().get_camera_3d()
	if cam == null or cam.get_parent() != get_root():
		cam = Camera3D.new()
		cam.far = 20000.0
		get_root().add_child(cam)
	var arriba: Vector3 = x["n"]
	var h: Vector3 = x["h"]
	h = h.rotated(arriba, giro)
	var lado := arriba.cross(h).normalized()
	var centro: Vector3 = x["centro"]
	cam.global_position = centro + lado * lejos + arriba * alto - h * lejos * 0.4
	cam.look_at(centro + arriba * 1.0, arriba)
	cam.make_current()
	return cam


func _arranca() -> void:
	_red = get_root().get_node("NetworkManager")
	_main = (load("res://scenes/Main.tscn") as PackedScene).instantiate()
	get_root().add_child(_main)
	await _dura(0.5)
	if not _red.is_connected_to_host:
		_red.socket.connect_to_url(_red.server_url)
	comprueba("conecta", await _espera(func(): return _red.is_connected_to_host, 20.0))
	_red.send_json({"type": "c_auth", "name": "PilotoPesca", "password": "BancoPesca123"})
	comprueba("entra en la nave", await _espera(func(): return _main.get("local_ship_node") != null, 25.0))
	var nave: Node3D = _main.local_ship_node
	comprueba("se sienta a los mandos", await MANDOS.sienta(self, _main))
	_red.pesca_pulso.connect(func(d): if str(d.get("pescadorId", "")) == _red.local_player_id: _pulsos.append(d))
	var car: Node = _main.get("cardumenes")
	comprueba("MainManager crea los cardumenes", car != null)
	comprueba("llegan los bancos del planeta", await _espera(func(): return _red.get_cardumenes_for_planet(PLANETA).size() > 0, 15.0),
		str(_red.get_cardumenes_for_planet(PLANETA).size()))
	if car == null or not _main.active_ships.has(PLANETA):
		_fin()
		return
	# Los mandos los manda el banco, no el teclado.
	var fc = _main.get("flight_controls")
	if fc:
		fc.set_flight_enabled(false)

	print("--- A 50 m sobre un banco")
	var x := _banco(car, nave)
	comprueba("hay un banco a la vista desde el planeta", not x.is_empty())
	if x.is_empty():
		_fin()
		return
	_tp(_sobre(x, 50.0))
	await _suspende(2.0)
	x = _banco(car, nave)
	var id := str(x["b"].get("id", ""))
	comprueba("lo dibuja", car._vis.has(id), str(car._vis.keys()))
	comprueba("sale en el radar", car.en_radar.size() >= 1, str(car.en_radar.size()))
	var esc: String = car.escaneo()
	comprueba("el escaneo lo da debajo", esc.begins_with("🐟 Cardumen de") and "debajo" in esc, esc)
	var aviso := str(_main.get("_aviso_ext"))
	comprueba("y avisa de como pescarlo", "rasante" in aviso, aviso)
	comprueba("a 50 m el sonar dice que el cable no llega", str(nave.get("pesca")) == "alto", str(nave.get("pesca")))
	comprueba("y el sonar ve el banco", car.en_sonar.size() >= 1, str(car.en_sonar.size()))
	_camara_lado(x, nave, 70.0, 22.0)
	for i in 4:
		await _dura(0.6)
		await _foto("banco_%d" % i)

	print("--- A ras de agua, con la red")
	_tp(_sobre(_banco(car, nave), 3.0))
	var t0 := Time.get_ticks_msec()
	var n := 0
	while Time.get_ticks_msec() - t0 < 8000:
		await _suspende(0.5)
		if n < 4 and Time.get_ticks_msec() - t0 > 1500 * (n + 1):
			_camara_lado(_banco(car, nave), nave, 55.0, 12.0)
			await _foto("pescando_%d" % n)
			n += 1
	comprueba("entran peces", _pulsos.size() >= 3, "%d pulsos" % _pulsos.size())
	comprueba("el sonar dice que pesca", str(nave.get("pesca")) == "pescando", "%s a %s m" % [str(nave.get("pesca")), str(nave.get("altitude"))])
	var red_vis: Node3D = null
	for h in nave.get_children():
		if h.get_script() != null and str(h.get_script().resource_path).ends_with("RedPesca.gd"):
			red_vis = h
	comprueba("la red se ve echada", red_vis != null and red_vis.visible)

	print("--- Con el cable, a 18 m")
	_tp(_sobre(_banco(car, nave), 18.0))
	_pulsos.clear()
	t0 = Time.get_ticks_msec()
	n = 0
	while Time.get_ticks_msec() - t0 < (12000 if PRESUMIR.activo() else 6000):
		# Flotando se va hundiendo: se la vuelve a poner a 18 m.
		_tp(_sobre(_banco(car, nave), 18.0))
		await _suspende(0.5)
		if n < 2 and Time.get_ticks_msec() - t0 > 2000 * (n + 1):
			_camara_lado(_banco(car, nave), nave, 60.0, 20.0)
			await _foto("cable_%d" % n)
			n += 1
		elif PRESUMIR.activo() and n >= 2 and n < 8:
			# Mas cerca y mas bajo, dando la vuelta: la nave, el cable y la red.
			var cam := _camara_lado(_banco(car, nave), nave, 34.0, 3.0 + (n % 2) * 9.0, (n - 2) * 1.05)
			cam.look_at(nave.global_position - (nave.global_position - _main.active_ships[PLANETA].global_position).normalized() * 9.0,
				(nave.global_position - _main.active_ships[PLANETA].global_position).normalized())
			await _foto("p_red_%d" % (n - 2))
			n += 1
	if PRESUMIR.activo():
		# Al pairo: amarizada junto al banco, nivelada sobre las olas, con la red.
		_tp(_sobre(_banco(car, nave), 4.0))
		await _espera(func(): return bool(nave.get("amarizada")), 12.0)
		await _dura(3.0)
		for k in 6:
			var cam := _camara_lado(_banco(car, nave), nave, 40.0 + (k % 2) * 25.0, 4.0 + (k % 3) * 6.0, k * 1.05)
			var arr: Vector3 = (nave.global_position - _main.active_ships[PLANETA].global_position).normalized()
			cam.look_at(nave.global_position + arr * 1.5, arr)
			await _dura(0.8)
			await _foto("p_pairo_%d" % k)
	comprueba("a 18 m tambien entran peces", _pulsos.size() >= 2, "%d pulsos" % _pulsos.size())

	# La pantalla SONAR, dibujada aparte con los datos de la nave.
	var vp := SubViewport.new()
	vp.size = Vector2i(1024, 640)
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	get_root().add_child(vp)
	var mfd: Control = load("res://scripts/MFDLienzo.gd").new()
	mfd.size = Vector2(1024, 640)
	mfd.modo = "nav"
	vp.add_child(mfd)
	for i in 3:
		mfd.datos = nave._datos_avionica()
		mfd.pagina = mfd.paginas().find("SONAR")
		mfd.queue_redraw()
		await _dura(0.3)
	comprueba("la pagina SONAR tiene bancos", (mfd.datos.get("sonar", []) as Array).size() >= 1)
	if _dir != "":
		vp.get_texture().get_image().save_png(_dir.path_join("sonar.png"))
	var aviso2 := str(_main.get("_aviso_ext"))
	comprueba("y el HUD lo cuenta", aviso2.begins_with("🐟 +"), aviso2)
	var especie := str(_pulsos[0].get("especie", "")) if _pulsos.size() > 0 else ""
	comprueba("y van a la bodega", especie != "" and int(_main.ultimo_cargo_hold.get(especie, 0)) > 0,
		str(_main.ultimo_cargo_hold))
	# Vista de cabina con el panel de la bodega.
	var cam_main = _main.get("camera")
	if cam_main:
		cam_main.make_current()
	await _dura(1.0)
	await _foto("hud")
	_fin()
