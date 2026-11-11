extends SceneTree

# El avatar a pie de OTRO jugador (ShipController._actualiza_avatar_a_pie):
#
#     "E:/godot naves/Godot_v4.7.2-stable_win64.exe" \
#         --path "E:/naves mmo/client" --script tests/personaje_remoto.gd
#
# Le llegan poses como las del servidor, a 10 por segundo, y tiene que
# deducir de ellas la animacion: quieto, andando, corriendo y saltando,
# con el atuendo que diga footAtuendo. Fotos en user://personaje/4x_*.

const SALIDA := "user://personaje"
# ShipController nombra el autoload NetworkManager: se carga en marcha.
const NAVE := "res://scenes/Ship.tscn"

var _nave
var _cam: Camera3D
var _t := 0.0
var _reloj := 0.0
var _pos := Vector3.ZERO
var _alto := 0.0
var _vy := 0.0
var _tramo := 0
# [duracion, velocidad hacia -Z en m/s, salta, foto]
const TRAMOS := [
	[1.5, 0.0, false, "40_remoto_quieto"],
	[1.5, 1.5, false, "41_remoto_andando"],
	[1.5, 4.2, false, "42_remoto_corriendo"],
	[0.35, 4.2, true, "43_remoto_saltando"],
	[0.3, 4.2, true, "44_remoto_cayendo"],
]


func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute(SALIDA)
	get_root().size = Vector2i(1280, 720)
	var mundo := Node3D.new()
	get_root().add_child(mundo)
	var sol := DirectionalLight3D.new()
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
	var suelo := MeshInstance3D.new()
	var plano := PlaneMesh.new()
	plano.size = Vector2(100, 100)
	suelo.mesh = plano
	mundo.add_child(suelo)
	_cam = Camera3D.new()
	mundo.add_child(_cam)
	_cam.current = true


func _process(delta: float) -> bool:
	if _nave == null:
		_nave = load(NAVE).instantiate()
		_nave.player_id = "otro"
		get_root().add_child(_nave)
		return false
	_t += delta
	var tramo = TRAMOS[_tramo]
	_pos.z -= float(tramo[1]) * delta
	if tramo[2]:
		if _alto <= 0.0 and _vy <= 0.0:
			_vy = 5.2
		_vy -= 16.0 * delta
		_alto = maxf(_alto + _vy * delta, 0.0)

	_reloj += delta
	if _reloj >= 0.1:
		_reloj = 0.0
		_nave._actualiza_avatar_a_pie({
			"isOnFoot": true, "footAtuendo": "Cazarrecompensas", "footEscala": 1.0,
			"footX": _pos.x, "footY": _alto, "footZ": _pos.z,
			"footHeadingX": 0.0, "footHeadingY": 0.0, "footHeadingZ": -1.0,
			"footUpX": 0.0, "footUpY": 1.0, "footUpZ": 0.0,
		})
		_nave.is_on_foot = true
	# _avanza_avatar_a_pie lo llama el propio _process de la nave.

	# Camara de lado y un poco por delante, siguiendo al avatar.
	if _nave.avatar_a_pie:
		var p: Vector3 = _nave.avatar_a_pie.global_position
		_cam.look_at_from_position(p + Vector3(3.2, 1.3, -1.5), p + Vector3(0, 0.9, 0))

	if _t >= float(tramo[0]):
		var anim = _nave._malla_avatar.animador.current_animation if _nave._malla_avatar else "?"
		print(tramo[3], "  animacion=", anim)
		get_root().get_texture().get_image().save_png("%s/%s.png" % [SALIDA, tramo[3]])
		_t = 0.0
		_tramo += 1
		if _tramo >= TRAMOS.size():
			quit(0)
	return false
