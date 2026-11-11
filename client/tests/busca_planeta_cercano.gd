extends SceneTree

# REGRESION: _busca_planeta() tiene que devolver el planeta MAS CERCANO,
# no "el primero que se vio".
#
#     "E:/godot naves/Godot_v4.7.2-stable_win64.exe" --headless \
#         --path "E:/naves mmo/client" --script tests/busca_planeta_cercano.gd
#
# Bug real, reportado jugando: al desembarcar aterrizado en Kaisu (el
# segundo planeta de Jita), el piloto aparecia a pie en Jita Prime I -el
# OTRO planeta del mismo sistema, a mas de 30000 unidades-. La causa era
# que _busca_planeta() cacheaba el PRIMER planeta que encontraba en
# active_ships para siempre (`if is_instance_valid(_planeta_actitud):
# return _planeta_actitud`): con un solo planeta por sistema daba igual
# cual fuera, pero Jita ya tiene dos. Una vez que la nave "veia" Jita
# Prime I -el primero de la lista del servidor-, quedaba pegada a el
# aunque despues volara y aterrizara en Kaisu.

const ESCENA := "res://scenes/Ship.tscn"

var fallos := 0
var _hecho := false
var _nave: Node3D = null
var _jita_prime: Node3D = null
var _kaisu: Node3D = null


func comprueba(nombre: String, cond: bool, detalle: String = "") -> void:
	if cond:
		print("  OK   ", nombre, "   ", detalle)
	else:
		fallos += 1
		print("  MAL  ", nombre, "   ", detalle)


func _planeta_falso(raiz: Node3D, nombre: String) -> Node3D:
	var escena: PackedScene = load(ESCENA)
	var p: Node3D = escena.instantiate()
	p.name = nombre
	raiz.add_child(p)
	p.entity_type = "planet"
	return p


func _initialize() -> void:
	# get_node_or_null("/root/Main") -asi busca Main la nave de verdad-, y
	# `main.active_ships` es un acceso DIRECTO a la propiedad (no .get()):
	# un Node3D comun no la tiene, hace falta un script que la declare.
	var main_script := GDScript.new()
	main_script.source_code = "extends Node3D\nvar active_ships: Dictionary = {}\n"
	main_script.reload()
	var main := Node3D.new()
	main.set_script(main_script)
	main.name = "Main"
	get_root().add_child(main)

	# Jita Prime I y Kaisu, a la distancia real que los separa hoy. Se
	# posicionan una vez dentro del arbol (ver _process): global_position
	# necesita is_inside_tree(), que todavia no es cierto aqui.
	_jita_prime = _planeta_falso(main, "JitaPrimeI")
	_kaisu = _planeta_falso(main, "Kaisu")
	main.active_ships = {"planet_jita_1": _jita_prime, "planet_jita_2": _kaisu}

	var escena: PackedScene = load(ESCENA)
	var nave: Node3D = escena.instantiate()
	nave.name = "Nave"
	main.add_child(nave)
	nave.setup("player_1", "PRUEBA", true)
	_nave = nave


func _process(_delta: float) -> bool:
	if _hecho:
		return true
	_hecho = true

	_jita_prime.global_position = Vector3(2500, -6800, 4000)
	_kaisu.global_position = Vector3(-30000, -6800, -20000)

	print("--- Recien salida de Jita: la nave esta cerca de Jita Prime I ---")
	_nave.global_position = _jita_prime.global_position + Vector3(0, 0, 8000)
	comprueba("elige Jita Prime I -es el mas cercano-", _nave._busca_planeta() == _jita_prime)

	print("")
	print("--- La MISMA nave, ahora aterrizada en Kaisu ---")
	_nave.global_position = _kaisu.global_position + Vector3(0, 0, 7000.2)
	comprueba("elige Kaisu -sigue siendo el mas cercano, no el que se cacheo antes-",
		_nave._busca_planeta() == _kaisu)

	print("")
	print("TODO CORRECTO" if fallos == 0 else str(fallos) + " COMPROBACIONES FALLIDAS")
	quit(0 if fallos == 0 else 1)
	return true
