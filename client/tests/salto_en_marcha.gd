extends SceneTree

# Saltar en marcha no dispara la red "atascado" de PilotFPSController:
#
#     "E:/godot naves/Godot_v4.7.2-stable_win64.exe" --headless \
#         --path "E:/naves mmo/client" --script tests/salto_en_marcha.gd
#
# Avanza sobre suelo plano, salta y sigue avanzando. Antes, a los 0,3 s
# en el aire, la red lo devolvia al punto de despegue.

const FPS = preload("res://scripts/PilotFPSController.gd")
var _p
var _t := 0.0
var _z_despegue := 0.0
var _z_min := 0.0
var _saltado := false


func _initialize() -> void:
	var suelo := StaticBody3D.new()
	var forma := CollisionShape3D.new()
	var caja := BoxShape3D.new()
	caja.size = Vector3(400, 1, 400)
	forma.shape = caja
	forma.position.y = -0.5
	suelo.add_child(forma)
	get_root().add_child(suelo)
	_p = FPS.new()
	get_root().add_child(_p)


func _process(_delta: float) -> bool:
	# Aqui ya ha corrido su _ready (en _initialize la raiz aun no esta en el arbol).
	if not _p.usar_mando:
		_p.setup_orientation(Vector3.UP, Vector3(0, 0.05, 0), Vector3(0, 0.05, -10))
		_p.usar_mando = true
		_p.mando = Vector2(0, -1)
	return false


func _physics_process(delta: float) -> bool:
	_t += delta
	if _t > 1.0 and not _saltado:
		_saltado = true
		_z_despegue = _p.global_position.z
		_p.saltar_mando = true
	if _saltado:
		_z_min = minf(_z_min, _p.global_position.z)
		# Retroceder hacia el despegue delata el rescate.
		if _p.global_position.z > _z_min + 0.5:
			print("MAL: volvio atras de ", _z_min, " a ", _p.global_position.z)
			quit(1)
	if _t > 2.6:
		var avance: float = _z_despegue - _p.global_position.z
		print("avance tras el salto: %.2f m, en el suelo: %s" % [avance, _p._en_suelo])
		print("OK" if avance > 5.0 else "MAL")
		quit(0 if avance > 5.0 else 1)
	return false
