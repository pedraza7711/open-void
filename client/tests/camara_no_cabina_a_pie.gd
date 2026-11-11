extends SceneTree

# LA "C" DE AGACHARSE A PIE NO ENCIENDE LA VISTA DE CABINA DE LA NAVE
#
#     "E:/godot naves/Godot_v4.7.2-stable_win64.exe" --headless \
#         --path "E:/naves mmo/client" --script tests/camara_no_cabina_a_pie.gd
#
# PilotFPSController.gd usa la MISMA tecla C para agacharse (a pie, en el
# hangar o en la superficie de un planeta). CameraOrbit.gd sigue viva y
# escuchando el teclado aunque nadie la mire, asi que sin el filtro por
# "esta a pie" cada agachada alternaba tambien cockpit_mode de la camara
# de la nave -lejos, parada- y con ella el volumen de motor y viento
# (MainManager -> ShipAudio.pon_cabina), sin que el jugador tocara nada
# que pareciera relacionado.

var fallos := 0


func comprueba(n: String, c: bool, d: String = "") -> void:
	if c:
		print("  OK   ", n, "   ", d)
	else:
		fallos += 1
		print("  MAL  ", n, "   ", d)


func _tecla_c() -> void:
	var e := InputEventKey.new()
	e.keycode = KEY_C
	e.physical_keycode = KEY_C
	e.pressed = true
	Input.parse_input_event(e)


func _main_falso() -> Node:
	var s := GDScript.new()
	s.source_code = """
extends Node
var current_hangar_node = null
var modo_a_pie = null
var active_ships: Dictionary = {}
"""
	s.reload()
	var n := Node.new()
	n.set_script(s)
	n.name = "Main"
	return n


func _initialize() -> void:
	_ejecuta.call_deferred()


func _ejecuta() -> void:
	var main := _main_falso()
	get_root().add_child(main)

	var cam = load("res://scripts/CameraOrbit.gd").new()
	get_root().add_child(cam)
	await process_frame

	# Sin nada a pie: la C SI enciende la cabina (comportamiento de siempre).
	_tecla_c()
	await process_frame
	comprueba("volando, la C SI abre la cabina", cam.cockpit_mode == true)

	cam.cockpit_mode = false

	# A pie (current_hangar_node puesto, como en el hangar o en la
	# superficie de un planeta): la C NO debe tocar la vista de cabina.
	main.current_hangar_node = Node.new()
	await process_frame
	_tecla_c()
	await process_frame
	comprueba("a pie (hangar/superficie), la C NO enciende la cabina", cam.cockpit_mode == false)

	print("")
	print("TODO CORRECTO" if fallos == 0 else "%d FALLOS" % fallos)
	quit(0 if fallos == 0 else 1)
