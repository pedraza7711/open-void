extends SceneTree

# EL KIT NUEVO Y LA SALA FINAL, EN EL JUEGO REAL (con ventana)
#
#     ESTACION=1 NIVEL=2 SEMILLA=777 NAVES_TEST_SIN_ENEMIGOS=1 \
#         SCRIPT=estacion_evacuacion VENTANA=1 FOTOS=<dir> node server/tests/carga_cliente_real.js
#
# Fotos del acabado de las estaciones (pasillo, salas, efectos) y de la sala
# final: el puente con su compuerta de evacuacion. Delante de ella ofrece
# volver a la nave, y con [E] se vuelve a la cabina sin deshacer el camino.

const DX := [0, 1, 0, -1]
const DZ := [-1, 0, 1, 0]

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
	var dir := OS.get_environment("FOTOS")
	if dir == "" or DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	get_root().get_texture().get_image().save_png(dir.path_join(nombre + ".png"))


func _fin() -> void:
	print("")
	print("TODO CORRECTO" if fallos == 0 else "%d FALLOS" % fallos)
	quit(0 if fallos == 0 else 1)


func _toque(k: Key) -> void:
	for pulsada in [true, false]:
		var e := InputEventKey.new()
		e.keycode = k
		e.physical_keycode = k
		e.pressed = pulsada
		Input.parse_input_event(e)
		await process_frame
		await process_frame


func _ve(sitio: Vector3, mira: Vector3) -> void:
	p.velocity = Vector3.ZERO
	p.setup_orientation(Vector3.UP, est.to_global(Vector3(sitio.x, 0.1, sitio.z)),
		est.to_global(Vector3(mira.x, 0.1, mira.z)))
	await _dura(0.15)
	var ojo: Vector3 = est.to_local(p.camera.global_position)
	var d: Vector3 = mira - ojo
	p.pitch = atan2(d.y, Vector2(d.x, d.z).length())
	p._update_rotations()
	await _dura(0.6)


func _celda(mod_prefijo: String) -> Dictionary:
	for c in desc["celdas"]:
		if str(c["mod"]).begins_with(mod_prefijo):
			return c
	return {}


func _arranca() -> void:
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
	await _foto("kit_01_esclusa")

	# Un pasillo recto, mirando a lo largo.
	var c := _celda("pasillo_recto")
	if not c.is_empty():
		var centro: Vector3 = est.centro_celda(c)
		var eje := Vector3(0, 0, 1) if int(c["puertas"][0]) == 1 else Vector3(1, 0, 0)
		await _ve(centro - eje * 3.5, centro + eje * 6.0 + Vector3(0, 1.4, 0))
		await _foto("kit_02_pasillo")
	# Unas cuantas salas desde una esquina libre.
	var n := 3
	for s in ["almacen", "reactor", "enfermeria", "camarotes", "bodega"]:
		c = _celda(s)
		if c.is_empty():
			continue
		var centro2: Vector3 = est.centro_celda(c)
		var lado := int((c["puertas"] as Array).find(1))
		var desde := centro2 + Vector3(DX[lado], 0, DZ[lado]) * 2.8
		await _ve(desde, centro2 - Vector3(DX[lado], 0, DZ[lado]) * 3.0 + Vector3(0, 1.3, 0))
		await _foto("kit_%02d_%s" % [n, s])
		n += 1
	comprueba("hay efectos del kit (vapor, chispas)", est._fx.size() > 0, "%d piezas con efectos" % est._fx.size())

	# La sala final: el puente, y su compuerta de evacuacion.
	var ev: Dictionary = desc.get("evacuacion", {})
	comprueba("el plano trae la evacuacion del puente", not ev.is_empty())
	if ev.is_empty():
		_fin()
		return
	var pc: Dictionary = desc["celdas"][int(ev["celda"])]
	comprueba("  en el puente", str(pc["mod"]) == "puente")
	var hay_pieza := false
	for nodo in est.nodo_celda(int(ev["celda"])).get_children():
		if str(nodo.name).begins_with("est_evacuacion"):
			hay_pieza = true
	comprueba("  con su compuerta montada", hay_pieza)
	var puente: Vector3 = est.centro_celda(pc)
	var pared: Vector3 = est.pared_evacuacion()
	var dentro_p: Vector3 = puente + (puente - Vector3(pared.x, 0, pared.z)).normalized() * 2.5
	await _ve(dentro_p, pared)
	await _dura(0.6)
	await _foto("kit_08_puente")
	comprueba("  al entrar al puente lo avisa", ses._puente_visto)
	var ante: Vector3 = est.punto_evacuacion()
	await _ve(ante, pared)
	await _dura(0.4)
	comprueba("delante de la compuerta ofrece evacuar", ses._pie.text.contains("Evacuar"), ses._pie.text)
	await _foto("kit_09_evacuacion")
	ses._interactua()
	var fuera := await _espera(func(): return _main.estacion_sesion == null, 6.0)
	comprueba("  y con [E] vuelve a la nave sin deshacer el camino", fuera)
	await _dura(1.5)
	await _foto("kit_10_de_vuelta")
	_fin()
