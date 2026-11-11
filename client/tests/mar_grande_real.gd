extends SceneTree

# EL MAR DE UN PLANETA GRANDE EN EL JUEGO REAL (14/10/2026)
#
#     MAR=1 ALTO=60 MAR_VIENTO=15 OLAS_T=40 \
#         SCRIPT=mar_grande_real VENTANA=1 FOTOS=<dir> \
#         node server/tests/carga_cliente_real.js
#
# El planeta del sistema de inicio (70-100 km; antes Brumal Magna), el piloto sobre
# mar abierto de dia (el lanzador busca 50-120 m de fondo cerca de la ciudad).
# Fotografia el mar como lo veria un piloto: a ras de agua hacia el sol y de
# espaldas, a 40 m, a 400 m, y de pie en la orilla mas cercana mirando al mar
# (alli tiene que romper: OlasMar.rompe). MAR_VIENTO y OLAS_T fijan el estado
# del mar y el instante, para comparar dos fotos. La hoja va en `mar.png`.

const Terreno = preload("res://scripts/PlanetTerrain.gd")
const OlasMar = preload("res://scripts/OlasMar.gd")
# SITIO=<sistema>:<planeta>:<dir> en el lanzador: otro planeta (para comparar).
var ID := (OS.get_environment("PLANETA_ID") if OS.has_environment("PLANETA_ID") else "planet_G0_0_1")  # el planeta lo dice el lanzador (antes, planet_brumal_1)

var fallos := 0
var _red: Node
var _main: Node
var _dir := ""
# La camara del banco: la de la cabina se vuelve a poner activa sola.
var _cam: Camera3D = null


func comprueba(n: String, c: bool, d: String = "") -> void:
	if not c:
		fallos += 1
	print("  ", "OK  " if c else "MAL ", " ", n, "   ", d)


func _initialize() -> void:
	Engine.max_fps = 60
	create_timer(420.0).timeout.connect(func():
		print("  MAL  el banco no termino en 420 s")
		quit(1))
	if OS.get_environment("PLANETA_ID") != "":
		ID = OS.get_environment("PLANETA_ID")
	_dir = OS.get_environment("FOTOS")
	if _dir != "":
		DirAccess.make_dir_recursive_absolute(_dir)
	_arranca.call_deferred()


func _espera(cond: Callable, seg: float) -> bool:
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < seg * 1000.0:
		if cond.call():
			return true
		await process_frame
	return cond.call()


func _fotogramas(n: int) -> void:
	for i in range(n):
		if is_instance_valid(_cam) and not _cam.current:
			_cam.make_current()
		await process_frame


func _fin() -> void:
	print("")
	print("TODO CORRECTO" if fallos == 0 else "%d FALLOS" % fallos)
	quit(0 if fallos == 0 else 1)


func _arranca() -> void:
	_red = get_root().get_node("NetworkManager")
	_main = (load("res://scenes/Main.tscn") as PackedScene).instantiate()
	get_root().add_child(_main)
	await _fotogramas(30)
	if not _red.is_connected_to_host:
		_red.socket.connect_to_url(_red.server_url)
	comprueba("conecta", await _espera(func(): return _red.is_connected_to_host, 20.0))
	_red.send_json({"type": "c_auth", "name": OS.get_environment("PILOTO"), "password": "BancoIFCS123"})
	comprueba("entra en la nave", await _espera(func(): return _main.get("local_ship_node") != null, 25.0))
	var hay := await _espera(func():
		var p = _main.active_ships.get(ID)
		return p != null and is_instance_valid(p) and p.is_entity_configured, 30.0)
	comprueba("el planeta esta en el mundo", hay)
	if not hay:
		_fin()
		return
	var planeta: Node3D = _main.active_ships[ID]
	var surf: Node = planeta.planet_surface
	comprueba("el parche se construye", await _espera(func(): return surf != null and surf._has_patch, 40.0))
	var mat := surf.get("_material") as ShaderMaterial
	var esc := float(mat.get_shader_parameter("mar_escala")) if mat else 0.0
	comprueba("el shader recibe la escala de las olas", esc > 1.9 or float(planeta.planet_radius) <= 21000.0, "mar_escala %.2f" % esc)
	if _dir != "":
		await _fotos(planeta, _main.local_ship_node)
	_fin()


func _foto(nombre: String) -> void:
	await _fotogramas(2)
	get_root().get_texture().get_image().save_png(_dir.path_join(nombre + ".png"))
	print("  foto ", nombre)


