extends SceneTree

# Fotos de una plaza y de una calle de una ciudad con estilo (NECESITA VENTANA):
#
#     ESTILO=marmol SALIDA=C:/tmp/plaza "E:/godot naves/Godot_v4.7.2-stable_win64.exe" \
#         --path "E:/naves mmo/client" --script tests/ciudad_plazas_fotos.gd
#
# NOCHE=1 pone la ciudad de noche. Tomas: plaza desde el aire, plaza desde el suelo, y calle.

const Ciudad = preload("res://scripts/PlanetCity.gd")
const R := 7000.0
const SEED := 3.7
const SEA := 0.30
const DECK := R + 120.0

var _ciudad: Node3D
var _cam: Camera3D
var _tomas: Array = []
var _n := 0
var _espera := 0
var _dir := ""
var _listo := false
var holder_up := Vector3.UP


func _process(_d: float) -> bool:
	if not _listo:
		_listo = true
		_monta()
		return false
	if _ciudad._en_obra.size() > 0:
		OS.delay_msec(5)
		_ciudad._recoge_obra()
		return false
	if _tomas.is_empty():
		_prepara_tomas()
		return false
	_espera += 1
	if _espera < 10:
		return false
	if _n >= _tomas.size():
		print("fotos en ", _dir)
		quit(0)
		return true
	var t: Array = _tomas[_n]
	if _espera == 10:
		_cam.look_at_from_position(t[1], t[2], holder_up)
		return false
	if _espera < 16:
		return false
	get_root().get_texture().get_image().save_png(_dir.path_join(str(t[0]) + ".png"))
	_n += 1
	_espera = 9
	return false


func _monta() -> void:
	_dir = OS.get_environment("SALIDA")
	if _dir == "":
		_dir = ProjectSettings.globalize_path("user://plazas")
	DirAccess.make_dir_recursive_absolute(_dir)
	var noche := OS.get_environment("NOCHE") != ""
	var datos: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(OS.get_environment("CIUDADES")))[0]
	var arriba_c := Vector3(datos["nx"], datos["ny"], datos["nz"]).normalized()
	var tang := arriba_c.cross(Vector3.UP if absf(arriba_c.y) < 0.9 else Vector3.RIGHT).normalized()
	# Sentido de propagacion de la luz: hacia abajo y algo de lado (dia) o hacia arriba (noche).
	var sol_dir := arriba_c if noche else (-arriba_c * 0.82 + tang * 0.5).normalized()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.02, 0.03, 0.08) if noche else Color(0.55, 0.72, 0.92)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.18, 0.20, 0.32) if noche else Color(0.55, 0.60, 0.68)
	env.ambient_light_energy = 0.5 if noche else 0.55
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var we := WorldEnvironment.new()
	we.environment = env
	get_root().add_child(we)
	var sol := DirectionalLight3D.new()
	sol.transform = Transform3D(Basis.looking_at((-arriba_c * 0.8 + tang * 0.3) if noche else sol_dir), Vector3.ZERO)
	sol.light_energy = 0.25 if noche else 2.4
	sol.shadow_enabled = true
	get_root().add_child(sol)
	_ciudad = Ciudad.new()
	get_root().add_child(_ciudad)
	var estilo := OS.get_environment("ESTILO")
	# La ciudad de verdad de Jita (volcado del servidor): su cubierta esta a la cota que le toca, y con
	# una inventada el terreno queda por encima de la camara.
	datos["estilo"] = estilo if estilo != "" else "marmol"
	_ciudad.setup(R, [datos], sol_dir, SEED, SEA)
	_cam = Camera3D.new()
	_cam.fov = 75.0
	_cam.far = 3000.0
	get_root().add_child(_cam)
	_cam.make_current()
	get_root().size = Vector2i(1600, 900)


func _prepara_tomas() -> void:
	var holder := _ciudad.get_child(0) as Node3D
	var plazas: Array = holder.get_meta("plazas", [])
	print("plazas: ", plazas.size())
	if plazas.is_empty():
		quit(1)
		return
	# La plaza mas cercana al centro (la que se ve desde la pista).
	var mejor: Vector3 = plazas[0]
	for p in plazas:
		if Vector2(p.x, p.z).length() < Vector2(mejor.x, mejor.z).length():
			mejor = p
	var up := Vector3.UP
	holder_up = holder.global_transform.basis.y
	var dirc := Vector2(mejor.x, mejor.z).normalized()
	var fuera := Vector3(dirc.x, 0.0, dirc.y)
	var lat := Vector3(-dirc.y, 0.0, dirc.x)
	var L := func(v: Vector3) -> Vector3: return holder.to_global(v)
	var arriba := up
	_tomas = [
		["01_plaza_aerea", L.call(mejor + fuera * 150.0 + up * 120.0), L.call(mejor + up * 4.0)],
		["02_plaza_suelo", L.call(mejor + lat * 46.0 + up * 3.0 + fuera * 6.0), L.call(mejor + up * 5.0)],
		["03_plaza_centro", L.call(mejor + lat * 24.0 + up * 4.0), L.call(mejor + up * 6.0)],
		["04_calle", L.call(Vector3(190.0, 4.0, 60.0)), L.call(Vector3(420.0, 6.0, 60.0))],
		["05_calle_alta", L.call(Vector3(200.0, 26.0, 80.0)), L.call(Vector3(400.0, 2.0, 60.0))],
	]
