extends SceneTree

# EL MAPA GALACTICO Y EL SALTO EN EL JUEGO REAL (lado cliente)
#
#     VENTANA=1 FOTOS=<dir> node server/tests/galaxia_cliente_real.js
#
# Main.tscn de verdad contra el servidor:
#   - [F4] -una pulsacion de verdad, no una llamada- abre el mapa, que llega
#     del servidor centrado en el sistema de inicio y con estrellas generadas;
#   - se elige el destino que pasa el lanzador (al alcance, con gigante
#     gaseoso) y [Fijar rumbo]: el motor carga y el mapa se cierra solo;
#   - cargado, [K] (el lanzador quita el cono y la velocidad minima: aqui no
#     se vuela; el ritual entero lo prueba salto_palanca_juego_real.gd) y el
#     piloto esta en el sistema generado, con sus planetas montados: el gaseoso con su shader
#     de bandas y sin parche de superficie ni capa de nubes, los demas con el
#     de biomas y su perfil;
#   - fotos (con FOTOS): el mapa, la cuenta atras, y cada planeta del sistema
#     nuevo desde lejos, juntas en galaxia.png.

const MANDOS := preload("res://tests/_a_los_mandos.gd")

var fallos := 0
var _red: Node
var _main: Node
var _dir := ""
var _fotos: Array = []


func comprueba(n: String, c: bool, d: String = "") -> void:
	if not c:
		fallos += 1
	print("  ", "OK  " if c else "MAL ", " ", n, "   ", d)


func _initialize() -> void:
	Engine.max_fps = 60
	create_timer(300.0).timeout.connect(func():
		print("  MAL  el banco no termino en 300 s")
		quit(1))
	_dir = OS.get_environment("FOTOS")
	if _dir != "":
		DirAccess.make_dir_recursive_absolute(_dir)
	_arranca.call_deferred()


func _espera(cond: Callable, seg: float) -> bool:
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < seg * 1000.0:
		if cond.call():
			return true
		await process_frame
	return cond.call()


func _fotogramas(n: int) -> void:
	for i in range(n):
		await process_frame


func _foto(nombre: String, rotulo: String) -> void:
	if _dir == "":
		return
	await _fotogramas(4)
	var ruta := _dir.path_join(nombre + ".png")
	get_root().get_texture().get_image().save_png(ruta)
	_fotos.append([ruta, rotulo])


func _fin() -> void:
	print("")
	print("TODO CORRECTO" if fallos == 0 else "%d FALLOS" % fallos)
	await _cierra_ordenado()
	quit(0 if fallos == 0 else 1)


# Salir con Main montado y el parche de un planeta construyendose en otro
# hilo hacia que Godot reventara al cerrar (0xC0000005) sin ventana, despues
# de TODO CORRECTO: el banco pasaba y el proceso fallaba. Se espera a que no
# quede ninguna tarea de superficie y se libera Main antes de salir.
func _cierra_ordenado() -> void:
	if _main == null or not is_instance_valid(_main):
		return
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 15000:
		var ocupado := false
		for n in _main.active_ships.values():
			if not is_instance_valid(n):
				continue
			var su = n.get("planet_surface")
			if su != null and is_instance_valid(su) and (su._build_task != -1 or su._sembrado_task != -1 or su._pasto_task != -1):
				ocupado = true
		if not ocupado:
			break
		await process_frame
	var interior: Node = _main.get("current_hangar_node")
	if interior != null and is_instance_valid(interior):
		interior.queue_free()
	_main.queue_free()
	for i in range(10):
		await process_frame


func _pulsa(tecla: Key) -> void:
	for pulsado in [true, false]:
		var ev := InputEventKey.new()
		ev.keycode = tecla
		ev.physical_keycode = tecla
		ev.pressed = pulsado
		Input.parse_input_event(ev)
		await process_frame


