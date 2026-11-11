class_name HangarInterior
extends Node3D

# ============================================================
#  DESEMBARCO EN 1ª PERSONA (HANGAR 3D Y SUPERFICIE DE CIUDAD)
#
#  Permite al piloto bajarse de la nave y caminar en 1ª persona al lado
#  de su vehículo posado en la superficie de un planeta o en una estación.
# ============================================================

const PilotFPS = preload("res://scripts/PilotFPSController.gd")
const UIStyle = preload("res://scripts/UIStyle.gd")
const DECO_MODO = preload("res://scripts/DecoModo.gd")
const OBRA_MODO = preload("res://scripts/ObraModo.gd")
const COLOCAR_CASA = preload("res://scripts/ColocarCasa.gd")
const ALMACEN_PANEL = preload("res://scripts/AlmacenPanel.gd")
const TALLER_PANEL = preload("res://scripts/TallerPanel.gd")
const NAVE_INTERIOR = preload("res://scripts/NaveInterior.gd")
const ANIMACIONES_NAVE = preload("res://scripts/AnimacionesNave.gd")
const DECO_NAVE = preload("res://scripts/DecoNave.gd")
const CARGA_A_PIE = preload("res://scripts/CargaAPie.gd")
const BODEGA = preload("res://scripts/Bodega.gd")
const SISTEMAS_NAVE = preload("res://scripts/SistemasNave.gd")
const PREDICCION = preload("res://scripts/PrediccionVuelo.gd")
const GARAJE_SPEEDER = preload("res://scripts/GarajeSpeeder.gd")
const ARMA_SUPERFICIE = preload("res://scripts/ArmaSuperficie.gd")

var fps_pilot: CharacterBody3D
var station_name: String = "Plataforma de Ciudad"
var ship_node: Node3D = null
var main_manager: Node = null
var is_planetary: bool = true

var hud_layer: CanvasLayer
var prompt_label: Label
var crosshair_label: Label

var terminal_area: Area3D
var ship_dock_area: Area3D
var is_near_terminal: bool = false
var is_near_ship: bool = false

# --- Interior transitable de la nave (fase 1: solo aterrizada/atracada) ---
#
# No es solo la nave PROPIA: cualquier nave con interior aterrizada cerca
# -de otro jugador- tambien ofrece su escotilla. `_interior_targets` mapea
# cada Area3D de proximidad a la nave a la que da paso; `_interior_cerca`
# es a cual de esas se puede entrar AHORA (null si a ninguna). Entrar a la
# propia es local, sin red -ya tiene su propio slot a pie-; entrar a una
# ajena crea un PASAJERO en el servidor (ver server/server.js, naves.js).
var _interior_targets: Dictionary = {}
# nave -> {"pos": Vector3, "arriba": Vector3}: la posicion y vertical
# exactas de SU escotilla, calculadas una vez en _agrega_escotilla() y
# reusadas en _monta_interior() para plantar el interior ahi mismo -en
# la posicion REAL, no en una burbuja lejana- sin volver a calcular nada
# y arriesgarse a que no coincida ni un centimetro con donde esta parado
# el cartel/anillo de la escotilla.
var _escotilla_datos: Dictionary = {}
var _interior_cerca: Node3D = null
var _nave_interior: Node3D = null
var _dentro_de_nave: bool = false
var _visitando_ajena: bool = false
# El casco visible de la nave (ShipController.visual_pivot: malla, alas,
# motores) sigue en su sitio real mientras se camina por dentro -la copia
# VISIBLE del interior (`_vista`) se dibuja en esa MISMA posicion, ver el
# comentario grande de _monta_interior()-. Sin ocultarlo, el jugador ve su propio casco colgando
# dentro del pasillo, como si la nave "apareciera adentro". Se guarda el
# nodo para devolverle la visibilidad exacta al salir, sea la nave propia o
# una ajena visitada.
var _visual_oculto: Node3D = null
var _rotulo_oculto: Node3D = null
# Lo puesto dentro de la nave (y, en la propia, el modo de decorarla con
# [B]). Vive lo mismo que el interior: ver _monta_interior()/_sale_de_nave().
var _deco_nave: Node = null
# Cajas: CargaAPie (levantar/llevar/colocar, vive todo el desembarco) y la
# bodega de la nave propia (Bodega.gd, solo mientras se esta dentro).
var _carga: Node = null
var _bodega: Node = null
# Los sistemas de a bordo a pie (SistemasNave.gd): escaner [F8] y reparar
# desde los registros, dentro de la nave propia y fuera, junto a ella.
var _sistemas: Node = null
# EL PORTON DE CARGA: una segunda puerta, en la bodega (bodegas.json:
# carga.porton). Por fuera se marca como la escotilla; por dentro hay una
# zona de salida junto a el. nave -> {"fuera", "arriba", "dentro", "mira"}
var _porton_datos: Dictionary = {}
var _porton_cerca: Node3D = null
var _near_porton_interior: bool = false
var _entrar_por_porton: bool = false
# Lo que se pone FUERA para señalar puertas (aros, carteles): dentro de la nave
# se esconde, porque cae justo encima de la copia visible del interior.
var _marcas_exteriores: Array = []
# Donde se SIMULA y desde donde se MIRA, separados (ver el comentario grande
# de _monta_interior()): `_vista` es la copia solo visual del interior en la
# posicion REAL de la nave, `_camara_real` la que dibuja desde ahi, y
# `_espejo` la transformacion fija que lleva de la copia fisica (cerca del
# origen) a la real.
var _vista: Node3D = null
var _camara_real: Camera3D = null
var _espejo := Transform3D.IDENTITY
# La copia visible sigue al casco de verdad cuando este se mueve sin que la
# nave se mueva: amarizada, sube, baja y se inclina con las olas (ShipController
# ._flota). Sin esto la copia se quedaba quieta donde estaba al entrar y las
# olas -que siguen al casco real, OceanoGerstner._cascos()- entraban por el
# suelo. `_vista_rel` es la copia respecto del pivote visual del casco.
var _vista_pivote: Node3D = null
var _vista_rel := Transform3D.IDENTITY
# Puesto por _setup_desembarco_en_vuelo(): no existe ningun "afuera" donde
# pararse (se entro directo al interior, ver el comentario grande ahi), asi
# que salir con [H] tiene que ser un solo paso -salir del interior Y volver
# a los mandos de una- en vez del vaiven de dos pulsaciones que usa el
# desembarco de siempre (salir del interior, quedar parado afuera, subir).
var _sin_exterior: bool = false
var _pasajero_id: String = ""
# LA NAVE CUYO INTERIOR SE ESTA VIENDO (la propia o la de la visita). Los que
# caminan por ella se cuelgan de `_vista` (vista_de, ShipController).
var _nave_en_vista: Node3D = null
# De visita: donde estaba la anfitriona al subir. Si se ha movido, al bajarse
# se baja donde este AHORA (y la nave propia se viene al lado: server/juego/a_bordo.js).
var _host_pos0 := Vector3.ZERO
const VIAJE_MINIMO := 50.0
# El piloto de la anfitriona sentado a los mandos, en la copia del interior
# (ShipController.piloto_espejo): sin el, dentro de la cabina el asiento salia vacio.
const PILOTO_SENTADO = preload("res://scripts/PilotoSentado.gd")
var _piloto_espejo: Node3D = null
# Echado al almacen de una ciudad con la anfitriona: quieto en la bahia hasta que
# ModoAPie se haga cargo (segundos que quedan; <0 = no). Y adonde volver si no.
var _espera_bahia := -1.0
var _fuera_antes := {}
# Las escotillas de las naves de alrededor se repasan cada poco: las que
# aterrizan despues tambien se pueden visitar, y al bajarse lejos se rehacen.
const REPASO_ESCOTILLAS := 1.0
var _repaso_t := 0.0
var _rotulo_nave_propia: Label3D = null
var _near_salida_interior: bool = false
# Compartimentos que se abren con [E] (taquillas y cajones de la Freelancer,
# ver NaveInterior.INTEGRADOS): lista de la clase montada, reproductores de
# la vista, y el que queda mas cerca del piloto (-1 ninguno).
var _compartimentos: Array = []
var _anims_vista: Dictionary = {}
var _compartimento_cerca: int = -1
# Hojas de las puertas correderas de la vista (la de la cabina de la
# Freelancer): se abren solas al acercarse (NaveInterior.mueve_puertas).
var _correderas: Array = []
# SENTARSE A LOS MANDOS (el asiento del piloto de la Freelancer, ver
# NaveInterior "asiento"): junto a el, [E]. La camara que se ve se desliza
# del ojo del piloto de pie al del piloto sentado (SEGUNDOS_SENTARSE) y
# entonces se vuelve a los mandos, como con [H].
const SEGUNDOS_SENTARSE := 0.8
var _asiento: Dictionary = {}
var _asiento_cerca := false
var _sentandose := -1.0
var _camara_desde: Transform3D
# Y las mismas hojas en la copia fisica, que llevan la colision.
var _correderas_fisica: Array = []
# Punto y mirada donde estaba el piloto justo antes de entrar, para
# devolverlo exactamente ahi al salir.
var _fuera_pos: Vector3
var _fuera_up: Vector3
var _fuera_mira: Vector3
var _planeta_guardado: Node3D = null
# NaveInterior.carga() aisla al piloto en su propia capa de fisica
# (CAPA_INTERIOR) mientras esta adentro, para no chocar con el terreno
# real -ver el comentario en NaveInterior.gd-. Se guarda la mascara de
# antes para devolversela tal cual al salir.
var _fuera_collision_mask: int = 1

func setup(p_station_name: String, p_ship_node: Node3D, p_main: Node, p_is_planetary: bool = true) -> void:
	station_name = p_station_name
	ship_node = p_ship_node
	main_manager = p_main
	is_planetary = p_is_planetary

func _ready() -> void:
	name = "HangarInterior"
	# Si el servidor pierde el "a pie" (reinicio y vuelta a entrar sin
	# cerrar el juego), se lo vuelve a decir: ver resincroniza_a_pie().
	NetworkManager.a_pie_perdido.connect(_al_perder_a_pie)
	NetworkManager.auth_success.connect(func(_n, _t): resincroniza_a_pie())
	# Al arrancar el horno de la refineria, las luces de la bodega bajan un
	# momento: el pico de consumo se nota en toda la bodega.
	NetworkManager.refineria_cambio.connect(_al_cambiar_refineria)
	# El HUD va PRIMERO: _setup_desembarco_en_vuelo() entra directo al
	# interior (a diferencia de _setup_planetary_disembark(), que solo dejaba
	# al piloto parado afuera y entraba mas tarde, con el HUD ya armado) y
	# eso dispara _update_prompt() -> prompt_label de inmediato. Sin el HUD
	# ya construido, prompt_label es null y revienta.
	_build_hangar_hud()
	# SIN_SISTEMAS=1: sin escaner ni reparar a pie (para comparar).
	if OS.get_environment("SIN_SISTEMAS") != "1":
		_sistemas = SISTEMAS_NAVE.new()
		_sistemas.main = main_manager
		add_child(_sistemas)
		_sistemas.cambio.connect(_update_prompt)
	if is_planetary and is_instance_valid(ship_node):
		# La decision NO es "esta aterrizada" -eso solo decide si hay
		# terreno de verdad bajo los pies, no si vale la pena pararse
		# afuera en primer lugar-. `_setup_planetary_disembark()` (parado
		# JUNTO a la nave, con terreno/plataforma real) siguio dando
		# problemas en todos los contextos probados de verdad: aterrizada
		# en una ciudad, en una estacion con varios muelles, flotando en
		# campo abierto -cada vez el punto donde aparecer terminaba
		# embebido en algo distinto (terreno lejano, estructura del
		# muelle, el propio casco)-. Si la nave YA tiene interior
		# modelado, entrar derecho ahi (_setup_desembarco_en_vuelo(), que
		# ni siquiera necesita ningun "afuera") evita esa clase entera de
		# bug: no hay punto de aparicion exterior que pueda salir mal
		# porque no se calcula ninguno.
		#
		# El costo aceptado: parado afuera se podia decorar la vivienda
		# ([V]), visitar OTRA nave aterrizada cerca, o usar el almacen
		# ([K]) antes de entrar a la propia. Con interior, esas tres cosas
		# quedan para cuando se sale a pie por la escotilla de verdad (ver
		# _sale_de_nave()), no antes.
		var clase_nave := str(ship_node.get("ship_model")) if ship_node.get("ship_model") != null else ""
		if NAVE_INTERIOR.existe_interior(clase_nave):
			_setup_desembarco_en_vuelo()
		else:
			_setup_planetary_disembark()
		_asegura_carga()
		# El speeder de la bodega (solo la Freelancer; GarajeSpeeder lo comprueba).
		_garaje = GARAJE_SPEEDER.new()
		_garaje.hangar = self
		add_child(_garaje)
	else:
		_build_hangar_geometry()
		_spawn_parked_ship()
		_spawn_fps_pilot()


# BAJARSE EN PLENO VUELO, DIRECTO AL INTERIOR.
#
# `_setup_planetary_disembark()` deja al piloto DE PIE, JUNTO a la nave, y
# de ahi camina hasta la escotilla para entrar -tiene sentido cuando hay
# plataforma/terreno bajo los pies-. En pleno vuelo no hay ningun "afuera"
# donde pararse: sin planeta ni plataforma no hay suelo, y MainManager ya
# comprobo que la nave SI tiene interior modelado antes de crear este nodo
# (ver dock_in_hangar()). Asi que en vez de armar un "afuera" que no existe,
# se entra directo, como si el jugador ya hubiera caminado hasta la
# escotilla y hubiera pulsado "entrar".
func _asegura_carga() -> void:
	if _carga != null and is_instance_valid(_carga):
		return
	if not is_instance_valid(fps_pilot):
		return
	_carga = CARGA_A_PIE.new()
	_carga.setup(self)
	add_child(_carga)


# ¿Esta el piloto junto a una puerta (escotilla o porton, fuera o dentro)?
# Con una caja en brazos, la [E] junto a una puerta es para cruzarla.
func _muestra_marcas_exteriores(si: bool) -> void:
	for m in _marcas_exteriores:
		if m != null and is_instance_valid(m):
			(m as Node3D).visible = si


## Para la radio de ambiente: dentro de la nave se oye la de a bordo desde
## el pasillo; en un hangar de estacion, la megafonia. Fuera, en la
## superficie de un planeta, nada.
func lugar_radio() -> String:
	if _dentro_de_nave:
		return "nave"
	if not is_planetary:
		return "hangar"
	return ""


func junto_a_puerta() -> bool:
	if _dentro_de_nave:
		return _near_salida_interior or _near_porton_interior
	return _interior_cerca != null or _porton_cerca != null


