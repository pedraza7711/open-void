extends SceneTree

# La cueva en el cliente, sin ventana (CuevasPlaneta.gd + Tolmo.gd):
#     node server/tests/_cueva_muestra.js        (una cueva de verdad del planeta del inicio)
#     godot --headless --path client --script tests/cueva_logica.gd
# Que se monten la boca y el interior (en otro hilo) con su colisión; que el interior quede donde
# dice el servidor; que contiene() diga dentro y fuera; que el suelo de la guarida sea sólido; que el
# tolmo ponga la animación del servidor desde su segundo y encienda la correctora al lanzar; que el
# cofre abra la tapa; y que la luz baje bajo techo.

const CUEVAS := preload("res://scripts/CuevasPlaneta.gd")

var _fallos := 0


func _comprueba(txt: String, ok: bool) -> void:
	if not ok:
		_fallos += 1
	print(("OK " if ok else "MAL ") + txt)


func _v(a: Array) -> Vector3:
	return Vector3(float(a[0]), float(a[1]), float(a[2]))


func _initialize() -> void:
	_corre.call_deferred()


func _corre() -> void:
	var m = JSON.parse_string(FileAccess.get_file_as_string("res://tests/_cueva_muestra.json"))
	_comprueba("se lee la cueva de muestra", m is Dictionary)
	var c: Dictionary = m["cueva"]
	var planeta := Node3D.new()
	root.add_child(planeta)
	var cam := Camera3D.new()
	planeta.add_child(cam)
	cam.current = true
	var cv = CUEVAS.new()
	cv.setup(float(m["planeta"]["radius"]), [c])
	planeta.add_child(cv)
	# la cámara delante de la boca
	cam.global_position = _v(m["fuera"]) + _v(m["fuera"]).normalized() * 1.7
	var t0 := Time.get_ticks_msec()
	while (not cv._bocas.has(c["id"]) or not cv._interiores.has(c["id"])) and Time.get_ticks_msec() - t0 < 60000:
		await process_frame
	_comprueba("se montan la boca y el interior (%d ms)" % (Time.get_ticks_msec() - t0),
		cv._bocas.has(c["id"]) and cv._interiores.has(c["id"]))
	if not cv._interiores.has(c["id"]):
		quit(1)
		return
	var e: Dictionary = cv._interiores[c["id"]]
	var nodo: Node3D = e["nodo"]
	var piezas := 0
	var cuerpos := 0
	for n in nodo.get_children():
		if n.has_meta("pieza"):
			piezas += 1
	for sb in nodo.find_children("*", "StaticBody3D", true, false):
		cuerpos += 1
	_comprueba("el interior tiene sus %d piezas" % piezas, piezas == (c["plano"]["piezas"] as Array).size())
	_comprueba("con colisión (%d cuerpos)" % cuerpos, cuerpos >= piezas)
	# donde dice el servidor
	var ent_cli := nodo.to_global(Vector3(0, 0.2, -3.0))
	var d_ent := ent_cli.distance_to(_v(m["entrada"]))
	_comprueba("la entrada del interior cae donde dice el servidor (%.3f m)" % d_ent, d_ent < 0.2)
	var tolmo: Node3D = e["tolmo"]
	var d_tm := tolmo.global_position.distance_to(_v(m["tolmo"]))
	_comprueba("el tolmo, en su nido (%.3f m)" % d_tm, d_tm < 0.2)
	var d_cf := (e["cofre"] as Node3D).global_position.distance_to(_v(m["cofre"]))
	_comprueba("el cofre, en su estrado (%.3f m)" % d_cf, d_cf < 0.2)
	var boca: Node3D = cv._bocas[c["id"]]["nodo"]
	var d_umb := boca.to_global(cv._umbral(c) - Vector3(0, 1.0, 0)).distance_to(_v(m["umbral"]))
	_comprueba("el umbral de la boca, donde dice el servidor (%.3f m)" % d_umb, d_umb < 0.2)
	# dentro y fuera
	_comprueba("contiene(): la entrada del interior está dentro", cv.contiene(_v(m["entrada"])))
	_comprueba("contiene(): el centro de la guarida está dentro", cv.contiene(_v(m["centro"]) + _v(m["centro"]).normalized()))
	_comprueba("contiene(): delante de la boca, fuera", not cv.contiene(_v(m["fuera"])))
	_comprueba("contiene(): 300 m por encima del interior, fuera", not cv.contiene(_v(m["centro"]) * (1.0 + 300.0 / _v(m["centro"]).length())))
	# el suelo de la guarida es sólido
	await physics_frame
	await physics_frame
	var esp := planeta.get_world_3d().direct_space_state
	var arriba := _v(m["centro"]).normalized()
	var q := PhysicsRayQueryParameters3D.create(_v(m["centro"]) + arriba * 4.0, _v(m["centro"]) - arriba * 4.0)
	var hit := esp.intersect_ray(q)
	_comprueba("el suelo de la guarida para un rayo hacia abajo", not hit.is_empty())
	var q2 := PhysicsRayQueryParameters3D.create(_v(m["centro"]) + arriba * 2.0, _v(m["centro"]) + arriba * 60.0)
	var hit2 := esp.intersect_ray(q2)
	_comprueba("y tiene techo (a %.1f m)" % ((hit2["position"] - _v(m["centro"])).length() if not hit2.is_empty() else -1.0), not hit2.is_empty())
	# el tolmo: animación y correctora
	tolmo.pon_estado({"x": c["guarida"]["tolmo"]["x"], "y": c["guarida"]["tolmo"]["y"], "z": c["guarida"]["tolmo"]["z"],
		"yaw": 0.0, "estado": "lanza", "anim": "lanzar", "t": 1.6, "salud": 100, "max": 100})
	_comprueba("el tolmo pone la animación del servidor", tolmo.anim == "lanzar" and tolmo.ap.is_playing())
	_comprueba("  desde su segundo (%.2f)" % tolmo.ap.current_animation_position, absf(tolmo.ap.current_animation_position - 1.6) < 0.1)
	tolmo._process(0.016)
	var bs: float = tolmo._cuerpo.get_blend_shape_value(0) if tolmo._cuerpo else -1.0
	_comprueba("  y enciende la correctora del pecho al cargar (%.2f)" % bs, bs > 0.5)
	tolmo.pon_estado({"estado": "dormido", "anim": "dormido", "t": 0.0, "x": 0, "y": 0, "z": 0, "yaw": 0})
	tolmo._process(0.016)
	_comprueba("  y la apaga dormido", tolmo._cuerpo.get_blend_shape_value(0) < 0.01)
	# el cofre
	cv._al_estado({"cuevaId": c["id"], "tolmo": {"estado": "muerto", "anim": "muerte", "t": 0}, "cofre": {"abierto": true}})
	await create_timer(1.2).timeout
	_comprueba("abierto, la tapa gira en la bisagra (%.0f°)" % rad_to_deg((e["bisagra"] as Node3D).rotation.x),
		(e["bisagra"] as Node3D).rotation.x > deg_to_rad(80))
	# la luz bajo techo
	cam.global_position = _v(m["centro"]) + arriba * 2.0
	await create_timer(0.8).timeout
	_comprueba("dentro, LuzSitio.bajo_techo sube a 1 (%.2f)" % CUEVAS.bajo_techo, CUEVAS.bajo_techo > 0.95)
	cam.global_position = _v(m["fuera"]) + arriba * 2.0
	await create_timer(0.8).timeout
	_comprueba("fuera, vuelve a 0 (%.2f)" % CUEVAS.bajo_techo, CUEVAS.bajo_techo < 0.05)
	# para ArmaSuperficie
	_comprueba("ofrece su marco a ArmaSuperficie", cv.nodo_de("cueva:" + str(c["id"])) == nodo and cv.nodo_de("base_x") == null)
	print("FIN cueva_logica: %d fallos" % _fallos)
	quit(0 if _fallos == 0 else 1)