func _arranca() -> void:
	var destino := OS.get_environment("DESTINO")
	_red = get_root().get_node("NetworkManager")
	_main = (load("res://scenes/Main.tscn") as PackedScene).instantiate()
	get_root().add_child(_main)
	await _fotogramas(30)
	if not _red.is_connected_to_host:
		_red.socket.connect_to_url(_red.server_url)
	comprueba("conecta", await _espera(func(): return _red.is_connected_to_host, 20.0))
	_red.send_json({"type": "c_auth", "name": OS.get_environment("PILOTO"), "password": "BancoIFCS123"})
	comprueba("entra en la nave", await _espera(func(): return _main.get("local_ship_node") != null, 25.0))
	await _fotogramas(60)
	# El piloto arranca de pie DENTRO de su nave, que queda aparcada: el
	# servidor no deja saltar sin nadie a los mandos. Se sienta como un
	# jugador: ante el asiento y [E] (tests/_a_los_mandos.gd). Mandar solo
	# c_board dejaba el interior montado con el piloto sentado -un estado
	# imposible jugando- y, tras el salto, mirando la nave que el cambio de
	# sistema libera: un error por fotograma.
	comprueba("a los mandos, como un jugador", await MANDOS.sienta(self, _main))
	comprueba("el interior se cierra al sentarse", _main.get("current_hangar_node") == null)
	comprueba("se sienta a los mandos", await _espera(func(): return not bool(_main.local_ship_node.get("is_parked")), 10.0))
	var mapa: Node = _main.get("mapa_galactico")
	comprueba("MainManager monta el mapa", mapa != null)
	comprueba("el lanzador da un destino con gaseoso", destino != "", destino)
	if mapa == null or destino == "":
		await _fin()
		return

	print("--- [F4] abre el mapa ---")
	await _pulsa(KEY_F4)
	comprueba("se abre con F4", mapa.abierto)
	comprueba("llega el mapa del servidor", await _espera(func(): return not mapa._datos.is_empty(), 10.0))
	var datos: Dictionary = mapa._datos
	comprueba("centrado en el sistema de inicio", str(datos.get("centro", "")) == "G0_0", str(datos.get("centro", "")))
	comprueba("con estrellas generadas", (datos.get("estrellas", []) as Array).any(func(e): return not bool(e["nucleo"])))
	var e_dest: Dictionary = mapa._estrella(destino)
	comprueba("el destino esta en el mapa y al alcance", not e_dest.is_empty()
		and float(e_dest["distancia"]) <= float(datos["rango"]), str(e_dest.get("distancia", "?")))

	# Elegirlo como lo haria el raton: un clic en su punto del dibujo.
	await _fotogramas(5)
	var dib: Control = mapa._dibujo
	var px: Vector2 = dib.size * 0.5 + (Vector2(float(e_dest["x"]), float(e_dest["y"])) - dib.centro) * dib.escala * Vector2(1, -1)
	var clic := InputEventMouseButton.new()
	clic.button_index = MOUSE_BUTTON_LEFT
	clic.pressed = true
	clic.position = px
	dib._gui_input(clic)
	comprueba("un clic en su punto lo elige", mapa._elegida == destino, mapa._elegida)
	comprueba("[Fijar rumbo] esta disponible", not mapa._boton.disabled and mapa._boton.text == "Fijar rumbo", mapa._boton.text)
	await _foto("1_mapa", "Mapa galáctico [F4]")

	print("--- El salto ---")
	mapa._boton.emit_signal("pressed")
	var carga_ok := await _espera(func(): return not mapa._carga.is_empty(), 5.0)
	var nave: Node = _main.local_ship_node
	comprueba("el servidor carga el salto", carga_ok, "aviso '%s'; posada=%s aparcada=%s atmosfera=%s a_pie=%s" % [
		mapa._aviso.text, nave.get("is_landed"), nave.get("is_parked"), nave.get("is_in_atmosphere"), nave.get("is_on_foot")])
	if not carga_ok:
		await _fin()
		return
	var motor: Node = _main.get("motor_salto")
	comprueba("la cuenta atras sale abajo", motor._hud.visible and motor._hud.text.begins_with("MOTOR DE SALTO"), motor._hud.text)
	comprueba("y el boton pasa a cancelar", mapa._boton.text.begins_with("Cancelar"))
	comprueba("el mapa se cierra solo para volar", await _espera(func(): return not mapa.abierto, 5.0))
	await _fotogramas(30)
	await _foto("2_carga", "Cargando el salto")
	comprueba("el motor queda listo", await _espera(func(): return motor.fase == "listo", 15.0), motor.fase)
	await _pulsa(KEY_K)
	var llega := await _espera(func(): return _red.current_system_id == destino, 15.0)
	comprueba("llega al sistema generado", llega, _red.current_system_name)
	comprueba("el ritual termina", await _espera(func(): return motor.fase == "", 15.0), motor.fase)
	comprueba("la linea de abajo desaparece", await _espera(func(): return not motor._hud.visible, 6.0))
	# Lo que vive fuera de Main y mira la nave (el interior caminable) no puede
	# quedarse apuntando a una nave liberada: el salto no la sustituye.
	await _fotogramas(30)
	# El cambio de sistema recrea la nave del jugador (como con las puertas):
	# lo que tiene que cumplirse es que haya una y que la camara la siga.
	var nave_ahora: Node = _main.local_ship_node
	var camara: Node = _main.get("camera")
	comprueba("tras el salto hay nave del jugador y la camara la sigue", is_instance_valid(nave_ahora)
		and (camara == null or camara.get("target_node") == nave_ahora))
	var hangar: Node = _main.get("current_hangar_node")
	comprueba("el interior apunta a una nave viva", hangar == null or not is_instance_valid(hangar)
		or is_instance_valid(hangar.get("ship_node")))

	print("--- Los planetas del sistema nuevo ---")
	var planetas: Array = []
	await _espera(func():
		planetas = _main.active_ships.values().filter(func(n): return is_instance_valid(n) \
			and str(n.get("entity_type")) == "planet" and n.is_entity_configured)
		return planetas.size() > 0, 20.0)
	await _fotogramas(30)
	planetas = _main.active_ships.values().filter(func(n): return is_instance_valid(n) and str(n.get("entity_type")) == "planet")
	comprueba("sus planetas estan montados", planetas.size() > 0 and planetas.all(func(n): return n.is_entity_configured),
		"%d planetas" % planetas.size())
	var gid := OS.get_environment("GIGANTE_ID")
	if gid != "":
		await _gigante(planetas, gid)
		await _fin()
		return
	var gas: Array = planetas.filter(func(n): return n.es_gaseoso())
	comprueba("hay un gigante gaseoso", gas.size() > 0)
	for g in gas:
		var cuerpo: MeshInstance3D = null
		for h in g.visual_pivot.get_node("PlanetMesh").get_children():
			if h is MeshInstance3D and h.name != "Atmosphere" and h.name != "Clouds":
				cuerpo = h
		var sh := (cuerpo.material_override as ShaderMaterial).shader.resource_path if cuerpo else ""
		comprueba("el gaseoso con su shader de bandas", sh.ends_with("planet_gas.gdshader"), sh)
		comprueba("sin capa de nubes aparte", g.visual_pivot.get_node_or_null("PlanetMesh/Clouds") == null)
		comprueba("ni parche de superficie", g.planet_surface == null)
		comprueba("su esfera en la capa de nubes del servidor", cuerpo != null and absf((cuerpo.mesh as SphereMesh).radius - g.radio_gas(g.planet_radius)) < 0.01)
	for p in planetas.filter(func(n): return not n.es_gaseoso()):
		comprueba("%s: con suelo, perfil y parche" % str(p.player_id), not p.perfil.is_empty() and p.planet_surface != null)

	if _dir != "":
		var cam := Camera3D.new()
		cam.fov = 60.0
		cam.far = 400000.0
		_main.add_child(cam)
		cam.make_current()
		var al_sol := Vector3(0.384, 0.574, 0.723)
		var star := _main.get_node_or_null("StarLight") as DirectionalLight3D
		if star:
			al_sol = star.global_transform.basis.z.normalized()
		for p in planetas:
			var R: float = p.planet_radius
			var d := (al_sol + Vector3(0.0, 0.25, 0.0)).normalized()
			cam.look_at_from_position(p.global_position + d * R * 3.0, p.global_position, Vector3.UP)
			await _fotogramas(60)
			var etiqueta: String = ("Gigante gaseoso" if p.es_gaseoso() else str(p.perfil.get("familia", "")) + " / " + str(p.perfil.get("variante", "")))
			await _foto("3_" + str(p.player_id), etiqueta)
		await _hoja()
	await _fin()


