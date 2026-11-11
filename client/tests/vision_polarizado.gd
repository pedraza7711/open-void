extends SceneTree

# EL VISOR POLARIZADO, CONTRA EL SOL (con ventana)
#
#     DESIERTO=1 SCRIPT=vision_polarizado VENTANA=1 FOTOS=<dir> node server/tests/carga_cliente_real.js
#
# En el desierto de Jita Prime I, de dia: la mirada de la cabina se lleva
# hacia el sol y se saca la foto con el cristal normal y polarizado.
# El polarizado (vision_polarizado.gdshader) multiplica lo que hay detras:
# tinte general, una mancha oscura sobre el sol y el cielo mas profundo.

var fallos := 0
var _red: Node
var _main: Node
var _nave: Node3D
var _cam: Camera3D


func comprueba(n: String, c: bool, d: String = "") -> void:
	if not c:
		fallos += 1
	print("  ", "OK  " if c else "MAL ", " ", n, "   ", d)


func _initialize() -> void:
	get_root().size = Vector2i(1600, 900)
	create_timer(180.0).timeout.connect(func():
		print("  MAL  el banco no termino en 180 s")
		quit(1))
	_arranca.call_deferred()


func _espera(cond: Callable, seg: float) -> bool:
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < seg * 1000.0:
		if cond.call():
			return true
		await process_frame
	return cond.call()


# Mantiene la mirada de la cabina hacia el sol (CameraOrbit la devuelve
# sola al frente si nadie la mueve). Por realimentacion, en los ejes de la
# camara: lo que le falta para tener el sol arriba, bajo el techo de la cupula.
func _mira_al_sol(seg: float) -> void:
	var sol := _main.get_node("StarLight") as DirectionalLight3D
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < seg * 1000.0:
		var l: Vector3 = _cam.global_transform.basis.inverse() * sol.global_transform.basis.z
		_cam.set("_look_yaw", clampf(float(_cam.get("_look_yaw")) + atan2(-l.x, -l.z) * 0.3, -2.0, 2.0))
		_cam.set("_look_pitch", clampf(float(_cam.get("_look_pitch"))
			+ (asin(clampf(l.y, -1.0, 1.0)) - 0.45) * 0.3, -1.3, 1.3))
		await process_frame


func _foto(nombre: String) -> void:
	var dir := OS.get_environment("FOTOS")
	if dir == "" or DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	get_root().get_texture().get_image().save_png(dir.path_join(nombre + ".png"))


func _arranca() -> void:
	_red = get_root().get_node("NetworkManager")
	_main = (load("res://scenes/Main.tscn") as PackedScene).instantiate()
	get_root().add_child(_main)
	await _espera(func(): return false, 0.5)
	if not _red.is_connected_to_host:
		_red.socket.connect_to_url(_red.server_url)
	comprueba("conecta", await _espera(func(): return _red.is_connected_to_host, 20.0))
	_red.send_json({"type": "c_auth", "name": "PilotoCarga", "password": "BancoIFCS123"})
	var lista := await _espera(func():
		var n = _main.get("local_ship_node")
		return n != null and n.prediccion.activa, 25.0)
	_nave = _main.get("local_ship_node")
	comprueba("la nave aparece", lista)
	if not lista:
		quit(1)
		return
	_cam = get_root().get_camera_3d()
	# El visor se guarda con la nave: puede llegar puesto de otra partida.
	_nave.vision = "normal"
	_nave._vision_de = "normal"
	# Se puede aparecer de pie dentro de la nave (HangarInterior): se
	# sienta en el asiento del piloto, que devuelve los mandos.
	await _espera(func(): return _main.get("current_hangar_node") != null, 6.0)
	var hangar = _main.get("current_hangar_node")
	if hangar != null:
		hangar._sientate()
		await _espera(func(): return _main.get("current_hangar_node") == null, 10.0)
		await _espera(func(): return false, 1.0)
	# Fuera y dentro otra vez (como vision_cristal): la primera vista de
	# cabina puede quedarse mirando hacia atras, al pasillo.
	if bool(_cam.get("cockpit_mode")):
		await _toque(KEY_C)
		await _espera(func(): return false, 0.5)
	await _toque(KEY_C)
	await _espera(func(): return false, 2.0)
	comprueba("en cabina, a los mandos", bool(_cam.get("cockpit_mode")) and bool(_nave.get("_en_cabina")))

	# La mirada se lleva hacia el sol.
	await _mira_al_sol(3.0)
	await _foto("polar_sol_normal")
	_nave.accion_cabina("vision")
	comprueba("el visor pasa a polarizado", _nave.vision == "polarizado")
	await _mira_al_sol(1.0)
	var m = _nave.nomad_root.find_child("Freelancer_Cristales", true, false).get_surface_override_material(0)
	comprueba("  con su material", m is ShaderMaterial and m.shader.resource_path.ends_with("vision_polarizado.gdshader"))
	await _foto("polar_sol_polarizado")
	print("")
	print("TODO CORRECTO" if fallos == 0 else "%d FALLOS" % fallos)
	quit(0 if fallos == 0 else 1)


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
