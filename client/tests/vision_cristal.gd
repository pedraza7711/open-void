extends SceneTree

# EL VISOR DEL CRISTAL DE LA CABINA, EN EL JUEGO REAL (con ventana)
#
#     SCRIPT=vision_cristal VENTANA=1 FOTOS=<dir> node server/tests/carga_cliente_real.js
#
# El interruptor "vision" (ShipController.accion_cabina) pasa el cristal de
# la cabina por normal -> polarizado -> nocturna -> termica. Lo que cambia es el material
# de la superficie 0 de Freelancer_Cristales (vision_cristal.gdshader), y
# solo sentado a los mandos: fuera, la nave lleva su vidrio de siempre.

var fallos := 0
var _red: Node
var _main: Node
var _nave: Node3D
const MANDOS := preload("res://tests/_a_los_mandos.gd")


func comprueba(n: String, c: bool, d: String = "") -> void:
	if not c:
		fallos += 1
	print("  ", "OK  " if c else "MAL ", " ", n, "   ", d)


func _initialize() -> void:
	get_root().size = Vector2i(1600, 900)
	create_timer(200.0).timeout.connect(func():
		print("  MAL  el banco no termino en 200 s")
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


func _fin() -> void:
	print("")
	print("TODO CORRECTO" if fallos == 0 else "%d FALLOS" % fallos)
	quit(0 if fallos == 0 else 1)


func _cristal() -> MeshInstance3D:
	return _nave.nomad_root.find_child("Freelancer_Cristales", true, false) as MeshInstance3D


func _material_visor() -> bool:
	var m = _cristal().get_surface_override_material(0)
	return m is ShaderMaterial and (m.shader.resource_path.ends_with("vision_cristal.gdshader")
		or m.shader.resource_path.ends_with("vision_polarizado.gdshader"))


func _tres_modos(sufijo: String) -> void:
	for modo in ["polarizado", "nocturna", "termica", "normal"]:
		await _toque(KEY_U)
		# A mitad del barrido: la franja se ve cruzando el cristal.
		await _dura(0.2)
		if modo == "nocturna" and sufijo == "vuelo":
			await _foto("vision_%s_barrido" % sufijo)
		await _dura(0.6)
		comprueba("[%s] la U pasa el visor a '%s'" % [sufijo, modo], _nave.vision == modo, _nave.vision)
		comprueba("[%s]   y el cristal lleva el visor" % sufijo if modo != "normal"
			else "[%s]   y el cristal vuelve a su vidrio" % sufijo,
			_material_visor() == (modo != "normal"))
		if modo != "normal":
			await _foto("vision_%s_%s" % [sufijo, modo])
		else:
			await _foto("vision_%s_normal" % sufijo)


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
		return n != null and n.prediccion.activa, 25.0)
	_nave = _main.get("local_ship_node")
	comprueba("la nave aparece", lista)
	if not lista:
		_fin()
		return
	# Se arranca de pie dentro de la nave: sin sentarse, J/B/Ctrl los recibe
	# el piloto a pie y la nave no se posa (tests/_a_los_mandos.gd).
	comprueba("se sienta a los mandos", await MANDOS.sienta(self, _main))
	await _dura(1.5)

	comprueba("el cristal de la cabina existe", _cristal() != null)
	comprueba("el visor esta en la placa fisica", load("res://scripts/CabinaFreelancer.gd").CONSOLA["ids"].any(
		func(fila): return fila.has("vision")))
	comprueba("empieza en normal", _nave.vision == "normal")

	# Fuera de la cabina: se cambia el modo pero el vidrio no se toca.
	var cam := get_root().get_camera_3d()
	if bool(cam.get("cockpit_mode")):
		await _toque(KEY_C)
		await _dura(0.5)
	_nave.accion_cabina("vision")
	await _dura(0.6)
	comprueba("en vista exterior el modo cambia", _nave.vision == "polarizado")
	comprueba("  pero el cristal sigue con su vidrio", not _material_visor())
	await _foto("vision_fuera_polarizado")
	_nave.accion_cabina("vision")
	_nave.accion_cabina("vision")
	_nave.accion_cabina("vision")
	comprueba("  y vuelve a normal", _nave.vision == "normal")

	await _toque(KEY_C)
	await _dura(1.0)
	comprueba("en cabina", bool(cam.get("cockpit_mode")))

	# El boton digital de la pantalla CONTROLES.
	var av = _nave._avionica
	if av:
		var lienzo: Control = null
		for c in av._cristales:
			if c["lienzo"].modo == "sistemas":
				lienzo = c["lienzo"]
		if lienzo:
			lienzo.pagina = 1
			av._t_mfd = 0.0
			av.actualiza(_nave._datos_avionica())
			await _dura(0.3)
			var ids: Array = lienzo.botones.map(func(b): return str(b["id"]))
			comprueba("el boton digital 'vision' esta en CONTROLES", ids.has("ctl:vision"), str(ids))

	await _tres_modos("vuelo")

	# Posada: el terreno delante, que es lo que el visor tiene que dejar ver.
	await _toque(KEY_J)
	await _espera(func(): return bool(_nave.ifcs_estado.get("nivelar", false)), 2.0)
	await _toque(KEY_B)
	await _dura(0.3)
	await _toque(KEY_B)
	await _dura(2.0)
	_tecla(KEY_CTRL, true)
	var posada := await _espera(func(): return bool(_nave.is_landed), 45.0)
	_tecla(KEY_CTRL, false)
	comprueba("se posa", posada)
	await _dura(1.5)
	await _tres_modos("posada")

	# Al salir de cabina con el visor puesto, el vidrio vuelve; al entrar,
	# el visor sigue ahi.
	await _toque(KEY_U)
	await _dura(0.6)
	await _toque(KEY_C)
	await _dura(0.5)
	comprueba("salir de cabina devuelve el vidrio", not _material_visor())
	await _toque(KEY_C)
	await _dura(0.5)
	comprueba("volver a cabina recupera el visor", _material_visor() and _nave.vision == "polarizado")
	_fin()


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
