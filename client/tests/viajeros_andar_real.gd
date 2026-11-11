extends SceneTree

# EMBARQUE ANDANDO, EN EL JUEGO REAL (fase 3 de pasajeros)
#
#     VENTANA=1 FOTOS=<dir> node server/tests/viajeros_andar_real.js
#
# Main.tscn de verdad. Se posa en un pueblo; el banco embarca un encargo de cuatro ANDANDO
# (c_viajeros_prueba): se comprueba que salen en fila de detras de la rampa, suben, andan la bodega
# y se sientan cada uno en su plaza, con fotos desde fuera y desde dentro; luego bajan ahi mismo
# (se levantan, bajan la rampa) y el encargo se liquida. Mide los fps con todos andando.

const MANDOS := preload("res://tests/_a_los_mandos.gd")

var fallos := 0
var _red: Node
var _main: Node
var _nave: Node3D
var _eventos: Array = []
var _cam: Camera3D


func comprueba(n: String, c: bool, d: String = "") -> void:
	if not c:
		fallos += 1
	print("  ", "OK  " if c else "MAL ", " ", n, "   ", d)


func _initialize() -> void:
	Engine.max_fps = 60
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


func _cabina() -> Node:
	return get_root().get_tree().get_first_node_in_group("viajeros_cabina")


func _cuenta(estado: String) -> int:
	var n := 0
	for c in _red.viajeros_activos:
		for v in c.get("viajeros", []):
			if str(v.get("estado", "")) == estado:
				n += 1
	return n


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


## La camara libre en el marco del interior (+x al morro, +z a estribor, umbral en el origen).
func _mira(desde: Vector3, hacia: Vector3) -> void:
	var m: Node3D = _cabina().marco()
	if m == null:
		return
	_cam.global_position = m.global_transform * desde
	_cam.look_at(m.global_transform * hacia, m.global_transform.basis.y)
	_cam.make_current()


