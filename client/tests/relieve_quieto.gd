extends SceneTree

# ¿SE MUEVE EL SUELO CON LA NAVE QUIETA? (queja del 27/10: "el terreno como que se baja y se sube")
#     DESIERTO=1 DESIERTO_DIR=x,y,z ALTO=12 SCRIPT=relieve_quieto VENTANA=1 node server/tests/carga_cliente_real.js
#     (SIN_MANADAS=1 para comparar)
# Espera a que la nave se pose y durante 40 s mide la altura DIBUJADA del suelo (altura_vista) en
# puntos fijos a 0, 60, 250, 1000 y 3000 m, cuenta cuántas veces se rehace el parche del relieve y
# apunta dónde estaba la cámara cada vez.

var _main: Node


func _initialize() -> void:
	get_root().size = Vector2i(1280, 720)
	create_timer(300.0).timeout.connect(func(): quit(1))
	_arranca.call_deferred()


func _arranca() -> void:
	var red: Node = get_root().get_node("NetworkManager")
	_main = (load("res://scenes/Main.tscn") as PackedScene).instantiate()
	get_root().add_child(_main)
	await create_timer(0.5).timeout
	if not red.is_connected_to_host:
		red.socket.connect_to_url(red.server_url)
	var t0 := Time.get_ticks_msec()
	while not red.is_connected_to_host and Time.get_ticks_msec() - t0 < 20000:
		await process_frame
	red.send_json({"type": "c_auth", "name": "PilotoCarga", "password": "BancoIFCS123"})
	await create_timer(30.0).timeout
	var nave: Node3D = _main.get("local_ship_node")
	var sup: Node = null
	var mejor := INF
	for n in get_root().find_children("*", "Node3D", true, false):
		if n.has_method("altura_vista") and n.get("planet_radius") != null:
			var a: float = (n as Node3D).to_local(nave.global_position).length() - float(n.planet_radius)
			if a < mejor:
				mejor = a
				sup = n
	if sup == null:
		print("MAL sin PlanetSurface")
		quit(1)
		return
	var nd: Vector3 = (sup as Node3D).to_local(nave.global_position).normalized()
	var eje := Vector3.UP if absf(nd.y) < 0.9 else Vector3.RIGHT
	var tg := eje.cross(nd).normalized()
	var R: float = sup.planet_radius
	var puntos: Array = []
	for m in [0.0, 60.0, 250.0, 1000.0, 3000.0]:
		puntos.append((nd + tg * (m / R)).normalized())
	var ultimo: Array = []
	var peor_salto: Array = [0.0, 0.0, 0.0, 0.0, 0.0]
	var minimo: Array = [INF, INF, INF, INF, INF]
	var maximo: Array = [-INF, -INF, -INF, -INF, -INF]
	var rehechos := 0
	var morph_ant := 1.0
	print("  al empezar: parche de %.0f m de medio lado; bajo la nave dibujado-exacto %.2f m" % [
		float(sup.get("_patch_half_size")), sup.altura_vista(nd) - PlanetTerrain.surface_radius(nd, R, sup.terrain_seed, sup.sea_level)])
	var t_ini := Time.get_ticks_msec()
	var cam_ant := Vector3.ZERO
	while Time.get_ticks_msec() - t_ini < 40000:
		await process_frame
		var m: float = sup.get("_morph")
		if m < morph_ant - 0.001 and morph_ant >= 0.999:
			rehechos += 1
			var cam := root.get_viewport().get_camera_3d()
			var cl: Vector3 = (sup as Node3D).to_local(cam.global_position)
			print("  parche rehecho a los %.1f s: cámara a %.1f m del suelo; parche de %.0f m de medio lado; bajo la nave dibujado-exacto %.2f m" % [
				(Time.get_ticks_msec() - t_ini) / 1000.0, cl.length() - PlanetTerrain.surface_radius(cl.normalized(), R, sup.terrain_seed, sup.sea_level),
				float(sup.get("_patch_half_size")), sup.altura_vista(nd) - PlanetTerrain.surface_radius(nd, R, sup.terrain_seed, sup.sea_level)])
			cam_ant = cl
		morph_ant = m
		for i in puntos.size():
			var h: float = sup.altura_vista(puntos[i])
			if h <= 0.0:
				continue
			if ultimo.size() == puntos.size():
				peor_salto[i] = maxf(peor_salto[i], absf(h - float(ultimo[i])))
			minimo[i] = minf(minimo[i], h)
			maximo[i] = maxf(maximo[i], h)
		ultimo = []
		for p in puntos:
			ultimo.append(sup.altura_vista(p))
	print("  al acabar: parche de %.0f m de medio lado; bajo la nave dibujado-exacto %.2f m" % [
		float(sup.get("_patch_half_size")), sup.altura_vista(nd) - PlanetTerrain.surface_radius(nd, R, sup.terrain_seed, sup.sea_level)])
	print("  manadas: %s" % ("APAGADAS" if OS.get_environment("SIN_MANADAS") == "1" else "encendidas"))
	print("  parche rehecho %d veces en 40 s" % rehechos)
	var dist := [0, 60, 250, 1000, 3000]
	for i in puntos.size():
		print("  a %4d m: el suelo varía %.2f m (salto mayor por fotograma %.2f m)" % [dist[i], float(maximo[i]) - float(minimo[i]), peor_salto[i]])
	print("OK fin")
	quit(0)
