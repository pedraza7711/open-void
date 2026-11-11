extends SceneTree

# Banco del ambiente por bioma.
#
# Comprueba dos cosas que no se ven en una foto:
#
#  1. Que la clasificacion encuentra los tres biomas que el jugador va a
#     buscar -nieve, desierto y agua- en los DOS mundos, y no solo en el
#     que se probo. Un mundo con el 0% de nieve haria que la niebla
#     blanca no apareciese nunca por mucho que el codigo sea correcto.
#  2. Que el aire de cada bioma es de un color CLARAMENTE distinto. Tres
#     grises no dan sensacion de nada.
#
# Ademas imprime la direccion de cada bioma, que es lo que usa el banco
# de fotos para saber a donde llevar la camara.

const Ambiente = preload("res://scripts/AmbientePlaneta.gd")
const Terreno = preload("res://scripts/PlanetTerrain.gd")

const R := 7000.0

# Los dos mundos que el servidor define, con su linea de nieve.
const MUNDOS := [
	{"nombre": "Jita Prime I", "semilla": 3.7, "mar": 0.30, "nieve": 0.70, "volcanico": false},
	{"nombre": "Aura IV", "semilla": 11.9, "mar": 0.14, "nieve": 0.80, "volcanico": true},
]

var _fallos: Array[String] = []


func _initialize() -> void:
	for m in MUNDOS:
		_mide(m)
	_colores()

	print("")
	if _fallos.is_empty():
		print("PASA: el ambiente por bioma cubre los dos mundos.")
	else:
		for f in _fallos:
			print("MAL: ", f)
	quit(0 if _fallos.is_empty() else 1)


func _mide(m: Dictionary) -> void:
	var semilla: float = m["semilla"]
	var mar: float = m["mar"]
	var linea: float = m["nieve"]

	# Rejilla sobre la esfera, uniforme en area: repartir en latitud a
	# pasos iguales concentra los puntos en los polos y la fraccion de
	# nieve saldria inflada.
	var pasos := 90
	var suma := {"nieve": 0.0, "desierto": 0.0, "agua": 0.0, "roca": 0.0, "verde": 0.0}
	var mejores := {}
	var n_puntos := 0

	for i in range(pasos):
		# y uniforme en [-1, 1] equivale a area uniforme en la esfera.
		var y := -1.0 + 2.0 * (float(i) + 0.5) / float(pasos)
		var r := sqrt(maxf(0.0, 1.0 - y * y))
		for j in range(pasos * 2):
			var a := TAU * float(j) / float(pasos * 2)
			var n := Vector3(r * cos(a), y, r * sin(a))
			var p: Dictionary = Ambiente.clasifica(n, semilla, mar, R, linea)
			n_puntos += 1
			for k in suma:
				suma[k] = float(suma[k]) + float(p[k])
				# Se guarda la direccion donde cada bioma es mas puro:
				# es la que hay que fotografiar.
				if not mejores.has(k) or float(p[k]) > float(mejores[k]["v"]):
					mejores[k] = {"v": float(p[k]), "n": n}

	print("")
	print("=== %s (semilla %.1f, mar %.2f) ===" % [m["nombre"], semilla, mar])
	for k in ["agua", "verde", "desierto", "roca", "nieve"]:
		var frac := float(suma[k]) / float(n_puntos) * 100.0
		var mj: Dictionary = mejores[k]
		var nn: Vector3 = mj["n"]
		var alt := (Terreno.elevation(nn, semilla) - mar) * (R * Terreno.AMPLITUDE_RATIO)
		print("  %-9s %5.1f%%  maximo %.2f en (%.4f, %.4f, %.4f)  alt %+.0f u" % [
			k, frac, float(mj["v"]), nn.x, nn.y, nn.z, alt])

	# Umbral bajo a proposito: no se exige que el mundo sea medio
	# desierto, solo que exista un sitio donde el efecto se vea.
	for k in ["nieve", "desierto", "agua"]:
		if float(mejores[k]["v"]) < 0.8:
			_fallos.append("%s: no hay ningun punto de %s (maximo %.2f)" % [
				m["nombre"], k, float(mejores[k]["v"])])


func _colores() -> void:
	print("")
	print("=== separacion de la paleta ===")
	var claves := ["nieve", "desierto", "agua"]
	for i in range(claves.size()):
		for j in range(i + 1, claves.size()):
			var a: Color = Ambiente.PALETA[claves[i]]["niebla"]
			var b: Color = Ambiente.PALETA[claves[j]]["niebla"]
			var d := Vector3(a.r - b.r, a.g - b.g, a.b - b.b).length()
			print("  %s vs %s: %.2f" % [claves[i], claves[j], d])
			# 0.25 en distancia RGB es aproximadamente el punto en que
			# dos nieblas dejan de poder confundirse en pantalla.
			if d < 0.25:
				_fallos.append("los colores de %s y %s son casi el mismo (%.2f)" % [
					claves[i], claves[j], d])
