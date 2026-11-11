extends SceneTree

# Qué llega a Godot del yermón (blender/yermon_exportar.py):
#     godot --headless --path client --script tests/yermon_inspecciona.gd
# Huesos, animaciones (duración, bucle, pistas), mallas y el root motion de las marchas.

func _initialize() -> void:
	var escena: PackedScene = load("res://assets/fauna/yermon/yermon.glb")
	var raiz := escena.instantiate()
	root.add_child(raiz)
	var esq: Skeleton3D = raiz.find_children("*", "Skeleton3D", true, false)[0]
	print("HUESOS ", esq.get_bone_count(), ": ", ", ".join(range(esq.get_bone_count()).map(func(i): return esq.get_bone_name(i))))
	for mi in raiz.find_children("*", "MeshInstance3D", true, false):
		var m: MeshInstance3D = mi
		var tris := 0
		for s in m.mesh.get_surface_count():
			tris += m.mesh.surface_get_array_index_len(s) / 3
		print("MALLA ", m.name, " tris=", tris, " piel=", m.skin != null, " mat=", m.mesh.surface_get_material(0))
	var ap: AnimationPlayer = raiz.find_children("*", "AnimationPlayer", true, false)[0]
	for n in ap.get_animation_list():
		var a := ap.get_animation(n)
		print("ANIM %-14s %.2f s  bucle=%d  pistas=%d" % [n, a.length, a.loop_mode, a.get_track_count()])
	# root motion: cuánto avanza la raíz en una vuelta
	for n in ["caminar", "trotar", "galope", "girar_izq"]:
		if not ap.has_animation(n):
			continue
		var a := ap.get_animation(n)
		var t := a.find_track(NodePath("%s:raiz" % raiz.get_path_to(esq)), Animation.TYPE_POSITION_3D)
		var r := a.find_track(NodePath("%s:raiz" % raiz.get_path_to(esq)), Animation.TYPE_ROTATION_3D)
		var p0 := a.position_track_interpolate(t, 0.0) if t >= 0 else Vector3.ZERO
		var p1 := a.position_track_interpolate(t, a.length) if t >= 0 else Vector3.ZERO
		var giro := 0.0
		if r >= 0:
			giro = rad_to_deg((a.rotation_track_interpolate(r, a.length) * a.rotation_track_interpolate(r, 0.0).inverse()).get_euler().y)
		print("RAIZ %-10s avanza %s en %.2f s (%.2f m/s) gira %.1f°" % [n, p1 - p0, a.length, (p1 - p0).length() / a.length, giro])
	quit()
