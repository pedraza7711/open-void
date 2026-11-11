extends SceneTree

# EL FARO DELANTERO, EN EL JUEGO REAL (con ventana)
#
#     SCRIPT=faro_delantero VENTANA=1 FOTOS=<dir> node server/tests/carga_cliente_real.js
#
# El interruptor "faro" (ShipController.accion_cabina) esta en la placa
# fisica de la consola (CabinaFreelancer.CONSOLA) y en el boton digital de
# la pantalla CONTROLES (MFDLienzo._controles), igual que luces/puerta/
# avionica. A DIFERENCIA de esos -de cada piloto, nadie mas los ve- el
# faro lo decide el servidor (c_faro / ship.faro / world_state.faro), para
# que otro jugador vea si esta encendido. Comprueba que existe en los dos
# sitios, que el pedido optimista del cliente se confirma con el
# world_state del servidor, y que el SpotLight3D apunta hacia fuera del
# morro (no hacia dentro de la cabina).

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
	# Al sentarse queda en la vista de cabina; el banco empieza fuera.
	(_main.get("camera") as Camera3D).pon_vista_cabina(false)
	await _dura(1.5)

	comprueba("esta en la placa fisica de la consola", CABINA().CONSOLA["ids"].any(
		func(fila): return fila.has("faro")))

	comprueba("apagado de fabrica", not _nave.faro_on)
	comprueba("el SpotLight3D existe y empieza apagado", _nave._faro != null and not _nave._faro.visible)

	comprueba("el servidor confirma el estado inicial: apagado", not _nave.faro_on)

	_nave.accion_cabina("faro")
	await _dura(0.3)
	comprueba("accion_cabina('faro') lo enciende (optimista)", _nave.faro_on)
	comprueba("  y el servidor lo confirma en el siguiente world_state",
		await _espera(func(): return _nave.faro_on, 3.0))
	comprueba("  y el foco se ve", _nave._faro.visible and _nave._faro.light_energy > 0.0,
		"energia %.1f" % _nave._faro.light_energy)
	comprueba("  3 veces mas fuerte que antes (45 -> 135)", is_equal_approx(_nave._faro.light_energy, 135.0),
		"%.1f" % _nave._faro.light_energy)
	comprueba("  el triple de alcance que antes (520 -> 1560)", is_equal_approx(_nave._faro.spot_range, 1560.0),
		"%.1f" % _nave._faro.spot_range)
	comprueba("  cono con el triple de superficie (34 -> 49.4)", is_equal_approx(_nave._faro.spot_angle, 49.4),
		"%.1f" % _nave._faro.spot_angle)
	comprueba("  apunta hacia fuera del morro, no hacia la cabina",
		_nave._faro.global_transform.basis.z.dot(-_nave.visual_pivot.global_transform.basis.z) > 0.9)

	await _toque(KEY_C)
	await _dura(1.0)
	await _foto("01_faro_en_cabina")
	# La pagina CONTROLES: sistemas/CONTROLES (segunda pestaña de "sistemas").
	var av = _nave._avionica
	if av:
		var lienzo: Control = null
		for c in av._cristales:
			if c["lienzo"].modo == "sistemas":
				lienzo = c["lienzo"]
		comprueba("hay pantalla 'sistemas' montada", lienzo != null)
		if lienzo:
			lienzo.pagina = 1
			av._t_mfd = 0.0
			av.actualiza(_nave._datos_avionica())
			await _dura(0.3)
			var ids: Array = lienzo.botones.map(func(b): return str(b["id"]))
			comprueba("el boton digital 'faro' esta en la pantalla CONTROLES", ids.has("ctl:faro"), str(ids))

	await _toque(KEY_C)
	_nave.accion_cabina("faro")
	await _dura(0.3)
	comprueba("accion_cabina('faro') lo apaga", not _nave.faro_on)
	comprueba("  y el foco se apaga", not _nave._faro.visible)
	await _foto("02_faro_apagado")

	_nave.accion_cabina("faro")
	await _dura(0.3)
	await _foto("03_faro_encendido_fuera")

	# Posada, con el faro encendido: se ve el terreno delante, que de noche
	# y sin el estaria negro.
	await _toque(KEY_J)
	await _espera(func(): return bool(_nave.ifcs_estado.get("nivelar", false)), 2.0)
	await _toque(KEY_B)
	await _dura(0.3)
	await _toque(KEY_B)
	await _dura(2.0)
	_tecla(KEY_CTRL, true)
	var posada := await _espera(func(): return bool(_nave.is_landed), 45.0)
	_tecla(KEY_CTRL, false)
	comprueba("se posa para la foto final", posada)
	await _dura(1.0)
	await _toque(KEY_C)
	await _dura(1.0)
	await _foto("04_faro_posada_terreno")
	_fin()


func CABINA():
	return load("res://scripts/CabinaFreelancer.gd")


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
