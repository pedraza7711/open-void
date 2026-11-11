extends SceneTree

# EL RITUAL DEL SALTO EN EL JUEGO REAL: RUMBO, MORRO, VELOCIDAD Y PALANCA
#
#     VENTANA=1 FOTOS=<dir> node server/tests/salto_palanca_cliente_real.js
#
# Main.tscn de verdad contra el servidor, como un jugador:
#   - a los mandos, en cabina; [F4] y un clic en una estrella al alcance:
#     el boton dice "Fijar rumbo" y al pulsarlo el motor carga, el mapa se
#     cierra solo y la nave NO salta;
#   - la palanca de salto esta en el pedestal, en reposo, con la luz ambar;
#   - cargado: "listo". [K] parado y sin apuntar: la palanca no se mueve y
#     se dice por que;
#   - un piloto automatico de banco apunta el morro a la estrella (la que
#     da el servidor) y acelera con W hasta pasar la velocidad minima;
#   - [K]: la mano izquierda va a la palanca y la sube (se mide la palanca
#     y la muñeca), el servidor contesta "entrando", las estrellas se
#     estiran, y la nave llega al sistema elegido; tunel, salida y la
#     palanca vuelve abajo;
#   - con FOTOS: la secuencia desde los ojos del piloto y, aparte, el gesto
#     visto con una camara de rodaje en la cabina; todo junto en salto.png.

const MANDOS := preload("res://tests/_a_los_mandos.gd")

var fallos := 0
var _red: Node
var _main: Node
var _dir := ""
var _fotos: Array = []
var _piloto_auto := false
var _fc: Node = null


func comprueba(n: String, c: bool, d: String = "") -> void:
	if not c:
		fallos += 1
	print("  ", "OK  " if c else "MAL ", " ", n, "   ", d)


func _initialize() -> void:
	Engine.max_fps = 60
	get_root().size = Vector2i(1600, 900)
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


func _dura(seg: float) -> void:
	await _espera(func(): return false, seg)


func _foto(nombre: String, rotulo: String, esperar := 2) -> void:
	if _dir == "" or DisplayServer.get_name() == "headless":
		return
	await _fotogramas(esperar)
	var ruta := _dir.path_join(nombre + ".png")
	get_root().get_texture().get_image().save_png(ruta)
	_fotos.append([ruta, rotulo])


func _tecla(k: Key, pulsada: bool) -> void:
	var e := InputEventKey.new()
	e.keycode = k
	e.physical_keycode = k
	e.pressed = pulsada
	Input.parse_input_event(e)


func _pulsa(k: Key) -> void:
	_tecla(k, true)
	await process_frame
	_tecla(k, false)
	await process_frame


func _nave() -> Node3D:
	var n = _main.get("local_ship_node")
	return n if n != null and is_instance_valid(n) else null


func _motor() -> Node:
	return _main.get("motor_salto")


# El piloto automatico del banco: morro hacia la estrella con los ejes de
# raton de FlightControls (guiñada + derecha, cabeceo + arriba) y W.
func _process(_delta: float) -> bool:
	if not _piloto_auto or _fc == null or _main == null or not is_instance_valid(_main):
		return false
	var n := _nave()
	var m := _motor()
	if n == null or m == null or m.dir == Vector3.ZERO:
		return false
	var piv := n.get_node_or_null("VisualPivot") as Node3D
	var b: Basis = piv.global_transform.basis if piv else n.global_transform.basis
	var f := b.z.normalized()
	var u := b.y.normalized()
	var r := f.cross(u).normalized()
	var d: Vector3 = m.dir
	var ey := d.dot(r)
	var ep := d.dot(u)
	if d.dot(f) < 0.0:
		ey = 1.0 if ey >= 0.0 else -1.0
	_fc._yaw = clampf(ey * 4.0, -1.0, 1.0)
	_fc._pitch = clampf(ep * 4.0, -1.0, 1.0)
	return false


