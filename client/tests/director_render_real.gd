extends SceneTree

# EL RENDER A CALIDAD PERFECTA, DE PUNTA A PUNTA (fase 4 del modo director)
#
#     NAVES_ADMINS=PilotoCarga CIUDAD=1 SCRIPT=director_render_real VENTANA=1 node server/tests/carga_cliente_real.js
#
# Como un admin en su partida: graba una toma volando, monta una animatica de
# dos planos (orbita a la copia con titulo y voz del F5 si esta arrancado, y un
# plano libre con fundido a negro), pulsa "Renderizar" y sigue en su partida.
# Se comprueba que:
#   - el render es OTRO proceso, con el grabador de video de Godot, y la
#     partida del admin no se cae ni se expulsa;
#   - acaba con un MP4 que dura lo que la animatica, a sus fps, sin la
#     claqueta, con la voz si la hay, y sin los PNG (borrados).
# Copia el video y unas fotos a _capturas_director/render/.

const C := preload("res://scripts/AnimaticaCurva.gd")
const SALIDA := "res://../_capturas_director/render"
var FPS := int(OS.get_environment("RENDER_FPS")) if OS.get_environment("RENDER_FPS") != "" else 30
var RES := OS.get_environment("RENDER_RES") if OS.get_environment("RENDER_RES") != "" else "1280x720"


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
	var expulsado := [false]
	if red.has_signal("expulsado"):
		red.connect("expulsado", func(_a = null): expulsado[0] = true)
	red.send_json({"type": "c_auth", "name": "PilotoCarga", "password": "BancoIFCS123"})
	await _espera(25.0)
	if not bool(red.get("es_admin")) and red.has_method("send_editor"):
		red.send_editor("soy_admin")
		await _espera(2.0)
	print(("OK" if bool(red.get("es_admin")) else "MAL"), " el servidor dice que es admin")
	var foto: Node = main.get_node("ModoFoto")
	var dir: Node = foto.director
	var nave: Node3D = main.local_ship_node
	dir.animatica = C.nueva("render_real")
	dir._nombre.text = "render_real"
	dir.con_otros = false

	# Una toma corta volando.
	_tecla(KEY_R, true, true, true)
	await process_frame
	_tecla(KEY_R, false, true, true)
	_tecla(KEY_W, true)
	await _espera(4.0)
	_tecla(KEY_W, false)
	await _espera(0.5)
	_tecla(KEY_R, true, true, true)
	await process_frame
	_tecla(KEY_R, false, true, true)
	await _espera(0.3)
	var tm: Array = dir.animatica.get("tomas", [])
	print(("OK" if tm.size() == 1 else "MAL"), " toma grabada")

	# Dos planos sobre la copia.
	_tecla(KEY_P, true, true)
	await process_frame
	_tecla(KEY_P, false, true)
	await _espera(0.8)
	dir.pon_escena(0.0)
	dir._refresca_objetivos()
	for i in range(dir._objetivo.item_count):
		if str(dir._objetivo.get_item_metadata(i)) == "toma:0:yo_nave":
			dir._objetivo.select(i)
	var m0: Transform3D = dir.marco({"tipo": "orbita", "objetivo": "toma:0:yo_nave"})
	foto.pon_camara(Transform3D(Basis.IDENTITY, m0 * Vector3(30, 10, 65)), 50.0, {})
	dir.nuevo_plano("orbita")
	var p1: Dictionary = dir.plano_actual()
	p1["duracion"] = 4.0
	p1["orbita"]["vueltas"] = 5.0
	p1["orbita"]["mira_alto"] = 2.0
	p1["montaje"]["entra"] = 1.0
	p1["montaje"]["rotulos"] = [{"texto": "NAVES MMO", "desde": 0.6, "hasta": 3.6, "pos": "centro", "tam": 90}]
	var voz := [null]
	dir.genera_voz("El cielo es de quien lo vuela.", "radio_locutor", 0.8, func(ok, motivo): voz[0] = [ok, motivo])
	var n_esp := 0
	while voz[0] == null and n_esp < 120:
		await _espera(0.5)
		n_esp += 1
	print("  voz: ", voz[0])
	dir.nuevo_plano("libre")
	var arriba: Vector3 = foto.vertical_en(nave.global_position)
	dir.pon_escena(4.0)
	var copia: Node3D = dir.tomas.copia_de(0, "yo_nave")
	var lado := arriba.cross(Vector3.RIGHT if absf(arriba.x) < 0.9 else Vector3.FORWARD).normalized()
	var pos0: Vector3 = copia.global_position + arriba * 25.0 + lado * 60.0
	foto.pon_camara(Transform3D(Basis.IDENTITY, pos0).looking_at(copia.global_position, arriba), 55.0, {})
	dir.marca_punto()
	foto.pon_camara(Transform3D(Basis.IDENTITY, pos0 + arriba * 30.0).looking_at(copia.global_position, arriba), 60.0, {})
	dir.marca_punto()
	var p2: Dictionary = dir.plano_actual()
	p2["puntos"][1]["t"] = 3.0
	p2["montaje"]["sale"] = 1.0
	var total := C.duracion_total(dir.animatica)
	print(("OK" if absf(total - 7.0) < 0.05 else "MAL"), " animatica de %.1f s" % total)
	foto._sale()

	# Renderizar, como el boton del panel.
	dir._render_fps = FPS
	dir._render_res = RES
	var t_render := Time.get_ticks_msec()
	dir.renderiza()
	await _espera(1.0)
	print(("OK" if dir.render.rodando() else "MAL"), " el render es otro proceso (pid %d)" % dir.render.pid)
	var visto_rodando := false
	while (dir.render.rodando() or dir.render.is_processing()) and Time.get_ticks_msec() - t_render < 900000:
		await _espera(1.0)
		if str(dir.render.estado_texto).begins_with("🎞 Rodando"):
			visto_rodando = true
	print(("OK" if visto_rodando else "MAL"), " se ve el progreso del rodaje")
	print("  estado: ", dir.render.estado_texto, "  (%.0f s)" % ((Time.get_ticks_msec() - t_render) / 1000.0))
	print(("OK" if not expulsado[0] and red.is_connected_to_host and red.autenticado else "MAL"), " la partida del admin sigue dentro")
	var mp4: String = dir.render.mp4
	print(("OK" if mp4 != "" and FileAccess.file_exists(mp4) else "MAL"), " hay video: ", mp4)
	if mp4 == "":
		quit(0)
		return

	# El video: duracion, fps, audio, sin claqueta, sin PNG.
	var salida := []
	OS.execute("ffprobe", ["-v", "error", "-show_entries", "stream=codec_type,r_frame_rate,nb_frames,width,height", "-show_entries", "format=duration",
		"-of", "json", mp4], salida, true)
	var info = JSON.parse_string(salida[0]) if salida.size() > 0 else {}
	var dur := float(info.get("format", {}).get("duration", 0.0)) if info is Dictionary else 0.0
	var tiene_audio := false
	var v_info := {}
	for s in (info.get("streams", []) if info is Dictionary else []):
		if s.get("codec_type") == "audio":
			tiene_audio = true
		if s.get("codec_type") == "video":
			v_info = s
	print(("OK" if absf(dur - total) < 0.2 else "MAL"), " dura lo que la animatica (%.2f s)" % dur)
	print(("OK" if str(v_info.get("r_frame_rate", "")) == "%d/1" % FPS and int(v_info.get("width", 0)) == int(RES.split("x")[0]) else "MAL"), " a %s y %s" % [v_info.get("r_frame_rate", "?"), RES])
	if voz[0] != null and bool(voz[0][0]):
		print(("OK" if tiene_audio else "MAL"), " con la voz en off")
	var pngs := 0
	for f in DirAccess.get_files_at(dir.render.carpeta):
		if f.ends_with(".png"):
			pngs += 1
	print(("OK" if pngs == 0 else "MAL"), " los PNG se han borrado (%d)" % pngs)
	var sal := ProjectSettings.globalize_path(SALIDA)
	DirAccess.make_dir_recursive_absolute(sal)
	DirAccess.copy_absolute(mp4, sal + "/render.mp4")
	OS.execute("ffmpeg", ["-y", "-loglevel", "error", "-i", mp4, "-vf", "select='eq(n\\,0)+eq(n\\,45)+eq(n\\,105)+eq(n\\,180)',scale=640:-2,tile=2x2", "-frames:v", "1", sal + "/mosaico.png"], [], true)
	var primero := []
	OS.execute("ffmpeg", ["-y", "-loglevel", "error", "-i", mp4, "-vf", "select=eq(n\\,0)", "-frames:v", "1", sal + "/primero.png"], primero, true)
	var img := Image.load_from_file(sal + "/primero.png")
	var c := img.get_pixel(img.get_width() / 2, img.get_height() / 2) if img else Color.MAGENTA
	print(("OK" if not (c.r > 0.8 and c.g < 0.2 and c.b > 0.8) else "MAL"), " el primer fotograma no es la claqueta")
	print(("OK" if c.get_luminance() < 0.1 else "MAL"), " y empieza en negro (fundido de entrada)")
	quit(0)
