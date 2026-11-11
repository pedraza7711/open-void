extends SceneTree

# IA DE LA NAVE EN EL JUEGO REAL (lado cliente)
#
#     node server/tests/ia_nave_en_juego.js
#
# Main.tscn de verdad contra el servidor con un F5 falso:
#   - al entrar, la IA da la bienvenida con voz (baja el audio por HTTP),
#     con subtitulo, y la radio se aparta mientras habla;
#   - al acabar, la radio vuelve;
#   - al entrar en curvatura, lo comenta;
#   - el nivel (normal / callada / silenciada) se guarda.

var fallos := 0
var _red: Node
var _main: Node
var _momentos: Array = []


func comprueba(n: String, c: bool, d: String = "") -> void:
	if not c:
		fallos += 1
	print("  ", "OK  " if c else "MAL ", " ", n, "   ", d)


func _initialize() -> void:
	Engine.max_fps = 60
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


func _fin() -> void:
	print("")
	print("TODO CORRECTO" if fallos == 0 else "%d FALLOS" % fallos)
	quit(0 if fallos == 0 else 1)


func _arranca() -> void:
	if DirAccess.dir_exists_absolute("user://ia_nave/"):
		for f in DirAccess.get_files_at("user://ia_nave/"):
			DirAccess.remove_absolute("user://ia_nave/" + f)
	var cfg := ConfigFile.new()
	cfg.set_value("ia", "nivel", "normal")
	cfg.set_value("ia", "volumen", -4.0)
	cfg.save("user://ia_nave.cfg")

	_red = get_root().get_node("NetworkManager")
	_red.ia_nave.connect(func(info: Dictionary): _momentos.append(str(info.get("momento", ""))))
	_main = (load("res://scenes/Main.tscn") as PackedScene).instantiate()
	get_root().add_child(_main)
	await _dura(0.5)
	if not _red.is_connected_to_host:
		_red.socket.connect_to_url(_red.server_url)
	comprueba("conecta", await _espera(func(): return _red.is_connected_to_host, 20.0))
	_red.send_json({"type": "c_auth", "name": "PilotoIA", "password": "BancoIFCS123"})
	comprueba("entra en la nave", await _espera(func(): return _main.get("local_ship_node") != null, 25.0))
	var ia: Node = _main.get("ia_nave")
	var radio: Node = _main.get("radio")
	comprueba("MainManager crea la IA de la nave", ia != null)
	if ia == null:
		_fin()
		return

	print("--- La bienvenida ---")
	var llega := await _espera(func(): return "bienvenida" in _momentos, 25.0)
	comprueba("al entrar, la IA da la bienvenida", llega)
	var partes: Array = ia.ultimo.get("partes", [])
	comprueba("con su audio de F5", partes.size() > 0 and str(partes[0].get("archivo", "")).begins_with("voz/"),
		str(partes[0].get("texto", "")) if partes.size() else "")
	var suena := await _espera(func(): return ia._jugador.playing, 10.0)
	comprueba("se baja por HTTP y suena", suena, "%d en cache" % DirAccess.get_files_at("user://ia_nave/").size())
	comprueba("con subtitulo", ia._panel.visible and ia._etiqueta.text.begins_with("IA"), ia._etiqueta.text.left(70))
	comprueba("y la radio se aparta mientras habla", radio == null or radio.agachada)
	var captura := OS.get_environment("CAPTURA")
	if captura != "":
		await _dura(0.3)
		get_root().get_texture().get_image().save_png(captura)
	var acaba := await _espera(func(): return ia.diciendo() == "" and ia._cola.is_empty(), 30.0)
	comprueba("termina", acaba)
	# La torre de la ciudad puede dar el contacto justo despues (la nave aparece en su zona): la
	# radio sigue apartada con razon mientras habla. Se espera a que callen las dos.
	var torre: Node = get_first_node_in_group("torre")
	var vuelve := await _espera(func(): return radio == null or not radio.agachada, 20.0)
	comprueba("y la radio vuelve", vuelve,
		"ia: '%s' · torre: '%s'" % [ia.diciendo(), torre.diciendo() if torre else ""])

	print("--- En curvatura ---")
	# Hacia el primer planeta del sistema (desde el wipe no hay Jita: los ids salen del mundo).
	var destino := ""
	for id in _main.active_ships.keys():
		if str(id).begins_with("planet_"):
			destino = str(id)
			break
	_red.send_warp_to(destino)
	var curva := await _espera(func(): return "curvatura" in _momentos, 25.0)
	comprueba("al entrar en curvatura lo comenta", curva, str(_momentos))

	print("--- Cuanto habla ---")
	ia.pon_nivel("silenciada")
	var leido := ConfigFile.new()
	leido.load("user://ia_nave.cfg")
	comprueba("silenciada se guarda", str(leido.get_value("ia", "nivel", "")) == "silenciada")
	comprueba("y corta lo que estuviera diciendo", ia.diciendo() == "" and not ia._jugador.playing)
	ia.pon_nivel("normal")
	_fin()
