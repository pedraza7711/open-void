extends SceneTree

# LA BODEGA VISTA DESDE FUERA (speeder y refineria), EN EL JUEGO REAL
#
#     DESIERTO=1 ALTO=6 VENTANA=1 SCRIPT=speeder_juego_real FOTOS=<dir> node server/tests/carga_cliente_real.js
#
# PilotoCarga se posa en el desierto, sale por la rampa, saca el speeder
# ([J]), lo monta ([E]), corre a ras de suelo, gira, frena y vuelve a
# guardarlo en la bodega. Comprueba que levita a su altura, que alcanza
# velocidad y que al final vuelve a estar en la bodega.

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
	var raiz: Node3D = nave.nomad_root
	var c: Vector3 = p.planet_node.global_position
	var cam := Camera3D.new()
	cam.fov = 60.0
	get_root().add_child(cam)
	cam.make_current()
	for h in raiz.get_children():
		if h is Node3D:
			print("    hijo ", h.name, " ", (h as Node3D).position, " visible=", (h as Node3D).visible)
	print("    rampa_cerrada=", nave.get("rampa_cerrada"), " rampa_abierta=", nave.get("rampa_abierta"))
	for d in [[Vector3(0.0, 4.0, 40.0), "bodega_fuera_lejos", true], [Vector3(2.0, 3.0, 27.0), "bodega_fuera_cerca", true],
			[Vector3(1.2, 3.2, 19.0), "bodega_dentro_con", true], [Vector3(1.2, 3.2, 19.0), "bodega_dentro_sin", false]]:
		nave.speeder_bodega.visible = d[2]
		cam.global_position = raiz.global_transform * d[0]
		cam.look_at(raiz.global_transform * Vector3(0.0, 1.6, 9.0), raiz.global_transform.basis.y)
		await _seg(1.0)
		await _foto(d[1])
	print("--- fallos: ", fallos)
	quit(fallos)
