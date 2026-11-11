extends SceneTree

# FPS A PIE EN EL HANGAR DE UNA CIUDAD, ACERCANDOSE A LA CABINA (con ventana)
#
#     CIUDAD=1 SCRIPT=hangar_cabina_fps VENTANA=1 FOTOS=<dir> node server/tests/carga_cliente_real.js
#
# Aterriza en la ciudad, la plataforma baja la nave y el piloto sale a pie a la
# bahia; pide la nave en el terminal y, con ella esperando en la plataforma, mide
# los fps de pie a varias distancias del morro. Junto al morro apaga una a una las
# piezas de la nave para ver cual cuesta.

var fallos := 0
var _red: Node
var _main: Node
var _nave: Node3D
var _ultima := -10000


func comprueba(n: String, c: bool, d: String = "") -> void:
	if not c:
		fallos += 1
	print("  ", "OK  " if c else "MAL ", " ", n, "   ", d)


func _initialize() -> void:
	get_root().size = Vector2i(1600, 900)
	Engine.max_fps = 0
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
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


func _foto(nombre: String) -> void:
	var dir := OS.get_environment("FOTOS")
	if dir == "" or DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	get_root().get_texture().get_image().save_png(dir.path_join(nombre + ".png"))


func _mide(que: String) -> float:
	await _dura(0.4)
	var tiempos: Array = []
	var t_ant := Time.get_ticks_usec()
	for i in 120:
		await process_frame
		var t := Time.get_ticks_usec()
		tiempos.append((t - t_ant) / 1000.0)
		t_ant = t
	tiempos.sort()
	var media := 0.0
	for x in tiempos:
		media += x
	media /= tiempos.size()
	var fis := Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0
	var pro := Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0
	var dc := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
	var tri := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)
	print("  MEDIDA %-44s %6.1f fps  (peor 5%% %5.1f ms)  %5d llamadas  %8d prim  fisica %.1f ms  proceso %.1f ms" % [que,
		1000.0 / media, tiempos[int(tiempos.size() * 0.95)], dc, tri, fis, pro])
	return 1000.0 / media


func _camina(piloto: CharacterBody3D, hg: Node3D, cabina: Vector3, arriba: Vector3, suelo_y: float, que: String) -> void:
	var pos: Vector3 = _suelo(hg, 12.0, 0.0)
	piloto.aparece(pos, arriba, cabina - pos)
	await _dura(0.8)
	piloto.usar_mando = true
	piloto.mando = Vector2(0.0, 1.0)
	var peor := 0.0
	var suma := 0.0
	var n := 0
	var t_ant := Time.get_ticks_usec()
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 5000:
		await process_frame
		var t := Time.get_ticks_usec()
		var ms := (t - t_ant) / 1000.0
		t_ant = t
		peor = maxf(peor, ms)
		suma += ms
		n += 1
	piloto.mando = Vector2.ZERO
	piloto.usar_mando = false
	var d: float = hg.to_local(piloto.global_position).distance_to(hg.to_local(cabina))
	print("  MEDIDA   empieza en hangar %s, acaba en %s (cabina %s)" % [hg.to_local(pos), hg.to_local(piloto.global_position),
		hg.to_local(cabina)])
	await _foto("fin_del_paseo")
	print("  MEDIDA camina a la cabina, %-34s %6.1f fps medios  peor %6.1f ms  acaba a %.1f de la cabina" % [que,
		1000.0 * n / suma, peor, d])
	var subio: float = hg.to_local(piloto.global_position).y - hg.to_local(pos).y
	comprueba("y no se sube encima de la nave", subio < 0.4, "sube %.2f" % subio)
	comprueba("caminando hasta la cabina va fluido", 1000.0 * n / suma > 60.0 and peor < 50.0,
		"%.0f fps, peor %.0f ms" % [1000.0 * n / suma, peor])


