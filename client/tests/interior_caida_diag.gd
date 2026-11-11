extends SceneTree

# DIAGNOSTICO 3: el piloto camina un rato dentro de la nave y se cae por el piso.
#
#     "E:/godot naves/Godot_v4.7.2-stable_win64.exe" --path "E:/naves mmo/client" \
#         --headless --script tests/interior_caida_diag.gd
#
# El arreglo del margen (PilotFPSController._ajusta_margen) desatasco la
# caminata, pero ahora se reporta que tras andar un poco se atraviesa el suelo
# y se cae "a traves del planeta". Tiene sentido que las dos cosas vayan
# juntas: dentro del interior el piloto esta AISLADO en la capa 8, asi que
# debajo del piso de la nave no hay absolutamente nada que lo detenga -ni el
# terreno, que ademas es analitico y esta desactivado (planet_node = null)-.
# Caer un centimetro por debajo de la malla es caer para siempre.
#
# Ademas la colision horneada es una ConcavePolygonShape3D: una superficie
# infinitamente fina y, de fabrica, de UNA sola cara. Por encima frena; por
# debajo no existe.
#
# Este banco camina de verdad, ida y vuelta por el pasillo, y mide en cada
# fotograma la altura del piloto SOBRE EL PISO en coordenadas locales de la
# nave. Si alguna vez baja de cero, dice en que fotograma y con que velocidad.

const NaveInterior = preload("res://scripts/NaveInterior.gd")
const PilotFPS = preload("res://scripts/PilotFPSController.gd")

const POS_LEJOS := Vector3(-24404.9, -6789.72, -15253.54)
const ARRIBA_REAL := Vector3(0.762703, 0.001528, 0.646746)

# Un recorrido largo de verdad: el pasillo del crucero mide ~20 m y a 6,5 m/s
# se cruza en 3 s. Con 40 s hay tiempo de ir y volver varias veces, que es lo
# que hace el jugador antes de caerse.
const FOTOGRAMAS := 2400

var _casos := [
	{"nombre": "origen + vertical Y", "pos": Vector3.ZERO, "arriba": Vector3.UP},
	{"nombre": "origen + vertical inclinada", "pos": Vector3.ZERO, "arriba": ARRIBA_REAL},
	{"nombre": "lejos + vertical Y", "pos": POS_LEJOS, "arriba": Vector3.UP},
	{"nombre": "lejos + vertical inclinada (el caso real)", "pos": POS_LEJOS, "arriba": ARRIBA_REAL},
]
var _caso := -1
var _resultados: Array = []
var _mundo: Node3D
var _interior: NaveInterior
var _pilot: CharacterBody3D
var _frames := 0
var _arrancado := false

var _y_min := 1e9
var _y_min_frame := -1
var _cayo_frame := -1
var _cayo_y := 0.0
var _sin_suelo := 0
var _sin_suelo_max := 0
var _x_min := 1e9
var _x_max := -1e9
var _x_tope := -1e9
var _z_min := 1e9
var _rumbo0 := Vector3.ZERO
var _rumbo_desvio := 0.0
var _hitos := {}
var _z_max := -1e9
var _quieto := 0


func _initialize() -> void:
	# Sin servidor: ver el comentario de vivienda_pie.gd.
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
	_y_min = 1e9
	_y_min_frame = -1
	_cayo_frame = -1
	_sin_suelo = 0
	_sin_suelo_max = 0
	_x_min = 1e9
	_x_max = -1e9
	_x_tope = -1e9
	_z_min = 1e9
	_rumbo0 = Vector3.ZERO
	_rumbo_desvio = 0.0
	_hitos = {}
	_z_max = -1e9
	_quieto = 0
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
		print("ERROR: no se pudo cargar el interior")
		quit(1)
		return

	_pilot.set_planet_context(null)
	_pilot.velocity = Vector3.ZERO
	_pilot.setup_orientation((c.arriba as Vector3).normalized(), _interior.punto_entrada(), _interior.mira_entrada())
	_pilot.mando = Vector2(0.0, -1.0)
	print("")
	print("=== CASO %d: %s ===" % [_caso + 1, c.nombre])


