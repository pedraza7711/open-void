extends SceneTree

# LA VISTA SE QUEDA DONDE LA DEJES.
#
# La nave mantiene un alabeo y no se nivela sola. La camara sigue a la
# NAVE, no al planeta, asi que el horizonte se inclina con ella: lo que
# se ve es lo que se dejo, no un encuadre que se recoloca solo.
#
# Se sacan tres fotos con alabeos distintos, todos SOSTENIDOS: nadie
# toca los mandos entre foto y foto.

const R := 7000.0
const SEED := 3.7
const SEA := 0.30
const ALTURA := 300.0
# Latitud 25 y rumbo 12 grados respecto al meridiano: latitud templada,
# donde hay color, y un error de alabeo falso de -24 grados, del orden de
# lo que se ve jugando. Solo se
# anula volando exactamente a lo largo de un meridiano; en el ecuador
# rumbo al este llega a -80. Y SIEMPRE es negativo, o sea a la izquierda:
# por eso la nave nunca se caia hacia el otro lado.
const LATITUD := 25.0
const AZIMUT := 12.0

var _out := "user://shots"
var _cam: Camera3D
var _nave: Node3D
var _paso := 0
var _alabeo := 0.0
var _surf: Node3D
var _pos := Vector3.ZERO
var _rot_y := 0.0
var _rot_x := 0.0


func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute(_out)
	var vp := get_root()
	vp.size = Vector2i(1280, 720)
	var mundo := Node3D.new()
	mundo.name = "Mundo"
	vp.add_child(mundo)

	# Luz igual que en Main.tscn.
	var sol := DirectionalLight3D.new()
	sol.light_color = Color(1.0, 0.96, 0.89)
	sol.light_energy = 2.6
	sol.light_specular = 1.2
	mundo.add_child(sol)
	sol.rotation_degrees = Vector3(-35.0, 28.0, 0.0)
	var dir_sol: Vector3 = -Basis.from_euler(sol.rotation).z

	var relleno := DirectionalLight3D.new()
	relleno.light_color = Color(0.34, 0.40, 0.52)
	relleno.light_energy = 0.30
	mundo.add_child(relleno)
	relleno.rotation_degrees = Vector3(45.0, 210.0, 0.0)

	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color(0.01, 0.012, 0.02)
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.22, 0.235, 0.27)
	e.ambient_light_energy = 0.24
	e.tonemap_mode = Environment.TONE_MAPPER_ACES
	e.tonemap_white = 6.0
	env.environment = e
	mundo.add_child(env)

	# --- Planeta ---
	var mi := MeshInstance3D.new()
	var sph := SphereMesh.new()
	sph.radius = R
	sph.height = R * 2.0
	sph.radial_segments = 128
	sph.rings = 64
	mi.mesh = sph
	var mat := ShaderMaterial.new()
	mat.shader = load("res://shaders/planet_biomes.gdshader")
	mat.set_shader_parameter("planet_radius", R)
	mat.set_shader_parameter("terrain_seed", SEED)
	load("res://scripts/OlasMar.gd").aplica(mat, SEED, R)
	mat.set_shader_parameter("sea_level", SEA)
	mat.set_shader_parameter("sun_direction", dir_sol)
	mat.set_shader_parameter("apply_displacement", true)
	mat.set_shader_parameter("normal_eps", 90.0)
	mat.set_shader_parameter("grain_scale", 260.0)
	mat.set_shader_parameter("mesh_cell_size", TAU * R / 128.0)
	mi.material_override = mat
	mundo.add_child(mi)

	var at := MeshInstance3D.new()
	var as_ := SphereMesh.new()
	as_.radius = 7950.0
	as_.height = 15900.0
	as_.radial_segments = 64
	as_.rings = 32
	at.mesh = as_
	at.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var am := ShaderMaterial.new()
	am.shader = load("res://shaders/atmosphere.gdshader")
	am.set_shader_parameter("atmo_color", Color(0.22, 0.55, 1.0))
	am.set_shader_parameter("sunset_color", Color(1.0, 0.55, 0.25))
	am.set_shader_parameter("rim_power", 5.5)
	am.set_shader_parameter("intensity", 1.15)
	am.set_shader_parameter("density", 1.15)
	am.set_shader_parameter("density_inside", 4.0)
	am.set_shader_parameter("sun_boost", 1.6)
	am.set_shader_parameter("shell_radius", 7950.0)
	am.set_shader_parameter("surface_radius", 7150.0)
	am.set_shader_parameter("sun_direction", dir_sol)
	at.material_override = am
	mundo.add_child(at)

	var surf: Node3D = load("res://scripts/PlanetSurface.gd").new()
	surf.sea_level = SEA
	mundo.add_child(surf)
	surf.setup(R, SEED)
	surf.far_sphere = mi

	# El planeta que buscara la nave para su vertical, y la camara para
	# la suya. Se registra como en el juego, en Main.active_ships.
	var planeta := PlanetaFalso.new()
	planeta.planet_radius = R
	planeta.terrain_seed = SEED
	planeta.sea_level = SEA
	mundo.add_child(planeta)
	planeta.global_position = Vector3.ZERO
	var main := MainFalso.new()
	main.name = "Main"
	vp.add_child(main)
	main.active_ships["planeta"] = planeta

	# --- Nave sobre el ecuador ---
	# Sitio y rumbo de la nave.
	var la := deg_to_rad(LATITUD)
	var n := Vector3(cos(la), sin(la), 0.0).normalized()
	var este := Vector3.UP.cross(n).normalized()
	var norte := n.cross(este).normalized()
	var az := deg_to_rad(AZIMUT)
	var morro := (norte * cos(az) + este * sin(az)).normalized()
	_pos = n * (R + ALTURA)
	_rot_y = rad_to_deg(atan2(morro.x, morro.z))
	_rot_x = rad_to_deg(atan2(morro.y, sqrt(morro.x * morro.x + morro.z * morro.z)))

	_nave = load("res://scenes/Ship.tscn").instantiate()
	mundo.add_child(_nave)
	_nave.setup("p", "Prueba", true)

	_cam = load("res://scripts/CameraOrbit.gd").new()
	mundo.add_child(_cam)
	_cam.target_node = _nave
	_cam.chase_enabled = true
	_cam.distance = 15.0
	_cam.chase_height = 0.10
	_cam.current = true

	_surf = surf


