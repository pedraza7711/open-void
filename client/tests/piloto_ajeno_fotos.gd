extends SceneTree

# EL PILOTO DE OTRO JUGADOR, MOVIDO POR LA RED (con ventana)
#
#     "E:/godot naves/Godot_v4.7.2-stable_win64.exe" \
#         --path "E:/naves mmo/client" --script tests/piloto_ajeno_fotos.gd
#
# Una Freelancer AJENA (no local) en Ship.tscn, alimentada con estados del
# mundo como los que manda el servidor (campo `cabina`, server/
# piloto_visible.js): comprueba que ShipController._cabina_ajena mueve las
# palancas, gira la cabeza, sube el asiento y lanza la mano al boton. Fotos
# en user://piloto_ajeno:
#   01_quieto       sin nada: mirando al frente
#   02_mira         mirando a su izquierda y algo arriba, palancas a fondo
#   03_pulsa        pulsando LUCES CABINA, el asiento subido

const ESCENA := "res://scenes/Ship.tscn"
const SALIDA := "user://piloto_ajeno"

var fallos := 0
var _nave: Node3D
var _cam: Camera3D


func comprueba(n: String, c: bool, d: String = "") -> void:
	if not c:
		fallos += 1
	print("  ", "OK  " if c else "MAL ", " ", n, "   ", d)


func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute(SALIDA)
	get_root().size = Vector2i(1280, 720)
	var mundo := Node3D.new()
	get_root().add_child(mundo)
	var sol := DirectionalLight3D.new()
	sol.light_energy = 1.6
	mundo.add_child(sol)
	sol.rotation_degrees = Vector3(-50, 30, 0)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.45, 0.6, 0.78)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.7, 0.72, 0.78)
	env.ambient_light_energy = 0.9
	var we := WorldEnvironment.new()
	we.environment = env
	mundo.add_child(we)
	_cam = Camera3D.new()
	_cam.fov = 70.0
	_cam.near = 0.03
	mundo.add_child(_cam)
	_cam.current = true
	_arranca.call_deferred()


func _datos(extra: Dictionary) -> Dictionary:
	var d := {"id": "otro", "name": "Otro", "entityType": "ship", "isNPC": false,
		"x": 0.0, "y": 0.0, "z": 0.0, "speed": 0.0, "isInAtmosphere": false,
		"isLanded": false, "altitude": 0, "shipModel": "scout", "footAtuendo": "Piloto"}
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


# La camara en el tablero, mirando al piloto (coordenadas del .glb).
func _mira_piloto() -> void:
	var g: Transform3D = _nave.nomad_root.global_transform
	_cam.look_at_from_position(g * Vector3(0.35, 3.85, -14.95), g * Vector3(-0.05, 3.55, -13.75))


func _arranca() -> void:
	_nave = (load(ESCENA) as PackedScene).instantiate()
	get_root().add_child(_nave)
	_nave.setup("otro", "Otro", false, _datos({}))
	_nave.update_server_state(_datos({}))
	await _dura(2.0)
	var p = _nave.get("piloto_sentado")
	comprueba("la nave ajena lleva su piloto sentado", p != null and p.visible)
	if p == null:
		return _fin()
	_mira_piloto()
	await _dura(0.5)
	await _foto("01_quieto")

	# Mira a su izquierda y arriba, palancas: cabeceo arriba, alabeo, gas.
	var cab := {"p": [1.0, 0.0, 1.0, 1.0, 0.0, 0.0], "m": [0.9, 0.25], "b": ["luces_cabina", 4]}
	for i in 12:
		_nave.update_server_state(_datos({"cabina": cab}))
		await _dura(0.1)
	comprueba("la cabeza mira donde su dueño", p.cabeza.is_equal_approx(Vector2(0.9, 0.25)), str(p.cabeza))
	comprueba("las palancas se mueven con sus mandos", p._incl_der.length() > deg_to_rad(10.0),
		"%.1f grados" % rad_to_deg(p._incl_der.length()))
	comprueba("un boton de antes de verlo no se repite", not p.pulsando())
	await _foto("02_mira")

	cab = {"m": [0.0, -0.3], "a": [0.2, 0.1], "b": ["luces_cabina", 5]}
	_nave.update_server_state(_datos({"cabina": cab}))
	comprueba("un boton nuevo lanza la mano", p.pulsando())
	comprueba("  y la placa esta montada en su asiento", _nave._consola != null
		and _nave._consola.get_parent() == p.asiento)
	comprueba("el asiento sube como el suyo", p.ajuste.is_equal_approx(Vector3(0.0, 0.2, -0.1)), str(p.ajuste))
	# Con el dedo en la tecla (el contador de la mano ya corre).
	while p._t_pulsa < p.PULSA_IDA + p.PULSA_TOQUE * 0.4:
		await process_frame
	await _foto("03_pulsa")
	_fin()


func _fin() -> void:
	print("")
	print("TODO CORRECTO" if fallos == 0 else "%d FALLOS" % fallos)
	quit(0 if fallos == 0 else 1)
