extends SceneTree

# DESPEGAR ES SUBIR EN EL ASCENSOR:
#
#     "E:/godot naves/Godot_v4.7.2-stable_win64.exe" --headless \
#         --path "E:/naves mmo/client" --script tests/hangar_despegue.gd
#
# La nave esta en el fondo de la bahia, 34 unidades por debajo de la
# pista. Al despegar, el servidor la RETIENE -sigue posada- mientras la
# plataforma la sube, y la suelta ya arriba. Todo el sentido de eso es
# que no haya salto en el momento de soltarla, asi que es exactamente lo
# que se mide aqui: el paso de "subiendo" a "volando" tiene que mover la
# nave menos de un palmo. Antes movia treinta y dos unidades de golpe, y
# ningun error lo decia.

const Ciudad = preload("res://scripts/PlanetCity.gd")
const Hangar = preload("res://scripts/HangarCiudad.gd")

const R := 7000.0
const DECK := R + 120.0
const ID := "ciudad_banco"


# Lo minimo que PlanetCity le pide a /root/Main.
class Principal extends Node:
	var active_ships: Dictionary = {}


var fallos := 0
var _paso := 0
var _principal: Principal = null
var _ciudad: Node3D = null
var _cam: Camera3D = null
var _nave: Node3D = null
var _hg: Node3D = null


func comprueba(nombre: String, cond: bool, detalle: String = "") -> void:
	if cond:
		print("  OK   ", nombre, "   ", detalle)
	else:
		fallos += 1
		print("  MAL  ", nombre, "   ", detalle)


func _initialize() -> void:
	_principal = Principal.new()
	_principal.name = "Main"
	get_root().add_child(_principal)

	_cam = Camera3D.new()
	_principal.add_child(_cam)

	var planeta := Node3D.new()
	_principal.add_child(planeta)

	_ciudad = Ciudad.new()
	_ciudad.name = "Ciudades"
	planeta.add_child(_ciudad)
	_ciudad.setup(R, [{
		"id": ID, "name": "Banco", "seed": 0.42,
		"nx": 0.0, "ny": 1.0, "nz": 0.0,
		"deckRadius": DECK, "baseRadius": DECK - 40.0,
		"cityRadius": 900.0, "padRadius": 110.0, "platformRadius": 170.0,
	}], Vector3(0.302, -0.822, 0.483), 3.7, 0.30)

	_nave = load("res://scenes/Ship.tscn").instantiate()
	_principal.add_child(_nave)
	_nave.setup("player_1", "PRUEBA", true)
	_nave._planeta_actitud = planeta
	_principal.active_ships["player_1"] = _nave


func _process(_d: float) -> bool:
	_paso += 1
	# El autoload de red se conecta solo si hay servidor y su s_init pisa
	# el id: se fuerza cada fotograma, o el banco pasa o falla segun si
	# hay un servidor levantado.
	var red := get_root().get_node_or_null("NetworkManager")
	if red != null:
		red.local_player_id = "player_1"
	_cam.position = Vector3(0.0, DECK + 60.0, 0.0)

	if _paso < 3:
		_ciudad._hangares_cerca(_cam, 0.05)
		return false

	if _paso == 3:
		_nave.arriba_servidor = Vector3.UP
		_nave.target_position = Vector3(0.0, DECK, 0.0)
		_nave.is_landed = true
		_nave.taking_off = false
		_nave.landed_city_id = ID
		_hg = _ciudad._hangares.get(ID)
		comprueba("hay hangar montado", _hg != null and _hg.montado())

		print("")
		print("--- Posada: el ascensor baja ---")
		_corre(6.5)
		var recorrido: float = (Hangar.ELEVADOR_ARRIBA - Hangar.ELEVADOR_ABAJO) * Hangar.ESCALA
		comprueba("la plataforma llega al fondo",
			absf(_hg.caida() - recorrido) < 0.05,
			"caida %.2f de %.2f" % [_hg.caida(), recorrido])
		_nave._process(0.05)
		comprueba("y la nave esta en el fondo con ella",
			absf((DECK - _nave.global_position.y) - recorrido) < 0.05,
			"y = %.2f, %.2f por debajo de la pista" % [
				_nave.global_position.y, DECK - _nave.global_position.y])

		# Como en el juego tras pedirla en el terminal: el servidor manda la fase
		# 'plataforma' (la nave espera en la bahia) y la SIGUE mandando durante
		# toda la retencion del despegue. Sin cubrir esto el banco pasaba y en el
		# juego la plataforma no subia: se quedaba abajo y la nave saltaba arriba.
		_nave.hangar_fase = "plataforma"
		_nave.hangar_t0 = 0.0
		_corre(1.0)
		comprueba("con la fase 'plataforma' sigue en la bahia",
			absf(_hg.caida() - recorrido) < 0.05, "caida %.2f" % _hg.caida())

		print("")
		print("--- [L]: sube, y sube DESPACIO ---")
		# El servidor la retiene: sigue posada, pero avisa de que sube.
		_nave.taking_off = true
		var ant := _nave.global_position.y
		var mayor_salto := 0.0
		for i in range(int(6.5 / 0.05)):
			_ciudad._hangares_cerca(_cam, 0.05)
			_nave._process(0.05)
			mayor_salto = maxf(mayor_salto, absf(_nave.global_position.y - ant))
			ant = _nave.global_position.y
		# A cinco segundos de recorrido y 20 pasos por segundo, cada paso
		# es menos de una unidad. Un salto grande seria un teletransporte.
		comprueba("sube sin dar tirones", mayor_salto < 1.5,
			"el mayor paso ha sido de %.2f" % mayor_salto)
		comprueba("y llega a la pista",
			absf(_nave.global_position.y - DECK) < 0.1,
			"y = %.2f, pista en %.2f" % [_nave.global_position.y, DECK])
		comprueba("con la plataforma arriba", absf(_hg.caida()) < 0.05,
			"caida %.2f" % _hg.caida())

		print("")
		print("--- Y al soltarla no hay salto ---")
		# ESTO es lo que se queria arreglar. Antes se soltaba con la nave
		# todavia en el fondo y aparecia arriba de golpe.
		var antes := _nave.global_position.y
		_nave.is_landed = false
		_nave.taking_off = false
		_nave.hangar_fase = ""
		_nave._process(0.05)
		comprueba("la nave no se mueve al quedar suelta",
			absf(_nave.global_position.y - antes) < 0.1,
			"salto de %.2f" % absf(_nave.global_position.y - antes))

		print("")
		print("TODO CORRECTO" if fallos == 0 else "%d FALLOS" % fallos)
		quit(0 if fallos == 0 else 1)
		return true

	return false


func _corre(segundos: float) -> void:
	for i in range(int(segundos / 0.05)):
		_ciudad._hangares_cerca(_cam, 0.05)
