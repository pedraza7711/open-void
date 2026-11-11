extends SceneTree

# Banco del asiento sobre el terreno (scripts/AsientoNave.gd).
#
# Busca sitios reales del planeta (semilla 3.7, mar 0.30, radio 7000) y
# compara la pose que da el servidor -origen 3 u sobre el suelo del centro,
# recta a la vertical radial- con la asentada:
#   - separacion de cada pie con el suelo (0 = apoyado)
#   - hueco minimo entre la panza y el relieve (negativo = lo atraviesa)
#
# SIN_ASIENTO=1 mide solo la pose del servidor, para ver el fallo.

const TERRENO = preload("res://scripts/PlanetTerrain.gd")
const ASIENTO = preload("res://scripts/AsientoNave.gd")
const R := 7000.0
const SEMILLA := 3.7
const MAR := 0.30

func _suelo(d: Vector3) -> float:
	return TERRENO.surface_radius(d, R, SEMILLA, MAR)


func _initialize() -> void:
	# Sin servidor: un banco no debe darse de alta en la partida.
	OS.set_environment("NAVES_SERVIDOR", "ws://127.0.0.1:1")
	var inst := (load("res://assets/naves/freelancer_max.glb") as PackedScene).instantiate() as Node3D
	var casco := inst.find_child("Freelancer_Exterior", true, false) as MeshInstance3D
	var xf := Transform3D.IDENTITY
	var n: Node = casco
	while n != null and n != inst:
		xf = (n as Node3D).transform * xf
		n = n.get_parent()
	var raiz := Transform3D(Basis(Vector3(-1, 0, 0), Vector3(0, 1, 0), Vector3(0, 0, -1)), Vector3(0, -3, 0))
	var panza := ASIENTO.panza(casco.mesh, raiz * xf)
	var gruesa := ASIENTO.panza(casco.mesh, raiz * xf, 3.0)
	print("puntos de panza: ", panza.size())
	var pies: Array = ASIENTO.PIES_FREELANCER.values()
	var suelo := Callable(self, "_suelo")
	var sin := OS.get_environment("SIN_ASIENTO") == "1"

	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var casos := 0
	var peor_pie_antes := 0.0
	var peor_pie_despues := 0.0
	var peor_panza_antes := INF
	var peor_panza_despues := INF
	var tiempo := 0
	var tocan := {}
	var inestables := 0
	var intentos := 0
	while casos < 60 and intentos < 20000:
		intentos += 1
		var d := Vector3(rng.randfn(), rng.randfn(), rng.randfn()).normalized()
		if TERRENO.elevation(d, SEMILLA) <= MAR + 0.01:
			continue
		# Solo sitios donde el servidor dejaria posarse pero con relieve.
		var pend := _pendiente(d)
		if pend < 0.12 or pend > 0.45:
			continue
		casos += 1
		var o := d * (_suelo(d) + 3.0)
		var ref := Vector3.UP if absf(d.y) < 0.9 else Vector3.RIGHT
		var morro := ref.cross(d).normalized().rotated(d, rng.randf() * TAU)
		var b := Basis(d.cross(morro).normalized(), d, morro)

		# Pose del servidor
		var pa := _peor_pie(o, b, Basis(), 0.0, pies, [], suelo)
		var ba := _panza_min(o, b, Basis(), 0.0, panza, suelo)
		peor_pie_antes = maxf(peor_pie_antes, pa)
		peor_panza_antes = minf(peor_panza_antes, ba)
		if sin:
			var ap0 := _apoyo(o, b, Basis(), 0.0, pies, [0.0, 0.0, 0.0, 0.0, 0.0], suelo, panza)
			tocan[int(ap0[0])] = int(tocan.get(int(ap0[0]), 0)) + 1
			continue
		var t0 := Time.get_ticks_usec()
		var res: Dictionary = ASIENTO.calcula(o, b, Vector3.ZERO, suelo, pies, panza, gruesa)
		tiempo += Time.get_ticks_usec() - t0
		var pd := _peor_pie(o, b, res["giro"], res["alza"], pies, res["patas"], suelo)
		var bd := _panza_min(o, b, res["giro"], res["alza"], panza, suelo)
		peor_pie_despues = maxf(peor_pie_despues, pd)
		peor_panza_despues = minf(peor_panza_despues, bd)
		var ap := _apoyo(o, b, res["giro"], res["alza"], pies, res["patas"], suelo, panza)
		tocan[int(ap[0])] = int(tocan.get(int(ap[0]), 0)) + 1
		if not ap[1]:
			inestables += 1
		if casos <= 6 or not ap[1] or int(ap[0]) < 4:
			print("caso %d pendiente %.2f  pie %.2f -> %.2f  panza %.2f -> %.2f  alza %.2f  tocan %d %s  patas %s" % [
				casos, pend, pa, pd, ba, bd, res["alza"], ap[0], "estable" if ap[1] else "INESTABLE", str(res["patas"])])

	print("casos: ", casos)
	print("PEOR PIE (separacion al suelo, m): antes %.2f  despues %.2f" % [peor_pie_antes, peor_pie_despues])
	print("PEOR PANZA (hueco con el relieve, m): antes %.2f  despues %.2f" % [peor_panza_antes, peor_panza_despues])
	if not sin:
		print("coste medio del calculo: %.2f ms" % (tiempo / 1000.0 / maxf(casos, 1)))
	print("patas apoyadas (n: casos): ", tocan, "   inestables: ", inestables)
	var bien_apoyadas := int(tocan.get(4, 0)) + int(tocan.get(5, 0))
	# Lo que se exige: la panza NUNCA atraviesa el relieve, y en tres de cada
	# cuatro sitios apoyan cuatro patas o cinco. Que las cinco toquen siempre no
	# es posible: sobre una cresta o con una joroba bajo la panza un cuerpo
	# rigido se apoya en un lado (medido: 7 de 60 sitios, todos con joroba).
	var ok := peor_panza_despues > 0.0 and bien_apoyadas >= casos * 3 / 4
	if sin:
		ok = peor_panza_antes > 0.0 and bien_apoyadas >= casos * 3 / 4
	print("RESULTADO: ", "BIEN" if ok else "MAL")
	quit(0 if ok else 1)


