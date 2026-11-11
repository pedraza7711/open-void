extends SceneTree

# Reportado jugando de verdad: al desembarcar en una ESTACION -lejos de la
# superficie de cualquier planeta- el piloto aparecia con saltos y atascos
# desde el primer fotograma. Causa real: _setup_planetary_disembark()
# tomaba "el planeta mas cercano del sistema" (siempre hay alguno) y
# reescribia el punto de aparicion a SU superficie, sin condicion -lejos de
# donde la nave esta de verdad parada-.
#
#     "E:/godot naves/Godot_v4.7.2-stable_win64.exe" --headless --path "E:/naves mmo/client" \
#         --script tests/desembarco_estacion_lejos.gd
#
# La nave de mentira es un SCOUT a proposito: una nave CON interior (el
# crucero) ya no pasa por este modo -entra directo adentro, ver
# HangarInterior._ready()-; "parado afuera" queda para las que no tienen.
#
# Dos casos: nave de verdad cerca de la superficie de un planeta (el spawn
# SI debe alinearse al terreno, no romper eso) y nave lejos de cualquier
# planeta -como una estacion- (el spawn debe quedar junto a la nave, no
# saltar a la superficie de un planeta irrelevante).

var fallos := 0
var _script_nave: GDScript
var _script_planeta: GDScript
var _script_main: GDScript


func comprueba(n: String, c: bool, d: String = "") -> void:
	if not c:
		fallos += 1
	print("  %s  %s%s" % ["OK " if c else "MAL", n, ("   " + d) if d != "" else ""])


func nave_falsa(pos: Vector3) -> Node3D:
	if _script_nave == null:
		_script_nave = GDScript.new()
		_script_nave.source_code = """
extends Node3D
var ship_model: String = "sin_interior"  # se baja FUERA: el desembarco a una nave con interior entra directo
var is_landed: bool = true
var arriba_servidor: Vector3 = Vector3.ZERO
"""
		_script_nave.reload()
	var n := Node3D.new()
	n.set_script(_script_nave)
	n.position = pos
	return n


func planeta_falso(pos: Vector3, radio: float) -> Node3D:
	if _script_planeta == null:
		_script_planeta = GDScript.new()
		_script_planeta.source_code = """
extends Node3D
var entity_type: String = "planet"
var planet_radius: float = 7000.0
var terrain_seed: float = 0.0
var sea_level: float = 0.0
"""
		_script_planeta.reload()
	var p := Node3D.new()
	p.set_script(_script_planeta)
	p.position = pos
	p.planet_radius = radio
	return p


func main_falso(planeta: Node3D) -> Node:
	if _script_main == null:
		_script_main = GDScript.new()
		_script_main.source_code = """
extends Node
var active_ships: Dictionary = {}
var housing_panel = null
"""
		_script_main.reload()
	var m := Node.new()
	m.set_script(_script_main)
	m.active_ships = {"planeta_1": planeta}
	return m


func _initialize() -> void:
	OS.set_environment("NAVES_SERVIDOR", "ws://127.0.0.1:1")
	_ejecuta.call_deferred()


func _ejecuta() -> void:
	var mundo := Node3D.new()
	get_root().add_child(mundo)

	# === CASO 1: nave de verdad sobre la superficie de un planeta ===
	var planeta := planeta_falso(Vector3.ZERO, 7000.0)
	mundo.add_child(planeta)
	var nave_cerca := nave_falsa(Vector3(7010.0, 0.0, 0.0))
	mundo.add_child(nave_cerca)
	var main1 := main_falso(planeta)
	mundo.add_child(main1)
	await mundo.get_tree().process_frame

	var h1: Node3D = load("res://scripts/HangarInterior.gd").new()
	h1.setup("Superficie", nave_cerca, main1, true)
	mundo.add_child(h1)
	await mundo.get_tree().process_frame

	var dist_al_planeta: float = h1.fps_pilot.global_position.distance_to(planeta.global_position)
	comprueba("CERCA de un planeta: el spawn SI se alinea al terreno (radio ~7000)",
		absf(dist_al_planeta - 7000.0) < 50.0, "distancia al centro=%.1f" % dist_al_planeta)
	h1.queue_free()
	nave_cerca.queue_free()
	await mundo.get_tree().process_frame

	# === CASO 2: nave en una "estacion", lejos de cualquier planeta ===
	var nave_lejos := nave_falsa(Vector3(500000.0, 0.0, 0.0))
	mundo.add_child(nave_lejos)
	var main2 := main_falso(planeta)
	mundo.add_child(main2)
	await mundo.get_tree().process_frame

	var h2: Node3D = load("res://scripts/HangarInterior.gd").new()
	h2.setup("Estacion", nave_lejos, main2, true)
	mundo.add_child(h2)
	await mundo.get_tree().process_frame

	var dist_a_la_nave: float = h2.fps_pilot.global_position.distance_to(nave_lejos.global_position)
	comprueba("LEJOS de todo planeta: el spawn queda junto a la nave, no salta al planeta",
		dist_a_la_nave < 20.0, "distancia a la nave=%.1f (deberia ser ~5)" % dist_a_la_nave)
	comprueba("y no se le impone un relieve irrelevante (planet_context queda vacio)",
		not is_instance_valid(h2.fps_pilot.planet_node))

	print("")
	if fallos == 0:
		print("TODO CORRECTO")
	else:
		print("%d FALLO(S)" % fallos)
	quit(0 if fallos == 0 else 1)
