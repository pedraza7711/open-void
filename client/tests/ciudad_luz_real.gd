extends SceneTree

# LA LUZ DE UNA CIUDAD EN EL JUEGO DE VERDAD: A/B de lo que la blanquea (04/11/2026)
#
#     CIUDAD=1 SCRIPT=ciudad_luz_real VENTANA=1 FOTOS=<dir> node server/tests/carga_cliente_real.js
#
# El lanzador deja la nave 40 m sobre el hangar de la primera ciudad del planeta del inicio. Aqui se
# espera a que la ciudad este montada y se fotografia desde tres sitios (calle, altura media y aire) con
# varias variantes de la luz, cambiadas en caliente:
#   actual            como sale el juego
#   niebla_1200/2400  la niebla a ras de suelo (LuzSitio, ajuste niebla_suelo_distancia) mas lejos
#   sin_resplandor    sin el glow del Environment
#   ambiente_1_1      luz de ambiente de dia 1,1 en vez de 1,6 (ajuste luz_ambiente_dia)
#   sin_volumetrica   sin la niebla volumetrica
#   combinada         niebla 2400 + ambiente 1,1
# Al final junta cada toma en una hoja con su rotulo: <FOTOS>/hoja_<toma>.png.

const VARIANTES := [
	["actual", {}],
	["niebla_1200", {"niebla_suelo_distancia": 1200.0}],
	["niebla_2400", {"niebla_suelo_distancia": 2400.0}],
	["sin_resplandor", {"_glow": false}],
	["ambiente_1_1", {"luz_ambiente_dia": 1.1}],
	["sin_volumetrica", {"_volumetrica": false}],
	["combinada", {"niebla_suelo_distancia": 2400.0, "luz_ambiente_dia": 1.1}],
]

var ID := (OS.get_environment("PLANETA_ID") if OS.has_environment("PLANETA_ID") else "planet_G0_0_1")
var _red: Node
var _main: Node
var _dir := ""


func _initialize() -> void:
	Engine.max_fps = 60
	create_timer(420.0).timeout.connect(func():
		print("  MAL  el banco no termino en 420 s")
		quit(1))
	_dir = OS.get_environment("FOTOS")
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