func _quieto(planeta: Node3D) -> void:
	await _fotogramas(10)
	var surf: Node = planeta.planet_surface
	await _espera(func():
		if is_instance_valid(_cam) and not _cam.current:
			_cam.make_current()
		return surf._has_patch and surf._build_task == -1 \
		and surf._sembrado_task == -1 and surf._pasto_task == -1, 30.0)
	await _fotogramas(90)


func _fotos(planeta: Node3D, nave: Node3D) -> void:
	var R: float = planeta.planet_radius
	var semilla: float = planeta.terrain_seed
	var mar: float = planeta.sea_level
	var P := planeta.global_position
	var A := Terreno.amplitud(R)
	var d := (nave.global_position - P).normalized()
	var al_sol := Vector3(-0.302, 0.822, -0.483)
	var star := _main.get_node_or_null("StarLight") as DirectionalLight3D
	if star:
		al_sol = star.global_transform.basis.z.normalized()
	var lado := al_sol - d * al_sol.dot(d)
	var hacia_sol := lado.normalized()
	var rs := R + Terreno.MIN_HEIGHT + mar * A
	# Las tomas, 400 m de lado de la nave: aunque se oculte, su interior
	# sigue echando sombra sobre el agua (una mancha oscura de bordes rectos).
	var lateral := hacia_sol.cross(d).normalized()
	d = (d + lateral * (400.0 / R)).normalized()
	hacia_sol = (hacia_sol - d * hacia_sol.dot(d)).normalized()
	var prof := (mar - Terreno.elevation(d, semilla, R)) * A
	print("  fondo bajo la nave %.0f m, viento %.1f m/s, Hs %.2f m" % [prof, OlasMar.viento(semilla), _hs(semilla, R)])
	comprueba("la nave esta sobre mar abierto", prof > 60.0, "%.0f m" % prof)

	# La nave se aparta: que no salga en las fotos.
	nave.visible = false
	var cam := Camera3D.new()
	cam.fov = 70.0
	cam.near = 0.3
	cam.far = 2000000.0
	_main.add_child(cam)
	cam.make_current()
	_cam = cam
	var tomas := [
		["a_ras_sol", 3.0, hacia_sol, -0.04],
		["b_ras_espalda", 3.0, -hacia_sol, -0.04],
		["c_40m", 40.0, hacia_sol.rotated(d, 0.6), -0.18],
		["d_400m", 400.0, hacia_sol.rotated(d, -0.4), -0.35],
	]
	for t in tomas:
		var h: float = t[1]
		var fr: Vector3 = t[2]
		var o := P + d * (rs + h)
		cam.look_at_from_position(o, o + (fr + d * float(t[3])).normalized() * 100.0, d)
		await _quieto(planeta)
		await _foto(t[0])

	# MOVIMIENTO=1 (sin OLAS_T): cuanto cambia la imagen entre fotogramas
	# seguidos, a ras de agua y a 40 m. Agua quieta = casi cero.
	if OS.get_environment("MOVIMIENTO") != "":
		for alto_m: float in [3.0, 40.0]:
			var om := P + d * (rs + alto_m)
			cam.look_at_from_position(om, om + (hacia_sol.rotated(d, 1.2) + d * -0.25).normalized() * 100.0, d)
			await _quieto(planeta)
			var prev := get_root().get_texture().get_image()
			var suma := 0.0
			for f in 10:
				await _fotogramas(6)
				var im := get_root().get_texture().get_image()
				suma += _diferencia(prev, im)
				prev = im
			print("  medida movimiento a %d m: %.2f (media de |dif| por pixel, 0-255, cada 0,1 s)" % [int(alto_m), suma / 10.0])
	# EXPERIMENTO=1: la toma de espaldas otra vez, sin sombras del sol y sin
	# el parche, para aislar de donde sale una zona oscura.
	if OS.get_environment("EXPERIMENTO") != "":
		var o2 := P + d * (rs + 3.0)
		cam.look_at_from_position(o2, o2 + (-hacia_sol + d * -0.04).normalized() * 100.0, d)
		star.shadow_enabled = false
		await _fotogramas(30)
		await _foto("x_sin_sombras")
		star.shadow_enabled = true
		var pm := planeta.planet_surface.get("_mesh_instance") as MeshInstance3D
		pm.layers = 0
		await _fotogramas(30)
		await _foto("x_sin_parche")
		pm.layers = 1
		cam.look_at_from_position(o2 + d * 12.0, o2 + (-hacia_sol + d * -0.04).normalized() * 100.0, d)
		await _fotogramas(30)
		await _foto("x_15m")
	# La orilla: desde el sitio, hacia donde antes se encuentre tierra.
	var orilla := Vector3.ZERO
	var mirar := Vector3.ZERO
	for paso in range(1, 400):
		for k in 16:
			var dirt := hacia_sol.rotated(d, TAU * k / 16.0)
			var q := (d + dirt * (float(paso) * 50.0 / R)).normalized()
			if Terreno.elevation(q, semilla, R) > mar + 0.4 / A:
				orilla = q
				mirar = -dirt
				break
		if orilla != Vector3.ZERO:
			break
	comprueba("hay orilla a menos de 20 km", orilla != Vector3.ZERO)
	if orilla != Vector3.ZERO:
		var sp := Terreno.surface_radius(orilla, R, semilla, mar)
		var o := P + orilla * (sp + 1.8)
		var mt := (mirar - orilla * mirar.dot(orilla)).normalized()
		cam.look_at_from_position(o, o + (mt - orilla * 0.05).normalized() * 100.0, orilla)
		await _fotogramas(120)
		await _quieto(planeta)
		await _foto("e_orilla")
		# A 10 m de agua, mar adentro de la orilla: tiene que romper.
		for prof_m in [1.4, 10.0]:
			var q := orilla
			for s in 400:
				q = (q + mirar * (2.0 / R)).normalized()
				if (mar - Terreno.elevation(q, semilla, R)) * A >= prof_m:
					break
			var amps := PackedFloat32Array()
			for ola in OlasMar.olas(semilla, OlasMar.viento(semilla), R):
				amps.append(float(ola[2]))
			var hs_p := _hs(semilla, R) * OlasMar.rompe(prof_m, amps)
			comprueba("con %.1f m de fondo la ola rompe" % prof_m, hs_p <= OlasMar.ROMPE * prof_m + 0.01, "Hs %.2f m" % hs_p)
	await _hoja()


