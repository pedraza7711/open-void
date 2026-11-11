extends SceneTree

# CAMINAR POR UNA VIVIENDA, DE VERDAD, CON FISICA:
#
#     "E:/godot naves/Godot_v4.7.2-stable_win64.exe" --headless \
#         --path "E:/naves mmo/client" --script tests/vivienda_pie.gd
#
# paridad.gd ya comprueba que _suelo_bajo() devuelve la cubierta correcta
# en un puñado de puntos, calculados a mano. Este banco es distinto: monta
# la geometria REAL de PlanetHousing.gd -las mismas cajas de colision que
# ve el jugador- y hace caminar a un PilotFPSController de verdad, con
# move_and_slide() de verdad, por dos caminos:
#
#   1. Hacia la puerta: tiene que ENTRAR, terminar dentro del perímetro
#      de la casa, y en todo momento a la cota de la cubierta -ni
#      flotando ni hundido-. Como no hay colisionador de suelo -la cota
#      la da solo el analitico de _suelo_bajo-, este es el banco que
#      demuestra que caminar sobre la plataforma y caminar DENTRO de la
#      casa dan la misma altura: es la misma cubierta plana en los dos
#      sitios.
#   2. Hacia una pared, lejos de la puerta: tiene que quedarse FUERA,
#      bloqueado por la colision de la pared, no atravesarla.

const PilotFPS = preload("res://scripts/PilotFPSController.gd")
const Vivienda = preload("res://scripts/PlanetHousing.gd")

const R := 7000.0

var fallos := 0


class FakePlaneta extends Node3D:
	var player_id: String = ""


func comprueba(nombre: String, cond: bool, detalle: String = "") -> void:
	if cond:
		print("  OK   ", nombre, "   ", detalle)
	else:
		fallos += 1
		print("  MAL  ", nombre, "   ", detalle)


# --- Estado compartido entre _initialize y los pasos de _process ---
var _viv: Node3D = null
var _pilot: CharacterBody3D = null
var _planeta: Node3D = null
var _deck_r: float = 0.0
var _paso := 0
var _fase := ""   # "" -> "puerta" -> "pared" -> "fin"


func _initialize() -> void:
	var casa := {
		"id": "casa_banco", "ownerName": "Banco", "mio": false,
		"nx": 0.0, "ny": 1.0, "nz": 0.0,
		"platformRadius": 26.0, "deckRadius": R + 42.0, "baseRadius": R + 31.0,
	}
	_deck_r = casa["deckRadius"]

	_planeta = FakePlaneta.new()
	_planeta.player_id = "planet_test_vivienda"
	get_root().add_child(_planeta)

	# EL BANCO ES DUEÑO DE SUS DATOS: antes que nada, se le quita el servidor.
	#
	# NetworkManager se conecta solo en su `_ready()`. Si el servidor del juego
	# esta levantado -lo normal mientras se desarrolla-, el `s_init` que manda
	# al saludar hace `planet_cities = data.get("planetCities", {})`, un
	# reemplazo ENTERO: la casa de mentira desaparece a los pocos fotogramas,
	# `_suelo_bajo()` deja de encontrarla y el piloto pasa a pisar el relieve
	# del terreno, ~104 unidades por encima de la cubierta. Desde ahi ni esta a
	# la cota ni llega a tocar las paredes, y el banco fallaba cinco veces por
	# una causa que no tiene nada que ver con lo que mide.
	#
	# `paridad.gd` no lo sufria por casualidad: hace sus comprobaciones en UN
	# fotograma y le gana la carrera al saludo. Este banco camina 800, asi que
	# la pierde siempre. Dependia de que no hubiera servidor levantado.
	#
	# Se corta por `NAVES_SERVIDOR`, el mismo enganche que ya usan los bancos
	# que levantan su propio servidor (ver NetworkManager._ready): apuntando a
	# un puerto muerto no hay saludo que pueda pisar nada. Tiene que ser AQUI y
	# no mas tarde -ni `set_process(false)` ni `socket.close()` valen- porque
	# `_ready()` de NetworkManager corre DESPUES de este `_initialize()`, y
	# para cuando el banco puede tocarlo ya se esta conectando.
	#
	# De paso evita el efecto secundario de verdad: cada ejecucion del banco
	# creaba un jugador nuevo en la partida del usuario.
	OS.set_environment("NAVES_SERVIDOR", "ws://127.0.0.1:1")

	var red := get_root().get_node_or_null("NetworkManager")
	if red:
		red.planet_cities = {_planeta.player_id: {"cities": [], "houses": [casa]}}

	# La geometria REAL, construida sin esperar a que una camara este
	# cerca: se llama directamente a _construye_casa(), que es el mismo
	# codigo que usa el juego cuando el jugador se acerca.
	_viv = Vivienda.new()
	get_root().add_child(_viv)
	_viv._construye_casa(casa, Vector3(0, 1, 0), _deck_r)

	_pilot = PilotFPS.new()
	get_root().add_child(_pilot)
	_pilot.set_planet_context(_planeta)
	_pilot.usar_mando = true