# El punto del SUELO bajo `p` (global): cubierta de ciudad o de puesto, casa o
# terreno, con la misma cuenta que el IFCS. Sin planeta, `p` tal cual.
func _a_ras_de_suelo(p: Vector3) -> Vector3:
	var planeta: Node3D = null
	if is_instance_valid(ship_node) and ship_node.has_method("_busca_planeta"):
		planeta = ship_node._busca_planeta()
	if not is_instance_valid(planeta):
		return p
	var c := planeta.global_position
	var dir := (p - c).normalized()
	var R: float = float(planeta.get("planet_radius")) if "planet_radius" in planeta else 7000.0
	return c + dir * PREDICCION._suelo(planeta, dir, R)


func _setup_desembarco_en_vuelo() -> void:
	var true_up: Vector3 = ship_node.global_transform.basis.y.normalized()
	if "arriba_servidor" in ship_node and (ship_node.arriba_servidor as Vector3).length_squared() > 0.5:
		true_up = (ship_node.arriba_servidor as Vector3).normalized()

	fps_pilot = PilotFPS.new()
	add_child(fps_pilot)
	fps_pilot.set_planet_context(null)
	fps_pilot.interact_pressed.connect(_on_pilot_interact)

	_agrega_escotilla(ship_node, true_up)

	# El servidor necesita el c_disembark de siempre para frenar la nave
	# (isParked, ver server.js) y abrir el slot "a pie" -_monta_interior()
	# no lo manda por su cuenta, asume que ya se hizo, igual que en el
	# camino de siempre-. La posicion exacta no importa: una vez dentro el
	# piloto no vuelve a mandar pose mientras camina por su PROPIA nave
	# (ver el comentario de pose_pausada mas abajo, en _monta_interior()).
	NetworkManager.send_disembark(ship_node.global_position,
		-ship_node.global_transform.basis.z, true_up, 1.0)
	_sin_exterior = true
	_entra_a_nave(ship_node)

# BUSCA UN HUECO REALMENTE VACIO PARA APARECER.
#
# El desplazamiento fijo de siempre (unos metros al costado de la nave)
# asumia que ahi nunca hay nada solido -razonable en campo abierto, pero en
# una estacion con varios muelles apretados ("6 muelles", ver el reporte
# real) puede caer encima de otra nave o de la propia estructura del
# muelle-. Reportado jugando de verdad: saltos y atascos desde el PRIMER
# fotograma, siempre en el mismo punto -no es la fisica resolviendo mal una
# esquina mas adelante, es que el punto de aparicion en si ya estaba
# embebido en algo solido, y ninguna red de rescate ayuda si hasta la
# posicion de referencia esta mal-.
#
# Se prueba una capsula de las mismas medidas que PilotFPSController en
# varios candidatos -mas lejos, y a los cuatro costados- hasta encontrar
# uno sin superposicion real. Si ninguno lo esta -no deberia pasar nunca-,
# se cae al de siempre: sigue siendo mejor que no intentarlo.
func _punto_libre(centro: Vector3, horizon_fwd: Vector3, horizon_right: Vector3, arriba: Vector3) -> Vector3:
	var espacio := get_world_3d().direct_space_state
	var forma := CapsuleShape3D.new()
	forma.radius = 0.4
	forma.height = 1.8
	var params := PhysicsShapeQueryParameters3D.new()
	params.shape = forma
	# El suelo y el casco de las naves posadas (ShipController.CAPA_NAVE).
	params.collision_mask = 1 | 16
	params.margin = 0.05
	# Y de la base = la vertical real: si la capsula se prueba parada
	# "derecha" en mundo mientras el sitio esta inclinado, el chequeo
	# miente -puede decir libre un hueco que en realidad roza el suelo, o
	# al reves-.
	var base := Basis(horizon_right, arriba, horizon_fwd)

	var direcciones: Array[Vector3] = [horizon_right, -horizon_right, horizon_fwd, -horizon_fwd]
	for d in [5.0, 8.0, 12.0, 18.0]:
		for dir in direcciones:
			var probable: Vector3 = centro + dir * d + arriba * 0.5
			params.transform = Transform3D(base, probable + arriba * 0.9)
			if espacio.intersect_shape(params, 1).is_empty() and not _bajo_un_casco(espacio, probable, arriba):
				return probable
	return centro + horizon_right * 5.0 + arriba * 0.5


func _bajada_conocida(ship_pos: Vector3, arriba: Vector3, planet_node: Node3D, nave: Node3D = null) -> Vector3:
	if nave == null:
		nave = ship_node
	var puntos: Array = nave.puntos_bajada() if nave.has_method("puntos_bajada") else []
	if puntos.is_empty():
		return Vector3.INF
	var espacio := get_world_3d().direct_space_state
	var forma := CapsuleShape3D.new()
	forma.radius = 0.4
	forma.height = 1.8
	var params := PhysicsShapeQueryParameters3D.new()
	params.shape = forma
	params.collision_mask = 1 | 16
	var rad_p := 7000.0
	var seed_p := 0.0
	var sea_p := 0.0
	var suelo_nave := 0.0
	if is_instance_valid(planet_node):
		rad_p = float(planet_node.get("planet_radius")) if "planet_radius" in planet_node else 7000.0
		seed_p = float(planet_node.get("terrain_seed")) if "terrain_seed" in planet_node else 0.0
		sea_p = float(planet_node.get("sea_level")) if "sea_level" in planet_node else 0.0
		suelo_nave = fps_pilot._suelo_bajo((ship_pos - planet_node.global_position).normalized(), rad_p, seed_p, sea_p)
	for p in puntos:
		var en_suelo: Vector3 = p
		if is_instance_valid(planet_node):
			var dir: Vector3 = ((p as Vector3) - planet_node.global_position).normalized()
			var suelo: float = fps_pilot._suelo_bajo(dir, rad_p, seed_p, sea_p)
			if absf(suelo - suelo_nave) > 1.0:
				continue
			en_suelo = planet_node.global_position + dir * (suelo + 0.2)
		params.transform = Transform3D(Basis(Quaternion(Vector3.UP, arriba.normalized())), en_suelo + arriba * 1.0)
		if espacio.intersect_shape(params, 1).is_empty():
			return en_suelo
	return Vector3.INF


# Una capsula DENTRO de un casco cerrado no toca ninguno de sus triangulos
# (la colision de triangulos no tiene volumen) y parece libre. Los
# candidatos se prueban a la altura del centro de la nave, asi que uno con
# casco (ShipController.CAPA_NAVE) encima Y debajo esta dentro de ella: al
# bajarlo al suelo quedaria bajo la panza, sin sitio para ponerse de pie.
# (Bajo un ala si se cabe: ahi solo hay casco por encima.)
func _bajo_un_casco(espacio: PhysicsDirectSpaceState3D, p: Vector3, arriba: Vector3) -> bool:
	for sentido in [1.0, -1.0]:
		var rayo := PhysicsRayQueryParameters3D.create(p, p + arriba * 12.0 * sentido, 16)
		if espacio.intersect_ray(rayo).is_empty():
			return false
	return true


# `junto_a_escotilla`: se llega aqui saliendo a pie del interior al que se
# entro directo desde los mandos (_setup_desembarco_en_vuelo). El piloto ya
# existe y la escotilla propia ya esta montada; solo falta el "afuera".
func _setup_planetary_disembark(junto_a_escotilla: bool = false) -> void:
	var ship_pos := ship_node.global_position

	# Obtener la vertical real perpendicular al horizonte planetario (cielo/suelo)
	var true_up := Vector3.UP
	if ship_node and "arriba_servidor" in ship_node and (ship_node.arriba_servidor as Vector3).length_squared() > 0.5:
		true_up = (ship_node.arriba_servidor as Vector3).normalized()
	else:
		true_up = ship_node.global_transform.basis.y.normalized()

	# Construir marco de horizonte plano sin inclinación de chasis de la nave
	var ship_fwd := -ship_node.global_transform.basis.z
	var horizon_fwd := (ship_fwd - true_up * ship_fwd.dot(true_up)).normalized()
	if horizon_fwd.length_squared() < 0.001:
		var seed_v := Vector3.UP if absf(true_up.y) < 0.9 else Vector3.RIGHT
		horizon_fwd = (seed_v - true_up * seed_v.dot(true_up)).normalized()
	
	var horizon_right := true_up.cross(horizon_fwd).normalized()
	var spawn_pos: Vector3
	if junto_a_escotilla:
		# Saliendo por la escotilla: el primer candidato de _punto_libre es
		# su `horizon_right`, y la escotilla esta en +basis.x de la nave
		# (ver _agrega_escotilla), que es -horizon_right. Girar el marco
		# media vuelta sobre la vertical (fwd y right a la vez, para que
		# siga siendo una rotacion) deja ese lado primero.
		spawn_pos = _punto_libre(ship_pos, -horizon_fwd, -horizon_right, true_up)
	else:
		spawn_pos = _punto_libre(ship_pos, horizon_fwd, horizon_right, true_up)

	# YA NO HAY LOSA DE COLISION FISICA AQUI.
	#
	# Antes habia un StaticBody3D plano de 250x250, pegado a la orientacion
	# de la nave, para dar suelo al piloto. Era de antes de que
	# PilotFPSController tuviera su propio suelo analitico
	# (`_suelo_bajo()`, que sigue el relieve real punto a punto). Los dos
	# a la vez competian: la losa es PLANA y no seguia la curva del
	# terreno, asi que en cuanto la nave no quedaba perfectamente a nivel
	# -sobre el agua, aterrizada con algo de cabeceo- `move_and_slide()`
	# empujaba al piloto contra esa losa desalineada mientras el suelo
	# analitico tiraba de el hacia la cota correcta, y el tira y afloja
	# se veia como flotar por encima del agua. Sobre tierra firme casi
	# nunca se notaba porque la losa y el relieve real casi coincidian.
	# El suelo analitico ya cubre plataformas de ciudad, tierra y agua sin
	# necesitar ningun collider fisico.

	# Buscar el nodo del planeta para alinear con el terreno
	var planet_node: Node3D = null
	if ship_node and ship_node.has_method("_busca_planeta"):
		planet_node = ship_node._busca_planeta()
	elif main_manager and "active_ships" in main_manager:
		for id in main_manager.active_ships:
			var n = main_manager.active_ships[id]
			if is_instance_valid(n) and n.get("entity_type") == "planet":
				planet_node = n
				break

	# `_busca_planeta()` da "el planeta mas cercano del SISTEMA", no "el
	# planeta sobre el que esta la nave" (ver el comentario ahi mismo, en
	# ShipController.gd). Aterrizada en una ESTACION -que puede estar a
	# decenas de miles de unidades de la superficie de cualquier planeta-
	# igual devuelve alguno, y sin este chequeo el spawn se reescribia SIN
	# CONDICION a un punto de la superficie de ESE planeta, en la direccion
	# desde su centro hacia donde sea que este la estacion: el piloto
	# aparecia lejos de su nave de verdad, sobre terreno o en medio de
	# edificios de una ciudad que no tienen nada que ver con donde esta
	# parado -reportado jugando de verdad, saltos y atascos desde el primer
	# fotograma nada mas desembarcar en una estacion-. Solo tiene sentido
	# alinear al terreno cuando la nave esta de verdad CERCA de la
	# superficie de ese planeta -mismo umbral que ya usa
	# PilotFPSController._physics_process() para descartar un planeta
	# irrelevante-.
	const UMBRAL_PLANETA_SPAWN := 200.0
	if is_instance_valid(planet_node):
		var to_spawn := spawn_pos - planet_node.global_position
		if to_spawn.length_squared() > 0.001:
			var n_spawn := to_spawn.normalized()
			var rad_val: float = float(planet_node.get("planet_radius")) if "planet_radius" in planet_node else 7000.0
			var seed_val: float = float(planet_node.get("terrain_seed")) if "terrain_seed" in planet_node else 0.0
			var sea_val: float = float(planet_node.get("sea_level")) if "sea_level" in planet_node else 0.0
			var terrain_r := PilotFPS.TERRENO.surface_radius(n_spawn, rad_val, seed_val, sea_val)
			if to_spawn.length() - terrain_r < UMBRAL_PLANETA_SPAWN:
				spawn_pos = planet_node.global_position + n_spawn * (terrain_r + 0.2)
			else:
				# Ese planeta no es de verdad relevante aca: se descarta
				# tambien como referencia de PilotFPSController, para que no
				# le imponga SU relieve (irrelevante) al piloto cuadro a
				# cuadro -mismo criterio, ver planet_node mas abajo-.
				planet_node = null

	if not is_instance_valid(fps_pilot):
		fps_pilot = PilotFPS.new()
		add_child(fps_pilot)
		fps_pilot.interact_pressed.connect(_on_pilot_interact)
	fps_pilot.set_planet_context(planet_node if is_instance_valid(planet_node) else null)
	fps_pilot.velocity = Vector3.ZERO
	# Nave con sitios de bajada conocidos (la Freelancer: el pie de la
	# rampa, el morro, los costados): el primero que este al nivel del suelo
	# bajo la nave -posada cerca del borde de la plataforma de un puesto, la
	# cola de 25 m cuelga por fuera y abajo esta el terreno, 3 m mas bajo- y
	# donde quepa el piloto de pie.
	var bajada := _bajada_conocida(ship_pos, true_up, planet_node)
	if bajada != Vector3.INF:
		spawn_pos = bajada
	if junto_a_escotilla:
		# Recien bajado por la puerta: mirando hacia fuera, de espaldas a la nave.
		fps_pilot.setup_orientation(true_up, spawn_pos, spawn_pos + (spawn_pos - ship_pos))
	else:
		fps_pilot.setup_orientation(true_up, spawn_pos, ship_pos)

	# El panel de vivienda no sirve de nada con el raton capturado para
	# mirar: hay que soltarlo para poder hacer clic en "Reclamar". Se
	# engancha a `visibility_changed` en vez de soltar/recapturar a mano
	# en el propio [V] -asi cubre TAMBIEN el cierre automatico que hace
	# el panel al reclamar con exito, y no solo el toggle manual-. Un
	# metodo propio (no una lambda suelta) para que Godot desconecte
	# solo la señal cuando este HangarInterior se libere al reembarcar.
	if main_manager and main_manager.housing_panel 			and not main_manager.housing_panel.visibility_changed.is_connected(_al_cambiar_vivienda):
		main_manager.housing_panel.visibility_changed.connect(_al_cambiar_vivienda)

	# Modo de decoracion ([B]): amueblar la propia casa. Vive mientras dura
	# este desembarco, como el propio piloto.
	var deco := DECO_MODO.new()
	add_child(deco)
	deco.setup(fps_pilot, planet_node, main_manager)

	# Modo obra ([J]): levantar la casa a mano, en la parcela propia o en una con llave.
	var obra := OBRA_MODO.new()
	add_child(obra)
	obra.setup(fps_pilot, planet_node, main_manager)

	# Vista cenital para elegir el sitio de la casa (desde el panel [V]).
	var colocar := COLOCAR_CASA.new()
	add_child(colocar)
	colocar.setup(fps_pilot, planet_node, main_manager)

	# Almacen de la casa ([K]): mineral entre la bodega y la vivienda.
	var almacen := ALMACEN_PANEL.new()
	add_child(almacen)
	almacen.setup(fps_pilot, planet_node, main_manager)

	# Taller de fabricacion ([N]): con el mineral y las cajas de casa.
	var taller := TALLER_PANEL.new()
	add_child(taller)
	taller.setup(fps_pilot, planet_node, main_manager)

	# El arma de mano junto a una base del desierto (ArmaSuperficie.gd): dormida
	# hasta que el servidor dice que se esta en la zona de una.
	if get_node_or_null("ArmaSuperficie") == null:
		var arma_sup := ARMA_SUPERFICIE.new()
		arma_sup.setup(self)
		add_child(arma_sup)

	# Que otros jugadores vean a este piloto caminando por la superficie.
	# A diferencia del hangar de una estacion -una escena aparte, sin
	# coordenadas de mundo compartidas-, este desembarco SI vive en el
	# mundo real: `spawn_pos` es relativo a `ship_node.global_position`,
	# que es la misma verdad que ya sincroniza el servidor.
	var mirando_inicial := (ship_pos - spawn_pos)
	mirando_inicial = mirando_inicial - true_up * mirando_inicial.dot(true_up)
	if mirando_inicial.length_squared() < 0.001:
		mirando_inicial = horizon_fwd
	# Escala 1.0: este controlador camina a tamaño de mundo -su capsula
	# mide 1,8 a secas, sin el factor del hangar de ciudad-.
	NetworkManager.send_disembark(spawn_pos, mirando_inicial.normalized(), true_up, 1.0)

	# Área de Detección de Proximidad a la Nave para Embarcar
	ship_dock_area = Area3D.new()
	var s_col = CollisionShape3D.new()
	var s_sph = SphereShape3D.new()
	s_sph.radius = 8.0
	s_col.shape = s_sph
	ship_dock_area.add_child(s_col)
	add_child(ship_dock_area)
	ship_dock_area.global_position = ship_pos

	ship_dock_area.body_entered.connect(func(b): if b == fps_pilot: is_near_ship = true; _update_prompt())
	ship_dock_area.body_exited.connect(func(b): if b == fps_pilot: is_near_ship = false; _update_prompt())

	# Escotilla de entrada al interior, si esta nave tiene uno (server/naves.js
	# + tools/blender_<clase>_interior.py). Saliendo por ella ya esta puesta.
	if not _escotilla_datos.has(ship_node):
		_agrega_escotilla(ship_node, true_up)

	# Y las de cualquier OTRA nave con interior que este aterrizada cerca -de
	# otro jugador-: se escanea una sola vez al desembarcar (fase 1, igual de
	# simple que el resto: si alguien aterriza despues, hace falta volver a
	# bajar para verla). Entrar a esta si es una VISITA -crea un pasajero en
	# el servidor-, ver _entra_a_nave().
	if main_manager and "active_ships" in main_manager:
		for id in main_manager.active_ships:
			var n = main_manager.active_ships[id]
			if not is_instance_valid(n) or n == ship_node: continue
			if n.get("entity_type") != "ship" or n.get("is_local_player") == true: continue
			if not n.get("is_landed") or n.get("guardada") == true: continue
			if n.global_position.distance_to(ship_pos) > 150.0: continue
			_agrega_escotilla(n, true_up)

	# Etiqueta 3D flotante sobre la nave posada
	var label_ship = Label3D.new()
	label_ship.text = "🚀 " + ship_node.name + tr("\n[ Pulsa E o H para embarcar ]")
	label_ship.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label_ship.font_size = 72
	label_ship.modulate = Color(0.3, 1.0, 0.5)
	label_ship.position = ship_pos + true_up * 4.5
	add_child(label_ship)
	_rotulo_nave_propia = label_ship

	# Si el servidor expulsa a un pasajero -la nave anfitriona se guarda o
	# despega mientras alguien esta dentro-, hay que sacarlo tambien aqui.
	if not NetworkManager.sale_interior.is_connected(_on_sale_interior_forzada):
		NetworkManager.sale_interior.connect(_on_sale_interior_forzada)
	if not NetworkManager.entra_interior_result.is_connected(_on_entra_interior_result):
		NetworkManager.entra_interior_result.connect(_on_entra_interior_result)


