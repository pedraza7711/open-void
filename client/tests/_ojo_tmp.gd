extends SceneTree
const PILOTO := preload("res://scripts/PilotoSentado.gd")
var p
var nave
var n := 0
var ojo := Vector3.ZERO
func _initialize():
	nave = (load("res://assets/naves/freelancer_max.glb") as PackedScene).instantiate()
	get_root().add_child(nave)
	p = PILOTO.new()
	p.es_local = true
	p.monta(nave)
func _lee():
	var e: Skeleton3D = p._esq
	var a = e.get_bone_global_pose(e.find_bone("LeftEye")).origin
	var b = e.get_bone_global_pose(e.find_bone("RightEye")).origin
	ojo = nave.global_transform.affine_inverse() * (e.global_transform * ((a + b) * 0.5))
func _process(_d):
	n += 1
	if n == 30 and p._esq:
		p._esq.skeleton_updated.connect(_lee)
	if n == 60:
		print("ojos del piloto (glb): ", ojo, "  camara: ", p.OJO_CAMARA, "  falta: ", p.OJO_CAMARA - ojo)
		quit()
	return false
