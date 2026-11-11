extends SceneTree

# DIAGNOSTICO: por que no se puede caminar dentro del interior de una nave.
#
#     "E:/godot naves/Godot_v4.7.2-stable_win64.exe" --path "E:/naves mmo/client" \
#         --headless --script tests/interior_camina_diag.gd
#
# Monta NaveInterior SOLA -sin hangar, sin planeta, sin terreno- y mete dentro
# un PilotFPSController real con el mando de pruebas pisando "adelante".
#
# Se prueba la MISMA nave y el MISMO controlador en cuatro sitios distintos,
# porque en el juego el interior no se planta en el origen: se planta en la
# posicion y orientacion REALES de la nave aterrizada, que en la partida donde
# aparecio el fallo estaban a ~29.500 unidades del origen del mundo y con el
# piso inclinado respecto al eje Y (la vertical de un planeta esferico).
#
# Separar distancia de inclinacion es lo que convierte "no se puede caminar" en
# una causa concreta: si solo falla el caso lejano, es precision de coma
# flotante; si falla el inclinado, es la base horneada; si fallan los dos, son
# las dos cosas.

const NaveInterior = preload("res://scripts/NaveInterior.gd")
const PilotFPS = preload("res://scripts/PilotFPSController.gd")

# Tomados del DEBUG en pantalla de la partida real.
const POS_LEJOS := Vector3(-24404.9, -6789.72, -15253.54)
const ARRIBA_REAL := Vector3(0.762703, 0.001528, 0.646746)

const FOTOGRAMAS := 150

var _casos: Array = []
var _caso := -1
var _mundo: Node3D
var _interior: NaveInterior
var _pilot: CharacterBody3D
var _frames := 0
var _pos0 := Vector3.ZERO
var _fase := "arranque"
var _resultados: Array = []


func _initialize() -> void:
	# Sin servidor: este banco no necesita red, y conectarse al del juego
	# crearia un jugador de verdad en la partida en cada ejecucion. Mismo
	# enganche que usa vivienda_pie.gd -ver el comentario largo de alli-, y
	# tiene que ser aqui porque `_ready()` de NetworkManager corre despues.
	OS.set_environment("NAVES_SERVIDOR", "ws://127.0.0.1:1")

	_mundo = Node3D.new()
	get_root().add_child(_mundo)
	_casos = [
		{"nombre": "origen + vertical Y", "pos": Vector3.ZERO, "arriba": Vector3.UP},
		{"nombre": "origen + vertical inclinada", "pos": Vector3.ZERO, "arriba": ARRIBA_REAL},
		{"nombre": "lejos + vertical Y", "pos": POS_LEJOS, "arriba": Vector3.UP},
		{"nombre": "lejos + vertical inclinada (el caso real)", "pos": POS_LEJOS, "arriba": ARRIBA_REAL},
	]


# La base del interior se construye igual que en HangarInterior._monta_interior():
# vertical del sitio, y el eje X ortogonalizado contra ella.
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
	_interior.global_transform = Transform3D(_base_interior(c.arriba), c.pos)

	_pilot = PilotFPS.new()
	_pilot.usar_mando = true
	_mundo.add_child(_pilot)

	if not _interior.carga("crucero", _pilot):
		print("ERROR: no se pudo cargar el interior del crucero")
		quit(1)
		return

	_pilot.set_planet_context(null)
	_pilot.velocity = Vector3.ZERO
	_pilot.setup_orientation(c.arriba.normalized(), _interior.punto_entrada(), _interior.mira_entrada())
	_pos0 = _pilot.global_position
	_pilot.mando = Vector2(0.0, -1.0)
	_frames = 0
	print("\n=== CASO %d: %s ===" % [_caso + 1, c.nombre])
	print("  interior en %s   piloto en %s   up=%s" % [c.pos, _pos0, _pilot.up_direction])


func _process(_delta: float) -> bool:
	if _fase == "arranque":
		# Un fotograma de margen: dentro de _initialize() el arbol todavia no
		# esta montado y global_transform devuelve la identidad con un error.
		_fase = "corriendo"
		_arranca_caso()
		return false
	if _caso >= _casos.size():
		return true

	_frames += 1
	if _frames % 50 == 0 or _frames == FOTOGRAMAS:
		var n := _pilot.get_slide_collision_count()
		var normales := ""
		for i in range(mini(n, 3)):
			normales += " %s" % _pilot.get_slide_collision(i).get_normal()
		print("  f%03d avance=%.3f m  vel=%.2f  suelo=%s  colisiones=%d%s" % [
			_frames, (_pilot.global_position - _pos0).length(), _pilot.velocity.length(),
			_pilot.is_on_floor(), n, normales])

	if _frames >= FOTOGRAMAS:
		var avance := (_pilot.global_position - _pos0).length()
		_resultados.append({"nombre": _casos[_caso].nombre, "avance": avance,
			"colisiones": _pilot.get_slide_collision_count()})
		_arranca_caso()
	return false


func _informe() -> void:
	print("\n=== VEREDICTO ===")
	# Caminando a WALK_SPEED (3,9 m/s desde el recorte del 40%, ver
	# PilotFPSController.gd) durante 150 fotogramas (2,5 s) tendria que
	# recorrer unos 9,75 m; el pasillo del crucero mide ~20, asi que
	# cualquier cosa por encima de 3 m es "camina" y por debajo de 0,6 m es
	# "atascado" -mismas proporciones que antes del recorte de velocidad,
	# no un umbral nuevo.
	for r in _resultados:
		var veredicto := "CAMINA"
		if r.avance < 0.6:
			veredicto = "ATASCADO"
		elif r.avance < 3.0:
			veredicto = "SE ARRASTRA"
		print("  %-46s %7.3f m  colisiones=%d  -> %s" % [r.nombre, r.avance, r.colisiones, veredicto])
	quit(0)
