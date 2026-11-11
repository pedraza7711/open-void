extends SceneTree

# Simula un descenso y mide el tiempo del HILO PRINCIPAL en cada paso.
# Es la prueba de que el parche ya no congela el juego: lo que importa
# no es lo que tarda el calculo, sino lo que bloquea al fotograma.

const T = preload("res://scripts/PlanetTerrain.gd")

var _surf: Node3D
var _dir := Vector3(-0.2756, 0.4933, 0.8251).normalized()
var _alt := 2500.0
var _paso := 0
var _peor := 0.0
var _peor_paso := 0
var _acum := 0.0
var _n := 0
var _reconstrucciones := 0
var _verts_previos := 0


func _initialize() -> void:
	var world := Node3D.new()
	get_root().add_child(world)
	var surf: Node3D = load("res://scripts/PlanetSurface.gd").new()
	surf.sea_level = 0.30
	world.add_child(surf)
	surf.setup(7000.0, 3.7)
	_surf = surf
	print("resolucion del parche: %d vertices por lado" % surf.RESOLUTION)


func _process(_delta: float) -> bool:
	if _paso >= 320:
		print("pasos medidos          : %d" % _n)
		print("reconstrucciones        : %d" % _reconstrucciones)
		print("tiempo medio por paso   : %.2f ms" % (_acum / maxf(1.0, float(_n))))
		print("PEOR paso (el tiron)    : %.1f ms  en el paso %d" % [_peor, _peor_paso])
		return true

	# Descenso continuo, mas un desplazamiento lateral que fuerza
	# recentrados como los de un vuelo real.
	_alt = maxf(30.0, _alt - 8.0)
	var lateral := float(_paso) * 0.0016
	var d := (_dir + Vector3(0.0, 1.0, 0.0).cross(_dir).normalized() * lateral).normalized()
	var r: float = T.surface_radius(d, 7000.0, 3.7, 0.30) + _alt

	var t0 := Time.get_ticks_usec()
	_surf.update_for_viewer(d * r)
	var ms := float(Time.get_ticks_usec() - t0) / 1000.0

	# Cuenta los intercambios reales de malla: si no hubiera ninguno, la
	# medida del tiron no probaria nada.
	var mi := _surf.get_child(0) as MeshInstance3D
	var id_malla := 0
	if mi and mi.mesh:
		id_malla = mi.mesh.get_instance_id()
	if id_malla != _verts_previos and id_malla != 0:
		_verts_previos = id_malla
		_reconstrucciones += 1

	_acum += ms
	_n += 1
	if ms > _peor:
		_peor = ms
		_peor_paso = _paso
	_paso += 1
	return false
