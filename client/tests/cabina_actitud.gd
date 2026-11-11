extends SceneTree

# Una vista de cabina que no acompañe la actitud de la nave no es una
# vista de cabina. Se comprueba con numeros: con la nave alabeada, el
# "arriba" de la camara tiene que ser el de la NAVE, no el del mundo.

var _paso := 0
var _cam: Camera3D
var _nave: Node3D
var _pivote: Node3D
var _ok := []


func _process(_d: float) -> bool:
	_paso += 1
	if _paso == 1:
		var mundo := Node3D.new()
		get_root().add_child(mundo)
		_nave = load("res://scenes/Ship.tscn").instantiate()
		mundo.add_child(_nave)
		_nave.setup("p", "P", true)
		_nave.global_position = Vector3(0, 0, 0)
		_pivote = _nave.get_node("VisualPivot")
		_cam = load("res://scripts/CameraOrbit.gd").new()
		mundo.add_child(_cam)
		_cam.target_node = _nave
		_cam.cockpit_mode = true
		# El asiento a cero: lo que se mide aqui es la ACTITUD, y un
		# asiento acomodado -que se guarda en user:// y se carga solo-
		# desplaza el ojo y hace fallar la comprobacion por medio palmo
		# sin que nadie haya tocado la actitud.
		_cam._asiento = Vector3.ZERO
		# Y sin la cabeza inclinada a proposito (INCLINA_FREELANCER): es un
		# gesto del piloto, no la actitud de la nave.
		_nave.inclina_cabina = 0.0
		return false
	if _paso < 4:
		return false

	for caso in [[0.0, 0.0, 0.0], [0.0, 25.0, 0.0], [0.0, 0.0, 40.0], [15.0, -20.0, 60.0]]:
		_nave.rotation_degrees = Vector3(0, caso[0], 0)
		_pivote.rotation_degrees = Vector3(caso[1], 0, caso[2])
		# Una vuelta de reloj para que las transformadas se propaguen.
		_cam.update_camera_transform(0.016)

		var base_nave: Basis = _pivote.global_transform.basis
		var arriba_cam: Vector3 = _cam.global_transform.basis.y
		var mira_cam: Vector3 = -_cam.global_transform.basis.z
		var pos_esperada: Vector3 = _nave.global_position + base_nave * _cam.cockpit_offset

		var d_arriba: float = arriba_cam.dot(base_nave.y)
		var d_morro: float = mira_cam.dot(base_nave.z)
		var d_pos: float = _cam.global_position.distance_to(pos_esperada)

		var bien: bool = d_arriba > 0.999 and d_morro > 0.999 and d_pos < 0.01
		_ok.append(bien)
		print("guiñada=%5.1f cabeceo=%5.1f alabeo=%5.1f -> arriba·nave=%.4f  mira·morro=%.4f  error_pos=%.4f  %s"
			% [caso[0], caso[1], caso[2], d_arriba, d_morro, d_pos, "OK" if bien else "MAL"])

	var todo := true
	for r in _ok:
		if not r:
			todo = false
	print("\n" + ("PASA: la cabina acompaña la actitud completa de la nave" if todo else "FALLA"))
	return true
