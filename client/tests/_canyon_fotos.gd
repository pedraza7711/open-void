extends SceneTree

# Banco de fotos del cañón de Kaisu: superficie desde varias alturas y el
# interior de la garganta desde varios angulos. Misma iluminacion que
# planet_shots.gd (copiada de Main.tscn).

const PatchTerrain = preload("res://scripts/PlanetTerrain.gd")

const R := 7000.0
const SEED := 1005.4
const SEA := 0.0

var _shots := []
var _idx := 0
var _cam: Camera3D
var _surf: Node3D


func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute("user://shots_canyon2")
	var vp := get_root()
	vp.size = Vector2i(1280, 800)
	var world := Node3D.new()
	vp.add_child(world)

	var star := DirectionalLight3D.new()
	star.name = "StarLight"
	star.light_color = Color(1.0, 0.96, 0.89)
	star.light_energy = 2.6
	star.light_specular = 1.2
	star.shadow_enabled = true
	star.shadow_bias = 0.04
	star.shadow_normal_bias = 1.5
	star.directional_shadow_max_distance = 900.0
	star.light_volumetric_fog_energy = 0.5
	world.add_child(star)
	star.rotation_degrees = Vector3(-35.0, 28.0, 0.0)
	var sun_dir: Vector3 = -Basis.from_euler(star.rotation).z

	var fill := DirectionalLight3D.new()
	fill.light_color = Color(0.34, 0.40, 0.52)
	fill.light_energy = 0.30
	fill.light_specular = 0.3
	world.add_child(fill)
	fill.rotation_degrees = Vector3(45.0, 210.0, 0.0)

	var rim := DirectionalLight3D.new()
	rim.light_color = Color(0.48, 0.64, 0.86)
	rim.light_energy = 0.55
	rim.light_specular = 0.8
	world.add_child(rim)
	rim.rotation_degrees = Vector3(-20.0, 120.0, 0.0)

	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color(0.01, 0.012, 0.02)
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.30, 0.28, 0.26)
	e.ambient_light_energy = 0.34
	e.tonemap_mode = Environment.TONE_MAPPER_ACES
	e.tonemap_white = 6.0
	e.glow_enabled = true
	e.glow_hdr_threshold = 1.0
	e.glow_intensity = 0.6
	e.glow_bloom = 0.05
	env.environment = e
	world.add_child(env)

	# Esfera lejana (para orbita/alta) + parche de aterrizaje.
	var far_mi := MeshInstance3D.new()
	var sph := SphereMesh.new()
	sph.radius = R
	sph.height = R * 2.0
	sph.radial_segments = 384
	sph.rings = 192
	far_mi.mesh = sph
	var far_mat := ShaderMaterial.new()
	far_mat.shader = load("res://shaders/planet_biomes.gdshader")
	far_mi.material_override = far_mat
	world.add_child(far_mi)

	var surf: Node3D = load("res://scripts/PlanetSurface.gd").new()
	surf.sea_level = SEA
	world.add_child(surf)
	surf.setup(R, SEED)
	surf.far_sphere = far_mi
	if surf._material:
		_perfil(surf._material, sun_dir)
	_perfil(far_mat, sun_dir)
	far_mat.set_shader_parameter("apply_displacement", true)
	far_mat.set_shader_parameter("normal_eps", 90.0)
	far_mat.set_shader_parameter("mesh_cell_size", TAU * R / 384.0)
	_surf = surf

	_cam = Camera3D.new()
	_cam.fov = 72.0
	_cam.far = 60000.0
	_cam.near = 0.5
	world.add_child(_cam)

	# --- Direcciones con borde de canon marcado (halladas por node) ---
	var d1 := Vector3(0.5378907628635254, -0.8398154717163224, 0.07337234282742666).normalized()
	var d2 := Vector3(-0.5091654649015157, 0.5367935977368533, -0.6727578782744568).normalized()
	var d3 := Vector3(-0.14769863937020675, -0.031173385281936715, -0.9885410117836556).normalized()
	var d4 := Vector3(0.8028706361589327, 0.5924231370753059, -0.0665850452549521).normalized()
	var dmesa := Vector3(0.05, 0.99, 0.10).normalized()   # cerca del polo: comprobado alto (meseta)

	# --- 01-05: orbita, alta, aproximacion, baja, posado, sobre d1 ---
	var s1: float = PatchTerrain.surface_radius(d1, R, SEED, SEA)
	_shots.append(["01_orbita", d1 * (R * 2.4), Vector3.ZERO])
	_shots.append(["02_alta", d1 * (s1 + 2400.0), Vector3.ZERO])
	_shots.append(["03_aproximacion", d1 * (s1 + 700.0), Vector3.ZERO])
	_shots.append(["04_baja", d1 * (s1 + 220.0), Vector3.ZERO])

	# --- Otras zonas del canon: vista oblicua desde arriba (como una foto
	# aerea real) y vuelo bajo siguiendo la garganta -angulos que se ven
	# jugando de verdad, no un borde al ras que fuerza el peor caso-.
	for info in [["05_zona2", d2], ["06_zona3", d3], ["07_zona4", d4]]:
		var dd: Vector3 = info[1]
		var ss: float = PatchTerrain.surface_radius(dd, R, SEED, SEA)
		var eje := Vector3.UP if absf(dd.y) < 0.9 else Vector3.RIGHT
		var lado := dd.cross(eje).normalized()
		var frente := dd.cross(lado)
		# Oblicua: camara a 400 u de altura, 500 u atras, mirando hacia el punto.
		_shots.append([str(info[0]) + "a_aerea", dd * (ss + 400.0) - frente * 500.0, dd * ss])
		# Vuelo bajo: 35 u sobre el suelo (altura de nave), mirando adelante.
		_shots.append([str(info[0]) + "b_vuelo_bajo", dd * (ss + 35.0) - frente * 60.0,
			dd * (ss + 20.0) + frente * 260.0])

	# --- Dentro de la garganta: a la altura de una nave, mirando a lo largo
	# del cañon. Se busca el fondo real cerca del punto (la superficie
	# posable ya es el lecho del canon en estas direcciones).
	for info in [["09_garganta_d1", d1], ["10_garganta_d3", d3]]:
		var dd: Vector3 = info[1]
		var eje := Vector3.UP if absf(dd.y) < 0.9 else Vector3.RIGHT
		var lado := dd.cross(eje).normalized()
		var frente := dd.cross(lado)
		var fondo: float = PatchTerrain.surface_radius(dd, R, SEED, SEA)
		var pos_g: Vector3 = dd * (fondo + 40.0) - frente * 120.0
		_shots.append([str(info[0]), pos_g, pos_g + frente * 400.0 - dd * 15.0])

	# --- Meseta: posado en el altiplano ---
	var sm: float = PatchTerrain.surface_radius(dmesa, R, SEED, SEA)
	var ejem := Vector3.UP if absf(dmesa.y) < 0.9 else Vector3.RIGHT
	var ladom := dmesa.cross(ejem).normalized()
	var frentem := dmesa.cross(ladom)
	_shots.append(["08_meseta_posado", dmesa * (sm + 8.0), dmesa * (sm + 8.0) + frentem * 200.0 - dmesa * 20.0])

	_ejecuta.call_deferred()


