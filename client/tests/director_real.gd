extends SceneTree

# EL MODO DIRECTOR EN EL JUEGO DE VERDAD
#
#     NAVES_ADMINS=PilotoCarga CIUDAD=1 SCRIPT=director_real VENTANA=1 node server/tests/carga_cliente_real.js
#
# Entra como PilotoCarga (admin) sobre la ciudad, abre el modo foto y, como
# haria un admin, monta una animatica de dos planos: una orbita alrededor de
# su nave y un plano libre que baja desde lo alto hacia ella. La reproduce a
# pasos fijos de 1/30 s guardando cada fotograma (un adelanto del render de la
# fase 4) en _capturas_director/; con ffmpeg en el PATH, ademas, el video.

const SALIDA := "res://../_capturas_director/planos"
const FPS := 30


func _initialize() -> void:
	get_root().size = Vector2i(1280, 720)
	_arranca.call_deferred()


func _espera(s: float) -> void:
	await create_timer(s).timeout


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
	print(("OK" if dir != null else "MAL"), " hay director")
	foto._entra()
	await _espera(1.0)
	print(("OK" if ModoFoto.activo and dir.es_admin() else "MAL"), " modo foto con director")

	# Los planos: una orbita alrededor de la nave y una bajada libre desde lo alto.
	var nave: Node3D = main.local_ship_node
	dir._refresca_objetivos()
	var cam: Camera3D = foto.camara()
	var m0: Transform3D = dir.marco({"tipo": "orbita", "objetivo": "yo"})
	foto.pon_camara(Transform3D(Basis.IDENTITY, m0 * Vector3(30, 14, 62)), 50.0, {})
	dir.nuevo_plano("orbita")
	var orb: Dictionary = dir.plano_actual()
	orb["orbita"]["vueltas"] = 5.0
	orb["orbita"]["mira_alto"] = 2.0
	orb["duracion"] = 6.0
	dir.nuevo_plano("libre")
	var arriba: Vector3 = foto.vertical_en(nave.global_position)
	var lado := arriba.cross(Vector3.RIGHT if absf(arriba.x) < 0.9 else Vector3.FORWARD).normalized()
	var fondo := arriba.cross(lado).normalized()
	var sitios := [
		nave.global_position + arriba * 160.0 + fondo * 220.0 + lado * 60.0,
		nave.global_position + arriba * 60.0 + fondo * 90.0 + lado * 30.0,
		nave.global_position + arriba * 14.0 + fondo * 45.0 + lado * 14.0,
	]
	var fovs := [65.0, 55.0, 45.0]
	for k in range(3):
		var xf := Transform3D(Basis.IDENTITY, sitios[k]).looking_at(nave.global_position, arriba)
		foto.pon_camara(xf, fovs[k], {})
		dir.marca_punto()
	var libre: Dictionary = dir.plano_actual()
	libre["suave"] = true
	print(("OK" if (dir.animatica["planos"] as Array).size() == 2 else "MAL"), " animatica de dos planos (%.1f s)" % load("res://scripts/AnimaticaCurva.gd").duracion_total(dir.animatica))
	dir._nombre.text = "prueba_real"
	dir.guarda()

	# Rodar: un fotograma de la animatica por cada fotograma dibujado.
	var carpeta := ProjectSettings.globalize_path(SALIDA)
	DirAccess.make_dir_recursive_absolute(carpeta)
	for f in DirAccess.get_files_at(carpeta):
		DirAccess.remove_absolute(carpeta + "/" + f)
	dir.paso_fijo = 1.0 / FPS
	dir.reproduce_todo()
	var n := 0
	while dir.pilotando() and n < 2000:
		await RenderingServer.frame_post_draw
		# El fotograma de despues de parar ya trae el panel: no es del video.
		if not dir.pilotando():
			break
		get_root().get_texture().get_image().save_png("%s/f_%04d.png" % [carpeta, n])
		n += 1
	print(("OK" if n > 200 else "MAL"), " %d fotogramas rodados (%.1f s a %d fps)" % [n, n / float(FPS), FPS])
	print(("OK" if cam.global_position.distance_to(sitios[2]) < 1.0 else "MAL"), " acaba en el ultimo punto")
	var ultimo := Image.load_from_file("%s/f_%04d.png" % [carpeta, n - 1])
	var sucio := false
	# Nada encima de la imagen: el rincon del contador y la franja del aviso, sin texto blanco.
	for y in range(8, 30):
		for x in range(8, 160):
			var c := ultimo.get_pixel(x, y)
			if c.r > 0.97 and c.g > 0.97 and c.b > 0.97 and absf(c.r - ultimo.get_pixel(x, y + 30).r) > 0.3:
				sucio = true
	print(("OK" if not sucio else "MAL"), " la imagen sale limpia (sin contador)")

	var salida := []
	var cod := OS.execute("ffmpeg", ["-y", "-loglevel", "error", "-framerate", str(FPS), "-i", carpeta + "/f_%04d.png",
		"-c:v", "libx264", "-pix_fmt", "yuv420p", "-crf", "20", carpeta + "/animatica_prueba.mp4"], salida, true)
	print(("OK" if cod == 0 else "MAL"), " video: ", carpeta + "/animatica_prueba.mp4")
	foto._sale()
	quit(0)
