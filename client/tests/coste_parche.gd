extends SceneTree
const T = preload("res://scripts/PlanetTerrain.gd")

# Coste de reconstruir el parche: hay que saberlo antes de subir la
# resolucion, porque la reconstruccion ocurre en el hilo principal.
func _initialize() -> void:
	var R := 7000.0
	var seed_v := 3.7
	var sea := 0.30
	var center := Vector3(-0.2756, 0.4933, 0.8251).normalized()
	for res in [128, 192, 256]:
		var half_size := 3457.0
		var half_angle := half_size / R
		var step := (half_angle * 2.0) / float(res - 1)
		var cell := (half_size * 2.0) / float(res - 1)
		var up := Vector3.UP if absf(center.y) < 0.9 else Vector3.RIGHT
		var tangent := up.cross(center).normalized()
		var bitangent := center.cross(tangent)
		var t0 := Time.get_ticks_usec()
		var acc := 0.0
		for j in range(res):
			var v := -half_angle + float(j) * step
			for i in range(res):
				var u := -half_angle + float(i) * step
				var d := (center + tangent * u + bitangent * v).normalized()
				acc += T.surface_radius_lod(d, R, seed_v, sea, cell)
				acc += T.surface_normal_lod(d, R, seed_v, sea, cell).y
		var ms := float(Time.get_ticks_usec() - t0) / 1000.0
		print("resolucion %d  vertices %d  tiempo %.1f ms" % [res, res * res, ms])
	quit()
