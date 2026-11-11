extends SceneTree

# UN PLANETA GRANDE (70-100 km) EN EL JUEGO REAL
#
#     GRANDE=1 ALTO=300 SCRIPT=planeta_grande_real VENTANA=1 FOTOS=<dir> node server/tests/carga_cliente_real.js
#
# Main.tscn de verdad contra un servidor de verdad, con el piloto ALTO
# metros sobre la ciudad del planeta del sistema de inicio (GRANDE=luna: la de
# su primera luna; SITIO=<sistema>:<planeta>:<dir>: cualquier otro sitio). Comprueba que el planeta llega entero (radio, sitio,
# parche con su radio) y lo fotografia como lo veria un piloto: la cabina al
# entrar, desde la estacion, en orbita, a 15 km, a 2400 m, a 220 m, sobre la
# ciudad y a pie. Las fotos van juntas en `grande.png`, para el movil.
#
# La camara es propia (ver planeta_generado_real.gd): el parche de terreno
# sigue a la camara ACTIVA, asi que se construye donde se mira.

# El planeta lo dice el lanzador (carga_cliente_real.js: GRANDE=1, el del
# sistema de inicio; GRANDE=luna, su primera luna; SITIO=..., cualquiera).
# Antes era Brumal Magna (200 km), que se fue con el wipe del 15/10/2026.
var ID := ""
var CENTRO := Vector3.ZERO
var RADIO := 0.0
var SISTEMA := ""
var _rens := false
var _rotulo := ""
const PatchTerrain = preload("res://scripts/PlanetTerrain.gd")

var fallos := 0
var _red: Node
var _main: Node
var _dir := ""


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
		SISTEMA = OS.get_environment("PLANETA_SISTEMA")
		RADIO = float(OS.get_environment("PLANETA_RADIO"))
		var c := OS.get_environment("PLANETA_CENTRO").split(",")
		CENTRO = Vector3(float(c[0]), float(c[1]), float(c[2]))
		_rotulo = OS.get_environment("PLANETA_NOMBRE")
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
	comprueba("en " + SISTEMA, await _espera(func(): return _red.current_system_id == SISTEMA, 15.0), _red.current_system_id)
	var hay := await _espera(func():
		var p = _main.active_ships.get(ID)
		return p != null and is_instance_valid(p) and p.is_entity_configured, 30.0)
	comprueba("el planeta grande esta en el mundo", hay)
	if not hay:
		_fin()
		return
	var planeta: Node3D = _main.active_ships[ID]
	var nave: Node3D = _main.local_ship_node
	comprueba("su radio es el del servidor", absf(float(planeta.planet_radius) - RADIO) < 0.5, str(planeta.planet_radius))
	comprueba("esta donde dice server.js", planeta.global_position.distance_to(CENTRO) < 1.0, str(planeta.global_position))
	if not _rens:
		comprueba("el panel de navegacion lista las ciudades del sistema con WARP (una por cuerpo)", await _espera(func():
			var n := 0
			for k in _main.overview_rows:
				if str(k).begins_with("ciudad:") and is_instance_valid(_main.overview_rows[k].get("btn_warp")):
					n += 1
			return n >= 1, 15.0), str(_main.overview_rows.keys().filter(func(k): return str(k).begins_with("ciudad:"))))
	var surf: Node = planeta.planet_surface
	comprueba("el parche se construye", await _espera(func():
		return surf != null and surf._has_patch, 40.0))
	# El parche tiene que estar donde dice la funcion de terreno CON el radio:
	# sin el, el relieve seria el de un planeta ampliado (cientos de metros
	# de diferencia).
	var d := (nave.global_position - planeta.global_position).normalized()
	var esperado: float = PatchTerrain.surface_radius(d, RADIO, planeta.terrain_seed, planeta.sea_level)
	var plano: float = PatchTerrain.surface_radius(d, RADIO, planeta.terrain_seed, planeta.sea_level)
	var alt_nave: float = (nave.global_position - planeta.global_position).length() - esperado
	comprueba("la nave esta sobre el suelo", alt_nave > -5.0, "altitud %.1f m" % alt_nave)
	print("  suelo bajo la nave: %.1f m sobre el radio nominal" % (plano - RADIO))
	if _dir != "":
		await _fotos(planeta, nave)
	_fin()


# --- Fotos ---

