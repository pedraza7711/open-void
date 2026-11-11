extends SceneTree

# EL PROBADOR POR PRENDAS, EN EL JUEGO REAL (con ventana)
#
#     NAVES_ROPA_TODO=1 SCRIPT=probador_juego VENTANA=1 FOTOS=<dir> \
#         node server/tests/carga_cliente_real.js
#
# Con toda la ropa abierta (NAVES_ROPA_TODO=1, que lo que se prueba aqui es
# vestirse; comprar esta en ropa_en_juego.js): abre el probador con O, mezcla
# un casco y unas botas de otros estilos con lo que lleva, se viste, y el
# servidor lo confirma y lo guarda como su look.

var fallos := 0
var _red: Node
var _main: Node


func comprueba(n: String, c: bool, d: String = "") -> void:
	if not c:
		fallos += 1
	print("  ", "OK  " if c else "MAL ", " ", n, "   ", d)


func _initialize() -> void:
	get_root().size = Vector2i(1600, 900)
	create_timer(90.0).timeout.connect(func():
		print("  MAL  el banco no termino en 90 s")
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


# La primera prenda de ese hueco que no sea del conjunto `menos`.
func _elige(menu, hueco: String, menos: String) -> String:
	menu._pon_hueco(hueco)
	for i in menu._filas.size():
		var f: Dictionary = menu._filas[i]
		if str(f["tipo"]) == "pieza" and not str(f["valor"]).begins_with(menos):
			menu._lista.select(i)
			menu._al_elegir(i)
			return str(f["valor"])
	return ""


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
		return not _red.ropa_catalogo.is_empty() and _red.look != "" and _main.get("local_ship_node") != null, 25.0)
	comprueba("llegan el catalogo de ropa y lo que lleva", lista, _red.look)
	if not lista:
		_fin()
		return
	await _dura(1.0)
	await _toque(KEY_O)
	var menu = _main.find_child("MenuAtuendo", true, false)
	var abierto: bool = menu != null and await _espera(func(): return menu.abierto(), 3.0)
	comprueba("la O abre el probador", abierto)
	if not abierto:
		_fin()
		return
	await _dura(0.6)
	var casco := _elige(menu, "Cabeza", "Piloto_")
	var botas := _elige(menu, "Pies", "Piloto_")
	var capa := _elige(menu, "Capa", "Piloto_")
	await _dura(0.8)
	var probado: String = menu._look_probado()
	comprueba("se mezclan casco, botas y capa de otros estilos", probado.contains(casco) and probado.contains(botas)
		and probado.contains(capa) and probado.contains("Piloto_Mono"), probado)
	await _foto("probador_1_mezcla")
	menu._vestir()
	var confirmado := await _espera(func(): return _red.look == probado, 4.0)
	comprueba("se viste y el servidor lo da por bueno", confirmado and not menu.abierto(), _red.look)
	await _dura(1.0)
	await _foto("probador_2_vestido")
	_fin()


func _fin() -> void:
	print("")
	print("TODO CORRECTO" if fallos == 0 else "%d FALLOS" % fallos)
	quit(0 if fallos == 0 else 1)
