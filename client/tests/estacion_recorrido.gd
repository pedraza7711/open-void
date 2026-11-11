extends SceneTree

# UNA FOTO DE CADA TIPO DE SALA DE LA ESTACION, EN EL JUEGO REAL (con ventana)
#
#     ESTACION=1 NIVEL=3 SEMILLA=98 NAVES_TEST_SIN_ENEMIGOS=1 \
#         SCRIPT=estacion_recorrido VENTANA=1 FOTOS=<dir> node server/tests/carga_cliente_real.js
#
# Entra y va sala por sala (una de cada tipo): se planta junto a una de sus
# puertas mirando al centro y saca la foto <tipo>.png; en las grandes, desde
# una esquina del bloque de 2 x 2, y en el puente, ademas, de cerca a una
# consola. Comprueba que cada sala tiene su pieza montada y que hay suelo.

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


func _ve(sitio: Vector3, mira: Vector3) -> void:
	p.velocity = Vector3.ZERO
	p.setup_orientation(Vector3.UP, est.to_global(Vector3(sitio.x, 0.1, sitio.z)),
		est.to_global(Vector3(mira.x, 0.1, mira.z)))
	await _dura(0.15)
	var ojo: Vector3 = est.to_local(p.camera.global_position)
	var d: Vector3 = mira - ojo
	p.pitch = atan2(d.y, Vector2(d.x, d.z).length())
	p._update_rotations()
	await _dura(0.9)


func _suelo_bajo(local: Vector3) -> bool:
	var q := PhysicsRayQueryParameters3D.create(est.to_global(local + Vector3(0, 1.0, 0)),
		est.to_global(local - Vector3(0, 1.0, 0)), 32)
	return not est.get_world_3d().direct_space_state.intersect_ray(q).is_empty()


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

	var vistos := {}
	for c in desc["celdas"]:
		var mod := str(c["mod"])
		if mod.begins_with("pasillo") or mod == "esclusa" or vistos.has(mod):
			continue
		var grande := int(c.get("grande", -1))
		if grande >= 0 and int(c.get("parte", 0)) != 0:
			continue
		vistos[mod] = true
		var centro: Vector3 = est.centro_celda(c)
		if grande >= 0:
			var medio := centro + Vector3(4, 0, 4)
			comprueba("%s: la sala grande esta montada" % mod, est._grandes.has(grande))
			var ok_suelo := true
			for o in [Vector3(-4, 0, -4), Vector3(4, 0, -4), Vector3(-4, 0, 4), Vector3(4, 0, 4)]:
				ok_suelo = ok_suelo and _suelo_bajo(medio + o)
			comprueba("  con suelo en sus cuatro celdas", ok_suelo)
			await _ve(medio + Vector3(-4.0, 0, -6.6), medio + Vector3(1.0, 2.2, 1.0))
			await _foto("sala_%s" % mod)
			await _ve(medio + Vector3(6.6, 0, 4.0), medio + Vector3(-1.0, 2.0, -1.0))
			await _foto("sala_%s_2" % mod)
			continue
		var lado := int((c["puertas"] as Array).find(1))
		var junto := centro + Vector3(DX[lado], 0, DZ[lado]) * 2.9
		comprueba("%s: hay suelo" % mod, _suelo_bajo(centro + Vector3(DX[lado], 0, DZ[lado]) * 2.2))
		await _ve(junto, centro - Vector3(DX[lado], 0, DZ[lado]) * 2.5 + Vector3(0, 1.3, 0))
		await _foto("sala_%s" % mod)
		if mod == "puente":
			var hay_evac := false
			for nodo in est.nodo_celda(int(c["i"])).get_children():
				hay_evac = hay_evac or str(nodo.name).begins_with("est_evacuacion")
			comprueba("  el puente tiene su compuerta de evacuacion", hay_evac)
			# De cerca, una consola: pantallas, teclado, botonera.
			var a := PI / 4.0
			var consola := centro + Vector3(cos(a) * 2.0, 0, sin(a) * 2.0)
			var hacia := (centro - consola).normalized()
			await _ve(consola + hacia * 1.05, consola + Vector3(0, 1.1, 0))
			await _foto("sala_puente_consola")
			# Y la pantalla tactica de una pared ciega.
			var ciego := (int(c["rot"]) + 1) % 4
			await _ve(centro - Vector3(DX[ciego], 0, DZ[ciego]) * 1.2, centro + Vector3(DX[ciego], 0, DZ[ciego]) * 4.0 + Vector3(0, 2.2, 0))
			await _foto("sala_puente_pantalla")
	print("  (salas vistas: %s)" % ", ".join(PackedStringArray(vistos.keys())))
	_fin()


func _fin() -> void:
	print("")
	print("TODO CORRECTO" if fallos == 0 else "%d FALLOS" % fallos)
	quit(0 if fallos == 0 else 1)
