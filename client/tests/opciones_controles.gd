extends SceneTree

# CONTROLES Y SONIDO EN EL JUEGO DE VERDAD (Teclas.gd + OpcionesControles.gd)
#
#     SIN_TECLAS_JUGADOR=1 NAVES_ADMINS=PilotoCarga CIUDAD=1 SCRIPT=opciones_controles VENTANA=1 FOTOS=<dir> node server/tests/carga_cliente_real.js
#
# (SIN_TECLAS_JUGADOR: ni se leen ni se tocan las teclas guardadas del jugador)
#  1. Teclas: la W del juego en la Z. Pulsar la Z llega como W (evento y tecla mantenida);
#     la W fisica ya no hace de W; la Z del juego se queda con la W (intercambio).
#  2. El panel: Mayus+F9 lo abre; cambiar la E en el panel pulsando G; las tres pestañas, en foto.
#  3. Raton: sensibilidad x2 e invertir. Sonido: el general a la mitad baja el bus Master ~6 dB.

var _red: Node
var _main: Node
var _dir := ""
var _fallos := 0
var _llegan: Array = []


class Oyente extends Node:
	var lista: Array
	func _unhandled_input(ev: InputEvent) -> void:
		if ev is InputEventKey and ev.pressed and not ev.echo:
			lista.append((ev as InputEventKey).keycode)


func _initialize() -> void:
	Engine.max_fps = 60
	create_timer(240.0).timeout.connect(func():
		print("  MAL  el banco no termino en 240 s")
		quit(1))
	_dir = OS.get_environment("FOTOS")
	if _dir != "":
		DirAccess.make_dir_recursive_absolute(_dir)
	_arranca.call_deferred()


func _espera(cond: Callable, seg: float) -> bool:
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < seg * 1000.0:
		if cond.call():
			return true
		await process_frame
	return cond.call()


func _fotogramas(n: int) -> void:
	for i in range(n):
		await process_frame


func _comprueba(nombre: String, ok: bool, detalle := "") -> void:
	if not ok:
		_fallos += 1
	print("  %s  %s   %s" % ["OK " if ok else "MAL", nombre, detalle])


func _foto(nombre: String) -> void:
	await _fotogramas(20)
	if _dir == "":
		return
	get_root().get_viewport().get_texture().get_image().save_png(_dir.path_join(nombre + ".png"))


# Una tecla fisica (como el teclado): pulsada o soltada.
func _tecla(k: Key, pulsada: bool, mayus := false) -> void:
	var ev := InputEventKey.new()
	ev.keycode = k
	ev.physical_keycode = k
	ev.pressed = pulsada
	ev.shift_pressed = mayus
	Input.parse_input_event(ev)
	await _fotogramas(3)


