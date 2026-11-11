extends SceneTree

# Cuanto ocupa cada comarca de BiomasExtra.gd en un planeta, y cuanto de eso
# es tierra firme. Sirve para ver si un bioma ha quedado entero bajo el mar
# o en un casquete.
#
#   (sin nada)          Rens VI con el reparto de siempre (21 km, 48 regiones)
#   RADIO=<m>           otro radio
#   COMARCAS=<json>     las comarcas de una receta (perfil.comarcas), p.ej.
#                       {"tipos":["pantano","pradera","aurora"],"semilla":12,"libre":25,"tono":0}
#   CENTROS=1           lista cada centro con su tipo
#   COSTE=1             mide los centros que recorre cada pesos() y su tiempo

const PatchTerrain = preload("res://scripts/PlanetTerrain.gd")
const BX = preload("res://scripts/BiomasExtra.gd")

var R := float(OS.get_environment("RADIO")) if OS.get_environment("RADIO") != "" else 21000.0
const SEED := 19.4
const SEA := 0.35


func _initialize() -> void:
	# El catalogo y CLAVES, en el mismo orden.
	var bien := BX.CAT.C.size() == BX.NT and BX.CLAVES.size() == BX.NT
	for t in range(mini(BX.CAT.C.size(), BX.CLAVES.size())):
		if BX.CAT.C[t]["id"] != BX.CLAVES[t]:
			bien = false
			print("MAL  catalogo: hueco %d es %s y CLAVES dice %s" % [t, BX.CAT.C[t]["id"], BX.CLAVES[t]])
	print(("OK   " if bien else "MAL  ") + "catalogo y CLAVES casan (%d comarcas)" % BX.NT)
	var json := OS.get_environment("COMARCAS")
	if json != "":
		var d = JSON.parse_string(json)
		var c := BX.registra(SEED, R, d)
		print("registrado: %d regiones, K %.0f, alabeo x%.2f, alcance %.3f rad, huecos %s, lista %s, polar %d, libre %d %%"
			% [c.n, c.k, c.f, c.alcance, c.huecos, c.lista, c.polar, c.libre])
	var cfg := BX.config(SEED)
	var r_mar: float = R + PatchTerrain.MIN_HEIGHT + SEA * R * PatchTerrain.AMPLITUDE_RATIO
	if OS.get_environment("CENTROS") == "1":
		for i in range(cfg.n):
			var c := BX.centro(i, SEED, cfg)
			var t := BX.tipo(i, c, cfg)
			var alt := (PatchTerrain.surface_radius(c, R, SEED, SEA) - r_mar) / 3.0
			print("centro %2d tipo %-8s y=%.2f alt7000=%.0f" % [i, BX.CLAVES[t] if t >= 0 else "-", c.y, alt])
	var n_pts := 40000
	var area := []
	var tierra := []
	area.resize(BX.NT + 1)
	area.fill(0)
	tierra.resize(BX.NT + 1)
	tierra.fill(0)
	for i in range(n_pts):
		var z := 1.0 - 2.0 * (float(i) + 0.5) / float(n_pts)
		var rr := sqrt(maxf(0.0, 1.0 - z * z))
		var a := float(i) * 2.399963
		var n := Vector3(rr * cos(a), z, rr * sin(a))
		var w: PackedFloat32Array = BX.pesos(n, SEED)
		var t := BX.NT
		for k in range(BX.NT):
			if w[k] > 0.5:
				t = k
		area[t] += 1
		if PatchTerrain.surface_radius(n, R, SEED, SEA) - r_mar > 3.0:
			tierra[t] += 1
	for t in range(BX.NT + 1):
		if t < BX.NT and area[t] == 0:
			continue
		var nombre: String = BX.CLAVES[t] if t < BX.NT else "ninguna"
		print("%-8s area %4.1f %%  tierra %4.1f %%" % [nombre, 100.0 * area[t] / n_pts, 100.0 * tierra[t] / n_pts])
	if OS.get_environment("COSTE") == "1":
		_coste(cfg)
	quit()


# Comprueba que el tramo no se deja fuera ningun centro que pese, comparando
# con la softmax sobre TODOS los centros, y cuanto cuesta.
func _coste(cfg) -> void:
	var peor := 0.0
	var recorridos := 0
	var muestras := 3000
	for j in range(muestras):
		var z := 1.0 - 2.0 * (float(j) + 0.5) / float(muestras)
		var rr := sqrt(maxf(0.0, 1.0 - z * z))
		var a := float(j) * 2.399963 + 0.3
		var n := Vector3(rr * cos(a), z, rr * sin(a))
		var w: PackedFloat32Array = BX.pesos(n, SEED)
		var q := BX.alabeo(n, SEED, cfg.f)
		var tr := BX.tramo(q.y, cfg)
		recorridos += tr.y - tr.x + 1
		var ds := []
		var dmax := -2.0
		for i in range(cfg.n):
			var d := q.dot(BX.centro(i, SEED, cfg))
			ds.append(d)
			dmax = maxf(dmax, d)
		var ref := []
		ref.resize(BX.NT)
		ref.fill(0.0)
		var tot := 0.0
		for i in range(cfg.n):
			var e := exp((float(ds[i]) - dmax) * cfg.k)
			tot += e
			var t := BX.tipo(i, BX.centro(i, SEED, cfg), cfg)
			if t >= 0:
				ref[t] += e
		for t in range(BX.NT):
			peor = maxf(peor, absf(float(ref[t]) / tot - w[t]))
	var t0 := Time.get_ticks_usec()
	for j in range(2000):
		BX.pesos(Vector3(sin(j), cos(j * 0.7), sin(j * 1.3)).normalized(), SEED)
	var us := float(Time.get_ticks_usec() - t0) / 2000.0
	print("tramo: %.1f centros de media (de %d), error max contra todos %s, %.1f us por pesos()"
		% [float(recorridos) / muestras, cfg.n, str(peor), us])