func _tomas_ladera(d: Vector3, R: float, semilla: float, mar: float, al_sol: Vector3, P: Vector3) -> Array:
	var ruta := OS.get_environment("RELIEVE_SITIOS")
	var mejor := Vector3.ZERO
	if ruta != "" and FileAccess.file_exists(ruta):
		var v: Array = JSON.parse_string(FileAccess.get_file_as_string(ruta))
		mejor = Vector3(v[0], v[1], v[2])
	else:
		var eje := Vector3.UP if absf(d.y) < 0.9 else Vector3.RIGHT
		var t1 := d.cross(eje).normalized()
		var t2 := d.cross(t1)
		var mejor_p := -INF
		for k in 2500:
			var rr := sqrt((k + 0.5) / 2500.0) * 25000.0 / R
			var ang := k * 2.399963
			var n := (d + (t1 * cos(ang) + t2 * sin(ang)) * rr).normalized()
			var sobre := PatchTerrain.elevation(n, semilla, R) - mar
			if sobre < 0.15:
				continue
			var e := 60.0 / R
			var gx := PatchTerrain.elevation((n + t1 * e).normalized(), semilla, R) - PatchTerrain.elevation((n - t1 * e).normalized(), semilla, R)
			var gy := PatchTerrain.elevation((n + t2 * e).normalized(), semilla, R) - PatchTerrain.elevation((n - t2 * e).normalized(), semilla, R)
			var p := sqrt(gx * gx + gy * gy) * 10.0 + sobre * 0.5
			if p > mejor_p:
				mejor_p = p
				mejor = n
		if ruta != "":
			var f := FileAccess.open(ruta, FileAccess.WRITE)
			f.store_string(JSON.stringify([mejor.x, mejor.y, mejor.z]))
			f.close()
	var dt := mejor
	var suelo: float = PatchTerrain.surface_radius(dt, R, semilla, mar)
	var hacia := al_sol - dt * al_sol.dot(dt)
	var sol_h := hacia.normalized() if hacia.length() > 0.05 else dt.cross(Vector3.UP).normalized()
	var lado := dt.cross(sol_h).normalized()
	print("  ladera a %.1f km de la nave" % ((dt - d).length() * R / 1000.0))
	var tomas: Array = []
	for alto: float in [600.0, 150.0, 40.0]:
		# Mas apartada que en la galeria: los montes de un gigante son paredes.
		var atras: float = alto * 4.0 + 250.0
		# (con la del 0,8 al reves la cara que se veia quedaba a contraluz)
		var dc: Vector3 = (dt + (-sol_h * 0.8 - lado * 0.6) * (atras / R)).normalized()
		var pos: Vector3 = P + dc * (PatchTerrain.surface_radius(dc, R, semilla, mar) + alto)
		tomas.append(["r_%04d" % int(alto), pos, P + dt * suelo, dc])
	return tomas


