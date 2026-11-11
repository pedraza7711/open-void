extends SceneTree

# SALIR A PIE POR LA ESCOTILLA tras entrar directo desde los mandos.
#
#     "E:/godot naves/Godot_v4.7.2-stable_win64.exe" --headless --path "E:/naves mmo/client" \
#         --script tests/interior_salida_escotilla.gd
#
# Reportado jugando: "cuando salgo por la escotilla estando caminando en la
# nave, en vez de salir al lado de la nave el personaje aparece en la
# estacion espacial y cae al planeta". Al entrar directo al interior
# (_setup_desembarco_en_vuelo) nunca hubo un "afuera", y _sale_de_nave()
# devolvia al piloto a donde habia nacido: cerca del origen del mundo.
#
# Casos:
#   - posada en tierra: [E] en la escotilla deja al piloto de pie junto a
#     la nave, del lado de la escotilla, sobre el suelo, y ahi se queda;
#   - aparcada flotando a 60 m: baja al suelo bajo la nave, no al origen;
#   - en pleno vuelo a 1500 m: no hay donde bajar, se queda dentro.

const PilotFPS = preload("res://scripts/PilotFPSController.gd")
const TERRENO = preload("res://scripts/PlanetTerrain.gd")

const CENTRO := Vector3(21000.0, -3000.0, 9000.0)
const R := 7000.0
const SEED := 3.7
const SEA := 0.30
const DIR := Vector3(-0.2756, 0.4933, 0.8251)

var fallos := 0
var _script_nave: GDScript
var _script_planeta: GDScript


func comprueba(n: String, c: bool, d: String = "") -> void:
	if not c:
		fallos += 1
	print("  %s  %s%s" % ["OK " if c else "MAL", n, ("   " + d) if d != "" else ""])


func planeta_falso() -> Node3D:
	if _script_planeta == null:
		_script_planeta = GDScript.new()
		_script_planeta.source_code = """
extends Node3D
var entity_type: String = "planet"
var planet_radius: float = 7000.0
var terrain_seed: float = 3.7
var sea_level: float = 0.30
"""
		_script_planeta.reload()
	var p := Node3D.new()
	p.set_script(_script_planeta)
	p.name = "PlanetaDeMentira"
	return p


func nave_falsa(planeta: Node3D, landed: bool) -> Node3D:
	if _script_nave == null:
		_script_nave = GDScript.new()
		_script_nave.source_code = """
extends Node3D
var ship_model: String = "crucero"
var is_landed: bool = false
var taking_off: bool = false
var guardada: bool = false
var planeta: Node3D = null
func _busca_planeta() -> Node3D:
	return planeta
"""
		_script_nave.reload()
	var n := Node3D.new()
	n.set_script(_script_nave)
	n.name = "NaveDeMentira"
	n.is_landed = landed
	n.planeta = planeta
	return n


func _initialize() -> void:
	OS.set_environment("NAVES_SERVIDOR", "ws://127.0.0.1:1")
	_ejecuta.call_deferred()


func _caso(nombre: String, altura: float, debe_salir: bool) -> void:
	print(nombre)
	var mundo := Node3D.new()
	get_root().add_child(mundo)
	var planeta := planeta_falso()
	mundo.add_child(planeta)
	planeta.global_position = CENTRO

	var d := DIR.normalized()
	var suelo := TERRENO.surface_radius(d, R, SEED, SEA)
	var nave := nave_falsa(planeta, altura < 5.0)
	mundo.add_child(nave)
	await process_frame
	var eje := Vector3.UP if absf(d.y) < 0.9 else Vector3.RIGHT
	var x := eje.cross(d).normalized()
	nave.global_transform = Transform3D(Basis(x, d, x.cross(d)), CENTRO + d * (suelo + altura))

	var hangar: Node3D = load("res://scripts/HangarInterior.gd").new()
	hangar.setup("Planeta", nave, null, true)
	mundo.add_child(hangar)
	await process_frame
	await process_frame
	comprueba("entra directo al interior", hangar._dentro_de_nave and hangar._sin_exterior)

	# Pararse en la escotilla y pulsar [E].
	hangar._near_salida_interior = true
	hangar._on_pilot_interact()
	await physics_frame

	var piloto: Node3D = hangar.fps_pilot
	if not debe_salir:
		comprueba("sin suelo cerca: se queda dentro", hangar._dentro_de_nave)
		comprueba("el cartel lo explica", str(hangar.prompt_label.text).contains("no hay dónde bajar"),
			str(hangar.prompt_label.text))
	else:
		comprueba("sale del interior", not hangar._dentro_de_nave)
		# Dejarlo estar un par de segundos: si aparecio en el aire, cae.
		for _i in range(120):
			await physics_frame
		var p: Vector3 = piloto.global_position
		var rel := p - CENTRO
		var suelo_p := TERRENO.surface_radius(rel.normalized(), R, SEED, SEA)
		var sobre_suelo := rel.length() - suelo_p
		var desde_nave := p - nave.global_position
		var horizontal := desde_nave - d * desde_nave.dot(d)
		comprueba("aparece junto a la nave, no en el origen del mundo",
			horizontal.length() < 20.0, "a %.1f m en horizontal (origen a %.0f m)" % [horizontal.length(), p.length()])
		comprueba("del lado de la escotilla", horizontal.dot(nave.global_transform.basis.x) > 0.0,
			"dot=%.2f" % horizontal.dot(nave.global_transform.basis.x))
		comprueba("de pie sobre el suelo", absf(sobre_suelo) < 0.5, "%.2f m sobre el suelo" % sobre_suelo)
		comprueba("con el planeta como referencia", piloto.planet_node == planeta)
		comprueba("sin la marca de exterior pendiente", not hangar._sin_exterior)
	mundo.queue_free()
	await process_frame


func _ejecuta() -> void:
	await _caso("POSADA en tierra", 1.2, true)
	await _caso("APARCADA flotando a 60 m", 60.0, true)
	await _caso("EN VUELO a 1500 m", 1500.0, false)
	print("")
	print("TODO CORRECTO" if fallos == 0 else "%d FALLO(S)" % fallos)
	quit(0 if fallos == 0 else 1)
