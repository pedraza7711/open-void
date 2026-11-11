extends SceneTree

# Caminar alrededor de la Freelancer posada (ShipController, "COLISION POR
# FUERA"): el piloto a pie choca con el casco en vez de atravesarlo, sube
# la rampa hasta el umbral y ahi se para, y con la nave volando no hay
# nada que le pare.
#
#     "E:/godot naves/Godot_v4.7.2-stable_win64.exe" --headless \
#         --path "E:/naves mmo/client" --script tests/freelancer_por_fuera.gd

var fallos := 0
var _nave: Node3D
var _piloto: CharacterBody3D


func comprueba(n: String, c: bool, d := "") -> void:
	if not c:
		fallos += 1
	print("  ", "OK  " if c else "MAL ", " ", n, "   ", d)


func _initialize() -> void:
	OS.set_environment("NAVES_SERVIDOR", "ws://127.0.0.1:1")
	_ejecuta.call_deferred()


func _ejecuta() -> void:
	# Suelo: la nave flota 3 sobre el (LANDING_CLEARANCE) con el tren fuera.
	var suelo := StaticBody3D.new()
	var col := CollisionShape3D.new()
	var caja := BoxShape3D.new()
	caja.size = Vector3(400, 1, 400)
	col.shape = caja
	suelo.add_child(col)
	get_root().add_child(suelo)
	suelo.position = Vector3(0, -3.5, 0)

	_nave = (load("res://scenes/Ship.tscn") as PackedScene).instantiate()
	get_root().add_child(_nave)
	_nave.setup("p1", "Piloto", true, {"id": "p1", "name": "Piloto", "entityType": "ship", "isNPC": false,
		"x": 0.0, "y": 0.0, "z": 0.0, "speed": 0.0, "shield": 100.0, "armor": 100.0, "hull": 100.0,
		"isInAtmosphere": true, "isLanded": true, "isOnFoot": true, "altitude": 0})
	# Como llega del servidor.
	_nave.update_server_state({"isLanded": true, "isOnFoot": true, "isInAtmosphere": true})
	_nave.is_landed = true
	# Que acaben de bajar el tren y la rampa.
	for i in 400:
		await physics_frame
	comprueba("hay colision del casco", _nave._cuerpos_casco.size() >= 7, "%d cuerpos" % _nave._cuerpos_casco.size())
	comprueba("posada: solida", _nave._casco_solido)

	_piloto = load("res://scripts/PilotFPSController.gd").new()
	get_root().add_child(_piloto)
	_piloto.set_planet_context(null)
	_piloto.usar_mando = true
	await process_frame
	comprueba("el piloto mira la capa del casco", _piloto.collision_mask & 16 != 0)

	# 1) Contra el costado del fuselaje, por babor (la nave va a +Z; su
	# costado a x ~ -4,4 en el centro).
	var llega := await _camina(Vector3(-14.0, -2.9, 2.0), Vector3(0.0, -2.9, 2.0), 6.0)
	comprueba("contra el costado: se para fuera", llega.x < -3.5, "llega a x %.2f" % llega.x)
	# 2) De frente contra la gondola del ala (y su pata del tren), a x -9,4.
	llega = await _camina(Vector3(-9.4, -2.9, 30.0), Vector3(-9.4, -2.9, -10.0), 8.0)
	comprueba("contra la gondola del ala: se para", llega.z > -0.5, "llega a z %.2f" % llega.z)
	# 3) Rampa arriba, por detras: sube y se para en el umbral.
	llega = await _camina(Vector3(0.0, -2.9, -30.0), Vector3(0.0, -2.9, 10.0), 10.0)
	var sube := llega.y > -2.2
	comprueba("sube por la rampa", sube, "y %.2f" % llega.y)
	comprueba("y se para en el umbral, sin meterse en el casco", llega.z < -16.5 and llega.z > -20.0, "z %.2f" % llega.z)

	# 4) Volando: sin colision.
	_nave.is_landed = false
	await physics_frame
	await physics_frame
	comprueba("volando: no es solida", not _nave._casco_solido)
	llega = await _camina(Vector3(-14.0, -2.9, 2.0), Vector3(0.0, -2.9, 2.0), 4.0)
	comprueba("  y se atraviesa", llega.x > -1.0, "llega a x %.2f" % llega.x)
	print("")
	print("TODO CORRECTO" if fallos == 0 else "%d FALLO(S)" % fallos)
	quit(0 if fallos == 0 else 1)


# Planta al piloto en `desde`, le hace andar hacia `hacia` `seg` segundos y
# devuelve donde acaba.
func _camina(desde: Vector3, hacia: Vector3, seg: float) -> Vector3:
	_piloto.velocity = Vector3.ZERO
	_piloto.setup_orientation(Vector3.UP, desde, Vector3(hacia.x, desde.y, hacia.z))
	_piloto.mando = Vector2(0.0, -1.0)
	var t := 0.0
	while t < seg:
		await physics_frame
		t += 1.0 / 60.0
		if _piloto.global_position.distance_to(hacia) < 0.5:
			break
	_piloto.mando = Vector2.ZERO
	return _piloto.global_position
