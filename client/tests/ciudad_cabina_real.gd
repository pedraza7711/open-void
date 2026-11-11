extends SceneTree

# LA CIUDAD VISTA DESDE LA CABINA: que la blanquea (04/11/2026)
#
#     CIUDAD=1 SCRIPT=ciudad_cabina_real VENTANA=1 FOTOS=<dir> node server/tests/carga_cliente_real.js
#
# La nave queda 40 m sobre el hangar de la primera ciudad. Una camara en el OJO del piloto (la posicion
# de la camara de cabina, hija de la nave) mira la ciudad de frente y 50 grados a cada lado, y cada foto se repite con variantes:
#   normal        como en el juego (cupula, escarcha/gotas, rayos de sol, filtros)
#   sin_cristal   sin la pelicula de la cupula (Freelancer_Cristales oculto)
#   sin_capas     sin las capas de pantalla por debajo del HUD (rayos de sol, gotas, filtros, calor)
#   niebla_2400   la niebla a ras de suelo a 2400 m (ajuste niebla_suelo_distancia)
#   limpio        las tres cosas juntas
# Al final, una hoja por rumbo: <FOTOS>/hoja_cabina_<n>.png. Imprime lo que lleva el cristal en cada foto.

const VARIANTES := ["normal", "sin_cristal", "sin_capas", "niebla_2400", "limpio"]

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


