extends SceneTree

# JUNTOS EN LA MISMA NAVE, EN FOTOS (con ventana)
#
#     "E:/godot naves/Godot_v4.7.2-stable_win64.exe" --path "E:/naves mmo/client" \
#         --script tests/juntos_fotos.gd
#
# La Freelancer de otro jugador, alimentada con estados del mundo como los del
# servidor, vista como la ve quien va de visita (la copia del interior de
# HangarInterior en el marco de la nave, el casco de fuera oculto) y desde
# fuera. Fotos en user://juntos:
#   01_bodega      desde la bodega: el dueño camina por el pasillo y otra visita
#                  saluda en la bodega
#   02_cabina      el dueño a los mandos, visto desde la puerta de la cabina
#   03_cabina_pulsa  y pulsando un boton de la placa
#   04_rampa       desde fuera, por la rampa: los de dentro se ven dentro

const ESCENA := "res://scenes/Ship.tscn"
const SALIDA := "user://juntos"
const NAVE_INTERIOR := preload("res://scripts/NaveInterior.gd")
const PILOTO_SENTADO := preload("res://scripts/PilotoSentado.gd")
const CABINA := preload("res://scripts/CabinaFreelancer.gd")

var fallos := 0
var _main: Node3D
var _host: Node3D
var _pas: Node3D
var _cam: Camera3D
var _vista: Node3D
var _interior: Node3D
var _script_interior: GDScript
var _suelo: MeshInstance3D


func comprueba(n: String, c: bool, d: String = "") -> void:
	if not c:
		fallos += 1
	print("  ", "OK  " if c else "MAL ", " ", n, "   ", d)


func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute(SALIDA)
	get_root().size = Vector2i(1280, 720)
	var sm := GDScript.new()
	sm.source_code = "extends Node3D\nvar active_ships := {}\nvar current_hangar_node = null\n"
	sm.reload()
	_main = Node3D.new()
	_main.set_script(sm)
	_main.name = "Main"
	get_root().add_child(_main)
	_script_interior = GDScript.new()
	_script_interior.source_code = "extends Node3D\nvar vista: Node3D = null\nvar nave: Node3D = null\nfunc vista_de(n):\n\treturn vista if n == nave else null\n"
	_script_interior.reload()
	var sol := DirectionalLight3D.new()
	sol.light_energy = 1.4
	sol.shadow_enabled = true
	_main.add_child(sol)
	sol.rotation_degrees = Vector3(-50, 30, 0)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.45, 0.6, 0.78)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.7, 0.72, 0.78)
	env.ambient_light_energy = 0.7
	var we := WorldEnvironment.new()
	we.environment = env
	_main.add_child(we)
	var suelo := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(400, 400)
	suelo.mesh = pm
	var ms := StandardMaterial3D.new()
	ms.albedo_color = Color(0.55, 0.5, 0.42)
	suelo.material_override = ms
	_main.add_child(suelo)
	_suelo = suelo
	_cam = Camera3D.new()
	_cam.fov = 72.0
	_cam.near = 0.03
	_main.add_child(_cam)
	_cam.current = true
	_arranca.call_deferred()


func _datos(id: String, extra: Dictionary) -> Dictionary:
	var d := {"id": id, "name": id, "entityType": "ship", "isNPC": false,
		"x": 0.0, "y": 0.0, "z": 0.0, "speed": 0.0, "isInAtmosphere": true,
		"isLanded": true, "altitude": 0, "shipModel": "scout", "footAtuendo": "Piloto"}
	for k in extra:
		d[k] = extra[k]
	return d


func _dura(seg: float) -> void:
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < seg * 1000.0:
		await process_frame


func _foto(nombre: String) -> void:
	await RenderingServer.frame_post_draw
	get_root().get_texture().get_image().save_png("%s/%s.png" % [SALIDA, nombre])
	print("  foto ", nombre)


# Del marco del interior al mundo.
func _m(local: Vector3) -> Vector3:
	return _host.visual_pivot.global_transform.orthonormalized() * NAVE_INTERIOR.marco_en_nave("scout") * local


func _pasos(d_host: Dictionary, d_pas: Dictionary, n: int) -> void:
	for i in n:
		_host.update_server_state(_datos("otro", d_host))
		_pas.update_server_state(d_pas)
		await _dura(0.1)