class PlanetaFalso extends Node3D:
	var entity_type := "planet"
	var planet_radius := 7000.0
	var terrain_seed := 3.7
	var sea_level := 0.30


class MainFalso extends Node:
	var active_ships := {}


func _manda() -> void:
	# Morro tangente a la superficie y alas A NIVEL: el servidor manda
	# rotZ = 0, o sea "no estoy inclinada".
	var vertical := _pos.normalized()
	var g := deg_to_rad(_rot_y)
	var c := cos(deg_to_rad(_rot_x))
	var morro := Vector3(sin(g) * c, sin(deg_to_rad(_rot_x)), cos(g) * c).normalized()
	var plano := (vertical - morro * vertical.dot(morro)).normalized()
	var arriba := plano.rotated(morro, deg_to_rad(_alabeo)).normalized()
	_nave.update_server_state({
		"x": _pos.x, "y": _pos.y, "z": _pos.z,
		"rotY": _rot_y, "rotX": _rot_x, "rotZ": _alabeo,
		"upX": arriba.x, "upY": arriba.y, "upZ": arriba.z,
		"speed": 90.0, "entityType": "ship", "manualFlight": true,
		"altitude": int(ALTURA), "isInAtmosphere": true,
	})


func _process(_d: float) -> bool:
	_paso += 1
	_manda()
	if _surf:
		_surf.update_for_viewer(_pos)
	if _paso == 1400:
		_mide("alas a nivel")
		_guarda("vista_nivelada.png")
		_alabeo = -35.0
	if _paso == 2800:
		_mide("35 a la izquierda")
		_guarda("vista_alabeo_izq.png")
		_alabeo = 55.0
	if _paso == 4200:
		_mide("55 a la derecha")
		_guarda("vista_alabeo_der.png")
		return true
	return false


# Lo que hay que comprobar no se ve bien a ojo en una foto con el planeta
# curvado de fondo: se mide.
func _mide(etiqueta: String) -> void:
	var pivote := _nave.get_node("VisualPivot") as Node3D
	var arriba_nave: Vector3 = pivote.global_transform.basis.y.normalized()
	var arriba_cam: Vector3 = _cam.global_transform.basis.y.normalized()
	var desfase := rad_to_deg(arriba_nave.angle_to(arriba_cam))

	# Alabeo APARENTE: cuanto se ve girada la nave dentro del encuadre. Si
	# la camara sigue a la nave, esto es cero y la que gira es el mundo.
	var eje_cam: Vector3 = -_cam.global_transform.basis.z
	var proy := (arriba_nave - eje_cam * arriba_nave.dot(eje_cam)).normalized()
	var der_cam: Vector3 = _cam.global_transform.basis.x
	var aparente := rad_to_deg(atan2(proy.dot(der_cam), proy.dot(arriba_cam)))
	print("%-34s alabeo pedido %6.1f   la camara se desvia %5.2f   la nave se ve girada %6.2f"
		% [etiqueta, _alabeo, desfase, aparente])


func _guarda(nombre: String) -> void:
	var img := get_root().get_texture().get_image()
	img.save_png(_out + "/" + nombre)
	print("guardada ", nombre)
