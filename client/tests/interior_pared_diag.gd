extends SceneTree

# DIAGNOSTICO 6: empujar contra las paredes del interior a ver si se cuela.
#
#     "E:/godot naves/Godot_v4.7.2-stable_win64.exe" --path "E:/naves mmo/client" \
#         --headless --script tests/interior_pared_diag.gd
#
# Se reporta "caminando por el interior me saca de la nave", con la red de
# seguridad devolviendolo desde local z=4.59 -mas alla del ancho de CUALQUIER
# sala del modelo (la mas ancha, la sala comun, llega a z=+-3.0)-. Si el
# piloto did llegar hasta ahi caminando, no fue sobre suelo: se coló por una
# pared.
#
# Las paredes son la misma ConcavePolygonShape3D fina y sensible a la
# precision que ya rompio el piso (ver interior_caida_diag.gd) a 29.500
# unidades del origen e inclinado. Este banco camina hacia adelante
# EMPUJANDO de lado contra la pared todo el trayecto -exactamente lo que
# hace un jugador pegado a la pared-, y mide el maximo |z| alcanzado tramo a
# tramo: si se estanca en el ancho real de cada sala, la pared aguanta: si
# sigue creciendo sin tope, se esta colando.

const NaveInterior = preload("res://scripts/NaveInterior.gd")
const PilotFPS = preload("res://scripts/PilotFPSController.gd")

const POS_LEJOS := Vector3(-24404.9, -6789.72, -15253.54)
const ARRIBA_REAL := Vector3(0.762703, 0.001528, 0.646746)
const FOTOGRAMAS := 3600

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
var _z_abs_max := 0.0
var _z_fuera_frame := -1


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
	_z_abs_max = 0.0
	_z_fuera_frame = -1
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
	# Adelante y pegado a la derecha (+x local del mando = D), todo el
	# trayecto: es la forma mas dura de rozar una pared, no un golpe puntual.
	_pilot.mando = Vector2(1.0, -1.0)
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
	_z_abs_max = maxf(_z_abs_max, absf(local.z))
	if _z_fuera_frame < 0 and absf(local.z) > 3.2:
		_z_fuera_frame = _frames
		print("  |z| supera 3.2 (fuera de CUALQUIER sala) en el fotograma %d: local=%s" % [_frames, local])
	if _frames % 300 == 0:
		print("  f%04d  x=%7.2f  y=%7.3f  z=%7.3f  suelo=%s" % [
			_frames, local.x, local.y, local.z, _pilot.is_on_floor()])
	# Al llegar cerca de la proa, dar la vuelta y volver pegado al otro lado.
	if local.x > 19.0 and _pilot.mando.y < 0.0:
		_pilot.mando = Vector2(-1.0, 1.0)
	elif local.x < 1.0 and _pilot.mando.y > 0.0:
		_pilot.mando = Vector2(1.0, -1.0)

	if _frames >= FOTOGRAMAS:
		_resultados.append({"nombre": _casos[_caso].nombre, "z_abs_max": _z_abs_max, "z_fuera": _z_fuera_frame})
		_arranca()
	return false


func _informe() -> void:
	print("")
	print("=== VEREDICTO ===")
	for r in _resultados:
		var v := "OK, se queda dentro de las paredes"
		if r.z_fuera > 0:
			v = "SE CUELA POR LA PARED (fotograma %d)" % r.z_fuera
		print("  %-44s  |z| maximo %.2f  -> %s" % [r.nombre, r.z_abs_max, v])
	quit(0)