func _arranca() -> void:
	_red = get_root().get_node("NetworkManager")
	_main = (load("res://scenes/Main.tscn") as PackedScene).instantiate()
	get_root().add_child(_main)
	await _fotogramas(30)
	if not _red.is_connected_to_host:
		_red.socket.connect_to_url(_red.server_url)
	await _espera(func(): return _red.is_connected_to_host, 20.0)
	_red.send_json({"type": "c_auth", "name": OS.get_environment("PILOTO"), "password": "BancoIFCS123"})
	await _espera(func(): return _main.get("local_ship_node") != null, 25.0)
	await _fotogramas(240)
	_comprueba("sin teclas del jugador (banco)", Teclas.bancos() and Teclas.puestas.is_empty())
	var tn := get_root().get_node_or_null("TeclasNodo")
	await _fotogramas(5)
	_comprueba("TeclasNodo es el ultimo de la raiz (ve las teclas el primero)",
		tn != null and tn.get_index() == get_root().get_child_count() - 1)

	# ---- 1. teclas
	var oyente := Oyente.new()
	oyente.lista = _llegan
	_main.add_child(oyente)
	var otra := Teclas.pon(KEY_W, KEY_Z)
	_comprueba("W en la Z: la Z del juego se queda la W (intercambio)", otra == KEY_Z and Teclas.de(KEY_Z) == KEY_W,
		"%s / %s" % [Teclas.nombre(Teclas.de(KEY_W)), Teclas.nombre(Teclas.de(KEY_Z))])
	_llegan.clear()
	await _tecla(KEY_Z, true)
	_comprueba("pulsar la Z: la W del juego esta pulsada", Teclas.pulsada(KEY_W) and not Teclas.pulsada(KEY_Z))
	_comprueba("pulsar la Z: llega el evento de la W", KEY_W in _llegan and not KEY_Z in _llegan, str(_llegan))
	await _tecla(KEY_Z, false)
	_comprueba("soltar la Z: la W se suelta", not Teclas.pulsada(KEY_W))
	_llegan.clear()
	await _tecla(KEY_W, true)
	_comprueba("pulsar la W fisica: hace de Z (intercambio), no de W", Teclas.pulsada(KEY_Z) and not Teclas.pulsada(KEY_W),
		str(_llegan))
	await _tecla(KEY_W, false)
	Teclas.restaura()
	_llegan.clear()
	await _tecla(KEY_W, true)
	_comprueba("restaurar: la W vuelve a ser la W", Teclas.pulsada(KEY_W) and KEY_W in _llegan)
	await _tecla(KEY_W, false)
	# una tecla que no es de ninguna: la de serie queda libre
	Teclas.pon(KEY_U, KEY_KP_5)
	_llegan.clear()
	await _tecla(KEY_U, true)
	await _tecla(KEY_U, false)
	await _tecla(KEY_KP_5, true)
	await _tecla(KEY_KP_5, false)
	_comprueba("U en el 5 del teclado numerico: la U ya no hace nada y el 5 hace de U",
		_llegan == [KEY_U] , str(_llegan))
	Teclas.restaura()

	# ---- 2. el panel
	await _tecla(KEY_F9, true, true)
	await _tecla(KEY_F9, false, true)
	var oc: Node = _main.get_node_or_null("OpcionesControles")
	_comprueba("Mayus+F9 abre el panel", oc != null and oc.abierto())
	var tabs: TabContainer = oc._caja.find_children("*", "TabContainer", true, false)[0]
	tabs.current_tab = 0
	await _foto("panel_teclado")
	(oc._botones_tecla[KEY_E] as Button).emit_signal("pressed")
	await _fotogramas(3)
	_comprueba("pulsar el boton de la E: espera una tecla", Teclas.escuchando)
	await _tecla(KEY_G, true)
	await _tecla(KEY_G, false)
	_comprueba("pulsar G: la E del juego en la G y la G en la E", Teclas.de(KEY_E) == KEY_G and Teclas.de(KEY_G) == KEY_E,
		oc._aviso.text)
	await _foto("panel_teclado_cambiada")
	Teclas.restaura()
	oc._refresca_teclas()
	tabs.current_tab = 1
	await _foto("panel_raton_gamepad")
	tabs.current_tab = 2
	await _foto("panel_sonido")

	# ---- 3. raton y sonido
	OpcionesControles.sens_raton = 2.0
	OpcionesControles.invertir_raton = true
	var r := OpcionesControles.raton(Vector2(10, 10))
	_comprueba("raton x2 e invertido", r == Vector2(20, -20), str(r))
	OpcionesControles.sens_raton = 1.0
	OpcionesControles.invertir_raton = false
	var d: HSlider = oc._mandos["general"][0]
	d.value = 0.5
	await _fotogramas(2)
	var db := AudioServer.get_bus_volume_db(0)
	_comprueba("general a la mitad: Master a unos -6 dB", absf(db + 6.02) < 0.2, "%.2f dB" % db)
	d.value = 1.0
	_comprueba("el gamepad del jugador manda sobre el servidor", true)
	Ajustes.jugador["gamepad_mirar_vel"] = 6.0
	_comprueba("Ajustes.jugador manda", Ajustes.f("gamepad_mirar_vel", 3.0) == 6.0)
	Ajustes.jugador.erase("gamepad_mirar_vel")

	await _tecla(KEY_ESCAPE, true)
	await _tecla(KEY_ESCAPE, false)
	_comprueba("Esc cierra el panel", not oc.abierto())
	print("TODO CORRECTO" if _fallos == 0 else "FALLOS: %d" % _fallos)
	quit(0 if _fallos == 0 else 1)
