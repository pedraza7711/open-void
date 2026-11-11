extends SceneTree

# LO QUE CUESTAN LAS SOMBRAS DENTRO DE UNA ESTACION (con ventana)
#
#     ESTACION=1 NIVEL=3 SEMILLA=1 NAVES_TEST_SIN_ENEMIGOS=1 \
#         SCRIPT=estacion_sombras VENTANA=1 FOTOS=<dir> node server/tests/carga_cliente_real.js
#
# Sin sincronia vertical (si no, todo marca 60), en cinco sitios -la esclusa,
# un pasillo, una sala normal, una sala grande y el puente- mide los fps con
# sombras (las 3 luces mas cercanas + SSAO) y sin ellas, y saca la foto de
# cada sitio con y sin. Pasa si con sombras no baja de MINIMO en ninguno.

const DX := [0, 1, 0, -1]
const DZ := [-1, 0, 1, 0]
const MINIMO := 60.0

var fallos := 0
var _red: Node
var _main: Node
var ses: Node
var est: Node3D
var p: CharacterBody3D
var desc: Dictionary


func comprueba(n: String, c: bool, d: String = "") -> void:
	if not c:
		fallos += 1
	print("  ", "OK  " if c else "MAL ", " ", n, "   ", d)


func _initialize() -> void:
	get_root().size = Vector2i(1600, 900)
	create_timer(300.0).timeout.connect(func():
		print("  MAL  el banco no termino en 300 s")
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
	var dir := OS.get_environment("FOTOS")
	if dir == "" or DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	get_root().get_texture().get_image().save_png(dir.path_join(nombre + ".png"))


func _toque(k: Key) -> void:
	for pulsada in [true, false]:
		var e := InputEventKey.new()
		e.keycode = k
		e.physical_keycode = k
		e.pressed = pulsada
		Input.parse_input_event(e)
		await process_frame
		await process_frame


func _fps(seg: float) -> float:
	var n := 0
	var t0 := Time.get_ticks_usec()
	while Time.get_ticks_usec() - t0 < int(seg * 1e6):
		await process_frame
		n += 1
	return n / ((Time.get_ticks_usec() - t0) / 1e6)


func _ve(sitio: Vector3, mira: Vector3) -> void:
	p.velocity = Vector3.ZERO
	p.setup_orientation(Vector3.UP, est.to_global(Vector3(sitio.x, 0.1, sitio.z)),
		est.to_global(Vector3(mira.x, 0.1, mira.z)))
	await _dura(0.15)
	var ojo: Vector3 = est.to_local(p.camera.global_position)
	var d: Vector3 = mira - ojo
	p.pitch = atan2(d.y, Vector2(d.x, d.z).length())
	p._update_rotations()
	await _dura(0.8)


func _celda(cond: Callable) -> Dictionary:
	for c in desc["celdas"]:
		if cond.call(c):
			return c
	return {}


func _pon(si: bool) -> void:
	est.pon_sombras(si)
	p.camera.environment.ssao_enabled = si
	await _dura(0.6)


func _mide(nombre: String, sitio: Vector3, mira: Vector3) -> void:
	await _ve(sitio, mira)
	await _pon(false)
	var sin := await _fps(2.5)
	await _foto("sombra_%s_sin" % nombre)
	await _pon(true)
	var con := await _fps(2.5)
	await _foto("sombra_%s_con" % nombre)
	comprueba("%-10s  con sombras %4.0f fps   (sin: %4.0f)" % [nombre, con, sin], con >= MINIMO,
		"%d luces con sombra, %d celdas" % [est.luces_con_sombra(), est.celdas_visibles()])


func _arranca() -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	_red = get_root().get_node("NetworkManager")
	_main = (load("res://scenes/Main.tscn") as PackedScene).instantiate()
	get_root().add_child(_main)
	await _dura(0.5)
	if not _red.is_connected_to_host:
		_red.socket.connect_to_url(_red.server_url)
	comprueba("conecta", await _espera(func(): return _red.is_connected_to_host, 20.0))
	_red.send_json({"type": "c_auth", "name": "PilotoCarga", "password": "BancoIFCS123"})
	var lista := await _espera(func():
		var n = _main.get("local_ship_node")
		return n != null and n.prediccion.activa and _main.estacion_cercana() != null, 25.0)
	comprueba("la nave aparece junto a la estacion", lista)
	if not lista:
		_fin()
		return
	await _dura(1.0)
	await _toque(KEY_H)
	var dentro := await _espera(func(): return _main.estacion_sesion != null, 6.0)
	comprueba("entra en la estacion", dentro)
	if not dentro:
		_fin()
		return
	ses = _main.estacion_sesion
	est = ses.estacion
	p = ses.piloto
	desc = est.desc
	await _dura(2.0)

	await _mide("esclusa", Vector3(0, 0, -1.8), Vector3(0, 1.4, 4.0))
	var c := _celda(func(c): return str(c["mod"]) == "pasillo_recto")
	if not c.is_empty():
		var centro: Vector3 = est.centro_celda(c)
		var eje := Vector3(0, 0, 1) if int(c["puertas"][0]) == 1 else Vector3(1, 0, 0)
		await _mide("pasillo", centro - eje * 3.5, centro + eje * 6.0 + Vector3(0, 1.4, 0))
	c = _celda(func(c): return int(c.get("grande", -1)) < 0 and not str(c["mod"]).begins_with("pasillo") \
		and str(c["mod"]) != "esclusa" and str(c["mod"]) != "puente")
	if not c.is_empty():
		var centro2: Vector3 = est.centro_celda(c)
		var lado := int((c["puertas"] as Array).find(1))
		await _mide("sala_" + str(c["mod"]), centro2 + Vector3(DX[lado], 0, DZ[lado]) * 2.9,
			centro2 - Vector3(DX[lado], 0, DZ[lado]) * 2.5 + Vector3(0, 1.3, 0))
	c = _celda(func(c): return int(c.get("grande", -1)) >= 0 and int(c.get("parte", 0)) == 0)
	if not c.is_empty():
		var medio: Vector3 = est.centro_celda(c) + Vector3(4, 0, 4)
		await _mide("grande_" + str(c["mod"]), medio + Vector3(-4.0, 0, -6.6), medio + Vector3(1.0, 2.2, 1.0))
	c = _celda(func(c): return str(c["mod"]) == "puente")
	if not c.is_empty():
		var centro3: Vector3 = est.centro_celda(c)
		var lado3 := int((c["puertas"] as Array).find(1))
		await _mide("puente", centro3 + Vector3(DX[lado3], 0, DZ[lado3]) * 2.9,
			centro3 - Vector3(DX[lado3], 0, DZ[lado3]) * 2.5 + Vector3(0, 1.3, 0))
	_fin()


func _fin() -> void:
	print("")
	print("TODO CORRECTO" if fallos == 0 else "%d FALLOS" % fallos)
	quit(0 if fallos == 0 else 1)