# El suelo de la bahia (o de la plataforma) bajo un punto del hangar.
func _suelo(hg: Node3D, x: float, z: float) -> Vector3:
	var ss := get_root().world_3d.direct_space_state
	var q := PhysicsRayQueryParameters3D.create(hg.to_global(Vector3(x, 3.0, z)), hg.to_global(Vector3(x, -12.0, z)), 4)
	var r := ss.intersect_ray(q)
	return (r["position"] as Vector3) + hg.global_transform.basis.y.normalized() * 0.05 if not r.is_empty() else hg.to_global(Vector3(x, 0.0, z))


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
	comprueba("la nave aparece sobre la ciudad", lista)
	if not lista:
		_fin()
		return
	await _dura(2.0)
	_red.send_land()
	var modo = _main.get("modo_a_pie")
	var a_pie := await _espera(func(): return modo != null and modo.a_pie(), 90.0)
	comprueba("aterriza y sale a pie a la bahia", a_pie, "fase %s" % _nave.hangar_fase)
	if not a_pie:
		_fin()
		return
	await _dura(1.0)
	await _mide("a pie junto al terminal, sin nave")
	# La plataforma tiene que volver vacia a la cubierta antes de atender otra
	# peticion: se insiste hasta que la acepta.
	var en_bahia := await _espera(func():
		var f := str(_nave.hangar_fase)
		if not f.begins_with("pedida") and f != "carga" and f != "plataforma" \
				and Time.get_ticks_msec() - _ultima > 2000:
			_ultima = Time.get_ticks_msec()
			_red.send_hangar_pedir()
		return f == "plataforma" and not _nave.guardada, 60.0)
	comprueba("la nave sube a la bahia", en_bahia, "fase %s" % _nave.hangar_fase)
	if not en_bahia:
		_fin()
		return
	await _dura(1.5)

	var piloto: CharacterBody3D = modo.piloto
	var hg: Node3D = modo._hangar(_nave)
	var arriba: Vector3 = hg.global_transform.basis.y.normalized()
	var cabina: Vector3 = _nave.to_global(Vector3(0.0, 1.0, 14.0))
	var cab_local: Vector3 = hg.to_local(cabina)
	var morro_local: Vector3 = hg.to_local(_nave.to_global(Vector3(0.0, 0.0, 19.0)))
	print("  MEDIDA   cabina en coords del hangar %s, morro %s" % [cab_local, morro_local])
	# Rejilla dentro de la bahia (|x|,|z| < 14), mirando a la cabina.
	var suelo_y: float = hg.to_local(piloto.global_position).y
	print("  MEDIDA   pies en el terminal %.2f, suelo junto al morro %.2f" % [suelo_y, hg.to_local(_suelo(hg, 8.0, 0.0)).y])
	for x in [-10.0, 0.0, 10.0]:
		for z in [-10.0, 0.0, 10.0]:
			var pos: Vector3 = _suelo(hg, x, z)
			piloto.aparece(pos, arriba, cabina - pos)
			await _dura(1.0)
			var real: Vector3 = hg.to_local(piloto.global_position)
			var d := real.distance_to(cab_local)
			await _mide("hangar (%5.1f, %5.1f) a %4.1f m de la cabina" % [real.x, real.z, d])
	var ss := get_root().world_3d.direct_space_state
	for yy in [0.0, 0.5, 1.5, 2.5]:
		var y0: float = hg.to_local(_suelo(hg, 12.0, 0.0)).y
		var q := PhysicsRayQueryParameters3D.create(hg.to_global(Vector3(14.0, y0 + yy, 0.0)), hg.to_global(Vector3(-14.0, y0 + yy, 0.0)), 16)
		var r := ss.intersect_ray(q)
		print("  MEDIDA   rayo casco a y+%.1f: %s" % [yy, (str(hg.to_local(r["position"])) + " " + str(r["collider"].name)) if not r.is_empty() else "NADA"])
	for nn in _nave.find_children("Colision_*", "StaticBody3D", true, false):
		print("  MEDIDA   ", nn.name, " capa ", nn.collision_layer, " hijos ", nn.get_child_count())
	print("  MEDIDA   nave posada ", _nave.is_landed)
	# Caminando de verdad hacia la cabina desde (10, 0), como un jugador.
	await _camina(piloto, hg, cabina, arriba, suelo_y, "casco completo")
	var formas := 0
	for n in _nave.find_children("Colision_Freelancer_Exterior", "StaticBody3D", true, false):
		formas = n.get_child_count()
	print("  MEDIDA   colision del casco: %d formas" % formas)
	# Y quieto, pegado a la cabina (el peor sitio con el trimesh).
	var pos4: Vector3 = _suelo(hg, 7.5, 0.0)
	piloto.aparece(pos4, arriba, cabina - pos4)
	var fps := await _mide("quieto junto a la cabina")
	comprueba("junto a la cabina no se hunde el juego", fps > 60.0, "%.0f fps" % fps)
	_fin()