func _arranca() -> void:
	_red = get_root().get_node("NetworkManager")
	_main = (load("res://scenes/Main.tscn") as PackedScene).instantiate()
	get_root().add_child(_main)
	await _dura(0.5)
	if not _red.is_connected_to_host:
		_red.socket.connect_to_url(_red.server_url)
	comprueba("conecta", await _espera(func(): return _red.is_connected_to_host, 20.0))
	_red.viajeros_evento.connect(func(e): _eventos.append(e))
	_red.send_json({"type": "c_auth", "name": "PilotoAndar", "password": "BancoAndar123"})
	var lista := await _espera(func():
		var n = _main.get("local_ship_node")
		return n != null and n.prediccion.activa and _planeta() != null, 25.0)
	_nave = _main.get("local_ship_node")
	comprueba("la nave aparece", lista)
	if not lista:
		_fin()
		return
	comprueba("se sienta a los mandos", await MANDOS.sienta(self, _main))
	# TERMINAL=1: en una terminal de viajeros (salen de los bancos): encima de la primera de tierra
	var puesto := OS.get_environment("PUESTO_ID")
	if OS.get_environment("TERMINAL") != "":
		for p in _red.get_puestos_for_planet("planet_G0_0_1"):
			if str(p.get("tipo", "")) == "terminal" and str((p.get("plano", {}) as Dictionary).get("variante", "")) != "mar" and puesto == OS.get_environment("PUESTO_ID"):
				puesto = str(p["id"])
		var pc = _planeta().planet_puestos
		var pp: Dictionary = _red.find_puesto(puesto)
		var sobre: Vector3 = pc.to_global(pc.origen_de(pp) + pc.base_de(pp) * Vector3(0, 40, 0))
		_red.send_json({"type": "c_prueba_tp", "x": sobre.x, "y": sobre.y, "z": sobre.z})
		await _espera(func(): return _nave.global_position.distance_to(sobre) < 15.0, 8.0)
		await _dura(3.0)
	comprueba("se posa", await _aterriza(), str(_nave.landed_puesto_id))
	comprueba("en su sitio", str(_nave.landed_puesto_id) == puesto, puesto)
	await _dura(1.0)
	_cam = Camera3D.new()
	_cam.fov = 62.0
	get_root().add_child(_cam)

	print("--- Embarque andando ---")
	_red.send_json({"type": "c_viajeros_prueba", "que": "embarca", "andando": true, "puestoId": puesto,
		"tipos": ["turista", "miedoso", "apurado", "tolerante"]})
	comprueba("cuatro salen de la fila", await _espera(func(): return _cuenta("embarcando") == 4, 8.0), "%d" % _cuenta("embarcando"))
	var vc := _cabina()
	# (en una terminal, al principio estan sentados en los bancos)
	comprueba("con su cuerpo, andando o sentados en un banco", await _espera(func():
		return vc != null and vc.cuerpos().size() == 4 and vc.cuerpos().all(func(c): return c.modo == "andando" or OS.get_environment("TERMINAL") != ""), 6.0))
	var anda: Dictionary = {}
	for c in _red.viajeros_activos:
		for v in c.get("viajeros", []):
			if v.get("anda") is Dictionary:
				anda = v["anda"]
	comprueba("con su camino por la bodega", anda.get("camino", []).size() >= 2, str(anda.get("camino", [])))
	if OS.get_environment("TERMINAL") != "":
		var b0 = vc.cuerpos()[0]
		comprueba("en la terminal salen de un banco (sentados al empezar)", b0.has_meta("banco") and not (b0.get_meta("banco") as Array).is_empty())
		var pb: Vector3 = b0.position
		_mira(pb + Vector3(-4.0, 3.2, 4.0), pb + Vector3(0, 0.6, 0))
		await _dura(0.8)
		await _foto("terminal_1_banco")
		await _dura(2.2)
		await _foto("terminal_2_se_levanta")
	await _dura(1.0)
	_mira(Vector3(-17.0, 0.6, 6.5), Vector3(-9.0, -0.6, 0.0))
	await _dura(1.0)
	await _foto("andar_1_fila")
	var f := 0
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 3000:
		await process_frame
		f += 1
	print("  fps con cuatro andando: %.1f" % (f / 3.0))
	comprueba("fps con cuatro andando (>= 45)", f / 3.0 >= 45.0, "%.1f" % (f / 3.0))
	_mira(Vector3(-9.5, 0.5, 4.0), Vector3(-2.0, -0.4, 0.0))
	await _dura(2.5)
	await _foto("andar_2_rampa")
	_mira(Vector3(12.0, 1.9, 2.6), Vector3(2.0, 0.6, -0.5))
	await _dura(3.0)
	await _foto("andar_3_bodega")
	await _dura(3.0)
	await _foto("andar_4_bodega")
	comprueba("todos sentados a su hora", await _espera(func(): return _cuenta("a_bordo") == 4, 60.0), "%d a bordo" % _cuenta("a_bordo"))
	await _dura(1.0)
	comprueba("y sus cuerpos, sentados en su plaza", vc.cuerpos().size() == 4 and vc.cuerpos().all(func(c): return c.modo == "sentado" and c.levanta < 0.01))
	_mira(Vector3(11.0, 1.9, 0.5), Vector3(5.0, 0.4, -2.5))
	await _dura(1.0)
	await _foto("andar_5_sentados")

	print("--- Desembarque andando ---")
	_red.send_json({"type": "c_viajeros_prueba", "que": "baja"})
	comprueba("se levantan para bajar", await _espera(func(): return _cuenta("desembarcando") == 4, 8.0), "%d" % _cuenta("desembarcando"))
	_mira(Vector3(11.0, 1.9, 0.5), Vector3(5.0, 0.4, -2.5))
	await _dura(1.2)
	await _foto("andar_6_levantandose")
	await _dura(4.0)
	_mira(Vector3(-9.5, 0.5, 4.0), Vector3(-2.0, -0.4, 0.0))
	await _dura(4.0)
	await _foto("andar_7_bajan")
	var liq := await _espera(func(): return _eventos.any(func(e): return str(e.get("tipo", "")) == "liquidado"), 60.0)
	comprueba("han bajado todos y se liquida el encargo", liq)
	comprueba("ya no queda ningún cuerpo", await _espera(func(): return vc.cuerpos().is_empty(), 5.0), "%d" % vc.cuerpos().size())
	_fin()