func _arranca() -> void:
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
	comprueba("a los mandos, como un jugador", await MANDOS.sienta(self, _main))
	comprueba("se sienta a los mandos", await _espera(func(): return not bool(_nave().get("is_parked")), 10.0))
	_fc = _main.get("flight_controls")
	var cam: Node = _main.get("camera")
	if cam and not bool(cam.get("cockpit_mode")):
		await _pulsa(KEY_C)
	comprueba("en cabina", await _espera(func(): return bool(cam.get("cockpit_mode")), 5.0))
	var nave := _nave()
	comprueba("la Freelancer con su piloto sentado", nave.get("piloto_sentado") != null and is_instance_valid(nave.piloto_sentado))
	await _espera(func(): return nave.piloto_sentado.palanca_salto != null, 5.0)
	var piloto: Node = nave.piloto_sentado
	comprueba("la palanca de salto esta en el pedestal, en reposo", piloto.palanca_salto != null and piloto.palanca_t == 0.0)
	var mapa: Node = _main.get("mapa_galactico")
	var motor := _motor()
	comprueba("MainManager monta el motor de salto", motor != null)

	print("--- [F4] y fijar rumbo ---")
	await _pulsa(KEY_F4)
	comprueba("llega el mapa", await _espera(func(): return not mapa._datos.is_empty(), 10.0))
	var datos: Dictionary = mapa._datos
	var destino := ""
	for e in datos["estrellas"]:
		if not bool(e["nucleo"]) and float(e["distancia"]) <= float(datos["rango"]) and str(e["id"]) != str(datos["centro"]):
			destino = str(e["id"])
			break
	comprueba("hay un destino generado al alcance", destino != "", destino)
	await _fotogramas(5)
	var e_dest: Dictionary = mapa._estrella(destino)
	var dib: Control = mapa._dibujo
	var clic := InputEventMouseButton.new()
	clic.button_index = MOUSE_BUTTON_LEFT
	clic.pressed = true
	clic.position = dib.size * 0.5 + (Vector2(float(e_dest["x"]), float(e_dest["y"])) - dib.centro) * dib.escala * Vector2(1, -1)
	dib._gui_input(clic)
	comprueba("el boton dice Fijar rumbo", mapa._boton.text == "Fijar rumbo" and not mapa._boton.disabled, mapa._boton.text)
	mapa._boton.emit_signal("pressed")
	comprueba("el motor carga", await _espera(func(): return motor.fase == "carga", 5.0), motor.fase)
	comprueba("con la direccion de la estrella", motor.dir.length() > 0.99, str(motor.dir))
	comprueba("el mapa se cierra solo", await _espera(func(): return not mapa.abierto, 4.0))
	await _fotogramas(20)
	await _foto("1_carga", "Rumbo fijado: el motor carga (faro y HUD)")
	var sistema0: String = _red.current_system_id

	print("--- Listo, pero no salta solo ---")
	comprueba("el motor queda listo", await _espera(func(): return motor.fase == "listo", 15.0), motor.fase)
	await _dura(1.5)
	comprueba("y no salta solo", _red.current_system_id == sistema0, _red.current_system_id)
	comprueba("en reposo la palanca no se ha movido", piloto.palanca_t == 0.0)
	# [K] parado y sin apuntar (o apuntando por casualidad, pero parado).
	await _pulsa(KEY_K)
	await _fotogramas(10)
	comprueba("[K] sin cumplir: la palanca no se mueve", not piloto.tirando_palanca() and piloto.palanca_t == 0.0)
	comprueba("y se dice por que", motor._aviso.begins_with("Palanca bloqueada"), motor._aviso)
	await _foto("2_bloqueada", "Listo, sin alinear ni velocidad: palanca bloqueada")

	print("--- Morro a la estrella y velocidad ---")
	_piloto_auto = true
	_tecla(KEY_W, true)
	var ok := await _espera(func(): return motor.a_punto(), 60.0)
	comprueba("alineado y rapido", ok, "angulo %.1f, vel %.0f" % [motor.angulo, motor.vel_hacia])
	await _fotogramas(30)
	await _foto("3_alineado", "Morro en la estrella y velocidad: [K]")

	print("--- La palanca ---")
	await _pulsa(KEY_K)
	comprueba("la mano va a la palanca", await _espera(func(): return piloto.peso_palanca() > 0.5, 1.0))
	await _foto("4_mano", "La mano izquierda va a la palanca", 0)
	await _espera(func(): return piloto.palanca_t > 0.3, 1.5)
	await _foto("5_tira", "Tira hacia arriba", 0)
	comprueba("la palanca llega arriba", await _espera(func(): return piloto.palanca_t >= 1.0, 2.0), "%.2f" % piloto.palanca_t)
	# La muñeca, en la empuñadura: de la muñeca al centro del puño hay unos
	# 9 cm por construccion (PALANCA_MUNECA), mas lo que se queda corto el brazo.
	var mu: Vector3 = piloto.to_global(piloto.muneca_izq)
	var puno: Vector3 = nave.punto_palanca_salto()
	comprueba("la mano esta en la empuñadura", mu.distance_to(puno) < 0.17, "%.3f m" % mu.distance_to(puno))
	comprueba("el servidor acepta: entrando", await _espera(func(): return motor.fase == "entrada", 3.0), "%s %s" % [motor.fase, motor._aviso])
	_piloto_auto = false
	_tecla(KEY_W, false)
	await _dura(0.9)
	await _foto("6_estira", "Las estrellas se estiran", 0)
	await _dura(0.9)
	await _foto("7_estira", "Casi dentro", 0)
	comprueba("llega al sistema elegido", await _espera(func(): return _red.current_system_id == destino, 8.0), _red.current_system_id)
	comprueba("tunel", await _espera(func(): return motor.fase == "tunel", 3.0), motor.fase)
	await _dura(0.6)
	var ef: Node = motor._efecto
	print("  (tunel: destello %.2f, esfera %s, luz %.2f, fov %.1f)" % [motor._destello.color.a, ef._esfera.visible,
		ef._luz.light_energy, ef.fov_extra()])
	var cam_t := get_root().get_camera_3d()
	print("  (tunel: t %.2f, en arbol %s, opacidad %s, esfera a %.1f m de la camara, capas %d/%d, entrada %s)" % [ef._t,
		ef._esfera.is_visible_in_tree(), str(ef._mat_tunel.get_shader_parameter("opacidad")),
		ef._esfera.global_position.distance_to(cam_t.global_position), ef._esfera.layers, cam_t.cull_mask,
		str(Engine.time_scale)])
	await _foto("8_tunel", "Hiperespacio", 0)
	comprueba("salida", await _espera(func(): return motor.fase == "salida", 15.0), motor.fase)
	await _dura(0.35)
	await _foto("9_salida", "Saliendo", 0)
	comprueba("termina", await _espera(func(): return motor.fase == "", 5.0), motor.fase)
	var nave2 := _nave()
	comprueba("la palanca de la nave nueva vuelve abajo", nave2 != null and nave2.piloto_sentado != null
		and await _espera(func(): return nave2.piloto_sentado.palanca_t == 0.0, 3.0))
	await _dura(1.0)
	await _foto("10_llegada", "Llegada: " + str(_red.current_system_name))

	if _dir != "" and DisplayServer.get_name() != "headless":
		await _rodaje(nave2)
		await _hoja()
	await _fin()


