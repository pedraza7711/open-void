extends SceneTree
# Geometria de las pantallas de la cabina de la Freelancer (coords del .glb):
# la cara grande que mira al ojo del piloto, su centro, ejes y tamaño.
const OJO := Vector3(0.0, 3.9, -13.75)
func _initialize() -> void:
	_e.call_deferred()

func _e() -> void:
	var raiz: Node3D = (load("res://assets/naves/freelancer_max.glb") as PackedScene).instantiate()
	get_root().add_child(raiz)
	for mi in raiz.find_children("*", "MeshInstance3D", true, false):
		var m: Mesh = (mi as MeshInstance3D).mesh
		var t: Transform3D = (mi as MeshInstance3D).global_transform
		for s in m.get_surface_count():
			var mat := m.surface_get_material(s)
			var nom := mat.resource_name if mat else ""
			if not nom.begins_with("FL_Pantalla"):
				continue
			var arr := m.surface_get_arrays(s)
			var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
			var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
			var n := idx.size() / 3
			var por_v := {}
			var clave := func(p: Vector3) -> String: return "%.3f,%.3f,%.3f" % [p.x, p.y, p.z]
			for f in n:
				for k in 3:
					var c: String = clave.call(v[idx[f*3+k]])
					if not por_v.has(c): por_v[c] = []
					por_v[c].append(f)
			var visto := {}
			for f in n:
				if visto.has(f): continue
				var cola := [f]; visto[f] = true
				var caras := []
				while cola.size() > 0:
					var g = cola.pop_back(); caras.append(g)
					for k in 3:
						for h in por_v[clave.call(v[idx[g*3+k]])]:
							if not visto.has(h): visto[h] = true; cola.append(h)
				if caras.size() > 12: continue
				# normales por area
				var normales := {}
				var pts := []
				for g in caras:
					var a: Vector3 = t * v[idx[g*3]]; var b: Vector3 = t * v[idx[g*3+1]]; var c2: Vector3 = t * v[idx[g*3+2]]
					pts.append_array([a, b, c2])
					var cr := (b - a).cross(c2 - a)
					var nn := cr.normalized()
					var k2 := "%.2f,%.2f,%.2f" % [nn.x, nn.y, nn.z]
					if not normales.has(k2): normales[k2] = [nn, 0.0]
					normales[k2][1] += cr.length() * 0.5
				var centro := Vector3.ZERO
				for p in pts: centro += p
				centro /= pts.size()
				var mejor := Vector3.ZERO
				var mejor_a := 0.0
				for k3 in normales:
					var nn2: Vector3 = normales[k3][0]
					if nn2.dot(OJO - centro) <= 0.0: continue
					if normales[k3][1] > mejor_a:
						mejor_a = normales[k3][1]; mejor = nn2
				var u := Vector3.UP.cross(mejor)
				if u.length() < 0.2: u = Vector3(1, 0, 0) if absf(mejor.x) < 0.9 else Vector3(0, 0, 1)
				u = u.normalized()
				# u apunta a la derecha del que mira la pantalla (mirando a -mejor)
				var vv := mejor.cross(u).normalized()
				var mn := Vector3(INF, INF, INF); var mx := -mn
				for p in pts:
					var d: Vector3 = p - centro
					var q := Vector3(d.dot(u), d.dot(vv), d.dot(mejor))
					mn = mn.min(q); mx = mx.max(q)
				var cara: Vector3 = centro + u * (mn.x + mx.x) * 0.5 + vv * (mn.y + mx.y) * 0.5 + mejor * mx.z
				print("%s|%s|cara %s|n %s|u %s|v %s|%.3f x %.3f" % [mi.name, nom, cara, mejor, u, vv, mx.x - mn.x, mx.y - mn.y])
	quit()
