extends SceneTree
const T = preload("res://scripts/PlanetTerrain.gd")

# Compara el coste de sacar la normal con diferencias finitas propias
# (3 evaluaciones extra por vertice) frente a sacarla de los vecinos de
# la rejilla, que ya estan calculados.
func _initialize() -> void:
	var R := 7000.0; var sd := 3.7; var sea := 0.30
	var center := Vector3(-0.2756, 0.4933, 0.8251).normalized()
	for res in [128, 256, 384]:
		var half_size := 3457.0
		var ha := half_size / R
		var step := (ha * 2.0) / float(res - 1)
		var cell := (half_size * 2.0) / float(res - 1)
		var up := Vector3.UP if absf(center.y) < 0.9 else Vector3.RIGHT
		var tg := up.cross(center).normalized()
		var bt := center.cross(tg)

		var verts := PackedVector3Array(); verts.resize(res * res)
		var t0 := Time.get_ticks_usec()
		for j in range(res):
			var v := -ha + float(j) * step
			for i in range(res):
				var u := -ha + float(i) * step
				var d := (center + tg * u + bt * v).normalized()
				verts[j * res + i] = d * T.surface_radius_lod(d, R, sd, sea, cell)
		var t1 := Time.get_ticks_usec()
		var normals := PackedVector3Array(); normals.resize(res * res)
		for j in range(res):
			for i in range(res):
				var idx: int = j * res + i
				var l: int = idx if i == 0 else idx - 1
				var r: int = idx if i == res - 1 else idx + 1
				var dn: int = idx if j == 0 else idx - res
				var upi: int = idx if j == res - 1 else idx + res
				var nrm := (verts[r] - verts[l]).cross(verts[upi] - verts[dn]).normalized()
				if nrm.dot(verts[idx]) < 0.0:
					nrm = -nrm
				normals[idx] = nrm
		var t2 := Time.get_ticks_usec()
		print("res %d: posiciones %.1f ms + normales por vecinos %.1f ms = %.1f ms" % [
			res, (t1 - t0) / 1000.0, (t2 - t1) / 1000.0, (t2 - t0) / 1000.0])
	quit()
