extends SceneTree

# LA POSE DE NADO DE OTRO JUGADOR, EN EL JUEGO REAL
#
#     MAR=1 NADADOR=1 VENTANA=1 SCRIPT=nadador_remoto FOTOS=<dir> node server/tests/carga_cliente_real.js
#
# PilotoCarga amariza, sale por la escotilla y mira en tercera persona al
# otro piloto (_companero_nadador.js), que flota, nada en circulo y bucea.
# Comprueba que su avatar pasa por Flotar y Nadar (AvatarPersonaje.nada).

var _main: Node = null
var fallos := 0


func _initialize() -> void:
	get_root().size = Vector2i(1280, 720)
	_arranca.call_deferred()


func _seg(s: float) -> void:
	await create_timer(s).timeout


func comprueba(n: String, c: bool, d: String = "") -> void:
	if not c:
		fallos += 1
	print("  ", "OK  " if c else "MAL ", " ", n, "   ", d)


func _arranca() -> void:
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
	while Time.get_ticks_msec() - t0 < 60000:
		await _seg(0.5)
		nave = _main.get("local_ship_node")
		if is_instance_valid(nave) and bool(nave.get("is_landed")):
			break
	await _seg(3.0)
	_main.dock_in_hangar()
	await _seg(3.0)
	var hi: Node = _main.get("current_hangar_node")
	hi._sale_por_escotilla()
	await _seg(2.0)
	var p: CharacterBody3D = hi.get("fps_pilot")
	var vt := p.find_child("VistaTercera", true, false)
	if vt and OS.get_environment("TERCERA") != "":
		vt.alterna()
	var fotos := OS.get_environment("FOTOS")
	var vistas := {}
	var alturas: Array = []
	for i in 60:
		await _seg(0.5)
		var otro: Node3D = null
		for id in _main.active_ships:
			var n = _main.active_ships[id]
			if is_instance_valid(n) and n != nave and n.get("entity_type") == "ship" and bool(n.get("is_on_foot")):
				otro = n
		if otro == null:
			print("    t=%.1f sin nadador a pie" % (i * 0.5))
			continue
		var av: Node3D = otro.get("avatar_a_pie")
		var malla = otro.get("_malla_avatar")
		var anim := ""
		if malla and malla.animador:
			anim = str(malla.animador.current_animation)
		vistas[anim] = true
		# Donde esta respecto a NUESTRA ola: pies 1,5 m bajo ella (+ buceo).
		var planeta: Node3D = nave._busca_planeta()
		var c: Vector3 = planeta.global_position
		var r: float = float(planeta.get("planet_radius"))
		var rs: float = r + 18.0 + float(planeta.get("sea_level")) * r * 0.045
		var lam: float = rs + preload("res://scripts/OlasMar.gd").altura_en(planeta, av.global_position)
		var bajo: float = lam - av.global_position.distance_to(c)
		var quiero: float = 1.5 + float(otro.get("_pie_buceo"))
		if int(otro.get("_pie_nado")) > 0:
			alturas.append(absf(bajo - quiero))
		print("    t=%.1f nado=%d anim=%s dist=%.1f bajo_ola=%.2f (quiero %.2f)" % [i * 0.5, int(otro.get("_pie_nado")), anim,
			p.global_position.distance_to(av.global_position), bajo, quiero])
		var arriba: Vector3 = p.up_direction
		if not vistas.has("_cerca"):
			# Junto a el, al lado contrario de la nave propia: que no la tape.
			vistas["_cerca"] = true
			var lejos: Vector3 = av.global_position - nave.global_position
			lejos = (lejos - arriba * lejos.dot(arriba)).normalized()
			p.setup_orientation(arriba, av.global_position + lejos * 9.0, av.global_position)
			continue
		# Mirarle: el piloto gira hacia el (la camara de tercera va detras).
		var hacia: Vector3 = av.global_position - p.global_position
		hacia -= arriba * hacia.dot(arriba)
		if hacia.length() > 0.5:
			p.setup_orientation(arriba, p.global_position, p.global_position + hacia)
		if fotos != "" and i % 3 == 0:
			# Una camara aparte, 4 m por encima y 6 m por detras de el: a ras
			# de agua las olas lo tapan.
			var cam_juego := get_root().get_camera_3d()
			var cam := Camera3D.new()
			_main.add_child(cam)
			var atras: Vector3 = -av.global_basis.z
			atras = (atras - arriba * atras.dot(arriba)).normalized()
			cam.global_position = av.global_position + arriba * 4.0 - atras * 6.0
			cam.look_at(av.global_position + arriba * 0.5, arriba)
			cam.current = true
			await RenderingServer.frame_post_draw
			await RenderingServer.frame_post_draw
			DirAccess.make_dir_recursive_absolute(fotos)
			get_root().get_texture().get_image().save_png(fotos + "/remoto_%02d.png" % i)
			cam.queue_free()
			if cam_juego:
				cam_juego.current = true
	vistas.erase("_cerca")
	comprueba("se le ve Flotar", vistas.has("Flotar"))
	comprueba("y Nadar", vistas.has("Nadar"))
	var peor := 0.0
	for x in alturas:
		peor = maxf(peor, x)
	comprueba("sobre nuestras olas, no en el aire", alturas.size() > 10 and peor < 0.6, "peor desvio %.2f m" % peor)
	print("TODO CORRECTO" if fallos == 0 else "%d FALLOS" % fallos)
	quit(0 if fallos == 0 else 1)
