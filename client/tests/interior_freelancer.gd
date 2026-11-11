extends SceneTree

# El interior de la Freelancer MAX (la nave del explorador desde el
# 25/9/2026), por el camino REAL del juego: HangarInterior.setup() ->
# _monta_interior(), con la nave lejos del origen y la vertical inclinada.
#
#     "E:/godot naves/Godot_v4.7.2-stable_win64.exe" --headless --path "E:/naves mmo/client" \
#         --script tests/interior_freelancer.gd
#
# Comprueba:
#   - que entra por la rampa: la copia que se ve coincide con la nave de
#     verdad (el umbral de la rampa, a 17,3 m por detras del centro)
#   - que se camina de la rampa a la cabina -subiendo el escalon de 0,8 del
#     pasillo- y se vuelve, sin saltos, rescates ni salirse del casco
#   - que cada taquilla y cada cajon se abre y se cierra con [E]
#   - y que se sale y la camara vuelve al piloto

const POS_LEJOS := Vector3(-24404.9, -6789.72, -15253.54)
const ARRIBA_REAL := Vector3(0.762703, 0.001528, 0.646746)
const FOTOGRAMAS := 3600

var _script_nave: GDScript
var fallos := 0


func comprueba(nombre: String, cond: bool, detalle := "") -> void:
	if cond:
		print("  OK   ", nombre, "   ", detalle)
	else:
		print("  MAL  ", nombre, "   ", detalle)
		fallos += 1


func _initialize() -> void:
	OS.set_environment("NAVES_SERVIDOR", "ws://127.0.0.1:1")
	_ejecuta.call_deferred()


func nave_falsa() -> Node3D:
	_script_nave = GDScript.new()
	_script_nave.source_code = """
extends Node3D
var ship_model: String = "scout"
var is_landed: bool = true
var taking_off: bool = false
var guardada: bool = false
var arriba_servidor: Vector3 = Vector3.ZERO
"""
	_script_nave.reload()
	var n := Node3D.new()
	n.set_script(_script_nave)
	n.name = "NaveDeMentira"
	n.arriba_servidor = ARRIBA_REAL.normalized()
	return n


func _base(arriba: Vector3) -> Basis:
	var eje_y := arriba.normalized()
	var bruto := Vector3.RIGHT if absf(eje_y.dot(Vector3.RIGHT)) < 0.9 else Vector3.FORWARD
	var eje_x := (bruto - eje_y * bruto.dot(eje_y)).normalized()
	var eje_z := eje_x.cross(eje_y).normalized()
	return Basis(eje_x, eje_y, eje_z)