func _pendiente(d: Vector3) -> float:
	var nrm := TERRENO.surface_normal(d, R, SEMILLA, MAR)
	return acos(clampf(nrm.dot(d), -1.0, 1.0))


# Mayor separacion (en valor absoluto) entre un pie y el suelo. El pie baja
# con su pata `ext`.
func _peor_pie(o: Vector3, b: Basis, giro: Basis, alza: float, pies: Array, ext: Array, suelo: Callable) -> float:
	var arriba := o.normalized()
	var bg := giro * b
	var peor := 0.0
	for i in pies.size():
		var e: float = float(ext[i]) if i < ext.size() else 0.0
		var p: Vector3 = o + arriba * alza + bg * ((pies[i] as Vector3) - Vector3(0, e, 0))
		var h := p.length() - float(suelo.call(p.normalized()))
		peor = maxf(peor, absf(h))
	return peor


func _panza_min(o: Vector3, b: Basis, giro: Basis, alza: float, panza: PackedVector3Array, suelo: Callable) -> float:
	var arriba := o.normalized()
	var bg := giro * b
	var m := INF
	for q in panza:
		var p: Vector3 = o + arriba * alza + bg * q
		m = minf(m, p.length() - float(suelo.call(p.normalized())))
	return m


# [patas en el suelo, estable]: estable si al menos tres tocan y el centro de
# masas (origen del pivote) cae dentro del poligono que forman.
func _apoyo(o: Vector3, b: Basis, giro: Basis, alza: float, pies: Array, ext: Array, suelo: Callable,
		panza: PackedVector3Array) -> Array:
	var arriba := o.normalized()
	var bg := giro * b
	var puntos := PackedVector2Array()
	for i in pies.size():
		var e: float = float(ext[i])
		var f: Vector3 = pies[i]
		var p: Vector3 = o + arriba * alza + bg * (f - Vector3(0, e, 0))
		var h := p.length() - float(suelo.call(p.normalized()))
		if absf(h) < 0.05:
			puntos.append(Vector2(f.x, f.z))
	var patas := puntos.size()
	# La panza descansando sobre una joroba tambien sostiene (sin atravesarla).
	for q in panza:
		var p: Vector3 = o + arriba * alza + bg * q
		if p.length() - float(suelo.call(p.normalized())) < ASIENTO.HOLGURA_PANZA + 0.05:
			puntos.append(Vector2(q.x, q.z))
	if puntos.size() < 3:
		return [patas, false]
	var casco := Geometry2D.convex_hull(puntos)
	return [patas, Geometry2D.is_point_in_polygon(Vector2.ZERO, casco)]