func _process(_delta: float) -> bool:
	if not _arrancado:
		_arrancado = true
		_arranca()
		return false
	if _pilot == null or not is_instance_valid(_pilot):
		return true

	_frames += 1
	# Altura sobre el piso, en coordenadas de la nave: 0 es el piso, negativo
	# es estar POR DEBAJO de la malla, o sea haberse caido.
	var local: Vector3 = _interior.to_local(_pilot.global_position)
	if local.y < _y_min:
		_y_min = local.y
		_y_min_frame = _frames
	_x_min = minf(_x_min, local.x)
	_x_max = maxf(_x_max, local.x)
	_z_min = minf(_z_min, local.z)
	_z_max = maxf(_z_max, local.z)
	# Rumbo del cuerpo en coordenadas de la nave. Si se tuerce, el fallo esta
	# en la base del controlador; si se mantiene y la trayectoria igual se
	# curva, el fallo esta en como se integra la posicion.
	var rumbo: Vector3 = _interior.global_transform.basis.inverse() * (-_pilot.global_transform.basis.z)
	if _rumbo0 == Vector3.ZERO:
		_rumbo0 = rumbo
	_rumbo_desvio = maxf(_rumbo_desvio, rad_to_deg(rumbo.angle_to(_rumbo0)))
	# Deriva lateral AL RECORRER cada tramo, tomada la primera vez que se
	# cruza. Medirla al final la inflaria: al atascarse el piloto sigue
	# resbalando de lado contra el obstaculo durante miles de fotogramas.
	for hito in [3.0, 5.0, 8.0, 9.0]:
		if not _hitos.has(hito) and local.x >= hito:
			_hitos[hito] = absf(local.z)

	if _pilot.is_on_floor():
		_sin_suelo = 0
	else:
		_sin_suelo += 1
		_sin_suelo_max = maxi(_sin_suelo_max, _sin_suelo)

	if _cayo_frame < 0 and local.y < -0.5:
		_cayo_frame = _frames
		_cayo_y = local.y
		print("  CAIDA en el fotograma %d: y local = %.3f, velocidad = %.2f, x local = %.2f" % [
			_frames, local.y, _pilot.velocity.length(), local.x])

	# Ida y vuelta: al llegar cerca de la proa o de la escotilla, se da la
	# vuelta. Es lo que hace el jugador, y es cuando aparecio el fallo.
	if local.x > 18.0 and _pilot.mando.y < 0.0:
		_pilot.mando = Vector2(0.0, 1.0)     # atras
	elif local.x < 1.0 and _pilot.mando.y > 0.0:
		_pilot.mando = Vector2(0.0, -1.0)    # adelante

	# Si deja de avanzar, decir CONTRA QUE. Un atasco silencioso en mitad del
	# pasillo es tan malo como caerse, y sin las normales no se sabe si es un
	# mueble, una pared o una costura de la malla.
	if local.x > _x_tope + 0.02:
		_x_tope = local.x
		_quieto = 0
	else:
		_quieto += 1
		if _quieto == 120:
			var n := _pilot.get_slide_collision_count()
			var det := ""
			for i in range(n):
				var col := _pilot.get_slide_collision(i)
				var nl: Vector3 = _interior.global_transform.basis.inverse() * col.get_normal()
				det += "
      normal local=%s  angulo con el suelo=%.1f" % [nl, rad_to_deg(nl.angle_to(Vector3.UP))]
			print("    ATASCADO en x=%.2f y=%.3f tras 120 fotogramas: %d colisiones%s" % [local.x, local.y, n, det])

	if _frames % 600 == 0:
		print("  f%04d  x=%6.2f  y=%7.3f  suelo=%s  margen=%.4f" % [
			_frames, local.x, local.y, _pilot.is_on_floor(), _pilot.safe_margin])

	if _frames >= FOTOGRAMAS or (_cayo_frame > 0 and _frames > _cayo_frame + 180):
		_resultados.append({"nombre": _casos[_caso].nombre, "x_min": _x_min, "x_max": _x_max,
			"y_min": _y_min, "cayo": _cayo_frame, "sin_suelo": _sin_suelo_max,
			"z_min": _z_min, "z_max": _z_max, "rumbo": _rumbo_desvio, "hitos": _hitos.duplicate()})
		_arranca()
	return false


func _informe() -> void:
	print("")
	print("=== VEREDICTO ===")
	for r in _resultados:
		# "Se hunde" es y por debajo de -0.05: el piso esta en 0 y el piloto
		# camina con los pies en 0.08, asi que cualquier cosa negativa de
		# verdad significa estar DENTRO de la malla, no sobre ella.
		var v := "OK, siempre sobre el piso"
		if r.y_min < -0.05:
			v = "SE HUNDE (y min %.3f)" % r.y_min
		var h: Dictionary = r.hitos
		var txt := ""
		for k in [3.0, 5.0, 8.0, 9.0]:
			txt += "  %sm:%s" % [int(k), ("%.3f" % h[k]) if h.has(k) else "  -  "]
		print("  %-44s  deriva lateral tras caminar%s   rumbo %.2f grados" % [r.nombre, txt, r.rumbo])
	quit(0)
