extends SceneTree

# Fotos del subte (NECESITA VENTANA):
#
#     SALIDA=C:/tmp/metro "E:/godot naves/Godot_v4.7.2-stable_win64.exe" --path "E:/naves mmo/client" \
#         --script tests/metro_fotos.gd
#
# Monta el hangar y su subte en un mundo de prueba y saca tomas en coordenadas del MODELO del hangar
# (el mismo espacio en el que se coloca el subte).

const Hangar = preload("res://scripts/HangarCiudad.gd")
const Metro = preload("res://scripts/CiudadMetro.gd")

var _cam: Camera3D
var _hangar: Node3D
var _metro: Node3D
var _tomas: Array = []
var _idx := 0
var _espera := 0
var _dir := ""


func _initialize() -> void:
	_dir = OS.get_environment("SALIDA")
	if _dir == "":
		_dir = ProjectSettings.globalize_path("user://metro")
	DirAccess.make_dir_recursive_absolute(_dir)
	var vp := get_root()
	vp.size = Vector2i(1280, 720)
	var mundo := Node3D.new()
	vp.add_child(mundo)
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color(0.02, 0.02, 0.03)
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.25, 0.27, 0.32)
	e.ambient_light_energy = 0.35
	e.tonemap_mode = Environment.TONE_MAPPER_ACES
	e.glow_enabled = true
	e.glow_intensity = 0.6
	var we := WorldEnvironment.new()
	we.environment = e
	mundo.add_child(we)
	# Bajo una base ZURDA como la de una ciudad (determinante -1): es donde un texto se lee al reves.
	var holder := Node3D.new()
	holder.transform = Transform3D(Basis(Vector3(1, 0, 0), Vector3(0, 1, 0), Vector3(0, 0, -1)), Vector3.ZERO)
	mundo.add_child(holder)
	_hangar = Hangar.new()
	holder.add_child(_hangar)
	_cam = Camera3D.new()
	_cam.fov = 75.0
	_cam.near = 0.05
	_cam.far = 2000.0
	mundo.add_child(_cam)
	_cam.current = true
	_tomas = []


func _tomas_dinamicas() -> void:
	var Y := Metro.Y_ANDEN
	var bx: float = Metro.ESTACIONES["comercial"]["x"]
	var cx: float = Metro.ESTACIONES["muelles"]["x"]
	var ac: float = _metro.get_node("Sala_acuifero_O").position.x
	var cr: float = _metro.get_node("Sala_cristales_O").position.x
	var ci: float = _metro.get_node("Sala_ciudad_O").position.x
	var re: float = _metro.get_node("Sala_reactor_E").position.x
	_tomas = [
		["01_puerta_cerrada", Vector3(10.5, 1.9, 1.5), Vector3(15.0, 2.0, 6.7), {}],
		["02_puerta_abierta", Vector3(10.5, 1.9, 3.0), Vector3(15.0, 2.0, 6.7), {"asc_alto": 1.0}],
		["03_dentro_cabina", Vector3(14.2, 2.0, 6.7), Vector3(13.0, 1.9, 6.7), {"asc_alto": 1.0}],
		["04_anden_alcoba", Vector3(14.0, Y + 1.6, 4.4), Vector3(14.0, Y + 1.7, 6.3), {"asc_bajo": 1.0}],
		["05_estacion_a", Vector3(-1.5, Y + 2.4, 6.0), Vector3(12.0, Y + 1.5, -1.0), {"asc_bajo": 1.0}],
		["06_rotulo_estacion", Vector3(10.0, Y + 1.7, 7.5), Vector3(10.0, Y + 5.5, -3.0), {"tren_x": -60.0}],
		["07_acuifero", Vector3(ac, Y + 1.7, 0.6), Vector3(ac, Y + 0.5, 8.0), {"tren_x": ac}],
		["08_cristales", Vector3(cr, Y + 1.7, 0.6), Vector3(cr, Y + 0.5, 8.0), {"tren_x": cr}],
		["09_ciudad", Vector3(ci, Y + 1.7, 0.6), Vector3(ci, Y + 3.0, 8.0), {"tren_x": ci}],
		["10_reactor", Vector3(re, Y + 1.7, 0.6), Vector3(re, Y + 0.0, -8.0), {"tren_x": re}],
		["11_comercial_anden", Vector3(bx + 8.0, Y + 1.7, 6.0), Vector3(bx - 3.0, Y + 3.0, 20.0), {"tren_en": "comercial", "tren_abierto": 1.0}],
		["12_galeria", Vector3(bx, Y + 1.8, 12.0), Vector3(bx, Y + 2.5, 33.0), {"tren_x": -60.0}],
		["13_puesto_vendedor", Vector3(bx + 8.0, Y + 1.7, 11.0), Vector3(bx + 12.0, Y + 1.3, 14.5), {"tren_x": -60.0}],
		["14_estacion_muelles", Vector3(cx - 11.0, Y + 2.4, 6.0), Vector3(cx + 3.0, Y + 3.5, -1.0), {"tren_x": -60.0}],
	]


func _process(_d: float) -> bool:
	_espera += 1
	if _espera == 2:
		# Se monta aqui y no en _initialize: el arbol todavia no esta vivo alli.
		_hangar.monta()
		_metro = Metro.new()
		_hangar.add_child(_metro)
		_metro.monta()
		_tomas_dinamicas()
	if _espera < 8:
		return false
	if _idx >= _tomas.size():
		print("fotos en ", _dir)
		quit(0)
		return true
	var t: Array = _tomas[_idx]
	var o: Dictionary = t[3]
	if _espera == 8:
		_metro._asc["alto"]["n"] = float(o.get("asc_alto", 0.0))
		_metro._asc["alto"]["obj"] = float(o.get("asc_alto", 0.0))
		_metro._asc["bajo"]["n"] = float(o.get("asc_bajo", 0.0))
		_metro._asc["bajo"]["obj"] = float(o.get("asc_bajo", 0.0))
		var ab := float(o.get("tren_abierto", 0.0))
		_metro._tren_puertas = ab
		_metro._tren_obj = ab
		var est := str(o.get("tren_en", "hangar"))
		if o.has("tren_x"):
			_metro._pon_tren(float(o["tren_x"]))
		elif o.has("tren"):
			_metro._pon_tren(float(o["tren"]) if float(o["tren"]) < 500.0 else 10.0)
		else:
			_metro._pon_tren(float(Metro.ESTACIONES[est]["x"]))
		_metro._puertas(0.0)
		_cam.look_at_from_position(_hangar.to_global(t[1]), _hangar.to_global(t[2]), Vector3.UP)
		return false
	if _espera < 16:
		return false
	get_root().get_texture().get_image().save_png(_dir.path_join(str(t[0]) + ".png"))
	_idx += 1
	_espera = 7
	return false