# Monta la escotilla de proximidad de UNA nave (propia o ajena) si su clase
# tiene interior. `nave` es cualquier ShipController; `arriba` es la
# vertical del horizonte donde el piloto esta parado -se reusa la misma
# para todas, aproximacion razonable si estan lo bastante cerca para
# caminar entre ellas-.
func _agrega_escotilla(nave: Node3D, arriba: Vector3) -> void:
	var clase_nave := str(nave.get("ship_model")) if nave.get("ship_model") != null else ""
	if not NAVE_INTERIOR.existe_interior(clase_nave):
		return
	var lado := nave.global_transform.basis.x.normalized()
	var escotilla_pos := nave.global_position + lado * 3.0 + arriba * 0.2
	_escotilla_datos[nave] = {"pos": escotilla_pos, "arriba": arriba}
	var nombre_puerta := "Escotilla"
	# Nave con el interior en su propio modelo (la Freelancer): se entra por
	# la RAMPA de popa. El interior se planta en el umbral de la rampa y
	# mirando al morro, para que coincida con el casco que se ve por fuera;
	# el cartel y el anillo van al pie de la rampa, que es donde se pisa.
	if NAVE_INTERIOR.es_integrado(clase_nave):
		var pivote: Node3D = nave.get("visual_pivot")
		var base: Transform3D = pivote.global_transform if is_instance_valid(pivote) else nave.global_transform
		escotilla_pos = base * NAVE_INTERIOR.pie_rampa_en_nave(clase_nave) + arriba * 0.2
		_escotilla_datos[nave] = {
			"pos": base * NAVE_INTERIOR.umbral_en_nave(clase_nave),
			"arriba": arriba,
			"eje_x": base.basis * NAVE_INTERIOR.adelante_en_nave(clase_nave),
		}
		nombre_puerta = "Rampa"
	# Donde se pisa para entrar (el area de abajo): la escotilla, o el pie
	# de la rampa.
	_escotilla_datos[nave]["puerta"] = escotilla_pos
	_escotilla_datos[nave]["nave_pos"] = nave.global_position
	_escotilla_datos[nave]["nodos"] = []
	var area := Area3D.new()
	var col := CollisionShape3D.new()
	var esf := SphereShape3D.new()
	# 4.0 y no 2.5: el cartel flotante se ve de lejos (billboard, sin
	# limite de distancia), pero el volumen real donde "cuenta" estar
	# parado era chico y sin ninguna marca en el suelo -facil ver el
	# cartel y seguir fuera del area, apretar E y terminar embarcando.
	esf.radius = 4.0
	col.shape = esf
	area.add_child(col)
	add_child(area)
	area.global_position = escotilla_pos
	_interior_targets[area] = nave
	area.body_entered.connect(func(b): if b == fps_pilot: _interior_cerca = nave; _update_prompt())
	area.body_exited.connect(func(b): if b == fps_pilot and _interior_cerca == nave: _interior_cerca = null; _update_prompt())

	var es_propia := nave == ship_node
	if es_propia:
		_agrega_porton(nave, arriba, escotilla_pos, clase_nave)
	var color_escotilla := Color(0.5, 0.9, 1.0) if es_propia else Color(0.6, 1.0, 0.7)
	var label_escotilla := Label3D.new()
	label_escotilla.text = ("🚪 " + nombre_puerta + tr("\n[ E — Entrar ]") if es_propia
		else "🚪 " + nombre_puerta + tr(" de ") + str(nave.get("ship_name")) + tr("\n[ E — Entrar de visita ]"))
	label_escotilla.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label_escotilla.font_size = 60
	label_escotilla.modulate = color_escotilla
	label_escotilla.position = escotilla_pos + arriba * 1.8
	add_child(label_escotilla)
	_marcas_exteriores.append(label_escotilla)
	(_escotilla_datos[nave]["nodos"] as Array).append_array([area, label_escotilla])
	# Sin anillo en el suelo: rompia la inmersion. Ya avisa la HUD, que solo
	# muestra "Pulsa [E]" mientras se esta dentro del area (_update_prompt).


# LAS ESCOTILLAS DE ALREDEDOR, AL DIA. Antes se miraban una sola vez, al
# bajarse: una nave que aterrizaba despues no se podia visitar sin volver a
# subir y bajar, y al bajarse de la de otro en otra ciudad las escotillas
# (incluida la de la nave propia, que se viene al lado) seguian donde se subio.
func _repasa_escotillas() -> void:
	if _dentro_de_nave or not is_planetary or _sin_exterior or _espera_bahia >= 0.0 \
			or not is_instance_valid(fps_pilot) or not is_instance_valid(ship_node):
		return
	var arriba: Vector3 = fps_pilot.up_direction
	# Las que ya no valen: la nave se fue, se movio o se guardo.
	for nave in _escotilla_datos.keys():
		var d: Dictionary = _escotilla_datos[nave]
		var vale: bool = is_instance_valid(nave) and d.has("nave_pos") \
			and (nave as Node3D).global_position.distance_to(d["nave_pos"]) < 3.0 and nave.get("guardada") != true
		if vale and nave != ship_node:
			vale = nave.get("is_landed") == true or nave.get("is_parked") == true
		if not vale:
			_quita_escotilla(nave)
	# La propia, donde este ahora (tras bajarse lejos de la de otro, el
	# servidor la trae al lado): su zona de embarque y su rotulo tambien.
	if not _escotilla_datos.has(ship_node) and ship_node.get("guardada") != true:
		_agrega_escotilla(ship_node, arriba)
		if is_instance_valid(ship_dock_area):
			ship_dock_area.global_position = ship_node.global_position
		if is_instance_valid(_rotulo_nave_propia):
			_rotulo_nave_propia.global_position = ship_node.global_position + arriba * 4.5
	if main_manager == null or not ("active_ships" in main_manager):
		return
	for id in main_manager.active_ships:
		var n = main_manager.active_ships[id]
		if not is_instance_valid(n) or n == ship_node or _escotilla_datos.has(n):
			continue
		if n.get("entity_type") != "ship" or n.get("is_local_player") == true or n.get("guardada") == true:
			continue
		if not (n.get("is_landed") == true or n.get("is_parked") == true):
			continue
		if (n as Node3D).global_position.distance_to(fps_pilot.global_position) > 150.0:
			continue
		_agrega_escotilla(n, arriba)


func _quita_escotilla(nave) -> void:
	var d: Dictionary = _escotilla_datos.get(nave, {})
	for nodo in d.get("nodos", []):
		if is_instance_valid(nodo):
			_marcas_exteriores.erase(nodo)
			_interior_targets.erase(nodo)
			nodo.queue_free()
	_escotilla_datos.erase(nave)
	_porton_datos.erase(nave)
	if _interior_cerca == nave:
		_interior_cerca = null
	if _porton_cerca == nave:
		_porton_cerca = null
	_update_prompt()


# El porton de carga de la nave propia, si su clase tiene (bodegas.json). Su
# posicion sale del MISMO marco que el interior (_monta_interior): eje x hacia
# dentro de la nave, y la vertical del sitio; el origen es la escotilla.
func _agrega_porton(nave: Node3D, arriba: Vector3, escotilla_pos: Vector3, clase_nave: String) -> void:
	var carga: Dictionary = NetworkManager.carga_de_interior(clase_nave)
	var porton = carga.get("porton", null)
	if not (porton is Dictionary):
		return
	var eje_y := arriba.normalized()
	var bruto: Vector3 = -nave.global_transform.basis.x
	var eje_x := (bruto - eje_y * bruto.dot(eje_y)).normalized()
	var eje_z := eje_x.cross(eje_y).normalized()
	var cx := (float(porton["x0"]) + float(porton["x1"])) * 0.5
	var pz := float(porton["z"])
	var nrm: Array = porton.get("normal", [0.0, -1.0])
	var nz := float(nrm[1])
	var nx := float(nrm[0])
	var local_fuera := Vector3(cx + nx * 1.6, 0.0, pz + nz * 1.6)
	var fuera := escotilla_pos + eje_x * local_fuera.x + eje_z * local_fuera.z
	fuera = _a_ras_de_suelo(fuera + eje_y * 3.0)
	_porton_datos[nave] = {
		"fuera": fuera, "arriba": eje_y,
		"sale_hacia": (eje_x * nx + eje_z * nz).normalized(),
		"dentro": Vector3(cx - nx * 1.3, 0.05, pz - nz * 1.3),
		"mira": Vector3(cx - nx * 4.0, 0.05, pz - nz * 4.0),
	}
	var area := Area3D.new()
	var col := CollisionShape3D.new()
	var esf := SphereShape3D.new()
	esf.radius = 2.6
	col.shape = esf
	area.add_child(col)
	add_child(area)
	area.global_position = fuera + eje_y * 0.5
	area.body_entered.connect(func(b): if b == fps_pilot: _porton_cerca = nave; _update_prompt())
	area.body_exited.connect(func(b): if b == fps_pilot and _porton_cerca == nave: _porton_cerca = null; _update_prompt())
	var rotulo := Label3D.new()
	rotulo.text = "📦 Portón de carga\n[ E — Entrar ]"
	rotulo.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	rotulo.font_size = 60
	rotulo.modulate = Color(1.0, 0.8, 0.3)
	add_child(rotulo)
	rotulo.global_position = fuera + eje_y * 2.6
	_marcas_exteriores.append(rotulo)
	if _escotilla_datos.has(nave):
		(_escotilla_datos[nave].get("nodos", []) as Array).append_array([area, rotulo])