func _arranca() -> void:
	_red = get_root().get_node("NetworkManager")
	_main = (load("res://scenes/Main.tscn") as PackedScene).instantiate()
	get_root().add_child(_main)
	await _fotogramas(30)
	if not _red.is_connected_to_host:
		_red.socket.connect_to_url(_red.server_url)
	await _espera(func(): return _red.is_connected_to_host, 20.0)
	_red.send_json({"type": "c_auth", "name": OS.get_environment("PILOTO"), "password": "BancoIFCS123"})
	await _espera(func(): return _main.get("local_ship_node") != null, 25.0)
	var hay := await _espera(func():
		var p = _main.active_ships.get(ID)
		return p != null and is_instance_valid(p) and p.is_entity_configured, 25.0)
	if not hay:
		print("  MAL  no aparece el planeta")
		quit(1)
		return
	var planeta: Node3D = _main.active_ships[ID]
	var nave: Node3D = _main.local_ship_node
	var radio := float(planeta.get("planet_radius"))
	var a_ras := await _espera(func():
		return is_instance_valid(nave) and nave.global_position.distance_to(planeta.global_position) - radio < 3000.0, 40.0)
	print("  nave a %.0f m del centro (radio %.0f)" % [nave.global_position.distance_to(planeta.global_position), radio])
	if not a_ras:
		print("  MAL  la nave no esta junto al planeta")
		quit(1)
		return
	# Que monte la ciudad y el terreno de alrededor
	await _fotogramas(60)
	var surf: Node = planeta.planet_surface
	await _espera(func(): return surf._has_patch and surf._build_task == -1, 60.0)
	await _fotogramas(600)
	# (despues de la espera: el origen flotante puede haber movido todo)
	var up := (nave.global_position - planeta.global_position).normalized()
	var ref := up.cross(Vector3.FORWARD if absf(up.dot(Vector3.FORWARD)) < 0.9 else Vector3.RIGHT).normalized()
	var ref2 := up.cross(ref).normalized()
	var base := nave.global_position - up * 40.0   # la cubierta del hangar
	nave.visible = false
	print("  luz: cerca %.2f  niebla %s" % [float(_main.get_node("LuzSitio").get("cerca")) if _main.has_node("LuzSitio") else -1.0,
		(_main.get_node("WorldEnvironment") as WorldEnvironment).environment.fog_enabled])

	var cam := Camera3D.new()
	cam.far = 60000.0
	_main.add_child(cam)
	for c in _main.find_children("*", "Camera3D", true, false):
		if c != cam:
			(c as Camera3D).current = false
			c.process_mode = Node.PROCESS_MODE_DISABLED
	for n in _main.find_children("*", "CharacterBody3D", true, false):
		n.process_mode = Node.PROCESS_MODE_DISABLED
	for c in _main.find_children("*", "CanvasLayer", true, false):
		(c as CanvasLayer).visible = false
	var tomas := [
		# nombre, desde, hacia, fov
		["calle", base + up * 42.0 - ref * 30.0, base + up * 25.0 + ref * 600.0, 70.0],
		["media", base + up * 160.0 - ref2 * 120.0, base + up * 10.0 + ref2 * 500.0, 65.0],
		["aire", base + up * 650.0 - ref * 900.0, base + ref * 100.0, 55.0],
	]
	# Cuantas ciudades hay montadas, y donde (para ver si hay dos superpuestas)
	var CIU = load("res://scripts/PlanetCity.gd")
	for n in _main.find_children("*", "", true, false):
		if n.get_script() == CIU:
			var mmis := (n as Node).find_children("*", "MultiMeshInstance3D", true, false)
			print("  ciudad %s  en %s  visible %s  %d multimallas  a %.0f m de la camara de calle" % [n.get_path(),
				(n as Node3D).global_position, (n as Node3D).is_visible_in_tree(), mmis.size(),
				(n as Node3D).global_position.distance_to(tomas[0][1])])
	if OS.get_environment("REPITE") == "sol":
		var sol_n: DirectionalLight3D = _main.get_node("StarLight")
		var mats: Array = []
		var ciudad: Node = null
		for n in _main.find_children("*", "", true, false):
			if n.get_script() == load("res://scripts/PlanetCity.gd") and (n as Node3D).global_position.distance_to(nave.global_position) < radio + 5000.0:
				ciudad = n
		for g in ciudad.find_children("*", "GeometryInstance3D", true, false):
			var m = (g as GeometryInstance3D).material_override
			if m is ShaderMaterial and not m in mats and (m as ShaderMaterial).get_shader_parameter("sun_direction") != null:
				mats.append(m)
		var real := -sol_n.global_transform.basis.z
		var dirs := {}
		for m in mats:
			var d: Vector3 = (m as ShaderMaterial).get_shader_parameter("sun_direction")
			dirs[str(d.snapped(Vector3.ONE * 0.001))] = int(dirs.get(str(d.snapped(Vector3.ONE * 0.001)), 0)) + 1
		print("  materiales de la ciudad %d  sol guardado %s  sol real %s  arriba %s" % [mats.size(), dirs, real, up])
		print("  cara al sol (guardado) %.2f   (real) %.2f   -> noche si < 0.18" % [up.dot(-((mats[0] as ShaderMaterial).get_shader_parameter("sun_direction") as Vector3).normalized()), up.dot(-real)])
		for ti in [2, 0]:
			cam.fov = float(tomas[ti][3])
			cam.look_at_from_position(tomas[ti][1], tomas[ti][2], up)
			for caso in ["normal", "sin_ventanas", "sol_real"]:
				for m in mats:
					(m as ShaderMaterial).set_shader_parameter("window_energy", 0.0 if caso == "sin_ventanas" else 2.6)
					if caso == "sol_real":
						(m as ShaderMaterial).set_shader_parameter("sun_direction", real)
				for k in range(60):
					cam.make_current()
					await process_frame
				var img := get_root().get_texture().get_image()
				var suma := 0.0
				var n_px := 0
				for y in range(int(img.get_height() * 0.35), int(img.get_height() * 0.65), 6):
					for x in range(int(img.get_width() * 0.25), int(img.get_width() * 0.75), 6):
						suma += img.get_pixel(x, y).get_luminance()
						n_px += 1
				img.save_png(_dir.path_join("sol_%s_%s.png" % [tomas[ti][0], caso]))
				print("  %s %-14s luminancia %.3f" % [tomas[ti][0], caso, suma / n_px])
		quit(0)
		return
	if OS.get_environment("REPITE") == "apaga":
		# En cada toma, apagando una cosa cada vez justo antes de dibujar
		var enva: Environment = (_main.get_node("WorldEnvironment") as WorldEnvironment).environment
		var sol: DirectionalLight3D = _main.get_node("StarLight")
		var rel: DirectionalLight3D = _main.get_node("FillLight")
		var con: DirectionalLight3D = _main.get_node("RimLight")
		var casos := [["normal", {}], ["sin_sombras", {"sombras": false}], ["normal2", {}]]
		for ti in [0, 2, 0, 0]:
			cam.fov = float(tomas[ti][3])
			cam.look_at_from_position(tomas[ti][1], tomas[ti][2], up)
			for cs in casos:
				var cfg: Dictionary = cs[1]
				var fuerza := func():
					if cfg.has("niebla"):
						enva.fog_enabled = cfg["niebla"]
					if cfg.has("amb"):
						enva.ambient_light_energy = cfg["amb"]
					if cfg.has("sol"):
						sol.light_energy = cfg["sol"]
					if cfg.has("rc"):
						rel.light_energy = 0.0
						con.light_energy = 0.0
					sol.shadow_enabled = cfg.get("sombras", true)
				RenderingServer.frame_pre_draw.connect(fuerza)
				print("    relleno %.2f contorno %.2f (antes de forzar)" % [rel.light_energy, con.light_energy])
				for k in range(60):
					cam.make_current()
					await process_frame
				var img := get_root().get_texture().get_image()
				var suma := 0.0
				var n_px := 0
				for y in range(int(img.get_height() * 0.35), int(img.get_height() * 0.65), 6):
					for x in range(int(img.get_width() * 0.25), int(img.get_width() * 0.75), 6):
						suma += img.get_pixel(x, y).get_luminance()
						n_px += 1
				img.save_png(_dir.path_join("apaga_%s_%s.png" % [tomas[ti][0], cs[0]]))
				print("  %s %-24s luminancia %.3f" % [tomas[ti][0], cs[0], suma / n_px])
				RenderingServer.frame_pre_draw.disconnect(fuerza)
		quit(0)
		return
	if OS.get_environment("REPITE") == "lod":
		cam.fov = float(tomas[0][3])
		cam.look_at_from_position(tomas[0][1], tomas[0][2], up)
		print("  umbral LOD de la ventana %.2f  escala 3D %.2f" % [get_root().mesh_lod_threshold, get_root().scaling_3d_scale])
		for u in [0.0, 1.0, 4.0, 16.0, 64.0, 1.0]:
			get_root().mesh_lod_threshold = u
			for k in range(60):
				cam.make_current()
				await process_frame
			var img := get_root().get_texture().get_image()
			var suma := 0.0
			var n_px := 0
			for y in range(int(img.get_height() * 0.3), int(img.get_height() * 0.6), 6):
				for x in range(0, img.get_width(), 6):
					suma += img.get_pixel(x, y).get_luminance()
					n_px += 1
			img.save_png(_dir.path_join("lod_%d.png" % int(u)))
			print("  umbral %.0f  luminancia %.3f" % [u, suma / n_px])
		quit(0)
		return
	if OS.get_environment("REPITE") == "reflejo":
		# A pie de calle, forzando justo antes de dibujar lo que LuzSitio cambia con `cerca`
		var envr: Environment = (_main.get_node("WorldEnvironment") as WorldEnvironment).environment
		cam.fov = float(tomas[0][3])
		cam.look_at_from_position(tomas[0][1], tomas[0][2], up)
		print("  fuente reflejo original %d  ambiente fuente %d" % [envr.reflected_light_source, envr.ambient_light_source])
		var casos := [["normal", -1, -1.0], ["reflejo_cielo", Environment.REFLECTION_SOURCE_BG, -1.0],
			["ambiente_cielo", -1, 1.0], ["los_dos", Environment.REFLECTION_SOURCE_BG, 1.0], ["normal_otra_vez", -1, -1.0]]
		for cs in casos:
			var fuerza := func():
				if int(cs[1]) >= 0:
					envr.reflected_light_source = int(cs[1])
				if float(cs[2]) >= 0.0:
					envr.ambient_light_sky_contribution = float(cs[2])
			RenderingServer.frame_pre_draw.connect(fuerza)
			for k in range(90):
				cam.make_current()
				await process_frame
			var img := get_root().get_texture().get_image()
			var suma := 0.0
			var n_px := 0
			for y in range(int(img.get_height() * 0.3), int(img.get_height() * 0.6), 6):
				for x in range(0, img.get_width(), 6):
					suma += img.get_pixel(x, y).get_luminance()
					n_px += 1
			img.save_png(_dir.path_join("reflejo_%s.png" % cs[0]))
			print("  %s  luminancia %.3f  reflejo %d  amb_cielo %.2f" % [cs[0], suma / n_px, envr.reflected_light_source, envr.ambient_light_sky_contribution])
			RenderingServer.frame_pre_draw.disconnect(fuerza)
		quit(0)
		return
	if OS.get_environment("REPITE") != "":
		var orden := [0, 0, 2, 0, 0, 0, 2, 0, 1, 0] if OS.get_environment("REPITE") == "alterna" else [0, 0, 0, 0, 0, 0, 0, 0]
		for i in range(orden.size()):
			var amb_cam: Array = tomas[orden[i]]
			cam.fov = float(amb_cam[3])
			cam.look_at_from_position(amb_cam[1], amb_cam[2], up)
			print("  toma ", amb_cam[0])
			for k in range(40 if i == 0 or orden[i] != orden[i - 1] else 150):
				cam.make_current()
				await process_frame
			var img := get_root().get_texture().get_image()
			var suma := 0.0
			for y in range(int(img.get_height() * 0.3), int(img.get_height() * 0.6), 6):
				for x in range(0, img.get_width(), 6):
					suma += img.get_pixel(x, y).get_luminance()
			var n_px := float(img.get_width() / 6 * (int(img.get_height() * 0.3) / 6))
			img.save_png(_dir.path_join("repite_%d.png" % i))
			print("  repite %d  luminancia media de la franja de edificios %.3f  luz sol %.2f  sombras %s" % [i, suma / n_px,
				(_main.get_node("StarLight") as DirectionalLight3D).light_energy, (_main.get_node("StarLight") as DirectionalLight3D).shadow_enabled])
		quit(0)
		return
	var we := _main.get_node_or_null("WorldEnvironment") as WorldEnvironment
	var env: Environment = we.environment
	var glow0 := env.glow_enabled
	var vol0 := env.volumetric_fog_enabled
	var ajustes0: Dictionary = Ajustes.valores.duplicate()
	var hechas: Dictionary = {}   # toma -> [[variante, ruta]]
	for v in VARIANTES:
		var nombre: String = v[0]
		var cambios: Dictionary = v[1]
		var aj := ajustes0.duplicate()
		for k in cambios:
			if not str(k).begins_with("_"):
				aj[k] = cambios[k]
		Ajustes.valores = aj
		env.glow_enabled = cambios.get("_glow", glow0)
		env.volumetric_fog_enabled = cambios.get("_volumetrica", vol0)
		for t in tomas:
			cam.fov = float(t[3])
			cam.look_at_from_position(t[1], t[2], up)
			for k in range(45):
				cam.make_current()
				await process_frame
			var ruta := _dir.path_join("%s_%s.png" % [t[0], nombre])
			get_root().get_texture().get_image().save_png(ruta)
			(hechas.get_or_add(t[0], []) as Array).append([nombre, ruta])
			var ls: Node = _main.get_node_or_null("LuzSitio")
			print("  foto %s  niebla %.0f m  ambiente %.2f  glow %s  volumetrica %s  densidad %.5f  color %s  energia %.2f  cerca %.2f  sol %.2f  espesor %.2f  amb %s x%.2f" % [ruta.get_file(),
				Ajustes.f("niebla_suelo_distancia", 600.0), Ajustes.f("luz_ambiente_dia", 1.6), env.glow_enabled,
				env.volumetric_fog_enabled, env.fog_density, env.fog_light_color, env.fog_light_energy,
				float(ls.get("cerca")), float(ls.get("sol_alto")), float(ls.get("espesor")), env.ambient_light_color, env.ambient_light_energy])
	Ajustes.valores = ajustes0
	env.glow_enabled = glow0
	env.volumetric_fog_enabled = vol0
	await _hojas(hechas)
	print("\nTodo bien")
	quit(0)