func _perfil(mat: ShaderMaterial, sun_dir: Vector3) -> void:
	mat.set_shader_parameter("planet_radius", R)
	mat.set_shader_parameter("terrain_seed", SEED)
	load("res://scripts/OlasMar.gd").aplica(mat, SEED, R)
	mat.set_shader_parameter("sea_level", SEA)
	mat.set_shader_parameter("detail_strength", 1.0)
	mat.set_shader_parameter("sun_direction", sun_dir)
	mat.set_shader_parameter("shore_color", Color(0.58, 0.36, 0.20))
	mat.set_shader_parameter("lowland_color", Color(0.52, 0.30, 0.16))
	mat.set_shader_parameter("steppe_color", Color(0.62, 0.38, 0.20))
	mat.set_shader_parameter("desert_color", Color(0.72, 0.42, 0.20))
	mat.set_shader_parameter("rock_color", Color(0.56, 0.28, 0.14))
	mat.set_shader_parameter("cliff_color", Color(0.34, 0.16, 0.10))
	mat.set_shader_parameter("ice_color", Color(0.85, 0.78, 0.68))
	mat.set_shader_parameter("deep_water_color", Color(0.05, 0.10, 0.14))
	mat.set_shader_parameter("shallow_water_color", Color(0.10, 0.28, 0.30))
	mat.set_shader_parameter("lava_activity", 0.0)
	mat.set_shader_parameter("water_roughness", 0.10)
	mat.set_shader_parameter("snow_line", 1.3)


func _frames(n: int) -> void:
	for i in range(n):
		await process_frame


func _ejecuta() -> void:
	for s in _shots:
		var nombre: String = s[0]
		var pos: Vector3 = s[1]
		var mira: Vector3 = s[2]
		_cam.global_position = pos
		if mira == Vector3.ZERO:
			_cam.look_at(Vector3.ZERO, pos.normalized())
		else:
			var up_ref := pos.normalized()
			_cam.look_at(mira, up_ref if absf(up_ref.dot((mira - pos).normalized())) < 0.98 else Vector3.UP)

		# Deja que el parche se construya bajo esta camara.
		var t0 := Time.get_ticks_msec()
		_surf.update_for_viewer(_cam.global_position)
		while not _surf._has_patch and Time.get_ticks_msec() - t0 < 15000:
			await process_frame
			_surf.update_for_viewer(_cam.global_position)
		await _frames(20)
		_surf.update_for_viewer(_cam.global_position)
		await _frames(6)
		print("  patch=", _surf._has_patch, " half=", _surf._patch_half_size,
			" cell~", (_surf._patch_half_size * 2.0) / 255.0,
			" mesh_vis=", _surf._mesh_instance.visible if _surf._mesh_instance else "?")

		await RenderingServer.frame_post_draw
		await process_frame
		get_root().get_viewport().get_texture().get_image().save_png(
			"user://shots_canyon2/%s.png" % nombre)
		print("[foto] ", nombre)

	print("LISTO user://shots_canyon2")
	quit()