func _fotos(planeta: Node3D, nave: Node3D) -> void:
	var R: float = planeta.planet_radius
	var semilla: float = planeta.terrain_seed
	var mar: float = planeta.sea_level
	var P := planeta.global_position
	await _fotogramas(120)
	get_root().get_texture().get_image().save_png(_dir.path_join("0_juego.png"))

	var d := (nave.global_position - P).normalized()
	var al_sol := Vector3(0.384, 0.574, 0.723)
	var star := _main.get_node_or_null("StarLight") as DirectionalLight3D
	if star:
		al_sol = star.global_transform.basis.z.normalized()
	var suelo: float = PatchTerrain.surface_radius(d, R, semilla, mar)
	print("  hacia el sol ", al_sol, "  vertical del sitio ", d, "  coseno %.2f" % al_sol.dot(d))
	if star:
		print("  StarLight: rotacion ", star.global_rotation_degrees, " mascara ", star.light_cull_mask, " modo sombra ", star.directional_shadow_mode, " cielo ", star.sky_mode)
	var lado := al_sol - d * al_sol.dot(d)
	var tang := lado.normalized().cross(d).normalized() if lado.length() > 0.05 else d.cross(Vector3.UP).normalized()
	var orb := (d * 0.85 + tang * 0.15).normalized()
	var est := Vector3(0.0, 30.0, -120.0)

	var cam := Camera3D.new()
	cam.fov = 70.0
	cam.near = 0.5
	cam.far = float(OS.get_environment("CAM_FAR")) if OS.get_environment("CAM_FAR") != "" else 2000000.0
	_main.add_child(cam)
	cam.make_current()
	var tomas := [
		# Desde la estacion, mirando abajo y un poco al horizonte.
		["a_estacion", est + Vector3(0, 0, 400), P + d * suelo + tang * 60000.0, Vector3.UP],
		["b_orbita", P + orb * (R * 2.5), P, Vector3.UP],
		["c_15km", P + d * (suelo + 15000.0), P + d * suelo + tang * 60000.0, d],
		["d_2400", P + d * (suelo + 2400.0), P + d * suelo + tang * 6000.0, d],
		["e_220", P + d * (suelo + 220.0) - tang * 700.0, P + d * suelo + tang * 300.0, d],
		["f_ciudad", P + d * (suelo + 260.0) - tang * 900.0, P + d * (suelo + 30.0), d],
	]
	# RELIEVE=1 (15/10/2026, surcos de erosion): tomas sobre una LADERA de monte a
	# menos de ~25 km, al sol. RELIEVE_SITIOS=<json> guarda/lee el sitio para el
	# antes/despues con la otra version del terreno.
	if OS.get_environment("RELIEVE") == "1":
		tomas.append_array(_tomas_ladera(d, R, semilla, mar, al_sol, P))
	for t in tomas:
		cam.look_at_from_position(t[1], t[2], t[3])
		# Las de ladera estan lejos de la nave: el parche se rehace alli (en un gigante, ~2 s).
		await _fotogramas(300 if str(t[0]).begins_with("r_") else 10)
		var alt: float = (t[1] as Vector3 - P).length() - PatchTerrain.surface_radius((t[1] as Vector3 - P).normalized(), R, semilla, mar)
		if alt < 2600.0:
			var surf: Node = planeta.planet_surface
			await _espera(func(): return surf._has_patch and surf._build_task == -1 \
				and surf._sembrado_task == -1 and surf._pasto_task == -1, 30.0)
		await _fotogramas(90)
		get_root().get_texture().get_image().save_png(_dir.path_join(str(t[0]) + ".png"))
		# FPS=1: fotogramas por segundo en cada toma, sin sincronia vertical (si no
		# sale 60 clavado y no dice nada). Media de 3 s, despues de la foto.
		if OS.get_environment("FPS") == "1":
			DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
			await _fotogramas(30)
			var t0 := Time.get_ticks_usec()
			await _fotogramas(180)
			print("  FPS %s: %.1f" % [t[0], 180.0 / ((Time.get_ticks_usec() - t0) / 1e6)])
		print("  foto ", t[0], "  altitud %.0f" % alt)
		if star:
			print("    sol: visible=%s energia=%.2f sombras=%s" % [star.visible, star.light_energy, star.shadow_enabled])
		var we := _main.get_node_or_null("WorldEnvironment") as WorldEnvironment
		if we and we.environment:
			print("    entorno: ambiente=%.2f fondo=%d niebla=%s" % [we.environment.ambient_light_energy, we.environment.background_mode, we.environment.volumetric_fog_enabled])
	# EXPERIMENTO=1: la ciudad otra vez, sin sombras del sol y luego con un
	# material blanco liso, para aislar por que sale negra.
	if OS.get_environment("EXPERIMENTO") != "":
		var tc: Array = tomas[5]
		cam.look_at_from_position(tc[1], tc[2], tc[3])
		star.shadow_enabled = false
		await _fotogramas(30)
		get_root().get_texture().get_image().save_png(_dir.path_join("x_sin_sombras.png"))
		star.shadow_enabled = true
		var blanco := StandardMaterial3D.new()
		for c in planeta.find_children("*", "GeometryInstance3D", true, false):
			if String(c.get_path()).contains("City") or String(c.get_path()).contains("Ciudad"):
				(c as GeometryInstance3D).material_override = blanco
		await _fotogramas(30)
		get_root().get_texture().get_image().save_png(_dir.path_join("x_blanco.png"))
		for c in planeta.find_children("*", "GeometryInstance3D", true, false):
			print("    nodo ", c.get_path(), " sombra=", (c as GeometryInstance3D).cast_shadow, " aabb=", (c as GeometryInstance3D).get_aabb().size.length())
		star.light_energy = 12.0
		await _fotogramas(20)
		print("    sol x12: visible=%s energia=%.2f sombras=%s" % [star.visible, star.light_energy, star.shadow_enabled])
		get_root().get_texture().get_image().save_png(_dir.path_join("x_sol12.png"))
		star.light_energy = 2.6
		star.visible = false
		await _fotogramas(20)
		get_root().get_texture().get_image().save_png(_dir.path_join("x_sin_sol.png"))
		star.visible = true
		# Las demas luces direccionales de la escena.
		for l in _main.find_children("*", "Light3D", true, false):
			var li := l as Light3D
			print("    luz ", li.get_path(), " tipo ", li.get_class(), " energia %.2f visible %s" % [li.light_energy, li.is_visible_in_tree()])
		for fv in _main.find_children("*", "FogVolume", true, false):
			var f3 := fv as FogVolume
			print("    niebla ", f3.get_path(), " tam ", f3.size, " pos ", f3.global_position, " dens ", (f3.material as FogMaterial).density if f3.material is FogMaterial else -1.0, " visible ", f3.is_visible_in_tree())
		var we2 := _main.get_node_or_null("WorldEnvironment") as WorldEnvironment
		print("    niebla volumetrica: dens %.4f largo %.0f albedo %s emision %s" % [we2.environment.volumetric_fog_density, we2.environment.volumetric_fog_length, we2.environment.volumetric_fog_albedo, we2.environment.volumetric_fog_emission])
		we2.environment.volumetric_fog_enabled = false
		await _fotogramas(20)
		get_root().get_texture().get_image().save_png(_dir.path_join("x_sin_niebla.png"))
		we2.environment.volumetric_fog_enabled = true
		var nb := _main.find_child("NieblaBioma", true, false) as FogVolume
		var nc: FogVolume = null
		for fv in _main.find_children("Niebla", "FogVolume", true, false):
			if (fv as Node3D).is_visible_in_tree():
				nc = fv
		if nb:
			nb.layers = 0
			nb.visible = false
		await _fotogramas(20)
		get_root().get_texture().get_image().save_png(_dir.path_join("x_sin_bioma.png"))
		if nb:
			nb.visible = true
		if nc:
			nc.visible = false
		await _fotogramas(20)
		get_root().get_texture().get_image().save_png(_dir.path_join("x_sin_ciudad.png"))
		if nc:
			nc.visible = true
		var ls := _main.get_node_or_null("LuzSitio")
		print("    LuzSitio: ", ls, " cerca=", ls.get("cerca") if ls else "-")
		for nm in ["PlanetMesh", "Ciudades", "Ciudad_Avanzada Alfa", "Geometria", "PlanetSurface", "SurfacePatch"]:
			var nd := planeta.find_child(nm, true, false) as Node3D
			if nd:
				var b := nd.global_transform.basis
				print("    %s escala %s det %.4f origen %s" % [nm, b.get_scale(), b.determinant(), nd.global_position])
		print("  fotos de experimento")
		return
	# A pie: 1,8 m sobre el suelo, lejos de la ciudad, mirando al horizonte.
	# En tierra firme: se aleja de la ciudad hasta encontrarla.
	var dp := (d + tang * (3000.0 / R)).normalized()
	for k in range(1, 40):
		var prueba := (d + tang * (3000.0 / R) * float(k)).normalized()
		if PatchTerrain.elevation(prueba, semilla, R) > mar + 0.03:
			dp = prueba
			break
	var sp: float = PatchTerrain.surface_radius(dp, R, semilla, mar)
	var tp := tang - dp * tang.dot(dp)
	cam.look_at_from_position(P + dp * (sp + 1.8), P + dp * (sp + 1.0) + tp.normalized() * 400.0, dp)
	# Tres km de salto: el parche tarda en darse cuenta y en lanzar la obra.
	await _fotogramas(180)
	var surf2: Node = planeta.planet_surface
	await _espera(func(): return surf2._has_patch and surf2._build_task == -1 \
		and surf2._sembrado_task == -1 and surf2._pasto_task == -1, 30.0)
	await _fotogramas(120)
	get_root().get_texture().get_image().save_png(_dir.path_join("g_pie.png"))
	print("  foto g_pie")
	await _hoja()


