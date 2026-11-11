extends SceneTree

# BAJARSE DE LA NAVE ACABA DENTRO DEL HANGAR:
#
#     "E:/godot naves/Godot_v4.7.2-stable_win64.exe" --headless \
#         --path "E:/naves mmo/client" --script tests/pie_desembarco.gd
#
# Habia DOS desembarcos: el antiguo (H), que se construye una losa plana
# propia y despues coloca al piloto a la cota del TERRENO, y el nuevo (F),
# que lo deja dentro de la bahia. Bajo una ciudad el terreno esta 44
# unidades por debajo de la cubierta, asi que el antiguo sacaba al piloto
# a la calle atravesando el hangar entero. Y no daba ningun error: se
# desembarcaba, se veia la ciudad, y parecia que funcionaba.
#
# Lo que se mide es la COTA a la que acaba el piloto respecto a la
# cubierta de la ciudad. Es el numero que separa "dentro de la bahia" de
# "en la calle", y no se puede juzgar mirando una captura.

const Ciudad = preload("res://scripts/PlanetCity.gd")
const Hangar = preload("res://scripts/HangarCiudad.gd")
const Pie = preload("res://scripts/ModoAPie.gd")

const R := 7000.0
const DECK := R + 120.0
const ID := "ciudad_banco"


# Lo minimo que ModoAPie le pide a /root/Main.
class Principal extends Node:
	var active_ships: Dictionary = {}
	var flight_controls = null
	var hud_label = null


var fallos := 0
var _paso := 0
var _ciudad: Node3D = null
var _principal: Principal = null
var _pie: Node = null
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

	var cam := Camera3D.new()
	_principal.add_child(cam)
	cam.position = Vector3(0.0, DECK + 60.0, 0.0)

	# El planeta de mentira: la nave solo le pide el hijo "Ciudades".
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

	_pie = Pie.new()
	_principal.add_child(_pie)


