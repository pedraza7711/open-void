extends SceneTree

# CUANTO SE CONGELA LA IMAGEN AL LEVANTARSE DE LOS MANDOS ([H]):
#
#     "E:/godot naves/Godot_v4.7.2-stable_win64.exe" --headless \
#         --path "E:/naves mmo/client" --script tests/levantarse_tiempos.gd
#
# Con [H] se monta en un solo fotograma el modo a pie entero: el interior
# (copia fisica + copia que se ve), la cabina, la bodega... Se notaba como
# un paron antes de la animacion de levantarse. Se mide el montaje de
# HangarInterior por el camino real (el de interior_freelancer.gd), varias
# veces seguidas: la primera paga lo que se guarda; las demas son las que
# tiene que notar el jugador cada vez.

const POS_LEJOS := Vector3(-24404.9, -6789.72, -15253.54)
const ARRIBA_REAL := Vector3(0.762703, 0.001528, 0.646746)
const VUELTAS := 4
# Lo que se acepta cada vez que se levanta uno (sin contar la primera).
const MAX_MS := 60.0

var _script_nave: GDScript
var fallos := 0


func _initialize() -> void:
	OS.set_environment("NAVES_SERVIDOR", "ws://127.0.0.1:1")
	_ejecuta.call_deferred()


func nave_falsa() -> Node3D:
	_script_nave = GDScript.new()
	_script_nave.source_code = """
extends Node3D
var ship_model: String = "scout"
var is_landed: bool = true
var taking_off: bool = false
var guardada: bool = false
var arriba_servidor: Vector3 = Vector3.ZERO
"""
	_script_nave.reload()
	var n := Node3D.new()
	n.set_script(_script_nave)
	n.name = "NaveDeMentira"
	n.arriba_servidor = ARRIBA_REAL.normalized()
	return n


func _base(arriba: Vector3) -> Basis:
	var eje_y := arriba.normalized()
	var bruto := Vector3.RIGHT if absf(eje_y.dot(Vector3.RIGHT)) < 0.9 else Vector3.FORWARD
	var eje_x := (bruto - eje_y * bruto.dot(eje_y)).normalized()
	var eje_z := eje_x.cross(eje_y).normalized()
	return Basis(eje_x, eje_y, eje_z)


func _ejecuta() -> void:
	var mundo := Node3D.new()
	get_root().add_child(mundo)
	var nave := nave_falsa()
	mundo.add_child(nave)
	await process_frame
	nave.global_transform = Transform3D(_base(ARRIBA_REAL), POS_LEJOS)

	var tiempos: Array[float] = []
	for vuelta in VUELTAS:
		var t := Time.get_ticks_usec()
		var hangar: Node3D = load("res://scripts/HangarInterior.gd").new()
		hangar.setup("Prueba", nave, null, true)
		mundo.add_child(hangar)
		var ms := (Time.get_ticks_usec() - t) / 1000.0
		tiempos.append(ms)
		print("  vuelta %d: %.1f ms  (dentro: %s)" % [vuelta + 1, ms, hangar._dentro_de_nave])
		for i in 5:
			await process_frame
		hangar.queue_free()
		for i in 3:
			await process_frame

	var peor := 0.0
	for i in range(1, tiempos.size()):
		peor = maxf(peor, tiempos[i])
	if peor <= MAX_MS:
		print("  OK   levantarse no congela la imagen   peor %.1f ms (max %.0f)" % [peor, MAX_MS])
	else:
		fallos += 1
		print("  MAL  levantarse congela la imagen   peor %.1f ms (max %.0f)" % [peor, MAX_MS])
	print("")
	print("TODO CORRECTO" if fallos == 0 else "%d FALLOS" % fallos)
	quit(0 if fallos == 0 else 1)
