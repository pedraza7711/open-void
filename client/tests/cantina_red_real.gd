extends SceneTree

# LA CANTINA POR LA RED, CON EL JUEGO DE VERDAD (lo lanza server/tests/cantina_cliente_real.js)
#
# Main.tscn conectado a un servidor de prueba (NAVES_TEST_POSADO: estar "en una ciudad" sin aterrizar).
# Hace lo que hace CantinaCarreras al entrar -c_cantina_entra y encender RetransmisionCarrera- y comprueba
# que el servidor responde con los circuitos del sistema, que la casa abre una carrera, que la tele monta
# ese circuito con el planeta de verdad (su radio y su semilla), que se apuesta al favorito desde aqui y
# que al acabar llega el resultado y el aviso de la cantina. Con FOTOS, saca la tele en varios momentos.

const TELE := preload("res://scripts/RetransmisionCarrera.gd")

var fallos := 0
var _red: Node
var _main: Node
var _tele: Node
var _cantina: Array = []
var _carrera: Array = []
var _premios: Array = []
var _eventos: Array = []
var _fin: Dictionary = {}


func comprueba(n: String, c: bool, d: String = "") -> void:
	if not c:
		fallos += 1
	print("  ", "OK  " if c else "MAL ", " ", n, "   ", d)


func _initialize() -> void:
	create_timer(330.0).timeout.connect(func():
		print("  MAL  el banco no termino")
		quit(1))
	_arranca.call_deferred()


func _espera(cond: Callable, seg: float) -> bool:
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < seg * 1000.0:
		if cond.call():
			return true
		await process_frame
	return cond.call()


func _foto(nombre: String) -> void:
	var dir := OS.get_environment("FOTOS")
	if dir == "" or DisplayServer.get_name() == "headless":
		return
	DirAccess.make_dir_recursive_absolute(dir)
	await RenderingServer.frame_post_draw
	var img := (_tele.textura_programa() as Texture2D).get_image()
	if img:
		img.save_png(dir.path_join(nombre + ".png"))