func _hoja() -> void:
	var nombres := [["0_juego", "Cabina, al entrar"], ["a_estacion", "Desde la estación"],
		["b_orbita", "Órbita (2,5 radios)"], ["c_15km", "A 15 km"], ["d_2400", "A 2400 m"],
		["e_220", "A 220 m"], ["f_ciudad", "Sobre la ciudad"], ["g_pie", "A pie"]]
	var vp := get_root()
	_main.queue_free()
	await process_frame
	var ancho := 640
	var alto := 360
	vp.size = Vector2i(24 * 2 + ancho * 2 + 16, 4 * (alto + 54) + 20)
	var fondo := ColorRect.new()
	fondo.color = Color(0.06, 0.07, 0.09)
	fondo.size = Vector2(vp.size)
	vp.add_child(fondo)
	for k in range(nombres.size()):
		var col := k % 2
		var fila := k / 2
		var x := 24 + col * (ancho + 16)
		var y := 14 + fila * (alto + 54)
		var et := Label.new()
		et.text = (_rotulo + " · ") + str(nombres[k][1])
		et.position = Vector2(x, y)
		et.add_theme_font_size_override("font_size", 24)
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
	vp.get_texture().get_image().save_png(_dir.path_join("grande.png"))
	print("  hoja ", _dir.path_join("grande.png"))
