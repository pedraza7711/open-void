extends SceneTree

# EL PILOTO A PIE DE OTRO JUGADOR SE VE AUNQUE SU NAVE ESTE GUARDADA
#
#     "E:/godot naves/Godot_v4.7.2-stable_win64.exe" --headless --path client -s res://tests/pie_nave_guardada.gd
#
# Al aterrizar en un hangar de ciudad la nave baja al almacen y queda
# `guardada`: ShipController oculta el nodo de la nave. El avatar a pie
# colgaba de ese nodo y se ocultaba con el, asi que dos amigos solo se
# veian el rato en que la nave seguia en la plataforma. Ahora es hermano de
# la nave: tiene que seguir visible con la nave oculta, y desaparecer
# cuando la nave se borra.

const NAVE := "res://scenes/Ship.tscn"

var fallos := 0


func comprueba(n: String, c: bool, d: String = "") -> void:
	if not c:
		fallos += 1
	print("  ", "OK  " if c else "MAL ", " ", n, "   ", d)


func _initialize() -> void:
	_arranca.call_deferred()


func _arranca() -> void:
	var contenedor := Node3D.new()
	get_root().add_child(contenedor)
	var nave = load(NAVE).instantiate()
	nave.player_id = "amigo"
	contenedor.add_child(nave)
	await process_frame
	nave.is_on_foot = true
	nave._actualiza_avatar_a_pie({
		"isOnFoot": true, "footEscala": 1.0,
		"footX": 12.0, "footY": 0.0, "footZ": -3.0,
		"footHeadingX": 0.0, "footHeadingY": 0.0, "footHeadingZ": -1.0,
		"footUpX": 0.0, "footUpY": 1.0, "footUpZ": 0.0,
	})
	await process_frame
	var av: Node3D = nave.avatar_a_pie
	comprueba("aparece el avatar", av != null and av.is_visible_in_tree())
	comprueba("en su sitio", av != null and av.global_position.distance_to(Vector3(12, 0, -3)) < 0.01,
		str(av.global_position if av else ""))
	comprueba("no cuelga de la nave", av != null and av.get_parent() != nave)

	# Lo que hace la nave al quedar guardada en el almacen del hangar.
	nave.visible = false
	await process_frame
	comprueba("con la nave guardada (oculta), el piloto sigue a la vista", av.is_visible_in_tree())

	nave.queue_free()
	await process_frame
	await process_frame
	comprueba("al borrarse la nave, se borra su avatar", not is_instance_valid(av))
	print("")
	print("TODO CORRECTO" if fallos == 0 else "%d FALLOS" % fallos)
	quit(0 if fallos == 0 else 1)
