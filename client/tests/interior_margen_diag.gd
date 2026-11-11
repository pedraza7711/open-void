extends SceneTree

# DIAGNOSTICO 2: si el atasco del interior lejano se arregla con el margen.
#
#     "E:/godot naves/Godot_v4.7.2-stable_win64.exe" --path "E:/naves mmo/client" \
#         --headless --script tests/interior_margen_diag.gd
#
# `interior_camina_diag.gd` demostro que el piloto solo se atasca cuando el
# interior esta LEJOS del origen Y con el piso inclinado; con cualquiera de las
# dos cosas sola camina bien. La sospecha es aritmetica, no geometrica:
#
#   `safe_margin` de CharacterBody3D vale 0.001 de fabrica. A 29.500 unidades
#   del origen, el salto minimo entre dos floats de 32 bits es ~0.002 -el DOBLE
#   del margen-. El solver no puede colocar el cuerpo dentro de una tolerancia
#   mas fina que la resolucion de sus propios numeros, asi que cada pasada de
#   move_and_slide() vuelve a encontrar penetracion, agota las seis y descarta
#   el movimiento. Con el piso alineado al eje Y no pasa porque las coordenadas
#   locales se suman al origen sin mezclarse; al rotarlas, cada vertice sale de
#   sumar productos de numeros grandes y pierde los bits de abajo.
#
# Esto prueba varios margenes sobre EL MISMO caso que falla, y de paso a que
# distancia empieza a romperse con el margen de fabrica.

const NaveInterior = preload("res://scripts/NaveInterior.gd")
const PilotFPS = preload("res://scripts/PilotFPSController.gd")

const POS_LEJOS := Vector3(-24404.9, -6789.72, -15253.54)
const ARRIBA_REAL := Vector3(0.762703, 0.001528, 0.646746)
const FOTOGRAMAS := 120

var _casos: Array = []
var _caso := -1
var _mundo: Node3D
var _interior: NaveInterior
var _pilot: CharacterBody3D
var _frames := 0
var _pos0 := Vector3.ZERO
var _arrancado := false
var _resultados: Array = []


func _initialize() -> void:
	# Sin servidor: este banco no necesita red, y conectarse al del juego
	# crearia un jugador de verdad en la partida en cada ejecucion. Mismo
	# enganche que usa vivienda_pie.gd -ver el comentario largo de alli-, y
	# tiene que ser aqui porque `_ready()` de NetworkManager corre despues.
	OS.set_environment("NAVES_SERVIDOR", "ws://127.0.0.1:1")

	_mundo = Node3D.new()
	get_root().add_child(_mundo)

	# A) El caso que falla, con distintos margenes de seguridad.
	for m in [0.001, 0.004, 0.01, 0.05]:
		_casos.append({"nombre": "lejos+inclinado  margen=%.3f" % m, "pos": POS_LEJOS, "margen": m})
	# B) Con el margen de fabrica, a que distancia empieza a romperse.
	var dir := POS_LEJOS.normalized()
	for d in [1000.0, 4000.0, 8000.0, 16000.0]:
		_casos.append({"nombre": "inclinado a %6.0f u  margen=0.001" % d, "pos": dir * d, "margen": 0.001})


func _base_interior(arriba: Vector3) -> Basis:
	var eje_y := arriba.normalized()
	var bruto := Vector3.RIGHT if absf(eje_y.dot(Vector3.RIGHT)) < 0.9 else Vector3.FORWARD
	var eje_x := (bruto - eje_y * bruto.dot(eje_y)).normalized()
	var eje_z := eje_x.cross(eje_y).normalized()
	return Basis(eje_x, eje_y, eje_z)


func _arranca_caso() -> void:
	_caso += 1
	if _caso >= _casos.size():
		_informe()
		return
	var c: Dictionary = _casos[_caso]

	if is_instance_valid(_interior):
		_interior.queue_free()
	if is_instance_valid(_pilot):
		_pilot.queue_free()

	_interior = NaveInterior.new()
	_mundo.add_child(_interior)
	_interior.global_transform = Transform3D(_base_interior(ARRIBA_REAL), c.pos)

	_pilot = PilotFPS.new()
	_pilot.usar_mando = true
	_mundo.add_child(_pilot)
	_pilot.safe_margin = c.margen

	if not _interior.carga("crucero", _pilot):
		print("ERROR: no se pudo cargar el interior")
		quit(1)
		return

	_pilot.set_planet_context(null)
	_pilot.velocity = Vector3.ZERO
	_pilot.setup_orientation(ARRIBA_REAL.normalized(), _interior.punto_entrada(), _interior.mira_entrada())
	_pos0 = _pilot.global_position
	_pilot.mando = Vector2(0.0, -1.0)
	_frames = 0


func _process(_delta: float) -> bool:
	if not _arrancado:
		_arrancado = true
		_arranca_caso()
		return false
	if _caso >= _casos.size():
		return true
	_frames += 1
	if _frames >= FOTOGRAMAS:
		_resultados.append({
			"nombre": _casos[_caso].nombre,
			"avance": (_pilot.global_position - _pos0).length(),
			"colisiones": _pilot.get_slide_collision_count(),
		})
		_arranca_caso()
	return false


func _informe() -> void:
	print("\n=== MARGEN DE SEGURIDAD Y DISTANCIA (2 s caminando) ===")
	for r in _resultados:
		var v := "CAMINA"
		if r.avance < 1.0:
			v = "ATASCADO"
		elif r.avance < 4.0:
			v = "SE ARRASTRA"
		print("  %-38s %7.3f m  colisiones=%d  -> %s" % [r.nombre, r.avance, r.colisiones, v])
	quit(0)