func _build_hangar_geometry() -> void:
	# 1. Iluminación Ambiental e Interior para Estación
	var env_node = WorldEnvironment.new()
	var env = Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.02, 0.04, 0.07)
	env.ambient_light_color = Color(0.2, 0.35, 0.5)
	env.ambient_light_energy = 1.2
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env_node.environment = env
	add_child(env_node)

	var sun = DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-45, 30, 0)
	sun.light_color = Color(0.9, 0.95, 1.0)
	sun.light_energy = 1.5
	sun.shadow_enabled = true
	add_child(sun)

	# Luces Neón Hangar Sci-Fi
	var omni1 = OmniLight3D.new()
	omni1.position = Vector3(0, 14, 0)
	omni1.light_color = Color(0.3, 0.8, 1.0)
	omni1.light_energy = 3.5
	omni1.omni_range = 35.0
	add_child(omni1)

	# 2. Suelo del Hangar
	var floor_body = StaticBody3D.new()
	var floor_col = CollisionShape3D.new()
	var floor_box = BoxShape3D.new()
	floor_box.size = Vector3(50, 2, 50)
	floor_col.shape = floor_box
	floor_col.position = Vector3(0, -1, 0)
	floor_body.add_child(floor_col)

	var floor_mesh = MeshInstance3D.new()
	var box_m = BoxMesh.new()
	box_m.size = Vector3(50, 2, 50)
	floor_mesh.mesh = box_m
	
	var mat_floor = StandardMaterial3D.new()
	mat_floor.albedo_color = Color(0.08, 0.10, 0.14)
	mat_floor.metallic = 0.8
	mat_floor.roughness = 0.35
	floor_mesh.material_override = mat_floor
	floor_mesh.position = Vector3(0, -1, 0)
	floor_body.add_child(floor_mesh)
	add_child(floor_body)

	# 3. Paredes
	_build_wall(Vector3(0, 8, -25), Vector3(50, 16, 2), Color(0.06, 0.08, 0.12))
	_build_wall(Vector3(-25, 8, 0), Vector3(2, 16, 50), Color(0.05, 0.07, 0.10))
	_build_wall(Vector3(25, 8, 0), Vector3(2, 16, 50), Color(0.05, 0.07, 0.10))

	# 4. Terminal Interactiva
	var term_body = StaticBody3D.new()
	var term_col = CollisionShape3D.new()
	var term_box = BoxShape3D.new()
	term_box.size = Vector3(3, 2.5, 1.2)
	term_col.shape = term_box
	term_col.position = Vector3(0, 1.25, -23)
	term_body.add_child(term_col)

	var term_mesh = MeshInstance3D.new()
	var tbox = BoxMesh.new()
	tbox.size = Vector3(3, 2.5, 1.2)
	term_mesh.mesh = tbox
	var mat_term = StandardMaterial3D.new()
	mat_term.albedo_color = Color(0.12, 0.3, 0.45)
	mat_term.emission_enabled = true
	mat_term.emission = Color(0.2, 0.7, 0.9)
	mat_term.emission_energy_multiplier = 0.8
	term_mesh.material_override = mat_term
	term_mesh.position = Vector3(0, 1.25, -23)
	term_body.add_child(term_mesh)
	add_child(term_body)

	var term_lbl = Label3D.new()
	term_lbl.text = "💻 TERMINAL DE COMERCIO Y REPARACIONES"
	term_lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	term_lbl.font_size = 72
	term_lbl.modulate = Color(0.4, 0.9, 1.0)
	term_lbl.position = Vector3(0, 3.2, -23)
	add_child(term_lbl)

	terminal_area = Area3D.new()
	var term_a_col = CollisionShape3D.new()
	var term_a_sph = SphereShape3D.new()
	term_a_sph.radius = 3.5
	term_a_col.shape = term_a_sph
	terminal_area.position = Vector3(0, 1, -23)
	terminal_area.add_child(term_a_col)
	add_child(terminal_area)

	terminal_area.body_entered.connect(func(b): if b == fps_pilot: is_near_terminal = true; _update_prompt())
	terminal_area.body_exited.connect(func(b): if b == fps_pilot: is_near_terminal = false; _update_prompt())

	# Área de Embarque en Estación
	ship_dock_area = Area3D.new()
	var s_col = CollisionShape3D.new()
	var s_sph = SphereShape3D.new()
	s_sph.radius = 6.0
	s_col.shape = s_sph
	ship_dock_area.position = Vector3(0, 1, 0)
	ship_dock_area.add_child(s_col)
	add_child(ship_dock_area)

	ship_dock_area.body_entered.connect(func(b): if b == fps_pilot: is_near_ship = true; _update_prompt())
	ship_dock_area.body_exited.connect(func(b): if b == fps_pilot: is_near_ship = false; _update_prompt())

func _build_wall(pos: Vector3, size: Vector3, color: Color) -> void:
	var body = StaticBody3D.new()
	var col = CollisionShape3D.new()
	var box = BoxShape3D.new()
	box.size = size
	col.shape = box
	col.position = pos
	body.add_child(col)

	var mi = MeshInstance3D.new()
	var bmesh = BoxMesh.new()
	bmesh.size = size
	mi.mesh = bmesh
	var mat = StandardMaterial3D.new()
	mat.albedo_color = color
	mat.metallic = 0.5
	mat.roughness = 0.6
	mi.material_override = mat
	mi.position = pos
	body.add_child(mi)
	add_child(body)

func _spawn_parked_ship() -> void:
	if is_instance_valid(ship_node):
		ship_node.reparent(self)
		ship_node.position = Vector3(0, 2.5, 0)
		ship_node.rotation_degrees = Vector3(0, 180, 0)

func _spawn_fps_pilot() -> void:
	fps_pilot = PilotFPS.new()
	fps_pilot.position = Vector3(0, 0.1, -12.0)
	add_child(fps_pilot)
	fps_pilot.interact_pressed.connect(_on_pilot_interact)

func _build_hangar_hud() -> void:
	hud_layer = CanvasLayer.new()
	add_child(hud_layer)

	var title = Label.new()
	_titulo = title
	title.text = "🚶 " + station_name.to_upper()
	title.anchors_preset = Control.PRESET_CENTER_TOP
	title.anchor_left = 0.5
	title.anchor_right = 0.5
	title.offset_left = -300
	title.offset_top = 16
	title.offset_right = 300
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_color_override("font_color", Color(0.4, 0.9, 1.0))
	title.add_theme_font_size_override("font_size", 16)
	hud_layer.add_child(title)
	_titulo_fuera()

	crosshair_label = Label.new()
	crosshair_label.text = "•"
	crosshair_label.anchors_preset = Control.PRESET_CENTER
	crosshair_label.anchor_left = 0.5
	crosshair_label.anchor_top = 0.5
	crosshair_label.anchor_right = 0.5
	crosshair_label.anchor_bottom = 0.5
	crosshair_label.offset_left = -6
	crosshair_label.offset_top = -12
	crosshair_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	crosshair_label.add_theme_color_override("font_color", Color(1, 1, 1, 0.55))
	crosshair_label.add_theme_font_size_override("font_size", 18)
	hud_layer.add_child(crosshair_label)

	prompt_label = Label.new()
	prompt_label.text = ""
	# Abajo en el centro, de lado a lado: con las anclas a medias quedaba
	# fuera de la pantalla y el cartel no se veia nunca.
	prompt_label.anchor_left = 0.0
	prompt_label.anchor_right = 1.0
	prompt_label.anchor_top = 1.0
	prompt_label.anchor_bottom = 1.0
	prompt_label.offset_left = 0
	prompt_label.offset_right = 0
	prompt_label.offset_top = -120
	prompt_label.offset_bottom = -84
	prompt_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	prompt_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	prompt_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	prompt_label.add_theme_color_override("font_color", Color(0.9, 0.95, 1.0))
	prompt_label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
	prompt_label.add_theme_constant_override("outline_size", 6)
	prompt_label.add_theme_font_size_override("font_size", 18)
	hud_layer.add_child(prompt_label)

var _garaje: Node = null

# La HUD de abajo, mas la linea del speeder (sacarlo, montarlo, guardarlo).
# Montado solo cuenta el speeder.
func _update_prompt() -> void:
	if _garaje and _garaje.montado():
		prompt_label.text = _garaje.linea()
		prompt_label.add_theme_color_override("font_color", Color(0.45, 0.85, 1.0))
		return
	_update_prompt_base()
	var extra: String = _garaje.linea() if _garaje else ""
	if extra != "":
		prompt_label.text = extra if prompt_label.text == "" else prompt_label.text + "
" + extra
		if prompt_label.text == extra:
			prompt_label.add_theme_color_override("font_color", Color(0.45, 0.85, 1.0))


func _update_prompt_base() -> void:
	if _dentro_de_nave and _near_porton_interior:
		if _sin_exterior and _planeta_bajo_la_nave() == null:
			prompt_label.text = "🚫 La nave está en pleno vuelo: el portón no se abre."
			prompt_label.add_theme_color_override("font_color", Color(1.0, 0.75, 0.3))
		else:
			prompt_label.text = "👉 Pulsa [E] para SALIR por el portón de carga"
			prompt_label.add_theme_color_override("font_color", Color(1.0, 0.8, 0.3))
		return
	if not _dentro_de_nave and _porton_cerca != null and _interior_cerca == null:
		prompt_label.text = "👉 Pulsa [E] para ENTRAR por el portón de carga"
		prompt_label.add_theme_color_override("font_color", Color(1.0, 0.8, 0.3))
		return
	if _dentro_de_nave and not _apuntado.is_empty():
		prompt_label.text = _texto_apuntado()
		prompt_label.add_theme_color_override("font_color", Color(0.45, 1.0, 0.6))
		return
	if _dentro_de_nave:
		if _near_salida_interior and _rampa_cerrada():
			prompt_label.text = "🔒 La rampa está cerrada · pulsa RAMPA en el panel de la pared"
			prompt_label.add_theme_color_override("font_color", Color(1.0, 0.75, 0.3))
		elif _near_salida_interior and _visitando_ajena and _no_se_puede_bajar(_nave_en_vista) != "":
			prompt_label.text = _no_se_puede_bajar(_nave_en_vista)
			prompt_label.add_theme_color_override("font_color", Color(1.0, 0.75, 0.3))
		elif _near_salida_interior and _sin_exterior and _planeta_bajo_la_nave() == null:
			prompt_label.text = "🚫 La nave está en pleno vuelo: no hay dónde bajar. [H] vuelve a los mandos."
			prompt_label.add_theme_color_override("font_color", Color(1.0, 0.75, 0.3))
		elif _near_salida_interior:
			prompt_label.text = "👉 Pulsa [E] para SALIR de la nave"
			prompt_label.add_theme_color_override("font_color", Color(0.3, 1.0, 0.5))
		elif _asiento_cerca:
			prompt_label.text = "👉 Pulsa [E] para SENTARTE A LOS MANDOS"
			prompt_label.add_theme_color_override("font_color", Color(0.4, 0.85, 1.0))
		elif _sistemas and _sistemas.linea() != "":
			prompt_label.text = _sistemas.linea()
			prompt_label.add_theme_color_override("font_color", Color(1.0, 0.6, 0.35))
		elif _compartimento_cerca >= 0:
			var c: Dictionary = _compartimentos[_compartimento_cerca]
			var accion := "CERRAR" if ANIMACIONES_NAVE.abierto(_anims_vista.get(c["anim"]), c["anim"]) else "ABRIR"
			prompt_label.text = tr("👉 Pulsa [E] para %s %s") % [accion, c["nombre"]]
			prompt_label.add_theme_color_override("font_color", Color(1.0, 0.85, 0.4))
		else:
			# Nada cerca: nada en pantalla (salvo averias a bordo).
			prompt_label.text = _sistemas.resumen() if _sistemas else ""
			prompt_label.add_theme_color_override("font_color", Color(1.0, 0.6, 0.35))
	elif _sistemas and _sistemas.linea() != "":
		prompt_label.text = _sistemas.linea()
		prompt_label.add_theme_color_override("font_color", Color(1.0, 0.6, 0.35))
	elif is_near_terminal:
		prompt_label.text = "👉 Pulsa [E] para ABRIR LA TERMINAL DE COMERCIO Y MERCADO"
		prompt_label.add_theme_color_override("font_color", Color(0.3, 1.0, 0.5))
	elif _interior_cerca != null:
		# La escotilla queda DENTRO del radio de embarcar (a 3 unidades del
		# centro de la nave, con el area de embarcar llegando a 8): parado
		# justo en la puerta hay que poder entrar, no solo embarcar -por
		# eso esta comprobacion va ANTES que is_near_ship, no despues-.
		if _interior_cerca == ship_node:
			prompt_label.text = "👉 Pulsa [E] para ENTRAR por la escotilla"
		else:
			prompt_label.text = tr("👉 Pulsa [E] para ENTRAR de visita en la nave de ") + str(_interior_cerca.get("ship_name"))
		prompt_label.add_theme_color_override("font_color", Color(0.5, 0.9, 1.0))
	elif is_near_ship:
		prompt_label.text = "👉 Pulsa [E] o [H] para EMBARCAR EN LA NAVE Y PREPARAR DESPEGUE"
		prompt_label.add_theme_color_override("font_color", Color(1.0, 0.8, 0.2))
	else:
		prompt_label.text = ""

func _al_cambiar_vivienda() -> void:
	if is_instance_valid(fps_pilot) and main_manager and main_manager.housing_panel:
		fps_pilot._capture_mouse(not main_manager.housing_panel.visible)


func _on_pilot_interact() -> void:
	# Dentro, [H] vuelve a los mandos (_unhandled_input y MainManager): si
	# ademas contara como [E], junto a la escotilla sacaba al piloto fuera
	# y el embarque ya le pillaba lejos de la nave.
	if _dentro_de_nave and is_instance_valid(fps_pilot) and fps_pilot.get("ultima_tecla_interact") == KEY_H:
		return
	if _dentro_de_nave:
		if _pulsa_apuntado():
			return
		if _near_porton_interior:
			_sale_por_porton()
		elif _near_salida_interior:
			if _rampa_cerrada():
				_update_prompt()
			else:
				_sale_por_escotilla()
		elif _asiento_cerca and _sentandose < 0.0:
			_sientate()
		elif _sistemas and _sistemas.interactua():
			_update_prompt()
		elif _compartimento_cerca >= 0:
			var c: Dictionary = _compartimentos[_compartimento_cerca]
			var ap: AnimationPlayer = _anims_vista.get(c["anim"])
			ANIMACIONES_NAVE.pon(ap, c["anim"], not ANIMACIONES_NAVE.abierto(ap, c["anim"]))
			NetworkManager.send_gesto("interactuar")
			_update_prompt()
		return
	if _garaje and _garaje.interactua():
		return
	if _sistemas and _sistemas.interactua():
		_update_prompt()
		return
	if _porton_cerca != null and _interior_cerca == null:
		_entrar_por_porton = true
		_entra_a_nave(_porton_cerca)
		_entrar_por_porton = false
		return
	if is_near_terminal:
		if main_manager and main_manager.city_market:
			fps_pilot._capture_mouse(false)
			main_manager.city_market.open_terminal("💻 TERMINAL DE COMERCIO DE ESTACIÓN")
	elif _interior_cerca != null:
		# Mismo orden que en _update_prompt(): la escotilla esta dentro
		# del radio de embarcar, asi que tiene que ganar ella.
		_entra_a_nave(_interior_cerca)
	elif is_near_ship:
		_undock_and_return_to_space()
	else:
		# Si presiona E lejos pero está en desembarco, también puede re-embarcar si presiona H
		pass


