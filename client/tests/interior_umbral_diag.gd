extends SceneTree

# DIAGNOSTICO 9: cruzar CADA umbral (vestibulo-pasillo, pasillo-sala,
# sala-cabina, puerta del aseo) en diagonal, que es como se cruza de verdad
# un umbral -mirando ya hacia la sala nueva, no en linea recta-.
#
#     "E:/godot naves/Godot_v4.7.2-stable_win64.exe" --path "E:/naves mmo/client" \
#         --headless --script tests/interior_umbral_diag.gd
#
# El armario de la iteracion 4 (ya corregido) se colaba con la pared del
# embudo y disparaba la velocidad. El aviso sigue llegando, mas raro, al
# cambiar de zona en general -vestibulo, sala, cabina, aseo-. Cada umbral es
# un EMBUDO: el ancho de pared salta de golpe (de a_sala a ANCHO_PASILLO/2,
# por ejemplo) justo en el corte, dejando una esquina interior de 90 grados
# pegada al paso. Cruzarla en diagonal -mirando ya a la sala siguiente, que
# es lo normal al entrar a un sitio nuevo- es la forma mas facil de rozar esa
# esquina con el hombro de la capsula.
#
# Este banco camina en linea recta y, a 1.5 m de cada umbral conocido, mete
# una diagonal (adelante + de lado hacia la esquina) durante 60 fotogramas,
# y vigila saltos de posicion > 1 m o velocidades > 12 m/s.

const NaveInterior = preload("res://scripts/NaveInterior.gd")
const PilotFPS = preload("res://scripts/PilotFPSController.gd")

const POS_LEJOS := Vector3(-24404.9, -6789.72, -15253.54)
const ARRIBA_REAL := Vector3(0.762703, 0.001528, 0.646746)
const FOTOGRAMAS := 4000

# Umbrales conocidos (ver blender_nave_crucero_interior.py) y hacia que lado
# conviene diagonalizar (el lado donde el embudo tiene mas tela: la esquina
# del salto de ancho).
const UMBRALES := [
	{"x": 3.0,  "lado": 1.0},    # vestibulo -> pasillo
	{"x": 4.5,  "lado": 1.0},    # puerta del aseo (centro del vano)
	{"x": 10.0, "lado": 1.0},    # pasillo -> sala
	{"x": 16.0, "lado": -1.0},   # sala -> cabina
]
const RADIO_DIAGONAL := 1.5

var _casos := [
	{"nombre": "origen + vertical Y", "pos": Vector3.ZERO, "arriba": Vector3.UP},
	{"nombre": "lejos + vertical inclinada (el caso real)", "pos": POS_LEJOS, "arriba": ARRIBA_REAL},
]
var _caso := -1
var _resultados: Array = []
var _mundo: Node3D
var _interior: NaveInterior
var _pilot: CharacterBody3D
var _frames := 0
var _arrancado := false
var _prev_local := Vector3.ZERO
var _incidentes: Array = []


func _initialize() -> void:
	OS.set_environment("NAVES_SERVIDOR", "ws://127.0.0.1:1")
	_mundo = Node3D.new()
	get_root().add_child(_mundo)


func _base_interior(arriba: Vector3) -> Basis:
	var eje_y := arriba.normalized()
	var bruto := Vector3.RIGHT if absf(eje_y.dot(Vector3.RIGHT)) < 0.9 else Vector3.FORWARD
	var eje_x := (bruto - eje_y * bruto.dot(eje_y)).normalized()
	var eje_z := eje_x.cross(eje_y).normalized()
	return Basis(eje_x, eje_y, eje_z)


func _arranca() -> void:
	_caso += 1
	if _caso >= _casos.size():
		_informe()
		return
	var c: Dictionary = _casos[_caso]
	_frames = 0
	_incidentes = []
	if is_instance_valid(_interior):
		_interior.queue_free()
	if is_instance_valid(_pilot):
		_pilot.queue_free()

	_interior = NaveInterior.new()
	_mundo.add_child(_interior)
	_interior.global_transform = Transform3D(_base_interior(c.arriba), c.pos)

	_pilot = PilotFPS.new()
	_pilot.usar_mando = true
	_mundo.add_child(_pilot)
	_interior.carga("crucero", _pilot)

	_pilot.set_planet_context(null)
	_pilot.velocity = Vector3.ZERO
	_pilot.setup_orientation((c.arriba as Vector3).normalized(), _interior.punto_entrada(), _interior.mira_entrada())
	_pilot.mando = Vector2(0.0, -1.0)
	_prev_local = _interior.to_local(_pilot.global_position)
	print("")
	print("=== CASO %d: %s ===" % [_caso + 1, c.nombre])


func _process(_delta: float) -> bool:
	if not _arrancado:
		_arrancado = true
		_arranca()
		return false
	_frames += 1
	if _pilot == null or not is_instance_valid(_pilot):
		return true
	var local: Vector3 = _interior.to_local(_pilot.global_position)
	var salto := local.distance_to(_prev_local)
	var vel: float = _pilot.velocity.length()
	if salto > 1.0 or vel > 12.0:
		_incidentes.append({"frame": _frames, "desde": _prev_local, "hasta": local, "salto": salto, "vel": vel})
		print("  INCIDENTE en el fotograma %d: %s -> %s  (%.2f m, vel %.2f)" % [
			_frames, _prev_local, local, salto, vel])
	_prev_local = local

	var lado := 0.0
	for u in UMBRALES:
		if absf(local.x - u.x) < RADIO_DIAGONAL:
			lado = u.lado
			break
	_pilot.mando = Vector2(lado, -1.0)

	if local.x > 19.0:
		_pilot.mando = Vector2(0.0, 1.0)
	if local.x < 0.6 and _frames > 200:
		_pilot.mando = Vector2(0.0, -1.0)

	if _frames % 500 == 0:
		print("  f%04d  x=%7.2f  y=%7.3f  z=%7.3f  suelo=%s" % [
			_frames, local.x, local.y, local.z, _pilot.is_on_floor()])

	if _frames >= FOTOGRAMAS:
		_resultados.append({"nombre": _casos[_caso].nombre, "incidentes": _incidentes.duplicate()})
		_arranca()
	return false


func _informe() -> void:
	print("")
	print("=== VEREDICTO ===")
	for r in _resultados:
		var v := "OK, ningun salto ni velocidad anomala"
		if r.incidentes.size() > 0:
			v = "%d INCIDENTE(S)" % r.incidentes.size()
		print("  %-44s  -> %s" % [r.nombre, v])
	quit(0)
