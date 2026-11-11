extends SceneTree

# El CABLEADO del ambiente dentro del juego:
#
#     "E:/godot naves/Godot_v4.7.2-stable_win64.exe" --headless \
#         --path "E:/naves mmo/client" --script tests/ambiente_juego.gd
#
# El banco de fotos monta AmbientePlaneta a mano y le pasa los pesos ya
# calculados, asi que prueba el EFECTO pero no la cañeria: de donde saca
# ShipController la semilla del planeta, si la salpicadura se enciende
# donde debe, y si al salir de la atmosfera se apaga.
#
# Importa porque esa cañeria ya fallo una vez de la misma forma con la
# lluvia: el efecto estaba bien y no llovia nunca porque se preguntaba
# por las ciudades con el id equivocado, y el banco de entonces solo
# probaba el caso negativo.
#
# En concreto: el servidor manda `terrainSeed` y `seaLevel` dentro del
# estado de CADA nave, pero para una nave de jugador no los rellena
# nunca y llegan a cero. Con semilla cero el bioma clasificado no es el
# del planeta que se esta sobrevolando.

const ESCENA := "res://scenes/Ship.tscn"
const Ambiente = preload("res://scripts/AmbientePlaneta.gd")

var fallos := 0
# El arbol se construye en _initialize, pero los _ready de los nodos que
# se cuelgan alli no han corrido todavia: hace falta dejar pasar un
# fotograma. Por eso las comprobaciones van en _process y no seguidas.
var _nave: Node3D = null
var _planeta: Node3D = null
var _hecho := false


func comprueba(nombre: String, cond: bool, detalle: String = "") -> void:
	if cond:
		print("  OK   ", nombre, "   ", detalle)
	else:
		fallos += 1
		print("  MAL  ", nombre, "   ", detalle)


func _initialize() -> void:
	var escena: PackedScene = load(ESCENA)
	var raiz := Node3D.new()
	get_root().add_child(raiz)

	# --- El planeta ---
	# Los numeros de Jita Prime I, tal como los define el servidor.
	var planeta: Node3D = escena.instantiate()
	planeta.name = "Planeta"
	raiz.add_child(planeta)
	planeta.entity_type = "planet"
	planeta.terrain_seed = 3.7
	planeta.sea_level = 0.30
	planeta.planet_radius = 7000.0
	planeta.planet_type = "terrestrial"

	# --- La nave del jugador ---
	var nave: Node3D = escena.instantiate()
	nave.name = "Nave"
	raiz.add_child(nave)
	nave.setup("player_1", "PRUEBA", true)
	# Se le cuelga el planeta a mano: _busca_planeta va por
	# /root/Main.active_ships, que aqui no existe.
	nave._planeta_actitud = planeta
	_nave = nave
	_planeta = planeta


func _process(_delta: float) -> bool:
	if _hecho:
		return true
	_hecho = true
	var nave := _nave

	comprueba("la nave monta el ambiente", nave.ambiente != null)
	comprueba("la nave monta la salpicadura", nave.salpicadura != null)
	if nave.ambiente == null or nave.salpicadura == null:
		_fin()
		return true

	# Direcciones de bioma puro, sacadas de tests/ambiente_bioma.gd.
	var nieve := Vector3(0.1487, -0.9889, 0.0).normalized()
	var desierto := Vector3(0.8902, -0.4556, 0.0).normalized()
	var agua := Vector3(-0.0605, -0.9889, 0.1358).normalized()

	print("")
	print("--- El bioma de debajo llega al ambiente ---")
	_pon(nave, nieve, 60, 10.0)
	comprueba("sobre nieve domina la nieve", _domina(nave, "nieve"),
		_resumen(nave))
	_pon(nave, desierto, 60, 10.0)
	comprueba("sobre desierto domina el desierto", _domina(nave, "desierto"),
		_resumen(nave))
	_pon(nave, agua, 60, 10.0)
	comprueba("sobre el mar domina el agua", _domina(nave, "agua"),
		_resumen(nave))

	print("")
	print("--- La semilla sale del PLANETA, no del estado de la nave ---")
	# Con semilla cero -que es lo que el servidor manda en el estado de
	# una nave de jugador- el bioma bajo una misma direccion es otro. Si
	# el ambiente coincidiera con el de semilla cero, seria senal de que
	# se esta leyendo del sitio equivocado.
	#
	# La direccion NO se elige a mano: se busca donde los dos ajustes
	# discrepen de verdad. La primera version usaba el punto de nieve, y
	# alli las dos semillas dan nieve = 1: la prueba fallaba por medir en
	# un sitio donde no hay nada que distinguir, no por un fallo real.
	var testigo := _mas_discrepante()
	nave.terrain_seed = 0.0
	nave.sea_level = 0.0
	_pon(nave, testigo, 60, 10.0)
	var con_planeta: Dictionary = nave.ambiente.pesos().duplicate()
	var con_cero: Dictionary = Ambiente.clasifica_comarca(testigo, 0.0, 0.0, 7000.0, 0.70)
	var distintos := _distancia(con_planeta, con_cero) > 0.4
	comprueba("no se usa la semilla del estado de la nave", distintos,
		"distancia entre ambos ajustes: %.2f" % _distancia(con_planeta, con_cero))

	print("")
	print("--- La salpicadura ---")
	_pon(nave, agua, 8, 90.0)
	comprueba("rasante y rapido sobre el mar salpica",
		nave.salpicadura.mojado() > 0.3, "mojado=%.2f" % nave.salpicadura.mojado())
	# Mismo sitio, misma velocidad, pero por encima del techo.
	_pon(nave, agua, 200, 90.0)
	comprueba("alto sobre el mar no salpica",
		nave.salpicadura.mojado() < 0.05, "mojado=%.2f" % nave.salpicadura.mojado())
	# Mismo sitio y misma altura, pero parado.
	_pon(nave, agua, 8, 5.0)
	comprueba("despacio sobre el mar no salpica",
		nave.salpicadura.mojado() < 0.05, "mojado=%.2f" % nave.salpicadura.mojado())
	# Rasante y rapido, pero sobre tierra firme.
	_pon(nave, desierto, 8, 90.0)
	comprueba("rasante sobre el desierto no salpica",
		nave.salpicadura.mojado() < 0.05, "mojado=%.2f" % nave.salpicadura.mojado())

	print("")
	print("--- Fuera de la atmosfera se apaga ---")
	_pon(nave, nieve, 60, 10.0)
	nave.is_in_atmosphere = false
	_asienta(nave, 6.0)
	comprueba("en el espacio no hay ambiente", nave.ambiente.fuerza() < 0.02,
		"fuerza=%.2f" % nave.ambiente.fuerza())

	_fin()
	return true


