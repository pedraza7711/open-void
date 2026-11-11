extends SceneTree

# DE VISITA EN LA NAVE DE OTRO, Y LA NAVE VIAJA (sin ventana)
#
#     "E:/godot naves/Godot_v4.7.2-stable_win64.exe" --headless --path "E:/naves mmo/client" \
#         --script tests/interior_visita_viaje.gd
#
# Antes, al bajarse, el pasajero volvia a donde se habia subido aunque la nave
# estuviera ya en otra ciudad. Ahora (11/10/2026, server/juego/a_bordo.js):
#   - sin moverse la nave, se baja como siempre
#   - en vuelo no se baja: el cartel lo dice
#   - si ha viajado, se baja al pie de la nave, donde este AHORA (`lejos`)
#   - si la nave entra en el almacen de una ciudad, espera junto a ella a que
#     ModoAPie lo saque a la bahia (y si no, vuelve a donde estaba)
#   - en un salto vuelve a los mandos de su nave
# Mismo montaje que interior_visita_ajena.gd: sin servidor, inyectando sus
# respuestas.
const PilotFPS = preload("res://scripts/PilotFPSController.gd")

var fallos := 0
var _hangar: Node3D
var _propia: Node3D
var _ajena: Node3D
var _script_falso: GDScript


func comprueba(n: String, c: bool, d: String = "") -> void:
	if not c:
		fallos += 1
	print("  %s  %s%s" % ["OK " if c else "MAL", n, ("   " + d) if d != "" else ""])


func nave_falsa(id: String, modelo: String) -> Node3D:
	if _script_falso == null:
		_script_falso = GDScript.new()
		_script_falso.source_code = """
extends Node3D
var ship_model: String = ""
var player_id: String = ""
var ship_name: String = ""
var entity_type: String = "ship"
var is_local_player: bool = false
var is_landed: bool = true
var is_parked: bool = false
var guardada: bool = false
var hangar_fase: String = ""
var rampa_cerrada: bool = false
var rampa_abierta: bool = true
var piloto_espejo = null
var consola_espejo = null
"""
		_script_falso.reload()
	var n := Node3D.new()
	n.set_script(_script_falso)
	n.name = id
	n.ship_model = modelo
	n.player_id = id
	n.ship_name = id
	n.is_local_player = (id == "yo")
	return n


func _initialize() -> void:
	Engine.time_scale = 4.0
	_ejecuta.call_deferred()


func _dura(seg: float) -> void:
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < seg * 1000.0:
		await process_frame


func _entra(red: Node, pid: String) -> void:
	_hangar._entra_a_nave(_ajena)
	red.entra_interior_result.emit({"ok": true, "clase": "crucero", "pasajeroId": pid, "shipId": "host_1"})


