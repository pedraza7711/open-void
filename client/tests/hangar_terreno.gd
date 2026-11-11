extends SceneTree

# El terreno no puede entrar en el hangar:
#
#     "E:/godot naves/Godot_v4.7.2-stable_win64.exe" --headless \
#         --path "E:/naves mmo/client" --script tests/hangar_terreno.gd
#
# El hangar se entierra 34 unidades bajo la cubierta de la ciudad y el
# terreno NO se aplana ahi -no se puede: la funcion esta replicada en el
# servidor-, asi que el relieve pasaba por en medio de la bahia. Se veia
# como una loma verde a la altura de la cintura, dentro del hangar.
#
# Lo que se comprueba es que el rebaje del parche deja libre TODO el
# hueco del hangar, y que fuera del talud no cambia ni una unidad: si
# cambiara se abriria una rendija por debajo del faldon de la ciudad y
# se veria el interior desde fuera.

const Superficie = preload("res://scripts/PlanetSurface.gd")
const Hangar = preload("res://scripts/HangarCiudad.gd")
const Ciudad = preload("res://scripts/PlanetCity.gd")
const Terreno = preload("res://scripts/PlanetTerrain.gd")

# Medio lado del hangar en el mundo, con margen: el modelo mide 31 de
# lado, o sea 15,5 a cada lado, por la escala.
const MEDIO_LADO := 17.0 * Hangar.ESCALA

var fallos := 0


func comprueba(nombre: String, cond: bool, detalle: String = "") -> void:
	if cond:
		print("  OK   ", nombre, "   ", detalle)
	else:
		fallos += 1
		print("  MAL  ", nombre, "   ", detalle)


func _initialize() -> void:
	var ruta := OS.get_environment("CIUDADES")
	if ruta == "":
		print("Hace falta CIUDADES=<json volcado del servidor>")
		quit(2)
		return
	var f := FileAccess.open(ruta, FileAccess.READ)
	var lista = JSON.parse_string(f.get_as_text())
	if not (lista is Array) or lista.is_empty():
		print("El volcado no trae ciudades")
		quit(2)
		return

	var radio := float(OS.get_environment("RADIO")) if OS.get_environment("RADIO") != "" else 7000.0
	var semilla := float(OS.get_environment("SEMILLA")) if OS.get_environment("SEMILLA") != "" else 3.7
	var mar := float(OS.get_environment("MAR")) if OS.get_environment("MAR") != "" else 0.30

	var sup: Node3D = Superficie.new()
	get_root().add_child(sup)
	sup.planet_radius = radio
	sup.sea_level = mar
	sup.terrain_seed = semilla
	sup.set_ciudades(lista)
	# El rebaje real se aplica con la lista FILTRADA que se le pasa al
	# hilo; aqui se prueban todas, que es el caso de estar sobre una.
	sup._job_reb_dir = sup._reb_dir
	sup._job_reb_tope = sup._reb_tope
	sup._job_reb_r0 = sup._reb_r0
	sup._job_reb_r1 = sup._reb_r1

	# Techo de la bahia: el suelo del hangar esta a esta profundidad bajo
	# la cubierta, y el terreno tiene que quedar por debajo.
	var hondo: float = (Hangar.CIMA_MODELO + Hangar.HUNDIMIENTO) * Hangar.ESCALA

	for c in lista:
		var dir := Vector3(float(c["nx"]), float(c["ny"]), float(c["nz"])).normalized()
		var deck := float(c["deckRadius"])
		var plat := float(c.get("platformRadius", 170.0))
		print("")
		print("--- ", c.get("name", "?"), " ---")

		var eje := Vector3.UP if absf(dir.y) < 0.9 else Vector3.RIGHT
		var t := eje.cross(dir).normalized()
		var b := dir.cross(t)

		# 1) Dentro del hueco del hangar no puede quedar terreno.
		var peor := -1e9
		var peor_bruto := -1e9
		for i in range(-10, 11):
			for j in range(-10, 11):
				var u: float = float(i) / 10.0 * MEDIO_LADO / radio
				var v: float = float(j) / 10.0 * MEDIO_LADO / radio
				var d := (dir + t * u + b * v).normalized()
				var bruto := Terreno.surface_radius(d, radio, semilla, mar)
				peor_bruto = maxf(peor_bruto, bruto - (deck - hondo))
				var r: float = sup._hunde_bajo_ciudad(d, bruto)
				peor = maxf(peor, r - (deck - hondo))
		comprueba("el terreno no entra en la bahia", peor < 0.0,
			"sobresale %.1f (sin rebaje sobresalia %.1f)" % [peor, peor_bruto])
		comprueba("y antes SI entraba", peor_bruto > 0.0,
			"si esto falla, la prueba no prueba nada: %.1f" % peor_bruto)

		# 1b) Ni la esfera lejana. Se dibuja siempre, hundida bajo el parche,
		# y no pasa por el rebaje: en Avanzada Gamma (Amamake II) su relieve
		# pleno asomaba 9 unidades por encima del suelo de la bahia. Se mide
		# en el vertice de la esfera, con la altura suavizada a su celda y el
		# hundimiento que le manda PlanetSurface con el parche encima.
		var celda: float = TAU * radio / 384.0
		var r0: float = Superficie.HOYO_HANGAR + celda * 1.5
		var r1: float = r0 + celda * 0.5
		var esf := -1e9
		var esf_antes := -1e9
		for i in range(-10, 11):
			for j in range(-10, 11):
				# Los vertices que pueden tocar el hangar: medio lado mas una celda.
				var alcance: float = MEDIO_LADO + celda
				var d := (dir + (t * float(i) + b * float(j)) / 10.0 * alcance / radio).normalized()
				var lod := Terreno.surface_radius_lod(d, radio, semilla, mar, celda)
				var dist: float = d.distance_to(dir) * radio
				var w: float = 1.0 - smoothstep(r0, r1, dist)
				var bias: float = minf(Superficie.FAR_SPHERE_SINK,
					Superficie.FAR_SPHERE_SINK + Superficie.HOYO_ESFERA * w)
				esf = maxf(esf, lod + bias - (deck - hondo))
				esf_antes = maxf(esf_antes, lod + Superficie.FAR_SPHERE_SINK - (deck - hondo))
		comprueba("la esfera lejana no entra en la bahia", esf < -5.0,
			"sobresale %.1f (sin hoyo sobresalia %.1f)" % [esf, esf_antes])

		# 2) Fuera del pie del talud no se toca nada.
		var pie: float = plat + Ciudad.TALUD
		var max_dif := 0.0
		for k in range(24):
			var ang := TAU * float(k) / 24.0
			for dist in [pie, pie + 20.0, pie + 120.0]:
				var a: float = dist / radio
				var d := (dir + (t * cos(ang) + b * sin(ang)) * a).normalized()
				var bruto := Terreno.surface_radius(d, radio, semilla, mar)
				max_dif = maxf(max_dif, absf(sup._hunde_bajo_ciudad(d, bruto) - bruto))
		comprueba("fuera del talud el relieve es el de siempre", max_dif < 0.001,
			"diferencia maxima %.4f" % max_dif)

	print("")
	print("TODO CORRECTO" if fallos == 0 else "%d FALLOS" % fallos)
	quit(0 if fallos == 0 else 1)