func _arranca() -> void:
	_red = get_root().get_node("NetworkManager")
	_main = (load("res://scenes/Main.tscn") as PackedScene).instantiate()
	get_root().add_child(_main)
	await _espera(func(): return false, 0.5)
	if not _red.is_connected_to_host:
		_red.socket.connect_to_url(_red.server_url)
	await _espera(func(): return _red.is_connected_to_host, 20.0)
	_red.send_json({"type": "c_auth", "name": OS.get_environment("PILOTO"), "password": "BancoIFCS123"})
	var ok := await _espera(func(): return _main.get("local_ship_node") != null, 25.0)
	comprueba("entra en el juego", ok)
	_red.cantina.connect(func(d): _cantina.append(d))
	_red.carrera.connect(func(d): _carrera.append(d))
	_red.cantina_premio.connect(func(d): _premios.append(d))
	_red.carrera_evento.connect(func(d): _eventos.append(d))
	_red.carrera_fin.connect(func(d): _fin = d)
	# Lo que hace CantinaCarreras._entra.
	_tele = TELE.new()
	get_root().add_child(_tele)
	_red.send_json({"type": "c_cantina_entra"})
	ok = await _espera(func(): return not _cantina.is_empty(), 10.0)
	# Como CantinaCarreras: "sigo dentro" cada 30 s. Sin esto el servidor da al piloto por ido a los 90 s
	# y no le canta los premios (con los planetas de 70-100 km la carrera ya pasa de ese minuto y medio).
	var sigue := Timer.new()
	sigue.wait_time = 30.0
	sigue.timeout.connect(func(): _red.send_json({"type": "c_cantina_entra"}))
	get_root().add_child(sigue)
	sigue.start()
	var ent: Dictionary = _cantina[0] if ok else {}
	comprueba("el servidor deja entrar en la cantina", bool(ent.get("ok", false)), str(ent.get("motivo", "")))
	comprueba("  y da los circuitos del sistema", (ent.get("circuitos", []) as Array).size() > 0,
		", ".join((ent.get("circuitos", []) as Array).map(func(c): return str(c.get("nombre", "")))))
	_tele.al_entrar(ent)
	_tele.set_activa(true)
	ok = await _espera(func(): return _eventos.any(func(e): return str(e.get("tipo", "")) == "abre"), 30.0)
	comprueba("la casa abre una carrera para la cantina", ok)
	ok = await _espera(func(): return _tele.circuito_actual() != "" and str(_tele.sesion_actual().get("estado", "")) == "inscripcion", 10.0)
	comprueba("la tele la sigue", ok, _tele.nombre_circuito())
	# El planeta de la tele es el de verdad.
	var pid := ""
	for c in ent.get("circuitos", []):
		if str(c.get("id", "")) == _tele.circuito_actual():
			pid = str(c.get("planetId", ""))
	var real = _main.active_ships.get(pid)
	var fan = _tele.get("_fantasma")
	comprueba("con el relieve del planeta de verdad", real != null and fan != null and is_equal_approx(float(fan.terrain_seed), float(real.terrain_seed))
		and float(real.terrain_seed) != 0.0, "%s semilla %s" % [pid, str(fan.terrain_seed) if fan else "?"])
	await _espera(func(): return is_instance_valid(_tele.get("_suelo")), 30.0)
	comprueba("  y su suelo", is_instance_valid(_tele.get("_suelo")))
	await _espera(func(): return false, 2.0)
	await _foto("01_apuestas")
	# Apuesta al favorito.
	var cuotas: Dictionary = _tele.cuotas_de(_tele.circuito_actual())
	var fav := ""
	for k in cuotas:
		if fav == "" or float(cuotas[k]) < float(cuotas[fav]):
			fav = str(k)
	_red.send_json({"type": "c_carrera_apuesta", "circuitoId": _tele.circuito_actual(), "piloto": fav, "cantidad": 500})
	ok = await _espera(func(): return _carrera.any(func(m): return str(m.get("accion", "")) == "apuesta"), 10.0)
	var ap: Dictionary = {}
	for m in _carrera:
		if str(m.get("accion", "")) == "apuesta":
			ap = m
	comprueba("apuesta 500 al favorito desde la cantina", bool(ap.get("ok", false)),
		"%s x%s, saldo %s" % [str(ap.get("nombrePiloto", ap.get("motivo", ""))), str(ap.get("cuota", "")), str(ap.get("credits", ""))])
	# La carrera.
	ok = await _espera(func(): return str(_tele.sesion_actual().get("estado", "")) == "corriendo", 60.0)
	comprueba("la carrera arranca", ok)
	for i in 4:
		await _espera(func(): return false, 6.0)
		await _foto("%02d_carrera" % (i + 2))
	var e: Dictionary = _tele.get("_e")
	comprueba("la tele rueda a los pilotos", not e.is_empty() and (e["pilotos"] as Dictionary).size() >= 3,
		"%d" % ((e["pilotos"] as Dictionary).size() if not e.is_empty() else 0))
	ok = await _espera(func(): return not _fin.is_empty(), 150.0)
	comprueba("la carrera acaba", ok, str((_fin.get("resultados", []) as Array).slice(0, 3).map(func(r): return r.get("nombre", ""))))
	ok = await _espera(func(): return _carrera.any(func(m): return str(m.get("accion", "")) == "resultado") and not _premios.is_empty(), 10.0)
	var res: Dictionary = {}
	for m in _carrera:
		if str(m.get("accion", "")) == "resultado":
			res = m
	var gana := str((_fin.get("resultados", [{}]) as Array)[0].get("id", "")) == fav
	comprueba("llega el resultado de la apuesta", ok and (int(res.get("ganado", -1)) > 0) == gana,
		"%s; ganado %s; saldo %s" % ["acerto" if gana else "fallo", str(res.get("ganado", "")), str(res.get("credits", ""))])
	comprueba("y el aviso de la cantina", not _premios.is_empty())
	await _espera(func(): return false, 1.0)
	await _foto("06_resultados")
	_red.send_json({"type": "c_cantina_sale"})
	await _espera(func(): return _cantina.size() >= 2, 5.0)
	comprueba("sale de la cantina", _cantina.size() >= 2 and str(_cantina[-1].get("accion", "")) == "sale")
	print("\n" + ("--- todo bien" if fallos == 0 else "--- %d fallo(s)" % fallos))
	quit(1 if fallos else 0)
