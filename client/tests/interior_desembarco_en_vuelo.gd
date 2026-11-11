extends SceneTree

# BAJARSE A CAMINAR DENTRO DE LA NAVE EN PLENO VUELO (sin aterrizar en nada).
#
#     "E:/godot naves/Godot_v4.7.2-stable_win64.exe" --headless --path "E:/naves mmo/client" \
#         --script tests/interior_desembarco_en_vuelo.gd
#
# Prueba el lado CLIENTE de HangarInterior._setup_desembarco_en_vuelo():
# que con `is_landed = false` entra DIRECTO al interior (sin el paso de
# quedar parado afuera, que no tiene sentido sin planeta ni plataforma), y
# que [H] lo saca en un solo paso (_sin_exterior). El lado servidor
# (isParked, c_disembark/c_board) no tiene banco propio todavia -Colyseus
# de mentira no se monta aqui-, asi que esto se limita a lo que corre sin
# red: NetworkManager.send_json no hace nada sin conexion (ver
# NetworkManager.gd), lo mismo que ya asume interior_visita_ajena.gd.

const PilotFPS = preload("res://scripts/PilotFPSController.gd")

var fallos := 0
var _hangar: Node3D
var _nave: Node3D
var _script_falso: GDScript


func comprueba(n: String, c: bool, d: String = "") -> void:
	if not c:
		fallos += 1
	print("  %s  %s%s" % ["OK " if c else "MAL", n, ("   " + d) if d != "" else ""])


func nave_falsa(modelo: String, landed: bool) -> Node3D:
	if _script_falso == null:
		_script_falso = GDScript.new()
		_script_falso.source_code = """
extends Node3D
var ship_model: String = ""
var is_landed: bool = false
var taking_off: bool = false
var guardada: bool = false
"""
		_script_falso.reload()
	var n := Node3D.new()
	n.set_script(_script_falso)
	n.name = "NaveDeMentira"
	n.ship_model = modelo
	n.is_landed = landed
	return n


func _initialize() -> void:
	OS.set_environment("NAVES_SERVIDOR", "ws://127.0.0.1:1")
	_ejecuta.call_deferred()


func _ejecuta() -> void:
	var mundo := Node3D.new()
	get_root().add_child(mundo)

	_nave = nave_falsa("crucero", false)
	mundo.add_child(_nave)
	await process_frame
	_nave.global_position = Vector3(-24404.9, -6789.72, -15253.54)

	_hangar = load("res://scripts/HangarInterior.gd").new()
	_hangar.setup("Espacio abierto", _nave, null, true)
	mundo.add_child(_hangar)
	await process_frame
	await process_frame

	comprueba("entra directo al interior (sin quedar parado afuera)",
		_hangar._dentro_de_nave, "dentro_de_nave=%s" % _hangar._dentro_de_nave)
	comprueba("marca _sin_exterior", _hangar._sin_exterior)
	comprueba("crea al piloto", is_instance_valid(_hangar.fps_pilot))
	if is_instance_valid(_hangar.fps_pilot) and is_instance_valid(_hangar._nave_interior):
		var local: Vector3 = _hangar._nave_interior.to_local(_hangar.fps_pilot.global_position)
		comprueba("aparece cerca del umbral del interior, no en el origen del mundo",
			local.distance_to(Vector3(1.2, 0.05, 0.0)) < 0.5, "local=%s" % local)

	# [H] tiene que sacar en UN solo paso: salir del interior Y pedir volver
	# a los mandos (sin main_manager de mentira en este banco no hay quien
	# libere el nodo entero, pero que no reviente al llamar a los dos
	# seguidos -como hace _unhandled_input()- ya es la prueba util).
	_hangar._sale_de_nave()
	comprueba("sale del interior con un solo [H]", not _hangar._dentro_de_nave)
	if _hangar._sin_exterior:
		_hangar._undock_and_return_to_space()
	comprueba("el segundo paso (pedir los mandos) no revuelve nada", not _hangar._dentro_de_nave)

	# === CASO 2: la nave SI esta aterrizada, pero de nuevo entra directo ===
	#
	# El bug real no era "en vuelo": era el punto de aparicion exterior de
	# _setup_planetary_disembark(), y ese se disparaba tanto aterrizada
	# como en el aire. La decision ahora es "tiene interior modelado", no
	# "esta aterrizada" -ver el comentario grande en HangarInterior.gd,
	# junto a _ready()-.
	_hangar.queue_free()
	_nave.queue_free()
	await process_frame

	_nave = nave_falsa("crucero", true)
	mundo.add_child(_nave)
	await process_frame
	_nave.global_position = Vector3(500.0, 20.0, -300.0)

	_hangar = load("res://scripts/HangarInterior.gd").new()
	_hangar.setup("Aterrizada", _nave, null, true)
	mundo.add_child(_hangar)
	await process_frame
	await process_frame

	comprueba("aterrizada Y con interior: TAMBIEN entra directo (sin exterior embebible)",
		_hangar._dentro_de_nave and _hangar._sin_exterior,
		"dentro_de_nave=%s sin_exterior=%s" % [_hangar._dentro_de_nave, _hangar._sin_exterior])

	print("")
	if fallos == 0:
		print("TODO CORRECTO")
	else:
		print("%d FALLO(S)" % fallos)
	quit(0 if fallos == 0 else 1)
