extends SceneTree

# Mide el tiempo de fotograma con el planeta en pantalla, en las
# distancias que importan. Sin una referencia previa no hay forma de
# saber si las nubes volumetricas caben en el presupuesto.

const PatchTerrain = preload("res://scripts/PlanetTerrain.gd")
# preload y no el class_name global: recien creado, el nombre aun no
# esta en la cache de clases del proyecto.
const Nubes = preload("res://scripts/CloudNoise.gd")
const R := 7000.0
const SEED := 3.7
const SEA := 0.30

var _cam: Camera3D
var _surface: Node3D
var _tomas := []
var _idx := 0
var _n := 0
var _acum := 0.0
var _peor := 0.0
var _calentando := 0


func _initialize() -> void:
	var vp := get_root()
	vp.size = Vector2i(1280, 720)
	# Sin esto todo sale a 16.67 ms clavados y la medida no dice nada:
	# lo unico que se estaria midiendo es la sincronia vertical.
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	var world := Node3D.new()
	vp.add_child(world)

	var star := DirectionalLight3D.new()
	star.name = "StarLight"
	star.light_energy = 2.6
	world.add_child(star)
	star.rotation_degrees = Vector3(-35.0, 28.0, 0.0)
	var sun_dir: Vector3 = -Basis.from_euler(star.rotation).z

	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.22, 0.235, 0.27)
	e.ambient_light_energy = 0.24
	e.tonemap_mode = Environment.TONE_MAPPER_ACES
	e.tonemap_white = 6.0
	env.environment = e
	world.add_child(env)

	var mi := MeshInstance3D.new()
	var sph := SphereMesh.new()
	sph.radius = R; sph.height = R * 2.0
	sph.radial_segments = 128; sph.rings = 64
	mi.mesh = sph
	var mat := ShaderMaterial.new()
	mat.shader = load("res://shaders/planet_biomes.gdshader")
	mat.set_shader_parameter("cp_fisico", OS.get_environment("SIN_CIELO_FISICO") != "1")
	mat.set_shader_parameter("planet_radius", R)
	mat.set_shader_parameter("terrain_seed", SEED)
	load("res://scripts/OlasMar.gd").aplica(mat, SEED, R)
	mat.set_shader_parameter("sea_level", SEA)
	mat.set_shader_parameter("sun_direction", sun_dir)
	mat.set_shader_parameter("apply_displacement", true)
	mat.set_shader_parameter("mesh_cell_size", TAU * R / 128.0)
	mat.set_shader_parameter("pixel_scale", 2.0 * tan(deg_to_rad(70.0) * 0.5) / 720.0)
	if OS.get_environment("VOLUMETRICAS") == "1":
		mat.set_shader_parameter("cloud_shape", Nubes.shape_texture())
		mat.set_shader_parameter("cloud_shadow", 0.85)
		mat.set_shader_parameter("cloud_seed", SEED * 2.3)
	mi.material_override = mat
	world.add_child(mi)

	var cl := MeshInstance3D.new()
	var cs := SphereMesh.new()
	var r_concha: float = 7520.0 if OS.get_environment("VOLUMETRICAS") == "1" else 7400.0
	cs.radius = r_concha; cs.height = r_concha * 2.0
	cs.radial_segments = 96; cs.rings = 48
	cl.mesh = cs
	cl.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var cm := ShaderMaterial.new()
	if OS.get_environment("VOLUMETRICAS") == "1":
		cm.shader = load("res://shaders/planet_clouds_vol.gdshader")
		cm.set_shader_parameter("cp_fisico", OS.get_environment("SIN_CIELO_FISICO") != "1")
		# Como en el juego (ShipController): siempre despues de la atmosfera.
		cm.render_priority = 1
		cm.set_shader_parameter("shape_noise", Nubes.shape_texture())
		cm.set_shader_parameter("detail_noise", Nubes.detail_texture())
		cm.set_shader_parameter("cloud_bottom", 7300.0)
		cm.set_shader_parameter("cloud_top", 7520.0)
		cm.set_shader_parameter("seed_offset", SEED * 2.3)
		var pasos := OS.get_environment("PASOS")
		if pasos != "":
			cm.set_shader_parameter("steps", int(pasos))
	else:
		cm.shader = load("res://shaders/planet_clouds.gdshader")
		cm.set_shader_parameter("shell_radius", 7400.0)
		cm.set_shader_parameter("approach_fade", 1400.0)
	cm.set_shader_parameter("sun_direction", sun_dir)
	cl.material_override = cm
	world.add_child(cl)

	var at := MeshInstance3D.new()
	var as_ := SphereMesh.new()
	# La concha del juego (ShipController): 7950 sobre un suelo de 7150.
	as_.radius = 7950.0; as_.height = 15900.0
	as_.radial_segments = 64; as_.rings = 32
	at.mesh = as_
	at.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var am := ShaderMaterial.new()
	am.shader = load("res://shaders/atmosphere.gdshader")
	am.set_shader_parameter("cp_fisico", OS.get_environment("SIN_CIELO_FISICO") != "1")
	am.set_shader_parameter("sun_direction", sun_dir)
	am.set_shader_parameter("density", 1.15)
	am.set_shader_parameter("density_inside", 4.0)
	am.set_shader_parameter("shell_radius", 7950.0)
	am.set_shader_parameter("surface_radius", 7150.0)
	# FISICA=0: el halo pintado de antes, para comparar el coste.
	am.set_shader_parameter("fisica", OS.get_environment("FISICA") != "0")
	at.material_override = am
	world.add_child(at)

	var surf: Node3D = load("res://scripts/PlanetSurface.gd").new()
	surf.sea_level = SEA
	world.add_child(surf)
	surf.setup(R, SEED)
	surf.far_sphere = mi
	_surface = surf

	_cam = Camera3D.new()
	_cam.fov = 70.0
	_cam.far = 150000.0
	_cam.near = 0.5
	world.add_child(_cam)

	var d := Vector3(-0.2756, 0.4933, 0.8251).normalized()
	var suelo: float = PatchTerrain.surface_radius(d, R, SEED, SEA)
	_tomas = [
		["orbita", d * (R * 2.4)],
		["alta   ", d * (R + 2400.0)],
		["baja   ", d * (suelo + 220.0)],
		["posado ", d * (suelo + 22.0)],
		["en_nube", d * 7360.0],
	]


func _process(delta: float) -> bool:
	if _idx >= _tomas.size():
		return true

	var t: Array = _tomas[_idx]
	if _calentando == 0:
		var pos: Vector3 = t[1]
		var radial := pos.normalized()
		if _idx >= 2:
			var semilla := Vector3.UP if absf(radial.y) < 0.9 else Vector3.RIGHT
			var fwd := radial.cross(semilla).normalized()
			_cam.look_at_from_position(pos, pos + fwd - radial * 0.2, radial)
		else:
			_cam.look_at_from_position(pos, Vector3.ZERO, Vector3.RIGHT)
		_surface.update_for_viewer(pos)

	_calentando += 1
	# Los primeros fotogramas compilan shaders y construyen el parche.
	if _calentando < 90:
		_surface.update_for_viewer(_cam.global_position)
		return false

	_acum += delta
	_peor = maxf(_peor, delta)
	_n += 1

	if _n >= 120:
		print("%s  media %6.2f ms (%5.1f fps)   peor %6.2f ms"
			% [t[0], (_acum / _n) * 1000.0, _n / _acum, _peor * 1000.0])
		_idx += 1
		_calentando = 0
		_acum = 0.0; _n = 0; _peor = 0.0
	return false