# El gesto visto desde fuera del piloto: una camara en la cabina, delante a
# la izquierda, mirando la palanca y la mano. Un tiron de demostracion (sin
# pedir el salto) y fotos a lo largo.
func _rodaje(nave: Node3D) -> void:
	if nave == null or nave.piloto_sentado == null:
		return
	var piloto: Node3D = nave.piloto_sentado
	var raiz: Node3D = nave.nomad_root
	var cam := Camera3D.new()
	cam.fov = 58.0
	cam.near = 0.02
	raiz.add_child(cam)
	cam.position = Vector3(-0.42, 4.12, -14.78)
	cam.look_at(raiz.to_global(Vector3(-0.08, 3.32, -14.2)), raiz.global_transform.basis.y)
	cam.make_current()
	piloto.primera_persona = false
	# Sin rotulos ni paneles por encima: solo la cabina.
	for capa in _main.find_children("*", "CanvasLayer", true, false):
		(capa as CanvasLayer).visible = false
	await _fotogramas(10)
	await _foto("r0", "Rodaje: en reposo, mano en la de empuje", 1)
	piloto.tira_palanca(Callable())
	for t in [0.22, 0.42, 0.62, 0.82, 0.97, 1.3, 1.6]:
		await _espera(func(): return piloto._t_palanca >= t or piloto._t_palanca < 0.0, 3.0)
		await _foto("r_%d" % int(t * 100), "Rodaje t=%.2f s (palanca %.2f)" % [t, piloto.palanca_t], 0)
	piloto.baja_palanca()
	cam.queue_free()


func _fin() -> void:
	print("")
	print("TODO CORRECTO" if fallos == 0 else "%d FALLOS" % fallos)
	if _main != null and is_instance_valid(_main):
		_main.queue_free()
		await _fotogramas(10)
	quit(0 if fallos == 0 else 1)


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
	vp.get_texture().get_image().save_png(_dir.path_join("salto.png"))
	print("  hoja ", _dir.path_join("salto.png"))
