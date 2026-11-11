extends SceneTree

# ¿Que cuesta caminar por el interior de la Freelancer? El piloto de verdad
# (PilotFPSController) en la copia fisica (NaveInterior), andando por la
# bodega, midiendo el tiempo de cada paso de fisica. Y por partes: solo el
# move_and_slide de una capsula contra la colision horneada.
#
#     "E:/godot naves/Godot_v4.7.2-stable_win64.exe" --headless --path "E:/naves mmo/client" \
#         --script tests/rendimiento_fisica_interior.gd

func _initialize() -> void:
	OS.set_environment("NAVES_SERVIDOR", "ws://127.0.0.1:1")
	_e.call_deferred()


func _e() -> void:
	var NI = load("res://scripts/NaveInterior.gd")
	var interior: Node3D = NI.new()
	get_root().add_child(interior)
	interior.global_position = Vector3(0, 500, 0)
	var piloto: CharacterBody3D = load("res://scripts/PilotFPSController.gd").new()
	get_root().add_child(piloto)
	interior.carga("scout", piloto)
	await physics_frame
	var cuerpos := 0
	var tris := 0
	for c in interior.find_children("*", "CollisionShape3D", true, false):
		cuerpos += 1
		var sh = (c as CollisionShape3D).shape
		if sh is ConcavePolygonShape3D:
			tris += (sh as ConcavePolygonShape3D).get_faces().size() / 3
	print("colision del interior: %d formas, %d triangulos concavos" % [cuerpos, tris])

	piloto.set_planet_context(null)
	piloto.usar_mando = true
	piloto.setup_orientation(interior.global_transform.basis.y, interior.to_global(Vector3(1.5, 0.1, 0.0)),
		interior.to_global(Vector3(10.0, 0.1, 0.0)))
	for i in 30:
		await physics_frame
	var t_quieto := await _mide_fisica(90)
	piloto.mando = Vector2(0, -1)
	var t_andando := await _mide_fisica(120)
	piloto.mando = Vector2.ZERO
	print("piloto quieto:   %.2f ms por paso de fisica" % t_quieto)
	print("piloto andando:  %.2f ms por paso de fisica" % t_andando)

	# Solo el motor: una capsula que se mueve con move_and_slide y nada mas.
	var cap := CharacterBody3D.new()
	var cs := CollisionShape3D.new()
	var capsula := CapsuleShape3D.new()
	capsula.radius = 0.4
	capsula.height = 1.8
	cs.shape = capsula
	cs.position.y = 0.9
	cap.add_child(cs)
	cap.collision_mask = NI.CAPA_INTERIOR
	cap.collision_layer = 0
	get_root().add_child(cap)
	piloto.set_physics_process(false)
	piloto.collision_layer = 0
	cap.global_position = interior.to_global(Vector3(1.5, 0.1, 0.0))
	var t0 := Time.get_ticks_usec()
	for i in 200:
		cap.velocity = interior.global_transform.basis.x * 3.0 - interior.global_transform.basis.y * 2.0
		cap.move_and_slide()
	print("move_and_slide solo (sin paso de fisica): %.2f ms por llamada" % ((Time.get_ticks_usec() - t0) / 200000.0))
	quit(0)


func _mide_fisica(n: int) -> float:
	var suma := 0.0
	for i in n:
		await physics_frame
		suma += Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS)
	return suma / n * 1000.0