func _hs(semilla: float, R: float) -> float:
	var s := 0.0
	for o in OlasMar.olas(semilla, OlasMar.viento(semilla), R):
		s += float(o[2]) * float(o[2])
	return 2.83 * sqrt(s)


func _hoja() -> void:
	var nombres := [["a_ras_sol", "A ras de agua, hacia el sol"], ["b_ras_espalda", "A ras de agua, de espaldas"],
		["c_40m", "A 40 m"], ["d_400m", "A 400 m"], ["e_orilla", "De pie en la orilla"]]
	var vp := get_root()
	_cam = null
	_main.queue_free()
	await process_frame
	var ancho := 640
	var alto := 360
	vp.size = Vector2i(24 * 2 + ancho * 2 + 16, 3 * (alto + 54) + 20)
	var fondo := ColorRect.new()
	fondo.color = Color(0.06, 0.07, 0.09)
	fondo.size = Vector2(vp.size)
	vp.add_child(fondo)
	var viento := OS.get_environment("MAR_VIENTO")
	for k in range(nombres.size()):
		var x := 24 + (k % 2) * (ancho + 16)
		var y := 14 + (k / 2) * (alto + 54)
		var et := Label.new()
		et.text = OS.get_environment("PLANETA_NOMBRE") + " · viento %s m/s · %s" % [viento if viento != "" else "?", nombres[k][1]]
		et.position = Vector2(x, y)
		et.add_theme_font_size_override("font_size", 22)
		et.add_theme_color_override("font_color", Color(1, 1, 1))
		fondo.add_child(et)
		var im := Image.load_from_file(_dir.path_join(str(nombres[k][0]) + ".png"))
		if im == null:
			continue
		var tr := TextureRect.new()
		tr.texture = ImageTexture.create_from_image(im)
		tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		tr.position = Vector2(x, y + 36)
		tr.size = Vector2(ancho, alto)
		tr.clip_contents = true
		fondo.add_child(tr)
	await _fotogramas(12)
	vp.get_texture().get_image().save_png(_dir.path_join("mar.png"))
	print("  hoja ", _dir.path_join("mar.png"))


# Diferencia media por pixel (0-255) en la mitad de abajo (el agua).
func _diferencia(a: Image, b: Image) -> float:
	var w := a.get_width()
	var h := a.get_height()
	var s := 0.0
	var n := 0
	for y in range(h / 2 + 20, h, 6):
		for x in range(0, w, 6):
			var ca := a.get_pixel(x, y)
			var cb := b.get_pixel(x, y)
			s += absf(ca.r - cb.r) + absf(ca.g - cb.g) + absf(ca.b - cb.b)
			n += 1
	return s / maxf(n, 1) / 3.0 * 255.0
