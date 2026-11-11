extends SceneTree

# La CAMARA DE ATERRIZAJE (CamaraAterrizaje.gd) y su pagina CAMARA de la MFD
# del piloto (MFDLienzo._camara): la Freelancer bajando sobre una plataforma
# con una H, algo desplazada y con deriva, y la pantalla tal cual se pinta.
#
#     "E:/godot naves/Godot_v4.7.2-stable_win64.exe" \
#         --path "E:/naves mmo/client" --script tests/camara_aterrizaje_fotos.gd
#
# Salen en user://camara_aterrizaje (con ventana: hace falta GPU):
#   01_deriva    a 25 m, bajando 2 m/s y derivando a la derecha y adelante
#   02_centrada  a 8 m, bajando 1 m/s sin deriva y sobre la H
#   03_fuera     de lado, para ver donde va la camara bajo la panza
# NOCHE=1: sin sol y casi sin luz ambiente (para ver el foco ventral).

const MODELO := "res://assets/naves/freelancer_max.glb"
const CAMARA := preload("res://scripts/CamaraAterrizaje.gd")
const MFD := preload("res://scripts/MFDLienzo.gd")
const SALIDA := "user://camara_aterrizaje"

var _nave: Node3D
var _ca
var _mfd
var _vp: SubViewport
var _cam_fuera: Camera3D
var _paso := 0
var _t := 0.0

# [nombre, altura, vel (x derecha, y, -z morro), desplazamiento sobre la H, foto de fuera]
var _tomas := [
	["01_deriva", 25.0, Vector3(1.2, -2.0, -0.8), Vector3(-2.5, 0.0, 3.0), false],
	["02_centrada", 8.0, Vector3(0.0, -1.0, 0.0), Vector3(0.0, 0.0, 0.0), false],
	["03_fuera", 8.0, Vector3(0.0, -1.0, 0.0), Vector3(0.0, 0.0, 0.0), true],
]


func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute(SALIDA)
	get_root().size = Vector2i(1024, 600)
	var mundo := Node3D.new()
	get_root().add_child(mundo)
	var sol := DirectionalLight3D.new()
	sol.light_energy = 1.4
	sol.shadow_enabled = true
	mundo.add_child(sol)
	sol.rotation_degrees = Vector3(-60, 25, 0)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.45, 0.6, 0.78)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.7, 0.72, 0.78)
	env.ambient_light_energy = 0.7
	if OS.get_environment("NOCHE") == "1":
		sol.light_energy = 0.0
		env.background_color = Color(0.01, 0.012, 0.02)
		env.ambient_light_energy = 0.04
	var we := WorldEnvironment.new()
	we.environment = env
	mundo.add_child(we)

	# El suelo, la plataforma y su H.
	_caja(mundo, Vector3(400, 0.2, 400), Vector3(0, -0.1, 0), Color(0.55, 0.45, 0.32))
	_caja(mundo, Vector3(24, 0.1, 24), Vector3(0, 0.05, 0), Color(0.22, 0.23, 0.25))
	for x in [-3.0, 3.0]:
		_caja(mundo, Vector3(1.2, 0.05, 9.0), Vector3(x, 0.12, 0), Color(0.95, 0.85, 0.2))
	_caja(mundo, Vector3(6.0, 0.05, 1.2), Vector3(0, 0.12, 0), Color(0.95, 0.85, 0.2))
	# Un poste delante del morro (-Z) y otro azul a la derecha del piloto
	# (+X): en la imagen, el rojo arriba y el azul a la derecha.
	_caja(mundo, Vector3(1.0, 3.0, 1.0), Vector3(0, 1.5, -11.0), Color(0.8, 0.2, 0.2))
	_caja(mundo, Vector3(1.0, 3.0, 1.0), Vector3(11.0, 1.5, 0), Color(0.2, 0.35, 0.9))

	_nave = Node3D.new()
	mundo.add_child(_nave)
	var modelo: Node3D = (load(MODELO) as PackedScene).instantiate()
	_nave.add_child(modelo)
	_ca = CAMARA.new()
	modelo.add_child(_ca)
	_ca.monta(modelo)

	_vp = SubViewport.new()
	_vp.size = Vector2i(1024, 600)
	_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	mundo.add_child(_vp)
	_mfd = MFD.new()
	_mfd.modo = "piloto"
	_mfd.size = Vector2(1024, 600)
	_vp.add_child(_mfd)
	_mfd.pagina = _mfd.paginas().find("CÁMARA")

	var lienzo := TextureRect.new()
	lienzo.texture = _vp.get_texture()
	lienzo.size = Vector2(1024, 600)
	get_root().add_child(lienzo)

	_cam_fuera = Camera3D.new()
	_cam_fuera.fov = 50.0
	mundo.add_child(_cam_fuera)


func _caja(padre: Node3D, tam: Vector3, pos: Vector3, col: Color) -> void:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = tam
	mi.mesh = bm
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	mi.material_override = m
	mi.position = pos
	padre.add_child(mi)


func _process(delta: float) -> bool:
	if _paso >= _tomas.size():
		quit(0)
		return false
	var toma: Array = _tomas[_paso]
	if _t == 0.0:
		var fuera: bool = toma[4]
		get_root().get_child(get_root().get_child_count() - 1).visible = not fuera
		_cam_fuera.current = fuera
		if fuera:
			_cam_fuera.look_at_from_position(Vector3(16, 4, -10), Vector3(0, 4, 0))
	_t += delta
	# Quieta en su sitio; la velocidad se le da a mano (la mediria moviendose).
	var v: Vector3 = toma[2]
	_nave.position = Vector3(0.0, toma[1], 0.0) + toma[3]
	_ca.vel_local = v
	_mfd.datos = {"altura": toma[1], "posada": false, "tren": true, "vvert": v.y, "avionica": true,
		"motores": true, "motores_progreso": 1.0, "hora": "12:00"}
	_mfd.queue_redraw()
	if _t > 1.0:
		get_root().get_texture().get_image().save_png("%s/%s.png" % [SALIDA, toma[0]])
		print("foto ", toma[0], "  toma ", _ca.punto_de_toma(toma[1]))
		_paso += 1
		_t = 0.0
	return false
