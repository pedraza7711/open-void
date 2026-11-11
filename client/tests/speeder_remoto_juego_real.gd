extends SceneTree

# EL SPEEDER DE OTRO JUGADOR, EN EL JUEGO REAL
#
#     DESIERTO=1 ALTO=6 JINETE=1 VENTANA=1 SCRIPT=speeder_remoto_juego_real FOTOS=<dir> node server/tests/carga_cliente_real.js
#
# "Jinete" (_companero_speeder.js) desembarca cerca, deja el speeder
# aparcado 8 s y luego da vueltas montado. Comprueba que aqui se ve su
# speeder (aparcado y luego con el jinete), que se mueve, que su avatar a
# pie no se queda andando al lado y que su bodega se ve vacia.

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
	var otro: Node3D = null
	var sp: Node3D = null
	var cam := Camera3D.new()
	cam.fov = 55.0
	get_root().add_child(cam)
	var vio_aparcado := false
	var vio_montado := false
	var recorrido := 0.0
	var antes := Vector3.INF
	for i in 70:
		await _seg(0.5)
		for id in _main.active_ships:
			var n = _main.active_ships[id]
			if is_instance_valid(n) and n != nave and n.get("entity_type") == "ship" and n.get("speeder_remoto") != null:
				otro = n
		if otro == null:
			continue
		sp = otro.speeder_remoto
		if not is_instance_valid(sp):
			continue
		if not sp.montado:
			vio_aparcado = true
		else:
			if not vio_montado:
				comprueba("su avatar a pie, oculto", otro.avatar_a_pie == null or not otro.avatar_a_pie.visible)
				comprueba("su bodega, vacia", otro.speeder_bodega == null or not otro.speeder_bodega.visible)
			vio_montado = true
			if antes != Vector3.INF:
				recorrido += sp.global_position.distance_to(antes)
			antes = sp.global_position
		# Camara propia: a 9 m del speeder, por fuera del circulo.
		var up: Vector3 = sp.arriba
		var fuera: Vector3 = (sp.global_position - otro.global_position)
		fuera = (fuera - up * fuera.dot(up)).normalized()
		cam.global_position = sp.global_position + fuera * 8.0 + up * 2.5 - sp.adelante * 3.0
		cam.look_at(sp.global_position + up * 0.8, up)
		cam.make_current()
		if i == 12 or i == 40 or i == 55:
			await _foto("remoto_%d" % i)
	comprueba("ve su speeder aparcado", vio_aparcado)
	comprueba("lo ve montado", vio_montado)
	comprueba("se mueve", recorrido > 100.0, "%.0f m" % recorrido)
	comprueba("el jinete, vestido y visible", sp != null and sp.jinete != null and sp.jinete.visible)
	print("--- fallos: ", fallos)
	quit(fallos)
