extends SceneTree

# LOS PANELES CON EL GAMEPAD, EN EL JUEGO DE VERDAD (fase 3)
#
#     NAVES_ADMINS=PilotoCarga CIUDAD=1 SCRIPT=gamepad_paneles VENTANA=1 FOTOS=<dir> node server/tests/carga_cliente_real.js
#
# Sin gamepad de verdad: los botones "mantenidos" y la fase 2 salen de Gamepad.prueba, y la
# navegacion de los menus (ui_up, ui_down, ui_accept) de eventos de joypad metidos en Input,
# como los mandaria un gamepad. A los mandos de la nave en la ciudad:
#   Back+↓ abre la mochila; el foco cae en un boton y lleva el marco; la cruceta lo mueve; con
#   el panel abierto el gamepad no toca la nave; B la cierra.
#   Start abre el menu de pausa; A pulsa el boton del foco.
#   Back+↑ abre el mapa, Back+Start la ayuda; el stick derecho baja la ayuda.

var _red: Node
var _main: Node
var _dir := ""
var _fallos := 0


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


# Botones "de verdad" para la fase 1 y 2 (se leen de Gamepad.prueba cada fotograma).
func _gp(botones: Array, ejes := {}) -> void:
	Gamepad.prueba = {"ejes": ejes, "botones": botones}
	Gamepad.usando = true
	await _fotogramas(3)


# Un toque de la cruceta o de A como evento de joypad (lo que mueve el foco: ui_down, ui_accept...).
func _toca(b: JoyButton) -> void:
	for pulsado in [true, false]:
		var ev := InputEventJoypadButton.new()
		ev.button_index = b
		ev.pressed = pulsado
		ev.device = 0
		Input.parse_input_event(ev)
		await _fotogramas(3)


func _popups_visibles() -> int:
	var n := 0
	for w in get_root().find_children("*", "Window", true, false):
		if (w as Window).visible:
			n += 1
	for c in get_root().find_children("*", "PopupMenu", true, false):
		if (c as Window).visible:
			n += 1
	return n


func _foco() -> Control:
	return get_root().gui_get_focus_owner()


func _nombre(n: Node) -> String:
	if n == null:
		return "nada"
	var t := ""
	if n is Button:
		t = " «%s»" % (n as Button).text.left(30)
	return "%s%s" % [n.name, t]


func _abre(que: String, botones: Array) -> Node:
	await _gp([])
	var con: Array = botones.slice(0, botones.size() - 1)
	await _gp(con)
	await _gp(botones)
	await _gp(con)
	await _gp([])
	await _espera(func(): return Gamepad.panel_activo() != null, 4.0)
	var p := Gamepad.panel_activo()
	_comprueba("se abre " + que, p != null, _nombre(p))
	return p


