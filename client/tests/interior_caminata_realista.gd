extends SceneTree

# CAMINATA REALISTA: cruza los tres umbrales (vestibulo-pasillo, pasillo-sala,
# sala-cabina) de ida y vuelta, varias veces, con una diagonal MODERADA y
# pasajera al cruzar cada uno -girando hacia el cuarto nuevo, como haria
# cualquiera, no empujando a fondo contra la esquina todo el trayecto como
# hace el banco adversarial (interior_umbral_diag.gd)-.
#
# El objetivo es distinto del banco adversarial: no "que no explote bajo
# presion extrema", sino "que se sienta perfecto en juego normal". Cualquier
# salto > 0.15 m en un solo fotograma, o cualquier "atascado", cuenta como
# fallo -en caminata normal no deberia hacer falta ninguna red de
# seguridad, ni siquiera una vez.
#
#     "E:/godot naves/Godot_v4.7.2-stable_win64.exe" --headless --path "E:/naves mmo/client" \
#         --script tests/interior_caminata_realista.gd

const NaveInterior = preload("res://scripts/NaveInterior.gd")
const PilotFPS = preload("res://scripts/PilotFPSController.gd")

const POS_LEJOS := Vector3(-24404.9, -6789.72, -15253.54)
const ARRIBA_REAL := Vector3(0.762703, 0.001528, 0.646746)
# HangarInterior._monta_interior() ya NO planta el interior en la posicion
# real y lejana de la nave: lo planta cerca del origen (ORIGEN_INTERIOR,
# ver ese archivo), con la orientacion real pero la posicion no. "El caso
# real" de este banco tiene que reflejar ESO -si no, esta midiendo un
# escenario que la arquitectura actual ya no deja que pase-.
const POS_INTERIOR_REAL := Vector3(0.0, 500.0, 0.0)

# Umbrales y cuanto diagonal (mando.x) meter al cruzarlos -moderado, no a
# fondo-, y por cuantos fotogramas (a 60 Hz, medio segundo de giro).
const UMBRALES := [
	{"x": 3.0,  "lado": 0.5},
	{"x": 4.5,  "lado": 0.4},   # puerta del aseo, de paso
	{"x": 10.0, "lado": 0.5},
	{"x": 16.0, "lado": -0.5},
]
const RADIO_DIAGONAL := 1.2
const FOTOGRAMAS := 5000

var _casos := [
	{"nombre": "origen + vertical Y", "pos": Vector3.ZERO, "arriba": Vector3.UP},
	{"nombre": "origen exacto (0,0,0) + vertical inclinada", "pos": Vector3.ZERO, "arriba": ARRIBA_REAL},
	{"nombre": "cerca del origen (0,500,0) + vertical inclinada (el caso real, hoy)", "pos": POS_INTERIOR_REAL, "arriba": ARRIBA_REAL},
]
var _caso := -1
var _resultados: Array = []
var _mundo: Node3D
var _interior: NaveInterior
var _pilot: CharacterBody3D
var _frames := 0
var _arrancado := false
var _prev_local := Vector3.ZERO
var _peor_salto := 0.0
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
	_peor_salto = 0.0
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
	if salto > _peor_salto:
		_peor_salto = salto
	if salto > 0.15:
		_incidentes.append({"frame": _frames, "desde": _prev_local, "hasta": local, "salto": salto})
	_prev_local = local

	var lado := 0.0
	for u in UMBRALES:
		if absf(local.x - u.x) < RADIO_DIAGONAL:
			lado = u.lado
			break
	var direccion := 1.0 if _pilot.mando.y < 0.0 else -1.0
	_pilot.mando = Vector2(lado * direccion, _pilot.mando.y)

	# 17.5, no 19.0: la consola de la cabina esta en x~18.1-18.5 (colision
	# real de mueble, confirmado en interior_atasco_cabina.gd). Un jugador
	# de verdad no se queda empujando contra el tablero para siempre -da la
	# vuelta al sentir que topo con algo-; seguir empujando ahi solo mide
	# jitter contra una silla, no la esquina de un umbral.
	if local.x > 17.5:
		_pilot.mando.y = 1.0
	elif local.x < 0.6:
		_pilot.mando.y = -1.0

	if _frames % 1000 == 0:
		print("  f%04d  x=%7.2f  y=%7.3f  z=%7.3f  suelo=%s" % [
			_frames, local.x, local.y, local.z, _pilot.is_on_floor()])

	if _frames >= FOTOGRAMAS:
		_resultados.append({"nombre": _casos[_caso].nombre, "peor_salto": _peor_salto,
			"incidentes": _incidentes.duplicate()})
		_arranca()
	return false


func _informe() -> void:
	print("")
	print("=== VEREDICTO ===")
	for r in _resultados:
		var v := "PERFECTO"
		if r.incidentes.size() > 0:
			v = "%d INCIDENTE(S), peor salto %.3f m" % [r.incidentes.size(), r.peor_salto]
			for inc in r.incidentes.slice(0, 5):
				print("    f%d: %s -> %s  (%.3f m)" % [inc.frame, inc.desde, inc.hasta, inc.salto])
			var por_zona := {}
			for inc in r.incidentes:
				var zona := int(round(float(inc.desde.x) / 1.0))
				por_zona[zona] = por_zona.get(zona, 0) + 1
			var claves: Array = por_zona.keys()
			claves.sort()
			var resumen := ""
			for k in claves:
				resumen += "  x~%d:%d" % [k, por_zona[k]]
			print("    distribucion por x:%s" % resumen)
		print("  %-44s  -> %s" % [r.nombre, v])
	quit(0)