# Una hoja por toma: las variantes en rejilla con su nombre encima.
func _hojas(hechas: Dictionary) -> void:
	var vp := get_root()
	for toma in hechas:
		var lista: Array = hechas[toma]
		var col := 2
		var w := 760
		var h := 428
		var filas := int(ceil(lista.size() / float(col)))
		var capa := CanvasLayer.new()
		capa.layer = 100
		vp.add_child(capa)
		var fondo := ColorRect.new()
		fondo.color = Color(0.06, 0.07, 0.09)
		fondo.position = Vector2.ZERO
		fondo.size = Vector2(col * (w + 12) + 12, filas * (h + 44) + 12)
		capa.add_child(fondo)
		for i in lista.size():
			var img := Image.load_from_file(lista[i][1])
			img.resize(w, h)
			var tr := TextureRect.new()
			tr.texture = ImageTexture.create_from_image(img)
			tr.position = Vector2(12 + (i % col) * (w + 12), 44 + (i / col) * (h + 44))
			fondo.add_child(tr)
			var lb := Label.new()
			lb.text = str(lista[i][0]).replace("_", " ")
			lb.add_theme_font_size_override("font_size", 24)
			lb.position = tr.position - Vector2(0, 36)
			fondo.add_child(lb)
		var tam_previo := vp.size
		vp.size = Vector2i(fondo.size)
		await _fotogramas(8)
		var hoja := vp.get_texture().get_image()
		hoja = hoja.get_region(Rect2i(Vector2i.ZERO, Vector2i(mini(int(fondo.size.x), hoja.get_width()), mini(int(fondo.size.y), hoja.get_height()))))
		hoja.save_png(_dir.path_join("hoja_%s.png" % toma))
		print("  hoja ", "hoja_%s.png" % toma)
		vp.size = tam_previo
		capa.queue_free()
		await _fotogramas(2)