# GIGANTE_ID: el sistema tiene un planeta gigante (generacion 2). Se comprueba
# que llega con su radio, que la nave aparece fuera de su atmosfera (la misma
# cota con tope que ShipController.capa) y se fotografia desde la llegada (la
# camara del juego, sin tocar) y desde la orbita.
func _gigante(planetas: Array, gid: String) -> void:
	print("--- El planeta gigante ---")
	var radio := float(OS.get_environment("GIGANTE_RADIO"))
	var concha := float(OS.get_environment("GIGANTE_CONCHA"))
	var g: Node = null
	for p in planetas:
		if str(p.player_id) == gid:
			g = p
	comprueba("el gigante esta montado", g != null, gid)
	if g == null:
		return
	comprueba("con el radio de la galaxia", absf(g.planet_radius - radio) < 0.5, "%.0f m" % g.planet_radius)
	comprueba("con suelo, perfil y parche", not g.perfil.is_empty() and g.planet_surface != null)
	var conc: float = g.capa(7000.0 * 1.14)
	comprueba("su atmosfera, la de ShipController.capa", absf(conc - concha) < 0.5, "%.0f m (servidor %.0f)" % [conc, concha])
	var nave: Node3D = _main.local_ship_node
	var dn := nave.global_position.distance_to(g.global_position)
	comprueba("la llegada, fuera de su atmosfera", dn > conc + 3000.0, "%.1f km del centro, techo a %.1f km" % [dn / 1000.0, (conc) / 1000.0])
	var est: Node3D = null
	for n in _main.active_ships.values():
		if is_instance_valid(n) and str(n.get("entity_type")) == "station":
			est = n
	if est != null:
		var de := est.global_position.distance_to(g.global_position)
		comprueba("la estacion, fuera de su atmosfera", de > conc + 3000.0, "%.1f km del centro" % (de / 1000.0))
	if _dir == "":
		return
	var R: float = g.planet_radius
	await _fotogramas(90)
	await _foto("3_llegada", "Al llegar (cámara del juego)")
	var cam := Camera3D.new()
	cam.fov = 60.0
	cam.far = 2000000.0
	_main.add_child(cam)
	cam.make_current()
	var al_sol := Vector3(0.384, 0.574, 0.723)
	var star := _main.get_node_or_null("StarLight") as DirectionalLight3D
	if star:
		al_sol = star.global_transform.basis.z.normalized()
	# Desde la estacion, mirando al planeta (lo que tiene delante quien llega).
	var desde: Vector3 = nave.global_position + (nave.global_position - g.global_position).normalized() * 60.0
	cam.look_at_from_position(desde, g.global_position, Vector3.UP)
	await _fotogramas(60)
	await _foto("4_desde_estacion", "Desde la estación, hacia el gigante (%.0f km)" % (R / 1000.0))
	# Orbita alta, de dia: el disco entero.
	var d := (al_sol + Vector3(0.0, 0.25, 0.0)).normalized()
	cam.look_at_from_position(g.global_position + d * R * 3.0, g.global_position, Vector3.UP)
	await _fotogramas(90)
	await _foto("5_orbita", "Órbita alta: %s / %s, %.0f km" % [str(g.perfil.get("familia", "")), str(g.perfil.get("variante", "")), R / 1000.0])
	# Orbita baja (40 km sobre el suelo), mirando al horizonte.
	var h: Vector3 = g.global_position + d * (R + 40000.0)
	var lado: Vector3 = d.cross(Vector3.UP).normalized()
	cam.look_at_from_position(h, h + lado * 100000.0 - d * 75000.0, d)
	await _fotogramas(90)
	await _foto("6_orbita_baja", "Órbita baja, 40 km sobre el suelo")
	await _hoja()


