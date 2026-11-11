extends SceneTree

# ZOOM DE COMBATE: LA CAMARA SOLA
#
#     "E:/godot naves/Godot_v4.7.2-stable_win64.exe" --headless --path "E:/naves mmo/client" --script tests/zoom_combate.gd
#
# CameraOrbit con una nave de mentira delante. Se le pide el zoom como lo
# hace CombateHUD (zoom_combate(rojo, blanco) cada fotograma) y se mide el
# campo de vision: que se cierra un 40 % (ZOOM_COMBATE) en un cuarto de segundo, que no
# bombea si la reticula entra y sale del rojo, que aguanta un momento al
# salir y vuelve despues, que no se lleva el blanco fuera del cuadro y que
# en la cabina se suma al acercamiento a los paneles sin pisarlo.

const DT := 1.0 / 60.0

var fallos := 0


func comprueba(n: String, c: bool, d: String = "") -> void:
	if not c:
		fallos += 1
	print("  ", "OK  " if c else "MAL ", " ", n, "   ", d)


func _initialize() -> void:
	_arranca.call_deferred()


func _arranca() -> void:
	var nave := Node3D.new()
	get_root().add_child(nave)
	var cam: Camera3D = load("res://scripts/CameraOrbit.gd").new()
	cam.target_node = nave
	get_root().add_child(cam)
	var base: float = cam.fov

	# Un blanco justo delante, a 300 m.
	var blanco := Node3D.new()
	get_root().add_child(blanco)
	var pasos := func(n: int, rojo: bool) -> void:
		for i in n:
			cam.zoom_combate(rojo, blanco)
			cam.update_camera_transform(DT)

	blanco.global_position = nave.global_position + nave.global_transform.basis.z * 300.0
	pasos.call(30, false)
	comprueba("sin rojo no hay zoom", is_equal_approx(cam.fov, base), "%.2f" % cam.fov)

	pasos.call(15, true)   # 0,25 s
	var k: float = cam.ZOOM_COMBATE
	comprueba("en rojo se cierra a %.0f grados en un cuarto de segundo" % (base * k),
		absf(cam.fov - base * k) < 0.3, "%.2f -> %.2f" % [base, cam.fov])

	# Bombeo: la reticula entra y sale del rojo cada 0,1 s.
	var minimo := 999.0
	var maximo := 0.0
	for i in 20:
		pasos.call(6, i % 2 == 0)
		minimo = minf(minimo, cam.fov)
		maximo = maxf(maximo, cam.fov)
	comprueba("no bombea si la reticula parpadea", maximo - minimo < 0.3, "entre %.2f y %.2f" % [minimo, maximo])

	pasos.call(30, false)  # 0,5 s: aun dentro del aguante
	comprueba("al salir del rojo aguanta un momento", absf(cam.fov - base * k) < 0.3, "%.2f" % cam.fov)
	pasos.call(90, false)  # 1,5 s mas
	comprueba("y luego vuelve al campo normal", is_equal_approx(cam.fov, base), "%.2f" % cam.fov)

	# Blanco cerca del borde: a 26 grados del eje de la camara. Con el zoom
	# entero (45 de 75, medio campo de 22,5) se saldria del cuadro; el zoom
	# se tiene que quedar corto para dejarlo dentro.
	var eje: Vector3 = -cam.global_transform.basis.z
	var arriba: Vector3 = cam.global_transform.basis.y
	var dir := eje.rotated(cam.global_transform.basis.x, deg_to_rad(26.0))
	blanco.global_position = cam.global_position + dir * 300.0
	pasos.call(60, true)
	var ang := rad_to_deg(eje.angle_to(blanco.global_position - cam.global_position))
	comprueba("con el blanco cerca del borde se cierra menos", cam.fov > base * k + 1.0,
		"%.2f (blanco a %.1f grados)" % [cam.fov, ang])
	comprueba("y el blanco sigue dentro del cuadro con margen", ang <= cam.fov * 0.5 * 0.8 + 0.3,
		"medio campo %.1f" % (cam.fov * 0.5))
	var _a := arriba
	pasos.call(150, false)

	# Cabina: el acercamiento a los paneles tambien cierra el campo; el
	# zoom va encima, no en su lugar.
	cam.cockpit_mode = true
	blanco.global_position = nave.global_position + nave.global_transform.basis.z * 300.0
	cam._acerca_pedido = true
	pasos.call(60, false)
	var acercado: float = cam.fov
	pasos.call(30, true)
	comprueba("en cabina se suma al acercamiento de los paneles", absf(cam.fov - acercado * k) < 0.3,
		"%.2f -> %.2f" % [acercado, cam.fov])

	print("")
	print("TODO CORRECTO" if fallos == 0 else "%d FALLOS" % fallos)
	quit(0 if fallos == 0 else 1)
