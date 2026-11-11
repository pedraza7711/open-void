extends SceneTree
const PILOTO := preload("res://scripts/PilotoSentado.gd")
var p
var n := 0
func _initialize():
	var nave = (load("res://assets/naves/freelancer_max.glb") as PackedScene).instantiate()
	get_root().add_child(nave)
	p = PILOTO.new()
	p.monta(nave)
	p.primera_persona = true
func _process(_d):
	n += 1
	if n == 30:
		var esq = p._esq
		print("mod ", p._mod, " sin_cabeza ", p._mod.sin_cabeza if p._mod else null, " activo ", p._mod.active if p._mod else null)
		var h = esq.find_bone("Head")
		print("Head ", h, " pose_scale ", esq.get_bone_pose_scale(h), " global ", esq.get_bone_global_pose(h).basis.get_scale())
		var mallas = esq.find_children("*", "MeshInstance3D", true, false)
		print("mallas bajo esqueleto: ", mallas.size())
		for m in mallas: print("  ", m.name, " skin ", m.skin != null, " esq ", m.skeleton)
		quit()
	return false
