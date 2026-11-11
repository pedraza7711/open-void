extends SceneTree

# EL PLANO «SEGUIR» DEL MODO DIRECTOR EN EL JUEGO DE VERDAD
#
#     NAVES_ADMINS=PilotoCarga CIUDAD=1 SCRIPT=director_seguir_real VENTANA=1 node server/tests/carga_cliente_real.js
#
# Como un admin: graba una toma volando, crea un plano «+ Seguir» y marca dos
# puntos con la camara detras de la nave, en dos instantes de la escena. Al
# reproducirlo la camara debe ir pegada a la nave grabada (la copia), con el
# mismo desfase que se marco. Se prueba con el objetivo que sale elegido de
# serie («Yo») y con la nave de la toma, y se renderiza el de «Yo» (en el
# proceso de rodaje no hay nave propia). Hoja en _capturas_director/seguir/.

const C := preload("res://scripts/AnimaticaCurva.gd")
const DETRAS := Vector3(0, 6, -25)      # en el marco de la nave: +Z es el morro


func _initialize() -> void:
	get_root().size = Vector2i(1280, 720)
	_arranca.call_deferred()


func _espera(s: float) -> void:
	await create_timer(s).timeout


func _tecla(k: Key, pulsada: bool, ctrl := false, mayus := false) -> void:
	var ev := InputEventKey.new()
	ev.keycode = k
	ev.physical_keycode = k
	ev.pressed = pulsada
	ev.ctrl_pressed = ctrl
	ev.shift_pressed = mayus
	Input.parse_input_event(ev)


func _pulsa(k: Key, ctrl := false, mayus := false) -> void:
	_tecla(k, true, ctrl, mayus)
	await process_frame
	_tecla(k, false, ctrl, mayus)


func _arranca() -> void:
	var red: Node = get_root().get_node("NetworkManager")
	var main: Node = (load("res://scenes/Main.tscn") as PackedScene).instantiate()
	get_root().add_child(main)
	await _espera(0.5)
	if not red.is_connected_to_host:
		red.socket.connect_to_url(red.server_url)
	var t0 := Time.get_ticks_msec()
	while not red.is_connected_to_host and Time.get_ticks_msec() - t0 < 20000:
		await process_frame
	red.send_json({"type": "c_auth", "name": "PilotoCarga", "password": "BancoIFCS123"})
	await _espera(25.0)
	if not bool(red.get("es_admin")) and red.has_method("send_editor"):
		red.send_editor("soy_admin")
		await _espera(2.0)
	print(("OK" if bool(red.get("es_admin")) else "MAL"), " es admin")
	var foto: Node = main.get_node("ModoFoto")
	var dir: Node = foto.director
	dir.animatica = C.nueva("seguir_real")
	dir._nombre.text = "seguir_real"
	dir.con_otros = false

	await _pulsa(KEY_R, true, true)
	_tecla(KEY_W, true)
	await _espera(2.5)
	_tecla(KEY_A, true)
	await _espera(2.0)
	_tecla(KEY_A, false)
	await _espera(1.5)
	_tecla(KEY_W, false)
	await _espera(0.5)
	await _pulsa(KEY_R, true, true)
	await _espera(0.3)
	var tm: Array = dir.animatica.get("tomas", [])
	print(("OK" if tm.size() == 1 else "MAL"), " toma grabada")
	var dur := C.duracion_toma(tm[0])

	await _pulsa(KEY_P, true)
	await _espera(0.8)
	for objetivo in ["toma:0:yo_nave", "yo"]:
		# Un plano solo: que empiece en el segundo 0, cuando la toma corre.
		while not (dir.animatica["planos"] as Array).is_empty():
			dir.plano_i = 0
			dir.borra_plano()
		await _prueba(foto, dir, objetivo, dur)
	# Como lo hace un admin sin leer el manual: «+ Seguir» con lo que salga elegido y [G], sin marcar puntos.
	while not (dir.animatica["planos"] as Array).is_empty():
		dir.plano_i = 0
		dir.borra_plano()
	await _sin_puntos(foto, dir, dur)
	foto._sale()

	# Y en el render (otro proceso, sin nave propia): el plano «Yo» no debe pararse.
	print("--- Render del plano sin puntos ---")
	dir._render_fps = 30
	dir._render_res = OS.get_environment("RENDER_RES") if OS.get_environment("RENDER_RES") != "" else "640x360"
	var t_r := Time.get_ticks_msec()
	dir.renderiza()
	await _espera(1.0)
	while (dir.render.rodando() or dir.render.is_processing()) and Time.get_ticks_msec() - t_r < 600000:
		await _espera(1.0)
	var mp4: String = dir.render.mp4
	print(("OK" if mp4 != "" and FileAccess.file_exists(mp4) else "MAL"), " video del render: ", mp4)
	if mp4 != "":
		var sal := ProjectSettings.globalize_path("res://../_capturas_director/seguir")
		DirAccess.make_dir_recursive_absolute(sal)
		OS.execute("ffmpeg", ["-y", "-loglevel", "error", "-i", mp4, "-vf", "fps=1,scale=320:-2,tile=4x2", "-frames:v", "1",
			sal + "/render_yo.png"], [], true)
		print("  hoja en ", sal + "/render_yo.png")
	quit(0)


