extends SceneTree

# EL SALVAMENTO EN EL JUEGO REAL (lado cliente)
#
#     node server/tests/salvamento_cliente_real.js
#     VENTANA=1 FOTOS=<dir> node server/tests/salvamento_cliente_real.js
#
# Main.tscn de verdad. El banco pide incidentes al servidor de pruebas
# (c_prueba_salvamento) hasta que le cae uno de dia, para que se vea:
#   - un naufragio: lo dibuja, sale en el radar y en el escaneo; amarizando
#     al lado, se le lanza el cabo solo y el naufrago sube a bordo;
#   - un pecio: lo dibuja, encallado y con sus boyas.

const MANDOS := preload("res://tests/_a_los_mandos.gd")
const PRESUMIR := preload("res://tests/_presumir.gd")
const TERRENO := preload("res://scripts/PlanetTerrain.gd")
var PLANETA := (OS.get_environment("PLANETA_ID") if OS.has_environment("PLANETA_ID") else "planet_G0_0_1")  # el planeta lo dice el lanzador (antes, planet_jita_1)

var fallos := 0
var _red: Node
var _main: Node
var _dir := ""
var _creados: Array = []
var _resultados: Array = []


func comprueba(n: String, c: bool, d: String = "") -> void:
	if not c:
		fallos += 1
	print("  ", "OK  " if c else "MAL ", " ", n, "   ", d)


func _initialize() -> void:
	Engine.max_fps = 60
	_dir = OS.get_environment("FOTOS")
	if _dir != "":
		DirAccess.make_dir_recursive_absolute(_dir)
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


func _foto(nombre: String) -> void:
	if _dir == "":
		return
	if PRESUMIR.activo():
		PRESUMIR.oculta_hud(self)
	await process_frame
	await process_frame
	get_root().get_texture().get_image().save_png(_dir.path_join(nombre + ".png"))


func _fin() -> void:
	print("")
	print("TODO CORRECTO" if fallos == 0 else "%d FALLOS" % fallos)
	quit(0 if fallos == 0 else 1)


func _sol() -> Vector3:
	for l in get_root().find_children("*", "DirectionalLight3D", true, false):
		if (l as DirectionalLight3D).visible:
			return (l as Node3D).global_transform.basis.z
	return Vector3.ZERO


# Pide incidentes hasta que cae uno de dia (o se rinde y se queda el ultimo).
func _pide(tipo: String) -> Dictionary:
	var pl: Node3D = _main.active_ships[PLANETA]
	var sol := _sol()
	var ultimo: Dictionary = {}
	for i in 14:
		var n0 := _creados.size()
		_red.send_json({"type": "c_prueba_salvamento", "planetId": PLANETA, "tipo": tipo})
		await _espera(func(): return _creados.size() > n0, 4.0)
		if _creados.size() == n0:
			continue
		ultimo = _creados[-1]
		var n := pl.global_basis * Vector3(float(ultimo["nx"]), float(ultimo["ny"]), float(ultimo["nz"]))
		if sol == Vector3.ZERO or n.normalized().dot(sol) > 0.35:
			break
	return ultimo


func _en_mundo(pl: Node3D, n: Vector3, alto: float) -> Vector3:
	var r := float(pl.planet_radius)
	return pl.global_position + n * (TERRENO.surface_radius(n, r, float(pl.terrain_seed), float(pl.sea_level)) + alto)


func _camara(pl: Node3D, n: Vector3, lejos: float, alto: float, giro := 0.0) -> void:
	var cam := get_root().get_viewport().get_camera_3d()
	if cam == null or cam.get_parent() != get_root():
		cam = Camera3D.new()
		cam.far = 20000.0
		get_root().add_child(cam)
	var centro := _en_mundo(pl, n, 0.0)
	var lado := n.cross(Vector3.UP if absf(n.y) < 0.9 else Vector3.RIGHT).normalized().rotated(n, giro)
	cam.global_position = centro + lado * lejos + n * alto
	cam.look_at(centro + n * 1.0, n)
	cam.make_current()


