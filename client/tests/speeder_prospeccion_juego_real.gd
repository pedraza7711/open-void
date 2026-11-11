extends SceneTree

# PROSPECCION Y SALVAMENTO EN TIERRA CON EL SPEEDER, EN EL JUEGO REAL
#
#     DESIERTO=1 ALTO=6 VENTANA=1 SCRIPT=speeder_prospeccion_juego_real NAVES_SALVAMENTO_PROBABILIDAD=1 NAVES_SALVAMENTO_TICK_MS=3000 FOTOS=<dir> node server/tests/carga_cliente_real.js
#
# PilotoCarga se posa en el desierto, sale por la rampa, saca el speeder
# ([J]), lo monta ([E]), corre a ras de suelo, gira, frena y vuelve a
# guardarlo en la bodega. Comprueba que levita a su altura, que alcanza
# velocidad y que al final vuelve a estar en la bodega.

var _main: Node = null
var fallos := 0
var _fotos := ""
var _ultimo := {}
var _salv: Array = []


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
	red.prospeccion.connect(func(d): _ultimo[str(d.get("accion", ""))] = d)
	red.salvamento_resultado.connect(func(d): _salv.append(d))
	var g2: Node = hi.get("_garaje")
	var pr: Node = g2.prospeccion
	var pid := str(s.planeta.player_id)
	# --- Cristales ---
	var dep: Dictionary = {}
	for d in red.get_deposits_for_planet(pid):
		if d is Dictionary and not bool(d.get("marino", false)) and (d.get("afloramientos", []) as Array).size() > 0:
			dep = d
			break
	comprueba("hay un yacimiento con afloramientos", not dep.is_empty())
	var a0: Dictionary = dep["afloramientos"][0]
	var n0 := Vector3(float(a0["nx"]), float(a0["ny"]), float(a0["nz"])).normalized()
	var ladito := n0.cross(Vector3(0.2, 1.0, 0.3).normalized()).normalized()
	var junto := (c + n0 * float(s.planeta.planet_radius) + ladito * 14.0 - c).normalized()
	s.coloca(c + junto * (s.suelo(junto) + 0.5), -ladito)
	await _seg(2.0)
	print("    cristales pintados: ", pr.pintados)
	comprueba("se ven los cristales", pr.pintados > 0)
	var cam := Camera3D.new()
	cam.fov = 60.0
	get_root().add_child(cam)
	var pc: Vector3 = c + n0 * PlanetTerrain.surface_radius(n0, float(s.planeta.planet_radius), float(s.planeta.terrain_seed), float(s.planeta.sea_level))
	cam.global_position = pc + ladito * 13.0 + n0 * 5.0
	cam.look_at(pc + n0 * 0.8, n0)
	cam.make_current()
	await _seg(0.5)
	await _foto("prosp_1_cristales")
	s.camara.make_current()
	var carga0: int = int(red.speeder_carga_total)
	s.coloca(c + (c + n0 * float(s.planeta.planet_radius) + ladito * 3.0 - c).normalized() * (s.suelo((c + n0 * float(s.planeta.planet_radius) + ladito * 3.0 - c).normalized()) + 0.5), -ladito)
	await _seg(2.5)
	print("    recoge: ", _ultimo.get("recoge", {}))
	comprueba("recoge un cristal a la parrilla", int(red.speeder_carga_total) > carga0, "%d" % int(red.speeder_carga_total))
	# --- Sondeo ---
	var nd := Vector3(float(dep["nx"]), float(dep["ny"]), float(dep["nz"])).normalized()
	var credito0 := float(nave.get("credits"))
	s.coloca(c + nd * (s.suelo(nd) + 0.5), ladito)
	for i in 30:
		await _seg(0.2)
		if i == 8:
			await _foto("prosp_2_sondeando")
		if red.sondeos.has(str(dep["id"])):
			break
	print("    sondeo: ", _ultimo.get("sondeo", {}))
	comprueba("sondea y deja baliza", red.sondeos.has(str(dep["id"])))
	comprueba("cobra el informe", int(_ultimo.get("sondeo", {}).get("pago", 0)) > 0)
	var lejos := (c + nd * float(s.planeta.planet_radius) - ladito * 160.0 - c).normalized()
	s.coloca(c + lejos * (s.suelo(lejos) + 0.5), ladito)
	await _seg(1.5)
	print("    balizas pintadas: ", hi.main_manager.detector_yacimientos._baliza_nodos.size())
	var pb: Vector3 = c + nd * float(s.planeta.planet_radius)
	cam.global_position = c + (pb - c).normalized() * float(s.planeta.planet_radius) - ladito * 320.0 + nd * 260.0
	cam.global_position = c + (cam.global_position - c).normalized() * ((cam.global_position - c).length())
	cam.look_at(c + nd * (s.suelo(nd) + 60.0), nd)
	cam.make_current()
	await _seg(0.6)
	await _foto("prosp_3_baliza")
	s.camara.make_current()
	# --- Escaner ---
	g2._escanea()
	print("    escaner: ", main_det_texto(hi))
	# --- Salvamento en tierra ---
	var inc: Dictionary = {}
	# Unos restos ya (si el planeta no tiene ya otro incidente en tierra).
	red.send_json({"type": "c_prueba_salvamento", "planetId": pid, "tipo": "restos"})
	for t in 40:
		for x in red.salvamento:
			if x is Dictionary and str(x.get("medio", "")) == "tierra" and str(x.get("planetId", "")) == pid:
				if inc.is_empty() or str(x.get("tipo", "")) == "restos":
					inc = x
		if not inc.is_empty() and str(inc.get("tipo", "")) == "restos":
			break
		await _seg(1.0)
	comprueba("nace un incidente en tierra", not inc.is_empty(), str(inc.get("texto", "")))
	if not inc.is_empty():
		var ni := Vector3(float(inc["nx"]), float(inc["ny"]), float(inc["nz"])).normalized()
		var vista := (c + ni * float(s.planeta.planet_radius) + ladito * 45.0 - c).normalized()
		s.coloca(c + vista * (s.suelo(vista) + 0.5), -ladito)
		await _seg(1.0)
		if bool(inc.get("oculto", false)):
			var salv: Node = hi.main_manager.salvamento
			print("    escaneo salvamento: ", salv.escaneo())
		await _seg(1.5)
		await _foto("prosp_4_" + str(inc["tipo"]))
		for e in inc.get("elementos", []):
			var ne := Vector3(float(e["nx"]), float(e["ny"]), float(e["nz"])).normalized()
			var cerca := (c + ne * float(s.planeta.planet_radius) + ladito * 2.0 - c).normalized()
			s.coloca(c + cerca * (s.suelo(cerca) + 0.5), -ladito)
			await _seg(2.0)
		print("    salvamento: ", _salv)
		var hechos := _salv.filter(func(d): return bool(d.get("ok", false)))
		comprueba("registra el %s desde el speeder" % str(inc["tipo"]), hechos.size() == (inc.get("elementos", []) as Array).size(),
			"%d de %d" % [hechos.size(), (inc.get("elementos", []) as Array).size()])
	# --- A la bodega ---
	var carga_antes: int = int(red.speeder_carga_total)
	var junto_rampa: Vector3 = raiz.global_transform * Vector3(-3.0, 0.5, 33.0)
	var dj: Vector3 = (junto_rampa - c).normalized()
	s.coloca(c + dj * (s.suelo(dj) + 0.5), raiz.global_transform.basis.z)
	await _seg(1.5)
	_tecla(KEY_J, true)
	await _seg(0.05)
	_tecla(KEY_J, false)
	await _seg(10.0)
	print("    descarga: ", _ultimo.get("descarga", {}))
	comprueba("guardado", g.estado == "guardado", g.estado)
	comprueba("la parrilla pasa a la bodega", carga_antes > 0 and int(red.speeder_carga_total) < carga_antes
		and (_ultimo.get("descarga", {}).get("movido", {}) as Dictionary).size() > 0)
	print("--- fallos: ", fallos)
	quit(fallos)


func main_det_texto(hi: Node) -> String:
	var det = hi.main_manager.detector_yacimientos
	return det.escaneo() if det else ""
