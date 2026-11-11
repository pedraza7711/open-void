extends SceneTree

# Mide la pose "Sentarse": donde quedan cadera, cabeza, ojos, manos y pies
# respecto al origen del personaje (frente -Z, como AvatarPersonaje).
#
#     "E:/godot naves/Godot_v4.7.2-stable_win64.exe" --headless \
#         --path "E:/naves mmo/client" --script tests/_mide_sentado.gd

const AVATAR := preload("res://scripts/AvatarPersonaje.gd")
const HUESOS := ["Hips", "Spine", "Chest", "UpperChest", "Neck", "Head", "LeftEye",
	"LeftUpperArm", "LeftLowerArm", "LeftHand", "RightUpperArm", "RightLowerArm", "RightHand",
	"LeftUpperLeg", "LeftLowerLeg", "LeftFoot", "RightFoot", "LeftToes"]

var _av
var _t := 0.0
var _n := 0


func _initialize() -> void:
	var raiz := Node3D.new()
	get_root().add_child(raiz)
	_av = AVATAR.new()
	raiz.add_child(_av)
	_av.fija("Sentarse")


func _process(delta: float) -> bool:
	_t += delta
	if _t < 0.3:
		return false
	if _n == 0:
		_av.fija("Sentarse")
	_n += 1
	if _n < 3:
		return false
	var esq := _av.modelo.find_child("Skeleton3D", true, false) as Skeleton3D
	print("huesos: ", esq.get_bone_count(), "  anim: ", _av.animador.current_animation,
		"  largo: ", _av.animador.current_animation_length)
	var nombres := []
	for i in esq.get_bone_count():
		nombres.append(esq.get_bone_name(i))
	print(", ".join(nombres))
	for h in HUESOS:
		var i := esq.find_bone(h)
		if i < 0:
			print(h, ": no existe")
			continue
		var g: Vector3 = _av.global_transform.affine_inverse() * (esq.global_transform * esq.get_bone_global_pose(i).origin)
		print("%-14s %s" % [h, g])
	quit(0)
	return false
