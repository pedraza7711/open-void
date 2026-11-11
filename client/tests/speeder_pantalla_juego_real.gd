extends SceneTree

# LA PANTALLA DE RADAR Y MAPA DEL SPEEDER (PantallaSpeeder.gd)
#
#     DESIERTO=1 ALTO=6 VENTANA=1 SCRIPT=speeder_pantalla_juego_real FOTOS=<dir> node server/tests/carga_cliente_real.js
#
# Saca el speeder, lo monta y se aleja de la nave. Comprueba que la
# pantalla se enciende, que el radar lleva a la nave propia a la distancia
# buena, que el mapa tiene relieve, que [Z] cambia la escala y [V] quita
# la HUD, y que al bajarse se apaga. Fotos: la HUD en tercera persona, el
# cristal mirando abajo en primera y el lienzo tal cual.

var _main: Node = null
var fallos := 0
var _fotos := ""


func _initialize() -> void:
	get_root().size = Vector2i(1280, 720)
	_arranca.call_deferred()


func _seg(s: float) -> void:
	await create_timer(s).timeout


func comprueba(n: String, c: bool, d: String = "") -> void:
	if not c:
		fallos += 1
	print("  ", "OK  " if c else "MAL ", " ", n, "   ", d)


func _foto(nombre: String) -> void:
	if _fotos == "":
		return
	await RenderingServer.frame_post_draw
	get_root().get_texture().get_image().save_png(_fotos.path_join(nombre + ".png"))
	print("    foto ", nombre)


func _tecla(k: Key, si: bool) -> void:
	var e := InputEventKey.new()
	e.keycode = k
	e.physical_keycode = k
	e.pressed = si
	Input.parse_input_event(e)


