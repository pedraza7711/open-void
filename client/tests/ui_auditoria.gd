extends SceneTree

# FOTOS DE TODA LA UI PARA AUDITARLA
#
#     SCRIPT=ui_auditoria VENTANA=1 FOTOS=<dir> node server/tests/carga_cliente_real.js
#
# Login, HUD en vuelo y cada panel que abre una tecla, uno a uno: se abre,
# se fotografia y se cierra con la misma tecla (o Esc).
# Comprueba ademas que con un panel abierto las letras no llegan a la nave,
# que Esc abre el menu y lo cierra, y fotografia la interfaz a 1280x720 y
# 2560x1440 (ESCALAS=0 se las salta).

var _red: Node
var _main: Node
var fallos := 0
var _ordenes: Array = []


func comprueba(n: String, c: bool, d: String = "") -> void:
	if not c:
		fallos += 1
	print("  ", "OK  " if c else "MAL ", " ", n, "   ", d)


func _initialize() -> void:
	get_root().size = Vector2i(1600, 900)
	create_timer(240.0).timeout.connect(func():
		print("  MAL  el banco no termino en 240 s")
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
	print("  OK   foto ", nombre)


func _toque(k: Key, shift := false) -> void:
	for p in [true, false]:
		var e := InputEventKey.new()
		e.keycode = k
		e.physical_keycode = k
		e.shift_pressed = shift
		e.pressed = p
		Input.parse_input_event(e)
		await process_frame
		await process_frame


func _panel(nombre: String, k: Key, cierra: Key = KEY_NONE, shift := false) -> void:
	await _toque(k, shift)
	await _dura(1.2)
	await _foto(nombre)
	await _toque(cierra if cierra != KEY_NONE else k, shift)
	await _dura(0.6)


func _arranca() -> void:
	_red = get_root().get_node("NetworkManager")
	_main = (load("res://scenes/Main.tscn") as PackedScene).instantiate()
	get_root().add_child(_main)
	await _dura(0.5)
	if not _red.is_connected_to_host:
		_red.socket.connect_to_url(_red.server_url)
	await _espera(func(): return _red.is_connected_to_host, 20.0)
	await _dura(4.0)
	await _foto("01_login")

	_red.send_json({"type": "c_auth", "name": "PilotoCarga", "password": "BancoIFCS123"})
	var h_ok := await _espera(func():
		var h = _main.get("current_hangar_node")
		return h != null and bool(h._dentro_de_nave), 30.0)
	await _dura(2.0)
	await _foto("02_a_pie_en_la_nave")
	await _panel("03_mochila_a_pie", KEY_I)
	if h_ok:
		_main.get("current_hangar_node")._sientate()
		await _espera(func(): return _main.get("current_hangar_node") == null, 10.0)
	await _dura(4.0)
	await _foto("04_hud_vuelo")
	var fc: Node = _main.get_node_or_null("FlightControls")
	if fc:
		fc.orden_enviada.connect(func(o, _v): _ordenes.append(o))
	# Con el probador abierto, la N no enciende el crucero.
	await _toque(KEY_O)
	await _dura(0.8)
	_ordenes.clear()
	await _toque(KEY_N)
	await _toque(KEY_G)
	comprueba("con un panel abierto las letras no van a la nave", _ordenes.is_empty(), str(_ordenes))
	await _toque(KEY_ESCAPE)
	await _dura(0.5)
	await _toque(KEY_G)
	comprueba("sin panel, la G si llega", _ordenes.has("gsafe"), str(_ordenes))
	await _toque(KEY_G)
	await _panel("05_hud_extendido", KEY_I, KEY_NONE, true)
	await _panel("06_mochila_vuelo", KEY_I)
	await _panel("07_mapa_f4", KEY_F4, KEY_ESCAPE)
	await _panel("08_escuadron_f6", KEY_F6)
	await _panel("09_misiones_f7", KEY_F7)
	await _panel("10_sistemas_f8", KEY_F8)
	await _panel("11_video_f9", KEY_F9)
	await _panel("12_wiki_f12", KEY_F12)
	await _panel("13_atuendo_o", KEY_O, KEY_ESCAPE)
	await _panel("14_taller_n", KEY_N, KEY_ESCAPE)
	await _panel("15_chat_enter", KEY_ENTER, KEY_ESCAPE)
	var menu: Node = _main.get_node_or_null("MenuPausa")
	await _toque(KEY_ESCAPE)
	await _dura(0.8)
	comprueba("Esc abre el menu", menu != null and menu.abierto())
	await _foto("16_esc")
	await _toque(KEY_ESCAPE)
	await _dura(0.5)
	comprueba("y Esc lo cierra", menu != null and not menu.abierto())
	await _toque(KEY_F9)
	await _dura(0.5)
	await _toque(KEY_ESCAPE)
	await _dura(0.5)
	comprueba("Esc con F9 abierto cierra F9 y no abre el menu", menu != null and not menu.abierto())

	if OS.get_environment("ESCALAS") != "0" and DisplayServer.get_name() != "headless":
		for tam in [Vector2i(1280, 720), Vector2i(2560, 1440)]:
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
			get_root().size = tam
			await _dura(1.5)
			await _foto("17_hud_%dx%d" % [tam.x, tam.y])
			await _panel("18_video_%dx%d" % [tam.x, tam.y], KEY_F9)
	print("")
	print("TODO CORRECTO" if fallos == 0 else "%d FALLOS" % fallos)
	quit(0 if fallos == 0 else 1)
