extends SceneTree
# Signos de mirar hacia la curva: con la base de la nave (morro +Z, arriba +Y,
# derecha -X), +rot alrededor de arriba lleva el morro a la izquierda (+X) y
# +rot alrededor de mirar x arriba lo lleva arriba.
func _initialize() -> void:
	var mirar := Vector3(0, 0, 1)
	var arriba := Vector3.UP
	var izq := Vector3(1, 0, 0)
	var g := mirar.rotated(arriba, 0.2)
	print("guinada +0.2 -> hacia la izquierda: ", g.dot(izq) > 0.0)
	var eje := mirar.cross(arriba).normalized()
	var c := mirar.rotated(eje, 0.1)
	print("cabeceo +0.1 -> hacia arriba: ", c.dot(arriba) > 0.0)
	quit()
