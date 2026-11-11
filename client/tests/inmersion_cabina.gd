extends SceneTree

# INMERSION EN LA CABINA, EN EL JUEGO REAL (con ventana)
#
#     SCRIPT=inmersion_cabina VENTANA=1 FOTOS=<dir> node server/tests/carga_cliente_real.js
#
# Comprueba las cuatro cosas que dan cuerpo a la nave:
#   - la vibracion de la cabina (motores, aire, golpe al posarse), pequeña
#   - las luces de navegacion: posicion fijas, destellos en vuelo, baliza
#   - la alarma general: casco critico -> luz roja que late y alarma sonora
#   - el zumbido de la avionica: suena sentado y se calla al apagarla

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
	create_timer(240.0).timeout.connect(func():
		print("  MAL  el banco no termino en 240 s")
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
	var audio: Node = _main.get_node("ShipAudio")
	var cam: Camera3D = _main.get("camera")
	# Se arranca de pie dentro de la nave: sin sentarse, la C, la J, la B y el
	# Ctrl los recibe el piloto a pie y la nave ni se posa ni se oye por dentro.
	comprueba("se sienta a los mandos", await MANDOS.sienta(self, _main))
	# Al sentarse queda en la vista de cabina; el banco empieza fuera (la C la mete).
	cam.pon_vista_cabina(false)
	await _dura(1.5)

	# --- Luces de navegacion, volando ---
	var luces: Node = _nave.find_child("LucesNavegacion", true, false)
	comprueba("la Freelancer lleva luces de navegacion", luces != null)
	if luces:
		var pos_on := true
		for l in luces._posicion:
			pos_on = pos_on and (l[1] as OmniLight3D).visible
		comprueba("  de posicion encendidas con la nave viva", pos_on)
		var destellos := 0
		var baliza := 0
		for i in 120:
			await process_frame
			if (luces._destellos[0][1] as OmniLight3D).visible:
				destellos += 1
			if (luces._balizas[0][1] as OmniLight3D).visible:
				baliza += 1
		comprueba("  destellos en vuelo (a ratos, no fijos)", destellos > 0 and destellos < 100, "%d de 120" % destellos)
		comprueba("  baliza latiendo con los motores", baliza > 0 and baliza < 120, "%d de 120" % baliza)
	await _foto("01_luces_navegacion")

	# --- En cabina: vibracion y zumbido ---
	await _toque(KEY_C)
	await _dura(2.0)
	var vib = cam.get("_vibracion")
	comprueba("en cabina vibra un poco", vib != null and vib.intensidad > 0.05, "intensidad %.2f" % (vib.intensidad if vib else -1.0))
	comprueba("  pero poco: milimetros", vib != null and vib.desplazamiento.length() < 0.03,
		"%.4f" % (vib.desplazamiento.length() if vib else -1.0))
	comprueba("el zumbido de la avionica suena sentado", audio._vol_zumbido > 0.9 and audio._zumbido != null and audio._zumbido.playing,
		"%.2f" % audio._vol_zumbido)
	_nave.accion_cabina("avionica")
	await _dura(1.5)
	comprueba("  y se calla al apagar la avionica", audio._vol_zumbido < 0.05, "%.2f" % audio._vol_zumbido)
	_nave.accion_cabina("avionica")
	await _dura(2.5)

	# --- Alarma general ---
	_nave.hull_hp = 20.0
	_nave._actualiza_alarma(0.05)
	comprueba("casco critico: suena la alarma", audio._alarma != null and audio._alarma.playing)
	comprueba("  y la luz roja de la cabina se enciende", _nave._luz_alarma != null and _nave._luz_alarma.visible)
	await _foto("02_alarma")
	_nave.hull_hp = 100.0
	_nave._actualiza_alarma(0.05)
	comprueba("  y se apaga al recuperarse", not audio._alarma.playing and not _nave._luz_alarma.visible)

	# --- Posarse: el golpe se nota ---
	await _toque(KEY_J)
	await _toque(KEY_B)
	await _dura(0.3)
	await _toque(KEY_B)
	await _dura(1.0)
	_tecla(KEY_CTRL, true)
	var posada := await _espera(func(): return bool(_nave.is_landed), 45.0)
	_tecla(KEY_CTRL, false)
	comprueba("se posa", posada)
	await process_frame
	await process_frame
	comprueba("  y al tocar suelo la cabina da un golpe", vib != null and vib._golpe > 0.3, "golpe %.2f" % (vib._golpe if vib else -1.0))
	await _dura(2.0)
	if luces:
		var d := 0
		for i in 120:
			await process_frame
			if (luces._destellos[0][1] as OmniLight3D).visible:
				d += 1
		comprueba("posada, sin destellos", d == 0, "%d" % d)
	# --- Motores: se paran y arrancan como una turbina ---
	var antes: float = audio.mezcla()["thruster_atmosfera"]
	_nave.accion_cabina("motores")
	var apagados := await _espera(func(): return _nave.motores_on == false, 5.0)
	comprueba("apaga los motores posada", apagados)
	await _dura(3.0)
	comprueba("  y los propulsores dejan de sonar", audio.mezcla()["thruster_atmosfera"] < 0.005,
		"%.3f (antes %.3f)" % [audio.mezcla()["thruster_atmosfera"], antes])
	_nave.accion_cabina("motores")
	await _espera(func(): return _nave.motores_on == true, 5.0)
	await _dura(1.5)
	var medio: Dictionary = audio.mezcla()
	await _dura(4.0)
	var lleno: Dictionary = audio.mezcla()
	comprueba("  al encender, arrancan poco a poco", medio["thruster_atmosfera"] < lleno["thruster_atmosfera"] * 0.8
		and medio["tono"] < lleno["tono"], "a 1,5 s %.3f tono %.2f, a 5,5 s %.3f tono %.2f" % [medio["thruster_atmosfera"],
		medio["tono"], lleno["thruster_atmosfera"], lleno["tono"]])
	await _toque(KEY_C)
	await _dura(1.0)
	await _foto("03_posada_fuera")
	_fin()
