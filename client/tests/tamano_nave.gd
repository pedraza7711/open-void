extends SceneTree
# Caja envolvente del casco actual: es la referencia de escala que
# tiene que respetar cualquier modelo importado.
const Hull = preload("res://scripts/ShipHullBuilder.gd")

func _initialize() -> void:
	for clase in ["frigate"]:
		var m = Hull.get_hull(clase, 1)
		if m == null:
			continue
		var aabb: AABB = m.get_aabb()
		print("%-12s  tamaño(x,y,z) = %.2f x %.2f x %.2f   centro=%s"
			% [clase, aabb.size.x, aabb.size.y, aabb.size.z, str(aabb.get_center())])
	quit()
