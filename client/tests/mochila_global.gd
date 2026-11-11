extends SceneTree

# LA MOCHILA CON [I] EN CUALQUIER SITIO, Y APRENDER UN PLANO DESDE ELLA
#
#     MOCHILA='{"huecos":[{"id":"plano_pz_laser","n":1},{"id":"botiquin","n":2}]}' \
#         SCRIPT=mochila_global VENTANA=1 FOTOS=<dir> node server/tests/carga_cliente_real.js
#
# En vuelo pulsa [I]: la mochila se abre y suelta el raton (los canones no
# disparan con ella abierta). Clic derecho en el plano: sale «Aprender».
# Lo aprende y desaparece. [I] otra vez la cierra y el raton vuelve.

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
	for p in [true, false]:
		var e := InputEventKey.new()
		e.keycode = k
		e.physical_keycode = k
		e.pressed = p
		Input.parse_input_event(e)
		await process_frame
		await process_frame


func _hueco_de(id: String) -> int:
	var huecos: Array = _red.inventario.get("huecos", [])
	for i in huecos.size():
		if huecos[i] != null and str(huecos[i].get("id", "")) == id:
			return i
	return -1


func _arranca() -> void:
	_red = get_root().get_node("NetworkManager")
	_main = (load("res://scenes/Main.tscn") as PackedScene).instantiate()
	get_root().add_child(_main)
	await create_timer(0.5).timeout
	if not _red.is_connected_to_host:
		_red.socket.connect_to_url(_red.server_url)
	await _espera(func(): return _red.is_connected_to_host, 20.0)
	_red.send_json({"type": "c_auth", "name": "PilotoCarga", "password": "BancoIFCS123"})
	await _espera(func(): return is_instance_valid(_main.get("local_ship_node")), 60.0)
	await _dura(4.0)
	_red.pide_inventario()
	await _espera(func(): return _hueco_de("plano_pz_laser") >= 0, 10.0)
	comprueba("el plano está en la mochila", _hueco_de("plano_pz_laser") >= 0)

	var mg: Node = _main.get_node_or_null("MochilaGlobal")
	comprueba("hay mochila global", mg != null)
	if mg == null:
		return _fin()
	var fc = _main.get("flight_controls")
	if fc and bool(fc.is_enabled):
		fc._set_capture(true)
	await _toque(KEY_I)
	comprueba("[I] en vuelo abre la mochila", mg.panel.visible)
	comprueba("el ratón queda libre (ni dispara ni gira la cámara)", Input.mouse_mode == Input.MOUSE_MODE_VISIBLE 		and (fc == null or not bool(fc.is_enabled) or not bool(fc.mouse_captured)), "soltado de: " + str(mg._devolver))
	var de_quien := str(mg._devolver)
	var hud = _main.get("hud_limpio")
	comprueba("[I] ya no cambia el HUD", hud == null or not bool(hud.get("completo")))

	# Clic derecho sobre el plano: el menu tiene «Aprender».
	var i := _hueco_de("plano_pz_laser")
	var ev := InputEventMouseButton.new()
	ev.button_index = MOUSE_BUTTON_RIGHT
	ev.pressed = true
	mg.panel._clic_hueco(ev, i)
	var opciones: Array = []
	for k in mg.panel._menu.item_count:
		opciones.append(mg.panel._menu.get_item_text(k))
	comprueba("el menú del plano ofrece Aprender", opciones.has("Aprender"), str(opciones))
	await _dura(0.3)
	await _foto("mochila_menu_plano")
	mg.panel._menu.hide()
	mg.panel._opcion(3)
	await _espera(func(): return _hueco_de("plano_pz_laser") < 0, 10.0)
	comprueba("al aprenderlo sale de la mochila", _hueco_de("plano_pz_laser") < 0)
	await _dura(0.5)
	await _foto("mochila_plano_aprendido")

	# La bolsa de un caido, al lado (aqui sin bolsa de verdad: se le da lo
	# que contestaria el servidor, para ver el panel).
	_red.bolsa_abierta.disconnect(mg._al_bolsa)
	mg.abre_bolsa("b_prueba")
	await _dura(0.6)
	_red.bolsa_abierta.emit({"bolsaId": "b_prueba", "ok": true, "dueno": "Guardia 7",
		"cosas": [{"id": "rifle_precision", "n": 1}, {"id": "nucleo_datos", "n": 2}, {"id": "botiquin", "n": 3},
			{"id": "chatarra_placa", "n": 12}, {"id": "plano_pz_motor", "n": 1}]})
	await _dura(0.4)
	comprueba("[E] abre la bolsa al lado de la mochila", mg.bolsa.visible and mg.panel.visible
		and mg.bolsa.get_global_rect().end.x <= mg.panel.get_global_rect().position.x + 1,
		"%s | %s" % [mg.bolsa.get_global_rect(), mg.panel.get_global_rect()])
	comprueba("  la mochila sabe que hay bolsa (Dejar en la bolsa)", mg.panel.bolsa_id == "b_prueba")
	await _foto("mochila_con_bolsa")
	_red.bolsa_abierta.connect(mg._al_bolsa)
	_red.bolsa_abierta.emit({"bolsaId": "b_prueba", "ok": false, "razon": "Demasiado lejos.", "cosas": []})
	await process_frame
	comprueba("  alejarse la cierra y deja la mochila", not mg.bolsa.visible and mg.panel.visible)

	await _toque(KEY_I)
	comprueba("[I] otra vez la cierra", not mg.panel.visible)
	comprueba("y el ratón vuelve a quien lo tenía (%s)" % de_quien, Input.mouse_mode == Input.MOUSE_MODE_CAPTURED)
	_fin()


func _fin() -> void:
	print("")
	print("TODO CORRECTO" if fallos == 0 else "%d FALLOS" % fallos)
	quit(0 if fallos == 0 else 1)
