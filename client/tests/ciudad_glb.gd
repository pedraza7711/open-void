extends SceneTree

func _initialize() -> void:
	var ps: PackedScene = load("res://assets/ciudad/marmol_hito.glb")
	var n := ps.instantiate()
	var mi: MeshInstance3D = _busca(n)
	print("mesh: ", mi.mesh.get_class(), " surfaces=", mi.mesh.get_surface_count(), " aabb=", mi.mesh.get_aabb())
	var arr := mi.mesh.surface_get_arrays(0)
	var col = arr[Mesh.ARRAY_COLOR]
	print("COLOR: ", col != null, " n=", (col.size() if col != null else 0))
	if col != null:
		var alfas := {}
		for c in col:
			alfas[snappedf(c.a, 0.01)] = true
		print("alfas: ", alfas.keys())
		print("primer color: ", col[0])
	quit()

func _busca(n: Node) -> MeshInstance3D:
	if n is MeshInstance3D:
		return n
	for c in n.get_children():
		var r := _busca(c)
		if r != null:
			return r
	return null