# ------------------------------------------------------------
#  Interior de la nave (fase 1: solo mientras esta aterrizada)
# ------------------------------------------------------------

# Mientras se espera la respuesta del servidor a un c_entra_interior
# (nave AJENA: la propia entra directo, sin red). Guarda la clase y la
# nave de repuesto por si la respuesta no las trae -la nave real hace
# falta despues para la ventana-portal, ver _monta_interior().
var _clase_pendiente: String = ""
var _objetivo_pendiente: Node3D = null

func _entra_a_nave(objetivo: Node3D) -> void:
	if not is_instance_valid(fps_pilot) or _dentro_de_nave or not is_instance_valid(objetivo):
		return
	var clase_nave := str(objetivo.get("ship_model")) if objetivo.get("ship_model") != null else ""
	if not NAVE_INTERIOR.existe_interior(clase_nave):
		return
	if objetivo == ship_node:
		_monta_interior(clase_nave, objetivo)
	else:
		# De visita en una nave ajena: el servidor decide -puede que ya se
		# haya guardado o despegado entre que se vio la escotilla y se
		# pulso [E]-, asi que se espera su respuesta (_on_entra_interior_result)
		# antes de montar nada.
		_clase_pendiente = clase_nave
		_objetivo_pendiente = objetivo
		NetworkManager.send_entra_interior(str(objetivo.get("player_id")))


func _on_entra_interior_result(info: Dictionary) -> void:
	if _clase_pendiente == "":
		return  # no era para nosotros (ya se resolvio, o nunca se pidio)
	var clase_nave := _clase_pendiente
	var nave_real := _objetivo_pendiente
	_clase_pendiente = ""
	_objetivo_pendiente = null
	if not bool(info.get("ok", false)):
		prompt_label.text = "🚫 " + str(info.get("razon", "No se pudo entrar."))
		return
	_visitando_ajena = true
	_pasajero_id = str(info.get("pasajeroId", ""))
	_monta_interior(str(info.get("clase", clase_nave)), nave_real)


# Cerca del origen del mundo -ver el comentario grande junto a
# ORIGEN_INTERIOR, mas abajo- pero con la ORIENTACION real de la nave
# (arriba_interior sigue siendo la vertical de verdad del sitio donde esta
# aterrizada o aparcada): la gravedad de adentro se sigue sintiendo
# correcta, solo la posicion en el mundo cambia. `nave_real` es el
# ShipController de verdad; comun a la nave propia y a una ajena ya
# autorizada.
const ORIGEN_INTERIOR := Vector3(0.0, 500.0, 0.0)

func _monta_interior(clase_nave: String, nave_real: Node3D) -> void:
	# Se guarda donde estaba, para devolverlo exactamente ahi al salir.
	_fuera_pos = fps_pilot.global_position
	_fuera_up = fps_pilot.up_direction
	_fuera_mira = -fps_pilot.global_transform.basis.z
	_planeta_guardado = fps_pilot.planet_node
	_fuera_collision_mask = fps_pilot.collision_mask

	_nave_interior = NAVE_INTERIOR.new()
	_nave_interior.name = "NaveInterior"
	add_child(_nave_interior)
	# Mismo sitio y vertical que ya calculo _agrega_escotilla() para el
	# cartel/anillo de ESTA nave -no se vuelve a calcular a mano para que
	# no quede ni un centimetro de diferencia con donde el jugador ve la
	# escotilla-. El eje +x del interior ("la puerta mira a -x, adentro
	# es +x") apunta hacia el CENTRO de la nave real (-lado), como
	# caminar de verdad hacia dentro de un vehiculo parado al lado.
	var datos: Dictionary = _escotilla_datos.get(nave_real, {})
	# La vertical de VERDAD del interior -el piso esta orientado segun
	# esto, no segun el eje Y del mundo salvo coincidencia-. Hace falta
	# guardarla para darsela al piloto mas abajo: setup_orientation() con
	# Vector3.UP fijo, mientras el piso real esta inclinado, hacia que el
	# personaje creyera que la gravedad tira para un lado y el suelo
	# estuviera para otro -se caia como si no hubiera colision, aunque la
	# habia-.
	var arriba_interior := Vector3.UP
	# Donde esta de verdad la nave: ahi va la copia que se VE (la fisica va
	# a ORIGEN_INTERIOR).
	var t_real := Transform3D(Basis(), nave_real.global_position if is_instance_valid(nave_real) else _fuera_pos)
	# Con el interior en el propio modelo (la Freelancer), la vista tiene que
	# caer EXACTAMENTE sobre el casco que se ve por fuera, y se toma de su
	# pivote tal como esta AHORA. Posada en terreno irregular la nave va
	# inclinada con la ladera y alzada sobre sus patas (AsientoNave.gd): con la
	# vertical del planeta que se guardo en la escotilla, la bodega quedaba a
	# nivel dentro de un casco inclinado y la loma asomaba por el suelo.
	if not datos.is_empty() and NAVE_INTERIOR.es_integrado(clase_nave) and is_instance_valid(nave_real):
		var pivote: Node3D = nave_real.get("visual_pivot")
		if is_instance_valid(pivote):
			var base := pivote.global_transform.orthonormalized()
			datos = datos.duplicate()
			datos["pos"] = base * NAVE_INTERIOR.umbral_en_nave(clase_nave)
			datos["arriba"] = base.basis.y.normalized()
			datos["eje_x"] = base.basis * NAVE_INTERIOR.adelante_en_nave(clase_nave)
	if datos.is_empty():
		# Red de seguridad: no deberia pasar, _agrega_escotilla siempre
		# corre antes de que esta escotilla sea entrable. Tambien cerca del
		# origen -ver ORIGEN_INTERIOR-, orientacion Y del mundo a falta de
		# otra cosa mejor.
		_nave_interior.global_position = ORIGEN_INTERIOR
	else:
		# OJO: basis.x de la nave real y "arriba" (la vertical del sitio)
		# NO tienen por que ser perpendiculares -la nave puede haber
		# quedado con algo de banqueo propio al aterrizar-. Cruzarlos tal
		# cual daba una base SESGADA, no una rotacion pura: exactamente el
		# mismo tipo de problema ya documentado en el proyecto con bases
		# "zurdas" bajo create_trimesh_collision(), que puede hornear
		# colision degenerada o con normales invertidas -de ahi que el
		# piloto atravesara el piso como si no tuviera colision-. Se
		# ortogonaliza de verdad (Gram-Schmidt contra la vertical), mismo
		# patron que ya usa horizon_fwd/horizon_right mas arriba en
		# _setup_planetary_disembark().
		var eje_y: Vector3 = datos.arriba.normalized()
		var eje_x_bruto: Vector3 = datos.get("eje_x", -nave_real.global_transform.basis.x)
		var eje_x := (eje_x_bruto - eje_y * eje_x_bruto.dot(eje_y))
		if eje_x.length_squared() < 0.001:
			# Nave casi de canto respecto a esta vertical -rarisimo, pero
			# sin esto eje_x saldria (0,0,0)-: se prueba con basis.z.
			eje_x_bruto = -nave_real.global_transform.basis.z
			eje_x = (eje_x_bruto - eje_y * eje_x_bruto.dot(eje_y))
		eje_x = eje_x.normalized()
		var eje_z := eje_x.cross(eje_y).normalized()
		# EL INTERIOR SE PLANTA CERCA DEL ORIGEN DEL MUNDO, NO EN LA
		# POSICION REAL DE LA NAVE.
		#
		# Toda la sesion de diagnostico -banco tras banco, esquina tras
		# esquina- llego siempre a la misma conclusion: EN EL ORIGEN, con
		# la MISMA inclinacion real, caminar por este interior es perfecto,
		# cero incidentes, todas las veces. Lejos del origen (donde la nave
		# esta de verdad, tipicamente a decenas de miles de unidades) la
		# malla horneada del casco -paredes, muebles, todo- pierde
		# precision de vertices en coma flotante: cuantizada, dos triangulos
		# que deberian tocarse exacto quedan con un hueco o una superposicion
		# de milimetros, y ahi es donde move_and_slide() no puede decidir
		# como resolver la colision. Reforzar esquina por esquina con
		# cilindros y paredes analiticas (ver NaveInterior.gd) bajo la
		# frecuencia de esos saltos en un 96% pero no a cero: cada arreglo
		# puntual corria el problema a la esquina de al lado -la malla
		# entera tiene el mismo problema, no solo los umbrales-.
		#
		# La unica forma de que el 100% de la malla este SIEMPRE en la zona
		# donde ya se probo, una y otra vez, que la precision alcanza: no
		# reforzar cada punto conflictivo, sino plantar el interior entero
		# donde esa precision YA es perfecta.
		#
		# Lo que se VE, en cambio, sigue en la posicion real: plantar solo
		# la fisica aca hacia que por las ventanas se viera el vacio -el
		# planeta lejano, como si la nave flotara en el espacio, aunque
		# estuviera posada a pocos metros del suelo-. Por eso se dibuja una
		# copia solo visual del interior en `t_real` y una camara espejo
		# que repite alli cada movimiento del piloto (ver _copia_camara()).
		# La entrada y la salida siguen
		# siendo exactas: `punto_entrada()`/`mira_entrada()` son locales al
		# propio interior (funcionan igual este donde este), y `_fuera_pos`
		# -adonde se vuelve al salir- se guardo ANTES de este cambio, en la
		# posicion real de afuera: volver a los mandos deja al piloto
		# exactamente donde estaba, al lado de la nave de verdad.
		_nave_interior.global_transform = Transform3D(Basis(eje_x, eje_y, eje_z), ORIGEN_INTERIOR)
		t_real = Transform3D(Basis(eje_x, eje_y, eje_z), datos.pos)
		arriba_interior = eje_y
	if not _nave_interior.carga(clase_nave, fps_pilot):
		_nave_interior.queue_free()
		_nave_interior = null
		if _visitando_ajena:
			NetworkManager.send_sale_interior()
			_visitando_ajena = false
			_pasajero_id = ""
		return
	_nave_interior.cerca_de_salida_cambio.connect(func(cerca): _near_salida_interior = cerca; _update_prompt())

	# Ocultar el casco de VERDAD, no la nave entera: nave_real sigue en el
	# arbol (fisica, luces, script) y solo su visual_pivot -la parte que se
	# ve desde fuera- estorba desde dentro.
	if is_instance_valid(nave_real):
		var visual_pivot: Node3D = nave_real.get("visual_pivot")
		if is_instance_valid(visual_pivot):
			visual_pivot.visible = false
			_visual_oculto = visual_pivot
		# El cartel con el nombre de la nave tampoco: flota justo en medio
		# de la bodega.
		var rotulo_nave = nave_real.get("name_label")
		if rotulo_nave is Node3D:
			(rotulo_nave as Node3D).visible = false
			_rotulo_oculto = rotulo_nave
	_muestra_marcas_exteriores(false)

	fps_pilot.set_planet_context(null)
	fps_pilot.velocity = Vector3.ZERO
	fps_pilot.setup_orientation(arriba_interior, _nave_interior.punto_entrada(), _nave_interior.mira_entrada())
	# Despues de plantar al piloto: la camara espejo arranca ya en su ojo.
	_monta_vista(clase_nave, t_real, nave_real)
	_nave_en_vista = nave_real
	_anims_vista = NAVE_INTERIOR.pose_vista(_vista)
	if _visitando_ajena and is_instance_valid(nave_real):
		_host_pos0 = nave_real.global_position
		_monta_piloto_espejo(clase_nave, nave_real)
	# La rampa de la vista, como este la de verdad ahora mismo (sin animar).
	_rampa_vista = not _visitando_ajena and is_instance_valid(nave_real) and nave_real.get("rampa_abierta") == true
	if not _visitando_ajena:
		ANIMACIONES_NAVE.pon(_anims_vista.get("Rampa_Abrir"), "Rampa_Abrir", _rampa_vista, true)
	_asiento = {} if _visitando_ajena else NAVE_INTERIOR.asiento(clase_nave)
	_asiento_cerca = false
	_sentandose = -1.0
	_monta_cabina_interior(clase_nave)
	# Desde los mandos ([H]) no se aparece en la rampa: se levanta uno del
	# asiento y se queda de pie a su lado.
	if _sin_exterior and not _visitando_ajena and not _asiento.is_empty() and not _entrar_por_porton:
		_ponte_junto_al_asiento(arriba_interior)
	_correderas = NAVE_INTERIOR.puertas_correderas(_vista)
	_correderas_fisica = NAVE_INTERIOR.puertas_correderas(_nave_interior)
	_compartimentos = NAVE_INTERIOR.compartimentos(clase_nave)
	_compartimento_cerca = -1
	# Despues de la vista: las piezas se cuelgan de la copia que se ve.
	_deco_nave = DECO_NAVE.new()
	var id_nave := str(nave_real.get("player_id")) if is_instance_valid(nave_real) and nave_real.get("player_id") != null else ""
	_deco_nave.setup(_nave_interior, _vista, fps_pilot, id_nave, clase_nave, not _visitando_ajena)
	add_child(_deco_nave)
	if not _visitando_ajena:
		_bodega = BODEGA.new()
		_bodega.setup(_nave_interior, _vista, clase_nave)
		add_child(_bodega)
		if _sistemas:
			_sistemas.piloto = fps_pilot
			_sistemas.contexto_interior(_nave_interior, _vista, clase_nave)
		_monta_porton_interior(nave_real)
		if _entrar_por_porton and _porton_datos.has(nave_real):
			var d: Dictionary = _porton_datos[nave_real]
			fps_pilot.setup_orientation(arriba_interior, _nave_interior.to_global(d["dentro"]),
				_nave_interior.to_global(d["mira"]))
	elif _sistemas and is_instance_valid(nave_real) and nave_real.get("player_id") != null:
		# De visita: los sistemas de la nave del compañero (si es de tu
		# escuadron, el servidor deja repararlos con tus componentes).
		_sistemas.piloto = fps_pilot
		_sistemas.contexto_interior(_nave_interior, _vista, clase_nave, str(nave_real.get("player_id")))
	# La pose se sigue mandando, pero en LOCAL al interior -el mismo Node3D
	# que ya sirve para instanciarlo-, morro incluido: quien vaya dentro (o
	# mire por la rampa) ve caminar a los demas por el pasillo aunque la nave
	# vuele (ShipController._marco_para_avatares). De visita en una AJENA la
	# recibe el pasajero; en la PROPIA va aparte (`pose_interior`, footInt en
	# el servidor) para no tocar footX, que es la nave: con eso miden las cajas
	# y el taller si se esta a pie junto a ella.
	fps_pilot.pose_pausada = false
	fps_pilot.pose_frame = _nave_interior
	fps_pilot.pose_dir_local = true
	fps_pilot.pose_interior = not _visitando_ajena
	# Una ultima pose, en la nave: si se entra deprisa (la pose sale cada
	# 0,1 s) el servidor se quedaba con la de fuera -en el muelle- y dentro
	# rechazaba colocar cajas por "lejos de la nave".
	if not _visitando_ajena and is_instance_valid(nave_real):
		NetworkManager.send_foot_pose(nave_real.global_position, -nave_real.global_transform.basis.z, arriba_interior)
	_dentro_de_nave = true
	# El panel de vivienda abierto al entrar se quedaria soltando el raton.
	if main_manager and main_manager.housing_panel and main_manager.housing_panel.visible:
		main_manager.housing_panel.open_terminal()
	_near_salida_interior = false
	_update_prompt()


