extends SceneTree

# VIAJEROS EN EL JUEGO REAL
#
#     VENTANA=1 FOTOS=<dir> node server/tests/viajeros_cliente_real.js
#
# Main.tscn de verdad, en dos pasadas (FASE):
#   1: posarse en el pueblo, bajar, abrir la terminal en la pestaña
#      Viajeros, aceptar un encargo, volver a los mandos (embarcan y se
#      sientan en sus asientos de pasaje: fase 2), levantarse y hablar con
#      uno con [E], volver a los mandos, despegar con unos meneos (quejas),
#      anunciar con [5], mirar la pagina PASAJE y volar un poco más.
#   2: (el lanzador ya llevó la nave al destino y la posó: se liquidó) el
#      recibo está en los recibos y se abre su parte de vuelo.
# Fotos de cada paso en FOTOS (con ventana).

const MANDOS := preload("res://tests/_a_los_mandos.gd")

var fallos := 0
var _red: Node
var _main: Node
var _nave: Node3D
var _puesto_id := ""
var _eventos: Array = []


func comprueba(n: String, c: bool, d: String = "") -> void:
	if not c:
		fallos += 1
	print("  ", "OK  " if c else "MAL ", " ", n, "   ", d)


func _initialize() -> void:
	_puesto_id = OS.get_environment("PUESTO_ID")
	Engine.max_fps = 60
	create_timer(360.0).timeout.connect(func():
		print("  MAL  el banco no termino en 360 s")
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


func _mantiene(teclas: Array, seg: float) -> void:
	for k in teclas:
		_tecla(k, true)
	await _dura(seg)
	for k in teclas:
		_tecla(k, false)
	await process_frame


func _foto(nombre: String) -> void:
	var dir := OS.get_environment("FOTOS")
	if dir == "" or DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	get_root().get_texture().get_image().save_png(dir.path_join(nombre + ".png"))
	print("  (foto %s)" % nombre)


func _fin() -> void:
	print("")
	print("TODO CORRECTO" if fallos == 0 else "%d FALLOS" % fallos)
	quit(0 if fallos == 0 else 1)


func _planeta() -> Node3D:
	var naves: Dictionary = _main.get("active_ships")
	return naves.get("planet_G0_0_1") if naves else null


func _hangar() -> Node:
	return _main.get("current_hangar_node")


func _piloto() -> CharacterBody3D:
	var h := _hangar()
	return h.fps_pilot if h != null and is_instance_valid(h.fps_pilot) else null


func _en_puesto(pid: String, local: Vector3) -> Vector3:
	var p: Dictionary = _red.find_puesto(pid)
	var pc = _planeta().planet_puestos
	return pc.to_global(pc.origen_de(p) + pc.base_de(p) * local)


func _aterriza() -> bool:
	await _toque(KEY_J)
	await _espera(func(): return bool(_nave.ifcs_estado.get("nivelar", false)), 2.0)
	if str(_nave.ifcs_estado.get("modo", "")) != "precision":
		await _toque(KEY_B)
		await _dura(0.3)
		if str(_nave.ifcs_estado.get("modo", "")) != "precision":
			await _toque(KEY_B)
	await _dura(2.5)
	_tecla(KEY_CTRL, true)
	var ok := await _espera(func(): return bool(_nave.is_landed), 60.0)
	_tecla(KEY_CTRL, false)
	return ok


func _sal_por_la_escotilla() -> bool:
	var ni: Node3D = _hangar()._nave_interior
	_piloto().setup_orientation(ni.global_transform.basis.y, ni.to_global(Vector3(0.4, 0.05, 0.0)), ni.to_global(Vector3(-2.0, 0.05, 0.0)))
	await _espera(func(): return bool(_hangar()._near_salida_interior), 3.0)
	await _dura(0.3)
	await _toque(KEY_E)
	return await _espera(func(): return not bool(_hangar()._dentro_de_nave), 5.0)


func _entra_por_la_escotilla() -> bool:
	var esc: Dictionary = _hangar()._escotilla_datos.get(_nave, {})
	var arriba: Vector3 = esc["arriba"]
	var puerta: Vector3 = esc.get("puerta", esc["pos"])
	_piloto().setup_orientation(arriba, puerta - arriba * 0.1, puerta + (_nave.global_position - puerta))
	await _espera(func(): return _hangar()._interior_cerca != null, 3.0)
	await _toque(KEY_E)
	return await _espera(func(): return bool(_hangar()._dentro_de_nave), 5.0)


func _a_bordo() -> int:
	var n := 0
	for c in _red.viajeros_activos:
		for v in c.get("viajeros", []):
			if str(v.get("estado", "")) == "a_bordo":
				n += 1
	return n


func _subiendo() -> bool:
	for c in _red.viajeros_activos:
		for v in c.get("viajeros", []):
			if str(v.get("estado", "")) == "embarcando":
				return true
	return false


func _arranca() -> void:
	_red = get_root().get_node("NetworkManager")
	_main = (load("res://scenes/Main.tscn") as PackedScene).instantiate()
	get_root().add_child(_main)
	await _dura(0.5)
	if not _red.is_connected_to_host:
		_red.socket.connect_to_url(_red.server_url)
	comprueba("conecta", await _espera(func(): return _red.is_connected_to_host, 20.0))
	_red.viajeros_evento.connect(func(e): _eventos.append(e))
	_red.send_json({"type": "c_auth", "name": "PilotoViajero", "password": "BancoViajeros123"})
	var lista := await _espera(func():
		var n = _main.get("local_ship_node")
		return n != null and n.prediccion.activa and _planeta() != null, 25.0)
	_nave = _main.get("local_ship_node")
	comprueba("la nave aparece", lista)
	if not lista:
		_fin()
		return
	if OS.get_environment("FASE") == "2":
		await _fase_parte()
	else:
		await _fase_viaje()
	_fin()


func _fase_viaje() -> void:
	comprueba("se sienta a los mandos", await MANDOS.sienta(self, _main))
	comprueba("aterriza en el pueblo", await _aterriza(), _nave.landed_puesto_id)

	print("--- La terminal: pestaña Viajeros ---")
	await _toque(KEY_H)
	await _espera(func(): return _hangar() != null and bool(_hangar()._dentro_de_nave), 10.0)
	comprueba("sale al pueblo", await _sal_por_la_escotilla())
	var m: Dictionary = _red.modelo_de_puesto(_red.find_puesto(_puesto_id))
	var tp: Array = m["terminal"]["pos"]
	var mira_t: Array = m["terminal"]["mira"]
	_piloto().setup_orientation(_piloto().up_direction, _en_puesto(_puesto_id, Vector3(float(tp[0]), 0.05, float(tp[2]))),
		_en_puesto(_puesto_id, Vector3(float(mira_t[0]), 1.2, float(mira_t[2]))))
	await _espera(func(): return not _hangar()._carga._terminal.is_empty(), 5.0)
	await _toque(KEY_E)
	var panel = _main.contratos_panel
	comprueba("se abre la terminal", await _espera(func(): return panel.abierto, 6.0))
	var pv: Node = panel._pestana_viajeros
	for k in range(panel._tabs.get_tab_count()):
		if panel._tabs.get_tab_control(k).name == "Viajeros":
			panel._tabs.current_tab = k
	# El tablon se repone cada 30 s desde que arranca el servidor.
	var hay := false
	for intento in range(10):
		hay = await _espera(func(): return pv._tablon.get("ofertas", []).size() > 0, 5.0)
		if hay:
			break
		pv.abre(_puesto_id)
	comprueba("la pestaña Viajeros tiene encargos", hay, "%d encargos" % pv._tablon.get("ofertas", []).size())
	await _dura(0.8)
	await _foto("viajeros_1_tablon")
	if not hay:
		return
	var ofertas: Array = pv._tablon["ofertas"].duplicate()
	ofertas.sort_custom(func(a, b): return a.get("viajeros", []).size() > b.get("viajeros", []).size())
	_red.send_viajeros_acepta(str(ofertas[0].get("id", "")))
	comprueba("acepta", await _espera(func(): return not _red.viajeros_activos.is_empty(), 5.0))
	await _dura(0.6)
	await _foto("viajeros_2_aceptado")
	panel.cierra()

	print("--- Embarque y vuelo ---")
	comprueba("vuelve a entrar", await _entra_por_la_escotilla())
	# [H] dentro de la nave: de vuelta a la cabina (como en contrato_juego_real.gd).
	await _toque(KEY_H)
	comprueba("y a los mandos", await _espera(func(): return _hangar() == null, 8.0))
	# (fase 3: suben andando desde la fila, unos 25 s)
	comprueba("embarcan los viajeros", await _espera(func(): return _a_bordo() > 0 and not _subiendo(), 50.0), "%d a bordo" % _a_bordo())
	await _dura(1.0)
	await _foto("viajeros_3_a_bordo")
	await _cuerpos_sentados()
	await _habla_a_pie()
	_tecla(KEY_SPACE, true)
	comprueba("despega con los viajeros", await _espera(func(): return not _nave.is_landed and float(_nave.altitude) > 25.0, 15.0),
		"alt %d" % int(_nave.altitude))
	await _dura(2.0)
	_tecla(KEY_SPACE, false)
	await _mantiene([KEY_W, KEY_SHIFT], 4.0)
	await _mantiene([KEY_A, KEY_W], 1.5)
	await _mantiene([KEY_D, KEY_W], 1.5)
	await _mantiene([KEY_X], 2.0)
	await _toque(KEY_5)
	await _dura(0.8)
	await _foto("viajeros_4_anuncio")
	await _mantiene([KEY_W, KEY_SHIFT], 3.0)
	await _mantiene([KEY_X], 2.5)
	await _pantalla_contratos()
	await _pagina_pasaje()
	await _dura(3.5)
	await _foto("viajeros_5_en_vuelo")
	var tipos := {}
	for e in _eventos:
		tipos[str(e.get("tipo", ""))] = int(tipos.get(str(e.get("tipo", "")), 0)) + 1
	print("  eventos: %s" % str(tipos))
	var confort := []
	for c in _red.viajeros_activos:
		for v in c.get("viajeros", []):
			confort.append("%s %s %d" % [str(v.get("tipo", "")), str(v.get("nombre", "")), int(v.get("confort", 0))])
	print("  confort: %s" % ", ".join(confort))
	# Que el servidor guarde lo volado (cada 10 s) antes de que el lanzador lo apague.
	await _dura(11.0)


# La pantalla CONTRATOS de la cabina: la linea de los viajeros con su destino,
# hacia donde queda y el boton RUMBO; pulsarlo marca la ruta (el HUD la señala).
func _pantalla_contratos() -> void:
	print("--- Pantalla CONTRATOS: rumbo al destino de los viajeros ---")
	var destino := ""
	for c in _red.viajeros_activos:
		destino = str(c.get("destino", ""))
	var id := "p:" + destino
	var vp := SubViewport.new()
	vp.size = Vector2i(1024, 640)
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	get_root().add_child(vp)
	var mfd: Control = load("res://scripts/MFDLienzo.gd").new()
	mfd.size = Vector2(1024, 640)
	mfd.modo = "contratos"
	vp.add_child(mfd)
	var pinta := func():
		for i in 3:
			mfd.datos = _nave._datos_avionica()
			mfd.pagina = mfd.paginas().find("CONTRATOS")
			mfd.queue_redraw()
			await _dura(0.3)
	await pinta.call()
	var linea := {}
	for l in mfd.datos.get("contratos", []):
		if str(l.get("ruta", "")) == id:
			linea = l
	comprueba("la linea de los viajeros lleva su destino", not linea.is_empty() and str(linea.get("texto", "")).contains("a bordo →"),
		str(linea.get("texto", "")))
	comprueba("con distancia y hacia donde queda", linea.has("dist") and linea.has("rumbo_rel"),
		"%.1f km, %d°" % [float(linea.get("dist", 0)) / 1000.0, int(linea.get("rumbo_rel", 0))])
	var hay_boton: bool = mfd.botones.any(func(b): return str(b.get("id", "")) == "ruta:" + id)
	comprueba("y el boton RUMBO", hay_boton)
	_nave._avionica_pulsado("ruta:" + id)
	await _dura(0.5)
	comprueba("pulsarlo marca la ruta al destino", str(_main.ruta_id) == id and (_main.ruta_pos as Vector3).is_finite(),
		"%s · %s" % [str(_main.ruta_id), str(_main.ruta_nombre)])
	var p: Dictionary = _red.find_puesto(destino)
	var pc = _planeta().planet_puestos
	var real: Vector3 = pc.to_global(pc.origen_de(p))
	comprueba("la ruta está en el pueblo de destino", (_main.ruta_pos as Vector3).distance_to(real) < 200.0,
		"%d m" % int((_main.ruta_pos as Vector3).distance_to(real)))
	await pinta.call()
	var dir := OS.get_environment("FOTOS")
	if dir != "" and DisplayServer.get_name() != "headless":
		vp.get_texture().get_image().save_png(dir.path_join("viajeros_7_pantalla_contratos.png"))
		print("  (foto viajeros_7_pantalla_contratos)")
	vp.queue_free()
	await _dura(0.5)
	await _foto("viajeros_8_rumbo_hud")


func _cabina() -> Node:
	return get_root().get_tree().get_first_node_in_group("viajeros_cabina")


# Fase 2: un cuerpo por viajero a bordo, cada uno en su plaza.
func _cuerpos_sentados() -> void:
	print("--- Sentados en sus asientos ---")
	var vc := _cabina()
	comprueba("hay quien los siente (ViajerosCabina)", vc != null)
	if vc == null:
		return
	comprueba("un cuerpo por viajero a bordo", await _espera(func(): return vc.cuerpos().size() == _a_bordo(), 5.0),
		"%d cuerpos, %d a bordo" % [vc.cuerpos().size(), _a_bordo()])
	var plazas := {}
	for p in _red.viajeros_asientos:
		plazas[str(p.get("id", ""))] = Vector3(float(p["x"]), float(p["y"]), float(p["z"]))
	var bien := 0
	var clases := {}
	for c in _red.viajeros_activos:
		for v in c.get("viajeros", []):
			if str(v.get("estado", "")) != "a_bordo":
				continue
			clases[str(v.get("clase", ""))] = true
			for cu in vc.cuerpos():
				if cu.aspecto == str(v.get("aspecto", "")) and (cu.position as Vector3).distance_to(plazas.get(str(v.get("plaza", "")), Vector3.INF)) < 0.01:
					bien += 1
	comprueba("cada uno en su plaza", bien == _a_bordo(), "%d de %d" % [bien, _a_bordo()])
	# Pieza a pieza: con dos van juntos en el banco; con mas, pasan a las butacas.
	comprueba("los del encargo juntos y, si no caben, en la siguiente pieza", clases.size() == (1 if _a_bordo() <= 2 else 2), str(clases.keys()))
	comprueba("y van dentro del casco (marco del interior)", vc.marco_padre() == _nave.get("visual_pivot"))


# Levantarse en tierra con los viajeros dentro, mirar a uno y hablarle con [E].
func _habla_a_pie() -> void:
	print("--- Hablar con un viajero, a pie ---")
	var vc := _cabina()
	await _toque(KEY_H)
	comprueba("se levanta", await _espera(func(): return _hangar() != null and bool(_hangar()._dentro_de_nave), 10.0))
	await _dura(1.0)
	comprueba("dentro, los viajeros van en la copia que se ve", vc.marco_padre() != null and vc.marco_padre() != _nave.get("visual_pivot"))
	var cu: Node3D = vc.cuerpos()[0]
	var ni: Node3D = _hangar()._nave_interior
	var frente: Vector3 = cu.transform.basis * Vector3(0, 0, -1)
	var pie: Vector3 = cu.position + frente * 1.15
	pie.y = 0.1
	_piloto().setup_orientation(ni.global_transform.basis.y, ni.to_global(pie), ni.to_global(cu.position + Vector3(0, 0.35, 0)))
	# Bajar la mirada al pecho (setup_orientation solo gira en horizontal).
	_piloto().pitch = -atan2(1.62 - (cu.position.y + 0.3), 1.15)
	_piloto()._update_rotations()
	var apunta := await _espera(func(): return str(_hangar()._apuntado.get("tipo", "")) == "viajero", 4.0)
	comprueba("al mirarlo, el aviso es «Hablar con…»", apunta and str(_hangar().prompt_label.text).begins_with("[E] Hablar con"),
		str(_hangar().prompt_label.text))
	var dicho := []
	var con := func(e): if str(e.get("tipo", "")) == "charla": dicho.append(e)
	_red.viajeros_evento.connect(con)
	await _toque(KEY_E)
	comprueba("[E] y contesta", await _espera(func(): return not dicho.is_empty(), 3.0),
		("%s: «%s» (%s)" % [dicho[0].get("nombre", ""), dicho[0].get("texto", ""), dicho[0].get("info", "")]) if not dicho.is_empty() else "")
	_red.viajeros_evento.disconnect(con)
	await _dura(0.8)
	await _foto("viajeros_9_a_pie")
	# Un plano mas abierto del pasaje desde el pasillo.
	var mira: Vector3 = cu.position + Vector3(0, 0.5, 0)
	_piloto().setup_orientation(ni.global_transform.basis.y, ni.to_global(cu.position + frente * 2.6 + Vector3(2.0, 0, 0) * 0 + Vector3(0, 0.1 - cu.position.y, 0)),
		ni.to_global(mira))
	await _dura(1.0)
	await _foto("viajeros_10_pasaje")
	await _toque(KEY_H)
	comprueba("y vuelve a los mandos", await _espera(func(): return _hangar() == null, 8.0))
	await _dura(1.0)
	comprueba("y los viajeros vuelven al casco, sin rehacerse", vc.marco_padre() == _nave.get("visual_pivot") and is_instance_valid(cu))


# La pagina PASAJE de la pantalla de carga: la camara del pasaje.
func _pagina_pasaje() -> void:
	print("--- Pagina PASAJE ---")
	var vc := _cabina()
	var vp := SubViewport.new()
	vp.size = Vector2i(1024, 640)
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	get_root().add_child(vp)
	var mfd: Control = load("res://scripts/MFDLienzo.gd").new()
	mfd.size = Vector2(1024, 640)
	mfd.modo = "carga"
	vp.add_child(mfd)
	for i in 8:
		mfd.datos = _nave._datos_avionica()
		mfd.pagina = mfd.paginas().find("PASAJE")
		mfd.queue_redraw()
		await _dura(0.2)
	comprueba("la pagina PASAJE enciende la camara", bool(vc.activa))
	comprueba("con una etiqueta por viajero", vc.etiquetas_camara().size() == _a_bordo(), "%d" % vc.etiquetas_camara().size())
	var dir := OS.get_environment("FOTOS")
	if dir != "" and DisplayServer.get_name() != "headless":
		vp.get_texture().get_image().save_png(dir.path_join("viajeros_11_pagina_pasaje.png"))
		print("  (foto viajeros_11_pagina_pasaje)")
	vp.queue_free()
	await _dura(2.0)
	comprueba("y la apaga al dejar de mirarla", not bool(vc.activa),
		"pedida hace %d ms, %d cuerpos" % [Time.get_ticks_msec() - int(vc._pedida_ms), vc.cuerpos().size()])


func _fase_parte() -> void:
	print("--- El parte de vuelo ---")
	var hay := await _espera(func(): return not _red.viajeros_recibos.is_empty(), 10.0)
	comprueba("el recibo está en los recibos", hay)
	if not hay:
		return
	var rec: Dictionary = _red.viajeros_recibos[0]
	var pv := get_root().get_tree().get_first_node_in_group("parte_vuelo")
	comprueba("existe el parte de vuelo", pv != null)
	pv.abre(rec)
	await _dura(1.0)
	comprueba("se abre con puntos y marcas", bool(pv.abierto) and rec.get("parte", {}).get("puntos", []).size() > 0,
		"%d puntos, %d marcas" % [rec.get("parte", {}).get("puntos", []).size(), rec.get("parte", {}).get("marcas", []).size()])
	await _foto("viajeros_6_parte")
	pv.cierra()
