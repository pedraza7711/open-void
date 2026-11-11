extends SceneTree

# LOS CUMULOS (server/sectores.js) EN EL JUEGO REAL
#
#     VENTANA=1 FOTOS=<dir> node server/tests/cumulos_cliente_real.js
#
# Main.tscn de verdad. Para cada cabecera de cumulo que le pasa el banco (CUMULOS, json): comprueba
# que llego entre los puestos del planeta con su `cumulo`, se pone encima (c_prueba_tp, solo bancos),
# espera a que el pueblo se monte y saca fotos desde el aire y a ras de suelo; luego va a uno de sus
# satelites y fotografia las instalaciones (que son hitos: las monta HitosPlaneta). Mide los fps.

var fallos := 0
var _red: Node
var _main: Node
var _nave: Node3D
var _cam: Camera3D = null
var _pid := ""


func comprueba(n: String, c: bool, d: String = "") -> void:
	if not c:
		fallos += 1
	print("  ", "OK  " if c else "MAL ", " ", n, "   ", d)


func _initialize() -> void:
	Engine.max_fps = 60
	create_timer(520.0).timeout.connect(func():
		print("  MAL  el banco no termino en 520 s")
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
	print("  (foto %s)" % nombre)


func _fin() -> void:
	print("")
	print("TODO CORRECTO" if fallos == 0 else "%d FALLOS" % fallos)
	quit(0 if fallos == 0 else 1)


func _planeta() -> Node3D:
	var naves: Dictionary = _main.get("active_ships")
	return naves.get(_pid) if naves else null


func _en_puesto(pid: String, local: Vector3) -> Vector3:
	var p: Dictionary = _red.find_puesto(pid)
	var pc = _planeta().planet_puestos
	return pc.to_global(pc.origen_de(p) + pc.base_de(p) * local)


func _pueblo(pid: String) -> Node:
	var pc = _planeta().planet_puestos
	var h: Node = pc.get_node_or_null("Puesto_" + pid)
	return h.get_node_or_null("Pueblo") if h else null


# Un punto en coordenadas del planeta ([x, y, z] desde su centro) -> global.
func _global(v: Array) -> Vector3:
	return _planeta().to_global(Vector3(float(v[0]), float(v[1]), float(v[2])))


func _fps(seg: float) -> float:
	var t0 := Time.get_ticks_msec()
	var n := 0
	while Time.get_ticks_msec() - t0 < seg * 1000.0:
		await process_frame
		n += 1
	return float(n) / seg


func _arranca() -> void:
	_pid = OS.get_environment("PLANETA_ID")
	var cumulos = JSON.parse_string(OS.get_environment("CUMULOS"))
	_red = get_root().get_node("NetworkManager")
	_main = (load("res://scenes/Main.tscn") as PackedScene).instantiate()
	get_root().add_child(_main)
	await _dura(0.5)
	if not _red.is_connected_to_host:
		_red.socket.connect_to_url(_red.server_url)
	comprueba("conecta", await _espera(func(): return _red.is_connected_to_host, 20.0))
	_red.send_json({"type": "c_auth", "name": "PilotoCumulos", "password": "BancoCumulos123"})
	var lista := await _espera(func():
		var n = _main.get("local_ship_node")
		return n != null and n.prediccion.activa and _planeta() != null, 30.0)
	_nave = _main.get("local_ship_node")
	comprueba("la nave aparece", lista)
	if not lista or not (cumulos is Array):
		_fin()
		return
	var todos: Array = _red.get_puestos_for_planet(_pid)
	var cabeceras := todos.filter(func(p): return p is Dictionary and p.get("cumulo") is Dictionary)
	comprueba("el planeta trae cabeceras de cumulo", cabeceras.size() >= 3, "%d de %d puestos" % [cabeceras.size(), todos.size()])
	var funciones := {}
	for c in cabeceras:
		funciones[str((c["cumulo"] as Dictionary).get("funcion", ""))] = true
	comprueba("de funciones distintas", funciones.size() >= 3, ", ".join(funciones.keys()))
	_cam = Camera3D.new()
	_cam.fov = 60.0
	_cam.far = 12000.0
	get_root().add_child(_cam)
	var k := 0
	for c in cumulos:
		await _visita(c, k)
		k += 1
	_cam.queue_free()
	_fin()


func _visita(c: Dictionary, k: int) -> void:
	var pid := str(c["id"])
	var eti := "%d_%s" % [k, str(c.get("funcion", ""))]
	print("--- %s [%s, %s] ---" % [c.get("nombre", ""), c.get("funcion", ""), c.get("estilo", "")])
	comprueba("el cliente la conoce", not _red.find_puesto(pid).is_empty())
	if bool(c.get("solo_sat", false)):
		_cam.make_current()
		await _satelite(c, eti)
		return
	var sobre := _en_puesto(pid, Vector3(0.0, 110.0, 0.0))
	_red.send_json({"type": "c_prueba_tp", "x": sobre.x, "y": sobre.y, "z": sobre.z})
	comprueba("llega encima", await _espera(func(): return _nave.global_position.distance_to(sobre) < 30.0, 10.0))
	comprueba("se monta el pueblo", await _espera(func(): return _pueblo(pid) != null, 20.0))
	await _dura(5.0)
	_cam.make_current()
	var arriba: Vector3 = (_en_puesto(pid, Vector3(0, 1, 0)) - _en_puesto(pid, Vector3.ZERO)).normalized()
	var tomas := [["lejos", Vector3(-260.0, 150.0, 300.0), Vector3.ZERO], ["aire", Vector3(-80.0, 55.0, 90.0), Vector3.ZERO],
		["aire2", Vector3(70.0, 36.0, -80.0), Vector3(0, 2, 0)], ["suelo", Vector3(20.0, 2.2, 26.0), Vector3(-12.0, 4.0, -38.0)]]
	for tm in tomas:
		_cam.global_position = _en_puesto(pid, tm[1])
		_cam.look_at(_en_puesto(pid, tm[2]), arriba)
		await _dura(2.5 if tm[0] == "suelo" else 1.5)
		await _foto("cumulo_%s_cabecera_%s" % [eti, tm[0]])
	_cam.global_position = _en_puesto(pid, Vector3(-80.0, 55.0, 90.0))
	_cam.look_at(_en_puesto(pid, Vector3.ZERO), arriba)
	var f := await _fps(4.0)
	comprueba("fps sobre la cabecera (>= 35)", f >= 35.0, "%.1f" % f)

	await _satelite(c, eti)


# Un satelite: las instalaciones son hitos, las monta HitosPlaneta al acercarse.
func _satelite(c: Dictionary, eti: String) -> void:
	var s: Dictionary = c["sat"]
	var nave := _global(s["nave"])
	var hitos: Node = _planeta().get("planet_hitos")
	var antes := hitos.get_child_count() if hitos else 0
	_red.send_json({"type": "c_prueba_tp", "x": nave.x, "y": nave.y, "z": nave.z})
	comprueba("llega al satelite", await _espera(func(): return _nave.global_position.distance_to(nave) < 40.0, 10.0))
	await _espera(func(): return hitos != null and hitos.get_child_count() > 0, 25.0)
	await _dura(10.0)
	if hitos:
		print("  (hitos montados: %d nodos; antes %d)" % [hitos.get_child_count(), antes])
	var centro := _global(s["centro"])
	var up := (centro - _planeta().global_position).normalized()
	var n := 0
	for o in s["ojos"]:
		_cam.global_position = _global(o)
		_cam.look_at(centro, up)
		await _dura(1.5)
		await _foto("cumulo_%s_satelite_%d" % [eti, n])
		n += 1
	_cam.global_position = _global(s["cerca"])
	_cam.look_at(centro, up)
	await _dura(1.5)
	await _foto("cumulo_%s_satelite_cerca" % eti)
	var cam_main = _main.get("camera")
	if cam_main:
		cam_main.make_current()
