extends SceneTree

# Desfase de la camara de cabina respecto al ojo del piloto.
#
# El movimiento lo genera un NODO con prioridad baja, no el _process del
# SceneTree: ese corre despues de todos los nodos y metia el un fotograma
# de retraso, midiendo el banco en vez del juego.
#
# Orden que se quiere reproducir:
#   motor (paquetes)  ->  nave (interpola)  ->  camara (sigue)

class Motor extends Node:
	var nave: Node3D
	var t := 0.0
	var t_paquete := 0.0
	var vel := 0.0
	var pos := Vector3.ZERO

	func _ready() -> void:
		process_priority = -200

	func _process(d: float) -> void:
		t += d
		if t - t_paquete >= 0.1:
			t_paquete += 0.1
			vel = minf(180.0, vel + 18.0)
			pos.z += vel * 0.1
			nave.update_server_state({
				"x": pos.x, "y": pos.y, "z": pos.z,
				"rotY": 0.0, "rotX": 0.0, "speed": vel, "entityType": "ship",
			})

var _paso := 0
var _nave: Node3D
var _cam: Camera3D
var _motor: Motor
var _errores: Array = []


func _process(d: float) -> bool:
	if _paso == 0:
		var mundo := Node3D.new()
		get_root().add_child(mundo)
		# La CAMARA primero, igual que en Main.tscn, donde el nodo
		# CameraOrbit esta declarado antes que ShipsContainer. Añadiendo
		# la nave primero, el orden de arbol ya era el correcto por
		# casualidad y la prueba no detectaba nada.
		_cam = load("res://scripts/CameraOrbit.gd").new()
		mundo.add_child(_cam)
		_nave = load("res://scenes/Ship.tscn").instantiate()
		mundo.add_child(_nave)
		_nave.setup("p", "P", true)
		_cam.target_node = _nave
		_cam.cockpit_mode = true
		_motor = Motor.new()
		_motor.nave = _nave
		mundo.add_child(_motor)
		_paso = 1
		return false

	if _paso > 90:
		var pivote := _nave.get_node("VisualPivot") as Node3D
		var esperada: Vector3 = _nave.global_position \
			+ pivote.global_transform.basis * _cam.cockpit_offset
		_errores.append({
			"vel": _motor.vel,
			"err": _cam.global_position.distance_to(esperada),
			"avance": _motor.vel * d,
		})

	_paso += 1
	if _paso < 320:
		return false

	print("desfase de la camara respecto al ojo del piloto:")
	var peor := 0.0
	var peor_rel := 0.0
	for i in [0, 50, 110, 170, 225]:
		if i < _errores.size():
			var e: Dictionary = _errores[i]
			var rel: float = e["err"] / maxf(e["avance"], 0.0001)
			print("  a %6.1f u/s -> desfase %.4f u   (avance/fotograma %.3f u, relacion %.2f)"
				% [e["vel"], e["err"], e["avance"], rel])
	for e in _errores:
		peor = maxf(peor, e["err"])
		peor_rel = maxf(peor_rel, e["err"] / maxf(e["avance"], 0.0001))
	print("\npeor desfase: %.4f u   (relacion maxima %.2f)" % [peor, peor_rel])
	print("(0.00 = la camara esta exactamente en el asiento)")
	return true