func _hoja() -> void:
	var vp := get_root()
	var hangar: Node = _main.get("current_hangar_node")
	if hangar != null and is_instance_valid(hangar):
		hangar.queue_free()
	_main.queue_free()
	await process_frame
	var ancho := 560
	var alto := 315
	var filas := int(ceil(_fotos.size() / 2.0))
	vp.size = Vector2i(24 * 2 + ancho * 2 + 16, filas * (alto + 50) + 20)
	var fondo := ColorRect.new()
	fondo.color = Color(0.06, 0.07, 0.09)
	fondo.size = Vector2(vp.size)
	vp.add_child(fondo)
	for k in range(_fotos.size()):
		var x := 24 + (k % 2) * (ancho + 16)
		var y := 14 + (k / 2) * (alto + 50)
		var et := Label.new()
		et.text = str(_fotos[k][1])
		et.position = Vector2(x, y)
		et.add_theme_font_size_override("font_size", 22)
		fondo.add_child(et)
		var im := Image.load_from_file(str(_fotos[k][0]))
		if im == null:
			continue
		var tr := TextureRect.new()
		tr.texture = ImageTexture.create_from_image(im)
		tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		tr.position = Vector2(x, y + 34)
		tr.size = Vector2(ancho, alto)
		tr.clip_contents = true
		fondo.add_child(tr)
	await _fotogramas(12)
	vp.get_texture().get_image().save_png(_dir.path_join("galaxia.png"))
	print("  hoja ", _dir.path_join("galaxia.png"))