# [E] en la escotilla, desde dentro.
#
# Si se entro caminando desde fuera, _sale_de_nave() devuelve al piloto a
# `_fuera_pos`. Pero si se entro directo desde los mandos
# (_setup_desembarco_en_vuelo) nunca hubo un "fuera": `_fuera_pos` es donde
# nacio el piloto, cerca del origen del mundo -donde esta la estacion-, y
# salir ahi lo dejaba cayendo desde la estacion hacia el planeta (reportado
# jugando). En ese caso el "fuera" se monta ahora, al lado de la escotilla,
# con el mismo desembarco de siempre.
func _sale_por_escotilla() -> void:
	if _visitando_ajena:
		_sale_de_visita()
		return
	if not _sin_exterior:
		_sale_de_nave()
		return
	if _planeta_bajo_la_nave() == null:
		# En pleno vuelo no hay suelo al que bajar: se queda dentro, el
		# cartel ya lo dice (ver _update_prompt()).
		_update_prompt()
		return
	_sale_de_nave()
	_sin_exterior = false
	_setup_planetary_disembark(true)
	_update_prompt()


# El planeta si la nave esta de verdad sobre su superficie (mismo umbral de
# 200 que _setup_planetary_disembark y PilotFPSController), o null.
func _planeta_bajo_la_nave() -> Node3D:
	if not is_instance_valid(ship_node):
		return null
	var planeta: Node3D = null
	if ship_node.has_method("_busca_planeta"):
		planeta = ship_node._busca_planeta()
	if not is_instance_valid(planeta):
		return null
	var rel := ship_node.global_position - planeta.global_position
	if rel.length_squared() < 0.001:
		return null
	var rad_val: float = float(planeta.get("planet_radius")) if "planet_radius" in planeta else 7000.0
	var seed_val: float = float(planeta.get("terrain_seed")) if "terrain_seed" in planeta else 0.0
	var sea_val: float = float(planeta.get("sea_level")) if "sea_level" in planeta else 0.0
	var suelo := PilotFPS.TERRENO.surface_radius(rel.normalized(), rad_val, seed_val, sea_val)
	return planeta if rel.length() - suelo < 200.0 else null


# La zona de salida del porton, por dentro: como la de la escotilla.
func _monta_porton_interior(nave_real: Node3D) -> void:
	_near_porton_interior = false
	if not _porton_datos.has(nave_real) or not is_instance_valid(_nave_interior):
		return
	var d: Dictionary = _porton_datos[nave_real]
	var area := Area3D.new()
	area.name = "SalidaPorton"
	var col := CollisionShape3D.new()
	var esf := SphereShape3D.new()
	esf.radius = 1.5
	col.shape = esf
	area.add_child(col)
	area.collision_mask = 0xFFFF
	_nave_interior.add_child(area)
	area.position = d["dentro"]
	area.body_entered.connect(func(b): if b == fps_pilot: _near_porton_interior = true; _update_prompt())
	area.body_exited.connect(func(b): if b == fps_pilot: _near_porton_interior = false; _update_prompt())


# [E] junto al porton, desde dentro: se sale por el, al suelo de fuera.
func _sale_por_porton() -> void:
	var d: Dictionary = _porton_datos.get(ship_node, {})
	if d.is_empty():
		_sale_por_escotilla()
		return
	if _sin_exterior:
		if _planeta_bajo_la_nave() == null:
			_update_prompt()
			return
		_sale_de_nave()
		_sin_exterior = false
		_setup_planetary_disembark(true)
	else:
		_sale_de_nave()
	var fuera: Vector3 = d["fuera"]
	var arriba: Vector3 = d["arriba"]
	fps_pilot.setup_orientation(arriba, fuera + arriba * 0.05, fuera + (d["sale_hacia"] as Vector3) * 3.0)
	_update_prompt()


func _sale_de_nave(lejos: bool = false) -> void:
	if not _dentro_de_nave or not is_instance_valid(fps_pilot):
		return
	_desmonta_piloto_espejo()
	if is_instance_valid(_bodega):
		_bodega.queue_free()
	_bodega = null
	if _sistemas:
		_sistemas.apaga()
	_near_porton_interior = false
	if is_instance_valid(_deco_nave):
		_deco_nave.queue_free()
	_deco_nave = null
	_desmonta_cabina_interior()
	_desmonta_vista()
	_compartimentos = []
	_anims_vista = {}
	_correderas = []
	_correderas_fisica = []
	_asiento = {}
	_asiento_cerca = false
	_sentandose = -1.0
	_compartimento_cerca = -1
	if is_instance_valid(_visual_oculto):
		_visual_oculto.visible = true
	_visual_oculto = null
	if is_instance_valid(_rotulo_oculto):
		_rotulo_oculto.visible = true
	_rotulo_oculto = null
	_muestra_marcas_exteriores(true)
	fps_pilot.set_planet_context(_planeta_guardado)
	fps_pilot.velocity = Vector3.ZERO
	fps_pilot.setup_orientation(_fuera_up, _fuera_pos, _fuera_pos + _fuera_mira)
	fps_pilot.collision_mask = _fuera_collision_mask
	fps_pilot.pose_pausada = false
	fps_pilot.pose_frame = null
	fps_pilot.pose_dir_local = false
	fps_pilot.pose_interior = false
	_nave_en_vista = null
	if _visitando_ajena:
		NetworkManager.send_sale_interior(lejos)
	elif _sistemas and is_instance_valid(ship_node):
		_sistemas.piloto = fps_pilot
		_sistemas.contexto_fuera(ship_node)
	_dentro_de_nave = false
	_visitando_ajena = false
	_pasajero_id = ""
	_near_salida_interior = false
	if is_instance_valid(_nave_interior):
		# queue_free() borra al FINAL del fotograma: sin esto, su _process
		# de ese mismo fotograma ve al piloto ya afuera y lo "rescata" de
		# vuelta a su umbral -dentro de una copia que esta por desaparecer,
		# cerca del origen del mundo-.
		_nave_interior.set_process(false)
		_nave_interior.queue_free()
	_nave_interior = null
	_update_prompt()


# La copia que se ve, en la posicion real de la nave, y la camara que mira
# desde ahi. La fisica no se entera: el piloto sigue caminando por la copia
# de ORIGEN_INTERIOR con su propia camara, que simplemente deja de ser la
# activa. Si algo falla (sin GLB) se queda como antes: se ve la copia fisica.
func _monta_vista(clase_nave: String, t_real: Transform3D, nave_real: Node3D = null) -> void:
	var librea: Dictionary = nave_real.librea_efectiva() 			if is_instance_valid(nave_real) and nave_real.has_method("librea_efectiva") else {}
	_vista = _nave_interior.crea_vista(clase_nave, librea)
	if _vista == null:
		return
	# Si el dueño cambia de librea con alguien dentro, la vista tambien.
	if is_instance_valid(nave_real) and nave_real.has_signal("pintura_cambio"):
		_nave_pintada = nave_real
		if not nave_real.pintura_cambio.is_connected(_repinta_vista):
			nave_real.pintura_cambio.connect(_repinta_vista)
	add_child(_vista)
	if is_instance_valid(nave_real) and "matricula" in nave_real:
		PinturaNave.pon_matricula(_vista.get_node_or_null("Malla"), str(nave_real.matricula))
	_vista.global_transform = t_real
	_nave_interior.oculta_visual()
	_espejo = t_real * _nave_interior.global_transform.affine_inverse()
	_vista_pivote = null
	if is_instance_valid(nave_real):
		var piv = nave_real.get("visual_pivot")
		if piv is Node3D and is_instance_valid(piv):
			_vista_pivote = piv
			_vista_rel = (piv as Node3D).global_transform.orthonormalized().affine_inverse() * t_real
	_camara_real = Camera3D.new()
	_camara_real.name = "CamaraVistaReal"
	add_child(_camara_real)
	_copia_camara()
	_camara_real.make_current()
	# Justo antes de dibujar, despues de TODO el _process y la fisica del
	# fotograma (mirar con el raton, balanceo al caminar, agacharse): la
	# camara espejo nunca va un fotograma atrasada respecto del piloto.
	if not RenderingServer.frame_pre_draw.is_connected(_copia_camara):
		RenderingServer.frame_pre_draw.connect(_copia_camara)


# La copia y el espejo, donde esta ahora el casco de verdad.
func _sigue_casco() -> void:
	if not is_instance_valid(_vista) or not is_instance_valid(_vista_pivote) or not is_instance_valid(_nave_interior):
		return
	var t_real := _vista_pivote.global_transform.orthonormalized() * _vista_rel
	if t_real.is_equal_approx(_vista.global_transform):
		return
	_vista.global_transform = t_real
	_espejo = t_real * _nave_interior.global_transform.affine_inverse()


# Tambien cada fotograma, por si frame_pre_draw no llega (sin ventana, en los
# bancos de prueba headless no se dibuja nada).
func _process(delta: float) -> void:
	if _espera_bahia >= 0.0:
		_espera_bahia -= delta
		if _espera_bahia < 0.0 and is_instance_valid(fps_pilot):
			# ModoAPie no se hizo cargo (la nave propia no quedo en ese almacen):
			# de vuelta adonde se estaba antes de entrar.
			if not _fuera_antes.is_empty():
				fps_pilot.set_planet_context(_fuera_antes["planeta"])
				fps_pilot.setup_orientation(_fuera_antes["up"], _fuera_antes["pos"], _fuera_antes["pos"] + _fuera_antes["mira"])
			fps_pilot.set_physics_process(true)
	if _dentro_de_nave and _visitando_ajena:
		_sincroniza_rampa_vista()
	_repaso_t -= delta
	if _repaso_t <= 0.0:
		_repaso_t = REPASO_ESCOTILLAS
		_repasa_escotillas()
	if is_instance_valid(_camara_real):
		_copia_camara()
	_busca_compartimento()
	_busca_asiento()
	if _sentandose >= 0.0:
		_sentandose += delta
		if _sentandose >= SEGUNDOS_SENTARSE:
			_sentandose = -1.0
			# Sentado en el asiento se sigue en la cabina: si la camara de
			# vuelo estaba en persecucion, saltaba a la vista de fuera.
			if main_manager and main_manager.get("camera") != null \
					and main_manager.camera.has_method("pon_vista_cabina"):
				main_manager.camera.pon_vista_cabina(true)
			_sale_de_nave()
			_undock_and_return_to_space()
			return
	_levantandose_process(delta)
	_cabina_process(delta)
	if not _correderas.is_empty() and _dentro_de_nave and is_instance_valid(_vista) 			and is_instance_valid(_nave_interior) and is_instance_valid(fps_pilot):
		var p_int: Vector3 = _nave_interior.to_local(fps_pilot.global_position)
		# En la nave propia la puerta la mueve su boton; de visita, se abre sola.
		var abierta := -1
		if not _placas.is_empty():
			abierta = 1 if bool(ship_node.estado_cabina().get("puerta_cabina", false)) else 0
		NAVE_INTERIOR.mueve_puertas(_correderas, _vista, p_int, delta, abierta)
		NAVE_INTERIOR.mueve_puertas(_correderas_fisica, _nave_interior, p_int, delta, abierta)


# ¿Esta el piloto delante del asiento de los mandos? (en la copia fisica)
func _busca_asiento() -> void:
	var cerca := false
	if _dentro_de_nave and not _asiento.is_empty() and _sentandose < 0.0 and is_instance_valid(_nave_interior) \
			and is_instance_valid(fps_pilot):
		var p: Vector3 = _nave_interior.to_local(fps_pilot.global_position)
		var d: Vector3 = _asiento["donde"]
		cerca = Vector2(p.x - d.x, p.z - d.z).length() < NAVE_INTERIOR.ALCANCE_ASIENTO and absf(p.y - d.y) < 1.0
	if cerca != _asiento_cerca:
		_asiento_cerca = cerca
		_update_prompt()


# [E] junto al asiento: el piloto deja de andar y la camara va al asiento.
func _sientate() -> void:
	_sentandose = 0.0
	_asiento_cerca = false
	if is_instance_valid(_camara_real):
		_camara_desde = _camara_real.global_transform
	elif is_instance_valid(fps_pilot):
		_camara_desde = fps_pilot.camera.global_transform
	if is_instance_valid(fps_pilot):
		fps_pilot.velocity = Vector3.ZERO
		fps_pilot.set_physics_process(false)
		fps_pilot.set_process_unhandled_input(false)
	prompt_label.text = ""


# Donde van los ojos ya sentado, en el mundo (en la vista, la copia que se ve).
func _ojo_sentado() -> Transform3D:
	var ojo: Vector3 = _asiento["ojo"]
	var base: Transform3D = _vista.global_transform if is_instance_valid(_vista) else _nave_interior.global_transform
	var morro := base.basis.x.normalized()
	var arriba := base.basis.y.normalized()
	return Transform3D(Basis.looking_at(morro, arriba), base * ojo)


# El compartimento mas cercano al piloto, en planta, dentro del alcance.
# La distancia se mide en la copia FISICA del interior, que es donde camina.
func _busca_compartimento() -> void:
	var cerca := -1
	if _dentro_de_nave and not _compartimentos.is_empty() and is_instance_valid(_nave_interior) \
			and is_instance_valid(fps_pilot):
		var p: Vector3 = _nave_interior.to_local(fps_pilot.global_position)
		var mejor: float = NAVE_INTERIOR.ALCANCE_COMPARTIMENTO
		for i in _compartimentos.size():
			var d: Vector3 = _compartimentos[i]["donde"]
			var dist := Vector2(p.x - d.x, p.z - d.z).length()
			if dist < mejor and absf(p.y - d.y) < 1.2:
				mejor = dist
				cerca = i
	if cerca != _compartimento_cerca:
		_compartimento_cerca = cerca
		_update_prompt()