func _process(_d: float) -> bool:
	_paso += 1
	# El id del jugador se fuerza CADA FOTOGRAMA, no una vez al empezar.
	#
	# NetworkManager es un autoload y se conecta solo al servidor de
	# verdad si lo hay: cuando lo hay, su `s_init` pisa el id que ponga
	# el banco y `_nave_local()` deja de encontrar la nave. El banco
	# pasaba o fallaba segun si habia un servidor levantado, que es la
	# peor clase de banco que existe.
	var red := get_root().get_node_or_null("NetworkManager")
	if red != null:
		red.local_player_id = "player_1"
	# Un par de fotogramas para los _ready, y el hangar se monta por
	# cercania igual que en el juego.
	if _paso < 3:
		var cam := _principal.get_child(0) as Camera3D
		_ciudad._hangares_cerca(cam, 0.05)
		return false

	if _paso == 3:
		# El estado de la nave se pone AQUI y no en _initialize: su _ready
		# corre despues y pisaba target_position, con lo que la nave se
		# quedaba en el origen del mundo y el piloto salia al vacio. El
		# banco marcaba tres fallos sin que hubiera nada roto en el juego.
		_nave.arriba_servidor = Vector3.UP
		_nave.target_position = Vector3(0.0, DECK, 0.0)
		_nave.is_landed = true
		_nave.landed_city_id = ID
		_hg = _ciudad._hangares.get(ID)
		comprueba("la ciudad tiene su hangar montado",
			_hg != null and _hg.montado())
		comprueba("y el desembarco sabe que hay hangar aqui",
			_pie.hay_hangar_de_ciudad())
		# Con el ascensor arriba NO se baja: el suelo se moveria bajo los
		# pies. Y sobre todo, no se puede caer al antiguo por ese hueco.
		comprueba("con la plataforma arriba avisa y no baja",
			_pie.motivo_no_bajar() != "" and not _pie.baja(),
			_pie.motivo_no_bajar())
		# Se baja el ascensor, que es lo que hace la ciudad al posarse.
		for i in range(int((Hangar.ESPERA_S + Hangar.RECORRIDO_S + 1.0) / 0.05)):
			_hg.actualiza(true, 0.05)
		_nave._process(0.05)
		comprueba("ahora si se puede bajar", _pie.motivo_no_bajar() == "",
			_pie.motivo_no_bajar())
		print("   nave en y=%.2f  caida=%.2f" % [_nave.global_position.y, _hg.caida()])
		comprueba("y baja", _pie.baja())
		print("   piloto sale en y=%.2f" % _pie.piloto.global_position.y)
		return false

	# Unos fotogramas de fisica para que el piloto se pose.
	if _paso == 70:
		_revisa_piloto("bajando con F")

		# --- Y la tecla H, que es por donde se llegaba a la calle ---
		#
		# El boton "Hangar 3D [H]" y la tecla H llamaban SIEMPRE al
		# desembarco antiguo, el que coloca al piloto a la cota del
		# terreno. Aqui se comprueba que, habiendo hangar de ciudad,
		# MainManager.dock_in_hangar delega en este modo y no construye el
		# otro. Se llama al metodo de verdad sobre el script de verdad; de
		# mentira solo hay la nave y el modo, que son los que ya se han
		# probado arriba.
		_pie.sube()
		comprueba("y se vuelve a subir a la nave", not _pie.a_pie())
		var mm = load("res://scripts/MainManager.gd").new()
		mm.local_ship_node = _nave
		mm.modo_a_pie = _pie
		mm.dock_in_hangar()
		comprueba("H no levanta el desembarco antiguo",
			mm.current_hangar_node == null)
		comprueba("H baja por el hangar de la ciudad", _pie.a_pie())
		mm.free()
		return false

	if _paso == 71:
		_revisa_piloto("bajando con H")

		# --- Y VOLANDO, H NO HACE NADA ---
		#
		# La condicion de desembarcar era `no posado Y sin ciudad posada Y
		# sin ciudad debajo`: bastaba con que se cumpliera UNA de las tres.
		# Sobrevolando una ciudad, `townCityId` viene lleno -es el casco
		# urbano, 900 unidades- y la comprobacion pasaba: se pulsaba H en
		# pleno vuelo y el piloto aparecia en el suelo mientras su nave
		# seguia volando sola.
		print("")
		print("--- Volando, H no desembarca ---")
		_pie.sube()
		_nave.is_landed = false
		_nave.taking_off = false
		# Volando SOBRE la ciudad, que es el caso que se colaba.
		_nave.town_city_id = ID
		_nave.landed_city_id = ""
		# Con una nave SIN interior: con interior, H en vuelo entra directo
		# a el (MainManager.dock_in_hangar), que es otra regla, a proposito.
		var clase_antes: String = _nave.ship_model
		_nave.ship_model = "sin_interior"
		var mm2 = load("res://scripts/MainManager.gd").new()
		mm2.local_ship_node = _nave
		mm2.modo_a_pie = _pie
		mm2.dock_in_hangar()
		comprueba("volando sobre la ciudad no baja nadie", not _pie.a_pie())
		comprueba("ni se levanta el desembarco antiguo",
			mm2.current_hangar_node == null)
		_nave.ship_model = clase_antes

		# Y tampoco mientras la plataforma sube con la nave encima.
		_nave.is_landed = true
		_nave.landed_city_id = ID
		_nave.taking_off = true
		mm2.dock_in_hangar()
		comprueba("subiendo en el ascensor tampoco", not _pie.a_pie())
		mm2.free()
		_nave.taking_off = false
		return false

	if _paso < 140:
		return false

	print("")
	print("TODO CORRECTO" if fallos == 0 else "%d FALLOS" % fallos)
	quit(0 if fallos == 0 else 1)
	return true


func _revisa_piloto(como: String) -> void:
	print("")
	print("--- ", como, " ---")
	var piloto: CharacterBody3D = _pie.piloto
	comprueba("hay piloto", piloto != null)
	if piloto == null:
		return
	var cota: float = piloto.global_position.y - DECK
	# La bahia va de -34 a 0 bajo la cubierta. En la calle, el terreno de
	# esta ciudad esta por debajo de -44: ahi acababa el antiguo.
	var hondo: float = (Hangar.CIMA_MODELO + Hangar.HUNDIMIENTO) * Hangar.ESCALA
	comprueba("acaba DENTRO de la bahia, no en la calle",
		cota < -1.0 and cota > -hondo,
		"cota %.2f respecto a la cubierta (la bahia va de %.1f a 0)" % [cota, -hondo])
	comprueba("y de pie sobre el suelo del hangar", piloto.is_on_floor())
	var d: float = piloto.global_position.distance_to(_nave.global_position)
	comprueba("junto a la nave", d < Pie.ALCANCE_SUBIR * Hangar.ESCALA,
		"a %.2f de la nave" % d)
