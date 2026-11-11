extends SceneTree
# Inspecciona assets/fps/fps_masculino.glb: arbol, animaciones y esqueleto frente al del personaje.
func _arbol(n: Node, d: int) -> void:
	if d > 5:
		return
	var extra := ""
	if n is Skeleton3D:
		extra = " huesos=%d" % (n as Skeleton3D).get_bone_count()
	if n is BoneAttachment3D:
		extra = " hueso=%s" % (n as BoneAttachment3D).bone_name
	print("  ".repeat(d), n.name, " <", n.get_class(), ">", extra)
	for h in n.get_children():
		_arbol(h, d + 1)
func _initialize() -> void:
	var a: Node = (load("res://assets/fps/fps_masculino.glb") as PackedScene).instantiate()
	_arbol(a, 0)
	var ap := a.find_child("AnimationPlayer", true, false) as AnimationPlayer
	if ap:
		print("animaciones: ", ap.get_animation_list().size(), " ", ap.get_animation_list().slice(0, 6))
		var an := ap.get_animation(ap.get_animation_list()[0])
		print("pistas ejemplo: ", an.get_track_count(), " ", an.track_get_path(0), " ", an.track_get_path(an.get_track_count() - 1))
	var p: Node = (load("res://personaje/exportados/Personaje_Masculino.glb") as PackedScene).instantiate()
	var s1 := a.find_child("Skeleton3D", true, false) as Skeleton3D
	var s2 := p.find_child("Skeleton3D", true, false) as Skeleton3D
	print("ruta esqueleto fps: ", a.get_path_to(s1), "   personaje: ", p.get_path_to(s2))
	var igual := s1.get_bone_count() == s2.get_bone_count()
	for i in range(mini(s1.get_bone_count(), s2.get_bone_count())):
		if s1.get_bone_name(i) != s2.get_bone_name(i):
			igual = false
			print("distinto ", i, " ", s1.get_bone_name(i), " vs ", s2.get_bone_name(i))
			break
	print("mismo orden de huesos: ", igual)
	quit()