func _copia_camara() -> void:
	if not is_instance_valid(_camara_real) or not is_instance_valid(fps_pilot) 			or not is_instance_valid(fps_pilot.camera):
		return
	_sigue_casco()
	var ojo: Camera3D = fps_pilot.camera
	if _sentandose >= 0.0 and not _asiento.is_empty():
		var t := clampf(_sentandose / SEGUNDOS_SENTARSE, 0.0, 1.0)
		t = t * t * (3.0 - 2.0 * t)
		_camara_real.global_transform = _camara_desde.interpolate_with(_ojo_sentado(), t)
		return
	_camara_real.global_transform = _espejo * ojo.global_transform
	if _levantandose >= 0.0 and not _asiento.is_empty():
		var tl := clampf(_levantandose / SEGUNDOS_LEVANTARSE, 0.0, 1.0)
		tl = tl * tl * (3.0 - 2.0 * tl)
		_camara_real.global_transform = _ojo_sentado().interpolate_with(_camara_real.global_transform, tl)
	# En tercera persona (P) el cuerpo tambien se ve desde la copia real:
	# camina en la fisica y se dibuja reflejado, como la camara.
	var vista_p = fps_pilot.get("vista")
	if vista_p != null:
		vista_p.refleja(_espejo)
	_camara_real.fov = ojo.fov
	_camara_real.near = ojo.near
	_camara_real.far = ojo.far
	_camara_real.cull_mask = ojo.cull_mask
	_camara_real.environment = ojo.environment
	_camara_real.attributes = ojo.attributes


var _nave_pintada: Node3D = null

func _repinta_vista() -> void:
	if is_instance_valid(_vista) and is_instance_valid(_nave_pintada):
		PinturaNave.pinta(_vista.get_node_or_null("Malla"), _nave_pintada.librea_efectiva())
		PinturaNave.pon_matricula(_vista.get_node_or_null("Malla"), str(_nave_pintada.get("matricula")))


func _desmonta_vista() -> void:
	if RenderingServer.frame_pre_draw.is_connected(_copia_camara):
		RenderingServer.frame_pre_draw.disconnect(_copia_camara)
	if is_instance_valid(_nave_pintada) and _nave_pintada.pintura_cambio.is_connected(_repinta_vista):
		_nave_pintada.pintura_cambio.disconnect(_repinta_vista)
	_nave_pintada = null
	if is_instance_valid(_vista):
		# Los de los demas que caminaban por aqui (ShipController los cuelga de
		# la vista): no se van con ella. Escondidos hasta que su nave les
		# busque otro marco en el siguiente paquete.
		for av in get_tree().get_nodes_in_group("avatar_remoto"):
			if is_instance_valid(av) and _vista.is_ancestor_of(av):
				av.get_parent().remove_child(av)
				get_parent().add_child(av)
				(av as Node3D).visible = false
		_vista.queue_free()
	_vista = null
	if is_instance_valid(_camara_real):
		_camara_real.current = false
		_camara_real.queue_free()
	_camara_real = null
	if is_instance_valid(fps_pilot) and is_instance_valid(fps_pilot.camera):
		fps_pilot.camera.make_current()
	if is_instance_valid(fps_pilot) and fps_pilot.get("vista") != null:
		fps_pilot.vista.sin_reflejo()


func _exit_tree() -> void:
	if RenderingServer.frame_pre_draw.is_connected(_copia_camara):
		RenderingServer.frame_pre_draw.disconnect(_copia_camara)
	if NetworkManager.refineria_cambio.is_connected(_al_cambiar_refineria):
		NetworkManager.refineria_cambio.disconnect(_al_cambiar_refineria)


# El servidor saca a un pasajero (server/juego/a_bordo.js) cuando la nave
# anfitriona entra en el almacen de una ciudad, salta de sistema o desaparece.
# Despegar ya no: se viaja con ella. Se le contesta igual con c_sale_interior
# -el servidor ya borro al pasajero, pero asi suelta la visita de esta
# conexion; sin eso, la siguiente visita salia "ya estas dentro de otra nave"-.
func _on_sale_interior_forzada(info: Dictionary) -> void:
	if not (_dentro_de_nave and _visitando_ajena and str(info.get("pasajeroId", "")) == _pasajero_id):
		return
	var host := _nave_en_vista
	match str(info.get("motivo", "")):
		"salto":
			# Nadie salta de pie: a los mandos de la nave propia, que el servidor
			# lleva al otro sistema junto a la anfitriona.
			_sale_de_nave()
			# El cartel de abajo se va con este nodo: a las noticias.
			if main_manager and main_manager.get("noticias") != null:
				main_manager.noticias.anuncia("🌀 Saltáis juntos: en un salto nadie va de pie. Vuelves a los mandos de tu nave, a su lado.")
			_undock_and_return_to_space()
		"guardada":
			if is_instance_valid(host) and _ha_viajado(host):
				# La anfitriona baja al almacen de una ciudad y la nave propia queda
				# guardada en ese mismo almacen: ModoAPie saca al piloto a la bahia en
				# cuanto lo sepa (ModoAPie._process). Mientras, quieto junto a la
				# plataforma: la camara cerca hace que el hangar se monte.
				_fuera_antes = {"pos": _fuera_pos, "up": _fuera_up, "mira": _fuera_mira, "planeta": _planeta_guardado}
				var arriba := _arriba_de(host)
				_fuera_pos = host.global_position + arriba * 1.0
				_fuera_up = arriba
				_fuera_mira = -host.global_transform.basis.z
				_planeta_guardado = host._busca_planeta() if host.has_method("_busca_planeta") else null
				_sale_de_nave()
				fps_pilot.velocity = Vector3.ZERO
				fps_pilot.set_physics_process(false)
				_espera_bahia = 4.0
			else:
				_sale_de_nave()
		_:
			_sale_de_nave()
			_aviso_fuera("⚠ La nave en la que ibas ya no está: vuelves junto a la tuya.")


# Un aviso en el cartel de abajo que se va solo.
func _aviso_fuera(texto: String) -> void:
	if prompt_label == null:
		return
	prompt_label.text = texto
	prompt_label.add_theme_color_override("font_color", Color(1.0, 0.8, 0.35))
	get_tree().create_timer(3.5).timeout.connect(func():
		if is_instance_valid(self) and prompt_label != null and prompt_label.text == texto:
			_update_prompt())


func _arriba_de(nave: Node3D) -> Vector3:
	if "arriba_servidor" in nave and (nave.arriba_servidor as Vector3).length_squared() > 0.5:
		return (nave.arriba_servidor as Vector3).normalized()
	return nave.global_transform.basis.y.normalized()


## La copia del interior en la que se dibuja a quien camina por `nave`, si
## ahora mismo se esta dentro de ella; null si no (ShipController).
func vista_de(nave: Node3D) -> Node3D:
	if not _dentro_de_nave or not is_instance_valid(_vista) or not is_instance_valid(nave):
		return null
	return _vista if nave == _nave_en_vista else null


# ¿Se ha movido la anfitriona desde que se subio? (lo mismo que
# a_bordo.haViajado en el servidor, con margen: alli son 30 m)
func _ha_viajado(host: Node3D) -> bool:
	return is_instance_valid(host) and host.global_position.distance_to(_host_pos0) > VIAJE_MINIMO


# Por que no se puede bajar ahora de la nave de la visita ("" si se puede).
func _no_se_puede_bajar(host: Node3D) -> String:
	if not is_instance_valid(host):
		return ""
	# Esperando en la bahia ("plataforma") ya se puede bajar: la nave esta quieta abajo.
	if not (str(host.get("hangar_fase")) in ["", "plataforma"]):
		return "⏳ La plataforma del hangar lleva la nave: espera a que llegue a la bahía."
	if host.get("rampa_cerrada") == true:
		return "🔒 La rampa está cerrada: pídele al piloto que la abra."
	if host.get("is_landed") == true:
		return ""
	if host.get("is_parked") == true and _planeta_bajo(host) != null:
		return ""
	return "🚫 La nave está en vuelo: espera a que aterrice para bajarte."


# El planeta si `nave` esta de verdad sobre su superficie (mismo umbral de 200
# que _planeta_bajo_la_nave), o null.
func _planeta_bajo(nave: Node3D) -> Node3D:
	if not is_instance_valid(nave) or not nave.has_method("_busca_planeta"):
		return null
	var planeta: Node3D = nave._busca_planeta()
	if not is_instance_valid(planeta):
		return null
	var rel := nave.global_position - planeta.global_position
	if rel.length_squared() < 0.001:
		return null
	var rad_val: float = float(planeta.get("planet_radius")) if "planet_radius" in planeta else 7000.0
	var seed_val: float = float(planeta.get("terrain_seed")) if "terrain_seed" in planeta else 0.0
	var sea_val: float = float(planeta.get("sea_level")) if "sea_level" in planeta else 0.0
	var suelo := PilotFPS.TERRENO.surface_radius(rel.normalized(), rad_val, seed_val, sea_val)
	return planeta if rel.length() - suelo < 200.0 else null


# [E] en la rampa (o [H]) yendo de visita: bajarse donde este la nave AHORA.
# Si no se ha movido, como siempre (a donde se estaba antes de entrar); si ha
# viajado, al pie de su rampa, y la nave propia se viene al lado (el servidor,
# con `lejos`).
func _sale_de_visita() -> void:
	var host := _nave_en_vista
	if not is_instance_valid(host):
		_sale_de_nave()
		return
	var motivo := _no_se_puede_bajar(host)
	if motivo != "":
		_aviso_fuera(motivo)
		return
	if not _ha_viajado(host):
		_sale_de_nave()
		return
	var arriba := _arriba_de(host)
	var planeta := _planeta_bajo(host)
	var sitio := _bajada_conocida(host.global_position, arriba, planeta, host)
	if sitio == Vector3.INF:
		var clase := str(host.get("ship_model"))
		var pivote = host.get("visual_pivot")
		if NAVE_INTERIOR.es_integrado(clase) and pivote is Node3D and is_instance_valid(pivote):
			sitio = (pivote as Node3D).global_transform * NAVE_INTERIOR.pie_rampa_en_nave(clase)
		else:
			sitio = host.global_position + host.global_transform.basis.x.normalized() * 6.0
		if is_instance_valid(planeta):
			var c := planeta.global_position
			var dir := (sitio - c).normalized()
			var R: float = float(planeta.get("planet_radius")) if "planet_radius" in planeta else 7000.0
			sitio = c + dir * (PREDICCION._suelo(planeta, dir, R) + 0.2)
	_fuera_pos = sitio
	_fuera_up = arriba
	var fuera := sitio - host.global_position
	fuera = fuera - arriba * fuera.dot(arriba)
	_fuera_mira = fuera.normalized() if fuera.length_squared() > 0.01 else -host.global_transform.basis.z
	_planeta_guardado = planeta
	_sale_de_nave(true)
	# Ya en el sitio nuevo: las escotillas de alrededor (y la propia, cuando
	# llegue) se rehacen en el siguiente repaso.
	_repaso_t = 0.0


# El piloto de la anfitriona, sentado en la copia del interior.
func _monta_piloto_espejo(clase_nave: String, nave_real: Node3D) -> void:
	_desmonta_piloto_espejo()
	if not is_instance_valid(_vista) or not NAVE_INTERIOR.es_integrado(clase_nave) or not ("piloto_espejo" in nave_real):
		return
	var malla := _vista.get_node_or_null("Malla") as Node3D
	if malla and malla.has_meta("integrado") and malla.get_child_count() > 0:
		malla = malla.get_child(0) as Node3D
	if malla == null:
		return
	var ps = PILOTO_SENTADO.new()
	ps.monta(malla)
	ps.es_local = false
	ps.visible = false
	# Su placa de botones, sujeta al asiento como en ShipController._monta_consola.
	var consola := CABINA.placa_consola()
	var asiento := malla.find_child("Asiento", true, false) as Node3D
	if asiento:
		var base: Transform3D = asiento.get_meta("base", asiento.transform)
		consola.transform = base.affine_inverse() * consola.transform
		asiento.add_child(consola)
	else:
		malla.add_child(consola)
	nave_real.piloto_espejo = ps
	nave_real.consola_espejo = consola
	_piloto_espejo = ps


func _desmonta_piloto_espejo() -> void:
	if is_instance_valid(_nave_en_vista) and "piloto_espejo" in _nave_en_vista \
			and _nave_en_vista.piloto_espejo == _piloto_espejo:
		_nave_en_vista.piloto_espejo = null
		_nave_en_vista.consola_espejo = null
	_piloto_espejo = null

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT \
			and _dentro_de_nave and not _apuntado.is_empty() and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		_pulsa_apuntado()
		get_viewport().set_input_as_handled()
		return
	if event is InputEventKey and event.pressed and event.keycode == KEY_H:
		if _dentro_de_nave:
			# Dentro de la nave propia [H] es "a los mandos", haya exterior o
			# no: por _undock_and_return_to_space, que avisa al servidor de
			# que el piloto sube (send_board). Antes, con exterior, solo se
			# salia del interior y MainManager quitaba el hangar sin avisar:
			# el servidor seguia viendo al piloto a pie e ignoraba los mandos
			# (la nave posada no despegaba).
			get_viewport().set_input_as_handled()
			if _visitando_ajena:
				# De visita no hay mandos propios aqui dentro: es bajarse (donde
				# este la nave ahora), como por la rampa.
				_sale_de_visita()
				return
			_sale_de_nave()
			_undock_and_return_to_space()
		elif is_planetary and not _junto_a_la_nave():
			# Caminando por el planeta lejos de la nave, [H] no teletransporta
			# a la cabina: hay que volver andando (o en el speeder) hasta ella.
			# Se consume aqui para que MainManager tampoco embarque con la H.
			get_viewport().set_input_as_handled()
			prompt_label.text = "🚶 Estás lejos de la nave: acércate a ella para embarcar"
			prompt_label.add_theme_color_override("font_color", Color(1.0, 0.75, 0.3))
			get_tree().create_timer(2.5).timeout.connect(func():
				if is_instance_valid(self):
					_update_prompt())
		else:
			_undock_and_return_to_space()
	# [V]ivienda: cualquier punto del planeta puede ser una parcela, asi
	# que a diferencia del mercado no hace falta estar cerca de nada
	# para abrir el panel -solo estar caminando en campo abierto. El
	# raton se suelta/recaptura solo, ver _setup_planetary_disembark().
	# Dentro de la nave no: el panel queda tapado por la vista interior y,
	# abierto, suelta el raton cada fotograma -ni [Tab] lo recuperaba-.
	elif event is InputEventKey and event.pressed and event.keycode == KEY_V \
			and is_planetary and not _dentro_de_nave and main_manager and main_manager.housing_panel:
		main_manager.housing_panel.open_terminal()