func _prueba(foto: Node, dir: Node, objetivo: String, dur: float) -> void:
	print("--- Seguir con el objetivo «%s» ---" % objetivo)
	dir._refresca_objetivos()
	for i in range(dir._objetivo.item_count):
		if str(dir._objetivo.get_item_metadata(i)) == objetivo:
			dir._objetivo.select(i)
	dir.nuevo_plano("seguir")
	var p: Dictionary = dir.plano_actual()
	print("  plano creado con objetivo «%s»" % str(p.get("objetivo")))
	var copia: Node3D = dir.tomas.copia_de(0, "yo_nave")
	# Dos puntos detras de la copia, como haria el admin moviendo la camara hasta ella.
	for t in [0.0, dur]:
		dir.pon_escena(dir.inicio_plano(dir.plano_i) + t)
		await process_frame
		var arriba: Vector3 = foto.vertical_en(copia.global_position)
		var mc := Transform3D(copia.global_basis.orthonormalized(), copia.global_position)
		var sitio: Vector3 = mc * DETRAS
		foto.pon_camara(Transform3D(Basis.IDENTITY, sitio).looking_at(copia.global_position, arriba), 60.0, {})
		foto.toma_mando_desde_camara()
		await _pulsa(KEY_F)
		await _espera(0.2)
	print("  %d puntos: %s" % [(p["puntos"] as Array).size(), ", ".join((p["puntos"] as Array).map(func(x): return "%.1f s" % float(x["t"])))])
	# Reproducir el plano ([G]) y medir donde va la camara respecto a la copia.
	dir.paso_fijo = 1.0 / 30.0
	await _pulsa(KEY_G)
	var peor := 0.0
	var n := 0
	var recorrido := 0.0
	var antes := copia.global_position
	while dir.pilotando() and n < 2000:
		await process_frame
		if not dir.pilotando():
			break
		var mc := Transform3D(copia.global_basis.orthonormalized(), copia.global_position)
		var esperado: Vector3 = mc * DETRAS
		peor = maxf(peor, foto.camara().global_position.distance_to(esperado))
		recorrido += copia.global_position.distance_to(antes)
		antes = copia.global_position
		n += 1
	print("  la copia recorre %.0f m en %d fotogramas" % [recorrido, n])
	print(("OK" if n > 30 and peor < 5.0 else "MAL"), " la camara va pegada a la nave grabada (peor desvio %.1f m)" % peor)


# Rueda el plano elegido con [G] y mide, en cada fotograma, donde va la camara respecto a la
# copia con la vertical del sitio: [peor desvio de `sitio` (m), horizonte torcido (grados),
# metros que recorre la copia, fotogramas]. `sitio`: donde deberia ir, en el marco nivelado.
func _rueda(foto: Node, dir: Node, sitio: Vector3) -> Array:
	var copia: Node3D = dir.tomas.copia_de(0, "yo_nave")
	dir.paso_fijo = 1.0 / 30.0
	await _pulsa(KEY_G)
	var peor := 0.0
	var torcido := 0.0
	var n := 0
	var recorrido := 0.0
	var antes := copia.global_position
	while dir.pilotando() and n < 2000:
		await process_frame
		if not dir.pilotando():
			break
		var cam: Camera3D = foto.camara()
		var arriba: Vector3 = foto.vertical_en(copia.global_position)
		var fwd := copia.global_basis.z
		fwd = (fwd - arriba * fwd.dot(arriba)).normalized()
		var nivelado := Transform3D(Basis(arriba.cross(fwd).normalized(), arriba, fwd), copia.global_position)
		peor = maxf(peor, cam.global_position.distance_to(nivelado * sitio))
		torcido = maxf(torcido, rad_to_deg(absf(asin(clampf(cam.global_basis.x.normalized().dot(arriba), -1.0, 1.0)))))
		recorrido += copia.global_position.distance_to(antes)
		antes = copia.global_position
		n += 1
	return [peor, torcido, recorrido, n]


