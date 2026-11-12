extends SceneTree

# EL TALLER EN EL JUEGO REAL: Main.tscn de verdad contra el servidor que deja
# listo server/tests/taller_cliente_real.js (puerto 8090, nave posada junto a
# la casa de "Forjadora", mineral de lotes en el almacen). Baja con [H], va a
# la casa, abre el taller con [N] y fabrica por el camino del jugador
# (TallerPanel + NetworkManager), con el servidor midiendo la cercania.
#
#   VENTANA=1 FOTOS=<dir> node server/tests/taller_cliente_real.js
#
# NECESITA VENTANA para las capturas (salen en SALIDA).

var fallos := 0
var _red: Node
var _main: Node
var _dir := ""
var _taller_msgs: Array = []


func comprueba(n: String, c: bool, d: String = "") -> void:
	if not c:
		fallos += 1
	print("  ", "OK  " if c else "MAL ", " ", n, "   ", d)


func _initialize() -> void:
	_dir = OS.get_environment("SALIDA")
	if _dir == "":
		_dir = ProjectSettings.globalize_path("user://taller")
	DirAccess.make_dir_recursive_absolute(_dir)
	create_timer(240.0).timeout.connect(func():
		print("  MAL  el banco no termino en 240 s")
		quit(1))
	_arranca.call_deferred()


# En tiempo real: sin ventana los fotogramas van mas deprisa que 60 por segundo.
func _espera(cond: Callable, seg: float) -> bool:
	var fin := Time.get_ticks_msec() + int(seg * 1000.0)
	while Time.get_ticks_msec() < fin:
		if cond.call():
			return true
		await process_frame
	return cond.call()


func _tecla(k: Key) -> void:
	var e := InputEventKey.new()
	e.keycode = k
	e.physical_keycode = k
	e.pressed = true
	get_root().push_input(e)
	var s := InputEventKey.new()
	s.keycode = k
	s.physical_keycode = k
	s.pressed = false
	get_root().push_input(s)


func _foto(nombre: String) -> void:
	await process_frame
	await process_frame
	await process_frame
	# Sin ventana no hay imagen que guardar: el banco sigue midiendo igual.
	if DisplayServer.get_name() == "headless":
		return
	get_root().get_texture().get_image().save_png(_dir.path_join(nombre + ".png"))
	print("DEBUG foto ", _dir.path_join(nombre + ".png"))


func _placas(r: Dictionary) -> int:
	var n := 0
	for x in (r.get("estado", {}) as Dictionary).get("inv", []):
		if str(x.get("plano", "")) == "comp_placa":
			n += 1
	return n


func _taller_res() -> Dictionary:
	var antes := _taller_msgs.size()
	await _espera(func(): return _taller_msgs.size() > antes, 6.0)
	await process_frame
	return _taller_msgs[_taller_msgs.size() - 1] if _taller_msgs.size() > antes else {}


func _fin() -> void:
	print("")
	print("TODO CORRECTO" if fallos == 0 else "%d FALLOS" % fallos)
	quit(0 if fallos == 0 else 1)


