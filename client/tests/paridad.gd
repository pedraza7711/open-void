extends SceneTree

# PARIDAD DE SUELO: SERVIDOR Y CLIENTE TIENEN QUE VER LO MISMO
#
#     "E:/godot naves/Godot_v4.7.2-stable_win64.exe" --headless \
#         --path "E:/naves mmo/client" --script tests/paridad.gd
#
# --- Parte 1: relieve crudo ---
# Paridad entre PlanetTerrain.gd y server/planet_terrain.js. Imprime los
# mismos puntos que el script de node para compararlos a mano.
#
# --- Parte 2: el suelo de una vivienda ---
# _suelo_bajo() (PilotFPSController.gd) tiene que devolver, dentro de la
# plataforma de una casa, exactamente su deckRadius -ni el terreno, ni
# otra cosa- y fuera, el terreno de siempre. Es la MISMA cuenta que ya
# verifica server/tests/viviendas_suelo.js del lado del servidor: aqui se
# ejercita el codigo real del cliente (el bucle que se añadio a
# _suelo_bajo en esta sesion), no una copia. Es el banco que la propia
# planificacion de housing señalaba como el que impide la divergencia:
# si algun dia _suelo_bajo deja de mirar los mismos campos que manda
# viviendas.js (nx/ny/nz/platformRadius/deckRadius), este banco falla
# aqui, en vez de descubrirse como un piloto flotando o hundido en el
# juego real.

const T = preload("res://scripts/PlanetTerrain.gd")
const PilotFPS = preload("res://scripts/PilotFPSController.gd")

const R := 7000.0
const SEMILLA := 3.7
const MAR := 0.30

var fallos := 0


class FakePlaneta extends Node3D:
	var player_id: String = ""


func comprueba(nombre: String, cond: bool, detalle: String = "") -> void:
	if cond:
		print("  OK   ", nombre, "   ", detalle)
	else:
		fallos += 1
		print("  MAL  ", nombre, "   ", detalle)


func _initialize() -> void:
	print("=== Parte 1: relieve crudo (comparar a mano contra node) ===")
	var pts := [
		Vector3(0, -1, 0), Vector3(1, 0, 0), Vector3(0, 0, 1),
		Vector3(0.35, 0.30, 0.88).normalized(),
		Vector3(-0.62, 0.51, -0.60).normalized(),
		Vector3(0.11, -0.93, 0.35).normalized(),
	]
	for p in pts:
		var r: float = T.surface_radius(p, R, SEMILLA, MAR)
		print("%.6f %.6f %.6f -> %.6f" % [p.x, p.y, p.z, r])

	print("")
	print("=== Parte 2: el suelo de una vivienda ===")


# _suelo_bajo() usa get_node_or_null("/root/NetworkManager"), y una ruta
# absoluta solo funciona con el arbol YA en marcha: llamado desde
# _initialize() -antes de que arranque el bucle principal- Godot lo
# rechaza con "outside the active scene tree". Por eso la prueba de
# verdad se hace en _process(), un fotograma despues, igual que ya hace
# pie_desembarco.gd para el mismo problema.
var _listo := false


func _process(_delta: float) -> bool:
	if _listo:
		return true
	_listo = true
	_prueba_vivienda()
	print("")
	print("TODO CORRECTO" if fallos == 0 else "%d FALLOS" % fallos)
	quit(0 if fallos == 0 else 1)
	return true


func _prueba_vivienda() -> void:
	var red := get_root().get_node_or_null("NetworkManager")
	if red == null:
		comprueba("NetworkManager esta autocargado", false, "sin el, el bucle de casas no se puede probar")
		return

	# Direccion de la casa: la misma que usa server/tests/viviendas_suelo.js
	# para poder comparar los dos bancos a ojo si hiciera falta.
	var dir_casa := Vector3(0, 1, 0)
	var plat_r := 26.0
	var deck_r := R + 42.0
	var casa := {
		"id": "casa_banco", "ownerName": "Banco", "mio": false,
		"nx": dir_casa.x, "ny": dir_casa.y, "nz": dir_casa.z,
		"platformRadius": plat_r, "deckRadius": deck_r,
		"baseRadius": deck_r - 11.0,
	}

	const PID := "planet_test_paridad"
	red.planet_cities = {PID: {"cities": [], "houses": [casa]}}

	var planeta := FakePlaneta.new()
	planeta.player_id = PID
	get_root().add_child(planeta)

	var pilot: CharacterBody3D = PilotFPS.new()
	get_root().add_child(pilot)
	pilot.set_planet_context(planeta)

	# Base tangente a la casa, para movernos por la superficie sin salir
	# de su meridiano.
	var eje := Vector3.RIGHT if absf(dir_casa.dot(Vector3.RIGHT)) < 0.9 else Vector3.FORWARD
	var t := eje.cross(dir_casa).normalized()

	var a_distancia := func(metros: float) -> Vector3:
		var u := metros / R
		return (dir_casa + t * u).normalized()

	print("--- Dentro de la plataforma manda la cubierta ---")
	for m in [0.0, plat_r * 0.25, plat_r * 0.5, plat_r * 0.9]:
		var p: Vector3 = a_distancia.call(m)
		var suelo: float = pilot._suelo_bajo(p, R, SEMILLA, MAR)
		comprueba("a %.1f del centro el suelo es la cubierta" % m,
			absf(suelo - deck_r) < 0.001, "%.3f" % suelo)

	print("")
	print("--- Fuera manda el terreno ---")
	for m in [plat_r * 1.1, plat_r * 2.0, plat_r * 10.0]:
		var p: Vector3 = a_distancia.call(m)
		var suelo: float = pilot._suelo_bajo(p, R, SEMILLA, MAR)
		var terreno: float = T.surface_radius(p, R, SEMILLA, MAR)
		comprueba("a %.1f del centro el suelo es el terreno" % m,
			absf(suelo - terreno) < 0.001, "%.3f" % suelo)

	print("")
	print("--- El borde cae donde dice platformRadius ---")
	var corte := -1.0
	var m := plat_r * 0.8
	while m < plat_r * 1.2:
		var p: Vector3 = a_distancia.call(m)
		var dentro := p.dot(dir_casa) >= cos(plat_r / R)
		if not dentro:
			corte = m
			break
		m += 0.05
	comprueba("el borde cae cerca de platformRadius",
		corte > 0.0 and absf(corte - plat_r) < 0.6,
		"corte en %.2f, radio %.1f" % [corte, plat_r])

	print("")
	print("--- Una ciudad sigue mandando sobre una casa intrusa ---")
	# No puede pasar de verdad -validaParcela lo rechaza-, pero si un dia
	# se solapan por error, el ORDEN de _suelo_bajo tiene que dar la
	# ciudad primero, exactamente como getGroundRadius en el servidor.
	var ciudad_deck := R + 90.0
	red.planet_cities = {PID: {
		"cities": [{"nx": 0.0, "ny": 1.0, "nz": 0.0,
			"platformRadius": 170.0, "deckRadius": ciudad_deck}],
		"houses": [{"nx": 0.0, "ny": 1.0, "nz": 0.0,
			"platformRadius": plat_r, "deckRadius": deck_r}],
	}}
	var suelo_solape: float = pilot._suelo_bajo(dir_casa, R, SEMILLA, MAR)
	comprueba("sobre el solape manda la ciudad, no la casa",
		absf(suelo_solape - ciudad_deck) < 0.001, "%.3f" % suelo_solape)

	pilot.queue_free()
	planeta.queue_free()
