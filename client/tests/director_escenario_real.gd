extends SceneTree

# ESCENARIO Y MONTAJE EN EL JUEGO DE VERDAD (fase 3 del modo director)
#
#     NAVES_ADMINS=PilotoCarga CIUDAD=1 SCRIPT=director_escenario_real VENTANA=1 node server/tests/carga_cliente_real.js
#
# Como un admin sobre la ciudad: sol bajo de atardecer, algunas nubes, bandas
# de cine 2,39 y sin nombres; dos planos, el primero con fundido desde negro,
# un titulo grande y una voz en off del F5 (si esta arrancado), el segundo una
# orbita a la nave con un rotulo de sitio y fundido a negro. Rueda a pasos
# fijos de 1/30 s y monta el video con la voz en su sitio
# (_capturas_director/escenario/).

const C := preload("res://scripts/AnimaticaCurva.gd")
const SALIDA := "res://../_capturas_director/escenario"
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
	var nave: Node3D = main.local_ship_node
	dir.animatica = C.nueva("escenario_real")
	dir._nombre.text = "escenario_real"
	foto._entra()
	await _espera(1.0)
	var estrella := main.get_node("StarLight") as DirectionalLight3D
	var sol_antes := estrella.global_transform

	# Escenario: atardecer, algunas nubes, bandas, sin nombres.
	var arriba: Vector3 = foto.vertical_en(nave.global_position)
	foto.pon_camara(Transform3D(Basis.IDENTITY, nave.global_position), 60.0, {})
	dir.sol_aqui()
	var esc: Dictionary = dir.animatica["escenario"]
	esc["sol"]["activo"] = true
	esc["sol"]["altura"] = 7.0
	esc["sol"]["rumbo"] = 250.0
	esc["nubes"] = 0.35
	esc["bandas"] = 2.39
	esc["nombres"] = false
	dir.aplica_escenario()
	var al_sol := estrella.global_basis.z.normalized()
	print(("OK" if absf(rad_to_deg(asin(al_sol.dot(arriba))) - 7.0) < 1.0 else "MAL"), " el sol a 7 grados (%.1f°)" % rad_to_deg(asin(al_sol.dot(arriba))))

	# Plano 1: bajada lenta hacia la nave, con titulo y voz.
	var lado := arriba.cross(Vector3.RIGHT if absf(arriba.x) < 0.9 else Vector3.FORWARD).normalized()
	var fondo := arriba.cross(lado).normalized()
	dir.nuevo_plano("libre")
	var sitios := [nave.global_position + arriba * 120.0 + fondo * 200.0 + lado * 50.0,
		nave.global_position + arriba * 25.0 + fondo * 70.0 + lado * 20.0]
	for k in range(2):
		foto.pon_camara(Transform3D(Basis.IDENTITY, sitios[k]).looking_at(nave.global_position, arriba), 55.0 - k * 10.0, {})
		dir.marca_punto()
	var p1: Dictionary = dir.plano_actual()
	p1["puntos"][1]["t"] = 7.0
	p1["suave"] = true
	p1["montaje"]["entra"] = 1.5
	p1["montaje"]["rotulos"] = [{"texto": "NAVES MMO", "desde": 1.0, "hasta": 4.5, "pos": "centro", "tam": 96}]
	var voz_res := [null]
	dir.genera_voz("Más allá de las nubes, hay una ciudad que nunca duerme.", "radio_locutor", 2.0,
		func(ok, motivo): voz_res[0] = [ok, motivo])
	var n_esp := 0
	while voz_res[0] == null and n_esp < 120:
		await _espera(0.5)
		n_esp += 1
	print(("OK" if voz_res[0] != null and bool(voz_res[0][0]) else "MAL"), " voz en off del F5: ", voz_res[0])

	# Plano 2: orbita a la nave, rotulo de sitio y fundido a negro.
	dir._refresca_objetivos()
	var m0: Transform3D = dir.marco({"tipo": "orbita", "objetivo": "yo"})
	foto.pon_camara(Transform3D(Basis.IDENTITY, m0 * Vector3(30, 10, 60)), 50.0, {})
	dir.nuevo_plano("orbita")
	var p2: Dictionary = dir.plano_actual()
	p2["duracion"] = 6.0
	p2["orbita"]["vueltas"] = 3.0
	p2["orbita"]["mira_alto"] = 2.0
	p2["montaje"]["sale"] = 1.5
	p2["montaje"]["rotulos"] = [{"texto": "Jita Prime · Puerto de la ciudad", "desde": 0.5, "hasta": 4.0, "pos": "abajo_izq", "tam": 34}]
	dir.guarda()

	var carpeta := ProjectSettings.globalize_path(SALIDA)
	DirAccess.make_dir_recursive_absolute(carpeta)
	for f in DirAccess.get_files_at(carpeta):
		DirAccess.remove_absolute(carpeta + "/" + f)
	dir.paso_fijo = 1.0 / FPS
	dir.reproduce_todo()
	var n := 0
	var negro_inicio := -1.0
	var titulo_visto := false
	var bandas_ok := true
	while dir.pilotando() and n < 3000:
		await RenderingServer.frame_post_draw
		# El fotograma de despues de parar ya trae el panel: no es del video.
		if not dir.pilotando():
			break
		var img := get_root().get_texture().get_image()
		img.save_png("%s/f_%04d.png" % [carpeta, n])
		if n == 0:
			negro_inicio = img.get_pixel(640, 360).get_luminance()
		if n == 90:
			for l in dir.montaje._rotulos:
				if (l as Label).visible and (l as Label).text == "NAVES MMO":
					titulo_visto = true
		if n % 30 == 5 and img.get_pixel(640, 20).get_luminance() > 0.02:
			bandas_ok = false
		n += 1
	print(("OK" if negro_inicio >= 0.0 and negro_inicio < 0.05 else "MAL"), " empieza en negro (%.3f)" % negro_inicio)
	print(("OK" if titulo_visto else "MAL"), " el titulo sale a los 3 s")
	print(("OK" if bandas_ok else "MAL"), " las bandas de cine tapan arriba en todo el video")
	print(("OK" if n > 300 else "MAL"), " %d fotogramas (%.1f s)" % [n, n / float(FPS)])
	var ultimo := Image.load_from_file("%s/f_%04d.png" % [carpeta, n - 1])
	print(("OK" if ultimo.get_pixel(640, 360).get_luminance() < 0.05 else "MAL"), " acaba en negro")

	# El video, con la voz en su segundo (plano 1 empieza en 0).
	var v: Dictionary = p1["montaje"].get("voz", {})
	var args := ["-y", "-loglevel", "error", "-framerate", str(FPS), "-i", carpeta + "/f_%04d.png"]
	if str(v.get("archivo", "")) != "":
		args += ["-i", ProjectSettings.globalize_path(str(v["archivo"])), "-filter_complex",
			"[1:a]adelay=%d|%d,apad[a]" % [int(float(v["desde"]) * 1000), int(float(v["desde"]) * 1000)], "-map", "0:v", "-map", "[a]", "-shortest",
			"-c:a", "aac", "-b:a", "160k"]
	args += ["-vf", "scale=960:-2", "-c:v", "libx264", "-pix_fmt", "yuv420p", "-crf", "24", carpeta + "/escenario.mp4"]
	var cod := OS.execute("ffmpeg", args, [], true)
	print(("OK" if cod == 0 else "MAL"), " video: ", carpeta + "/escenario.mp4")
	foto._sale()
	print(("OK" if estrella.global_transform.is_equal_approx(sol_antes) else "MAL"), " al salir, el sol vuelve a su sitio")
	quit(0)
