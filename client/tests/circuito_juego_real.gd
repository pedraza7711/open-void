extends SceneTree

# UN CIRCUITO DE CARRERAS DE SPEEDERS, EN EL JUEGO REAL
#
#     CIRCUITO=1 CREDITOS=1000 NAVES_CARRERA_INSCRIPCION_S=8 NAVES_CARRERA_VUELTAS=1 NAVES_CARRERA_EXHIBICION_S=0 \
#       VENTANA=1 SCRIPT=circuito_juego_real FOTOS=<dir> node server/tests/carga_cliente_real.js
#
# PilotoCarga se posa dentro del lazo del circuito de Jita Prime I, saca el
# speeder y lo monta. Fotos del circuito (desde arriba, el portico, una
# grada, un arco, los boxes), el panel [B], la inscripcion, la parrilla con
# los de la casa y el semaforo, y una vuelta entera con un piloto
# automatico que sigue la pista (rodeando lo que haya en ella), hasta la
# tabla de resultados. Comprueba que el circuito se monta, que la pista
# queda sin arboles, que los de la casa corren, que el speeder va en modo
# carrera y que la carrera termina con el piloto clasificado.

var _main: Node = null
var fallos := 0
var _fotos := ""
var _cam_foto: Camera3D = null
var _ultimo_perf := -1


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


