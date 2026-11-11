extends SceneTree

# JUNTOS EN LA MISMA NAVE (sin ventana)
#
#     "E:/godot naves/Godot_v4.7.2-stable_win64.exe" --headless \
#         --path "E:/naves mmo/client" --script tests/juntos_en_la_nave.gd
#
# Lo que hace que dos jugadores se vean en el mismo sitio cuando uno va de
# visita en la nave del otro (11/10/2026). Con naves de verdad (Ship.tscn)
# alimentadas con estados del mundo como los del servidor:
#   - el dueño caminando por su nave (footInt) y el pasajero (entityType
#     pasajero) se dibujan DENTRO del casco, en el marco del interior, y
#     siguen a la nave cuando vuela (antes: flotando quietos en el medio)
#   - quien esta dentro los ve colgados de la copia de su interior (vista_de)
#   - el pasajero propio no se dibuja (`dueno`)
#   - el piloto sentado tiene su copia dentro (piloto_espejo): cabeza,
#     palancas y la mano en los botones
#   - los gestos a pie (gesto) lanzan la animacion

const ESCENA := "res://scenes/Ship.tscn"
const NAVE_INTERIOR := preload("res://scripts/NaveInterior.gd")
const PILOTO_SENTADO := preload("res://scripts/PilotoSentado.gd")
const CABINA := preload("res://scripts/CabinaFreelancer.gd")

var fallos := 0
var _main: Node3D
var _host: Node3D
var _pas: Node3D


func comprueba(n: String, c: bool, d: String = "") -> void:
	if not c:
		fallos += 1
	print("  ", "OK  " if c else "MAL ", " ", n, "   ", d)


# Lo que ShipController mira de /root/Main: las naves por id y el interior
# en el que se esta (si se esta en alguno).
var _script_main: GDScript
var _script_interior: GDScript


func _initialize() -> void:
	_script_main = GDScript.new()
	_script_main.source_code = """
extends Node3D
var active_ships := {}
var current_hangar_node = null
"""
	_script_main.reload()
	_script_interior = GDScript.new()
	_script_interior.source_code = """
extends Node3D
var vista: Node3D = null
var nave: Node3D = null
func vista_de(n):
	return vista if n == nave else null
"""
	_script_interior.reload()
	_main = Node3D.new()
	_main.set_script(_script_main)
	_main.name = "Main"
	get_root().add_child(_main)
	_arranca.call_deferred()


func _datos(id: String, extra: Dictionary) -> Dictionary:
	var d := {"id": id, "name": id, "entityType": "ship", "isNPC": false,
		"x": 300.0, "y": 50.0, "z": -200.0, "speed": 0.0, "isInAtmosphere": false,
		"isLanded": true, "altitude": 0, "shipModel": "scout", "footAtuendo": "Piloto"}
	for k in extra:
		d[k] = extra[k]
	return d


func _dura(seg: float) -> void:
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < seg * 1000.0:
		await process_frame


# Donde deberia estar, en el mundo, un punto del interior de la anfitriona.
func _en_interior(local: Vector3) -> Vector3:
	var piv: Node3D = _host.visual_pivot
	return piv.global_transform.orthonormalized() * NAVE_INTERIOR.marco_en_nave("scout") * local