# Le vuelve a decir al servidor que este piloto va a pie, donde esta. Dentro
# de la nave propia la posicion no importa (no se manda pose, ver
# _monta_interior): la de la nave, como al entrar directo desde los mandos.
# De visita en una nave ajena no hace falta: va en su slot de pasajero.
func resincroniza_a_pie() -> void:
	if _visitando_ajena or not is_instance_valid(fps_pilot) or not is_instance_valid(ship_node):
		return
	if _dentro_de_nave:
		var arriba: Vector3 = ship_node.global_transform.basis.y.normalized()
		if "arriba_servidor" in ship_node and (ship_node.arriba_servidor as Vector3).length_squared() > 0.5:
			arriba = (ship_node.arriba_servidor as Vector3).normalized()
		NetworkManager.send_disembark(ship_node.global_position, -ship_node.global_transform.basis.z, arriba, 1.0)
	else:
		NetworkManager.send_disembark(fps_pilot.global_position, -fps_pilot.global_transform.basis.z,
			fps_pilot.up_direction, 1.0)


func _al_perder_a_pie() -> void:
	resincroniza_a_pie()
	# Lo que se pidio, otra vez, cuando el servidor ya haya leido el desembarco.
	get_tree().create_timer(0.25).timeout.connect(func(): NetworkManager.reintenta_caja())


## A pie fuera de la nave: si esta al lado (zona de embarque, escotilla o
## porton de la propia nave) y puede volver a los mandos con [H].
func _junto_a_la_nave() -> bool:
	return is_near_ship or (_interior_cerca != null and _interior_cerca == ship_node) \
		or (_porton_cerca != null and _porton_cerca == ship_node)


func _undock_and_return_to_space() -> void:
	# Solo el desembarco en campo abierto lo mando -el de estacion nunca
	# aviso al bajar, asi que no hay nada que retirar aqui-.
	if is_planetary:
		NetworkManager.send_board()
	if main_manager:
		Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
		if main_manager.has_method("undock_from_hangar"):
			main_manager.undock_from_hangar()
		else:
			queue_free()


# ------------------------------------------------------------
#  CABINA A PIE: botones fisicos, pantallas y luces
# ------------------------------------------------------------

const CABINA = preload("res://scripts/CabinaFreelancer.gd")
# Hasta donde llega la mano (y la mirada) para pulsar un boton o una pantalla.
const ALCANCE_BOTON := 2.5
const SEGUNDOS_LEVANTARSE := 0.9

var _placas: Array = []
var _luces_vista: Dictionary = {}
var _lentes_vista: Dictionary = {}
var _agujas_vista: Dictionary = {}
var _tubo_vista: ShaderMaterial = null
var _omni_vista: Dictionary = {}
var _luces_antes := ""
var _avionica_int: Node = null
# Lo que hay bajo la mirada: {"tipo": "boton"|"pantalla", "id": ...} o vacio.
var _apuntado: Dictionary = {}
var _levantandose := -1.0
var _titulo: Label = null


# Solo en la nave PROPIA con cabina integrada (la Freelancer): las placas de
# botones, la consola, las luces por zonas y las pantallas.
func _monta_cabina_interior(clase_nave: String) -> void:
	_placas = []
	_luces_vista = {}
	_lentes_vista = {}
	_agujas_vista = {}
	_tubo_vista = null
	_omni_vista = {}
	_luces_antes = ""
	_apuntado = {}
	_avionica_int = null
	if _visitando_ajena or not is_instance_valid(_vista) or not NAVE_INTERIOR.es_integrado(clase_nave) \
			or not is_instance_valid(ship_node) or not ship_node.has_method("estado_cabina"):
		return
	for p in CABINA.placas_pared():
		_vista.add_child(p)
		_placas.append(p)
	var malla := _vista.get_node_or_null("Malla") as Node3D
	# "Malla" esta en coordenadas del interior; el .glb, colocado con
	# glb_a_interior(), es su primer hijo. La consola y las pantallas se
	# miden en coordenadas del .glb.
	if malla and malla.has_meta("integrado") and malla.get_child_count() > 0:
		malla = malla.get_child(0) as Node3D
	if malla:
		var consola := CABINA.placa_consola()
		malla.add_child(consola)
		# La palanca de salto del pedestal, en reposo: la misma cabina.
		CABINA.asegura_palanca(malla)
		_placas.append(consola)
		CABINA.despeja_pantallas(malla)
		_luces_vista = CABINA.separa_luces(malla)
		# Lo vivo del tablero (avisos, relojes, tubo), igual que sentado.
		_lentes_vista = CABINA.lentes_avisos(malla)
		_agujas_vista = CABINA.agujas(malla)
		_tubo_vista = CABINA.monta_tubo(malla)
		if ship_node.has_method("avionica_para_interior"):
			_avionica_int = ship_node.avionica_para_interior(malla)
	for l in _vista.get_children():
		if l is OmniLight3D:
			var z := CABINA.zona_de_x((l as OmniLight3D).position.x)
			if not _omni_vista.has(z):
				_omni_vista[z] = []
			_omni_vista[z].append(l)
	_aplica_cabina_interior()


func _desmonta_cabina_interior() -> void:
	if _avionica_int != null and is_instance_valid(ship_node) and ship_node.has_method("suelta_avionica_interior"):
		ship_node.suelta_avionica_interior()
	_avionica_int = null
	_placas = []
	_luces_vista = {}
	_omni_vista = {}
	_apuntado = {}
	# Si sale mientras aun se levanta, que no se quede sin fisica fuera.
	if _levantandose >= 0.0 and is_instance_valid(fps_pilot):
		fps_pilot.set_physics_process(true)
	_levantandose = -1.0


func _aplica_cabina_interior() -> void:
	if not is_instance_valid(ship_node) or not ship_node.has_method("estado_cabina"):
		return
	var est: Dictionary = ship_node.estado_cabina()
	var clave := "%s%s%s" % [est.get("luces_bodega"), est.get("luces_trip"), est.get("luces_cabina")]
	if clave == _luces_antes:
		return
	_luces_antes = clave
	CABINA.pon_luces(_luces_vista, est)
	for z in _omni_vista:
		for l in _omni_vista[z]:
			if is_instance_valid(l):
				(l as OmniLight3D).visible = bool(est.get(z, true))


const PARPADEO_REFINERIA := 1.4
var _parpadeo := 0.0


func _al_cambiar_refineria(info: Dictionary) -> void:
	if bool(info.get("arranca", false)):
		_parpadeo = PARPADEO_REFINERIA


# Las luces de la bodega mientras dura el parpadeo: caen de golpe y
# vuelven a tirones. `f` multiplica su energia (1, normal).
func _parpadea_bodega(delta: float) -> void:
	if _parpadeo <= 0.0:
		return
	_parpadeo = maxf(0.0, _parpadeo - delta)
	var pasado := PARPADEO_REFINERIA - _parpadeo
	var f := 1.0
	if _parpadeo > 0.0:
		f = 0.12 if pasado < 0.25 else (randf_range(0.25, 1.0) if randf() < 0.6 else 0.3)
	var est: Dictionary = ship_node.estado_cabina()
	if not bool(est.get("luces_bodega", true)):
		return
	for l in _omni_vista.get("luces_bodega", []):
		if not is_instance_valid(l):
			continue
		var o := l as OmniLight3D
		if not o.has_meta("e0"):
			o.set_meta("e0", o.light_energy)
		o.light_energy = float(o.get_meta("e0")) * f
	for mi in _luces_vista.get("luces_bodega", []):
		if not is_instance_valid(mi):
			continue
		var m := (mi as MeshInstance3D).material_override as StandardMaterial3D
		var orig := (mi as MeshInstance3D).get_meta("encendido") as StandardMaterial3D
		if m != null and orig != null:
			m.emission_energy_multiplier = orig.emission_energy_multiplier * f


# Para los bancos: ¿estan parpadeando ahora las luces de la bodega?
func luces_bodega_parpadeando() -> bool:
	return _parpadeo > 0.0


# Cada fotograma: botones, luces y lo que se mira.
func _cabina_process(delta: float) -> void:
	if not _dentro_de_nave or _placas.is_empty() or not is_instance_valid(ship_node):
		return
	CABINA.actualiza(_placas, ship_node.estado_cabina(), delta)
	if not _lentes_vista.is_empty() and ship_node.has_method("avisos_cabina"):
		CABINA.pon_avisos(_lentes_vista, ship_node.avisos_cabina(delta), Time.get_ticks_msec() / 1000.0)
	if not _agujas_vista.is_empty() and ship_node.has_method("valores_relojes"):
		CABINA.pon_agujas(_agujas_vista, ship_node.valores_relojes(), delta)
	if _tubo_vista != null:
		_tubo_vista.set_shader_parameter("encendida", 1.0 if bool(ship_node.estado_cabina().get("avionica", true)) else 0.0)
	_aplica_cabina_interior()
	_parpadea_bodega(delta)
	_sincroniza_rampa_vista()
	_busca_apuntado()


# El boton o la pantalla que hay justo en el centro de la vista.
func _busca_apuntado() -> void:
	var cam: Camera3D = _camara_real if is_instance_valid(_camara_real) else (fps_pilot.camera if is_instance_valid(fps_pilot) else null)
	var nuevo := {}
	if cam != null and _sentandose < 0.0 and _levantandose < 0.0:
		var o := cam.global_position
		var d := -cam.global_transform.basis.z
		var b := CABINA.boton_en_rayo(_placas, o, d, ALCANCE_BOTON)
		var alcance: float = float(b.get("dist", ALCANCE_BOTON))
		var id_pantalla := ""
		if _avionica_int != null:
			id_pantalla = _avionica_int.senala_rayo(o, d, alcance)
		if id_pantalla != "":
			nuevo = {"tipo": "pantalla", "id": id_pantalla}
		elif not b.is_empty():
			nuevo = {"tipo": "boton", "id": str(b["id"])}
		else:
			# Un viajero sentado (ViajerosCabina): [E] o clic para hablarle.
			var vc := get_tree().get_first_node_in_group("viajeros_cabina")
			var asp: String = vc.viajero_en_rayo(o, d, 2.2) if vc != null else ""
			if asp != "":
				nuevo = {"tipo": "viajero", "id": asp}
	elif _avionica_int != null:
		_avionica_int.senala_rayo(Vector3.ZERO, Vector3.UP, 0.0)
	if nuevo != _apuntado:
		_apuntado = nuevo
		if crosshair_label:
			crosshair_label.add_theme_color_override("font_color",
				Color(0.4, 1.0, 0.55, 0.95) if not nuevo.is_empty() else Color(1, 1, 1, 0.55))
		_update_prompt()


# Para CargaAPie: con la mirada en un boton, la [E] no es para las cajas.
func apunta_a_control() -> bool:
	return not _apuntado.is_empty()


func _pulsa_apuntado() -> bool:
	if _apuntado.is_empty() or not is_instance_valid(ship_node):
		return false
	var id := str(_apuntado["id"])
	if _apuntado["tipo"] == "viajero":
		var vc := get_tree().get_first_node_in_group("viajeros_cabina")
		if vc != null:
			vc.habla(id)
		return true
	if _apuntado["tipo"] == "boton":
		ship_node.accion_cabina(id)
		CABINA.hunde(_placas, id)
	elif _avionica_int != null:
		_avionica_int.pulsa()
	NetworkManager.send_gesto("interactuar")
	_luces_antes = ""
	_update_prompt()
	return true


func _texto_apuntado() -> String:
	if _apuntado.is_empty():
		return ""
	if _apuntado["tipo"] == "pantalla":
		return "[E] o clic · pulsar en la pantalla"
	if _apuntado["tipo"] == "viajero":
		var vc := get_tree().get_first_node_in_group("viajeros_cabina")
		return tr("[E] Hablar con %s") % (vc.nombre_de(str(_apuntado["id"])) if vc != null else "el viajero")
	var id := str(_apuntado["id"])
	var est: Dictionary = ship_node.estado_cabina() if is_instance_valid(ship_node) else {}
	var on := bool(est.get(id, false))
	var accion := "apagar" if on else "encender"
	if id == "puerta_cabina" or id == "rampa":
		accion = "cerrar" if on else "abrir"
	return tr("[E] %s · %s") % [str(CABINA.ROTULOS.get(id, id)).replace("\n", " ").capitalize(), accion]


# Al levantarse de los mandos: de pie JUNTO AL ASIENTO, mirando al pasillo
# de la cabina, y la camara sube desde los ojos del piloto sentado.
func _ponte_junto_al_asiento(arriba: Vector3) -> void:
	var d: Vector3 = _asiento["donde"]
	# A la derecha del asiento central, entre el y la consola lateral, mirando
	# a la puerta de la cabina.
	var pie := d + Vector3(0.75, 0.05, 0.85)
	fps_pilot.setup_orientation(arriba, _nave_interior.to_global(pie), _nave_interior.to_global(pie + Vector3(-1.6, 0.0, -0.6)))
	fps_pilot.velocity = Vector3.ZERO
	_levantandose = 0.0
	fps_pilot.set_physics_process(false)


func _levantandose_process(delta: float) -> void:
	if _levantandose < 0.0:
		return
	_levantandose += delta
	if _levantandose >= SEGUNDOS_LEVANTARSE:
		_levantandose = -1.0
		if is_instance_valid(fps_pilot):
			fps_pilot.set_physics_process(true)


func _titulo_fuera() -> void:
	if _titulo == null:
		return
	var tw := create_tween()
	tw.tween_interval(3.5)
	tw.tween_property(_titulo, "modulate:a", 0.0, 1.0)


func _rampa_cerrada() -> bool:
	if _visitando_ajena:
		return is_instance_valid(_nave_en_vista) and _nave_en_vista.get("rampa_cerrada") == true
	return is_instance_valid(ship_node) and ship_node.get("rampa_cerrada") == true


# La rampa de la copia que se ve dentro. La vista se monta con la rampa
# abierta (pose de posada) y nada la movia: el boton RAMPA cambiaba la nave
# de fuera -oculta mientras se esta dentro- y aqui no se veia bajar ni subir.
# Sigue a la de la nave real (rampa_abierta), con su animacion.
var _rampa_vista := true

func _sincroniza_rampa_vista() -> void:
	var ap: AnimationPlayer = _anims_vista.get("Rampa_Abrir")
	if ap == null:
		return
	var nave := _nave_en_vista if is_instance_valid(_nave_en_vista) else ship_node
	var quiero: bool = nave.get("rampa_abierta") == true
	if quiero == _rampa_vista:
		return
	_rampa_vista = quiero
	ANIMACIONES_NAVE.pon(ap, "Rampa_Abrir", quiero)
