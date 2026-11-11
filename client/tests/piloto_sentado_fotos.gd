extends SceneTree

# Fotos del piloto sentado en la cabina de la Freelancer (PilotoSentado.gd):
#
#     "E:/godot naves/Godot_v4.7.2-stable_win64.exe" \
#         --path "E:/naves mmo/client" --script tests/piloto_sentado_fotos.gd
#
# Salen en user://piloto_sentado (con ventana: hace falta GPU):
#   01_lado        de perfil, desde la consola lateral derecha
#   02_frente      desde el tablero, mirando al piloto
#   03_ojo         sus ojos (sin cabeza), mirando abajo y al frente
#   04_mano_der    sus ojos, mirando la mano derecha
#   05_fuera       desde fuera, por el cristal
#   06_vira        de perfil, palancas a fondo (cabeceo arriba, alabeo, gas)
#   07_ojo_vira    sus ojos con las palancas a fondo
#   16_columna     de lado y bajo: el asiento sobre su columna (tubo telescopico)
# ATUENDO=<nombre> cambia la ropa (por defecto, la de fabrica).
# AJUSTE=<y> sube el asiento con las flechas (metros; las camaras suben con el).
# TOMAS=01,16 elige las tomas.

const MODELO := "res://assets/naves/freelancer_max.glb"
const PILOTO := preload("res://scripts/PilotoSentado.gd")
const CABINA := preload("res://scripts/CabinaFreelancer.gd")
const SALIDA := "user://piloto_sentado"

var _nave: Node3D
var _piloto
var _consola: Node3D
var _cam: Camera3D
var _paso := 0
var _t := 0.0

# [nombre, desde, hacia, primera_persona, mandos]
var _tomas := [
	["01_lado", Vector3(1.35, 3.55, -13.55), Vector3(0.0, 3.25, -13.95), false, {}],
	["02_frente", Vector3(0.0, 3.75, -14.95), Vector3(0.0, 3.3, -13.75), false, {}],
	["03_ojo", Vector3(0.0, 3.9, -13.75), Vector3(0.0, 3.0, -14.45), true, {}],
	["04_mano_der", Vector3(0.0, 3.9, -13.75), Vector3(0.38, 3.25, -14.0), true, {}],
	["05_fuera", Vector3(0.6, 5.6, -19.5), Vector3(0.0, 3.6, -13.8), false, {}],
	["06_vira", Vector3(1.35, 3.55, -13.55), Vector3(0.0, 3.25, -13.95), false,
		{"cabeceo": 1.0, "alabeo": 1.0, "adelante": 1.0}],
	["07_ojo_vira", Vector3(0.0, 3.9, -13.75), Vector3(0.0, 3.0, -14.45), true,
		{"cabeceo": 1.0, "alabeo": 1.0, "adelante": 1.0}],
	# Comprobacion: en primera persona, visto de frente, no tiene cabeza.
	["08_sin_cabeza", Vector3(0.0, 3.75, -14.95), Vector3(0.0, 3.3, -13.75), true, {}],
	# Las manos de cerca: los dedos cerrados sobre el puño.
	["09_mano_der", Vector3(0.62, 3.45, -14.25), Vector3(0.38, 3.3, -14.02), false, {}],
	["10_mano_izq", Vector3(-0.62, 3.45, -14.25), Vector3(-0.38, 3.3, -14.02), false, {}],
	["11_mano_der_dentro", Vector3(0.12, 3.5, -14.2), Vector3(0.38, 3.3, -14.02), false, {}],
	# Pulsando un boton de la placa con la mano izquierda (foto con el dedo
	# en la tecla): de lado, desde sus ojos y de cerca.
	["12_pulsa_lado", Vector3(-0.2, 3.75, -14.9), Vector3(-0.55, 3.2, -13.9), false, {}, "motores"],
	["13_pulsa_ojo", Vector3(0.0, 3.9, -13.75), Vector3(-0.7, 3.1, -14.0), true, {}, "luces_cabina"],
	["14_pulsa_cerca", Vector3(-1.25, 3.7, -13.6), Vector3(-0.6, 3.2, -14.0), false, {}, "faro"],
	["15_placa_ojo", Vector3(0.0, 3.9, -13.75), Vector3(-0.7, 3.1, -14.0), true, {}],
	["16_columna", Vector3(1.6, 2.9, -13.3), Vector3(0.0, 2.9, -13.8), false, {}],
]
var _ajuste := Vector3.ZERO