func _arranca() -> void:
	var red := get_root().get_node("NetworkManager")
	red.local_player_id = "yo"

	_host = (load(ESCENA) as PackedScene).instantiate()
	_main.add_child(_host)
	_main.active_ships["otro"] = _host
	_host.setup("otro", "Otro", false, _datos("otro", {}))
	_host.update_server_state(_datos("otro", {}))
	await _dura(0.5)

	print("--- El dueño camina por su nave: se le ve DENTRO del casco ---")
	var en_pasillo := Vector3(12.5, 0.8, 0.4)
	for i in 6:
		_host.update_server_state(_datos("otro", {"isOnFoot": true, "footX": 300.0, "footY": 50.0, "footZ": -200.0,
			"footInt": [en_pasillo.x, en_pasillo.y, en_pasillo.z, 1.0, 0.0, 0.0]}))
		await _dura(0.1)
	await _dura(0.3)
	var av: Node3D = _host.avatar_a_pie
	comprueba("tiene avatar y se ve", av != null and av.visible)
	comprueba("colgado del marco del interior de su nave", av != null and av.get_parent() == _host._marco_interior)
	var dif := av.global_position.distance_to(_en_interior(en_pasillo)) if av else INF
	comprueba("en el sitio del pasillo que dice su pose", dif < 0.05, "a %.3f m" % dif)
	comprueba("y no en el centro de la nave (lo de antes)", av.global_position.distance_to(_host.global_position) > 3.0,
		"a %.1f m del centro" % av.global_position.distance_to(_host.global_position))

	print("--- Un pasajero (de otro jugador) en la misma nave ---")
	_pas = (load(ESCENA) as PackedScene).instantiate()
	_main.add_child(_pas)
	_main.active_ships["pasajero_1"] = _pas
	var d_pas := {"id": "pasajero_1", "name": "Visita", "entityType": "pasajero", "insideShipId": "otro",
		"dueno": "tercero", "isOnFoot": true, "footX": 20.0, "footY": 0.8, "footZ": -0.5,
		"footHeadingX": 0.0, "footHeadingY": 0.0, "footHeadingZ": 1.0, "footAtuendo": "Piloto"}
	_pas.setup("pasajero_1", "Visita", false, d_pas)
	for i in 6:
		_pas.update_server_state(d_pas)
		await _dura(0.1)
	await _dura(0.3)
	var avp: Node3D = _pas.avatar_a_pie
	comprueba("el pasajero no dibuja una nave en el origen", not _pas.visible)
	comprueba("su avatar se ve, colgado del interior de la anfitriona", avp != null and avp.visible
		and avp.get_parent() == _host._marco_interior)
	dif = avp.global_position.distance_to(_en_interior(Vector3(20.0, 0.8, -0.5))) if avp else INF
	comprueba("en su sitio de la bodega", dif < 0.05, "a %.3f m" % dif)

	print("--- La nave despega y vuela: los dos van con ella ---")
	for i in 12:
		var x := 300.0 + 40.0 * i
		_host.update_server_state(_datos("otro", {"x": x, "y": 120.0, "isLanded": false, "speed": 200.0,
			"isOnFoot": true, "footInt": [en_pasillo.x, en_pasillo.y, en_pasillo.z, 1.0, 0.0, 0.0]}))
		_pas.update_server_state(d_pas)
		await _dura(0.1)
	await _dura(0.4)
	dif = av.global_position.distance_to(_en_interior(en_pasillo))
	comprueba("el dueño sigue en su pasillo", dif < 0.1, "a %.3f m" % dif)
	dif = avp.global_position.distance_to(_en_interior(Vector3(20.0, 0.8, -0.5)))
	comprueba("y el pasajero en su bodega", dif < 0.1, "a %.3f m" % dif)
	var anim: AnimationPlayer = _pas._malla_avatar.animador if _pas._malla_avatar else null
	comprueba("quieto en la bodega aunque la nave corra: no camina", anim != null
		and not str(anim.current_animation).begins_with("Caminar") and not str(anim.current_animation).begins_with("Correr"),
		anim.current_animation if anim else "")

	print("--- Visto desde dentro de esa nave ---")
	var vista := Node3D.new()
	_main.add_child(vista)
	vista.global_transform = _host.visual_pivot.global_transform.orthonormalized() * NAVE_INTERIOR.marco_en_nave("scout")
	var interior := Node3D.new()
	interior.set_script(_script_interior)
	interior.vista = vista
	interior.nave = _host
	_main.add_child(interior)
	_main.current_hangar_node = interior
	_pas.update_server_state(d_pas)
	comprueba("el pasajero se cuelga de la copia del interior", avp.get_parent() == vista)
	comprueba("con su pose local tal cual", avp.position.distance_to(Vector3(20.0, 0.8, -0.5)) < 0.3,
		str(avp.position))
	_main.current_hangar_node = null
	interior.queue_free()

	print("--- El pasajero propio no se pinta ---")
	# Si hay un servidor abierto en el 8080, NetworkManager se conecta y le
	# cambia el id: se fija aqui, justo antes.
	red.local_player_id = "yo"
	d_pas["dueno"] = "yo"
	_pas.update_server_state(d_pas)
	comprueba("es mio: oculto (lo veo con mis ojos)", not avp.visible)
	d_pas["dueno"] = "tercero"

	print("--- Gestos ---")
	_host.update_server_state(_datos("otro", {"isOnFoot": true, "gesto": ["interactuar", 3],
		"footInt": [en_pasillo.x, en_pasillo.y, en_pasillo.z, 1.0, 0.0, 0.0]}))
	comprueba("el primero solo se apunta", _host._malla_avatar._accion == "")
	_host.update_server_state(_datos("otro", {"isOnFoot": true, "gesto": ["interactuar", 4],
		"footInt": [en_pasillo.x, en_pasillo.y, en_pasillo.z, 1.0, 0.0, 0.0]}))
	comprueba("uno nuevo lanza la animacion", _host._malla_avatar._accion == "Interactuar", _host._malla_avatar._accion)

	print("--- A los mandos, visto desde dentro (piloto_espejo) ---")
	var copia := (load(str(NAVE_INTERIOR.INTEGRADOS["scout"]["modelo"])) as PackedScene).instantiate() as Node3D
	_main.add_child(copia)
	var esp = PILOTO_SENTADO.new()
	esp.monta(copia)
	esp.visible = false
	var consola := CABINA.placa_consola()
	var asiento := copia.find_child("Asiento", true, false) as Node3D
	var base: Transform3D = asiento.get_meta("base", asiento.transform)
	consola.transform = base.affine_inverse() * consola.transform
	asiento.add_child(consola)
	_host.piloto_espejo = esp
	_host.consola_espejo = consola
	var cab := {"p": [1.0, 0.0, 0.5, 1.0, 0.0, 0.0], "m": [0.7, 0.2], "a": [0.1, 0.05], "b": ["luces_cabina", 1]}
	for i in 4:
		_host.update_server_state(_datos("otro", {"isOnFoot": false, "cabina": cab}))
		await _dura(0.1)
	comprueba("sentado a los mandos se ve tambien dentro", esp.visible)
	comprueba("mirando donde mira", esp.cabeza.is_equal_approx(Vector2(0.7, 0.2)), str(esp.cabeza))
	comprueba("con el asiento como el suyo", esp.ajuste.is_equal_approx(Vector3(0.0, 0.1, -0.05)), str(esp.ajuste))
	cab["b"] = ["luces_cabina", 2]
	_host.update_server_state(_datos("otro", {"isOnFoot": false, "cabina": cab}))
	comprueba("y su mano va al boton tambien dentro", esp.pulsando())
	_host.update_server_state(_datos("otro", {"isOnFoot": true, "footInt": [1.0, 0.1, 0.0, 1.0, 0.0, 0.0]}))
	comprueba("al levantarse, el asiento de dentro queda vacio", not esp.visible)

	print("")
	print("TODO CORRECTO" if fallos == 0 else "%d FALLOS" % fallos)
	quit(0 if fallos == 0 else 1)
