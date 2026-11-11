extends SceneTree

# SENTARSE A LOS MANDOS en la Freelancer (HangarInterior, NaveInterior
# "asiento"): delante del asiento del piloto se ofrece [E]; al pulsarla el
# piloto deja de andar, la camara que se ve va del ojo de pie al del piloto
# sentado y se vuelve a los mandos. Lejos del asiento no se ofrece.
#
#     "E:/godot naves/Godot_v4.7.2-stable_win64.exe" --headless --path "E:/naves mmo/client" \
#         --script tests/freelancer_asiento.gd

var fallos := 0


func comprueba(n: String, c: bool, d := "") -> void:
	if not c:
		fallos += 1
	print("  ", "OK  " if c else "MAL ", " ", n, "   ", d)


func _initialize() -> void:
	OS.set_environment("NAVES_SERVIDOR", "ws://127.0.0.1:1")
	_e.call_deferred()


func _e() -> void:
	var mundo := Node3D.new()
	get_root().add_child(mundo)
	var guion := GDScript.new()
	guion.source_code = """
extends Node3D
var ship_model: String = "scout"
var is_landed: bool = true
var taking_off: bool = false
var guardada: bool = false
var arriba_servidor: Vector3 = Vector3.UP
"""
	guion.reload()
	var nave := Node3D.new()
	nave.set_script(guion)
	mundo.add_child(nave)
	nave.global_position = Vector3(300, 3, -200)
	await process_frame
	# Un MainManager de mentira: solo apunta que se volvio a los mandos.
	var gm := GDScript.new()
	gm.source_code = """
extends Node
var a_los_mandos := 0
func undock_from_hangar() -> void:
	a_los_mandos += 1
"""
	gm.reload()
	var main := Node.new()
	main.set_script(gm)
	mundo.add_child(main)
	var hangar: Node3D = load("res://scripts/HangarInterior.gd").new()
	hangar.setup("Prueba", nave, main, true)
	mundo.add_child(hangar)
	await process_frame
	await process_frame
	if not hangar._dentro_de_nave:
		hangar._entra_a_nave(nave)
		await process_frame
	var interior: Node3D = hangar._nave_interior
	var piloto: CharacterBody3D = hangar.fps_pilot
	comprueba("la Freelancer tiene asiento de piloto", not hangar._asiento.is_empty())
	# Bajarse desde los mandos es levantarse del asiento: de pie a su lado,
	# no en la rampa.
	var al_bajar: Vector3 = interior.to_local(piloto.global_position)
	comprueba("desde los mandos se aparece de pie junto al asiento", al_bajar.x > 28.5 and absf(al_bajar.z) < 1.5,
		str(al_bajar))
	comprueba("y la camara sube desde los ojos sentado", hangar._levantandose >= 0.0)
	var t_lev := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t_lev < 1300:
		await process_frame
	comprueba("al terminar de levantarse vuelve a andar", hangar._levantandose < 0.0 and piloto.is_physics_processing())
	piloto.setup_orientation(interior.global_transform.basis.y, interior.to_global(Vector3(3.0, 0.1, 0.0)),
		interior.to_global(Vector3(10.0, 0.1, 0.0)))
	for i in 10:
		await process_frame
	comprueba("en la bodega no se ofrece sentarse", not hangar._asiento_cerca)

	var donde: Vector3 = hangar._asiento["donde"]
	piloto.setup_orientation(interior.global_transform.basis.y, interior.to_global(donde + Vector3(0, 0.1, 0)),
		interior.to_global(donde + Vector3(3, 0.1, 0)))
	for i in 10:
		await process_frame
	comprueba("delante del asiento se ofrece", hangar._asiento_cerca, "piloto en %s" % interior.to_local(piloto.global_position))
	comprueba("con su cartel", str(hangar.prompt_label.text).contains("SENTARTE"), hangar.prompt_label.text)
	var antes: Vector3 = hangar._camara_real.global_position
	hangar._on_pilot_interact()
	comprueba("[E] empieza a sentarse", hangar._sentandose >= 0.0)
	for i in 20:
		await process_frame
	var ojo: Vector3 = hangar._ojo_sentado().origin
	var medio: Vector3 = hangar._camara_real.global_position
	comprueba("a medias, la camara va del ojo de pie hacia el asiento",
		medio.distance_to(ojo) < antes.distance_to(ojo) and medio.distance_to(ojo) > 0.05,
		"%.2f -> %.2f m del ojo sentado" % [antes.distance_to(ojo), medio.distance_to(ojo)])
	comprueba("el ojo sentado mira al morro", (-hangar._ojo_sentado().basis.z).dot(nave.global_transform.basis.z) > 0.95
		or (-hangar._ojo_sentado().basis.z).dot(hangar._vista.global_transform.basis.x) > 0.95)
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 2500:
		await process_frame
		if main.a_los_mandos > 0:
			break
	comprueba("y vuelve a los mandos", main.a_los_mandos == 1 and not hangar._dentro_de_nave,
		"%d llamadas, dentro=%s" % [main.a_los_mandos, hangar._dentro_de_nave])
	print("")
	print("TODO CORRECTO" if fallos == 0 else "%d FALLO(S)" % fallos)
	quit(0 if fallos == 0 else 1)