func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute(SALIDA)
	get_root().size = Vector2i(1280, 720)
	var mundo := Node3D.new()
	get_root().add_child(mundo)
	var sol := DirectionalLight3D.new()
	sol.light_energy = 1.6
	sol.shadow_enabled = true
	mundo.add_child(sol)
	sol.rotation_degrees = Vector3(-50, 30, 0)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.45, 0.6, 0.78)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.7, 0.72, 0.78)
	env.ambient_light_energy = 0.8
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var we := WorldEnvironment.new()
	we.environment = env
	mundo.add_child(we)

	_nave = (load(MODELO) as PackedScene).instantiate()
	mundo.add_child(_nave)
	var luz := OmniLight3D.new()
	luz.light_energy = 1.2
	luz.omni_range = 4.0
	luz.position = Vector3(0.0, 5.0, -13.6)
	_nave.add_child(luz)
	var luz2 := OmniLight3D.new()
	luz2.light_energy = 0.8
	luz2.omni_range = 3.0
	luz2.position = Vector3(0.0, 3.8, -14.8)
	_nave.add_child(luz2)

	_piloto = PILOTO.new()
	_piloto.monta(_nave)
	# La placa, colgada del asiento como en ShipController.
	_consola = CABINA.placa_consola()
	var asiento: Node3D = _piloto.asiento
	_consola.transform = (asiento.get_meta("base") as Transform3D).affine_inverse() * _consola.transform
	asiento.add_child(_consola)
	var atuendo := OS.get_environment("ATUENDO")
	if atuendo != "":
		_piloto.viste(atuendo)

	_ajuste = Vector3(0.0, OS.get_environment("AJUSTE").to_float(), 0.0)
	_piloto.ajuste = _ajuste
	var elegidas := OS.get_environment("TOMAS")
	if elegidas != "":
		_tomas = _tomas.filter(func(t): return t[0].substr(0, 2) in elegidas.split(","))

	_cam = Camera3D.new()
	_cam.fov = 70.0
	_cam.near = 0.03
	mundo.add_child(_cam)
	_cam.current = true


func _process(delta: float) -> bool:
	_t += delta
	if _paso >= _tomas.size():
		quit(0)
		return false
	var toma: Array = _tomas[_paso]
	if _t < delta * 1.5:
		_piloto.primera_persona = toma[3]
		_piloto.mandos(toma[4])
		_piloto._t_pulsa = -1.0
		if toma.size() > 5:
			for b in _consola.find_children("Boton_*", "Node3D", false, false):
				if str(b.get_meta(CABINA.META_BOTON, "")) == toma[5]:
					_piloto.pulsa(b)
		var sube: Vector3 = Vector3.ZERO if toma[0] == "16_columna" else _ajuste
		_cam.look_at_from_position(_nave.global_transform * (toma[1] + sube), _nave.global_transform * (toma[2] + sube))
	# La primera espera mas: carga el personaje y su ropa.
	# Las de pulsar, con el dedo en la tecla (mitad del toque).
	var espera: float = 2.5 if _paso == 0 else (_piloto.PULSA_IDA + _piloto.PULSA_TOQUE * 0.5 if toma.size() > 5 else 0.8)
	if _t > espera:
		get_root().get_texture().get_image().save_png("%s/%s.png" % [SALIDA, toma[0]])
		print("foto ", toma[0])
		_paso += 1
		_t = 0.0
	return false