func _ejecuta() -> void:
	var mundo := Node3D.new()
	get_root().add_child(mundo)
	_propia = nave_falsa("yo", "sin_interior")
	mundo.add_child(_propia)
	_ajena = nave_falsa("host_1", "crucero")
	mundo.add_child(_ajena)
	await process_frame
	_ajena.global_position = Vector3(500.0, 20.0, -300.0)

	_hangar = load("res://scripts/HangarInterior.gd").new()
	_hangar.setup("Prueba", null, null, false)
	mundo.add_child(_hangar)
	if is_instance_valid(_hangar.fps_pilot):
		_hangar.fps_pilot.queue_free()
	_hangar.ship_node = _propia
	_hangar.fps_pilot = PilotFPS.new()
	mundo.add_child(_hangar.fps_pilot)
	var fuera := Vector3(495.0, 20.0, -300.0)
	_hangar.fps_pilot.setup_orientation(Vector3.UP, fuera, fuera + Vector3(1, 0, 0))
	var red := get_root().get_node("NetworkManager")
	red.entra_interior_result.connect(_hangar._on_entra_interior_result)
	red.sale_interior.connect(_hangar._on_sale_interior_forzada)
	_hangar._agrega_escotilla(_ajena, Vector3.UP)

	print("--- Dentro, la vista es la de esa nave ---")
	await _entra(red, "pasajero_1")
	comprueba("de visita", _hangar._dentro_de_nave and _hangar._visitando_ajena)
	comprueba("vista_de da la copia del interior para la anfitriona", _hangar.vista_de(_ajena) == _hangar._vista
		and _hangar._vista != null)
	comprueba("y nada para otra nave", _hangar.vista_de(_propia) == null)
	comprueba("la pose sale en el marco del interior, morro incluido", _hangar.fps_pilot.pose_frame == _hangar._nave_interior
		and _hangar.fps_pilot.pose_dir_local and not _hangar.fps_pilot.pose_interior)

	print("--- Sin moverse la nave: se baja como siempre ---")
	_hangar._sale_por_escotilla()
	comprueba("fuera", not _hangar._dentro_de_nave)
	comprueba("donde estaba", _hangar.fps_pilot.global_position.distance_to(fuera) < 0.5,
		str(_hangar.fps_pilot.global_position))
	comprueba("la pose vuelve a ser la de fuera", _hangar.fps_pilot.pose_frame == null and not _hangar.fps_pilot.pose_dir_local)

	print("--- En vuelo no se baja ---")
	await _entra(red, "pasajero_2")
	_ajena.is_landed = false
	_ajena.global_position = Vector3(2500.0, 400.0, 900.0)
	await process_frame
	_hangar._sale_por_escotilla()
	comprueba("sigue dentro", _hangar._dentro_de_nave)
	comprueba("y el cartel lo dice", "vuelo" in str(_hangar.prompt_label.text), _hangar.prompt_label.text)
	_hangar._near_salida_interior = true
	_hangar._update_prompt()
	comprueba("tambien junto a la rampa", "vuelo" in str(_hangar.prompt_label.text), _hangar.prompt_label.text)

	print("--- Con la rampa cerrada tampoco ---")
	_ajena.is_landed = true
	_ajena.rampa_cerrada = true
	_hangar._sale_por_escotilla()
	comprueba("sigue dentro, y avisa", _hangar._dentro_de_nave and "rampa" in str(_hangar.prompt_label.text).to_lower(),
		_hangar.prompt_label.text)
	_ajena.rampa_cerrada = false

	print("--- Posada en otro sitio: se baja AHI ---")
	_hangar._sale_por_escotilla()
	comprueba("fuera", not _hangar._dentro_de_nave)
	var d: float = _hangar.fps_pilot.global_position.distance_to(_ajena.global_position)
	comprueba("al pie de la nave, donde esta ahora", d < 12.0, "a %.1f m" % d)
	comprueba("y no donde se subio", _hangar.fps_pilot.global_position.distance_to(fuera) > 1000.0)

	print("--- La nave entra en el almacen de una ciudad ---")
	var antes: Vector3 = _hangar.fps_pilot.global_position
	await _entra(red, "pasajero_3")
	_ajena.global_position = Vector3(-4000.0, 30.0, 100.0)
	await process_frame
	red.sale_interior.emit({"pasajeroId": "pasajero_3", "motivo": "guardada"})
	comprueba("fuera del interior", not _hangar._dentro_de_nave)
	comprueba("quieto junto a la plataforma de esa ciudad", _hangar.fps_pilot.global_position.distance_to(_ajena.global_position) < 3.0
		and not _hangar.fps_pilot.is_physics_processing(), str(_hangar.fps_pilot.global_position))
	comprueba("esperando a que ModoAPie lo saque a la bahia", _hangar._espera_bahia > 0.0)
	await _dura(1.6)
	# En horizontal: aqui no hay suelo, y con la fisica de vuelta cae.
	var plano := Vector2(_hangar.fps_pilot.global_position.x - antes.x, _hangar.fps_pilot.global_position.z - antes.z)
	comprueba("si nadie se hace cargo, vuelve a donde estaba", _hangar._espera_bahia < 0.0
		and plano.length() < 1.0 and _hangar.fps_pilot.is_physics_processing(),
		str(_hangar.fps_pilot.global_position))

	print("--- Salto de sistema: a los mandos de la propia ---")
	var main_falso := Node.new()
	var sm := GDScript.new()
	sm.source_code = "extends Node
var noticias = null
var housing_panel = null
var a_los_mandos := false
func undock_from_hangar():
	a_los_mandos = true
"
	sm.reload()
	main_falso.set_script(sm)
	mundo.add_child(main_falso)
	await _entra(red, "pasajero_4")
	_hangar.main_manager = main_falso
	red.sale_interior.emit({"pasajeroId": "pasajero_4", "motivo": "salto"})
	comprueba("fuera del interior", not _hangar._dentro_de_nave)
	comprueba("y vuelve a los mandos", main_falso.a_los_mandos)

	print("")
	print("TODO CORRECTO" if fallos == 0 else str(fallos) + " COMPROBACIONES FALLIDAS")
	quit(0 if fallos == 0 else 1)