# Local (lx, ly, lz) de la vivienda -> mundo. Copia de la misma cuenta
# que hace PlanetHousing._construye_casa: right=(0,0,1), up=(0,1,0),
# fwd=(1,0,0), origen en (0, deck_r, 0).
func _mundo(lx: float, ly: float, lz: float) -> Vector3:
	return Vector3(lz, _deck_r + ly, lx)


func _arranca_puerta() -> void:
	# Fuera, delante de la puerta (FONDO/2 = 3.5, con margen).
	var origen := _mundo(0.0, 0.0, 6.5)
	# Dentro de la casa, cruzando el umbral.
	var destino := _mundo(0.0, 0.0, -2.0)
	_pilot.setup_orientation(Vector3.UP, origen, destino)
	_pilot.mando = Vector2(0.0, -1.0)   # adelante
	_paso = 0


func _revisa_altura(donde: String) -> void:
	var radial: float = (_pilot.global_position - _planeta.global_position).length()
	var red := get_root().get_node_or_null("NetworkManager")
	var casas: int = (red.get_houses_for_planet(_planeta.player_id) as Array).size() if red else -1
	var suelo: float = _pilot._suelo_bajo(
		(_pilot.global_position - _planeta.global_position).normalized(), R, 0.0, 0.0)
	comprueba("a la cota de la cubierta " + donde,
		absf(radial - _deck_r) < 0.1,
		"%.3f (se esperaba %.3f) [casas=%d suelo_bajo=%.3f]" % [radial, _deck_r, casas, suelo])


func _process(_delta: float) -> bool:
	# setup_orientation() necesita el arbol YA en marcha -llamarlo desde
	# _initialize() rompe con "outside the active scene tree", el mismo
	# problema que ya resolvio paridad.gd-. Se arranca aqui, en el primer
	# fotograma real.
	if _fase == "":
		# Precondicion explicita. Si la casa de mentira no esta, todo lo que
		# viene despues mide el relieve del terreno en vez de la cubierta, y
		# sin este aviso el banco falla por una causa que no menciona.
		var red := get_root().get_node_or_null("NetworkManager")
		var casas: Array = red.get_houses_for_planet(_planeta.player_id) if red else []
		comprueba("el banco conserva su vivienda de mentira", casas.size() == 1,
			"%d casa(s) en planet_cities" % casas.size())
		print("=== Entrando por la puerta ===")
		_arranca_puerta()
		_fase = "puerta"
		return false

	_paso += 1

	if _fase == "puerta":
		if _paso == 100 or _paso == 250:
			_revisa_altura("a mitad de camino (paso %d)" % _paso)
		if _paso >= 400:
			_revisa_altura("ya dentro")
			comprueba("entro por la puerta: quedo DENTRO del perimetro",
				_pilot.global_position.x < -0.5,
				"x mundo = %.2f (se esperaba < -0.5, o sea lz < -0.5 en local)" % _pilot.global_position.x)
			_pilot.mando = Vector2.ZERO
			print("")
			print("=== Yendo hacia una pared, lejos de la puerta ===")
			_arranca_pared()
			_fase = "pared"
		return false

	if _fase == "pared":
		if _paso >= 400:
			_revisa_altura("junto a la pared")
			# ANCHO/2 = 4.5: si atravesara la pared, world.z bajaria de eso
			# hacia -2. Bloqueado, tiene que quedarse por encima de 4.0.
			comprueba("la pared lo detiene: NO atraviesa",
				_pilot.global_position.z > 4.0,
				"z mundo = %.2f (se esperaba > 4.0, o sea no cruzar la pared)" % _pilot.global_position.z)
			_pilot.mando = Vector2.ZERO
			_fase = "fin"
		return false

	print("")
	print("TODO CORRECTO" if fallos == 0 else "%d FALLOS" % fallos)
	quit(0 if fallos == 0 else 1)
	return true


func _arranca_pared() -> void:
	# Fuera, junto a la pared lateral derecha (ANCHO/2 = 4.5, con margen).
	var origen := _mundo(7.5, 0.0, 0.0)
	# Un punto al otro lado de esa pared: si no hubiera colision, deberia
	# poder llegar ahi caminando en linea recta.
	var destino := _mundo(-2.0, 0.0, 0.0)
	_pilot.setup_orientation(Vector3.UP, origen, destino)
	_pilot.mando = Vector2(0.0, -1.0)
	_paso = 0