func _sin_puntos(foto: Node, dir: Node, dur: float) -> void:
	print("--- Seguir sin puntos («+ Seguir» y [G]) ---")
	dir._objetivo.select(0)
	# Lejos de la nave: el plano nuevo trae la persecucion de serie.
	var copia: Node3D = dir.tomas.copia_de(0, "yo_nave")
	dir.pon_escena(0.0)
	foto.pon_camara(Transform3D(Basis.IDENTITY, copia.global_position + foto.vertical_en(copia.global_position) * 900.0), 60.0, {})
	foto.toma_mando_desde_camara()
	dir.nuevo_plano("seguir")
	var p: Dictionary = dir.plano_actual()
	print(("OK" if absf(C.duracion(p) - dur) < 0.2 else "MAL"), " dura lo que la toma (%.1f s; la toma %.1f s)" % [C.duracion(p), dur])
	print(("OK" if dir._caja_seguir.visible else "MAL"), " el panel enseña los mandos de la persecución")
	var r: Array = await _rueda(foto, dir, C.sitio_seguir(C.seguir_de(p)))
	print("  la copia recorre %.0f m en %d fotogramas" % [r[2], r[3]])
	print(("OK" if r[3] > 30 and r[2] > 20.0 and r[0] < 5.0 else "MAL"), " [G] rueda la persecucion detras de la nave (peor desvio %.1f m)" % r[0])
	print(("OK" if r[1] < 3.0 else "MAL"), " con el horizonte recto aunque la nave se incline (%.1f grados como mucho)" % r[1])

	# Cambiar el lado y la distancia en el panel, como el admin.
	print("--- Elegir el lado en el panel: a su derecha, a 20 m y 4 m de alto ---")
	dir._seg["angulo"].value = 90.0
	dir._seg["distancia"].value = 20.0
	dir._seg["alto"].value = 4.0
	var o := C.seguir_de(p)
	print(("OK" if is_equal_approx(float(o["angulo"]), 90.0) and is_equal_approx(float(o["distancia"]), 20.0) else "MAL"),
		" el plano guarda lo del panel (%s)" % str(o))
	# Al cambiar un numero la camara ya se pone donde va (se ve lo que se elige).
	dir.pon_escena(0.0)
	dir._seg["fov"].value = 55.0
	var arriba: Vector3 = foto.vertical_en(copia.global_position)
	var fwd := copia.global_basis.z
	fwd = (fwd - arriba * fwd.dot(arriba)).normalized()
	var derecha := fwd.cross(arriba).normalized()
	var rel: Vector3 = foto.camara().global_position - copia.global_position
	print(("OK" if rel.dot(derecha) > 15.0 and absf(rel.dot(fwd)) < 3.0 else "MAL"),
		" al cambiarlo, la camara ya se ve a su derecha (%.1f m a la derecha, %.1f por delante)" % [rel.dot(derecha), rel.dot(fwd)])
	r = await _rueda(foto, dir, C.sitio_seguir(C.seguir_de(p)))
	print(("OK" if r[3] > 30 and r[0] < 5.0 else "MAL"), " y [G] la rueda ahi todo el plano (peor desvio %.1f m)" % r[0])
	# Foto del panel.
	dir.pon_escena(dur * 0.5)
	dir._vista_del_plano()
	dir._panel.visible = true
	await _espera(1.5)
	await RenderingServer.frame_post_draw
	var sal := ProjectSettings.globalize_path("res://../_capturas_director/seguir")
	DirAccess.make_dir_recursive_absolute(sal)
	get_root().get_texture().get_image().save_png(sal + "/panel_persecucion.png")
	print("  panel en ", sal + "/panel_persecucion.png")

	# Desde la camara: el admin la pone donde quiere y pulsa el boton.
	print("--- «📷 Desde la cámara» ---")
	dir.pon_escena(0.0)
	var m: Transform3D = dir.marco(p)
	var quiero := Vector3(-12.0, 15.0, 30.0)     # delante, a su derecha y por encima
	foto.pon_camara(Transform3D(Basis.IDENTITY, m * quiero).looking_at(m.origin, arriba), 48.0, {})
	foto.toma_mando_desde_camara()
	dir.seguir_desde_camara()
	print(("OK" if C.sitio_seguir(C.seguir_de(p)).distance_to(quiero) < 0.5 and absf(float(C.seguir_de(p)["fov"]) - 48.0) < 0.5 else "MAL"),
		" toma el sitio y el zum de la cámara (%s)" % str(C.sitio_seguir(C.seguir_de(p))))

	# Sin horizonte recto: la camara va montada en la nave y se inclina con ella.
	dir._seg_nivelado.button_pressed = false
	r = await _rueda(foto, dir, C.sitio_seguir(C.seguir_de(p)))
	print(("OK" if r[1] > 5.0 else "MAL"), " sin «Horizonte recto» se inclina con la nave (%.1f grados)" % r[1])
	dir._seg_nivelado.button_pressed = true
	# Para el render: a su derecha, 20 m.
	p["seguir"] = C.seguir_de(p)
	p["seguir"].merge({"angulo": 90.0, "distancia": 20.0, "alto": 4.0, "fov": 55.0, "mira_delante": 4.0}, true)
	dir._pinta()
