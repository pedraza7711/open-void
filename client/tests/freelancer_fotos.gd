extends SceneTree

# Fotos de la Freelancer MAX montada en Ship.tscn:
#
#     "E:/godot naves/Godot_v4.7.2-stable_win64.exe" \
#         --path "E:/naves mmo/client" --script tests/freelancer_fotos.gd
#
# Salen en user://freelancer:
#   10_vuelo        en vuelo: tren recogido, penachos encendidos
#   11_posada       posada sobre una losa, tren fuera y rampa bajada
#   12_rampa        desde detras, a ras de suelo, mirando la rampa
#   20_cabina       desde el ojo del piloto (ShipController.OJO_FREELANCER)
#   21_cabina_lado  el mismo ojo, mirando a la izquierda

const ESCENA := "res://scenes/Ship.tscn"
const SALIDA := "user://freelancer"

var _nave: Node3D
var _suelo: MeshInstance3D
var _cam: Camera3D
var _paso := 0
var _t := 0.0


func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute(SALIDA)
	get_root().size = Vector2i(1280, 720)
	var mundo := Node3D.new()
	get_root().add_child(mundo)
	var sol := DirectionalLight3D.new()
	sol.light_energy = 2.2
	sol.shadow_enabled = true
	sol.directional_shadow_max_distance = 300.0
	mundo.add_child(sol)
	sol.rotation_degrees = Vector3(-40, 150, 0)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.45, 0.6, 0.78)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.62, 0.68, 0.78)
	env.ambient_light_energy = 0.9
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var we := WorldEnvironment.new()
	we.environment = env
	mundo.add_child(we)

	var suelo := MeshInstance3D.new()
	var plano := PlaneMesh.new()
	plano.size = Vector2(400, 400)
	suelo.mesh = plano
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.35, 0.37, 0.34)
	suelo.material_override = mat
	suelo.position.y = -3.0     # LANDING_CLEARANCE: la nave posada flota 3 sobre el suelo
	suelo.visible = false
	_suelo = suelo
	mundo.add_child(suelo)

	_cam = Camera3D.new()
	_cam.fov = 55.0
	_cam.far = 5000.0
	mundo.add_child(_cam)
	_cam.current = true


func _datos(extra: Dictionary) -> Dictionary:
	var d := {"id": "p1", "name": "Piloto", "entityType": "ship", "isNPC": false,
		"x": 0.0, "y": 0.0, "z": 0.0, "speed": 0.0, "isInAtmosphere": false,
		"isLanded": false, "altitude": 0}
	for k in extra:
		d[k] = extra[k]
	return d


func _process(delta: float) -> bool:
	_t += delta
	match _paso:
		0:
			_nave = (load(ESCENA) as PackedScene).instantiate()
			get_root().add_child(_nave)
			_nave.setup("p1", "Piloto", true, _datos({}))
			_nave.update_server_state(_datos({"speed": 180.0}))
			_cam.look_at_from_position(Vector3(-48, 22, -52), Vector3(0, 0, 0))
			_siguiente()
		1:
			if _t > 0.6:
				_foto("10_vuelo")
				_suelo.visible = true
				_nave.update_server_state(_datos({"isLanded": true, "isOnFoot": true, "isInAtmosphere": true}))
				_siguiente()
		2:
			if _t > 3.5:
				_cam.look_at_from_position(Vector3(46, 14, -30), Vector3(0, -1, -4))
				_siguiente()
		3:
			if _t > 0.2:
				_foto("11_posada")
				_cam.look_at_from_position(Vector3(6, -1.2, -42), Vector3(0, 0, -10))
				_siguiente()
		4:
			if _t > 0.2:
				_foto("12_rampa")
				var ojo: Vector3 = _nave.visual_pivot.global_transform * _nave.ojo_cabina
				var ade: Vector3 = _nave.visual_pivot.global_transform.basis.z
				_cam.fov = 75.0
				_cam.near = 0.05
				_cam.look_at_from_position(ojo, ojo + ade * 10.0 + Vector3(0, -1.5, 0))
				_siguiente()
		5:
			if _t > 0.2:
				_foto("20_cabina")
				var ojo: Vector3 = _nave.visual_pivot.global_transform * _nave.ojo_cabina
				var izq: Vector3 = _nave.visual_pivot.global_transform.basis.x
				_cam.look_at_from_position(ojo, ojo + izq * 10.0 + _nave.visual_pivot.global_transform.basis.z * 4.0)
				_siguiente()
		6:
			if _t > 0.2:
				_foto("21_cabina_lado")
				quit(0)
	return false


func _siguiente() -> void:
	_paso += 1
	_t = 0.0


func _foto(nombre: String) -> void:
	get_root().get_texture().get_image().save_png("%s/%s.png" % [SALIDA, nombre])
	print("foto ", nombre)
