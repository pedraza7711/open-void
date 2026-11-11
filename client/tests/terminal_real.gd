extends SceneTree

# LAS TERMINALES DE VIAJEROS EN EL JUEGO REAL
#
#     VENTANA=1 FOTOS=<dir> node server/tests/terminal_cliente_real.js
#
# Main.tscn de verdad. Busca las terminales del planeta del inicio entre los puestos que manda el
# servidor (tipo 'terminal'), se pone encima de cada una (c_prueba_tp, solo bancos) y saca fotos
# desde el aire y a ras de suelo. En la primera de tierra: se posa en la plataforma (la nave sabe en
# que terminal esta), baja, va a la terminal de encargos del vestibulo y abre la pestaña Viajeros
# (tablon grande), y mira que las pantallas de salidas digan los destinos del tablon. Mide los fps
# cerca y lejos.

const MANDOS := preload("res://tests/_a_los_mandos.gd")

var fallos := 0
var _red: Node
var _main: Node
var _nave: Node3D
var _cam: Camera3D = null


func comprueba(n: String, c: bool, d: String = "") -> void:
	if not c:
		fallos += 1
	print("  ", "OK  " if c else "MAL ", " ", n, "   ", d)


func _initialize() -> void:
	Engine.max_fps = 60
	create_timer(420.0).timeout.connect(func():
		print("  MAL  el banco no termino en 420 s")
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


func _pueblo(pid: String) -> Node:
	var pc = _planeta().planet_puestos
	var h: Node = pc.get_node_or_null("Puesto_" + pid)
	return h.get_node_or_null("Pueblo") if h else null


func _arranca() -> void:
	_red = get_root().get_node("NetworkManager")
	_main = (load("res://scenes/Main.tscn") as PackedScene).instantiate()
	get_root().add_child(_main)
	await _dura(0.5)
	if not _red.is_connected_to_host:
		_red.socket.connect_to_url(_red.server_url)
	comprueba("conecta", await _espera(func(): return _red.is_connected_to_host, 20.0))
	_red.send_json({"type": "c_auth", "name": "PilotoTerminal", "password": "BancoTerminal123"})
	var lista := await _espera(func():
		var n = _main.get("local_ship_node")
		return n != null and n.prediccion.activa and _planeta() != null, 25.0)
	_nave = _main.get("local_ship_node")
	comprueba("la nave aparece", lista)
	if not lista:
		_fin()
		return
	var terminales: Array = []
	for p in _red.get_puestos_for_planet("planet_G0_0_1"):
		if str(p.get("tipo", "")) == "terminal":
			terminales.append(p)
	comprueba("el planeta tiene terminales de viajeros", terminales.size() >= 2,
		", ".join(terminales.map(func(t): return "%s [%s]" % [t.get("nombre", ""), (t.get("plano", {}) as Dictionary).get("variante", "")])))
	comprueba("con su plano (estilo terminal)", terminales.all(func(t): return str((t.get("plano", {}) as Dictionary).get("estilo", "")) == "terminal"))
	_cam = Camera3D.new()
	_cam.fov = 60.0
	_cam.far = 4000.0
	get_root().add_child(_cam)
	var k := 0
	for t in terminales:
		await _visita(t, k)
		k += 1
	_cam.queue_free()
	await _posa_y_tablon(terminales.filter(func(t): return str((t.get("plano", {}) as Dictionary).get("variante", "")) != "mar")[0])
	_fin()


func _sobre(pid: String, alto: float) -> Vector3:
	return _en_puesto(pid, Vector3(0.0, alto, 0.0))


# Encima de la terminal, espera a que se monte, y fotos desde el aire y a ras de suelo.
func _visita(t: Dictionary, k: int) -> void:
	var pid := str(t["id"])
	var var_ := str((t.get("plano", {}) as Dictionary).get("variante", ""))
	print("--- %s [%s] ---" % [t.get("nombre", ""), var_])
	var sobre := _sobre(pid, 90.0)
	_red.send_json({"type": "c_prueba_tp", "x": sobre.x, "y": sobre.y, "z": sobre.z})
	comprueba("llega encima", await _espera(func(): return _nave.global_position.distance_to(sobre) < 25.0, 8.0))
	comprueba("se monta la terminal", await _espera(func(): return _pueblo(pid) != null, 15.0))
	await _dura(3.0)
	var pb = _pueblo(pid)
	if pb == null:
		return
	comprueba("con sus pantallas de salidas", pb.get("_pantallas") != null and (pb._pantallas as Array).size() >= 4, "%d" % (pb._pantallas as Array).size())
	_cam.make_current()
	var arriba: Vector3 = (_sobre(pid, 1.0) - _sobre(pid, 0.0)).normalized()
	var tomas := [["aire", Vector3(-62.0, 48.0, 66.0), Vector3.ZERO], ["aire2", Vector3(55.0, 30.0, -60.0), Vector3(0, 2, 0)],
		["suelo", Vector3(18.0, 2.2, 24.0), Vector3(-12.0, 4.0, -38.0)]]
	for tm in tomas:
		var ojo: Vector3 = _en_puesto(pid, tm[1])
		_cam.global_position = ojo
		_cam.look_at(_en_puesto(pid, tm[2]), arriba)
		await _dura(2.5 if tm[0] == "suelo" else 1.5)
		await _foto("terminal_%d_%s_%s" % [k, var_, tm[0]])
	# fps cerca (desde el aire, con todo dentro)
	_cam.global_position = _en_puesto(pid, Vector3(-62.0, 48.0, 66.0))
	_cam.look_at(_en_puesto(pid, Vector3.ZERO), arriba)
	var f := await _fps(4.0)
	print("  fps sobre la terminal: %.1f" % f)
	comprueba("fps sobre la terminal (>= 45)", f >= 45.0, "%.1f" % f)
	var cam_main = _main.get("camera")
	if cam_main:
		cam_main.make_current()


func _fps(seg: float) -> float:
	var t0 := Time.get_ticks_msec()
	var n := 0
	while Time.get_ticks_msec() - t0 < seg * 1000.0:
		await process_frame
		n += 1
	return float(n) / seg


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


func _posa_y_tablon(t: Dictionary) -> void:
	var pid := str(t["id"])
	print("--- Posarse en %s y el tablon ---" % t.get("nombre", ""))
	var sobre := _sobre(pid, 40.0)
	_red.send_json({"type": "c_prueba_tp", "x": sobre.x, "y": sobre.y, "z": sobre.z})
	await _espera(func(): return _nave.global_position.distance_to(sobre) < 15.0, 8.0)
	comprueba("se sienta a los mandos", await MANDOS.sienta(self, _main))
	comprueba("se posa en la plataforma de la terminal", await _aterriza() and _nave.landed_puesto_id == pid, _nave.landed_puesto_id)
	var alto: float = _planeta().to_local(_nave.global_position).length() - float(t.get("deckRadius", 0.0))
	print("  (altura sobre la plaza: %.2f m)" % alto)
	await _foto("terminal_posada")
	# las pantallas con el tablon
	var pb = _pueblo(pid)
	var con_texto := await _espera(func():
		return pb != null and (pb._ofertas as Array).size() > 0, 30.0)
	comprueba("las pantallas reciben el tablon de la terminal", con_texto, "%d encargos" % ((pb._ofertas as Array).size() if pb else 0))
	if con_texto:
		var txt: String = (pb._pantallas[0] as Label3D).text
		var dest := str((pb._ofertas[0] as Dictionary).get("destinoNombre", "")).to_upper().substr(0, 10)
		comprueba("y dicen sus destinos", txt.contains("SALIDAS") and txt.contains(dest), txt.replace("\n", " | "))
	comprueba("el tablon grande (6 encargos)", con_texto and (pb._ofertas as Array).size() >= 5, "%d" % ((pb._ofertas as Array).size() if pb else 0))
	# una pantalla de cerca: la del vestibulo
	var m: Dictionary = _red.modelo_de_puesto(_red.find_puesto(pid))
	var tp: Array = m["terminal"]["pos"]
	var mira: Array = m["terminal"]["mira"]
	await _toque(KEY_H)
	await _espera(func(): return _hangar() != null and bool(_hangar()._dentro_de_nave), 10.0)
	var ni: Node3D = _hangar()._nave_interior
	_piloto().setup_orientation(ni.global_transform.basis.y, ni.to_global(Vector3(0.4, 0.05, 0.0)), ni.to_global(Vector3(-2.0, 0.05, 0.0)))
	await _espera(func(): return bool(_hangar()._near_salida_interior), 3.0)
	await _dura(0.3)
	await _toque(KEY_E)
	comprueba("baja de la nave", await _espera(func(): return not bool(_hangar()._dentro_de_nave), 5.0))
	_piloto().setup_orientation(_piloto().up_direction, _en_puesto(pid, Vector3(float(tp[0]), 0.05, float(tp[2]))),
		_en_puesto(pid, Vector3(float(mira[0]), 1.6, float(mira[2]))))
	await _dura(1.5)
	await _foto("terminal_vestibulo")
	await _espera(func(): return not _hangar()._carga._terminal.is_empty(), 5.0)
	await _toque(KEY_E)
	var panel = _main.contratos_panel
	comprueba("se abre la terminal de encargos", await _espera(func(): return panel.abierto, 6.0))
	for i in range(panel._tabs.get_tab_count()):
		if panel._tabs.get_tab_control(i).name == "Viajeros":
			panel._tabs.current_tab = i
	var pv: Node = panel._pestana_viajeros
	comprueba("con el tablon grande de viajeros", await _espera(func(): return pv._tablon.get("ofertas", []).size() >= 5, 8.0),
		"%d encargos" % pv._tablon.get("ofertas", []).size())
	await _dura(0.8)
	await _foto("terminal_tablon")
	panel.cierra()