func _arranca() -> void:
	_red = get_root().get_node("NetworkManager")
	_main = (load("res://scenes/Main.tscn") as PackedScene).instantiate()
	get_root().add_child(_main)
	await _dura(0.5)
	if not _red.is_connected_to_host:
		_red.socket.connect_to_url(_red.server_url)
	comprueba("conecta", await _espera(func(): return _red.is_connected_to_host, 20.0))
	_red.send_json({"type": "c_auth", "name": "PilotoSalvamento", "password": "BancoSalva123"})
	comprueba("entra en la nave", await _espera(func(): return _main.get("local_ship_node") != null, 25.0))
	var nave: Node3D = _main.local_ship_node
	comprueba("se sienta a los mandos", await MANDOS.sienta(self, _main))
	_red.salvamento_resultado.connect(func(d): _resultados.append(d))
	var sal: Node = _main.get("salvamento")
	comprueba("MainManager crea el salvamento", sal != null)
	comprueba("ve el planeta", await _espera(func(): return _main.active_ships.has(PLANETA), 15.0))
	if sal == null or not _main.active_ships.has(PLANETA):
		_fin()
		return
	var fc = _main.get("flight_controls")
	if fc:
		fc.set_flight_enabled(false)
	# Lo que crea el banco se ve llegar en la lista del sistema (s_salvamento).
	var pl: Node3D = _main.active_ships[PLANETA]

	print("--- Un naufragio")
	var visto_ids := {}
	var vigila := func():
		for inc in _red.salvamento:
			if not visto_ids.has(str(inc["id"])):
				visto_ids[str(inc["id"])] = true
				_creados.append(inc)
	var t_vig := Timer.new()
	t_vig.wait_time = 0.1
	t_vig.autostart = true
	t_vig.timeout.connect(vigila)
	get_root().add_child(t_vig)
	var nau := await _pide("naufragio")
	comprueba("llega un naufragio", not nau.is_empty() and str(nau.get("tipo")) == "naufragio", str(nau.get("id", "")))
	if nau.is_empty():
		_fin()
		return
	var e0: Dictionary = nau["elementos"][0]
	var n0 := Vector3(float(e0["nx"]), float(e0["ny"]), float(e0["nz"])).normalized()
	var nc := Vector3(float(nau["nx"]), float(nau["ny"]), float(nau["nz"])).normalized()
	# Primero se mira desde arriba: a 120 m el cabo no llega.
	var encima := _en_mundo(pl, nc, 120.0)
	_red.send_json({"type": "c_prueba_tp", "x": encima.x, "y": encima.y, "z": encima.z})
	await _dura(2.5)
	comprueba("lo dibuja", sal._vis.has(str(nau["id"])))
	comprueba("sale en el radar", sal.en_radar.size() >= 1, str(sal.en_radar.size()))
	var esc: String = sal.escaneo()
	comprueba("el escaneo lo da", esc.begins_with("🛟 Náufragos"), esc)
	_camara(pl, nc, 30.0, 9.0)
	for i in 3:
		await _dura(0.7)
		await _foto("naufragio_%d" % i)
	# Y se amariza a unos 18 m del primer naufrago: el cabo va solo.
	var lado := n0.cross(Vector3.UP if absf(n0.y) < 0.9 else Vector3.RIGHT).normalized()
	var donde := _en_mundo(pl, (n0 * float(pl.planet_radius) + lado * 18.0).normalized(), 4.0)
	_red.send_json({"type": "c_prueba_tp", "x": donde.x, "y": donde.y, "z": donde.z})
	comprueba("amariza", await _espera(func(): return bool(nave.get("amarizada")) and bool(nave.get("is_landed")), 12.0))
	comprueba("le lanza el cabo solo", await _espera(func(): return _resultados.any(func(d): return bool(d.get("ok", false))), 8.0),
		str(_resultados))
	comprueba("y el naufrago sube a bordo", _resultados.any(func(d): return int(d.get("rescatados", 0)) >= 1))

	print("--- Un pecio")
	var pec := await _pide("pecio")
	comprueba("llega un pecio", not pec.is_empty() and str(pec.get("tipo")) == "pecio")
	if not pec.is_empty():
		var np := Vector3(float(pec["nx"]), float(pec["ny"]), float(pec["nz"])).normalized()
		var arriba := _en_mundo(pl, np, 120.0)
		_red.send_json({"type": "c_prueba_tp", "x": arriba.x, "y": arriba.y, "z": arriba.z})
		await _dura(2.5)
		comprueba("lo dibuja", sal._vis.has(str(pec["id"])))
		_camara(pl, np, 55.0, 16.0)
		for i in 2:
			await _dura(0.7)
			await _foto("pecio_%d" % i)
		if PRESUMIR.activo():
			# Una vuelta alrededor, a ras de agua y desde arriba, para elegir.
			for k in 8:
				_camara(pl, np, 48.0 if k % 2 == 0 else 70.0, 4.0 if k % 2 == 0 else 22.0, k * TAU / 8.0)
				await _dura(0.8)
				await _foto("pecio_vuelta_%d" % k)
	_fin()
