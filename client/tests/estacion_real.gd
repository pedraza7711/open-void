extends SceneTree

const MANDOS := preload("res://tests/_a_los_mandos.gd")

# UNA ESTACION ABANDONADA, EN EL JUEGO REAL (con ventana)
#
#     ESTACION=1 [NIVEL=1..3] [SEMILLA=n] SCRIPT=estacion_real VENTANA=1 FOTOS=<dir> \
#         node server/tests/carga_cliente_real.js
#
# El piloto empieza parado a 100 m de una estacion (evento derelicto
# sembrado). Se acopla con [H], aparece en la esclusa, camina, registra una
# caja con [E] (su botin se abre al lado de la mochila), abre la mochila con [TAB] y vuelve a la nave por la esclusa.
# Mide los fps dentro y saca fotos (las nombra con la semilla).

const ESTACION := preload("res://scripts/EstacionAbandonada.gd")

var fallos := 0
var _red: Node
var _main: Node
var _nave: Node3D
var _sufijo := ""


func comprueba(n: String, c: bool, d: String = "") -> void:
	if not c:
		fallos += 1
	print("  ", "OK  " if c else "MAL ", " ", n, "   ", d)


func _initialize() -> void:
	get_root().size = Vector2i(1600, 900)
	_sufijo = "_s" + OS.get_environment("SEMILLA") if OS.get_environment("SEMILLA") != "" else ""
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
	get_root().get_texture().get_image().save_png(dir.path_join(nombre + _sufijo + ".png"))


func _fin() -> void:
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


func _fps(seg: float) -> float:
	var t0 := Time.get_ticks_msec()
	var f0 := Engine.get_process_frames()
	await _dura(seg)
	return float(Engine.get_process_frames() - f0) / ((Time.get_ticks_msec() - t0) / 1000.0)


