extends SceneTree

const MANDOS := preload("res://tests/_a_los_mandos.gd")

# LAS PANTALLAS DE LA CABINA SIGUEN VIVAS DESPUES DE SALTAR DE SISTEMA
#
#     SALTO=1 SCRIPT=salto_cabina VENTANA=1 FOTOS=<dir> node server/tests/carga_cliente_real.js
#
# En el sistema de inicio, junto a la estacion, en la cabina: la avionica esta
# montada y encendida. Salta con la palanca al vecino que dice el lanzador
# (SALTO_DESTINO; el servidor del banco no pide alinearse ni velocidad). Al llegar se borran todas las
# naves y se crea la propia de nuevo: la avionica tiene que volver a estar
# montada, encendida y dibujando (antes se quedaban las pantallas del modelo
# con su color de base y sin botones), y un boton tiene que responder.

var fallos := 0
var _red: Node
var _main: Node


func comprueba(n: String, c: bool, d: String = "") -> void:
	if not c:
		fallos += 1
	print("  ", "OK  " if c else "MAL ", " ", n, "   ", d)


func _initialize() -> void:
	get_root().size = Vector2i(1600, 900)
	create_timer(150.0).timeout.connect(func():
		print("  MAL  el banco no termino en 150 s")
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


# La avionica de la nave propia: montada, encendida y con lienzos.
func _avionica_viva(nave: Node) -> bool:
	if nave == null or not is_instance_valid(nave):
		return false
	var av = nave.get("_avionica")
	return av != null and is_instance_valid(av) and bool(av.get("_encendida")) \
		and (av.get("_lienzos") as Array).size() > 0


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
	comprueba("la nave aparece en el sistema de inicio", lista, str(_red.current_system_id))
	if not lista:
		_fin()
		return
	await _dura(1.5)
	# A los mandos (desde el 1/10/2026 se arranca de pie): con la nave aparcada no hay salto.
	await MANDOS.sienta(self, _main)
	var cam = _main.get("camera")
	if not cam.cockpit_mode:
		await _toque(KEY_C)
	var antes: Node = _main.local_ship_node
	var en_cabina := await _espera(func(): return _avionica_viva(antes), 5.0)
	comprueba("en la cabina, la avionica esta viva", en_cabina)
	await _dura(1.0)
	await _foto("salto_1_antes")

	var destino := OS.get_environment("SALTO_DESTINO")
	# Cargado el motor (s_salto "listo"), se tira de la palanca.
	_red.salto.connect(func(d: Dictionary):
		print("  (s_salto %s %s)" % [str(d.get("estado", "")), str(d.get("motivo", ""))])
		if str(d.get("estado", "")) == "listo":
			_red.send_json({"type": "c_salto_palanca"}))
	_red.send_json({"type": "c_salto", "destino": destino})
	var salto := await _espera(func(): return str(_red.current_system_id) == destino, 30.0)
	comprueba("salta a " + destino, salto, str(_red.current_system_id))
	var nueva := await _espera(func():
		var n = _main.get("local_ship_node")
		return n != null and is_instance_valid(n) and n != antes, 10.0)
	comprueba("llega una nave propia nueva", nueva)
	comprueba("  y la camara sigue en la cabina", cam.cockpit_mode)
	var viva := await _espera(func(): return _avionica_viva(_main.local_ship_node), 5.0)
	comprueba("  con la avionica montada y encendida", viva)
	await _dura(1.5)
	await _foto("salto_2_despues")
	if viva:
		# Un boton: el de pagina de la primera MFD, si lo hay; si no, cualquiera.
		var av = _main.local_ship_node.get("_avionica")
		var pulsados: Array = []
		av.pulsado.connect(func(id): pulsados.append(id))
		# El interruptor de motores de la consola: el mismo camino que
		# cualquier boton (Avionica.pulsa -> pulsado -> ShipController).
		av.set("_senalado", "motores")
		av.set("_senalado_lienzo", null)
		av.pulsa()
		comprueba("  y sus botones responden", pulsados.has("motores"), str(pulsados))
	_fin()


func _fin() -> void:
	print("")
	print("TODO CORRECTO" if fallos == 0 else "%d FALLOS" % fallos)
	quit(0 if fallos == 0 else 1)
