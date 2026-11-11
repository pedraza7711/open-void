extends SceneTree

# Ciudades con edificios modelados (uno por estilo):
#
#     "E:/godot naves/Godot_v4.7.2-stable_win64.exe" --headless \
#         --path "E:/naves mmo/client" --script tests/ciudad_estilos.gd
#
# Comprueba que cada estilo se construye, que planta sus edificios con MultiMesh, que dibuja la
# silueta lejana, que lo que sale cabe en un presupuesto de triangulos y que una ciudad SIN estilo
# sigue levantando los prismas de siempre.

const Ciudad = preload("res://scripts/PlanetCity.gd")
const R := 7000.0
const SEED := 3.7
const SEA := 0.30
const TRIS_MAX := 2500000

var fallos := 0

func comprueba(n: String, c: bool, d: String = "") -> void:
	if not c:
		fallos += 1
	print("  %s  %s%s" % ["OK " if c else "MAL", n, ("   " + d) if d != "" else ""])


func _process(_d: float) -> bool:
	for estilo in ["adobe", "marmol", "cristal", "generica", "basalto", ""]:
		_estilo(estilo)
	print("")
	print("TODO CORRECTO" if fallos == 0 else str(fallos) + " COMPROBACIONES FALLIDAS")
	quit(0 if fallos == 0 else 1)
	return true


func _estilo(estilo: String) -> void:
	print("--- estilo '", estilo, "' ---")
	var datos := [{
		"name": "Banco", "seed": 0.42, "estilo": estilo,
		"nx": 0.0, "ny": 1.0, "nz": 0.0,
		"deckRadius": R + 120.0, "baseRadius": R + 80.0,
		"cityRadius": 900.0, "padRadius": 110.0, "platformRadius": 170.0,
	}]
	var t0 := Time.get_ticks_usec()
	var ciudad: Node3D = Ciudad.new()
	get_root().add_child(ciudad)
	ciudad.setup(R, datos, Vector3(0.302, -0.822, 0.483), SEED, SEA)
	while ciudad._en_obra.size() > 0:
		OS.delay_msec(5)
		ciudad._recoge_obra()
	var ms := float(Time.get_ticks_usec() - t0) / 1000.0

	var mms := ciudad.find_children("Edificios_*", "MultiMeshInstance3D", true, false)
	var sil := ciudad.find_child("Siluetas", true, false) as MeshInstance3D
	var instancias := 0
	var tris := 0
	for n in mms:
		var mm := (n as MultiMeshInstance3D).multimesh
		instancias += mm.instance_count
		var arr := mm.mesh.surface_get_arrays(0)
		tris += mm.instance_count * ((arr[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3)
	print("  construir: %.0f ms   tipos: %d   edificios: %d   triangulos: %d" % [ms, mms.size(), instancias, tris])

	if estilo == "":
		comprueba("sin estilo no hay modelos ni siluetas ni mobiliario", mms.is_empty() and sil == null and ciudad.find_children("Mobiliario_*", "MultiMeshInstance3D", true, false).is_empty())
		var g := ciudad.find_child("Geometria", true, false) as MeshInstance3D
		comprueba("y la geometria de prismas tiene edificios", g != null and g.mesh != null and g.mesh.get_aabb().size.y > 60.0)
	else:
		comprueba("planta edificios modelados", instancias > 150, str(instancias))
		comprueba("de varios tipos", mms.size() >= 5, str(mms.size()))
		comprueba("cabe en el presupuesto de triangulos", tris < TRIS_MAX, str(tris))
		comprueba("tiene silueta lejana", sil != null and sil.mesh != null and sil.mesh.get_surface_count() > 0)
		comprueba("con rango de visibilidad", sil.visibility_range_begin > 0.0 and (mms[0] as MultiMeshInstance3D).visibility_range_end > sil.visibility_range_begin)
		var alto := 0.0
		for n in mms:
			var mm2 := (n as MultiMeshInstance3D).multimesh
			for i in range(mm2.instance_count):
				var t := mm2.get_instance_transform(i)
				alto = maxf(alto, t.origin.y + mm2.mesh.get_aabb().end.y * t.basis.y.length())
		comprueba("y hay torres altas", alto > 150.0, "%.0f" % alto)
		# El color de vertice del modelo llega con su alfa (luz propia): sin el, el shader no
		# tendria ventanas que encender.
		var arr := (mms[0] as MultiMeshInstance3D).multimesh.mesh.surface_get_arrays(0)
		var col = arr[Mesh.ARRAY_COLOR]
		var con_alfa := false
		if col != null:
			for c in col:
				if c.a > 0.05 and c.a < 0.9:
					con_alfa = true
					break
		comprueba("los modelos traen color de vertice con alfa de ventanas", con_alfa)
		# Mobiliario urbano y plazas.
		var cuenta := {}
		for n in ciudad.find_children("Mobiliario_*", "MultiMeshInstance3D", true, false):
			var cat := str(n.name).split("_")[1]
			cuenta[cat] = int(cuenta.get(cat, 0)) + (n as MultiMeshInstance3D).multimesh.instance_count
		print("  mobiliario: ", cuenta)
		comprueba("farolas a los lados de las calles", int(cuenta.get("farola", 0)) > 300, str(cuenta.get("farola", 0)))
		comprueba("arboles y bancos", int(cuenta.get("arbol", 0)) > 50 and int(cuenta.get("banco", 0)) > 10)
		var plazas: Array = (ciudad.get_child(0) as Node3D).get_meta("plazas", [])
		comprueba("hay plazas, cada una con su centro y sus puestos", plazas.size() >= 3 and int(cuenta.get("centro", 0)) == plazas.size() and int(cuenta.get("puesto", 0)) == plazas.size() * 4, "%d plazas" % plazas.size())
		# Trastos de azotea (CyberScape): en los estilos que los llevan, y pegados a su edificio.
		var azo := ciudad.find_children("Azotea_*", "MultiMeshInstance3D", true, false)
		var n_azo := 0
		var mastiles := 0
		for n in azo:
			n_azo += (n as MultiMeshInstance3D).multimesh.instance_count
			if str(n.name).contains("mastil"):
				mastiles += (n as MultiMeshInstance3D).multimesh.instance_count
		print("  azotea: %d trastos (%d mastiles) en %d piezas" % [n_azo, mastiles, azo.size()])
		if Ciudad.AZOTEA_ESTILOS.has(estilo):
			comprueba("hay trastos en las azoteas", n_azo > 100, str(n_azo))
			comprueba("los mastiles segun estilo", (mastiles == 0) == (estilo == "adobe"), str(mastiles))
			# Cada trasto guarda su sitio relativo a su edificio (para que el editor lo arrastre): en
			# unidades del modelo tiene que caer encima, dentro de su planta y su altura.
			var bien := 0
			var mal := 0
			for n in mms:
				var caja: AABB = n.multimesh.mesh.get_aabb().grow(0.5)
				var hijos: Dictionary = n.get_meta("azotea", {})
				for k in hijos:
					for e in hijos[k]:
						var o: Vector3 = (e[2] as Transform3D).origin
						if o.y > 8.0 and caja.has_point(o):
							bien += 1
						else:
							mal += 1
			comprueba("cada trasto esta encima de su edificio", bien == n_azo and mal == 0, "%d bien, %d mal" % [bien, mal])
		else:
			comprueba("sin trastos de azotea en este estilo", n_azo == 0)
	ciudad.queue_free()