func _cierra(que: String) -> void:
	await _gp([JOY_BUTTON_B])
	await _gp([])
	await _espera(func(): return Gamepad.panel_activo() == null, 3.0)
	_comprueba("B cierra " + que, Gamepad.panel_activo() == null, _nombre(Gamepad.panel_activo()))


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
	await _espera(func(): return Gamepad.contexto() == "nave", 20.0)
	_comprueba("a los mandos (contexto nave)", Gamepad.contexto() == "nave", Gamepad.contexto())

	# ---- mochila: Back+↓
	var p := await _abre("la mochila (Back+↓)", [JOY_BUTTON_BACK, JOY_BUTTON_DPAD_DOWN])
	if p:
		await _fotogramas(5)
		var f0 := _foco()
		_comprueba("el foco cae dentro del panel", f0 != null and (p == f0 or p.is_ancestor_of(f0)), _nombre(f0))
		var marco = get_root().get_node("GamepadNodo")._marco
		_comprueba("se ve el marco del foco", marco.visible)
		await _foto("mochila_foco")
		await _toca(JOY_BUTTON_DPAD_DOWN)
		await _toca(JOY_BUTTON_DPAD_RIGHT)
		var f1 := _foco()
		_comprueba("la cruceta mueve el foco", f1 != f0, "%s -> %s" % [_nombre(f0), _nombre(f1)])
		await _foto("mochila_cruceta")
		# X: clic derecho sobre el objeto elegido (sus opciones). Se vuelve al primero (tiene algo).
		if f0 is Control:
			(f0 as Control).grab_focus()
		await _fotogramas(3)
		var antes_popups := _popups_visibles()
		Gamepad.registro.clear()
		await _gp([JOY_BUTTON_X])
		await _gp([])
		await _fotogramas(6)
		_comprueba("X manda un clic derecho", Gamepad.registro.has(["clic_der", true]), str(Gamepad.registro))
		var con_opciones := _popups_visibles()
		_comprueba("X abre las opciones del objeto", con_opciones > antes_popups, "%d -> %d ventanas" % [antes_popups, con_opciones])
		var pop := Gamepad.menu_emergente()
		await _fotogramas(3)
		_comprueba("el menu de opciones toma el foco con la 1ª opcion", pop != null and pop.get_focused_item() == 0,
			str(pop.get_focused_item()) if pop else "sin menu")
		await _foto("mochila_x_opciones")
		await _gp([JOY_BUTTON_B])
		await _gp([])
		await _fotogramas(6)
		_comprueba("el primer B cierra solo las opciones", _popups_visibles() == antes_popups and Gamepad.panel_activo() != null)
		# con el panel abierto el gamepad no toca la nave
		Gamepad.prueba = {"ejes": {JOY_AXIS_LEFT_Y: -1.0, JOY_AXIS_TRIGGER_RIGHT: 1.0}, "botones": [JOY_BUTTON_A]}
		_comprueba("con panel: ni stick ni gatillos ni botones", Gamepad.stick_izq() == Vector2.ZERO
			and Gamepad.gatillos() == 0.0 and not Gamepad.boton(JOY_BUTTON_A))
		await _gp([])
		await _cierra("la mochila")

	# ---- pausa: Start; A pulsa el boton del foco
	p = await _abre("el menu de pausa (Start)", [JOY_BUTTON_START])
	if p:
		await _fotogramas(5)
		var f := _foco()
		print("    foco en la pausa: ", _nombre(f))
		await _foto("pausa_foco")
		var pulsado := [false]
		if f is BaseButton:
			(f as BaseButton).pressed.connect(func(): pulsado[0] = true, CONNECT_ONE_SHOT)
		await _toca(JOY_BUTTON_A)
		_comprueba("A pulsa el boton del foco", pulsado[0], _nombre(f))
		await _fotogramas(10)
		if Gamepad.panel_activo() != null:
			await _cierra("la pausa")

	# ---- mapa: Back+↑
	p = await _abre("el mapa (Back+↑)", [JOY_BUTTON_BACK, JOY_BUTTON_DPAD_UP])
	if p:
		await _fotogramas(5)
		_comprueba("el mapa (sin botones): cursor virtual solo", Gamepad.cursor_virtual)
		var m0 := get_root().get_mouse_position()
		await _gp([], {JOY_AXIS_LEFT_X: 1.0, JOY_AXIS_LEFT_Y: 1.0})
		await _fotogramas(30)
		await _gp([])
		var m1 := get_root().get_mouse_position()
		_comprueba("el stick izquierdo mueve el puntero", m1.distance_to(m0) > 50.0, "%s -> %s" % [m0, m1])
		Gamepad.registro.clear()
		await _gp([JOY_BUTTON_A])
		await _gp([])
		_comprueba("A hace clic con el cursor", Gamepad.registro == [["clic_izq", true], ["clic_izq", false]], str(Gamepad.registro))
		await _foto("mapa_cursor")
		await _cierra("el mapa")
		_comprueba("al cerrar se apaga el cursor", not Gamepad.cursor_virtual)

	# ---- ayuda: Back+Start; el stick derecho baja el texto
	p = await _abre("la ayuda (Back+Start)", [JOY_BUTTON_BACK, JOY_BUTTON_START])
	if p:
		await _foto("ayuda_foco")
		var sc: ScrollContainer = Gamepad._scroll_de(_foco(), p)
		var antes := sc.scroll_vertical if sc else -1
		Gamepad.prueba = {"ejes": {JOY_AXIS_RIGHT_Y: 1.0}, "botones": []}
		await _fotogramas(30)
		Gamepad.prueba = {"ejes": {}, "botones": []}
		var rt := get_root().gui_get_focus_owner()
		var desplazo := sc != null and sc.scroll_vertical > antes
		if not desplazo:
			# (la ayuda escribe en un RichTextLabel con su propia barra)
			for r in p.find_children("*", "RichTextLabel", true, false):
				if (r as RichTextLabel).is_visible_in_tree() and (r as RichTextLabel).get_v_scroll_bar().value > 0:
					desplazo = true
		_comprueba("el stick derecho desplaza el texto", desplazo, "scroll %s -> %s" % [antes, sc.scroll_vertical if sc else -1])
		await _foto("ayuda_bajada")
		await _cierra("la ayuda")

	Gamepad.prueba = {}
	print("TODO CORRECTO" if _fallos == 0 else "FALLOS: %d" % _fallos)
	quit(0 if _fallos == 0 else 1)