func _arranca() -> void:
	var red := get_root().get_node("NetworkManager")
	red.local_player_id = "yo"
	_host = (load(ESCENA) as PackedScene).instantiate()
	_main.add_child(_host)
	_main.active_ships["otro"] = _host
	_host.setup("otro", "Otro", false, _datos("otro", {}))
	_host.update_server_state(_datos("otro", {}))
	_pas = (load(ESCENA) as PackedScene).instantiate()
	_main.add_child(_pas)
	_main.active_ships["pasajero_1"] = _pas
	var d_pas := {"id": "pasajero_1", "name": "Visita", "entityType": "pasajero", "insideShipId": "otro",
		"dueno": "tercero", "isOnFoot": true, "footX": 7.0, "footY": 0.1, "footZ": 1.2,
		"footHeadingX": -1.0, "footHeadingY": 0.0, "footHeadingZ": -0.3, "footAtuendo": "Femenino_Piloto"}
	_pas.setup("pasajero_1", "Visita", false, d_pas)
	await _dura(1.0)
	# El suelo, a la altura de las ruedas (el casco va bajado respecto a la nave).
	var bajo := INF
	for mi in _host.visual_pivot.find_children("*", "MeshInstance3D", true, false):
		if not (mi as MeshInstance3D).visible or not (mi as MeshInstance3D).is_visible_in_tree():
			continue
		var caja: AABB = (mi as MeshInstance3D).global_transform * (mi as MeshInstance3D).get_aabb()
		bajo = minf(bajo, caja.position.y)
	_suelo.position.y = bajo if bajo < INF else -3.0
	print("  suelo a y=%.2f" % _suelo.position.y)

	# Como la ve quien va de visita: la copia del interior en su sitio y el casco de fuera oculto.
	_vista = NAVE_INTERIOR.new().crea_vista("scout")
	_main.add_child(_vista)
	_vista.global_transform = _host.visual_pivot.global_transform.orthonormalized() * NAVE_INTERIOR.marco_en_nave("scout")
	NAVE_INTERIOR.pose_vista(_vista)
	_host.visual_pivot.visible = false
	_interior = Node3D.new()
	_interior.set_script(_script_interior)
	_interior.vista = _vista
	_interior.nave = _host
	_main.add_child(_interior)
	_main.current_hangar_node = _interior
	# Su piloto sentado, en la copia (lo que hace HangarInterior._monta_piloto_espejo).
	var malla: Node3D = _vista.get_node("Malla").get_child(0)
	var esp = PILOTO_SENTADO.new()
	esp.monta(malla)
	esp.visible = false
	var consola := CABINA.placa_consola()
	var asiento := malla.find_child("Asiento", true, false) as Node3D
	consola.transform = (asiento.get_meta("base", asiento.transform) as Transform3D).affine_inverse() * consola.transform
	asiento.add_child(consola)
	_host.piloto_espejo = esp
	_host.consola_espejo = consola

	# 1) El dueño camina por el pasillo hacia la bodega; la visita, en la bodega, saluda.
	for i in 25:
		var x := 19.0 - 0.25 * i
		_host.update_server_state(_datos("otro", {"isOnFoot": true, "footInt": [x, 0.1 if x < 20.0 else 0.8, -0.4, -1.0, 0.0, 0.0]}))
		d_pas["gesto"] = ["saludar", 1 if i < 12 else 2]
		_pas.update_server_state(d_pas)
		await _dura(0.1)
	_cam.global_transform = Transform3D(Basis(), _m(Vector3(1.6, 1.75, -0.6)))
	_cam.look_at(_m(Vector3(10.0, 1.2, 0.2)), _host.visual_pivot.global_transform.basis.y)
	await _dura(0.2)
	var av: Node3D = _host.avatar_a_pie
	var avp: Node3D = _pas.avatar_a_pie
	comprueba("los dos se ven dentro, colgados de la copia del interior", av.visible and avp.visible
		and av.get_parent() == _vista and avp.get_parent() == _vista)
	await _foto("01_bodega")

	# 2) A los mandos.
	var cab := {"p": [0.4, 0.0, -0.3, 0.6, 0.0, 0.0], "m": [0.5, 0.05], "b": ["luces_cabina", 1]}
	for i in 8:
		_host.update_server_state(_datos("otro", {"isOnFoot": false, "cabina": cab}))
		_pas.update_server_state(d_pas)
		await _dura(0.1)
	comprueba("el dueño a los mandos se ve en la cabina de la copia", esp.visible and not av.visible)
	_cam.global_transform = Transform3D(Basis(), _m(Vector3(31.5, 2.85, 1.3)))
	_cam.look_at(_m(Vector3(30.75, 2.3, -0.1)), _host.visual_pivot.global_transform.basis.y)
	await _dura(0.4)
	await _foto("02_cabina")
	cab["b"] = ["luces_cabina", 2]
	cab["m"] = [-0.9, -0.35]
	_host.update_server_state(_datos("otro", {"isOnFoot": false, "cabina": cab}))
	while esp._t_pulsa < esp.PULSA_IDA + esp.PULSA_TOQUE * 0.4:
		await process_frame
	await _foto("03_cabina_pulsa")

	# 3) Desde fuera, por la rampa.
	_main.current_hangar_node = null
	_interior.queue_free()
	_vista.queue_free()
	_host.visual_pivot.visible = true
	await _pasos({"isOnFoot": true, "footInt": [4.5, 0.1, 0.6, -1.0, 0.0, 0.0]}, d_pas, 8)
	comprueba("desde fuera, colgados del casco", av.visible and av.get_parent() == _host._marco_interior
		and avp.get_parent() == _host._marco_interior)
	_cam.global_transform = Transform3D(Basis(), _m(Vector3(-3.5, 1.9, -1.6)))
	_cam.look_at(_m(Vector3(6.0, 1.0, 0.9)), _host.visual_pivot.global_transform.basis.y)
	await _dura(0.4)
	await _foto("04_rampa")

	print("")
	print("TODO CORRECTO" if fallos == 0 else "%d FALLOS" % fallos)
	quit(0 if fallos == 0 else 1)
