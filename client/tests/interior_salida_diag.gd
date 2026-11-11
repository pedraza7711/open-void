extends SceneTree

# DIAGNOSTICO 5: caminar HACIA ATRAS dentro de la nave y caerse por la escotilla.
#
#     "E:/godot naves/Godot_v4.7.2-stable_win64.exe" --path "E:/naves mmo/client" \
#         --headless --script tests/interior_salida_diag.gd
#
# Se reporta que hacia adelante se camina bien y que al ir hacia atras el
# piloto "se cae del planeta atravesando todo". Hacia atras es -x, y por el
# convenio de estas mallas (ver NaveInterior.gd) -x es LA ESCOTILLA: un hueco
# abierto, sin puerta ni pared.
#
# Y salir por ahi andando no es asomarse: dentro del interior el piloto esta
# aislado en CAPA_INTERIOR y el suelo analitico del planeta esta apagado
# (planet_node = null), asi que en cuanto pasa el umbral no hay absolutamente
# nada debajo. La salida de verdad es el aviso "cerca de la salida" y su tecla,
# no cruzar el vano.
#
# Este banco camina hacia atras desde el punto de aparicion y mira si el piloto
# cruza x=0 y a que profundidad acaba. Se prueba en el origen Y en el sitio
# real: si se cae en los dos, es el agujero de la escotilla y no tiene nada que
# ver con la precision.

const NaveInterior = preload("res://scripts/NaveInterior.gd")
const PilotFPS = preload("res://scripts/PilotFPSController.gd")

const POS_LEJOS := Vector3(-24404.9, -6789.72, -15253.54)
const ARRIBA_REAL := Vector3(0.762703, 0.001528, 0.646746)
const FOTOGRAMAS := 360

var _casos := [
	{"nombre": "origen + vertical Y", "pos": Vector3.ZERO, "arriba": Vector3.UP},
	{"nombre": "lejos + vertical inclinada (el caso real)", "pos": POS_LEJOS, "arriba": ARRIBA_REAL},
	# La red de seguridad: se saca al piloto a la fuerza por debajo del casco
	# -como lo dejaria un contacto desafortunado a 30 km del origen- y se
	# comprueba que vuelve solo, en vez de caer para siempre.
	{"nombre": "red de seguridad (empujado fuera a la fuerza)", "pos": POS_LEJOS, "arriba": ARRIBA_REAL, "expulsa": true},
]
var _caso := -1
var _resultados: Array = []
var _mundo: Node3D
var _interior: NaveInterior
var _pilot: CharacterBody3D
var _frames := 0
var _arrancado := false
var _x_min := 1e9
var _y_min := 1e9
var _cruzo := -1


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
	_x_min = 1e9
	_y_min = 1e9
	_cruzo = -1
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
	# Marcha atras: mirando al interior pero andando hacia la escotilla, que es
	# justo lo que hace el jugador cuando se quiere volver.
	_pilot.mando = Vector2(0.0, 1.0)
	print("")
	print("=== CASO %d: %s ===" % [_caso + 1, c.nombre])


func _process(_delta: float) -> bool:
	if not _arrancado:
		_arrancado = true
		_arranca()
		return false
	_frames += 1
	var local: Vector3 = _interior.to_local(_pilot.global_position)
	_x_min = minf(_x_min, local.x)
	_y_min = minf(_y_min, local.y)
	if _cruzo < 0 and local.x < -0.2:
		_cruzo = _frames
		print("  cruza el umbral (x<-0.2) en el fotograma %d, y=%.3f" % [_frames, local.y])
	# En el caso de la red de seguridad, al fotograma 30 se le tira fuera.
	if _frames == 30 and _casos[_caso].get("expulsa", false):
		_pilot.global_position = _interior.to_global(Vector3(6.0, -6.0, 0.0))
		_pilot.velocity = Vector3.ZERO
		print("  expulsado a la fuerza a y local = -6.0")

	if _frames % 90 == 0:
		print("  f%03d  x=%7.2f  y=%9.2f  suelo=%s" % [_frames, local.x, local.y, _pilot.is_on_floor()])
	if _frames >= FOTOGRAMAS:
		_resultados.append({"nombre": _casos[_caso].nombre, "x_min": _x_min, "y_min": _y_min,
			"cruzo": _cruzo, "expulsa": _casos[_caso].get("expulsa", false), "y_fin": local.y})
		_arranca()
	return false


func _informe() -> void:
	print("")
	print("=== VEREDICTO ===")
	for r in _resultados:
		var v := "se queda dentro"
		if r.get("expulsa", false):
			v = "la red lo devuelve" if r.y_fin > -0.5 else "NO VUELVE (y=%.2f)" % r.y_fin
		elif r.y_min < -1.0:
			v = "SE CAE AL VACIO (y llega a %.1f)" % r.y_min
		elif r.cruzo > 0:
			v = "SALE POR LA ESCOTILLA pero no cae"
		print("  %-44s  x min %7.2f   y min %10.2f  -> %s" % [r.nombre, r.x_min, r.y_min, v])
	quit(0)
