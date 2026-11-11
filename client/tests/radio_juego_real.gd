extends SceneTree

# RADIO EN EL JUEGO REAL (lado cliente)
#
#     node server/tests/radio_en_juego.js
#
# Main.tscn de verdad contra un servidor con musica y un F5 falso:
#   - al entrar llega lo que suena (s_init) y se baja por HTTP del mismo
#     puerto del juego;
#   - suena en la radio de la nave desde el punto en que va la emision, no
#     desde el principio;
#   - la musica de fondo del juego se aparta mientras suena la radio;
#   - un comunicado del admin corta el tema, suena y se ve como subtitulo;
#   - [T] apaga la radio y la musica de fondo vuelve.

var fallos := 0
var _red: Node
var _main: Node


func comprueba(n: String, c: bool, d: String = "") -> void:
	if not c:
		fallos += 1
	print("  ", "OK  " if c else "MAL ", " ", n, "   ", d)


func _initialize() -> void:
	Engine.max_fps = 60
	create_timer(220.0).timeout.connect(func():
		print("  MAL  el banco no termino en 220 s")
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


func _toque(k: Key) -> void:
	for pulsada in [true, false]:
		var e := InputEventKey.new()
		e.keycode = k
		e.physical_keycode = k
		e.pressed = pulsada
		Input.parse_input_event(e)
		await process_frame
		await process_frame


func _fin() -> void:
	print("")
	print("TODO CORRECTO" if fallos == 0 else "%d FALLOS" % fallos)
	# Fuera la radio antes de cerrar: su _exit_tree calla los reproductores
	# y quita los efectos del bus con unos fotogramas de margen.
	# Como el juego al cerrar (Salida.gd): con audio vivo Godot se caia al salir.
	preload("res://scripts/Salida.gd").cierra(self, 0 if fallos == 0 else 1)


func _arranca() -> void:
	# Cache limpia: tiene que bajarlo todo de verdad.
	if DirAccess.dir_exists_absolute("user://radio/"):
		for f in DirAccess.get_files_at("user://radio/"):
			DirAccess.remove_absolute("user://radio/" + f)
	var cfg := ConfigFile.new()
	cfg.set_value("radio", "encendida", true)
	cfg.set_value("radio", "volumen", -8.0)
	cfg.save("user://radio.cfg")

	_red = get_root().get_node("NetworkManager")
	_main = (load("res://scenes/Main.tscn") as PackedScene).instantiate()
	get_root().add_child(_main)
	await _dura(0.5)
	if not _red.is_connected_to_host:
		_red.socket.connect_to_url(_red.server_url)
	comprueba("conecta", await _espera(func(): return _red.is_connected_to_host, 20.0))
	_red.send_json({"type": "c_auth", "name": "PilotoRadio", "password": "BancoIFCS123"})
	var lista := await _espera(func(): return _main.get("local_ship_node") != null, 25.0)
	comprueba("entra en la nave", lista)
	var radio: Node = _main.get("radio")
	comprueba("MainManager crea la radio", radio != null)
	if radio == null:
		_fin()
		return

	print("--- Lo que suena al entrar ---")
	var llega := await _espera(func(): return not radio.segmento().is_empty(), 15.0)
	comprueba("llega lo que suena", llega, str(radio.segmento().get("titulo", "")))
	var baja := await _espera(func(): return radio.stream_actual() != null, 20.0)
	comprueba("se baja el audio por HTTP y se carga", baja,
		"%d archivos en cache" % DirAccess.get_files_at("user://radio/").size())
	await _dura(1.0)
	var j: AudioStreamPlayer = radio._jugadores[radio._activo]
	comprueba("suena en la radio de la nave", j.playing)
	var pos_emision: float = radio.posicion()
	var pos_local := j.get_playback_position()
	comprueba("en el punto de la emision, no desde el principio", absf(pos_emision - pos_local) < 2.0,
		"emision %.1f s, reproductor %.1f s" % [pos_emision, pos_local])
	var musica: Node = _main.get("musica")
	comprueba("la musica de fondo se aparta", musica == null or musica._cedida)

	print("--- Un comunicado del admin ---")
	var antes := str(radio.segmento().get("id", ""))
	# El lado node del banco deja el aviso en data/radio/avisos al ver este mensaje.
	print("PIDE_AVISO")
	var aviso := await _espera(func(): return str(radio.segmento().get("clase", "")) == "aviso", 40.0)
	comprueba("corta la musica y habla el locutor", aviso and str(radio.segmento().get("id", "")) != antes,
		str(radio.segmento().get("texto", "")).left(80))
	var suena_aviso := await _espera(func(): return radio.stream_actual() != null and radio._jugadores[radio._activo].playing, 10.0)
	comprueba("el comunicado suena", suena_aviso)
	await _dura(0.3)
	comprueba("y se ve como subtitulo", radio._panel.visible and radio._etiqueta.text.contains("mantenimiento"),
		radio._etiqueta.text.left(60))

	print("--- Apagar con T ---")
	await _toque(KEY_T)
	await _dura(1.0)
	comprueba("T apaga la radio", not radio.encendida and not radio._jugadores[radio._activo].playing)
	comprueba("y la musica de fondo vuelve", musica == null or not musica._cedida)
	await _toque(KEY_T)
	await _dura(1.0)
	comprueba("T la vuelve a encender, en su punto", radio.encendida and (radio._jugadores[radio._activo].playing
		or radio.segmento().get("tipo", "") == "silencio"))

	print("--- Suena a radio ---")
	var bus := AudioServer.get_bus_index("Radio")
	comprueba("el bus de la radio lleva paso alto, paso bajo y distorsion",
		AudioServer.get_bus_effect_count(bus) == 3
		and AudioServer.get_bus_effect(bus, 0) is AudioEffectHighPassFilter
		and AudioServer.get_bus_effect(bus, 1) is AudioEffectLowPassFilter
		and AudioServer.get_bus_effect(bus, 2) is AudioEffectDistortion)
	comprueba("y en la nave estan puestos", AudioServer.is_bus_effect_enabled(bus, 0)
		and AudioServer.is_bus_effect_enabled(bus, 2))
	var R = radio.get_script()
	comprueba("la seguridad sale del nombre del sistema",
		is_equal_approx(R.seguridad_de("Jita (Seguridad 1.0 - Hub)"), 1.0)
		and is_equal_approx(R.seguridad_de("Aura Prime (Seguridad 0.7 - Cinturón)"), 0.7)
		and is_equal_approx(R.seguridad_de("Sin datos"), 0.5))
	var junto := R.interferencia_de(1.0, {"repetidor": 500.0}) as float
	var lejos := R.interferencia_de(1.0, {"repetidor": 50000.0}) as float
	var nula := R.interferencia_de(0.0, {"repetidor": 50000.0}) as float
	var warp := R.interferencia_de(1.0, {"repetidor": 500.0, "curvatura": true}) as float
	var posada := R.interferencia_de(1.0, {"repetidor": 50000.0, "posada": true}) as float
	comprueba("limpia junto a una estacion de Jita", junto < 0.02, "%.2f" % junto)
	comprueba("peor lejos, peor aun en seguridad nula", lejos > junto and nula > lejos, "%.2f / %.2f" % [lejos, nula])
	comprueba("la curvatura casi se la come", warp >= 0.5, "%.2f" % warp)
	comprueba("posado en un planeta, las antenas de la ciudad la limpian", posada < 0.02, "%.2f" % posada)
	# Forzar la señal mala: la estatica tiene que sonar y la emision caer.
	radio.set_process(false)
	radio.interferencia = 0.8
	radio._actualiza_estatica()
	await _dura(0.3)
	radio._actualiza_estatica()
	comprueba("con mala señal suena la estatica", radio._estatica.playing
		and AudioServer.get_bus_index("RadioEstatica") != -1)
	radio.pon_efecto(false)
	radio.interferencia = 0.0
	radio._actualiza_estatica()
	comprueba("sin el efecto (F10), ni estatica", not radio._estatica.playing)
	radio.pon_efecto(true)
	radio.set_process(true)

	print("--- De fondo, a pie ---")
	# MainManager pone en_nave y ambiente con cada estado: se le quita la
	# radio un momento para fingir que el piloto camina por el subte.
	_main.set("radio", null)
	radio.en_nave = false
	radio.ambiente = "subte"
	var de_fondo := await _espera(func(): return radio._jugadores[radio._activo].playing 		or radio.segmento().get("tipo", "") == "silencio", 5.0)
	await create_timer(1.5).timeout
	comprueba("en el subte la radio sigue sonando", de_fondo)
	comprueba("mas baja", radio._ambiente_db < -5.0, "%.1f dB" % radio._ambiente_db)
	comprueba("con interferencia y su estatica", radio.interferencia > 0.3 and radio._estatica.playing,
		"%.2f" % radio.interferencia)
	var altavoz := Node.new()
	radio.marca_altavoz(altavoz, true)
	await create_timer(1.0).timeout
	comprueba("junto a un altavoz del mundo se calla (suena el altavoz)",
		not radio._jugadores[radio._activo].playing)
	radio.marca_altavoz(altavoz, false)
	altavoz.free()
	radio.ambiente = ""
	await create_timer(1.0).timeout
	comprueba("a pie en otro sitio, nada", not radio._jugadores[radio._activo].playing)
	radio.en_nave = true
	_main.set("radio", radio)

	print("--- Dedicatorias con Mayus+T ---")
	var e := InputEventKey.new()
	e.keycode = KEY_T
	e.physical_keycode = KEY_T
	e.shift_pressed = true
	e.pressed = true
	Input.parse_input_event(e)
	await process_frame
	await process_frame
	comprueba("Mayus+T abre el campo y le da el foco", radio._ded_panel.visible
		and radio._ded_campo.has_focus())
	comprueba("y no apaga la radio", radio.encendida)
	# Con CAPTURA=<ruta.png> (y el banco con ventana: VENTANA=1) se guarda
	# como se ve el campo, con un texto de ejemplo.
	var captura := OS.get_environment("CAPTURA")
	if captura != "":
		radio._ded_campo.text = "Para mi hermano, que vuelva pronto de Rens."
		await _dura(0.5)
		get_root().get_texture().get_image().save_png(captura)
		radio._ded_campo.text = ""
	var fc: Node = _main.get("flight_controls")
	var w := InputEventKey.new()
	w.keycode = KEY_W
	w.physical_keycode = KEY_W
	w.pressed = true
	Input.parse_input_event(w)
	await _dura(0.2)
	comprueba("escribiendo, la W no mueve la nave", fc == null or float(fc.mandos["adelante"]) == 0.0,
		"adelante %s" % (str(fc.mandos["adelante"]) if fc else "-"))
	w.pressed = false
	Input.parse_input_event(w)
	radio._ded_campo.text = "Un saludo a todos los pilotos de Jita."
	radio._ded_campo.text_submitted.emit(radio._ded_campo.text)
	var recibida := await _espera(func(): return radio._ded_estado.text.begins_with("Recibida"), 10.0)
	comprueba("la emisora la admite", recibida, radio._ded_estado.text)
	var cerrada := await _espera(func(): return not radio._ded_panel.visible, 6.0)
	comprueba("y el campo se cierra solo", cerrada)
	radio.abre_dedicatoria()
	radio._ded_campo.text_submitted.emit("Otra más, que me he quedado con ganas.")
	var rechazo := await _espera(func(): return radio._ded_estado.text.contains("hace poco"), 10.0)
	comprueba("la segunda seguida espera su turno", rechazo, radio._ded_estado.text)
	var esc := InputEventKey.new()
	esc.keycode = KEY_ESCAPE
	esc.pressed = true
	Input.parse_input_event(esc)
	await _dura(0.2)
	comprueba("Esc cierra el campo", not radio._ded_panel.visible)
	# El lado node del banco mira en estado.json que la dedicatoria espera turno.
	print("PIDE_ESTADO")
	await _dura(4.0)
	_fin()
