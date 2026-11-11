extends SceneTree

# DIAGNOSTICO 7: buscar un "salto" de posicion de un fotograma a otro.
#
#     "E:/godot naves/Godot_v4.7.2-stable_win64.exe" --path "E:/naves mmo/client" \
#         --headless --script tests/interior_salto_diag.gd
#
# interior_pared_diag.gd empujando contra la pared no encontro ningun colado
# gradual, pero el aviso real fue local z=4.59 -mas alla de CUALQUIER sala
# (la mas ancha llega a z=+-3.0)-. Eso no es "se fue colando poco a poco":
# es que en UN fotograma la posicion salto varios metros de golpe. Suele
# pasar cuando move_and_slide() resuelve mal dos colisiones que se tocan en
# una esquina (un mueble pegado a la pared, un marco de ventana) y el vector
# de deslizamiento sale disparado en vez de frenar.
#
# Este banco camina en linea recta por el centro y, al entrar en cada sala,
# gira hacia la pared mas decorada (las esquinas con muebles: literas,
# aseo, sala con sofa/ventana, cabina) en vez de solo rozarla de lado. Mide
# el desplazamiento de CADA fotograma y avisa si alguno supera 1 metro -
# imposible caminando a pie a velocidad normal (max ~0.12 m/fotograma).

const NaveInterior = preload("res://scripts/NaveInterior.gd")
const PilotFPS = preload("res://scripts/PilotFPSController.gd")

const POS_LEJOS := Vector3(-24404.9, -6789.72, -15253.54)
const ARRIBA_REAL := Vector3(0.762703, 0.001528, 0.646746)
const FOTOGRAMAS := 4200

# Tramos: a que x cambiar de objetivo lateral (mando.x), simulando a alguien
# que va mirando/rozando cada rincon amueblado del interior.
const TRAMOS := [
	{"x": 3.0,  "lado": -1.0},   # hacia las literas
	{"x": 6.5,  "lado": 1.0},    # hacia el aseo
	{"x": 10.0, "lado": 0.0},
	{"x": 12.5, "lado": 1.0},    # hacia el sofa/ventana de la sala
	{"x": 14.0, "lado": -1.0},   # hacia la cocina/barra
	{"x": 16.5, "lado": 1.0},    # paso a cabina
	{"x": 18.5, "lado": 1.0},    # rincon de cabina
]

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
var _salto_max := 0.0
var _salto_frame := -1
var _salto_desde := Vector3.ZERO
var _salto_hasta := Vector3.ZERO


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
	_salto_max = 0.0
	_salto_frame = -1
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
	if salto > _salto_max:
		_salto_max = salto
		if salto > 1.0 and _salto_frame < 0:
			_salto_frame = _frames
			_salto_desde = _prev_local
			_salto_hasta = local
			print("  SALTO en el fotograma %d: %s -> %s  (%.2f m de golpe)" % [
				_frames, _prev_local, local, salto])
	_prev_local = local

	var lado := 0.0
	for t in TRAMOS:
		if local.x < t.x:
			lado = t.lado
			break
	_pilot.mando = Vector2(lado, -1.0)

	if _frames % 600 == 0:
		print("  f%04d  x=%7.2f  y=%7.3f  z=%7.3f  suelo=%s" % [
			_frames, local.x, local.y, local.z, _pilot.is_on_floor()])

	if _frames >= FOTOGRAMAS:
		_resultados.append({"nombre": _casos[_caso].nombre, "salto_max": _salto_max, "salto_frame": _salto_frame,
			"desde": _salto_desde, "hasta": _salto_hasta})
		_arranca()
	return false


func _informe() -> void:
	print("")
	print("=== VEREDICTO ===")
	for r in _resultados:
		var v := "OK, nunca salta mas de 1 m de golpe"
		if r.salto_frame > 0:
			v = "SALTA %.2f m en el fotograma %d: %s -> %s" % [r.salto_max, r.salto_frame, r.desde, r.hasta]
		print("  %-44s  -> %s" % [r.nombre, v])
	quit(0)
