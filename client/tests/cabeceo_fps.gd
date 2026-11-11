extends SceneTree

# EL MOVIMIENTO DE CABEZA DEL PILOTO EN PLANETA E INTERIOR DE NAVE:
#
#     "E:/godot naves/Godot_v4.7.2-stable_win64.exe" --headless \
#         --path "E:/naves mmo/client" --script tests/cabeceo_fps.gd
#
# PilotFPSController es el que camina en campo abierto, en estaciones y
# por dentro de la nave. Antes solo tenia el balanceo de la zancada: la
# inercia de la cabeza estaba en el piloto del hangar y nada mas.

const Piloto = preload("res://scripts/PilotFPSController.gd")

var fallos := 0
var _paso := 0
var _fisica0 := 0
var _fase := "prepara"
var _p: CharacterBody3D


func comprueba(nombre: String, cond: bool, detalle: String = "") -> void:
	if cond:
		print("  OK   ", nombre, "   ", detalle)
	else:
		fallos += 1
		print("  MAL  ", nombre, "   ", detalle)


func _fisica() -> int:
	return Engine.get_physics_frames() - _fisica0


func _marca() -> void:
	_fisica0 = Engine.get_physics_frames()


func _process(_d: float) -> bool:
	_paso += 1
	if _paso < 2:
		return false
	if _fase == "prepara":
		var mundo := Node3D.new()
		get_root().add_child(mundo)
		var suelo := StaticBody3D.new()
		var f := CollisionShape3D.new()
		var caja := BoxShape3D.new()
		caja.size = Vector3(400, 1, 400)
		f.shape = caja
		suelo.add_child(f)
		suelo.position = Vector3(0, -0.5, 0)
		mundo.add_child(suelo)
		_p = Piloto.new()
		mundo.add_child(_p)
		_p.setup_orientation(Vector3.UP, Vector3(0, 0.05, 0), Vector3(0, 0.05, -10))
		_fase = "quieto"
		_marca()
		return false
	if _fase == "quieto":
		if _fisica() < 90:
			return false
		comprueba("parado, la camara en su sitio", _p.camera.position.length() < 0.01,
			"a %.4f" % _p.camera.position.length())
		_p.usar_mando = true
		_p.mando = Vector2(0, -1)
		_fase = "arranca"
		_marca()
		return false
	if _fase == "arranca":
		if _fisica() < 8:
			return false
		comprueba("al arrancar, la cabeza se queda atras", _p.camera.position.z > 0.01,
			"z = %.4f" % _p.camera.position.z)
		_fase = "crucero"
		_marca()
		return false
	if _fase == "crucero":
		if _fisica() < 150:
			return false
		_p.mando = Vector2.ZERO
		_fase = "frena"
		_marca()
		return false
	if _fase == "frena":
		if _fisica() < 8:
			return false
		comprueba("al parar, se va hacia delante", _p.camera.position.z < -0.01,
			"z = %.4f" % _p.camera.position.z)
		_fase = "gira"
		_marca()
		return false
	if _fase == "gira":
		_p.yaw -= 1.5 / 60.0   # girando a la izquierda
		if _fisica() < 30:
			return false
		comprueba("girando a la izquierda, la cabeza va al exterior", _p.camera.position.x > 0.005,
			"x = %.4f" % _p.camera.position.x)
		comprueba("y se ladea", absf(_p.camera.rotation.z) > 0.005,
			"alabeo = %.4f" % _p.camera.rotation.z)
		print("")
		print("TODO CORRECTO" if fallos == 0 else "%d FALLOS" % fallos)
		quit(0 if fallos == 0 else 1)
		return true
	return false
