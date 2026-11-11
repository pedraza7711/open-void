extends SceneTree

# ¿Que direccion del mundo aparece a la DERECHA de la pantalla?
#
# La camara de persecucion se coloca detras del morro (+Z de la nave) y
# mira hacia delante. Con eso, el signo del eje lateral no es evidente:
# se mide proyectando puntos conocidos en vez de razonarlo.

var _listo := false
var _cam: Camera3D
var _nave: Node3D

func _initialize() -> void:
	var vp := get_root()
	vp.size = Vector2i(1280, 720)
	var world := Node3D.new()
	vp.add_child(world)

	var nave := Node3D.new()
	world.add_child(nave)
	nave.global_position = Vector3(0, 7200, 0)
	# Morro hacia +Z del mundo, como una nave sin guiñada.
	nave.global_transform.basis = Basis.IDENTITY

	var arriba := Vector3(0, 1, 0)
	var morro: Vector3 = nave.global_transform.basis.z

	var cam := Camera3D.new()
	cam.fov = 70.0
	cam.far = 150000.0
	world.add_child(cam)
	# Igual que CameraOrbit: detras del morro, mirando por delante.
	var pos: Vector3 = nave.global_position - morro * 35.0 + arriba * 9.0
	cam.look_at_from_position(pos, nave.global_position + morro * 26.0, arriba)

	_cam = cam
	_nave = nave


func _process(_d: float) -> bool:
	if not _listo:
		_listo = true
		return false
	var arriba := Vector3(0, 1, 0)
	var morro: Vector3 = _nave.global_transform.basis.z
	var centro := _cam.unproject_position(_nave.global_position)
	print("morro=", morro, "  centro pantalla x=", centro.x)
	for par in [["arriba.cross(morro)", arriba.cross(morro)],
				["morro.cross(arriba)", morro.cross(arriba)],
				["+X del mundo", Vector3(1, 0, 0)]]:
		var d: Vector3 = par[1]
		var p := _cam.unproject_position(_nave.global_position + d * 100.0)
		var lado := "DERECHA" if p.x > centro.x else "IZQUIERDA"
		print("%-22s = %s -> x=%.1f  aparece a la %s" % [par[0], str(d), p.x, lado])
	return true
