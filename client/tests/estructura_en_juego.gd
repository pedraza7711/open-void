extends SceneTree

# LA ESTRUCTURA QUE SE OYE, EN EL JUEGO REAL (EstructuraSonora.gd, 20/10/2026)
#
#     SCRIPT=estructura_en_juego VENTANA=1 node server/tests/carga_cliente_real.js
#
# El banco de mesa (tests/estructura_sonora.gd) prueba cada causa con datos
# fabricados. Este prueba el CABLEADO con la nave de verdad: que ShipAudio
# monta la estructura, que lee la telemetria, el tren (su animador y su
# clip) y la toma de la nave real, y que la caja suelta llega por la señal
# de NetworkManager. La nave aparece a 40 m sobre una pista, con el tren
# fuera; se recoge y se saca moviendo su animacion de verdad, y al final se
# posa con J, B, B y Ctrl, como un piloto, para oir la toma de verdad.

var fallos := 0
var _red: Node
var _main: Node
var _nave: Node3D
var _est: Node
const MANDOS := preload("res://tests/_a_los_mandos.gd")


func comprueba(n: String, c: bool, d: String = "") -> void:
	if not c:
		fallos += 1
	print("  ", "OK  " if c else "MAL ", " ", n, "   ", d)


func _initialize() -> void:
	create_timer(300.0).timeout.connect(func():
		print("  MAL  el banco no termino en 300 s")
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


func _cuenta(que: String) -> int:
	var n := 0
	for d in _est.disparos:
		if d["que"] == que:
			n += 1
	return n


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
	# Se arranca de pie dentro de la nave: sin sentarse, la C, J, B y Ctrl los
	# recibe el piloto a pie (tests/_a_los_mandos.gd).
	comprueba("se sienta a los mandos", await MANDOS.sienta(self, _main))
	# Al sentarse queda en la vista de cabina; el banco empieza fuera (la C la mete).
	(_main.get("camera") as Camera3D).pon_vista_cabina(false)
	var audio: Node = _main.get_node("ShipAudio")
	_est = audio.get("estructura")
	comprueba("ShipAudio monta la estructura", _est != null)
	if _est == null:
		_fin()
		return
	comprueba("  y sus sonidos estan fabricados", await _espera(func(): return _est.listo(), 10.0))
	await _dura(2.0)

	# --- Lo que lee de la nave ---
	var l: Dictionary = _est.lee_nave(_nave, 1.0 / 60.0)
	var t: Dictionary = l.get("t", {})
	comprueba("lee la telemetria del IFCS (G, alfa, aire)", t.has("gVer") and t.has("alfa") and t.has("vAire"), str(t.keys().slice(0, 12)))
	comprueba("  y el angulo de perdida de la nave", absf(float(l["alfa_perdida"]) - 15.0) < 10.0, str(l["alfa_perdida"]))
	comprueba("  y que el tren esta fuera (a 40 m)", bool(l["tren_fuera"]), "altitud %s" % str(_nave.get("altitude")))
	comprueba("al aparecer, ni tren ni toma", _cuenta("tren_motor") + _cuenta("toma") == 0, str(_est.disparos))

	await _toque(KEY_C)
	await _dura(1.0)
	comprueba("en cabina lo sabe", bool(_est.en_cabina))

	# --- Tren: su animador y su clip de verdad ---
	# Se mueve la animacion del tren de la nave como lo hace actualiza_tren:
	# asi se oyen la recogida y la salida sin tener que subir y bajar.
	var anim := preload("res://scripts/AnimacionesNave.gd")
	var ap: AnimationPlayer = _nave.get("tren_animador")
	comprueba("la nave tiene animador de tren", ap != null and ap.has_animation(str(_nave.get("_anim_tren"))),
		str(_nave.get("_anim_tren")))
	if ap:
		# Al aparecer la nave el tren se despliega (sin sonar): que acabe.
		comprueba("el despliegue de al aparecer acaba sin sonar", await _espera(func(): return not ap.is_playing(), 15.0)
			and _cuenta("tren_motor") == 0, str(_est.disparos))
		anim.pon(ap, str(_nave.get("_anim_tren")), false)
		var oyo_motor := await _espera(func(): return _est._tren.playing, 2.0)
		comprueba("al recogerse: suena el motor del tren", oyo_motor and _cuenta("tren_motor") == 1 and _cuenta("desbloqueo") == 1,
			str(_est.disparos))
		var cierra := await _espera(func(): return _cuenta("cierre") >= 1, 15.0)
		await _dura(0.5)
		comprueba("  y al acabar, el cierre y el motor callado", cierra and not _est._tren.playing,
			"%.1f s de clip" % ap.get_animation(str(_nave.get("_anim_tren"))).length)
		anim.pon(ap, str(_nave.get("_anim_tren")), true)
		comprueba("al volver a salir, suena otra vez", await _espera(func(): return _cuenta("tren_motor") == 2, 2.0))
		await _espera(func(): return _cuenta("cierre") >= 2, 15.0)

	# --- La toma: la velocidad de bajada sale del nodo o de la prediccion ---
	_est.lee_nave(_nave, 1.0 / 60.0)
	var l2: Dictionary = _est.lee_nave(_nave, 1.0 / 60.0)
	comprueba("lee la velocidad de bajada de la nave", l2.has("v_desc") and absf(float(l2["v_desc"])) < 50.0, str(l2.get("v_desc")))

	# --- La toma de verdad: posarse con las teclas, como un piloto ---
	var tomas := _cuenta("toma")
	await _toque(KEY_J)
	await _espera(func(): return bool(_nave.ifcs_estado.get("nivelar", false)), 2.0)
	await _toque(KEY_B)
	await _dura(0.3)
	await _toque(KEY_B)
	await _dura(2.0)
	_tecla(KEY_CTRL, true)
	var vmax := 0.0
	var t_baja := Time.get_ticks_msec()
	var ultimo := -1000
	while not bool(_nave.is_landed) and Time.get_ticks_msec() - t_baja < 45000:
		await process_frame
		vmax = maxf(vmax, float(_est._vdesc_max))
		if Time.get_ticks_msec() - ultimo > 500:
			ultimo = Time.get_ticks_msec()
			print("  medida bajando: altitud %s, vVer %.1f m/s, modo %s" % [str(_nave.get("altitude")),
				float(_nave.prediccion.t.get("vVer", 0.0)), str(_nave.ifcs_estado.get("modo", ""))])
	_tecla(KEY_CTRL, false)
	comprueba("se posa con Ctrl", bool(_nave.is_landed), "%.1f s" % ((Time.get_ticks_msec() - t_baja) / 1000.0))
	comprueba("  y al tocar suena la toma, una vez", await _espera(func(): return _cuenta("toma") == tomas + 1, 2.0),
		"bajando a %.1f m/s como mucho; %s" % [vmax, str(_est.disparos.map(func(d): return d["que"]))])
	await _dura(1.0)
	comprueba("  y posada no vuelve a sonar", _cuenta("toma") == tomas + 1)

	# --- La caja suelta, por la señal de verdad ---
	var antes := _cuenta("golpe_carga")
	_red.emit_signal("carga_golpe", {"golpes": [{"id": "X", "v": 3.5, "daño": 5}], "rotas": []})
	await process_frame
	comprueba("«¡CRASH! Carga suelta» por NetworkManager: golpe", _cuenta("golpe_carga") == antes + 1)
	var suena := false
	for p in _est._voces:
		if p.playing and p.bus == "Motor":
			suena = true
	comprueba("  sonando por el bus Motor", suena)

	print("  medida: disparos ", str(_est.disparos.map(func(d): return d["que"])))
	_fin()
