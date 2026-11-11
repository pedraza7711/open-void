extends SceneTree

# Fotos DURANTE EL VIAJE del subte (NECESITA VENTANA): el tren sale del Hangar hacia la zona comercial y
# se saca una toma cada vez que cruza una marca, desde una ventana del tren y desde fuera.
#
#     SALIDA=C:/tmp/viaje DESTINO=comercial "E:/godot naves/Godot_v4.7.2-stable_win64.exe" \
#         --path "E:/naves mmo/client" --script tests/metro_viaje_fotos.gd

const Hangar = preload("res://scripts/HangarCiudad.gd")
const Metro = preload("res://scripts/CiudadMetro.gd")

var _cam: Camera3D
var _hangar: Node3D
var _metro: Node3D
var _dir := ""
var _n := 0
var _marcas: Array = []
var _sig := 0
var _dest := "comercial"


func _initialize() -> void:
	_dir = OS.get_environment("SALIDA")
	if _dir == "":
		_dir = ProjectSettings.globalize_path("user://viaje")
	DirAccess.make_dir_recursive_absolute(_dir)
	if OS.get_environment("DESTINO") != "":
		_dest = OS.get_environment("DESTINO")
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
	_hangar = Hangar.new()
	mundo.add_child(_hangar)
	_cam = Camera3D.new()
	_cam.fov = 78.0
	_cam.near = 0.05
	_cam.far = 2000.0
	mundo.add_child(_cam)
	_cam.current = true
	if _dest == "comercial":
		_marcas = [-2.0, -12.0, -22.0, -30.0, -38.0, -46.0, -54.0]
	else:
		_marcas = [22.0, 30.0, 40.0, 48.0, 56.0, 66.0, 74.0]
	# MARCAS=68,150,156: otras x de la linea donde sacar fotos (en el sentido del viaje).
	if OS.get_environment("MARCAS") != "":
		_marcas = []
		for m in OS.get_environment("MARCAS").split(","):
			_marcas.append(float(m))


var _frame := 0
var _ext_pend := -1
var _ext_fase := 0


func _process(_d: float) -> bool:
	_frame += 1
	if _frame == 2:
		_hangar.monta()
		_metro = Metro.new()
		_hangar.add_child(_metro)
		_metro.monta()
		return false
	if _frame < 12:
		return false
	if _frame == 12:
		_metro._pon_tren(10.0)
		_metro._inicia_viaje({"de": "hangar", "a": _dest, "t0": _metro._ahora_ms(), "dur": 22.0})
		_metro._tren_puertas = 1.0
		_metro._tren_obj = 0.0
	if not _metro._viaje.is_empty() or _sig < _marcas.size():
		var x: float = _metro._tren.position.x
		var cruzada := false
		if _sig < _marcas.size():
			cruzada = (x <= float(_marcas[_sig])) if _dest == "comercial" else (x >= float(_marcas[_sig]))
		var Y := Metro.Y_ANDEN
		# Toma desde una ventana del tren, mirando al lado del que hay decorado.
		var lado := -1.0 if _dest == "comercial" else 1.0
		_cam.global_transform = Transform3D.IDENTITY
		_cam.look_at_from_position(_metro._tren.to_global(Vector3(2.0, 1.75, 0.4 * -lado)), _metro._tren.to_global(Vector3(0.0, 1.5, 6.0 * -lado)), Vector3.UP)
		if _ext_pend >= 0:
			# Vista desde fuera, viendo pasar el tren. La imagen del viewport va un fotograma por detras:
			# primero se coloca la camara y en el siguiente se guarda.
			if _ext_fase == 0:
				_cam.look_at_from_position(_hangar.to_global(Vector3(x + 20.0, Y + 6.0, 16.0)), _hangar.to_global(Vector3(x, Y + 1.5, 0.0)), Vector3.UP)
				_ext_fase = 1
			else:
				get_root().get_texture().get_image().save_png(_dir.path_join("%02d_fuera.png" % _ext_pend))
				_ext_pend = -1
				_ext_fase = 0
			return false
		if cruzada:
			get_root().get_texture().get_image().save_png(_dir.path_join("%02d_ventana_x%d.png" % [_sig, int(x)]))
			_ext_pend = _sig
			_sig += 1
		return false
	if _sig >= _marcas.size():
		print("fotos en ", _dir)
		quit(0)
		return true
	return false
