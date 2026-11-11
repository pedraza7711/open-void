extends SceneTree

# Fotos del personaje a pie (AvatarPersonaje.gd):
#
#     "E:/godot naves/Godot_v4.7.2-stable_win64.exe" \
#         --path "E:/naves mmo/client" --script tests/personaje_fotos.gd
#
# Salen en user://personaje. Cinco personajes en fila, cada uno con un
# atuendo y moviendose a una velocidad distinta, para ver que carga,
# que viste y que elige bien el ciclo: quieto, caminar, correr, sprint
# y en el aire. Ademas comprueba que ningun atuendo falla al vestirse.

const Avatar = preload("res://scripts/AvatarPersonaje.gd")
const SALIDA := "user://personaje"

const FILA := [
	["Piloto", Vector3(0, 0, 0), true],
	["Contrabandista", Vector3(0, 0, -1.5), true],
	["Soldado_Republica", Vector3(0, 0, -4.2), true],
	["Cazarrecompensas", Vector3(0, 0, -7.0), true],
	["Explorador", Vector3(0, 3.0, -2.0), false],
]

var _avatares: Array = []
var _cam: Camera3D
var _t := 0.0
var _fase := 0
var _fallos := 0


func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute(SALIDA)
	get_root().size = Vector2i(1400, 700)

	var mundo := Node3D.new()
	get_root().add_child(mundo)

	var sol := DirectionalLight3D.new()
	sol.light_energy = 1.6
	sol.shadow_enabled = true
	mundo.add_child(sol)
	sol.rotation_degrees = Vector3(-40, 30, 0)
	var entorno := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.16, 0.2, 0.26)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.55, 0.6, 0.7)
	env.ambient_light_energy = 0.8
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	entorno.environment = env
	mundo.add_child(entorno)

	var suelo := MeshInstance3D.new()
	var plano := PlaneMesh.new()
	plano.size = Vector2(30, 30)
	suelo.mesh = plano
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.3, 0.32, 0.35)
	suelo.material_override = mat
	mundo.add_child(suelo)

	for i in FILA.size():
		var a = Avatar.new()
		mundo.add_child(a)
		a.position = Vector3((i - 2) * 1.3, 0.0, 0.0)
		# Frente a la camara (su frente es -Z) y de tres cuartos.
		a.rotation.y = deg_to_rad(180.0 - 25.0)
		if not a.viste(FILA[i][0]):
			print("FALLO: no se pudo vestir ", FILA[i][0])
			_fallos += 1
		_avatares.append(a)
	# Sube al que "salta".
	_avatares[4].position.y = 0.35

	_cam = Camera3D.new()
	mundo.add_child(_cam)
	_cam.look_at_from_position(Vector3(0, 1.25, 4.6), Vector3(0, 0.95, 0))
	_cam.fov = 50.0

	var todos: PackedStringArray = Avatar.atuendos()
	print("Atuendos: ", todos.size())


func _process(delta: float) -> bool:
	_t += delta
	for i in _avatares.size():
		var f = FILA[i]
		_avatares[i].mueve(f[1], f[2], false, delta)

	if _fase == 0 and _t > 1.5:
		print("Animaciones: ", _avatares[0].animador.get_animation_list())
		_foto("01_fila")
		_fase = 1
		_t = 0.0
	elif _fase == 1 and _t > 0.37:
		_foto("02_fila_despues")
		_fase = 2
		_prueba_todos()
		print("Fallos: ", _fallos)
		quit(0)
	return false


func _foto(nombre: String) -> void:
	var img := get_root().get_texture().get_image()
	img.save_png("%s/%s.png" % [SALIDA, nombre])
	print("foto ", nombre, " -> ", ProjectSettings.globalize_path(SALIDA))


# Viste los 73 atuendos uno tras otro en el mismo personaje.
func _prueba_todos() -> void:
	var a = _avatares[0]
	for nombre in Avatar.atuendos():
		if not a.viste(nombre):
			print("FALLO al vestir ", nombre)
			_fallos += 1
