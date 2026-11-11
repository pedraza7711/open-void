extends SceneTree

# PEDIR LA NAVE EN EL TERMINAL Y ABORDARLA (juego real)
#
#     CIUDAD=1 SCRIPT=hangar_abordar VENTANA=1 FOTOS=<dir> node server/tests/carga_cliente_real.js
#
# Aterriza en la ciudad, sale a pie, pide la nave en el terminal y, con ella
# esperando en la plataforma, comprueba que la linea de estado dice con que tecla
# se aborda; se acerca, aborda con F y tiene que quedar sentado en la cabina.

var fallos := 0
var _red: Node
var _main: Node
var _nave: Node3D
var _ultima := -10000


func comprueba(n: String, c: bool, d: String = "") -> void:
	if not c:
		fallos += 1
	print("  ", "OK  " if c else "MAL ", " ", n, "   ", d)


func _initialize() -> void:
	get_root().size = Vector2i(1600, 900)
	create_timer(400.0).timeout.connect(func():
		print("  MAL  el banco no termino en 400 s")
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


# El letrero de avisos del hangar (CiudadMetro), que es lo que se ve a pie.
func _letrero() -> String:
	var metro := get_first_node_in_group("metro_ciudad")
	return str(metro._aviso.text) if metro != null else ""


func _fin() -> void:
	print("")
	print("TODO CORRECTO" if fallos == 0 else "%d FALLOS" % fallos)
	quit(0 if fallos == 0 else 1)


func _tecla_f() -> void:
	var ev := InputEventKey.new()
	ev.keycode = KEY_F
	ev.pressed = true
	get_root().push_input(ev)
	await process_frame
	var suelta := InputEventKey.new()
	suelta.keycode = KEY_F
	get_root().push_input(suelta)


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
		return n != null and n.prediccion.activa, 25.0)
	_nave = _main.get("local_ship_node")
	comprueba("la nave aparece sobre la ciudad", lista)
	if not lista:
		_fin()
		return
	await _dura(2.0)
	_red.send_land()
	var modo = _main.get("modo_a_pie")
	var a_pie := await _espera(func(): return modo != null and modo.a_pie(), 120.0)
	comprueba("aterriza y sale a pie a la bahia", a_pie, "fase %s" % _nave.hangar_fase)
	if not a_pie:
		_fin()
		return

	# A pie el raton mueve la vista: tiene que estar capturado y girar al piloto.
	await _dura(1.0)
	comprueba("a pie, el raton esta capturado", Input.mouse_mode == Input.MOUSE_MODE_CAPTURED, "modo %d" % Input.mouse_mode)
	var yaw0: float = modo.piloto._yaw
	var gira := InputEventMouseMotion.new()
	gira.relative = Vector2(120, 0)
	get_root().push_input(gira)
	await _dura(0.2)
	comprueba("a pie, mover el raton gira la vista", absf(modo.piloto._yaw - yaw0) > 0.01,
		"yaw %.3f -> %.3f" % [yaw0, modo.piloto._yaw])

	_red.hangar_result.connect(func(d): print("  MEDIDA   s_hangar_result ", d))
	var vio_subiendo := [false]
	var traza := [""]
	var en_bahia := await _espera(func():
		var f := str(_nave.hangar_fase)
		var t := "%s guardada=%s posada=%s | %s" % [f, _nave.guardada, _nave.is_landed, _letrero()]
		if t != traza[0]:
			traza[0] = t
			print("  MEDIDA   ", t)
		if f == "pedida_sube" and "sube tu nave" in str(_letrero()):
			vio_subiendo[0] = true
		if not f.begins_with("pedida") and f != "carga" and f != "plataforma" \
				and Time.get_ticks_msec() - _ultima > 2000:
			_ultima = Time.get_ticks_msec()
			_red.send_hangar_pedir()
		return f == "plataforma" and not _nave.guardada, 120.0)
	comprueba("la nave sube a la bahia", en_bahia, "fase %s" % _nave.hangar_fase)
	if not en_bahia:
		_fin()
		return
	comprueba("mientras sube, la linea de estado lo dice", vio_subiendo[0])
	await _dura(1.0)
	var texto: String = _letrero()
	comprueba("con la nave esperando, dice con que tecla se aborda", "[F]" in texto and "abordar" in texto.to_lower(), texto)
	await _foto("abordar_1_aviso")

	# Junto a la rampa (o al costado), como quien se ha acercado andando.
	var piloto: CharacterBody3D = modo.piloto
	var hg: Node3D = modo._hangar(_nave)
	var arriba: Vector3 = hg.global_transform.basis.y.normalized()
	var junto: Vector3 = _nave.punto_rampa() if _nave.has_method("punto_rampa") else Vector3.INF
	if junto == Vector3.INF:
		junto = _nave.global_position + hg.global_transform.basis.x.normalized() * 4.0
	piloto.aparece(junto + arriba * 0.5, arriba, _nave.global_position - junto)
	await _dura(1.0)
	texto = _letrero()
	comprueba("junto a la nave, el aviso es [F] Abordar", "[F] Abordar" in texto, texto)
	await _foto("abordar_2_junto")

	await _tecla_f()
	var subio := await _espera(func(): return not modo.a_pie(), 5.0)
	comprueba("F aborda la nave", subio)
	await _dura(1.5)
	var cam: Camera3D = _main.camera
	comprueba("la camara de la nave es la activa", cam.current and get_root().get_camera_3d() == cam)
	comprueba("y esta en la cabina, sentado", bool(cam.cockpit_mode))
	# Los botones de la cabina se pulsan con el raton: capturado, la avionica no señala nada.
	comprueba("con el raton suelto para pulsar los botones", Input.mouse_mode != Input.MOUSE_MODE_CAPTURED,
		"modo %d" % Input.mouse_mode)
	var av = _nave.get("_avionica")
	if av != null and is_instance_valid(av) and av.has_method("senala_rayo"):
		print("  MEDIDA   avionica encendida=%s placas=%d" % [av.get("_encendida"), (av.get("placas") as Array).size()])
		# Un clic de verdad sobre el boton AVIONICA, como lo haria el jugador.
		var boton: Node3D = null
		for placa in av.get("placas"):
			for b in (placa as Node).find_children("Boton_*", "Node3D", false, false):
				if str(b.name) == "Boton_avionica":
					boton = b
		comprueba("hay boton de AVIONICA en el tablero", boton != null)
		if boton != null:
			var antes := bool(_nave.cabina.get("avionica", true))
			var pt: Vector2 = cam.unproject_position(boton.global_position)
			print("  MEDIDA   boton en pantalla ", pt, " detras=", cam.is_position_behind(boton.global_position))
			Input.warp_mouse(pt)
			var mov := InputEventMouseMotion.new()
			mov.position = pt
			get_root().push_input(mov)
			await _dura(0.3)
			print("  MEDIDA   senalado='%s' raton=%s modo=%d" % [av.senalado(), get_root().get_mouse_position(), Input.mouse_mode])
			var clic := InputEventMouseButton.new()
			clic.button_index = MOUSE_BUTTON_LEFT
			clic.pressed = true
			clic.position = pt
			get_root().push_input(clic)
			await process_frame
			var suelta := InputEventMouseButton.new()
			suelta.button_index = MOUSE_BUTTON_LEFT
			suelta.position = pt
			get_root().push_input(suelta)
			await _dura(0.5)
			comprueba("un clic en AVIONICA la cambia", bool(_nave.cabina.get("avionica", true)) != antes,
				"antes %s ahora %s" % [antes, _nave.cabina.get("avionica", true)])
			await _foto("abordar_4_clic")
	await _foto("abordar_3_cabina")
	_fin()
