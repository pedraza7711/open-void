extends SceneTree

# Mide el tren de la Freelancer desplegado: nodos, pistas y pie de cada pata.

func _initialize() -> void:
	var inst := (load("res://assets/naves/freelancer_max.glb") as PackedScene).instantiate() as Node3D
	root.add_child(inst)
	var ap: AnimationPlayer = null
	for a in inst.find_children("*", "AnimationPlayer", true, false):
		ap = a
		break
	print("anims: ", ap.get_animation_list())
	var an := ap.get_animation("Tren_Desplegar")
	for i in an.get_track_count():
		print("  pista ", an.track_get_path(i), " tipo ", an.track_get_type(i), " claves ", an.track_get_key_count(i))
	ap.play("Tren_Desplegar")
	ap.seek(an.length, true)
	ap.pause()
	for m in inst.find_children("Tren_*", "Node3D", true, false):
		var n := m as Node3D
		print(n.name, " padre=", n.get_parent().name, " pos=", n.position, " rot=", n.rotation_degrees, " tipo=", n.get_class())
		if n is MeshInstance3D:
			var mi := n as MeshInstance3D
			var caras := mi.mesh.get_faces()
			var ymin := INF
			var suma := Vector3.ZERO
			var cnt := 0
			var xf := _rel(inst, mi)
			for p in caras:
				var q: Vector3 = xf * p
				ymin = minf(ymin, q.y)
			for p in caras:
				var q: Vector3 = xf * p
				if q.y < ymin + 0.15:
					suma += q
					cnt += 1
			var pie := suma / maxf(cnt, 1)
			# En coordenadas del juego: (-x, y - 3, -z)
			print("    pie glb=", pie, " juego=", Vector3(-pie.x, pie.y - 3.0, -pie.z))
	quit()


func _rel(raiz: Node3D, n: Node3D) -> Transform3D:
	var t := Transform3D.IDENTITY
	var x: Node = n
	while x != raiz and x is Node3D:
		t = (x as Node3D).transform * t
		x = x.get_parent()
	return t
