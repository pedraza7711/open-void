extends SceneTree

# ¿HAY YERMONES DONDE HA APARECIDO LA NAVE? Para comprobar que DESIERTO_DIR (marco del servidor)
# y la cuenta de ManadasPlaneta.gd (marco del planeta en el cliente) hablan del mismo sitio.
#     DESIERTO=1 DESIERTO_DIR=x,y,z ALTO=12 SCRIPT=manadas_aqui node server/tests/carga_cliente_real.js
# Con JUGAR=1 te deja jugar y cada 10 s apunta a qué distancia está el yermón más cercano.

func _initialize() -> void:
	get_root().size = Vector2i(1600, 900)
	_arranca.call_deferred()


func _arranca() -> void:
	var red: Node = get_root().get_node("NetworkManager")
	var main: Node = (load("res://scenes/Main.tscn") as PackedScene).instantiate()
	get_root().add_child(main)
	await create_timer(0.5).timeout
	if not red.is_connected_to_host:
		red.socket.connect_to_url(red.server_url)
	var t0 := Time.get_ticks_msec()
	while not red.is_connected_to_host and Time.get_ticks_msec() - t0 < 20000:
		await process_frame
	red.send_json({"type": "c_auth", "name": "PilotoCarga", "password": "BancoIFCS123"})
	var vueltas := 0
	while true:
		await create_timer(10.0 if OS.get_environment("JUGAR") == "1" else 4.0).timeout
		vueltas += 1
		var nave: Node3D = main.get("local_ship_node")
		var man: Node = null
		# el del planeta donde está la nave (hay uno por planeta y luna cargados)
		man = _manadas_de(nave)
		if nave == null or man == null:
			print("  [%d] aún sin nave o sin ManadasPlaneta" % vueltas)
			continue
		var cont: Node3D = man.get_parent()
		var nd: Vector3 = cont.to_local(nave.global_position).normalized()
		var esperada := OS.get_environment("DESIERTO_DIR_USADA")
		var mejor := INF
		var anim := ""
		for y in get_nodes_in_group("yermon"):
			var dd := (y as Node3D).global_position.distance_to(nave.global_position)
			if dd < mejor:
				mejor = dd
				anim = y.anim
		print("  [%d] nave en dir %s (pedida %s), alto %.0f m; %d yermones montados, el más cercano a %.0f m (%s)" % [
			vueltas, nd, esperada, cont.to_local(nave.global_position).length() - man._suelo(nd),
			get_nodes_in_group("yermon").size(), mejor, anim])
		if vueltas == 2:
			var c := OS.get_environment("PLANETA_CENTRO").split(",")
			print("  contenedor: pos=%s escala=%s giro=%s  nave global=%s  centro servidor=%s  radio=%.0f" % [
				cont.global_position, cont.global_basis.get_scale(), cont.global_basis.get_euler() * 57.2958,
				nave.global_position, c, man.planet_radius])
			if c.size() == 3:
				var C := Vector3(float(c[0]), float(c[1]), float(c[2]))
				print("  dir desde el centro del servidor: %s  dist %.0f" % [(nave.global_position - C).normalized(), (nave.global_position - C).length()])
			var cam := root.get_viewport().get_camera_3d()
			if cam:
				print("  cámara global=%s" % cam.global_position)
		if OS.get_environment("JUGAR") != "1" and vueltas >= 3:
			print("OK fin")
			quit(0)
			return


## El ManadasPlaneta del cuerpo más cercano a la nave: hay uno por cada planeta y luna cargados, y
## coger el primero del grupo daba el de una luna (la manada salía en otro astro).
func _manadas_de(nave: Node3D) -> Node:
	if nave == null:
		return null
	var mejor: Node = null
	var alto := INF
	for m in get_nodes_in_group("manadas_planeta"):
		var a: float = (m as Node3D).get_parent().to_local(nave.global_position).length() - float(m.planet_radius)
		if a < alto:
			alto = a
			mejor = m
	return mejor
