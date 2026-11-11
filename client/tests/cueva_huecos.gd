extends SceneTree

# ¿Se ve el cielo por las juntas de las piezas de una cueva? Sin ventana:
#     node server/tests/_cueva_muestra.js
#     godot --headless --path client --script tests/cueva_huecos.gd
# Monta el interior de cada cueva del planeta del inicio y, desde la línea central de cada pieza y de
# cada junta (a la altura de los ojos y a los lados), tira rayos en todas direcciones contra la propia
# colisión de las piezas (la misma malla que se ve). Un rayo que no da con nada en 80 m sale por un
# hueco: bajo tierra, por ahí se vería el cielo.

const CUEVAS := preload("res://scripts/CuevasPlaneta.gd")
const RAYOS := 400
const LARGO := 80.0
const MAX_CUEVAS := 12

var _fallos := 0


func _comprueba(txt: String, ok: bool) -> void:
	if not ok:
		_fallos += 1
	print(("OK " if ok else "MAL ") + txt)


func _initialize() -> void:
	_corre.call_deferred()


func _dirs() -> Array:
	var out := []
	var oro := PI * (3.0 - sqrt(5.0))
	for i in RAYOS:
		var y := 1.0 - (i + 0.5) / RAYOS * 2.0
		var r := sqrt(1.0 - y * y)
		out.append(Vector3(cos(oro * i) * r, y, sin(oro * i) * r))
	return out


func _corre() -> void:
	var m = JSON.parse_string(FileAccess.get_file_as_string("res://tests/_cueva_muestra.json"))
	var todas: Array = m["todas"]
	var planeta := Node3D.new()
	root.add_child(planeta)
	var cv = CUEVAS.new()
	cv._apagado = true
	cv.setup(float(m["planeta"]["radius"]), todas)
	planeta.add_child(cv)
	var dirs := _dirs()
	var vistas := {}
	for c in todas.slice(0, MAX_CUEVAS):
		var id := str(c["id"])
		var t0 := Time.get_ticks_msec()
		while not cv._interiores.has(id) and Time.get_ticks_msec() - t0 < 60000:
			cv._monta_interior(id, c)
			await process_frame
		if not cv._interiores.has(id):
			_comprueba("%s: no se monta" % id, false)
			continue
		var nodo: Node3D = cv._interiores[id]["nodo"]
		await physics_frame
		await physics_frame
		var esp := planeta.get_world_3d().direct_space_state
		var piezas: Array = c["plano"]["piezas"]
		var malos := []
		var sitios := {}
		for i in piezas.size():
			var p: Dictionary = piezas[i]
			var o := Vector3(float(p["x"]), float(p["y"]), float(p["z"]))
			var a := float(p["a"])
			var fr := Vector3(-sin(a), 0, -cos(a))
			var la := Vector3(cos(a), 0, -sin(a))
			# la junta con la anterior (un paso a cada lado) y un poco dentro de la pieza
			var puntos := []
			for k in [-0.6, 0.6, 3.0]:
				for s in [-1.4, 0.0, 1.4]:
					for h in [1.0, 1.8]:
						puntos.append([o + fr * k + la * s + Vector3(0, h, 0), k, s, h])
			for pt in puntos:
				var w: Vector3 = nodo.to_global(pt[0])
				# solo los puntos con aire alrededor (no metidos en la roca): abajo hay suelo cerca
				var abajo := esp.intersect_ray(PhysicsRayQueryParameters3D.create(w, w - nodo.global_basis.y * 3.0))
				if abajo.is_empty():
					continue
				var fuga := 0
				var una := Vector3.ZERO
				for d in dirs:
					var hit := esp.intersect_ray(PhysicsRayQueryParameters3D.create(w, w + nodo.global_basis * d * LARGO))
					if hit.is_empty():
						# por la entrada (z = 0 del interior, la que tapa el velo de la boca) no cuenta
						var l: Vector3 = pt[0]
						if d.z > 0.0:
							var e: Vector3 = l + d * (-l.z / d.z)
							if absf(e.x) < 4.5 and e.y > -1.5 and e.y < 8.0:
								continue
						fuga += 1
						una = d
						var sale := _sale(cv._interiores[id]["cajas"], pt[0], d, piezas)
						sitios[sale] = int(sitios.get(sale, 0)) + 1
				if fuga > 0:
					malos.append("%s#%d k%.1f s%.1f h%.1f: %d rayos (p.ej. %s)" % [p["n"], i, pt[1], pt[2], pt[3], fuga, str(una.snapped(Vector3.ONE * 0.01))])
		var nombres := []
		for p in piezas:
			nombres.append(str(p["n"]))
		_comprueba("%s (%s): sin huecos" % [id, ", ".join(nombres)], malos.is_empty())
		for x in malos.slice(0, 4):
			print("     ", x)
		for k in sitios:
			print("     sale por ", k, " (", sitios[k], " rayos)")
		nodo.queue_free()
		cv._interiores.erase(id)
		await process_frame
	print("FIN cueva_huecos: %d fallos" % _fallos)
	quit(0 if _fallos == 0 else 1)


## Por dónde sale de las cajas el rayo que se escapa: la pieza y el punto en su marco (redondeado).
func _sale(cajas: Array, o: Vector3, d: Vector3, piezas: Array) -> String:
	var t := 0.0
	var ult := -1
	while t < LARGO:
		var q := o + d * t
		var en := -1
		for i in cajas.size():
			if (cajas[i] as AABB).has_point(q):
				en = i
		if en < 0:
			break
		ult = en
		t += 0.1
	if ult < 0:
		return "?"
	var p: Dictionary = piezas[ult]
	var q := o + d * t
	var l := Transform3D(Basis(Vector3.UP, float(p["a"])), Vector3(float(p["x"]), float(p["y"]), float(p["z"]))).affine_inverse() * q
	return "%s#%d %s" % [p["n"], ult, str(l.snapped(Vector3.ONE))]
