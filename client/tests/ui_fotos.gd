extends SceneTree

# FOTOS DE LA UI EN EL JUEGO REAL (con ventana)
#
#     SCRIPT=ui_fotos VENTANA=1 FOTOS=<dir> node server/tests/carga_cliente_real.js
#
# Lo que se ve en pantalla en cada momento: volando fuera, en la cabina
# volando y posada, al levantarse del asiento, en el tablero a pie y en la
# bodega. Y lista los controles visibles del HUD, con su texto.

var fallos := 0
var _red: Node
var _main: Node
var _nave: Node3D
const MANDOS := preload("res://tests/_a_los_mandos.gd")
var _puesto_id := ""


func comprueba(n: String, c: bool, d: String = "") -> void:
	if not c:
		fallos += 1
	print("  ", "OK  " if c else "MAL ", " ", n, "   ", d)


func _initialize() -> void:
	_puesto_id = OS.get_environment("PUESTO_ID")
	get_root().size = Vector2i(1600, 900)
	Engine.max_fps = 0
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	create_timer(300.0).timeout.connect(func():
		print("  MAL  el banco no termino en 300 s")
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


func _foto(nombre: String) -> void:
	_lista_hud(nombre)
	var dir := OS.get_environment("FOTOS")
	if dir == "" or DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	get_root().get_texture().get_image().save_png(dir.path_join(nombre + ".png"))


# Los controles visibles con texto, para saber que ensucia la pantalla.
func _lista_hud(momento: String) -> void:
	var visibles: Array = []
	for c in get_root().find_children("*", "Control", true, false):
		var ctl := c as Control
		if not ctl.is_visible_in_tree():
			continue
		var t := ""
		if ctl is Label:
			t = (ctl as Label).text
		elif ctl is Button:
			t = (ctl as Button).text
		elif ctl is RichTextLabel:
			t = (ctl as RichTextLabel).get_parsed_text()
		else:
			continue
		t = t.strip_edges().replace("\n", " | ")
		if t == "":
			continue
		visibles.append("%s: %s" % [ctl.name, t.substr(0, 70)])
	print("  UI [%s] %d textos visibles" % [momento, visibles.size()])
	for v in visibles:
		print("     ", v)


func _fin() -> void:
	print("")
	print("TODO CORRECTO" if fallos == 0 else "%d FALLOS" % fallos)
	quit(0 if fallos == 0 else 1)


func _planeta() -> Node3D:
	var naves: Dictionary = _main.get("active_ships")
	return naves.get((OS.get_environment("PLANETA_ID") if OS.has_environment("PLANETA_ID") else "planet_G0_0_1")) if naves else null


func _hangar() -> Node:
	return _main.get("current_hangar_node")


func _piloto() -> CharacterBody3D:
	var h := _hangar()
	return h.fps_pilot if h != null and is_instance_valid(h.fps_pilot) else null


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
		return n != null and n.prediccion.activa and _planeta() != null, 25.0)
	_nave = _main.get("local_ship_node")
	comprueba("la nave aparece sobre el puesto", lista)
	if not lista:
		_fin()
		return
	# Se arranca de pie dentro de la nave: sin sentarse, J/B/Ctrl los recibe
	# el piloto a pie y la nave no se posa (tests/_a_los_mandos.gd).
	comprueba("se sienta a los mandos", await MANDOS.sienta(self, _main))
	# Al sentarse queda en la vista de cabina; el banco empieza fuera.
	(_main.get("camera") as Camera3D).pon_vista_cabina(false)
	await _dura(2.0)
	await _foto("01_vuelo_fuera")
	await _toque(KEY_C)
	await _dura(1.5)
	await _foto("02_cabina_vuelo")
	await _dura(6.0)
	await _foto("02b_cabina_vuelo_mas_tarde")

	await _toque(KEY_J)
	await _espera(func(): return bool(_nave.ifcs_estado.get("nivelar", false)), 2.0)
	await _toque(KEY_B)
	await _dura(0.3)
	await _toque(KEY_B)
	await _dura(2.0)
	_tecla(KEY_CTRL, true)
	await _espera(func(): return bool(_nave.is_landed), 45.0)
	_tecla(KEY_CTRL, false)
	comprueba("posada en el puesto", _nave.is_landed)
	await _dura(1.5)
	await _foto("03_cabina_posada")
	await _mide("en cabina, posada, con las 6 pantallas")

	# El cursor libre en cabina, sobre la pantalla del piloto.
	var av = _nave._avionica
	comprueba("la avionica esta montada sobre las pantallas del modelo", av != null and av._cristales.size() == 6,
		"%d cristales" % (av._cristales.size() if av else 0))
	if av:
		var p_ifcs: Vector3 = av.punto_de("piloto", Vector2(700, 40))
		var cam := get_root().get_camera_3d()
		print("  MEDIDA   ojo en coords del .glb: ", _nave.nomad_root.to_local(cam.global_position), "  fov ", cam.fov,
			"  centro pantalla piloto en ", cam.unproject_position(av.punto_de("piloto", Vector2(512, 288))),
			"  mira ", _nave.nomad_root.global_transform.basis.inverse() * (-cam.global_transform.basis.z))
		av.senala(cam.unproject_position(p_ifcs))
		print("  MEDIDA   señalado en la pestaña IFCS: '%s'" % av.senalado())
		comprueba("la pestaña IFCS se puede señalar", av.senalado() == "tab:1")
		av.pulsa()
		await _dura(0.3)
		await _foto("03b_pagina_ifcs")
		av.senala(Vector2(-100, -100))

	await _toque(KEY_H)
	await _espera(func(): return _hangar() != null and bool(_hangar()._dentro_de_nave), 10.0)
	await _dura(0.3)
	await _foto("04a_levantandose")
	await _dura(1.5)
	await _foto("04_al_levantarse")
	var ni: Node3D = _hangar()._nave_interior
	var piloto := _piloto()
	var arriba: Vector3 = ni.global_transform.basis.y
	var donde: Vector3 = ni.to_local(piloto.global_position)
	print("  MEDIDA   al levantarse el piloto esta en ", donde)
	comprueba("al levantarse queda junto al asiento, no en la rampa", donde.x > 28.0, str(donde))

	# La consola: apuntar a AVIONICA y ver el cartel.
	var h = _hangar()
	var consola: Node3D = null
	for pl in h._placas:
		if pl.name == "ConsolaInterruptores":
			consola = pl
	if consola:
		var cr: Camera3D = h._camara_real
		print("  MEDIDA   antes de mirar: cam ", cr.global_position, " fwd ", -cr.global_transform.basis.z)
		await _mira_a(consola.find_child("Boton_luces_cabina", true, false).global_position)
		await _dura(0.3)
		print("  MEDIDA   despues: cam ", cr.global_position, " fwd ", -cr.global_transform.basis.z, " al boton ",
			(consola.find_child("Boton_luces_cabina", true, false).global_position - cr.global_position).normalized())
		var bb = consola.find_child("Boton_luces_cabina", true, false)
		print("  MEDIDA   dist al boton ", cr.global_position.distance_to(bb.global_position), " rayo: ",
			load("res://scripts/CabinaFreelancer.gd").boton_en_rayo(h._placas, cr.global_position, -cr.global_transform.basis.z, 5.0),
			" visible ", consola.is_visible_in_tree(), " hijos ", consola.find_children("Boton_*", "Node3D", false, false).size())
		print("  MEDIDA   apuntado: ", h._apuntado, "  cartel: ", h.prompt_label.text)
		comprueba("se apunta al interruptor de luces de la cabina", str(h._apuntado.get("id", "")) == "luces_cabina")
		await _foto("05_consola")
		if h._apuntado.is_empty():
			_fin()
			return
		await _toque(KEY_E)
		await _dura(0.4)
		comprueba("[E] apaga las luces de la cabina", not bool(_nave.cabina["luces_cabina"]))
		await _foto("05b_luces_apagadas")
		await _toque(KEY_E)
		await _dura(0.3)
	# Las pantallas, de pie.
	await _mira_a(ni.to_global(Vector3(31.8, 2.2, -0.95)) if false else h._espejo * ni.to_global(Vector3(32.3, 2.19, -0.95)))
	await _dura(0.4)
	await _foto("06_pantallas_de_pie")
	await _mide("de pie en la cabina, mirando el tablero")
	# La puerta de la cabina, con su boton.
	piloto.setup_orientation(arriba, ni.to_global(Vector3(27.6, 1.1, 0.0)), ni.to_global(Vector3(20.0, 1.1, 0.0)))
	await _dura(0.5)
	for pl in h._placas:
		var b = pl.find_child("Boton_puerta_cabina", true, false)
		if b and (b.global_position - (h._espejo * piloto.global_position)).length() < 2.5:
			await _mira_a(b.global_position)
	await _dura(0.3)
	print("  MEDIDA   apuntado en la puerta: ", h._apuntado)
	await _foto("07_panel_puerta")
	var antes: bool = bool(_nave.cabina["puerta_cabina"])
	await _toque(KEY_E)
	await _dura(1.2)
	comprueba("el boton abre la puerta de la cabina", bool(_nave.cabina["puerta_cabina"]) != antes)
	await _foto("07b_puerta_abierta")
	piloto.setup_orientation(arriba, ni.to_global(Vector3(3.0, 0.1, 0.0)), ni.to_global(Vector3(10.0, 0.1, 0.0)))
	await _dura(1.5)
	await _foto("08_bodega")
	# El panel de la rampa (CabinaFreelancer.PAREDES: x 3,3, z 3,835).
	piloto.setup_orientation(arriba, ni.to_global(Vector3(3.3, 0.12, 2.6)), ni.to_global(Vector3(3.3, 0.12, 3.9)))
	await _dura(0.8)
	for pl in h._placas:
		var b2 = pl.find_child("Boton_rampa", true, false)
		if b2 and pl.name != "ConsolaInterruptores":
			await _mira_a(b2.global_position)
	await _dura(0.3)
	print("  MEDIDA   apuntado en la rampa: ", h._apuntado, "  cartel: ", h.prompt_label.text)
	await _foto("09_panel_rampa")
	await _toque(KEY_E)
	await _espera(func(): return bool(_nave.rampa_cerrada), 3.0)
	await _dura(1.0)
	comprueba("el boton cierra la rampa (y el servidor lo confirma)", bool(_nave.rampa_cerrada))
	var AN = load("res://scripts/AnimacionesNave.gd")
	var ap_r: AnimationPlayer = h._anims_vista.get("Rampa_Abrir")
	# Mirando la rampa desde dentro, para verla subir y bajar.
	var ap_esc: Vector3 = ni.to_global(Vector3(4.0, 0.12, 0.0))
	piloto.setup_orientation(arriba, ap_esc, ni.to_global(Vector3(0.0, 0.12, 0.0)))
	await _dura(2.5)
	comprueba("dentro se ve la rampa cerrada", ap_r != null and not AN.abierto(ap_r, "Rampa_Abrir"),
		"pos %.2f" % (ap_r.current_animation_position if ap_r else -1.0))
	await _foto("10_rampa_cerrada")
	h._on_pilot_interact()  # (sin apuntar ya no pulsa nada: se reabre con el boton)
	for pl in h._placas:
		var b3 = pl.find_child("Boton_rampa", true, false)
		if b3 and pl.name != "ConsolaInterruptores":
			piloto.setup_orientation(arriba, ni.to_global(Vector3(3.3, 0.12, 2.6)), ni.to_global(Vector3(3.3, 0.12, 3.9)))
			await _dura(0.3)
			await _mira_a(b3.global_position)
	await _dura(0.3)
	await _toque(KEY_E)
	await _espera(func(): return not bool(_nave.rampa_cerrada), 3.0)
	piloto.setup_orientation(arriba, ap_esc, ni.to_global(Vector3(0.0, 0.12, 0.0)))
	await _dura(0.6)
	await _foto("11_rampa_bajando")
	await _dura(2.5)
	comprueba("y la vuelve a abrir", not bool(_nave.rampa_cerrada))
	comprueba("y dentro se ve bajar", ap_r != null and AN.abierto(ap_r, "Rampa_Abrir"))
	await _foto("12_rampa_abierta")
	_fin()