## Una foto con una camara puesta a mano (desde, mirando a), y vuelta a la del speeder.
func _foto_desde(nombre: String, desde: Vector3, hacia: Vector3, arriba: Vector3, s: Node3D) -> void:
	if _cam_foto == null:
		_cam_foto = Camera3D.new()
		_cam_foto.fov = 60.0
		_cam_foto.far = 60000.0
		_cam_foto.near = 0.2
		get_root().add_child(_cam_foto)
	_cam_foto.global_position = desde
	_cam_foto.look_at(hacia, arriba)
	_cam_foto.make_current()
	await _seg(1.2)
	await _foto(nombre)
	if s and s.get("camara"):
		(s.camara as Camera3D).make_current()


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
	# El circuito, montado.
	var cc: Node = null
	var e: Dictionary = {}
	t0 = Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 30000:
		cc = get_first_node_in_group("circuitos_carreras")
		var quiero := OS.get_environment("CIRCUITO_ID")
		cc = null
		for nodo in get_nodes_in_group("circuitos_carreras"):
			for en in nodo.entradas():
				if quiero == "" or str((en["datos"] as Dictionary).get("id", "")) == quiero:
					cc = nodo
					e = en
		if cc and not e.is_empty():
			if e["nodo"] != null and not bool(e["obra"]):
				break
		await _seg(0.5)
	comprueba("el circuito se monta", not e.is_empty() and e["nodo"] != null,
		str((e.get("datos", {}) as Dictionary).get("nombre", "")) if not e.is_empty() else "")
	if e.is_empty():
		quit(1)
		return
	var pl: Dictionary = (e["datos"] as Dictionary).get("plano", {})
	print("    %s: %.0f m, %d puertas, %d arcos, %d obstaculos" % [str(pl.get("nombre", "")), float(e["L"]),
		(pl.get("puertas", []) as Array).size(), (pl.get("arcos", []) as Array).size(), (pl.get("obst", []) as Array).size()])
	await _seg(3.0)
	_main.dock_in_hangar()
	await _seg(3.0)
	var hi: Node = _main.get("current_hangar_node")
	hi._sale_por_escotilla()
	await _seg(2.0)
	var p: CharacterBody3D = hi.get("fps_pilot")
	var g: Node = hi.get("_garaje")
	var raiz: Node3D = nave.nomad_root
	var arriba: Vector3 = p.up_direction
	var fuera: Vector3 = raiz.global_transform * Vector3(7.5, 0.0, 21.0)
	p.global_position = fuera + arriba * 0.3
	p.setup_orientation(arriba, fuera, raiz.global_transform * Vector3(0.0, 1.0, 22.0))
	await _seg(1.0)
	_tecla(KEY_J, true)
	await _seg(0.05)
	_tecla(KEY_J, false)
	await _seg(7.0)
	comprueba("speeder fuera", g.estado == "fuera", g.estado)
	var s: Node3D = g.speeder
	var lado: Vector3 = s.punto_bajada()
	p.global_position = lado
	p.setup_orientation(s.arriba, lado, s.global_position)
	await _seg(0.8)
	comprueba("monta", g.interactua())
	await _seg(1.0)
	var c: Vector3 = s.planeta.global_position
	print("    planeta en ", c, " · centro del circuito ", cc._a_global(e, Vector3.ZERO), " · speeder ", s.global_position)

	# Fotos del circuito.
	var centro: Vector3 = cc.en_pista(e, 0.0, 0.0)
	var up_c: Vector3 = (centro - c).normalized()
	var medio: Vector3 = cc._a_global(e, Vector3.ZERO)
	var up_m: Vector3 = (medio - c).normalized()
	await _foto_desde("1_desde_arriba", centro + up_c * 140.0 + cc.rumbo_en(e, 0.0) * -260.0 + (cc.en_pista(e, 0.0, -40.0) - centro).normalized() * 120.0, medio, up_c, s)
	await _foto_desde("2_portico", cc.en_pista(e, -70.0, 6.0, 5.0), cc.en_pista(e, 10.0, 0.0, 6.0), up_c, s)
	# Una grada y un arco.
	for d in pl.get("deco", []):
		if str(d.get("tipo", "")) == "grada" and not bool(d.get("curva", false)):
			var sg := float(d.get("i", 0)) * float(e["paso"])
			var lado_g := float(d.get("lado", 1))
			await _foto_desde("3_grada", cc.en_pista(e, sg - 25.0, -lado_g * 10.0, 3.0), cc.en_pista(e, sg, lado_g * 25.0, 4.0), up_c, s)
			break
	for a in pl.get("arcos", []):
		var sa := float(a.get("i", 0)) * float(e["paso"])
		await _foto_desde("4_arco", cc.en_pista(e, sa - 70.0, 0.0, 3.0), cc.en_pista(e, sa, 0.0, 10.0), up_c, s)
		break
	for dsf in pl.get("desfiladeros", []):
		var s0 := float(dsf.get("desde", 0)) * float(e["paso"])
		await _foto_desde("4b_desfiladero", cc.en_pista(e, s0 - 45.0, 0.0, 3.0), cc.en_pista(e, s0 + 60.0, 0.0, 5.0), up_c, s)
		break
	if not (pl.get("torres", []) as Array).is_empty():
		var tw: Dictionary = pl["torres"][0]
		var tpos: Vector3 = cc._a_global(e, Vector3(float(tw["x"]), float(tw["y"]) + float(tw["alto"]) * 0.4, float(tw["z"])))
		await _foto_desde("4c_torres", cc.en_pista(e, 0.0, 0.0, 30.0), tpos, up_c, s)
	for d in pl.get("deco", []):
		if str(d.get("tipo", "")) == "boxes":
			var sb := float(d.get("i", 0)) * float(e["paso"])
			var lb := float(d.get("lado", 1))
			await _foto_desde("5_boxes", cc.en_pista(e, sb - 40.0, -lb * 8.0, 6.0), cc.en_pista(e, sb, lb * 40.0, 1.0), up_c, s)
			break
	# La pista, sin arboles ni rocas del sembrado encima.
	var ps = s.planeta.get("planet_surface")
	var en_pista := 0
	if ps and ps.has_method("obstaculos_cerca"):
		var xf: Transform3D = (ps as Node3D).global_transform
		for k in 60:
			var q: Vector3 = cc.en_pista(e, float(k) * float(e["L"]) / 60.0, 0.0)
			for o in ps.obstaculos_cerca(xf.affine_inverse() * q, 12.0):
				en_pista += 1
	comprueba("la pista sin arboles ni rocas del sembrado", en_pista == 0, "%d en la pista" % en_pista)
	if ps:
		var corr: Dictionary = ps.get("_corredor")
		var q0: Vector3 = cc.en_pista(e, 100.0, 0.0)
		var dl: Vector3 = ((ps as Node3D).global_transform.affine_inverse() * q0).normalized()
		var clave := Vector3i((dl * (float(ps.get("planet_radius")) / 8.0)).floor())
		print("    corredor: %d celdas, la pista en s=100 esta: %s, sem_corredor %d, ps xf %s" % [corr.size(), str(corr.has(clave)),
			(ps.get("_sem_corredor") as Dictionary).size(), str((ps as Node3D).global_transform.basis)])

	# A la parrilla: el speeder, en la pista detras de la linea.
	var pos0: Vector3 = cc.en_pista(e, -60.0, 0.0)
	var d0: Vector3 = (pos0 - c).normalized()
	s.coloca(c + d0 * (s.suelo(d0) + 0.5), cc.rumbo_en(e, -60.0))
	await _seg(1.5)
	var hud: Node = get_root().get_node_or_null("CarreraHUD")
	red.carrera.connect(func(d): print("    s_carrera: ", JSON.stringify(d).substr(0, 300)))
	red.carrera_evento.connect(func(d): print("    evento: ", str(d.get("tipo", "")), " ", str(d.get("texto", ""))))
	comprueba("hay HUD de carreras", hud != null)
	hud.abre()
	await _seg(1.5)
	await _foto("6_panel")
	hud.inscribe("carrera")
	await _seg(1.5)
	comprueba("inscrito (modo carrera)", s.modo_carrera, str(hud.yo))
	# A su hueco.
	var hueco := int(hud.get("_hueco"))
	var parr: Array = pl.get("parrilla", [])
	if hueco >= 0 and hueco < parr.size():
		var gh: Dictionary = parr[hueco]
		var sh := float(gh.get("i", 0)) * float(e["paso"])
		if sh > float(e["L"]) * 0.5:
			sh -= float(e["L"])
		var ph: Vector3 = cc.en_pista(e, sh, float(gh.get("lat", 0)))
		var dh: Vector3 = (ph - c).normalized()
		s.coloca(c + dh * (s.suelo(dh) + 0.5), cc.rumbo_en(e, sh))
	await _seg(2.0)
	var rivales := get_nodes_in_group("speeder_carrera").size()
	comprueba("los de la casa en la parrilla", rivales >= 3, "%d" % rivales)
	await _foto("7_parrilla")
	# Semaforo.
	t0 = Time.get_ticks_msec()
	var foto_sem := false
	while Time.get_ticks_msec() - t0 < 30000:
		var est: Dictionary = cc.estado_de(e)
		if str(est.get("estado", "")) == "salida" and float(est.get("quedan", 9999)) < 2500.0 and not foto_sem:
			foto_sem = true
			await _foto("8_semaforo")
		if str(est.get("estado", "")) == "corriendo":
			break
		await process_frame
	comprueba("salida", str(cc.estado_de(e).get("estado", "")) == "corriendo")
	await _seg(0.2)
	var pant = g.get("pantalla")
	comprueba("sin radar en la HUD durante la carrera", pant != null and not (pant.get("_hud_marco") as Control).visible)

	# La vuelta, con piloto automatico.
	var obst: Array = pl.get("obst", [])
	var L := float(e["L"])
	var ancho := float(e["ancho"])
	var fotos_carrera := {"9_salida": 3.0, "10_en_carrera": 22.0, "11_mas_adelante": 38.0}
	var t_carrera := Time.get_ticks_msec()
	var foto_arco := false
	var fin := false
	var max_v := 0.0
	var dentro := 0
	var total := 0
	var fps_min := 1000.0
	var cuadros := 0
	var vuelto_atras := 0
	var s_ant := -1.0
	_tecla(KEY_W, true)
	_tecla(KEY_SHIFT, true)
	var teclas := {}
	var pon := func(k: Key, si: bool) -> void:
		if bool(teclas.get(k, false)) != si:
			teclas[k] = si
			_tecla(k, si)
	while Time.get_ticks_msec() - t_carrera < 150000:
		await process_frame
		var pr: Dictionary = cc.proyecta(e, s.global_position)
		var sy: float = pr["s"]
		var v: float = absf(s.rapidez)
		max_v = maxf(max_v, v)
		total += 1
		if absf(float(pr["lat"])) < ancho * 0.5 + 2.0:
			dentro += 1
		fps_min = minf(fps_min, Engine.get_frames_per_second())
		cuadros += 1
		# Hacia donde: un punto por delante, al lado libre de lo que haya.
		var mira := 14.0 + v * 0.55
		var lat_q := 0.0
		for o in obst:
			var so := float(o.get("i", 0)) * float(e["paso"])
			var dd := fposmod(so - sy, L)
			if dd > 70.0 or absf(float(o.get("lat", 0))) > ancho * 0.5 + float(o.get("r", 0)):
				continue
			var hol := float(o.get("r", 2.0)) + 3.2
			if absf(lat_q - float(o.get("lat", 0))) < hol:
				var izq := float(o["lat"]) - hol
				var der := float(o["lat"]) + hol
				lat_q = izq if (absf(izq) < absf(der) and izq > -ancho * 0.5 + 1.5) or der > ancho * 0.5 - 1.5 else der
		var objetivo: Vector3 = cc.en_pista(e, sy + mira, lat_q)
		var hacia: Vector3 = objetivo - s.global_position
		hacia -= s.arriba * hacia.dot(s.arriba)
		var ang: float = s.adelante.signed_angle_to(hacia.normalized(), s.arriba)
		pon.call(KEY_A, ang > 0.04)
		pon.call(KEY_D, ang < -0.04)
		# La velocidad que da la curva de delante (la cuenta del servidor, con margen).
		var k_max := 0.0
		var kk: PackedFloat32Array = e["k"]
		for j in 7:
			var i := int(fposmod(sy + 10.0 + j * 10.0, L) / float(e["paso"])) % int(e["n"])
			k_max = maxf(k_max, absf(kk[i]))
		var v_lim := 2.0 / (k_max + 0.0225) * 0.86
		pon.call(KEY_S, v > v_lim + 3.0)
		pon.call(KEY_W, v < v_lim + 1.0)
		if s_ant >= 0.0 and fposmod(sy - s_ant, L) > L * 0.5:
			vuelto_atras += 1
		s_ant = sy
		var tc := (Time.get_ticks_msec() - t_carrera) / 1000.0
		if int(tc * 10.0) % 50 == 0 and int(tc * 10.0) != _ultimo_perf:
			_ultimo_perf = int(tc * 10.0)
			print("    perf t=%.0f fps %.0f · proceso %.1f ms · fisica %.1f ms · dibujos %d · primitivas %dk · objetos %d" % [tc,
				Engine.get_frames_per_second(), Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0,
				Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0,
				Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),
				Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME) / 1000,
				Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME)])
		for f in fotos_carrera.keys():
			if tc > float(fotos_carrera[f]):
				fotos_carrera.erase(f)
				await _foto(f)
		for a in pl.get("arcos", []):
			var sa := float(a.get("i", 0)) * float(e["paso"])
			if not foto_arco and fposmod(sa - sy, L) < 45.0 and fposmod(sa - sy, L) > 20.0 and tc > 5.0:
				foto_arco = true
				await _foto("12_bajo_el_arco")
		var est2: Dictionary = cc.estado_de(e)
		if not hud.yo.is_empty() and str(hud.yo[8]) == "fin":
			fin = true
			break
		if est2.is_empty() and tc > 10.0:
			break
	for k in [KEY_W, KEY_SHIFT, KEY_A, KEY_D, KEY_S]:
		_tecla(k, false)
	var tc_fin := (Time.get_ticks_msec() - t_carrera) / 1000.0
	print("    vuelta en %.1f s, punta %.0f km/h, %.0f %% del tiempo dentro de la pista, golpes %d, fps min %.0f, medios %.0f" % [
		tc_fin, max_v * 3.6, 100.0 * dentro / maxi(total, 1), int(s.choques_carrera), fps_min, cuadros / maxf(tc_fin, 0.1)])
	comprueba("termina la carrera", fin, str(hud.yo))
	comprueba("por la pista casi siempre", float(dentro) / maxi(total, 1) > 0.85, "%.0f %%" % (100.0 * dentro / maxi(total, 1)))
	await _seg(4.0)
	await _foto("13_resultados")
	var res_vis: bool = hud.get("_resultados").visible
	comprueba("tabla de resultados", res_vis)
	_tecla(KEY_SPACE, true)
	await _seg(2.0)
	_tecla(KEY_SPACE, false)
	comprueba("fuera del modo carrera al acabar", not s.modo_carrera)
	print("--- fallos: %d" % fallos)
	quit(1 if fallos > 0 else 0)
