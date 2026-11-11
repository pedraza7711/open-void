extends SceneTree

# ¿DÓNDE HAY UNA MANADA? Entra en el juego junto a la ciudad, busca con la cuenta del juego
# (ManadasPlaneta.gd, con las vedas de verdad) la manada más cercana que vaya a estar PARADA
# desde dentro de ESPERA s hasta al menos QUEDA s después, e imprime la dirección del punto a
# DIST m de ella, para ponerse ahí con DESIERTO_DIR (carga_cliente_real.js):
#
#     NAVES_ADMINS=PilotoCarga CIUDAD=1 SCRIPT=manadas_donde node server/tests/carga_cliente_real.js
#     -> "  MANADA_DIR x,y,z" y luego:
#     DESIERTO=1 DESIERTO_DIR=x,y,z ALTO=12 JUGAR=1 SCRIPT=estacion_jugar VENTANA=1 node server/tests/carga_cliente_real.js

const ESPERA := 55.0     # s hasta que arranca la partida de verdad
const QUEDA := 60.0      # s que tiene que seguir parada desde entonces
const DIST := 100.0      # m de la manada


func _initialize() -> void:
	create_timer(240.0).timeout.connect(func():
		print("MAL no encontré manada en 240 s")
		quit(1))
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
	var man: Node = null
	var nave: Node3D = null
	while man == null:
		await create_timer(1.0).timeout
		nave = main.get("local_ship_node")
		if nave != null:
			# el del planeta donde está la nave (hay uno por planeta y luna cargados)
			man = _manadas_de(nave)
	var cont: Node3D = man.get_parent()
	var nd: Vector3 = cont.to_local(nave.global_position).normalized()
	var t: float = man.CARAVANAS.ahora()
	var mejor: Dictionary = {}
	var mejor_d := INF
	var vistas := {}
	var radio := 20000.0
	var paso: float = man.CELDA * 0.5
	var x := -radio
	while x <= radio:
		var y := -radio
		while y <= radio:
			var c: Vector3i = man._celda(man._mueve_dir(nd, x, y))
			if not vistas.has(c):
				vistas[c] = true
				var M: Dictionary = man._manada(c)
				if not M.is_empty():
					man._prepara(M)
					var e1: Dictionary = man._estado(M, t + ESPERA)
					var e2: Dictionary = man._estado(M, t + ESPERA + QUEDA)
					if not bool(e1["anda"]) and int(e1["tramo"]) == int(e2["tramo"]):
						var dist: float = (e1["d"] as Vector3).angle_to(nd) * float(man.planet_radius)
						if dist < mejor_d:
							mejor_d = dist
							mejor = {"M": M, "e": e1}
			y += paso
		x += paso
	if mejor.is_empty():
		print("MAL ninguna manada parada lo bastante cerca")
		quit(1)
		return
	var E: Dictionary = mejor["e"]
	var d: Vector3 = E["d"]
	# a DIST m, por el lado contrario a su rumbo de llegada (la ves de frente)
	var tg: Vector3 = E["rumbo"]
	var donde: Vector3 = (d + tg * (DIST / float(man.planet_radius))).normalized()
	print("  MANADA %s a %.1f km de la ciudad, %d yermones, parada %.0f s más" % [mejor["M"]["clave"], mejor_d / 1000.0,
		(mejor["M"]["miembros"] as Array).size(), float(E["dur"]) - float(E["dentro"])])
	print("  MANADA_DIR %.9f,%.9f,%.9f" % [donde.x, donde.y, donde.z])
	print("OK manada encontrada")
	quit(0)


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