# Gira al piloto para que el centro de la vista (la camara espejo) caiga en
# `objetivo`, un punto de la copia que se ve.
func _mira_a(objetivo: Vector3) -> void:
	var h = _hangar()
	var p := _piloto()
	var obj_f: Vector3 = h._espejo.affine_inverse() * objetivo
	var ojo: Vector3 = p.camera.global_position
	var arriba: Vector3 = p.up_direction
	var dir := (obj_f - ojo).normalized()
	var horiz := dir - arriba * dir.dot(arriba)
	var fis := p.is_physics_processing()
	p.setup_orientation(arriba, p.global_position, p.global_position + horiz.normalized() * 3.0)
	p.pitch = asin(clampf(dir.dot(arriba), -1.0, 1.0))
	p.pitch_pivot.transform.basis = Basis(Vector3.RIGHT, p.pitch)
	p.set_physics_process(fis)
	await process_frame
	await process_frame


func _mide(que: String) -> void:
	var tiempos: Array = []
	var t_ant := Time.get_ticks_usec()
	for i in 150:
		await process_frame
		var t := Time.get_ticks_usec()
		tiempos.append((t - t_ant) / 1000.0)
		t_ant = t
	tiempos.sort()
	var media := 0.0
	for x in tiempos:
		media += x
	media /= tiempos.size()
	print("  MEDIDA %-42s %5.1f fps  (peor 5%% %.1f ms)" % [que, 1000.0 / media, tiempos[int(tiempos.size() * 0.95)]])
