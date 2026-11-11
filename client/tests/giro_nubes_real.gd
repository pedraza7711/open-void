extends SceneTree

# EL TONO DE UNA NUBE NO PUEDE DEPENDER DE HACIA DONDE SE MIRA
#
#     DESIERTO=1 SCRIPT=giro_nubes_real VENTANA=1 FOTOS=<dir> \
#         node server/tests/carga_cliente_real.js
#
# Main.tscn de verdad, con la nave a 25 m sobre un desierto de Jita Prime I
# con el sol bajo (niebla del bioma, calima y luz del juego, que el banco de
# fotos no reproduce del todo). La camara da una vuelta entera mirando un
# poco por encima del horizonte, y ademas hace pares de tomas separadas solo
# unos grados: una misma nube tiene que salir del mismo tono en las dos.

const PatchTerrain = preload("res://scripts/PlanetTerrain.gd")
var ID := (OS.get_environment("PLANETA_ID") if OS.has_environment("PLANETA_ID") else "planet_G0_0_1")  # el planeta lo dice el lanzador (antes, planet_jita_1)

var _red: Node
var _main: Node
var _dir := ""


func _initialize() -> void:
	Engine.max_fps = 60
	create_timer(300.0).timeout.connect(func():
		print("  MAL  el banco no termino en 300 s")
		quit(1))
	if OS.get_environment("SITIO") != "":
		ID = OS.get_environment("SITIO").split(":")[1]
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
		return p != null and is_instance_valid(p) and p.is_entity_configured, 20.0)
	if not hay:
		print("  MAL  no aparece el planeta")
		quit(1)
		return
	var planeta: Node3D = _main.active_ships[ID]
	var nave: Node3D = _main.local_ship_node
	var R: float = planeta.planet_radius
	var P := planeta.global_position
	await _fotogramas(60)
	# ASENTAR=<n>: n fotogramas mas, para que el ambiente del bioma (niebla,
	# calima, helada) termine su suavizado antes de las fotos.
	if OS.get_environment("ASENTAR") != "":
		await _fotogramas(int(OS.get_environment("ASENTAR")))
	var d := (nave.global_position - P).normalized()
	var suelo: float = PatchTerrain.surface_radius(d, R, planeta.terrain_seed, planeta.sea_level)
	var al_sol := (_main.get_node("StarLight") as DirectionalLight3D).global_transform.basis.z.normalized()
	print("  hacia el sol: ", al_sol)
	print("  sol sobre el horizonte: %.3f   altitud nave %.1f" % [al_sol.dot(d),
		(nave.global_position - P).length() - suelo])
	var sol_h := (al_sol - d * al_sol.dot(d)).normalized()
	var lado := d.cross(sol_h).normalized()

	# SIN_GLOW=1: apaga el resplandor de pantalla, para aislarlo.
	if OS.get_environment("SIN_GLOW") == "1":
		for we in _main.find_children("*", "WorldEnvironment", true, false):
			(we as WorldEnvironment).environment.glow_enabled = false
	# OCULTA=<nombre>,<nombre>: esconde esos nodos (por nombre, en todo el arbol).
	for nom in OS.get_environment("OCULTA").split(",", false):
		for n in _main.find_children(nom, "Node3D", true, false):
			(n as Node3D).visible = false
			# PlanetSurface vuelve a poner visible lo suyo cada fotograma.
			if n is VisualInstance3D:
				(n as VisualInstance3D).layers = 0
			print("  oculto ", n.get_path())
	# PRIORIDAD_NUBES=<n>: fuerza el orden de dibujo de las nubes respecto de
	# la atmosfera (render_priority 0), para ver los dos ordenes posibles.
	if OS.get_environment("PRIORIDAD_NUBES") != "":
		for n in _main.find_children("Clouds", "MeshInstance3D", true, false):
			((n as MeshInstance3D).material_override as Material).render_priority = int(OS.get_environment("PRIORIDAD_NUBES"))
	var cam := Camera3D.new()
	cam.fov = 70.0
	cam.near = 0.5
	cam.far = 150000.0
	_main.add_child(cam)
	cam.make_current()
	# Lejos de la nave: el piloto arranca dentro, y su interior esta ahi.
	var d2 := (d + lado * 80.0 / R).normalized()
	var pos := P + d2 * (PatchTerrain.surface_radius(d2, R, planeta.terrain_seed, planeta.sea_level)
		+ (float(OS.get_environment("CAM_ALTO")) if OS.get_environment("CAM_ALTO") != "" else 25.0))
	# CAM_ALTO=<m>: la camara a esa altura sobre el suelo (25); con la de ALTO se ve
	# el borde del parche desde donde lo ve la nave.
	# SONDA=1: lista la geometria a 120-800 m de la camara (para saber que
	# dibuja algo que se ve en la foto).
	if OS.get_environment("SONDA") == "1":
		var vistos := {}
		for g in get_root().find_children("*", "GeometryInstance3D", true, false):
			var gi := g as GeometryInstance3D
			if not gi.is_visible_in_tree():
				continue
			var dd := gi.global_position.distance_to(pos)
			var aabb := gi.get_aabb()
			if gi is MultiMeshInstance3D or (dd > 120.0 and dd < 800.0):
				var mat: Material = gi.material_override
				if mat == null and gi is MeshInstance3D and (gi as MeshInstance3D).mesh and (gi as MeshInstance3D).mesh.get_surface_count() > 0:
					mat = (gi as MeshInstance3D).get_active_material(0)
				var desc := "%s  %s  d=%.0f  aabb=%.0f  mat=%s" % [gi.get_path(), gi.get_class(), dd, aabb.size.length(),
					(mat.get_class() + (" " + str((mat as ShaderMaterial).shader.resource_path) if mat is ShaderMaterial and (mat as ShaderMaterial).shader else "")) if mat else "-"]
				var clave := str(gi.get_parent().get_path()) + gi.get_class()
				vistos[clave] = int(vistos.get(clave, 0)) + 1
				if int(vistos[clave]) <= 3:
					print("  SONDA ", desc)
	var angulos: Array = []
	var giro := OS.get_environment("ANGULOS")
	if giro != "":
		for a in giro.split(","):
			angulos.append(float(a))
	else:
		for k in range(12):
			angulos.append(30.0 * k)
	# QUIETO=<n>: n fotos seguidas sin mover la camara (cada ~0,25 s), para
	# separar lo que cambia con la mirada de lo que cambia con el tiempo.
	var quieto := int(OS.get_environment("QUIETO")) if OS.get_environment("QUIETO") != "" else 0
	if quieto > 0:
		var ang0 := deg_to_rad(float(angulos[0]))
		cam.look_at_from_position(pos, pos + (sol_h * cos(ang0) + lado * sin(ang0)) * 400.0 + d * 50.0, d)
		await _fotogramas(120)
		for i in range(quieto):
			await _fotogramas(15)
			get_root().get_texture().get_image().save_png(_dir.path_join("g_%03d.png" % i))
		quit(0)
		return
	for a in angulos:
		var ang := deg_to_rad(float(a))
		var dir := sol_h * cos(ang) + lado * sin(ang)
		# BAJA=<m>: mira mas hacia abajo (400 m al frente y BAJA m por debajo de la horizontal).
		cam.look_at_from_position(pos, pos + dir * 400.0 + d * (50.0 - float(OS.get_environment("BAJA") if OS.get_environment("BAJA") != "" else "0")), d)
		await _fotogramas(10)
		var surf: Node = planeta.planet_surface
		await _espera(func(): return surf._has_patch and surf._build_task == -1, 30.0)
		await _fotogramas(60)
		var nombre := "g_%03d.png" % int(a)
		get_root().get_texture().get_image().save_png(_dir.path_join(nombre))
		print("  foto ", nombre)
	quit(0)
