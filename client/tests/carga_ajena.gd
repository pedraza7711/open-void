extends SceneTree

# La carga de OTRA Freelancer se ve en su bodega (ShipController, "LA CARGA,
# VISTA DESDE FUERA"): el servidor manda las cajas de las bodegas del
# sistema con el id de su nave, y cada casco dibuja solo las suyas.
#
#     "E:/godot naves/Godot_v4.7.2-stable_win64.exe" --headless --path "E:/naves mmo/client" \
#         --script tests/carga_ajena.gd

var fallos := 0


func comprueba(n: String, c: bool, d := "") -> void:
	if not c:
		fallos += 1
	print("  ", "OK  " if c else "MAL ", " ", n, "   ", d)


func _initialize() -> void:
	OS.set_environment("NAVES_SERVIDOR", "ws://127.0.0.1:1")
	_e.call_deferred()


func _nave(id: String, propia: bool) -> Node3D:
	var n: Node3D = (load("res://scenes/Ship.tscn") as PackedScene).instantiate()
	get_root().add_child(n)
	n.setup(id, "Piloto " + id, propia, {"id": id, "name": id, "entityType": "ship", "isNPC": false,
		"x": 0.0, "y": 0.0, "z": 0.0, "speed": 0.0, "shield": 100.0, "armor": 100.0, "hull": 100.0})
	return n


func _e() -> void:
	var red = get_root().get_node("NetworkManager")
	var mia := _nave("p1", true)
	var ajena := _nave("p2", false)
	var otra := _nave("p3", false)
	await process_frame
	await process_frame
	comprueba("las tres montan la Freelancer", mia.es_freelancer and ajena.es_freelancer and otra.es_freelancer)
	red.cajas = {
		"A": {"id": "A", "talla": "M", "categoria": "normal", "kg": 100.0,
			"ubicacion": {"tipo": "bodega", "x": 6.0, "y": 0.08, "z": 2.2, "giro": 0.0, "naveId": "p2", "mia": false}},
		"B": {"id": "B", "talla": "S", "categoria": "fragil", "kg": 20.0,
			"ubicacion": {"tipo": "bodega", "x": 6.0, "y": 0.88, "z": 2.2, "giro": 0.0, "naveId": "p2", "mia": false}},
		"C": {"id": "C", "talla": "M", "categoria": "normal", "kg": 100.0,
			"ubicacion": {"tipo": "bodega", "x": 4.0, "y": 0.08, "z": -2.2, "giro": 0.0, "naveId": "p1", "mia": true}},
		"D": {"id": "D", "talla": "M", "categoria": "normal", "kg": 100.0,
			"ubicacion": {"tipo": "muelle", "puestoId": "x", "ranura": 1}},
	}
	red.emit_signal("cajas_cambiaron", {})
	await process_frame
	comprueba("la ajena dibuja sus dos cajas", ajena._carga_nodos.size() == 2 and ajena._carga_nodos.has("A")
		and ajena._carga_nodos.has("B"), str(ajena._carga_nodos.keys()))
	comprueba("la propia, la suya", mia._carga_nodos.size() == 1 and mia._carga_nodos.has("C"), str(mia._carga_nodos.keys()))
	comprueba("y una tercera, nada", otra._carga_nodos.is_empty(), str(otra._carga_nodos.keys()))
	var b: Node3D = ajena._carga_nodos["B"][0]
	var esperado := Vector3(-2.2, 0.88 + 1.37 - 3.0, 6.0 - 17.3)
	comprueba("en su sitio de la bodega (apilada)", ajena.visual_pivot.to_local(b.global_position).distance_to(esperado) < 0.01,
		str(ajena.visual_pivot.to_local(b.global_position)))
	# Se la llevan: desaparece.
	red.cajas["A"]["ubicacion"] = {"tipo": "mano", "mia": false}
	red.emit_signal("cajas_cambiaron", red.cajas["A"])
	await process_frame
	comprueba("al sacarla de la bodega deja de verse", not ajena._carga_nodos.has("A") and ajena._carga_nodos.has("B"))
	print("")
	print("TODO CORRECTO" if fallos == 0 else "%d FALLO(S)" % fallos)
	quit(0 if fallos == 0 else 1)