# Coloca la nave sobre una direccion del planeta y deja que el ambiente
# se asiente. El suavizado son segundos, no fotogramas: forzarlo por
# pasos daria un valor a medio camino y la prueba mediria el suavizado
# en vez del bioma.
func _pon(nave: Node3D, n: Vector3, altitud: int, velocidad: float) -> void:
	nave.is_in_atmosphere = true
	nave.arriba_servidor = n
	nave.altitude = altitud
	nave.current_speed = velocidad
	_asienta(nave, 8.0)


func _asienta(nave: Node3D, segundos: float) -> void:
	var paso := 0.1
	var n := int(segundos / paso)
	for i in range(n):
		# _t_ambiente a cero fuerza la reclasificacion en cada paso: sin
		# esto solo se reevaluaria cada 0,35 s de reloj, que aqui no
		# corre.
		nave._t_ambiente = 0.0
		nave.actualiza_ambiente(paso)
		nave.ambiente._process(paso)
		nave.salpicadura._process(paso)


# Direccion donde el bioma con la semilla del planeta y el bioma con
# semilla cero mas se diferencian. Es el testigo con el que se puede
# distinguir de donde salen los numeros.
func _mas_discrepante() -> Vector3:
	var mejor := Vector3.UP
	var v := -1.0
	var pasos := 40
	for i in range(pasos):
		var y := -1.0 + 2.0 * (float(i) + 0.5) / float(pasos)
		var r := sqrt(maxf(0.0, 1.0 - y * y))
		for j in range(pasos * 2):
			var a := TAU * float(j) / float(pasos * 2)
			var n := Vector3(r * cos(a), y, r * sin(a))
			var d := _distancia(
				Ambiente.clasifica_comarca(n, 3.7, 0.30, 7000.0, 0.70),
				Ambiente.clasifica_comarca(n, 0.0, 0.0, 7000.0, 0.70))
			if d > v:
				v = d
				mejor = n
	return mejor


func _distancia(a: Dictionary, b: Dictionary) -> float:
	var s := 0.0
	for k in a:
		s += absf(float(a[k]) - float(b.get(k, 0.0)))
	return s


func _domina(nave: Node3D, clave: String) -> bool:
	var p: Dictionary = nave.ambiente.pesos()
	var mejor := ""
	var v := -1.0
	for k in p:
		if float(p[k]) > v:
			v = float(p[k])
			mejor = str(k)
	return mejor == clave


func _resumen(nave: Node3D) -> String:
	var p: Dictionary = nave.ambiente.pesos()
	var partes: Array[String] = []
	for k in ["nieve", "desierto", "agua", "roca", "verde"]:
		partes.append("%s=%.2f" % [k, float(p[k])])
	return " ".join(partes)


func _fin() -> void:
	print("")
	print("TODO CORRECTO" if fallos == 0 else "%d FALLOS" % fallos)
	quit(0 if fallos == 0 else 1)
