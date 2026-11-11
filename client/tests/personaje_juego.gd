extends SceneTree

# El personaje nuevo dentro del juego:
#
#     "E:/godot naves/Godot_v4.7.2-stable_win64.exe" \
#         --path "E:/naves mmo/client" --script tests/personaje_juego.gd
#
# Salen en user://personaje:
#   10_probador          el menu de atuendos (MenuAtuendo.gd) abierto
#   11_probador_otro     tras elegir otro atuendo de la lista
#   20_tercera_quieto    PilotFPSController en tercera persona (P), quieto
#   21_tercera_andando   el mismo, caminando con el mando de pruebas
#   22_tercera_saltando  el mismo, en el aire
#   30_hangar_andando    PilotoAPie (escala del hangar) en tercera, andando

const Menu = preload("res://scripts/MenuAtuendo.gd")
const FPS = preload("res://scripts/PilotFPSController.gd")
# PilotoAPie nombra el autoload NetworkManager: precargado desde aqui no
# compila, porque este script se compila antes de que exista.
const PILOTO := "res://scripts/PilotoAPie.gd"
const SALIDA := "user://personaje"

var _menu
var _fps
var _hangar
var _paso := 0
var _t := 0.0


func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute(SALIDA)
	get_root().size = Vector2i(1280, 720)

	var mundo := Node3D.new()
	get_root().add_child(mundo)
	var sol := DirectionalLight3D.new()
	sol.light_energy = 1.5
	sol.shadow_enabled = true
	mundo.add_child(sol)
	sol.rotation_degrees = Vector3(-45, 40, 0)
	var entorno := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.3, 0.42, 0.55)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.6, 0.65, 0.7)
	entorno.environment = env
	mundo.add_child(entorno)

	# Suelo con colision (capa 1 y la del hangar, para los dos pilotos),
	# con baldosas para que se note el avance.
	var suelo := StaticBody3D.new()
	suelo.collision_layer = 0xFFFF
	var forma := CollisionShape3D.new()
	var caja := BoxShape3D.new()
	caja.size = Vector3(200, 1, 200)
	forma.shape = caja
	forma.position.y = -0.5
	suelo.add_child(forma)
	mundo.add_child(suelo)
	for x in range(-10, 11):
		for z in range(-10, 11):
			var m := MeshInstance3D.new()
			var b := BoxMesh.new()
			b.size = Vector3(3.9, 0.02, 3.9)
			m.mesh = b
			m.position = Vector3(x * 4, 0.0, z * 4)
			var mat := StandardMaterial3D.new()
			mat.albedo_color = Color(0.32, 0.34, 0.36) if (x + z) % 2 == 0 else Color(0.42, 0.44, 0.46)
			m.material_override = mat
			mundo.add_child(m)

	_menu = Menu.new()
	get_root().add_child(_menu)


func _process(delta: float) -> bool:
	_t += delta
	match _paso:
		0:
			if _t > 0.3:
				_menu.abre()
				_siguiente()
		1:
			if _t > 1.2:
				_foto("10_probador")
				var i: int = _menu._nombres.find("Caballero_Dragon")
				_menu._lista.select(i)
				_menu._al_elegir(i)
				_menu._anima("Caminar")
				_siguiente()
		2:
			if _t > 1.0:
				_foto("11_probador_otro")
				_menu.cierra()
				_fps = FPS.new()
				get_root().add_child(_fps)
				_fps.setup_orientation(Vector3.UP, Vector3(0, 0.05, 0), Vector3(0, 0.05, -10))
				_fps.usar_mando = true
				_fps.vista.alterna()
				_siguiente()
		3:
			if _t > 1.0:
				_foto("20_tercera_quieto")
				# En este controlador adelante es -Y (como Input.get_vector).
				_fps.mando = Vector2(0, -1)
				_siguiente()
		4:
			if _t > 1.2:
				_foto("21_tercera_andando")
				_fps.saltar_mando = true
				_siguiente()
		5:
			if _t > 0.25:
				_foto("22_tercera_saltando")
				_fps.queue_free()
				_hangar = load(PILOTO).new()
				get_root().add_child(_hangar)
				_hangar.aparece(Vector3(20, 0.05, 0), Vector3.UP, Vector3(0, 0, -1))
				_hangar.usar_mando = true
				_hangar.mando = Vector2(0.0, 1.0)
				_hangar.camara.current = true
				_hangar.vista.alterna()
				_siguiente()
		6:
			if _t > 1.2:
				_foto("30_hangar_andando")
				quit(0)
	return false


func _siguiente() -> void:
	_paso += 1
	_t = 0.0


func _foto(nombre: String) -> void:
	var c := get_root().get_camera_3d()
	print(nombre, " camara=", c.get_path() if c else "NINGUNA", " pos=", c.global_position if c else Vector3.ZERO,
		" fps=", _fps.global_position if is_instance_valid(_fps) else Vector3.ZERO)
	get_root().get_texture().get_image().save_png("%s/%s.png" % [SALIDA, nombre])
	print("foto ", nombre)
