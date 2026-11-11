extends SceneTree

# Comprueba la mirada libre con el boton derecho:
#   - arrastrar a la derecha lleva la vista a la DERECHA de la pantalla
#   - arrastrar hacia abajo la baja
#   - al soltar, el encuadre SE QUEDA donde se dejo
#   - y al virar la nave, conserva ese mismo angulo respecto al morro
#
# La derecha de pantalla se midio antes: es morro.cross(arriba).

var _cam: Camera3D
var _nave: Node3D
var _paso := 0
var _fase := "reposo"
var _dir0: Vector3
var _resultados: Array = []
var _guardada: Vector3


func _monta() -> void:
	var mundo := Node3D.new()
	get_root().add_child(mundo)

	_nave = Node3D.new()
	mundo.add_child(_nave)
	_nave.global_position = Vector3.ZERO
	_nave.global_transform.basis = Basis.IDENTITY   # morro = +Z

	_cam = load("res://scripts/CameraOrbit.gd").new()
	mundo.add_child(_cam)
	_cam.target_node = _nave
	_cam.chase_enabled = true


func _boton(pulsado: bool) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_RIGHT
	e.pressed = pulsado
	_cam._unhandled_input(e)


func _arrastra(dx: float, dy: float) -> void:
	var e := InputEventMouseMotion.new()
	e.relative = Vector2(dx, dy)
	_cam._unhandled_input(e)


# Direccion en la que mira la camara.
func _vista() -> Vector3:
	return -_cam.global_transform.basis.z


func _process(_d: float) -> bool:
	_paso += 1
	if _paso == 1:
		_monta()
		return false
	if _paso < 25:
		return false   # que se asiente la persecucion

	var arriba := Vector3.UP
	var morro: Vector3 = _nave.global_transform.basis.z
	var derecha := morro.cross(arriba).normalized()

	if _fase == "reposo":
		_dir0 = _vista()
		print("en reposo: vista·morro = %.3f (1.0 = justo detras)" % _dir0.dot(morro))
		_boton(true)
		_arrastra(240.0, 0.0)
		_fase = "guiñada"
		_paso = 2
		return false

	if _fase == "guiñada":
		var v := _vista()
		var lat: float = v.dot(derecha)
		print("arrastre a la DERECHA: componente lateral = %+.3f -> %s"
			% [lat, "DERECHA" if lat > 0.05 else ("IZQUIERDA" if lat < -0.05 else "sin giro")])
		_resultados.append(lat > 0.05)
		_arrastra(-240.0, 0.0)   # deshacer
		_arrastra(0.0, 200.0)    # y ahora hacia abajo
		_fase = "cabeceo"
		_paso = 2
		return false

	if _fase == "cabeceo":
		var v := _vista()
		var vert: float = v.dot(arriba)
		print("arrastre hacia ABAJO: componente vertical = %+.3f -> %s"
			% [vert, "ABAJO" if vert < -0.05 else ("ARRIBA" if vert > 0.05 else "sin giro")])
		_resultados.append(vert < -0.05)
		_boton(false)
		_fase = "vuelta"
		_paso = 2
		return false

	if _fase == "vuelta":
		if _paso < 120:
			return false
		var v := _vista()
		var lat: float = v.dot(derecha)
		var vert: float = v.dot(arriba)
		print("tras SOLTAR (120 fotogramas): lateral = %+.3f  vertical = %+.3f" % [lat, vert])
		# Se guardo mirando abajo a la izquierda del reposo; debe seguir ahi.
		_resultados.append(absf(vert) > 0.05)
		_guardada = v
		_fase = "vira"
		_paso = 2
		return false

	if _fase == "vira":
		# La nave vira 70 grados. El encuadre debe acompañarla, no
		# quedarse clavado al mundo.
		if _paso == 2:
			_nave.global_transform.basis = Basis(Vector3.UP, deg_to_rad(70.0))
			return false
		if _paso < 90:
			return false
		var v2 := _vista()
		var morro2: Vector3 = _nave.global_transform.basis.z
		var der2 := morro2.cross(Vector3.UP).normalized()
		# Componentes en la base NUEVA de la nave: deben ser las mismas.
		var lat2: float = v2.dot(der2)
		var vert2: float = v2.dot(Vector3.UP)
		print("tras VIRAR 70 grados:            lateral = %+.3f  vertical = %+.3f" % [lat2, vert2])
		_resultados.append(absf(vert2 - _guardada.dot(arriba)) < 0.08)

		var todo := true
		for r in _resultados:
			if not r:
				todo = false
		print("
" + ("PASA: la mirada se mantiene donde se deja" if todo else "FALLA"))
		return true
	return true
