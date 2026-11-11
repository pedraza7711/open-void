extends SceneTree

# LOS ENEMIGOS DE UNA ESTACION, EN EL JUEGO REAL (con ventana)
#
#     ESTACION=1 NIVEL=1 SEMILLA=99 SCRIPT=estacion_enemigos VENTANA=1 FOTOS=<dir> \
#         node server/tests/carga_cliente_real.js
#
# Entra, se planta a la vista del primer enemigo del plano (vestido de su
# faccion y con su arma), que le ve y le dispara; le apunta con la camara y
# le devuelve los tiros con el clic hasta tumbarlo; cae con su animacion y
# deja su botin en el suelo.

const ESTACION := preload("res://scripts/EstacionAbandonada.gd")

var fallos := 0
var _red: Node
var _main: Node


func comprueba(n: String, c: bool, d: String = "") -> void:
	if not c:
		fallos += 1
	print("  ", "OK  " if c else "MAL ", " ", n, "   ", d)


func _initialize() -> void:
	get_root().size = Vector2i(1600, 900)
	create_timer(180.0).timeout.connect(func():
		print("  MAL  el banco no termino en 180 s")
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


func _tecla(k: Key, pulsada: bool) -> void:
	var e := InputEventKey.new()
	e.keycode = k
	e.physical_keycode = k
	e.pressed = pulsada
	Input.parse_input_event(e)


func _toque(k: Key) -> void:
	_tecla(k, true)
	await process_frame
	await process_frame
	_tecla(k, false)
	await process_frame


# Gira al piloto para que la mira caiga en el pecho de `objetivo` (global).
func _apunta(p: CharacterBody3D, objetivo: Vector3) -> void:
	var ojo: Vector3 = p.camera.global_position
	var d: Vector3 = objetivo - ojo
	var plano := Vector3(d.x, 0.0, d.z)
	p.setup_orientation(Vector3.UP, p.global_position, p.global_position + plano)
	p.pitch = atan2(d.y, plano.length())
	p._update_rotations()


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
	var ses: Node = _main.estacion_sesion
	var est: Node3D = ses.estacion
	var p: CharacterBody3D = ses.piloto
	var desc: Dictionary = est.desc
	var hay := await _espera(func(): return est.enemigos_vivos() == desc["enemigos"].size(), 4.0)
	comprueba("se ven los enemigos del plano", hay, "%d de %d" % [est.enemigos_vivos(), desc["enemigos"].size()])
	await _toque(KEY_R)
	await _espera(func(): return ses.arma.cargador > 0 and not ses.arma.recargando(), 4.0)
	comprueba("suena la musica de fondo", ses._musica != null and ses._musica.playing and ses._musica.volume_db <= -15.0)
	comprueba("los disparos usan la grabacion", ses.arma._sonidos.get("pistola_ligera") is AudioStreamMP3)

	# A la vista del primero, al otro lado de su cruz de pasos.
	var e0: Dictionary = desc["enemigos"][0]
	var c: Dictionary = desc["celdas"][int(e0["celda"])]
	var centro: Vector3 = est.centro_celda(c)
	var ep := Vector3(float(e0["px"]), 0.0, float(e0["pz"]))
	var sitio := centro - (ep - centro)
	# Si el mueble del centro (el nucleo del reactor) tapa, otro punto de la
	# sala desde el que se vean de verdad.
	var espacio := est.get_world_3d().direct_space_state
	for o in [Vector3(0, 0, 2.2), Vector3(0, 0, -2.2), Vector3(2.2, 0, 0), Vector3(-2.2, 0, 0),
			Vector3(2.2, 0, 2.2), Vector3(-2.2, 0, 2.2), Vector3(2.2, 0, -2.2), Vector3(-2.2, 0, -2.2)]:
		var rq := PhysicsRayQueryParameters3D.create(est.to_global(ep + Vector3(0, 1.6, 0)),
			est.to_global(sitio + Vector3(0, 1.2, 0)), ESTACION.CAPA)
		if sitio.distance_to(ep) > 2.0 and espacio.intersect_ray(rq).is_empty():
			break
		sitio = centro + o
	p.setup_orientation(Vector3.UP, est.to_global(sitio + Vector3(0, 0.1, 0)), est.to_global(ep))
	await _dura(0.8)
	var clave := "e:" + str(e0["id"])
	var av: Node3D = est.avatar_de(clave)
	comprueba("el enemigo lleva su atuendo", av != null and str(av.get("atuendo")) == str(e0["atuendo"]),
		str(av.get("atuendo")) if av else "sin avatar")
	await _foto("ene_01_a_la_vista")
	var dispara := await _espera(func(): return ses.salud < 100, 8.0)
	comprueba("le ve y le dispara: la vida baja", dispara, "salud %d" % ses.salud)
	await _foto("ene_02_me_dispara")

	# Devolverle los tiros al pecho, apuntando la camara, con el clic.
	var cae := false
	for k in 40:
		av = est.avatar_de(clave)
		if av == null or est._enemigos[clave]["cae"]:
			cae = true
			break
		if ses.caido:
			break
		_apunta(p, av.global_position + Vector3(0, 1.2, 0))
		if ses.arma.cargador == 0:
			await _toque(KEY_R)
			await _dura(1.6)
		ses.arma.dispara()
		await _dura(0.1)
		if k == 1:
			await _foto("ene_03_le_disparo")
		await _dura(0.3)
	cae = cae or (est._enemigos.has(clave) and est._enemigos[clave]["cae"])
	comprueba("cae", cae, "salud del piloto %d" % ses.salud)
	comprueba("  y el piloto sigue en pie para contarlo", not ses.caido, "salud %d" % ses.salud)
	await _dura(1.2)
	await _foto("ene_04_abatido")
	var bolsa := await _espera(func(): return est._bolsas.size() > 0, 3.0)
	comprueba("deja su botin en el suelo", bolsa)
	_fin()
