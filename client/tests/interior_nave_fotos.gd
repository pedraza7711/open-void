extends SceneTree

# Fotos del interior del crucero (NECESITA VENTANA):
#
#     SALIDA=C:/tmp/crucero_interior "E:/godot naves/Godot_v4.7.2-stable_win64.exe" --path "E:/naves mmo/client" \
#         --script tests/interior_nave_fotos.gd
#
# Monta NaveInterior sola (sin hangar alrededor) y saca tomas en coordenadas LOCALES
# de la escena (origen en el umbral de la escotilla, igual que HangarInterior.gd la usa).

const NaveInterior = preload("res://scripts/NaveInterior.gd")

var _cam: Camera3D
var _interior: NaveInterior
var _tomas: Array = []
var _idx := 0
var _espera := 0
var _dir := ""


func _initialize() -> void:
	_dir = OS.get_environment("SALIDA")
	if _dir == "":
		_dir = ProjectSettings.globalize_path("user://crucero_interior")
	DirAccess.make_dir_recursive_absolute(_dir)
	var vp := get_root()
	vp.size = Vector2i(1280, 720)
	var mundo := Node3D.new()
	vp.add_child(mundo)
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color(0.02, 0.02, 0.03)
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.3, 0.3, 0.34)
	e.ambient_light_energy = 0.5
	e.tonemap_mode = Environment.TONE_MAPPER_ACES
	e.glow_enabled = true
	e.glow_intensity = 0.5
	var we := WorldEnvironment.new()
	we.environment = e
	mundo.add_child(we)
	_interior = NaveInterior.new()
	mundo.add_child(_interior)
	_interior.carga("crucero", null)
	_cam = Camera3D.new()
	_cam.fov = 75.0
	_cam.near = 0.05
	_cam.far = 500.0
	mundo.add_child(_cam)
	_cam.current = true
	_tomas = [
		["01_escotilla_desde_fuera", Vector3(-2.0, 1.6, 0.0), Vector3(2.0, 1.5, 0.0)],
		["02_vestibulo", Vector3(0.6, 1.6, 0.0), Vector3(3.0, 1.5, 0.0)],
		["03_pasillo", Vector3(5.0, 1.6, 0.0), Vector3(9.5, 1.5, 0.0)],
		["04_sala_comun", Vector3(10.8, 1.7, -2.2), Vector3(13.0, 1.3, 0.3)],
		["05_sala_comun_mesa", Vector3(11.5, 1.6, 0.0), Vector3(13.0, 1.0, 0.0)],
		["06_cabina", Vector3(16.6, 1.6, 0.0), Vector3(20.2, 1.3, 0.0)],
		["07_cabina_ventana", Vector3(18.5, 1.5, 0.0), Vector3(20.4, 1.6, 0.0)],
	]


func _process(_d: float) -> bool:
	_espera += 1
	if _espera < 4:
		return false
	if _idx >= _tomas.size():
		print("fotos en ", _dir)
		quit(0)
		return true
	var t: Array = _tomas[_idx]
	if _espera == 4:
		_cam.look_at_from_position(_interior.to_global(t[1]), _interior.to_global(t[2]), Vector3.UP)
		return false
	if _espera < 8:
		return false
	get_root().get_texture().get_image().save_png(_dir.path_join(str(t[0]) + ".png"))
	_idx += 1
	_espera = 3
	return false