func _arranca() -> void:
	_fotos = OS.get_environment("FOTOS")
	if _fotos != "":
		DirAccess.make_dir_recursive_absolute(_fotos)
	var red: Node = get_root().get_node("NetworkManager")
	_main = (load("res://scenes/Main.tscn") as PackedScene).instantiate()
	get_root().add_child(_main)
	await _seg(0.5)
	if not red.is_connected_to_host:
		red.socket.connect_to_url(red.server_url)
	var t0 := Time.get_ticks_msec()
	while not red.is_connected_to_host and Time.get_ticks_msec() - t0 < 20000:
		await process_frame
	red.send_json({"type": "c_auth", "name": "PilotoCarga", "password": "BancoIFCS123"})
	var nave: Node3D = null
	t0 = Time.get_ticks_msec()
	var pedido := false
	while Time.get_ticks_msec() - t0 < 60000:
		await _seg(0.5)
		nave = _main.get("local_ship_node")
		if not pedido and is_instance_valid(nave) and Time.get_ticks_msec() - t0 > 4000:
			red.send_land()
			pedido = true
		if is_instance_valid(nave) and bool(nave.get("is_landed")):
			break
	comprueba("posada", is_instance_valid(nave) and bool(nave.get("is_landed")))
	comprueba("speeder en la bodega", is_instance_valid(nave.get("speeder_bodega")))
	await _seg(3.0)
	_main.dock_in_hangar()
	await _seg(3.0)
	var hi: Node = _main.get("current_hangar_node")
	hi._sale_por_escotilla()
	await _seg(2.0)
	var p: CharacterBody3D = hi.get("fps_pilot")
	var g: Node = hi.get("_garaje")
	comprueba("hay garaje", g != null)
	if g == null:
		quit(1)
		return
	var arriba: Vector3 = p.up_direction
	var pie: Vector3 = g._pie_rampa()
	var raiz: Node3D = nave.nomad_root
	var fuera: Vector3 = raiz.global_transform * Vector3(7.5, 0.0, 21.0)
	p.global_position = fuera + arriba * 0.3
	p.setup_orientation(arriba, fuera, raiz.global_transform * Vector3(0.0, 1.0, 22.0))
	await _seg(1.0)
	print("    linea: ", g.linea())
	comprueba("ofrece sacarlo", g.linea().contains("[J]"), g.linea())
	_tecla(KEY_J, true)
	await _seg(0.05)
	_tecla(KEY_J, false)
	await _seg(2.6)
	comprueba("saliendo", g.estado == "saliendo", g.estado)
	await _foto("1_sale_por_la_rampa")
	await _seg(4.0)
	comprueba("fuera", g.estado == "fuera", g.estado)
	var s: Node3D = g.speeder
	await _seg(1.5)
	var c: Vector3 = s.planeta.global_position
	var hueco: float = (s.global_position - c).length() - s._suelo_en(s.global_position)
	comprueba("posado en sus patines", absf(hueco) < 0.25, "%.2f m" % hueco)
	comprueba("bodega vacia", not nave.speeder_bodega.visible)
	# Junto al speeder, mirandolo.
	var lado: Vector3 = s.punto_bajada()
	p.global_position = lado
	p.setup_orientation(s.arriba, lado, s.global_position)
	await _seg(0.8)
	await _foto("2_aparcado")
	comprueba("ofrece montar", g.linea().contains("[E]"), g.linea())
	comprueba("monta", g.interactua())
	await _seg(1.5)
	hueco = (s.global_position - c).length() - s._suelo_en(s.global_position)
	comprueba("levita", absf(hueco - s.LEVITA) < 0.15, "%.2f m" % hueco)
	var pan: Node3D = g.get("pantalla")
	comprueba("hay pantalla", pan != null and is_instance_valid(pan))
	if pan == null:
		quit(1)
		return
	_tecla(KEY_W, true)
	_tecla(KEY_SHIFT, true)
	await _seg(7.0)
	_tecla(KEY_SHIFT, false)
	_tecla(KEY_A, true)
	await _seg(1.0)
	_tecla(KEY_A, false)
	await _seg(1.0)
	var mapa: Node = _main.get_tree().get_first_node_in_group("mapa_movil")
	var t0m := Time.get_ticks_msec()
	while (mapa.textura == null or mapa.marco_textura.is_empty()) and Time.get_ticks_msec() - t0m < 15000:
		await _seg(0.25)
	comprueba("mapa con relieve", mapa.textura != null and not mapa.marco_textura.is_empty())
	await _seg(0.5)
	var d: Dictionary = pan._lienzo.datos
	var real: float = (nave.global_position - s.global_position).length()
	var nv: Dictionary = d.get("nave", {})
	comprueba("radar lleva la nave", not nv.is_empty() and absf(float(nv.get("dist", 0.0)) - real) < 30.0,
		"%s vs %.0f m" % [str(nv.get("dist", "-")), real])
	print("    contactos: ", d.get("contactos", []).map(func(k): return k["tipo"]))
	await _foto("1_hud_tercera")
	if _fotos != "":
		pan._vp.get_texture().get_image().save_png(_fotos.path_join("0_lienzo.png"))
	# Escala.
	var antes: int = pan.escala
	_tecla(KEY_Z, true)
	await _seg(0.05)
	_tecla(KEY_Z, false)
	await _seg(0.3)
	comprueba("[Z] cambia la escala", pan.escala != antes and mapa.zoom == pan.escala, "%d -> %d" % [antes, pan.escala])
	# Primera persona mirando abajo, a la pantalla.
	_tecla(KEY_W, false)
	_tecla(KEY_SPACE, true)
	await _seg(2.5)
	_tecla(KEY_SPACE, false)
	_tecla(KEY_C, true)
	await _seg(0.05)
	_tecla(KEY_C, false)
	await _seg(0.5)
	s._mira = Vector2(0.0, -0.75)
	await _seg(3.0)
	await _foto("2_primera_mirando_abajo")
	s._mira = Vector2(0.0, 0.0)
	await _seg(0.5)
	await _foto("3_primera_al_frente")
	# [V] quita la HUD.
	_tecla(KEY_V, true)
	await _seg(0.05)
	_tecla(KEY_V, false)
	await _seg(0.3)
	comprueba("[V] quita la HUD", not pan._hud_marco.visible)
	_tecla(KEY_V, true)
	await _seg(0.05)
	_tecla(KEY_V, false)
	_tecla(KEY_C, true)
	await _seg(0.05)
	_tecla(KEY_C, false)
	# Bajarse: se apaga.
	g._desmonta()
	await _seg(0.5)
	comprueba("apagada al bajarse", not pan._hud.visible and not pan.is_processing())
	var junto: Vector3 = s.global_position + s.adelante.cross(s.arriba).normalized() * 2.5 + s.arriba * 0.4
	p.global_position = junto
	p.setup_orientation(s.arriba, junto, s.global_position + s.arriba * 1.3)
	await _seg(1.0)
	await _foto("4_apagada")
	print("--- fallos: ", fallos)
	quit(fallos)