# Pone al piloto en `local` (coordenadas de la estacion) mirando a `a`.
func _planta(ses: Node, local: Vector3, a: Vector3, cabeceo: float = 0.0) -> void:
	var p: CharacterBody3D = ses.piloto
	var est: Node3D = ses.estacion
	p.setup_orientation(Vector3.UP, est.to_global(local), est.to_global(a))
	p.pitch = cabeceo
	p._update_rotations()
	await _dura(0.6)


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

	var hay := await _espera(func(): return _main.estacion_cercana() != null, 10.0)
	comprueba("la estacion abandonada esta al alcance", hay)
	if not hay:
		_fin()
		return
	await _dura(1.0)
	await _foto("est_00_fuera")

	# Desde el 1/10/2026 el piloto arranca de pie en la nave: [H] acopla desde los mandos.
	await MANDOS.sienta(self, _main)
	await _toque(KEY_H)
	var dentro := await _espera(func(): return _main.estacion_sesion != null, 6.0)
	comprueba("[H] acopla y entra en la estacion", dentro)
	if not dentro:
		_fin()
		return
	var ses: Node = _main.estacion_sesion
	var est: Node3D = ses.estacion
	var desc: Dictionary = est.desc
	print("  (nivel %d, tema %s, %d celdas, %d cajas)" % [int(desc["nivel"]), str(desc["tema"]["id"]),
		desc["celdas"].size(), desc["cajas"].size()])
	comprueba("se monta una celda por cada una del plano", est._celdas.size() == desc["celdas"].size())
	comprueba("la camara solo ve la estacion", ses.piloto.camera.cull_mask == ESTACION.CAPA_VISUAL)
	await _dura(1.5)
	var p: CharacterBody3D = ses.piloto
	var local: Vector3 = est.to_local(p.global_position)
	comprueba("el piloto esta de pie en el suelo de la esclusa", p.is_on_floor() and absf(local.y) < 0.3,
		"y local %.2f" % local.y)
	if OS.get_environment("COMPANERO") != "":
		# Otro piloto (server/tests/_companero_estacion.js) camina delante
		# de la esclusa: se tiene que ver, vestido de pirata.
		var hay_otro := await _espera(func(): return est._avatares.size() == 1, 8.0)
		comprueba("el compañero de dentro se ve", hay_otro, "%d avatares" % est._avatares.size())
		if hay_otro:
			var av: Node3D = est._avatares.values()[0]["nodo"]
			# Va y viene de lado a lado (ciclo de ~10 s): lo que cuenta es cuanto
			# terreno cubre en medio ciclo, no el desplazamiento en un instante,
			# que en los extremos es casi cero.
			var xmin := av.position.x
			var xmax := av.position.x
			for k in 25:
				await _dura(0.2)
				xmin = minf(xmin, av.position.x)
				xmax = maxf(xmax, av.position.x)
			comprueba("  y camina de un lado a otro", xmax - xmin > 1.5, "%.2f m recorridos" % (xmax - xmin))
			comprueba("  delante de la esclusa, donde dice el servidor", absf(av.position.z - (local.z + 3.0)) < 1.0,
				"z %.2f" % av.position.z)
			comprueba("  con su atuendo", str(av.get("atuendo")).contains("Pirata"), str(av.get("atuendo")))
	await _foto("est_01_esclusa")

	# Caminar hacia dentro: sale de la esclusa por su puerta (lado S).
	p.usar_mando = true
	p.mando = Vector2(0, -1)
	await _dura(2.5)
	p.mando = Vector2.ZERO
	var tras: Vector3 = est.to_local(p.global_position)
	comprueba("camina por el suelo sin caerse", tras.z > local.z + 3.0 and absf(tras.y) < 0.3,
		"de z %.1f a %.1f, y %.2f" % [local.z, tras.z, tras.y])
	await _foto("est_02_pasillo")

	# Una sala de cada tipo que haya, desde su puerta mirando al centro.
	var fotos := 0
	var vistas := {}
	for c in desc["celdas"]:
		var mod := str(c["mod"])
		if mod.begins_with("pasillo") or mod == "esclusa" or vistas.has(mod) or fotos >= 3:
			continue
		var centro: Vector3 = est.centro_celda(c)
		var lado := -1
		for s in 4:
			if int(c["puertas"][s]) != 0:
				lado = s
				break
		var desde := centro + Vector3(ESTACION.DX[lado], 0, ESTACION.DZ[lado]) * 3.0
		await _planta(ses, desde + Vector3(0, 0.1, 0), centro, -0.15)
		await _dura(0.8)
		await _foto("est_03_sala_" + mod)
		vistas[mod] = true
		fotos += 1

	var fps := await _fps(2.0)
	comprueba("fps dentro de la estacion", fps >= 55.0 or DisplayServer.get_name() == "headless",
		"%.0f fps, %d celdas dibujadas, %d luces" % [fps, est.celdas_visibles(), est.luces_encendidas()])

	# --- Una caja ---
	var caja: Dictionary = desc["cajas"][0]
	var pc := Vector3(float(caja["px"]), 0.0, float(caja["pz"]))
	var c0: Dictionary = desc["celdas"][int(caja["celda"])]
	var hacia_centro: Vector3 = (est.centro_celda(c0) - pc).normalized()
	await _planta(ses, pc + hacia_centro * 1.5 + Vector3(0, 0.1, 0), pc, -0.55)
	var mira := await _espera(func(): return ses._caja_mirada == str(caja["id"]), 2.0)
	var ojo_l: Vector3 = est.to_local(p.camera.global_position)
	var cen: Vector3 = est._cajas[str(caja["id"])]["nodo"].position + Vector3(0, 0.4, 0)
	var dir_l: Vector3 = -p.camera.global_transform.basis.z
	comprueba("mirando la caja sale el aviso de registrarla", mira,
		"'%s' ojo %s caja %s dist %.2f alinea %.2f" % [str(ses._caja_mirada), str(ojo_l), str(cen),
		ojo_l.distance_to(cen), (cen - ojo_l).normalized().dot(dir_l)])
	await _foto("est_04_caja")
	var antes: int = _red.inventario.get("huecos", []).filter(func(h): return h != null).size()
	await _toque(KEY_E)
	var abierta := await _espera(func(): return est._cajas[str(caja["id"])]["abierta"], 3.0)
	comprueba("[E] la registra", abierta)
	# Lo de dentro se abre al lado de la mochila para elegir (MochilaGlobal).
	var mg: Node = _main.get_node_or_null("MochilaGlobal")
	var con_bolsa := await _espera(func(): return mg != null and mg.bolsa.visible and not mg.bolsa._cosas.is_empty(), 3.0)
	comprueba("y su botin se abre al lado de la mochila", con_bolsa)
	await _foto("est_05_caja_abierta")
	if con_bolsa:
		_red.send_estacion_bolsa(mg.bolsa.bolsa_id)
	await _espera(func(): return mg == null or not mg.panel.visible, 3.0)
	var despues: int = _red.inventario.get("huecos", []).filter(func(h): return h != null).size()
	comprueba("«Cogerlo todo» lo mete en la mochila", despues > antes, "%d -> %d huecos ocupados" % [antes, despues])
	comprueba("  y el panel se cierra solo", mg == null or not mg.panel.visible)
	await _dura(0.3)

	await _toque(KEY_TAB)
	await _dura(0.6)
	comprueba("[TAB] abre la mochila", ses.panel.visible)
	await _foto("est_06_mochila")
	await _toque(KEY_TAB)
	await _dura(0.3)
	comprueba("y [TAB] la cierra", not ses.panel.visible)

	# --- Volver a la nave ---
	var sal: Vector3 = est.punto_salida()
	await _planta(ses, sal + Vector3(0, 0.1, 1.2), sal + Vector3(0, 0, -3))
	comprueba("junto a la compuerta sale el aviso de volver", ses._en_salida)
	await _foto("est_07_compuerta")
	await _toque(KEY_E)
	var fuera := await _espera(func(): return _main.estacion_sesion == null, 4.0)
	comprueba("[E] en la compuerta vuelve a la nave", fuera)
	await _dura(1.0)
	var cam = get_root().get_camera_3d()
	comprueba("con la camara de vuelo otra vez", cam == _main.camera)
	await _foto("est_08_de_vuelta")
	_fin()
