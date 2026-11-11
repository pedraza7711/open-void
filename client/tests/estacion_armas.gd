extends SceneTree

# ARMAS DE MANO, VIDA Y MUERTE DENTRO DE UNA ESTACION, EN EL JUEGO REAL
#
#     NAVES_TEST_PVP=1 DISPARA=1 ESTACION=1 COMPANERO=1 SCRIPT=estacion_armas VENTANA=1 \
#         FOTOS=<dir> node server/tests/carga_cliente_real.js
#
# Entra con [H], recarga con [R], dispara a la pared con el clic (rayo,
# fogonazo, retroceso y la municion que baja). Un compañero pirata
# (server/tests/_companero_estacion.js, DISPARA=1) le dispara hasta
# tumbarlo: la vida baja, la pantalla se pone roja, cae, vuelve a la cabina
# y su mochila se queda dentro. Vuelve a entrar y la recoge.

var fallos := 0
var _red: Node
var _main: Node


func comprueba(n: String, c: bool, d: String = "") -> void:
	if not c:
		fallos += 1
	print("  ", "OK  " if c else "MAL ", " ", n, "   ", d)


func _initialize() -> void:
	get_root().size = Vector2i(1600, 900)
	create_timer(220.0).timeout.connect(func():
		print("  MAL  el banco no termino en 220 s")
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


func _clic() -> void:
	var e := InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_LEFT
	e.pressed = true
	Input.parse_input_event(e)
	await process_frame
	await process_frame
	var s := InputEventMouseButton.new()
	s.button_index = MOUSE_BUTTON_LEFT
	s.pressed = false
	Input.parse_input_event(s)
	await process_frame


func _entra() -> Node:
	await _toque(KEY_H)
	var dentro := await _espera(func(): return _main.estacion_sesion != null, 6.0)
	return _main.estacion_sesion if dentro else null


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

	var ses: Node = await _entra()
	comprueba("[H] entra en la estacion", ses != null)
	if ses == null:
		_fin()
		return
	var arma: Node3D = ses.arma
	await _espera(func(): return arma.arma != "", 3.0)
	comprueba("lleva la pistola del kit en la mano", arma.arma == "pistola_ligera" and arma._malla != null,
		"%s, malla %s" % [arma.arma, arma._malla != null])
	comprueba("  con el cargador vacio", arma.cargador == 0 and arma.reserva > 0, "%d / %d" % [arma.cargador, arma.reserva])

	await _toque(KEY_R)
	await _espera(func(): return arma.cargador == 12, 3.0)
	comprueba("[R] recarga", arma.cargador == 12, "%d, reserva %d" % [arma.cargador, arma.reserva])
	await _dura(0.2)
	await _foto("arm_01_recargando")
	await _espera(func(): return not arma.recargando(), 3.0)

	# Mirar a la pared de la esclusa (atras) y disparar con el clic.
	var p: CharacterBody3D = ses.piloto
	p.yaw += PI
	p._update_rotations()
	await _dura(0.3)
	await _clic()
	await _dura(0.05)
	comprueba("[clic] dispara: baja la municion", arma.cargador == 11, str(arma.cargador))
	await _foto("arm_02_disparo")
	await _dura(0.6)
	# Un segundo clic enseguida no pasa de la cadencia; tras ella, si.
	await _clic()
	await _dura(0.5)
	comprueba("  y un segundo clic dispara otra vez", arma.cargador == 10, str(arma.cargador))
	p.yaw -= PI
	p._update_rotations()

	# --- El compañero pirata dispara hasta tumbarlo ---
	var golpeado := await _espera(func(): return ses.salud < 100, 25.0)
	comprueba("el compañero le da: la vida baja", golpeado, "salud %d" % ses.salud)
	await _dura(0.05)
	await _foto("arm_03_golpe")
	var cae := await _espera(func(): return ses.caido, 40.0)
	comprueba("cae", cae)
	await _dura(0.6)
	await _foto("arm_04_caido")
	var fuera := await _espera(func(): return _main.estacion_sesion == null, 6.0)
	comprueba("  y vuelve a la cabina", fuera)
	var vacia: bool = _red.inventario.get("huecos", []).all(func(h): return h == null)
	comprueba("  con la mochila vacia (se quedo dentro)", vacia)
	await _dura(2.0)

	# --- Vuelve a entrar a por ella ---
	ses = await _entra()
	comprueba("vuelve a entrar", ses != null)
	if ses == null:
		_fin()
		return
	var est: Node3D = ses.estacion
	var hay := await _espera(func(): return est._bolsas.size() > 0, 3.0)
	comprueba("su mochila esta en el suelo", hay, "%d bolsas" % est._bolsas.size())
	if hay:
		var b: Node3D = est._bolsas.values()[0]["nodo"]
		p = ses.piloto
		p.setup_orientation(Vector3.UP, est.to_global(b.position + Vector3(0, 0.1, -1.6)), est.to_global(b.position))
		p.pitch = -0.7
		p._update_rotations()
		var mira := await _espera(func(): return ses._bolsa_mirada != "", 3.0)
		comprueba("mirandola sale el aviso de recogerla", mira, ses._pie.text)
		await _foto("arm_05_mochila_en_el_suelo")
		await _toque(KEY_E)
		var recogida := await _espera(func(): return est._bolsas.size() == 0, 3.0)
		comprueba("[E] la recoge", recogida)
		await _dura(0.4)
		var llena: bool = _red.inventario.get("huecos", []).any(func(h): return h != null)
		comprueba("  y lo suyo vuelve a la mochila", llena)
	_fin()