func _arranca() -> void:
	_red = get_root().get_node("NetworkManager")
	_main = (load("res://scenes/Main.tscn") as PackedScene).instantiate()
	get_root().add_child(_main)
	get_root().size = Vector2i(1280, 720)
	var con := await _espera(func(): return _red.is_connected_to_host and _red.local_player_id != "", 20.0)
	comprueba("el juego conecta", con)
	_red.industria.connect(func(d):
		if str(d.get("type", "")) == "s_taller":
			_taller_msgs.append(d))
	_red.send_json({"type": "c_auth", "name": "Forjadora", "password": "BancoTaller123"})
	await _espera(func(): return _main.get("local_ship_node") != null and bool(_main.get("local_ship_node").get("is_landed")), 20.0)
	var nave = _main.get("local_ship_node")
	comprueba("la nave está posada junto a la casa", nave != null and bool(nave.get("is_landed")))
	if nave == null:
		_fin()
		return
	await _espera(func(): return false, 2.0)

	print("=== Bajar y abrir el taller ===")
	var map = _main.get("modo_a_pie")
	print("DEBUG antes de H: hangar=", _main.get("current_hangar_node"), " a_pie=", map.a_pie() if map else "-", " estacion=", _main.get("estacion_sesion"))
	for intento in 3:
		_tecla(KEY_H)
		if await _espera(func(): return _main.get("current_hangar_node") != null and is_instance_valid(_main.get("current_hangar_node")) and _main.get("current_hangar_node").get("fps_pilot") != null, 6.0):
			break
		print("DEBUG tras H ", intento, ": hangar=", _main.get("current_hangar_node"), " a_pie=", map.a_pie() if map else "-", " hud=", _main.hud_label.text if _main.get("hud_label") else "")
	var hangar = _main.get("current_hangar_node")
	comprueba("[H] baja a caminar", hangar != null)
	if hangar == null:
		_fin()
		return
	# Al cargar se aparece dentro de la nave: se sale por la escotilla, como
	# quien llega andando hasta ella y pulsa [E].
	if bool(hangar.get("_dentro_de_nave")):
		hangar._sale_por_escotilla()
		await _espera(func(): return hangar.get_node_or_null("TallerPanel") != null, 6.0)
	var piloto: Node3D = hangar.get("fps_pilot")
	var taller: Node = hangar.get_node_or_null("TallerPanel")
	comprueba("el taller está montado", taller != null)
	await _espera(func(): return false, 2.5)
	var pl = _main.active_ships.get((OS.get_environment("PLANETA_ID") if OS.has_environment("PLANETA_ID") else "planet_G0_0_1"))
	var viv = pl.get("planet_housing") if pl != null and is_instance_valid(pl) else null
	await _espera(func(): return viv != null and viv.nodo_de_casa("casa_real") != null, 8.0)
	var h: Node3D = viv.nodo_de_casa("casa_real") if viv != null else null
	comprueba("la casa está dibujada", h != null)
	if taller == null or h == null:
		_fin()
		return
	piloto.global_position = h.to_global(Vector3(0, 0.1, 5.5))
	piloto.velocity = Vector3.ZERO
	await _espera(func(): return false, 1.5)
	_tecla(KEY_N)
	var r := await _taller_res()
	comprueba("[N] abre el taller", bool(taller.visible_panel) and not r.is_empty(), str(r.get("motivo", "")))
	await _espera(func(): return not (taller._lotes as Dictionary).is_empty(), 4.0)
	var est: Dictionary = r.get("estado", {})
	var ops: Array = (est.get("opciones", {}) as Dictionary).get("comp_placa", [[]])[0]
	comprueba("el almacén da los lotes como ingredientes", ops.size() >= 2, str(ops.map(func(o): return o.get("nombre", ""))))
	taller._plano_sel = "comp_placa"
	taller._elegidas["comp_placa"] = ["alm|Feldespato|LORVANE"]
	taller._dibuja()
	await _foto("taller_01_fabricar")

	# «¿Dónde lo consigo?» junto a cada ingrediente: abre la wiki de la ayuda (F12).
	var donde: Button = null
	for b in taller.find_children("*", "Button", true, false):
		if b.visible and str(b.text).contains("¿Dónde lo consigo?"):
			donde = b
			break
	comprueba("cada ingrediente tiene «¿Dónde lo consigo?»", donde != null)
	if donde:
		donde.pressed.emit()
		var ayuda: Node = get_first_node_in_group("ayuda_juego")
		comprueba("abre la wiki en los grupos de material", ayuda != null and ayuda.abierta()
			and ayuda._texto.get_parsed_text().contains("Grupos de material"), ayuda._buscador.text if ayuda else "")
		await _foto("taller_01b_donde_lo_consigo")
		if ayuda:
			ayuda.cierra()
			# F12 segun el sitio: a pie junto a la casa, «Casa y decoración».
			var main_n: Node = get_root().get_node_or_null("Main")
			var sitio: String = main_n.contexto_ayuda() if main_n and main_n.has_method("contexto_ayuda") else ""
			ayuda._sitio_previo = ""
			ayuda.abre()
			comprueba("F12 a pie en el planeta abre «Casa y decoración»", sitio == "a_pie" and ayuda._actual == 17,
				sitio + " → tema " + str(ayuda._actual))
			ayuda.cierra()

	print("=== Prototipo y experimentación ===")
	taller.empieza()
	r = await _taller_res()
	var proto = (r.get("estado", {}) as Dictionary).get("proto")
	comprueba("empieza el prototipo", proto is Dictionary, str(r.get("motivo", "")))
	taller.experimenta("dur")
	r = await _taller_res()
	comprueba("experimentar", str(r.get("resultado", "")) != "", str(r.get("resultado", "")))
	if str(r.get("resultado", "")) != "roto":
		taller.experimenta("dur")
		r = await _taller_res()
	await _foto("taller_02_prototipo")
	if (r.get("estado", {}) as Dictionary).get("proto") is Dictionary:
		taller._nombre_fijado = "Placa Orvane"
		taller.termina(true)
		r = await _taller_res()
	comprueba("sale la placa", r.get("item") is Dictionary or str(r.get("resultado", "")) == "roto", str(r.get("item", {}).get("nombre", "")))

	print("=== En serie ===")
	var fijados: Array = (r.get("estado", {}) as Dictionary).get("fijados", [])
	if not fijados.is_empty():
		taller._fijado_sel = str(fijados[0].get("id", ""))
		taller._serie_n = 3
		taller._elegidas["comp_placa"] = ["alm|Feldespato|LORVANE"]
		taller.en_serie()
		r = await _taller_res()
		comprueba("tres en cola", ((r.get("estado", {}) as Dictionary).get("cola", []) as Array).size() == 3, str(r.get("motivo", "")))
		taller._tabs.current_tab = 1
		taller._dibuja()
		await _foto("taller_03_serie")
		# Tres de 4 s en cola: se pregunta hasta que salen (con la maquina
		# cargada, una espera fija de 14 s se quedaba corta).
		var limite := Time.get_ticks_msec() + 40000
		while Time.get_ticks_msec() < limite:
			await _espera(func(): return false, 3.0)
			taller._pide("c_taller")
			r = await _taller_res()
			if _placas(r) >= 3:
				break
	var placas := _placas(r)
	comprueba("las placas en serie salen", placas >= 3, str(placas))

	print("=== Pieza ===")
	taller._plano_sel = "pz_blindaje"
	taller._tabs.current_tab = 0
	taller._dibuja()
	taller.empieza()
	r = await _taller_res()
	comprueba("prototipo del blindaje", (r.get("estado", {}) as Dictionary).get("proto") is Dictionary, str(r.get("motivo", "")))
	taller.termina(false)
	r = await _taller_res()
	var pieza: Dictionary = r.get("item", {})
	comprueba("sale el blindaje", str(pieza.get("tipo", "")) == "pieza", str(pieza.get("mejoraModulo", "")))
	if not pieza.is_empty():
		taller._pide("c_taller_monta", {"pieza": str(pieza.get("id", ""))})
		r = await _taller_res()
		comprueba("se monta", bool(r.get("ok", false)))
	taller._tabs.current_tab = 2
	taller._dibuja()
	await _foto("taller_04_piezas")
	taller._tabs.current_tab = 3
	taller._pide("c_lotes")
	await _espera(func(): return false, 1.0)
	taller._dibuja()
	await _foto("taller_05_lotes")
	taller.cierra()

	print("=== Gremio y mercado (panel de ciudad) ===")
	var ind = load("res://scripts/IndustriaCiudad.gd").new()
	var capa := CanvasLayer.new()
	capa.layer = 30
	get_root().add_child(capa)
	capa.add_child(ind)
	ind.visible = true
	var inv: Array = (r.get("estado", {}) as Dictionary).get("inv", [])
	ind._al_industria({"type": "s_gremio", "ok": true, "ciudad": {"id": "c1", "nombre": "Jita Prime I · Refinería"},
		"estado": {"inv": inv},
		"tablon": [
			{"id": "G1", "gremio": "Gremio de Forjadores · Refinería", "plano": "comp_placa", "nombre": "Placa de casco", "n": 3,
				"calidadMin": 0.5, "urgente": false, "pagoMin": 653, "pagoBueno": 875, "quedaH": 61},
			{"id": "G2", "gremio": "Gremio de Forjadores · Refinería", "plano": "comp_bobina", "nombre": "Bobina conductora", "n": 6,
				"calidadMin": 0.65, "urgente": true, "pagoMin": 3049, "pagoBueno": 3979, "quedaH": 20},
			{"id": "G3", "gremio": "Gremio de Forjadores · Refinería", "plano": "comp_filtro", "nombre": "Filtro", "n": 4,
				"calidadMin": 0.35, "urgente": false, "pagoMin": 722, "pagoBueno": 1000, "quedaH": 70}]})
	ind._al_industria({"type": "s_mercado", "ok": true, "ciudad": {"id": "c1", "nombre": "Jita Prime I · Refinería"},
		"estado": {"inv": inv}, "mias": [],
		"ofertas": [{"id": "M1", "ciudadId": "c1", "ciudadNombre": "Jita Prime I · Refinería", "vendedor": "Omar", "precio": 4200,
			"item": {"tipo": "pieza", "nombre": "Láser de minería", "calidad": 0.81, "mejoraModulo": -0.575, "unidad": "s por unidad", "aguanteH": 15.2}}],
		"npc": inv.map(func(x): return {"id": x.get("id", ""), "precio": int(float(x.get("valor", 0)) * 0.4)})})
	ind._dibuja()
	await _foto("ciudad_01_gremio")
	ind._tabs.current_tab = 2
	await _foto("ciudad_02_tus_piezas")
	_fin()
