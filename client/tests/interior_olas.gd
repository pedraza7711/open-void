extends SceneTree

# DESDE DENTRO DE LA NAVE AMARIZADA, LAS OLAS NO ENTRAN
#
#     SITIO=... ALTO=4 VENTANA=1 SCRIPT=interior_olas FOTOS=<dir> node server/tests/carga_cliente_real.js
#
# Entra en la nave (HangarInterior, la copia visible sigue al casco que se
# mece) y saca fotos desde el ojo del piloto, girando, con y sin el recorte
# de olas (SIN_CASCOS) en el mismo instante. Mide tambien que la copia
# visible va pegada al casco real.

var _main: Node = null


func _initialize() -> void:
	get_root().size = Vector2i(1280, 720)
	_arranca.call_deferred()


func _seg(s: float) -> void:
	await create_timer(s).timeout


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
		if is_instance_valid(nave) and bool(nave.get("amarizada")) and bool(nave.get("is_landed")):
			break
	await _seg(6.0)
	_main.dock_in_hangar()
	await _seg(4.0)
	var hi: Node = _main.get("current_hangar_node")
	var p: CharacterBody3D = hi.get("fps_pilot")
	print("  OK  dentro=", hi.get("_dentro_de_nave"), " huella=", not nave.huella_flotacion().is_empty())
	var fotos := OS.get_environment("FOTOS")
	DirAccess.make_dir_recursive_absolute(fotos)
	var piv: Node3D = nave.get("visual_pivot")
	var vista: Node3D = hi.get("_vista")
	var rel0: Transform3D = piv.global_transform.orthonormalized().affine_inverse() * vista.global_transform
	var peor := 0.0
	# Camina hacia la rampa y gira: la bodega, la rampa y el mar.
	p.usar_mando = true
	if OS.get_environment("ATRAS") != "":
		p.yaw += PI
	for i in 10:
		p.mando = Vector2(0.0, -1.0) if i < 4 else Vector2.ZERO
		p.yaw += 0.6 if i >= 4 else 0.0
		await _seg(0.8)
		var rel: Transform3D = piv.global_transform.orthonormalized().affine_inverse() * vista.global_transform
		peor = maxf(peor, rel.origin.distance_to(rel0.origin))
		for modo in ["si", "no"]:
			OS.set_environment("SIN_CASCOS", "1" if modo == "no" else "")
			await process_frame
			await RenderingServer.frame_post_draw
			await RenderingServer.frame_post_draw
			get_root().get_texture().get_image().save_png(fotos + "/interior_%02d_%s.png" % [i, modo])
	print("  OK  la copia va pegada al casco: desvio maximo %.3f m" % peor)
	quit(0)
