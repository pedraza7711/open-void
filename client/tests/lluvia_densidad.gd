extends SceneTree

# Cuanta lluvia se ve, capa por capa:
#
#     "E:/godot naves/Godot_v4.7.2-stable_win64.exe" \
#         --path "E:/naves mmo/client" --script tests/lluvia_densidad.gd
#
# Sin --headless: hace falta ventana para que el render devuelva pixeles.
#
# Mirar la lluvia dentro del banco del planeta cuesta minutos y ademas
# mezcla dos cosas: si se ven pocas gotas, no se sabe si es que hay
# pocas o es que la capa cercana no se esta dibujando. Aqui se aisla:
# fondo negro, una capa cada vez, y se cuentan pixeles.

const Lluvia = preload("res://scripts/LluviaCiudad.gd")

var _cam: Camera3D
var _lluvia: Node3D
var _paso := 0
var _resultados := {}
var _arriba_local := Vector3.UP


func _initialize() -> void:
	var vp := get_root()
	vp.size = Vector2i(960, 600)

	var mundo := Node3D.new()
	vp.add_child(mundo)

	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color(0, 0, 0)
	e.ambient_light_source = Environment.AMBIENT_SOURCE_DISABLED
	env.environment = e
	mundo.add_child(env)

	_cam = Camera3D.new()
	# Los MISMOS planos de recorte que el banco del planeta: un near y un
	# far muy separados son propios de una escena a escala planetaria y
	# podrian estar recortando las gotas de cerca.
	_cam.near = 0.5
	_cam.far = 150000.0
	_cam.fov = 70.0
	mundo.add_child(_cam)

	# LEJOS=1 repite la medida a 7100 del origen y con la vertical
	# inclinada, que es como esta la camara sobre un planeta. Si aqui se
	# ven menos gotas que en el origen, el problema es la escala.
	if OS.get_environment("LEJOS") == "1":
		_arriba_local = Vector3(0.93, 0.29, -0.22).normalized()
		var centro := _arriba_local * 7100.0
		_cam.look_at_from_position(centro,
			centro + _arriba_local.cross(Vector3.UP).normalized() * 30.0,
			_arriba_local)
	else:
		_cam.look_at_from_position(Vector3(0, 0, 0), Vector3(0, 0, -30), Vector3.UP)

	_lluvia = Lluvia.new()
	mundo.add_child(_lluvia)


func _process(_d: float) -> bool:
	_paso += 1
	# Fotogramas de sobra para que las dos capas llenen su volumen.
	if _paso < 90:
		_lluvia.set_lluvia(1.0, _arriba_local, true)
		return false

	if _paso == 90:
		_mide("las dos capas")
		_lluvia._lejos.visible = false
		return false
	if _paso == 130:
		_mide("solo la cercana")
		_lluvia._lejos.visible = true
		_lluvia._cerca.visible = false
		return false
	if _paso == 170:
		_mide("solo la lejana")
		_informe()
		quit(0)
	return false


# Pixeles que no son fondo. Con el fondo a negro puro, cualquier pixel
# con algo de luz es una gota.
func _mide(nombre: String) -> void:
	var img := get_root().get_texture().get_image()
	var n := 0
	for y in range(0, img.get_height(), 2):
		for x in range(0, img.get_width(), 2):
			if img.get_pixel(x, y).v > 0.02:
				n += 1
	_resultados[nombre] = n
	print("  %-18s %6d pixeles de gota" % [nombre, n])


func _informe() -> void:
	print("")
	var fallos := 0
	# Con la caja apretada alrededor de la camara, la capa cercana tiene
	# que aportar la mayor parte de lo que se ve. Si aporta casi nada, o
	# no se dibuja o esta emitiendo donde no se mira.
	var cerca: int = _resultados.get("solo la cercana", 0)
	var lejos: int = _resultados.get("solo la lejana", 0)
	if cerca < 400:
		print("  MAL  la capa cercana casi no se ve (", cerca, " pixeles)")
		fallos += 1
	else:
		print("  OK   la capa cercana se ve")
	if lejos < 150:
		print("  MAL  la capa lejana casi no se ve (", lejos, " pixeles)")
		fallos += 1
	else:
		print("  OK   la capa lejana se ve")

	print("")
	print("TODO CORRECTO" if fallos == 0 else str(fallos) + " COMPROBACIONES FALLIDAS")
