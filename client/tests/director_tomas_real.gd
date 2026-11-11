extends SceneTree

# TOMAS DE ACTORES EN EL JUEGO DE VERDAD (fase 2 del modo director)
#
#     NAVES_ADMINS=PilotoCarga CIUDAD=1 SCRIPT=director_tomas_real VENTANA=1 node server/tests/carga_cliente_real.js
#     (MAX_FPS=25: con el juego a 25 fps)
#
# Como un admin: graba con Ctrl+Mayus+R unos segundos volando su nave de
# verdad (W y un poco de giro), entra en el modo foto y monta dos planos
# sobre la COPIA grabada: una orbita que la sigue y un plano libre que la ve
# pasar. Mientras tanto la nave de verdad se queda donde acabo. Lo rueda a
# pasos fijos de 1/30 s y, con ffmpeg, saca el video en _capturas_director/.

const SALIDA := "res://../_capturas_director/tomas"
const FPS := 30


func _initialize() -> void:
	get_root().size = Vector2i(1280, 720)
	# MAX_FPS=25: grabar como en un equipo que va justo (los tirones de la toma salian ahi).
	if OS.get_environment("MAX_FPS") != "":
		Engine.max_fps = int(OS.get_environment("MAX_FPS"))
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
	print(("OK" if bool(red.get("es_admin")) else "MAL"), " el servidor dice que es admin")
	var foto: Node = main.get_node("ModoFoto")
	var dir: Node = foto.director
	var nave: Node3D = main.local_ship_node
	dir.animatica = load("res://scripts/AnimaticaCurva.gd").nueva("toma_real")
	dir._nombre.text = "toma_real"
	dir.con_otros = false

	# Grabar volando: Ctrl+Mayus+R, W unos segundos con algo de giro, y parar.
	_tecla(KEY_R, true, true, true)
	await process_frame
	_tecla(KEY_R, false, true, true)
	await _espera(0.2)
	print(("OK" if dir.tomas.grabando() else "MAL"), " graba con Ctrl+Mayús+R")
	var inicio := nave.global_position
	var t_ini: float = dir.tomas._t
	var piv0: Node3D = nave.get("visual_pivot")
	var incl_ini := rad_to_deg(piv0.global_basis.y.angle_to(foto.vertical_en(nave.global_position))) if piv0 else -1.0
	var cab_ini := rad_to_deg(asin(clampf(piv0.global_basis.z.normalized().dot(foto.vertical_en(nave.global_position)), -1.0, 1.0))) if piv0 else 0.0
	_tecla(KEY_W, true)
	await _espera(3.0)
	_tecla(KEY_D, true)
	await _espera(2.0)
	_tecla(KEY_D, false)
	await _espera(3.0)
	_tecla(KEY_W, false)
	await _espera(1.0)
	_tecla(KEY_R, true, true, true)
	await process_frame
	_tecla(KEY_R, false, true, true)
	await _espera(0.3)
	var tm: Array = dir.animatica.get("tomas", [])
	var recorrido := nave.global_position.distance_to(inicio)
	print(("OK" if tm.size() == 1 and (tm[0]["actores"] as Dictionary).has("yo_nave") else "MAL"),
		" toma grabada (%d muestras, la nave recorrio %.0f m)" % [(tm[0]["actores"]["yo_nave"]["muestras"] as Array).size() if tm.size() == 1 else 0, recorrido])

	# Al modo foto: la escena a los 0 s, la copia donde empezo.
	_tecla(KEY_P, true, true)
	await process_frame
	_tecla(KEY_P, false, true)
	await _espera(0.8)
	dir.pon_escena(0.0)
	var copia: Node3D = dir.tomas.copia_de(0, "yo_nave")
	print(("OK" if copia != null and copia.global_position.distance_to(inicio) < 5.0 else "MAL"), " la copia esta donde empezo la toma (%s m)" % (str(copia.global_position.distance_to(inicio)) if copia else "sin copia"))
	print(("OK" if not nave.visible else "MAL"), " la nave de verdad se esconde")
	# La actitud (VisualPivot): al final de la toma la copia se inclina como la nave de verdad,
	# que sigue quieta donde acabo. 25/10: en el render salia de morro.
	var dur0: float = load("res://scripts/AnimaticaCurva.gd").duracion_toma(tm[0])
	dir.pon_escena(dur0)
	var piv_v: Node3D = nave.get("visual_pivot")
	var piv_c := copia.get_node_or_null("VisualPivot") as Node3D if copia else null
	var arriba_v: Vector3 = foto.vertical_en(nave.global_position)
	if piv_v and piv_c:
		var err := rad_to_deg(Quaternion(piv_c.global_basis.orthonormalized()).angle_to(Quaternion(piv_v.global_basis.orthonormalized())))
		print(("OK" if err < 5.0 else "MAL"), " la copia se inclina como la nave de verdad (%.1f grados; la de verdad, %.1f de la vertical, la copia %.1f)" % [err,
			rad_to_deg(piv_v.global_basis.y.angle_to(arriba_v)), rad_to_deg(piv_c.global_basis.y.angle_to(arriba_v))])
	else:
		print("MAL sin VisualPivot en la nave o en la copia")
	dir.pon_escena(t_ini)
	if piv_c:
		var a_v: Vector3 = foto.vertical_en(copia.global_position)
		var incl_c := rad_to_deg(piv_c.global_basis.y.angle_to(a_v))
		var cab_c := rad_to_deg(asin(clampf(piv_c.global_basis.z.normalized().dot(a_v), -1.0, 1.0)))
		print(("OK" if absf(incl_c - incl_ini) < 3.0 and absf(cab_c - cab_ini) < 3.0 else "MAL"),
			" al empezar la toma, igual de inclinada (de verdad %.1f grados y morro %.1f; copia %.1f y %.1f)" % [incl_ini, cab_ini, incl_c, cab_c])

	# Plano 1: orbita que sigue a la copia. Plano 2: libre, viendola pasar.
	dir._refresca_objetivos()
	for i in range(dir._objetivo.item_count):
		if str(dir._objetivo.get_item_metadata(i)) == "toma:0:yo_nave":
			dir._objetivo.select(i)
	var dur: float = load("res://scripts/AnimaticaCurva.gd").duracion_toma(tm[0])
	var m0: Transform3D = dir.marco({"tipo": "orbita", "objetivo": "toma:0:yo_nave"})
	foto.pon_camara(Transform3D(Basis.IDENTITY, m0 * Vector3(35, 12, 70)), 50.0, {})
	dir.nuevo_plano("orbita")
	var orb: Dictionary = dir.plano_actual()
	orb["orbita"]["vueltas"] = 4.0
	orb["orbita"]["mira_alto"] = 2.0
	orb["duracion"] = dur * 0.5
	dir.nuevo_plano("libre")
	# Una camara fija junto a la mitad del recorrido, mirando por donde pasa, y un
	# pequeño paneo hacia donde acaba.
	var t_med: float = dur * 0.5
	dir.pon_escena(t_med)
	var pm: Vector3 = copia.global_position
	dir.pon_escena(dur)
	var pf: Vector3 = copia.global_position
	var arriba: Vector3 = foto.vertical_en(pm)
	var lado := (pf - pm).cross(arriba).normalized()
	if lado.length() < 0.5:
		lado = arriba.cross(Vector3.RIGHT).normalized()
	var sitio := pm + lado * 70.0 + arriba * 15.0
	dir.pon_escena(t_med)
	foto.pon_camara(Transform3D(Basis.IDENTITY, sitio).looking_at(pm, arriba), 50.0, {})
	dir.marca_punto()
	dir.pon_escena(dur)
	foto.pon_camara(Transform3D(Basis.IDENTITY, sitio + arriba * 3.0).looking_at(pf, arriba), 45.0, {})
	dir.marca_punto()
	var libre: Dictionary = dir.plano_actual()
	print(("OK" if (libre["puntos"] as Array).size() == 2 and absf(float(libre["puntos"][1]["t"]) - (dur - t_med)) < 0.1 else "MAL"),
		" los puntos del plano libre toman el instante de la escena")
	dir.guarda()

	var carpeta := ProjectSettings.globalize_path(SALIDA)
	DirAccess.make_dir_recursive_absolute(carpeta)
	for f in DirAccess.get_files_at(carpeta):
		DirAccess.remove_absolute(carpeta + "/" + f)
	dir.paso_fijo = 1.0 / FPS
	dir.reproduce_todo()
	var n := 0
	var lejos := 0.0
	while dir.pilotando() and n < 3000:
		await RenderingServer.frame_post_draw
		# El fotograma de despues de parar ya trae el panel: no es del video.
		if not dir.pilotando():
			break
		get_root().get_texture().get_image().save_png("%s/f_%04d.png" % [carpeta, n])
		if dir._modo == "todo" and int(load("res://scripts/AnimaticaCurva.gd").plano_en(dir.animatica, dir._t)["i"]) == 0:
			lejos = maxf(lejos, absf(foto.camara().global_position.distance_to(copia.global_position) - Vector2(35, 70).length()) )
		n += 1
	print(("OK" if n > 100 else "MAL"), " %d fotogramas rodados (%.1f s)" % [n, n / float(FPS)])
	print(("OK" if lejos < 20.0 else "MAL"), " la orbita acompaña a la copia (%.1f m de desvio)" % lejos)
	var salida := []
	var cod := OS.execute("ffmpeg", ["-y", "-loglevel", "error", "-framerate", str(FPS), "-i", carpeta + "/f_%04d.png",
		"-vf", "scale=960:-2", "-c:v", "libx264", "-pix_fmt", "yuv420p", "-crf", "24", carpeta + "/toma_movil.mp4"], salida, true)
	print(("OK" if cod == 0 else "MAL"), " video: ", carpeta + "/toma_movil.mp4")
	foto._sale()
	print(("OK" if nave.visible else "MAL"), " al salir, la nave de verdad vuelve a verse")
	quit(0)
