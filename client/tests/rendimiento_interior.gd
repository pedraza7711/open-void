extends SceneTree

# RENDIMIENTO DENTRO DE LA FREELANCER, EN EL JUEGO REAL (con ventana)
#
#     SCRIPT=rendimiento_interior VENTANA=1 node server/tests/carga_cliente_real.js
#
# Posada en un puesto: mide el tiempo de fotograma y lo que se dibuja fuera
# junto a la nave, dentro de la bodega quieto, y dentro caminando. Sin tope
# de fps ni vsync, para ver el coste real.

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
	Engine.max_fps = 0
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	create_timer(320.0).timeout.connect(func():
		print("  MAL  el banco no termino en 320 s")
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
	comprueba("el servidor manda las bodegas", _red.bodegas.get("clases", {}).has("scout"))

	# Se arranca de pie dentro de la nave: sin sentarse, J/B/Ctrl los recibe
	# el piloto a pie y la nave no se posa (tests/_a_los_mandos.gd).
	comprueba("se sienta a los mandos", await MANDOS.sienta(self, _main))
	print("--- Aterrizar en la pista ---")
	await _toque(KEY_J)
	await _espera(func(): return bool(_nave.ifcs_estado.get("nivelar", false)), 2.0)
	await _toque(KEY_B)
	await _dura(0.3)
	await _toque(KEY_B)
	await _dura(2.0)
	_tecla(KEY_CTRL, true)
	await _espera(func(): return bool(_nave.is_landed), 45.0)
	_tecla(KEY_CTRL, false)
	comprueba("posada en el puesto", _nave.is_landed and _nave.landed_puesto_id == _puesto_id, _nave.landed_puesto_id)
	await _dura(1.0)

	print("--- Cajas en el muelle ---")
	_red.send_json({"type": "c_caja_prueba", "puestoId": _puesto_id, "producto": "componentes", "talla": "L", "n": 1})
	var hay := await _espera(func(): return _red.cajas.size() >= 1, 5.0)
	comprueba("llegan las cajas del muelle", hay, "%d cajas" % _red.cajas.size())
	var ids: Array = _red.cajas.keys()
	ids.sort()
	var id_caja: String = ids[0]
	var pc = _planeta().planet_puestos
	var dibujada := await _espera(func(): return pc._cajas_nodos.has(id_caja), 5.0)
	comprueba("se dibujan en los pales", dibujada)

	print("--- Midiendo ---")
	await _mide("a los mandos, posada")
	await _toque(KEY_H)
	await _espera(func(): return _hangar() != null and bool(_hangar()._dentro_de_nave), 10.0)
	await _dura(1.5)
	var ni: Node3D = _hangar()._nave_interior
	var piloto := _piloto()
	var arriba: Vector3 = ni.global_transform.basis.y
	piloto.setup_orientation(arriba, ni.to_global(Vector3(3.0, 0.1, 0.0)), ni.to_global(Vector3(10.0, 0.1, 0.0)))
	await _mide("dentro, bodega, quieto mirando al morro")
	piloto.setup_orientation(arriba, ni.to_global(Vector3(10.0, 0.1, 0.0)), ni.to_global(Vector3(0.0, 0.1, 0.0)))
	await _mide("dentro, bodega, mirando a la rampa")
	piloto.setup_orientation(arriba, ni.to_global(Vector3(2.0, 0.1, 0.0)), ni.to_global(Vector3(20.0, 0.1, 0.0)))
	_tecla(KEY_W, true)
	await _mide("dentro, caminando")
	var fc = _main.get("flight_controls")
	print("  MEDIDA   mandos de vuelo: habilitados=%s  procesando=%s  mandos=%s  prediccion activa=%s" % [
		fc.is_enabled if fc else "-", fc.is_processing() if fc else "-", fc.mandos if fc else {}, _nave.prediccion.activa])
	var capa_antes := piloto.collision_layer
	piloto.collision_layer = 0
	piloto.setup_orientation(arriba, ni.to_global(Vector3(2.0, 0.1, 0.0)), ni.to_global(Vector3(20.0, 0.1, 0.0)))
	await _mide("dentro, caminando, piloto en la capa 0")
	piloto.collision_layer = capa_antes
	# Sin su fisica: se le desliza a mano por la bodega cada fotograma.
	_tecla(KEY_W, false)
	piloto.set_physics_process(false)
	_deslizando = piloto
	_desliza_desde = ni.to_global(Vector3(2.0, 0.1, 0.0))
	_desliza_dir = ni.global_transform.basis.x
	_desliza_t = 0.0
	await _mide("dentro, movido a mano (sin su fisica)")
	_tecla(KEY_W, true)
	await _mide("dentro, movido a mano CON la W pulsada")
	_tecla(KEY_W, false)
	_deslizando = null
	piloto.set_physics_process(true)
	piloto.usar_mando = true
	piloto.mando = Vector2(0, -1)
	piloto.setup_orientation(arriba, ni.to_global(Vector3(2.0, 0.1, 0.0)), ni.to_global(Vector3(20.0, 0.1, 0.0)))
	await _mide("dentro, caminando por mando (sin tecla)")
	piloto.mando = Vector2.ZERO
	piloto.usar_mando = false
	_tecla(KEY_W, true)
	var mascaras := {}
	for c in ni.find_children("*", "CollisionObject3D", true, false):
		var k := "capa %d mascara %d" % [(c as CollisionObject3D).collision_layer, (c as CollisionObject3D).collision_mask]
		mascaras[k] = int(mascaras.get(k, 0)) + 1
	print("  MEDIDA   cuerpos del interior: ", mascaras, "  piloto: capa %d mascara %d" % [piloto.collision_layer, piloto.collision_mask])
	_tecla(KEY_W, false)
	piloto.setup_orientation(arriba, ni.to_global(Vector3(0.4, 0.05, 0.0)), ni.to_global(Vector3(-2.0, 0.05, 0.0)))
	await _espera(func(): return bool(_hangar()._near_salida_interior), 3.0)
	await _toque(KEY_E)
	await _espera(func(): return not bool(_hangar()._dentro_de_nave), 5.0)
	await _dura(1.5)
	await _mide("fuera, al pie de la rampa")
	_fin()


var _deslizando: Node3D = null
var _desliza_desde := Vector3.ZERO
var _desliza_dir := Vector3.ZERO
var _desliza_t := 0.0


func _mide(que: String) -> void:
	await _dura(1.0)
	var PF0 = load("res://scripts/PilotFPSController.gd")
	PF0.cronometro = true
	PF0.crono["total"] = 0
	PF0.crono["slide"] = 0
	PF0.crono["n"] = 0
	var tiempos: Array = []
	var t_ant := Time.get_ticks_usec()
	var proc := 0.0
	var fis := 0.0
	var n := 0
	var objetos := 0.0
	var prim := 0.0
	var llamadas := 0.0
	var parejas := 0.0
	var activos := 0.0
	while n < 180:
		await process_frame
		if _deslizando != null:
			_desliza_t += 1.0 / 60.0
			_deslizando.global_position = _desliza_desde + _desliza_dir * fmod(_desliza_t * 3.0, 9.0)
		var t := Time.get_ticks_usec()
		tiempos.append((t - t_ant) / 1000.0)
		t_ant = t
		proc += Performance.get_monitor(Performance.TIME_PROCESS)
		fis += Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS)
		objetos += Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME)
		prim += Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)
		llamadas += Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)
		parejas += PhysicsServer3D.get_process_info(PhysicsServer3D.INFO_COLLISION_PAIRS)
		activos += PhysicsServer3D.get_process_info(PhysicsServer3D.INFO_ACTIVE_OBJECTS)
		n += 1
	var PF = load("res://scripts/PilotFPSController.gd")
	var cr: Dictionary = PF.crono
	if int(cr["n"]) > 0:
		print("  MEDIDA   piloto: _physics_process %.2f ms, de ellos move_and_slide %.2f ms (%d pasos)" % [
			float(cr["total"]) / cr["n"] / 1000.0, float(cr["slide"]) / cr["n"] / 1000.0, int(cr["n"])])
	cr["total"] = 0
	cr["slide"] = 0
	cr["n"] = 0
	tiempos.sort()
	var media := 0.0
	for x in tiempos:
		media += x
	media /= tiempos.size()
	print("  MEDIDA %-40s %5.1f fps  (%.1f ms, peor 5%% %.1f ms)  process %.1f ms  fisica %.1f ms  objetos %d  triangulos %dk  llamadas %d" % [
		que, 1000.0 / media, media, tiempos[int(tiempos.size() * 0.95)], proc / n * 1000.0, fis / n * 1000.0,
		int(objetos / n), int(prim / n / 1000.0), int(llamadas / n)])
	print("  MEDIDA   fisica: %d parejas de colision, %d objetos activos" % [int(parejas / n), int(activos / n)])
