extends SceneTree
# Vista de una estacion, para revisarla sin volar hasta ella.
var _paso := 0
var _cam: Camera3D
var _nodo: Node3D

func _process(_d: float) -> bool:
	_paso += 1
	if _paso == 1:
		var vp := get_root()
		vp.size = Vector2i(1280, 720)
		var mundo := Node3D.new()
		vp.add_child(mundo)

		var luz := DirectionalLight3D.new()
		luz.light_energy = 2.2
		luz.light_color = Color(1.0, 0.96, 0.89)
		mundo.add_child(luz)
		luz.rotation_degrees = Vector3(-32.0, 40.0, 0.0)

		var env := WorldEnvironment.new()
		var e := Environment.new()
		e.background_mode = Environment.BG_COLOR
		e.background_color = Color(0.008, 0.010, 0.020)
		e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
		e.ambient_light_color = Color(0.22, 0.235, 0.27)
		e.ambient_light_energy = 0.24
		e.tonemap_mode = Environment.TONE_MAPPER_ACES
		e.tonemap_white = 6.0
		e.glow_enabled = true
		e.glow_intensity = 0.5
		env.environment = e
		mundo.add_child(env)

		var B = load("res://scripts/StationBuilder.gd")
		var tipo: String = OS.get_environment("TIPO")
		if tipo == "":
			tipo = "comercial"
		var datos: Dictionary = B.get_station(tipo, 7)
		_nodo = MeshInstance3D.new()
		_nodo.mesh = datos["mesh"]
		var mats: Array = B.materials()
		for i in range(_nodo.mesh.get_surface_count()):
			_nodo.set_surface_override_material(i, mats[mini(i, mats.size() - 1)])
		mundo.add_child(_nodo)

		var far := OmniLight3D.new()
		far.light_color = Color(0.62, 0.74, 1.0)
		far.light_energy = 2.4
		far.omni_range = 210.0
		mundo.add_child(far)

		var aabb: AABB = _nodo.mesh.get_aabb()
		print("[estacion] tipo=%s  tamaño = %.0f x %.0f x %.0f   muelles=%d"
			% [tipo, aabb.size.x, aabb.size.y, aabb.size.z, datos["docks"].size()])

		_cam = Camera3D.new()
		_cam.fov = 55.0
		_cam.far = 20000.0
		mundo.add_child(_cam)
		var d := float(OS.get_environment("DIST")) if OS.get_environment("DIST") != "" else 320.0
		_cam.look_at_from_position(Vector3(0.62, 0.42, 1.0).normalized() * d,
			Vector3.ZERO, Vector3.UP)
		return false
	if _paso < 8:
		return false
	get_root().get_texture().get_image().save_png(OS.get_environment("SALIDA"))
	print("[estacion] guardada")
	return true