func _luminancia(img: Image) -> float:
	var suma := 0.0
	var n := 0
	for y in range(int(img.get_height() * 0.25), int(img.get_height() * 0.55), 6):
		for x in range(int(img.get_width() * 0.2), int(img.get_width() * 0.8), 6):
			suma += img.get_pixel(x, y).get_luminance()
			n += 1
	return suma / maxf(n, 1)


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
	await _espera(func():
		return nave.global_position.distance_to(planeta.global_position) - radio < 3000.0, 40.0)
	await _fotogramas(60)
	var surf: Node = planeta.planet_surface
	await _espera(func(): return surf._has_patch and surf._build_task == -1, 60.0)
	await _fotogramas(600)

	var cam_cabina := get_root().get_camera_3d()
	print("  camara del juego: %s" % (cam_cabina.get_path() if cam_cabina else "ninguna"))
	var cristal := nave.find_child("Freelancer_Cristales", true, false) as MeshInstance3D
	print("  cupula: %s" % (cristal.get_path() if cristal else "NO ESTA"))
	var up := (nave.global_position - planeta.global_position).normalized()
	var ojo: Vector3 = cam_cabina.global_position if cam_cabina else nave.global_position
	var ref := up.cross(Vector3.FORWARD if absf(up.dot(Vector3.FORWARD)) < 0.9 else Vector3.RIGHT).normalized()
	var ref2 := up.cross(ref).normalized()
	# Hacia donde mira el morro, aplanado: el primer rumbo; luego +120 y +240 grados
	var morro := -nave.global_transform.basis.z
	morro = (morro - up * morro.dot(up)).normalized() if absf(morro.dot(up)) < 0.95 else ref
	print("  ojo a %.1f m del centro de la nave" % ojo.distance_to(nave.global_position))

	# Los ajustes de TU servidor (server/data/ajustes.json): la luz ambiente y demas como en tu partida.
	var fa := FileAccess.open("E:/naves mmo/server/data/ajustes.json", FileAccess.READ)
	if fa:
		var jd = JSON.parse_string(fa.get_as_text())
		if jd is Dictionary and jd.get("valores") is Dictionary:
			var mezcla: Dictionary = Ajustes.valores.duplicate()
			mezcla.merge(jd["valores"], true)
			Ajustes.valores = mezcla
			print("  ajustes de tu servidor: %d (ambiente dia %.2f)" % [(jd["valores"] as Dictionary).size(), Ajustes.f("luz_ambiente_dia", 1.6)])
	# La camara del juego en vista de cabina (la C) para que la nave apague lo que estorba desde dentro;
	# luego se CONGELA el juego (paused) y una camara quieta en el ojo del piloto fotografia el mismo
	# instante con cada variante: nada se mueve entre una foto y otra.
	cam_cabina.call("pon_vista_cabina", true)
	await _fotogramas(120)
	var ojo_c: Vector3 = cam_cabina.global_position
	var morro_n := nave.global_transform.basis.z
	morro_n = (morro_n - up * morro_n.dot(up)).normalized() if absf(morro_n.dot(up)) < 0.95 else ref
	paused = true
	var cam := Camera3D.new()
	cam.far = 60000.0
	cam.fov = 82.0
	cam.process_mode = Node.PROCESS_MODE_ALWAYS
	_main.add_child(cam)
	for c in get_root().find_children("*", "CanvasLayer", true, false):
		if (c as CanvasLayer).layer >= 0:
			(c as CanvasLayer).visible = false
	var capas_bajo: Array = []
	for c in get_root().find_children("*", "CanvasLayer", true, false):
		if (c as CanvasLayer).layer < 0:
			capas_bajo.append(c)
	var env: Environment = (_main.get_node("WorldEnvironment") as WorldEnvironment).environment
	print("  entorno: glow %s (modo %d, umbral %.2f, intensidad %.2f, bloom %.2f)  niebla %s %.5f  volumetrica %s  ajuste color %s (contraste %.2f, saturacion %.2f)  tonemap %d blanco %.1f exposicion %.2f  ambiente %s x%.2f" % [
		env.glow_enabled, env.glow_blend_mode, env.glow_hdr_threshold, env.glow_intensity, env.glow_bloom,
		env.fog_enabled, env.fog_density, env.volumetric_fog_enabled, env.adjustment_enabled, env.adjustment_contrast,
		env.adjustment_saturation, env.tonemap_mode, env.tonemap_white, env.tonemap_exposure, env.ambient_light_color, env.ambient_light_energy])
	var guarda := {"glow": env.glow_enabled, "fog": env.fog_enabled, "adj": env.adjustment_enabled, "amb": env.ambient_light_energy,
		"vol": env.volumetric_fog_enabled, "tm": env.tonemap_mode, "white": env.tonemap_white}
	var casos := [
		["vol_off (como tu)", {"vol": false}],
		["vol_off SOLO sin niebla", {"vol": false, "fog": false}],
		["vol_off SOLO sin luces", {"vol": false, "sol": 0.0, "amb": 0.0, "emi": true}],
		["vol_off niebla x0.25", {"vol": false, "dens": 0.25}],
		["vol_off niebla x0.05", {"vol": false, "dens": 0.05}],
		["vol_on", {}],
	]
	if OS.get_environment("CASOS") == "viejos":
		casos = [["normal", {}], ["sin_resplandor", {"glow": false}], ["sin_niebla", {"fog": false}], ["sin_volumetrica", {"vol": false}],
			["sin_cristal", {"cristal": false}], ["sin_capas", {"capas": false}], ["ambiente_mitad", {"amb": guarda["amb"] * 0.5}],
			["tonemap_agx", {"tm": 4, "white": 16.0}], ["sin_ajuste_color", {"adj": false}], ["sin_resplandor_ni_niebla", {"glow": false, "fog": false}]]
	var dens0 := env.fog_density
	var sol0 := (_main.get_node("StarLight") as DirectionalLight3D).light_energy
	var mats_ciudad: Array = []
	for n in _main.find_children("*", "GeometryInstance3D", true, false):
		var m = (n as GeometryInstance3D).material_override
		if m is ShaderMaterial and (m as ShaderMaterial).shader and (m as ShaderMaterial).shader.resource_path.ends_with("planet_city.gdshader") and not m in mats_ciudad:
			mats_ciudad.append(m)
	print("  materiales de ciudad: %d" % mats_ciudad.size())
	var atmos: Array = []
	for n in _main.find_children("*", "GeometryInstance3D", true, false):
		var gi := n as GeometryInstance3D
		for m in [gi.material_override, gi.get("material_overlay")] + ([(gi as MeshInstance3D).get_active_material(0)] if gi is MeshInstance3D and (gi as MeshInstance3D).mesh else []):
			if m is ShaderMaterial and (m as ShaderMaterial).shader and (m as ShaderMaterial).shader.resource_path.ends_with("atmosphere.gdshader"):
				if not gi in atmos:
					atmos.append(gi)
	print("  atmosferas: %d" % atmos.size())
	var hechas: Array = []
	for r in range(3):
		var giro: float = [0.0, 60.0, -60.0][r]
		var dir := morro_n.rotated(up, deg_to_rad(giro))
		cam.look_at_from_position(ojo_c, ojo_c + dir * 100.0 - up * 10.0, up)
		cam.make_current()
		var fila: Array = []
		for cs in casos:
			var cfg: Dictionary = cs[1]
			env.glow_enabled = cfg.get("glow", guarda["glow"])
			env.fog_enabled = cfg.get("fog", guarda["fog"])
			env.volumetric_fog_enabled = cfg.get("vol", guarda["vol"])
			env.adjustment_enabled = cfg.get("adj", guarda["adj"])
			env.ambient_light_energy = cfg.get("amb", guarda["amb"])
			env.tonemap_mode = cfg.get("tm", guarda["tm"])
			env.tonemap_white = cfg.get("white", guarda["white"])
			env.fog_density = dens0 * float(cfg.get("dens", 1.0))
			for g in atmos:
				(g as GeometryInstance3D).visible = cfg.get("atmo", true)
			for g in mats_ciudad:
				for u in ["window_energy", "neon_energy", "beacon_energy"]:
					(g as ShaderMaterial).set_shader_parameter(u, 0.0 if cfg.get("emi", false) else {"window_energy": 2.6, "neon_energy": 1.4, "beacon_energy": 2.6}[u])
			(_main.get_node("StarLight") as DirectionalLight3D).light_energy = float(cfg.get("sol", sol0))
			if cristal:
				cristal.visible = cfg.get("cristal", true)
			for c in capas_bajo:
				(c as CanvasLayer).visible = cfg.get("capas", true)
			await _fotogramas(12)
			var img := get_root().get_texture().get_image()
			var ruta := _dir.path_join("cabina_%d_%s.png" % [r, cs[0]])
			img.save_png(ruta)
			fila.append([cs[0], ruta])
			print("  rumbo %d %-26s luminancia %.3f  contraste %.3f" % [r, cs[0], _luminancia(img), _contraste(img)])
		hechas.append(fila)
	await _hojas(hechas)
	print("
Todo bien")
	quit(0)


# Desviacion de la luminancia en la franja de la ciudad: lo "lavado" es poco contraste.
func _contraste(img: Image) -> float:
	var vals: Array = []
	for y in range(int(img.get_height() * 0.25), int(img.get_height() * 0.55), 6):
		for x in range(int(img.get_width() * 0.2), int(img.get_width() * 0.8), 6):
			vals.append(img.get_pixel(x, y).get_luminance())
	var m := 0.0
	for v in vals:
		m += v
	m /= maxf(vals.size(), 1)
	var d := 0.0
	for v in vals:
		d += (v - m) * (v - m)
	return sqrt(d / maxf(vals.size(), 1))


func _hojas(hechas: Array) -> void:
	var vp := get_root()
	for r in hechas.size():
		var lista: Array = hechas[r]
		var col := 3
		var w := 620
		var h := 349
		var filas := int(ceil(lista.size() / float(col)))
		var capa := CanvasLayer.new()
		capa.layer = 100
		vp.add_child(capa)
		var fondo := ColorRect.new()
		fondo.color = Color(0.06, 0.07, 0.09)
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
		hoja.save_png(_dir.path_join("hoja_cabina_%d.png" % r))
		print("  hoja hoja_cabina_%d.png" % r)
		vp.size = tam_previo
		capa.queue_free()
		await _fotogramas(2)