func _ejecuta() -> void:
	var mundo := Node3D.new()
	get_root().add_child(mundo)
	var nave := nave_falsa()
	mundo.add_child(nave)
	await process_frame
	nave.global_transform = Transform3D(_base(ARRIBA_REAL), POS_LEJOS)

	var hangar: Node3D = load("res://scripts/HangarInterior.gd").new()
	hangar.setup("Prueba", nave, null, true)
	mundo.add_child(hangar)
	await process_frame
	await process_frame

	print("--- Entrar ---")
	# El desembarco en campo abierto entra al interior el solo si la nave lo
	# tiene; si no, se entra como el jugador, por la escotilla.
	if not hangar._dentro_de_nave:
		hangar._entra_a_nave(nave)
		await process_frame
	comprueba("entra al interior", hangar._dentro_de_nave and is_instance_valid(hangar._nave_interior))
	if not hangar._dentro_de_nave:
		_fin()
		return
	var interior: Node3D = hangar._nave_interior
	var piloto: CharacterBody3D = hangar.fps_pilot
	var vista: Node3D = hangar._vista
	comprueba("hay copia visual", is_instance_valid(vista))
	# El origen de la vista es el umbral de la rampa: 17,3 detras del centro,
	# 1,63 por debajo del origen de la nave (que va posada 3 sobre el suelo).
	var umbral_esperado: Vector3 = nave.global_transform * Vector3(0.0, -1.63, -17.3)
	comprueba("la vista esta en el umbral de la rampa de la nave real",
		vista.global_position.distance_to(umbral_esperado) < 0.5,
		"a %.2f" % vista.global_position.distance_to(umbral_esperado))
	var morro_vista: Vector3 = vista.global_transform.basis.x
	comprueba("y mirando al morro", morro_vista.dot(nave.global_transform.basis.z) > 0.95,
		"%.2f" % morro_vista.dot(nave.global_transform.basis.z))
	comprueba("con los cuatro compartimentos", hangar._compartimentos.size() == 4)
	comprueba("y sus animaciones en la vista", hangar._anims_vista.size() >= 6, str(hangar._anims_vista.keys()))
	comprueba("la puerta de la cabina, corredera", hangar._correderas.size() == 1)
	var hoja: Node3D = hangar._correderas[0] if hangar._correderas.size() else null
	await process_frame
	comprueba("  y cerrada desde la rampa", hoja != null and float(hoja.get_meta("abre", -1.0)) == 0.0)
	comprueba("  cerrada, su hoja tapa el paso (colision en la copia fisica)", _cruza_puerta(interior) == "ColisionHoja",
		_cruza_puerta(interior))
	var abierta_al_pasar := false
	var hoja_estorba := false

	print("")
	print("--- De la rampa a la cabina y vuelta ---")
	# Bajarse desde los mandos deja al piloto de pie junto al asiento (ver
	# HangarInterior._ponte_junto_al_asiento): el recorrido empieza en la
	# rampa, como si hubiera entrado desde fuera.
	hangar._levantandose = -1.0
	piloto.set_physics_process(true)
	piloto.setup_orientation(interior.global_transform.basis.y, interior.punto_entrada(), interior.mira_entrada())
	await process_frame
	piloto.usar_mando = true
	piloto.mando = Vector2(0.0, -1.0)
	var prev: Vector3 = interior.to_local(piloto.global_position)
	var peor := 0.0
	var incidentes := 0
	var fuera := 0
	var x_max := -1e9
	var x_min := 1e9
	var y_max := -1e9
	var volviendo := false
	for f in range(FOTOGRAMAS):
		await process_frame
		var local: Vector3 = interior.to_local(piloto.global_position)
		var salto := local.distance_to(prev) if f > 30 else 0.0
		# El escalon del pasillo se sube de un golpe (es lo que hace un
		# CharacterBody3D con una capsula): hasta 0,3 no es un incidente.
		if salto > 0.3:
			incidentes += 1
			if incidentes <= 5:
				print("    f%d salto %.3f m  %s -> %s" % [f, salto, prev, local])
		peor = maxf(peor, salto)
		prev = local
		x_max = maxf(x_max, local.x)
		x_min = minf(x_min, local.x)
		y_max = maxf(y_max, local.y)
		if local.y < -1.0 or absf(local.z) > 4.2 or local.x < -1.0 or local.x > 35.0:
			fuera += 1
		# Por el centro, corrigiendo la deriva lateral.
		# +z del interior es la derecha del que mira al morro (+x).
		piloto.mando.x = clampf(-local.z * 0.8, -0.6, 0.6) * (1.0 if not volviendo else -1.0)
		if hoja and local.x > 25.8 and local.x < 27.0 and float(hoja.get_meta("abre", 0.0)) > 0.99:
			abierta_al_pasar = true
			if _cruza_puerta(interior) == "ColisionHoja":
				hoja_estorba = true
		if f == 1500:
			print("    (diag) en %s, choques:%s" % [local, piloto._describe_colisiones()])
		if not volviendo and local.x > 29.8:
			volviendo = true
			piloto.mando.y = 1.0
		elif volviendo and local.x < 1.5:
			break
	piloto.mando = Vector2.ZERO
	print("    recorrido x %.2f .. %.2f, y hasta %.2f, peor paso %.3f m" % [x_min, x_max, y_max, peor])
	comprueba("llega a la cabina", x_max > 29.5, "x max %.2f" % x_max)
	comprueba("subiendo al piso del pasillo", y_max > 0.7, "y max %.2f" % y_max)
	comprueba("y vuelve a la rampa", x_min < 2.0 and volviendo)
	comprueba("sin saltos", incidentes == 0, "%d" % incidentes)
	comprueba("sin salirse del casco", fuera == 0, "%d" % fuera)
	comprueba("la puerta de la cabina se abre sola al pasar", abierta_al_pasar)
	comprueba("  y abierta no estorba", not hoja_estorba)
	for k in range(30):
		await process_frame
	comprueba("  y se cierra al volver a la bodega", hoja != null and float(hoja.get_meta("abre", -1.0)) == 0.0)

	print("")
	print("--- Taquillas y cajones ---")
	for i in hangar._compartimentos.size():
		var c: Dictionary = hangar._compartimentos[i]
		var donde: Vector3 = c["donde"]
		piloto.velocity = Vector3.ZERO
		# De pie delante, un poco hacia el pasillo: justo en `donde` la capsula
		# se mete en el asiento de la cabina, y hacia que lado la saca la
		# fisica depende de como se horneo la colision.
		piloto.global_position = interior.to_global(donde + Vector3(0.35, 0.1, -signf(donde.z) * 0.25))
		for k in range(10):
			await process_frame
		hangar._busca_compartimento()
		comprueba("junto a %s se ofrece" % c["nombre"], hangar._compartimento_cerca == i,
			"cerca=%d" % hangar._compartimento_cerca)
		var ap: AnimationPlayer = hangar._anims_vista.get(c["anim"])
		hangar._on_pilot_interact()
		for k in range(260):
			await process_frame
		var largo := ap.get_animation(c["anim"]).length if ap else 0.0
		comprueba("  [E] lo abre", ap != null and ap.current_animation_position > largo * 0.95,
			"%.2f de %.2f" % [ap.current_animation_position if ap else -1.0, largo])
		hangar._on_pilot_interact()
		for k in range(260):
			await process_frame
		comprueba("  otra vez [E] lo cierra", ap != null and ap.current_animation_position < largo * 0.05)

	print("")
	print("--- Salir ---")
	hangar._sale_de_nave()
	await process_frame
	comprueba("fuera de la nave", not hangar._dentro_de_nave)
	comprueba("la camara vuelve al piloto", hangar.get_viewport().get_camera_3d() == piloto.camera)
	_fin()


# Lo que corta un rayo por el hueco de la puerta de la cabina (x 26,5 del
# interior, a 1,6 m del suelo del pasillo), en la copia fisica.
func _cruza_puerta(interior: Node3D) -> String:
	var q := PhysicsRayQueryParameters3D.create(interior.to_global(Vector3(25.9, 2.0, 0.0)),
		interior.to_global(Vector3(27.1, 2.0, 0.0)), 8)
	var r := interior.get_world_3d().direct_space_state.intersect_ray(q)
	return str((r["collider"] as Node).name) if not r.is_empty() else ""


func _fin() -> void:
	print("")
	print("TODO CORRECTO" if fallos == 0 else "%d FALLO(S)" % fallos)
	quit(0 if fallos == 0 else 1)
