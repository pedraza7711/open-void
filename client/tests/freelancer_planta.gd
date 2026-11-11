extends SceneTree

# Planta y alzado del interior de la Freelancer MAX, con cuadricula de 1 m
# (lineas gruesas cada 5), para sacar coordenadas del modelo:
#
#     "E:/godot naves/Godot_v4.7.2-stable_win64.exe" \
#         --path "E:/naves mmo/client" --script tests/freelancer_planta.gd
#
# Coordenadas del .glb (morro en -Z). Fotos en user://freelancer.

const SALIDA := "user://freelancer"
const MODELO := "res://assets/naves/freelancer_max.glb"

var _cam: Camera3D
var _paso := 0
var _nave: Node3D


func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute(SALIDA)
	get_root().size = Vector2i(1600, 1000)
	var mundo := Node3D.new()
	get_root().add_child(mundo)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.05, 0.05, 0.07)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(1, 1, 1)
	env.ambient_light_energy = 1.2
	var we := WorldEnvironment.new()
	we.environment = env
	mundo.add_child(we)
	var sol := DirectionalLight3D.new()
	mundo.add_child(sol)
	sol.rotation_degrees = Vector3(-60, 30, 0)

	_nave = load(MODELO).instantiate()
	mundo.add_child(_nave)
	# Solo el interior y las piezas moviles de dentro.
	for n in ["Freelancer_Exterior", "Freelancer_Cristales"]:
		var m := _nave.get_node_or_null(n)
		if m:
			m.visible = false
	for c in _nave.get_children():
		if str(c.name).begins_with("Tren_"):
			c.visible = false

	# Cuadricula en el suelo de la nave y un poco por encima de todo.
	var lineas := ImmediateMesh.new()
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.vertex_color_use_as_albedo = true
	mat.no_depth_test = true
	lineas.surface_begin(Mesh.PRIMITIVE_LINES, mat)
	for i in range(-20, 21):
		var c := Color(1, 0.2, 0.2) if i % 5 == 0 else Color(0.5, 0.5, 0.5, 0.6)
		if i == 0:
			c = Color(0.2, 1, 0.2)
		lineas.surface_set_color(c)
		lineas.surface_add_vertex(Vector3(i, 12, -20))
		lineas.surface_add_vertex(Vector3(i, 12, 20))
		lineas.surface_set_color(c)
		lineas.surface_add_vertex(Vector3(-20, 12, i))
		lineas.surface_add_vertex(Vector3(20, 12, i))
		# Y en el plano lateral x = 12 (para el alzado): horizontales cada metro.
		lineas.surface_set_color(c)
		lineas.surface_add_vertex(Vector3(12, i, -20))
		lineas.surface_add_vertex(Vector3(12, i, 20))
		lineas.surface_set_color(c)
		lineas.surface_add_vertex(Vector3(12, -20, i))
		lineas.surface_add_vertex(Vector3(12, 20, i))
	lineas.surface_end()
	var mi := MeshInstance3D.new()
	mi.mesh = lineas
	mundo.add_child(mi)

	_cam = Camera3D.new()
	_cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	_cam.size = 40.0
	mundo.add_child(_cam)


func _process(_d: float) -> bool:
	_paso += 1
	if _paso == 2:
		# Planta: desde arriba, -Z (el morro) hacia arriba de la imagen.
		_cam.look_at_from_position(Vector3(0, 30, 0), Vector3(0, 0, 0), Vector3(0, 0, -1))
	elif _paso == 5:
		_foto("planta")
		# Alzado: desde +X mirando a -X, el morro a la izquierda.
		_cam.size = 40.0
		_cam.look_at_from_position(Vector3(30, 4, 0), Vector3(0, 4, 0), Vector3.UP)
	elif _paso == 8:
		_foto("alzado")
		# Desde el pasillo, mirando a la cabina (coordenadas del .glb).
		_cam.projection = Camera3D.PROJECTION_PERSPECTIVE
		_cam.fov = 70.0
		_cam.near = 0.05
		_cam.look_at_from_position(Vector3(0.3, 3.9, -7.0), Vector3(0, 3.4, -12.0), Vector3.UP)
	elif _paso == 11:
		_foto("pasillo_a_cabina")
		quit(0)
	return false


func _foto(nombre: String) -> void:
	get_root().get_texture().get_image().save_png("%s/%s.png" % [SALIDA, nombre])
	print("foto ", nombre)
