extends Node3D
const OpcionesVideo = preload("res://scripts/OpcionesVideo.gd")

const HullBuilder = preload("res://scripts/ShipHullBuilder.gd")
const ANIMACIONES_NAVE = preload("res://scripts/AnimacionesNave.gd")
const NAVE_INTERIOR = preload("res://scripts/NaveInterior.gd")
const _ROCAS_MALLA = preload("res://scripts/RocasMalla.gd")

# --- Modelo NOMAD ---
#
# El casco viene de blender/nave_nomad.py, exportado a glTF con la
# animacion del tren dentro. Mide 9,90 unidades de largo en el modelo; la
# nave generada a la que sustituye media 5,2 de eslora por 7,2 de
# envergadura, asi que se reduce para no cambiar de golpe el encuadre de
# la camara ni desbordar la burbuja de escudo, que es una esfera de 4,2.
const MODELO_NOMAD := "res://assets/nomad.glb"
const ESCALA_NOMAD := 0.68
# Un solo clip con todo el tren. El nombre lleva biblioteca porque se
# monta aparte de las que trae el glTF.
const ANIM_TREN := "nomad/tren"
# Por debajo de esta altura sobre el terreno se saca el tren. Es holgada a
# proposito: el ciclo dura un segundo y queda feo verlo terminar de bajar
# a un metro del suelo.
const TREN_ALTITUD := 420.0

# --- Freelancer MAX ---
#
# Desde el 25/9/2026 es la nave del explorador ("scout"), en lugar del
# NOMAD: naves/nave_freelancer_max, 38 m de eslora A TAMAÑO REAL (escala
# 1), para que su interior se pueda recorrer a pie con el piloto de 1,8.
# El .glb tiene el morro en -Z y el tren apoya en y=0; el juego vuela con
# el morro en +Z y posa la nave con su origen LANDING_CLEARANCE (3 u,
# server/server.js) por encima del suelo. De ahi el medio giro y la
# bajada de 3.
const MODELO_FREELANCER := "res://assets/naves/freelancer_max.glb"
const FREELANCER_BAJADA := 3.0
const ANIM_TREN_FREELANCER := "Tren_Desplegar"
const ANIM_RAMPA := "Rampa_Abrir"
# Los cuatro motores (centro de cada tobera), en coordenadas del juego:
# un punto (x, y, z) del .glb queda en (-x, y - 3, -z).
const TOBERAS_FREELANCER := [
	Vector3(-7.94, 1.55, -16.7), Vector3(7.94, 1.55, -16.7),
	Vector3(-10.95, 1.55, -16.7), Vector3(10.95, 1.55, -16.7),
]
# Las toberas miden 1,8 de diametro; el penacho se hizo para las del NOMAD.
const PENACHO_FREELANCER := 2.2
# Radio del escudo: la esfera de la escena mide 4,2 y la nave, 38 x 36.
const ESCUDO_FREELANCER := 5.2
# Donde van los ojos del piloto en la cabina (el asiento central), en
# coordenadas del juego. La camara de cabina lo lee de aqui.
const OJO_FREELANCER := Vector3(0.0, 0.9, 13.75)
# Y la cabeza un poco baja: mirando al frente, las pantallas del tablero
# quedaban en el borde de abajo del cuadro, medio cortadas.
const INCLINA_FREELANCER := -17.0
# Y la camara de persecucion, lo bastante lejos para ver la nave entera.
const DISTANCIA_CAMARA_FREELANCER := 80.0

# El casco montado: el NOMAD o la Freelancer (el nombre es historico).
var nomad_root: Node3D = null
var es_freelancer := false
var tren_animador: AnimationPlayer = null
var tren_fuera := false
# Nombre del clip del tren en `tren_animador` (cambia segun el casco).
var _anim_tren := ANIM_TREN
# Freelancer: un reproductor por animacion (ver AnimacionesNave.gd).
var animadores: Dictionary = {}
var rampa_abierta := false
# La rampa cerrada a mano (boton RAMPA): la manda el servidor, la ven todos.
var rampa_cerrada := false
# Para la camara (CameraOrbit.gd): ojo de cabina y distancia minima de
# persecucion propios de este casco. Vector3.INF / 0 = los de siempre.
var ojo_cabina := Vector3.INF
var inclina_cabina := 0.0
var distancia_camara := 0.0
var penachos: Array[MeshInstance3D] = []
var _motor_visual := 1.0

# Salida de las cuatro toberas, en coordenadas del juego y ya escaladas.
#
# Salen del modelo, convertidas una sola vez: un punto (x, y, z) de
# nave_nomad.py llega a Godot como (-x, z, y), porque el .glb se exporta
# girado 180 grados para que el morro caiga en +Z y ademas el glTF usa Y
# como vertical. Las de abajo son las gondolas grandes.
const TOBERAS := [
	Vector3(-2.18, -0.63, -2.45), Vector3(2.18, -0.63, -2.45),
	Vector3(-2.07, 0.69, -1.33), Vector3(2.07, 0.69, -1.33),
]
# Solo las naves de verdad llevan casco: asteroides, puertas y planetas
# usan esta misma escena y se limitan a esconder sus piezas.
# Que modelo de nave es y a que se dedica, tal cual lo manda el servidor.
# Solo se usan para dibujar: ninguna regla del juego depende de ellas.
var modelo_nave: String = ""
# La clase de nave del jugador (server/naves.js): "scout", "crucero"...
var ship_model: String = "scout"
# El "modelo" con el que llego la nave en setup(): al volver al explorador
# es al que se regresa (el de la clase lo pisa mientras dura).
var _modelo_propio: String = ""
# Materiales del ultimo casco montado (apply_materials). Se guardan para
# poder rehacer el casco sin recalcular nada.
var _hull_mat: ShaderMaterial = null
var _glass_mat: StandardMaterial3D = null
# Lo que monta_freelancer()/try_load_glb_mesh() tocan de la escena, tal
# como venia de fabrica, para poder deshacerlo al cambiar de clase.
var _defectos_casco: Dictionary = {}
var oficio_nave: String = ""
var es_nave_pilotada := true

@export var player_id: String = ""
@export var ship_name: String = ""
var target_position: Vector3 = Vector3.ZERO

# --- Interpolacion por instantaneas ---
#
# El servidor manda posiciones 10 veces por segundo. Perseguir la ultima
# con un lerp exponencial da un DIENTE DE SIERRA: la nave pega un tiron
# al llegar cada paquete y se va frenando hasta el siguiente. Medido en
# crucero, la velocidad instantanea variaba un 71% y por eso la nave
# parecia ir a saltos mientras el terreno, que no depende de la red, se
# veia fluido.
#
# La solucion NO es sincronizar un reloj con las marcas de llegada: esas
# marcas tiemblan, y el recorrido da un escalon en cada paquete (probado:
# la velocidad pasaba a oscilar entre 0 y 183 u/s). Se usa una COLA. Las
# posiciones se consumen en orden y el avance entre dos consecutivas lo
# marca un reloj propio, asi que dentro de cada tramo el movimiento es
# exactamente uniforme y el temblor de la red solo cambia cuanto se
# llena la cola.
const SNAPSHOT_COLA_MAX := 4
# Un salto mayor que esto no es movimiento: es curvatura o cambio de
# sistema. Ahi no se interpola, se coloca.
const SNAPSHOT_TELEPORT := 400.0

var _snap_prev_pos: Vector3 = Vector3.ZERO
var _snap_next_pos: Vector3 = Vector3.ZERO
var _snap_cola: Array[Vector3] = []
var _snap_iniciado: bool = false
# Avance dentro del tramo actual, de 0 a 1.
var _snap_u: float = 0.0
# El final del posado, visual (ver _actualiza_prediccion): desfase con el que
# se planto, velocidad de llegada, cuanto dura y por donde va (-1 = nada).
var _posado_desfase := Vector3.ZERO
var _posado_vel := Vector3.ZERO
var _posado_dur := 1.0
var _posado_t := -1.0
# Duracion de un tramo, suavizada. El ritmo del servidor es fijo, asi que
# promediarlo se acerca mas a la verdad que creerse la ultima medida.
var _snap_span: float = 0.1
var _snap_t_ultimo: float = 0.0
var target_rot_y: float = 0.0
var target_rot_x: float = 0.0
var current_speed: float = 0.0
var max_speed: float = 17.5
var is_local_player: bool = false
var current_bank_angle: float = 0.0
var current_pitch_angle: float = 0.0
var anim_time: float = 0.0

var shield_hp: float = 100.0
var armor_hp: float = 100.0
var hull_hp: float = 100.0
# Los maximos, para las barras del panel de objetivo: un crucero pirata
# lleva 200 de escudo y con un tope de 100 la barra no bajaba del lleno.
var max_shield_hp: float = 100.0
var max_armor_hp: float = 100.0
var max_hull_hp: float = 100.0
var cap_energy: float = 100.0

# --- Lo que leen las pantallas de la cabina ---
# Alcance del radar de la cabina, en unidades. El mismo que el radar del
# HUD, para que los dos digan lo mismo.
const RADAR_RANGO := 9000.0

var cargo_hold: Dictionary = {}
var cargo_used: float = 0.0
var cargo_capacity: float = 0.0
var credits: float = 0.0
var stalling: bool = false
var motores_on: bool = true
# Cuanto falta para que los motores, recien encendidos, se den por
# optimos para despegar. 0 = listos. Ver _datos_avionica() y MFDLienzo.
const MOTOR_CALENTAMIENTO := 5.0
var _motor_calentando: float = 0.0
var locked_target_id: String = ""
var shield_flash_timer: float = 0.0
# Escudo con la forma del casco (ver _escudo_del_casco): una copia de cada
# malla, hinchada, que cuelga de la malla original y se va con ella.
var _escudo_piel: Array = []
var _escudo_mat: ShaderMaterial = null
# Piezas de menos de esto (en metros) no suman a la silueta del escudo.
const ESCUDO_PIEZA_MIN := 0.4
var is_warping_state: bool = false

var entity_type: String = "ship"
var ore_type: String = ""
var ore_amount: int = 0
var max_ore: int = 500
var is_entity_configured: bool = false

@onready var name_label: Label3D = $NameLabel
@onready var visual_pivot: Node3D = $VisualPivot
@onready var ship_mesh: MeshInstance3D = $VisualPivot/ShipMesh
@onready var wings_mesh: MeshInstance3D = $VisualPivot/WingsMesh
@onready var wing_tip_left: MeshInstance3D = $VisualPivot/WingTipLeft
@onready var wing_tip_right: MeshInstance3D = $VisualPivot/WingTipRight
@onready var cockpit_mesh: MeshInstance3D = $VisualPivot/CockpitMesh
@onready var cannon_left: MeshInstance3D = $VisualPivot/CannonLeft
@onready var cannon_right: MeshInstance3D = $VisualPivot/CannonRight
@onready var muzzle_left: MeshInstance3D = $VisualPivot/CannonLeft/MuzzleGlow
@onready var muzzle_right: MeshInstance3D = $VisualPivot/CannonRight/MuzzleGlow
@onready var thrust_light: OmniLight3D = $VisualPivot/ThrustLight
@onready var plume_left: MeshInstance3D = $VisualPivot/EngineLeft/PlumeLeft
@onready var plume_right: MeshInstance3D = $VisualPivot/EngineRight/PlumeRight
@onready var target_reticle: MeshInstance3D = $VisualPivot/TargetReticle
@onready var shield_bubble: MeshInstance3D = $VisualPivot/ShieldBubble
@onready var engine_particles: GPUParticles3D = $VisualPivot/EngineParticles
# Estos tres existian en la escena pero no tenian material asignado:
# se renderizaban con el material por defecto (blanco plano).
@onready var vertical_fin: MeshInstance3D = $VisualPivot/VerticalFin
@onready var engine_left: MeshInstance3D = $VisualPivot/EngineLeft
@onready var engine_right: MeshInstance3D = $VisualPivot/EngineRight
var generated_hull: MeshInstance3D = null
# Item "piloto a pie visible": la nave se queda posada donde esta -su
# transform propia no cambia- y esto es un nodo APARTE, con top_level
# para no heredar la rotacion/posicion de la nave, que se coloca segun
# footX/Y/Z del servidor mientras isOnFoot sea verdad. Antes esto no
# existia: caminar fuera de la nave era invisible para todo el mundo.
var avatar_a_pie: Node3D = null
# AvatarPersonaje.gd (sin tipo: se le llama viste() y mueve_estimado()).
var _malla_avatar = null
var is_on_foot: bool = false

# Misma cola de instantaneas que la nave (ver comentario junto a
# SNAPSHOT_COLA_MAX): la pose a pie tambien llega a 10 Hz por red, y
# perseguirla con un lerp directo daba el mismo diente de sierra que ya
# se habia resuelto para la nave.
const PIE_TELEPORT := 30.0
var _pie_prev_xf := Transform3D.IDENTITY
var _pie_next_xf := Transform3D.IDENTITY
var _pie_cola: Array[Transform3D] = []
var _pie_iniciado: bool = false
var _pie_u: float = 0.0
var _pie_span: float = 0.1
var _pie_t_ultimo: float = 0.0
# Velocidad del avatar, deducida de sus posiciones interpoladas: la red
# no la manda, y sin ella no se sabe si esta quieto, andando o corriendo.
var _pie_pos_ant := Vector3.ZERO
var _pie_pos_ok: bool = false
var _pie_vel := Vector3.ZERO
# Nadando (1) o buceando (2) segun el servidor (footNado), y su cabeceo.
var _pie_nado: int = 0
var _pie_cab: float = 0.0
# El arma que lleva en la mano (footArma: "Pistola", "Rifle" o "").
var _pie_arma: String = ""
# Su linterna encendida (footLuz) y el haz que se le pinta: LinternaPiloto.
var _pie_luz: bool = false
var _foco_pie: SpotLight3D = null
var _pie_buceo: float = 0.0
# = PilotFPSController.ALTURA_FLOTE: los pies del que nada, bajo la lamina.
const PIE_ALTURA_FLOTE := 1.5

# A PIE DENTRO DE UNA NAVE (la propia, o la de otro de visita): la pose llega
# en el marco del INTERIOR de esa nave (NaveInterior: el umbral de la rampa en
# el origen, +x al morro), no en el mundo. El avatar se cuelga entonces de un
# nodo que sigue ese marco, y se mueve con la nave aunque ella vuele:
#   quien lo mira esta dentro de esa nave -> la copia visible de su interior
#                                            (HangarInterior.vista_de)
#   quien lo mira esta fuera              -> MarcoInterior, colgado del casco
#                                            (solo naves con el interior en su
#                                            propio modelo: la Freelancer)
# Sin marco posible (interior aparte, mirado desde fuera) no se pinta: el
# casco lo taparia igual. `_pie_marco` null es el mundo de siempre.
var _pie_marco: Node3D = null
var _pie_en_interior := false
# La nave por cuyo interior camina (un pasajero no es la nave, ver
# update_server_state); null en el mundo.
var _pie_anfitriona: Node3D = null
# El ultimo gesto visto ([id, contador] del servidor, c_gesto): -1 = ninguno aun.
var _gesto_visto := -1
# El nodo que sigue al interior de ESTA nave, para los que la miran desde fuera.
var _marco_interior: Node3D = null
const GESTO_ANIMACION := {"interactuar": "Interactuar", "saludar": "Saludar"}
var planet_surface: Node3D = null
# Los hitos de entre punto y punto (HitosPlaneta.gd).
var planet_hitos: Node3D = null
# Los caminos y las caravanas (CaminosPlaneta.gd, CaravanasPlaneta.gd).
var planet_caminos: Node3D = null
var planet_caravanas: Node3D = null
var planet_manadas: Node3D = null      # ManadasPlaneta.gd
var planet_cavadores: Node3D = null    # CavadoresPlaneta.gd
var planet_fauna: Node3D = null
var planet_housing: Node3D = null
var planet_puestos: Node3D = null
var planet_bases: Node3D = null   # BaseDesierto.gd: las bases enemigas de un planeta arido
var planet_maravillas: Node3D = null  # MaravillasPlaneta.gd: arcos, geodas... (server/maravillas.js)
var planet_cuevas: Node3D = null      # CuevasPlaneta.gd: bocas, interiores, el tolmo (server/cuevas.js)
var planet_circuitos: Node3D = null   # CircuitoCarreras.gd: los circuitos de carreras de speeders


# Una casa nueva se reclamo en el sistema mientras se jugaba. Solo le
# interesa a la instancia de ShipController que es ESTE planeta -el
# broadcast del servidor llega a todo el sistema, pero cada planeta
# tiene su propio nodo de viviendas.
# Una base del desierto de este planeta nacio o se mudo (s_bases).
func _on_bases_cambiadas(pid: String) -> void:
	if pid != player_id or visual_pivot == null:
		return
	var contenedor := visual_pivot.get_node_or_null("PlanetMesh") as Node3D
	if contenedor == null:
		return
	var net := get_node_or_null("/root/NetworkManager")
	if net == null:
		return
	var lista: Array = net.get_bases_for_planet(pid)
	if planet_bases == null or not is_instance_valid(planet_bases):
		if lista.is_empty():
			return
		planet_bases = load("res://scripts/BaseDesierto.gd").new()
		planet_bases.name = "BasesDesierto"
		contenedor.add_child(planet_bases)
		planet_bases.planet_id = player_id
		planet_bases.setup(planet_radius, lista, terrain_seed, sea_level)
	else:
		planet_bases.actualiza(lista)
	if planet_surface and planet_surface.has_method("set_puestos"):
		planet_surface.set_puestos(net.get_puestos_for_planet(pid) + lista)


func _on_housing_added(planet_id: String, casa: Dictionary) -> void:
	if planet_id != player_id:
		return
	if planet_housing and is_instance_valid(planet_housing):
		planet_housing.agrega_casa(casa)
# Muelles de atraque de una estacion, en su espacio local.
var station_docks: Array = []
var terrain_seed: float = 0.0
var planet_type: String = "terrestrial"
var sea_level: float = 0.30
# Comarcas de sabana, pantano, pradera, setas y aurora (BiomasExtra.gd).
# Lo manda el servidor en el estado del planeta (`biomasExtra`).
var biomas_extra: bool = false
# Perfil visual de un planeta GENERADO (server/receta_planeta.js): paleta,
# cielo y nubes. Llega en el paquete fijo de ciudades, no en el tick. Vacio
# en los planetas hechos a mano, que siguen con las tablas de su tipo. Todo
# lo que pinte el planeta lo lee por paleta()/cielo()/nubes()/linea_nieve(),
# nunca por planet_type directamente: asi un planeta generado y uno a mano
# se tratan igual.
var perfil: Dictionary = {}
# 0..1: cuanta nube hay donde esta la camara (CruceNubes.gd).
var en_nube: float = 0.0
# Material de la concha de atmosfera, para teñir el cielo con el bioma.
var _atmo_mat: ShaderMaterial = null
var _atmo_color_base: Color = Color(0.22, 0.55, 1.0)
var planet_radius: float = 7000.0
var ground_elevation: int = 0
var is_landed: bool = false
# Aparcada en pleno vuelo (piloto caminando dentro sin haber aterrizado en
# nada). Ver el campo homonimo en server.js: no depende del contacto con el
# terreno como `is_landed`, solo de c_disembark/c_board.
var is_parked: bool = false
var taking_off: bool = false
var can_land: bool = false
var manual_flight: bool = false
# En formacion (server/formacion.js) el servidor copia la actitud de la guia,
# alabeo incluido: se dibuja con su vector arriba, como en vuelo manual.
var en_formacion: bool = false
# El seguro de las armas (c_armamento): en seguro no dispara nada.
var armado: bool = false
# Estado del IFCS tal cual lo manda el servidor (modo, acoplado, limitador,
# fuerza G, reserva de postcombustion...): lo que enseñan el HUD y la
# avionica de la cabina. Vacio si la nave no lo lleva (NPC).
var ifcs_estado: Dictionary = {}
# El deposito (server/combustible.js): lo que queda, el maximo, si reposta
# ahora ('mar', 'rasante' o '') y si el boost esta sin combustible.
var combustible: float = -1.0
var combustible_max: float = 100.0
var repostando: String = ""
var sin_boost: bool = false
# Posada en el agua (server: bucle.js). Flota y se mece con las olas (_flota).
var amarizada: bool = false
# La red de pesca (server/juego/bucle.js, bloque 1c): si la lleva, y lo que
# dice el sonar ('pescando', 'pairo', 'alto', 'lento', 'rapido', 'fuera',
# 'posada', 'llena' o '' lejos del mar). Lo pintan RedPesca.gd y el SONAR.
var red_pesca: bool = false
var pesca: String = ""
# Dentro de las nubes de un gaseoso (server/gas.js, bucle.js bloque 4d):
# metros bajo la capa, lo que dice el sifon ('recogiendo', 'rapido',
# 'somero', 'llena', 'sin_sifon' o '' fuera), la profundidad que aguanta el
# casco y si lleva sifon. Lo pinta la pagina GAS del MFD (MFDLienzo).
var gas_prof: float = 0.0
var gas_estado: String = ""
var prof_segura: float = 450.0
var sifon: bool = false
# Prediccion del vuelo de la nave PROPIA (ver PrediccionVuelo.gd).
var prediccion = preload("res://scripts/PrediccionVuelo.gd").new()
var _perfil_ifcs_de: String = ""
var target_rot_z: float = 0.0
# Lo de las torretas de la IA que solo llega al piloto (server/torretas.js
# paraCliente): modo, estado de cada una, modo combate y el consejo.
var torretas_estado: Dictionary = {}
var landing_mode: bool = false

# Rayos Láser Estilo EVE Online
var beam_left_root: Node3D
var beam_left_core: MeshInstance3D
var beam_left_glow: MeshInstance3D
var muzzle_light_left: OmniLight3D

var beam_right_root: Node3D
var beam_right_core: MeshInstance3D
var beam_right_glow: MeshInstance3D
var muzzle_light_right: OmniLight3D

# Haz de Láser Minero (Mining Extraction Beam)
var mining_beam_root: Node3D
var mining_beam_core: MeshInstance3D
var mining_beam_glow: MeshInstance3D
var mining_beam_timer: float = 0.0

var impact_light: OmniLight3D
var laser_active_timer: float = 0.0

var reentry_particles: GPUParticles3D

# --- Reentrada ---
# Las chispas son el roce de ENTRAR en la atmosfera, no una propiedad de
# estar dentro de ella: solo bajando, deprisa y en la capa alta del aire.
# Antes se disparaban con isInAtmosphere (600 m), que esta POR DEBAJO del
# techo de nubes: el fuego salia ya dentro de ellas. Ahora se mide en el
# cliente contra las capas del planeta (_actualiza_calor):
#   - empieza en el BORDE, REENTRY_BORDE veces la altura del techo de nubes
#   - es plena a medio camino entre el borde y las nubes
#   - se apaga cruzando las nubes (la nave ya ha frenado contra el aire)
# El casco se calienta con el roce y se enfria despacio despues
# (calor_casco): la cabina sigue caliente un rato tras el plasma.
const REENTRY_SECONDS := 2.6      # lo que tarda el casco en coger el calor del roce
const REENTRY_ENFRIA := 7.0       # y en soltarlo
const REENTRY_BORDE := 2.6
# Por debajo de esta velocidad no hay roce que valga: bajar despacio y
# con cuidado no debe encender nada. A REENTRY_VEL_PLENA, roce entero.
const REENTRY_MIN_SPEED := 30.0
const REENTRY_VEL_PLENA := 200.0
# Bajando a esto (m/s de velocidad vertical) o mas, roce entero.
const REENTRY_BAJADA := 25.0
## El roce de este instante (0..1): chispas, vetas del cristal, temblor.
var plasma_reentrada: float = 0.0
## Lo caliente que va el casco (0..1): la cabina, la luz, el aviso.
var calor_casco: float = 0.0
## >= 0 fija el roce (bancos de fotos).
var calor_banco: float = -1.0
var _r_centro_ant: float = -1.0
var _vel_radial: float = 0.0
var _calor_cabina: Node = null

var is_in_atmosphere: bool = false
var current_biome: String = ""
var altitude: int = 0

# --- Lluvia ---
# Llueve SOBRE LAS CIUDADES, no en todo el planeta: es lo que las hace
# sitios y no manchas de luz, y ademas es lo que da sentido a la niebla
# que ya tienen encima.
const MODELOS := preload("res://scripts/ModelosNave.gd")
const LLUVIA := preload("res://scripts/LluviaCiudad.gd")
const CUEVAS_LUZ := preload("res://scripts/CuevasPlaneta.gd")    # bajo_techo: dentro de una cueva
# Por encima de esta altura no llueve: se vuela sobre el frente.
const LLUVIA_TECHO := 900.0
# Y por debajo de esta, llueve a todo lo que da.
const LLUVIA_SUELO := 380.0
var lluvia: Node3D = null
# Ciudad sobre cuyo casco urbano esta la nave, tal cual la nombra el
# servidor. Es la respuesta autoritativa a "sobre que ciudad estoy".
var town_city_id: String = ""
# Ciudad en cuya PISTA esta posada la nave. Distinta de town_city_id: se
# puede estar sobre el casco urbano sin estar posado en la plataforma.
# Es la que decide si el ascensor del hangar tiene que bajar.
var landed_city_id: String = ""
# Puesto de carga en cuya cubierta esta posada la nave, o "".
var landed_puesto_id: String = ""
# El hangar: fase de la plataforma para esta nave y cuando empezo (ms del servidor); y si esta GUARDADA en el
# almacen, que es cuando no se dibuja.
var hangar_fase: String = ""
var hangar_t0: float = 0.0
var guardada: bool = false
var _oculta_por_hangar := false
# Bajo la cubierta, en el hangar, pero no es la nave cuya plataforma ve este jugador (PlanetCity.nave_visible_en_hangar).
var _oculta_por_bahia := false
var _ciudades_nodo: Node = null

# --- Ambiente por bioma ---
# Niebla y particulas del sitio: blanco frio en la nieve, naranja de
# arena en el desierto. El bioma se DERIVA aqui de la funcion de terreno
# que el cliente ya replica; no hace falta ningun mensaje nuevo.
const AMBIENTE := preload("res://scripts/AmbientePlaneta.gd")
const SONIDO_AMBIENTE := preload("res://scripts/SonidoAmbiente.gd")
const BIOMAS_EXTRA := preload("res://scripts/BiomasExtra.gd")
const REACCIONES_SUELO := preload("res://scripts/ReaccionesSuelo.gd")
const ESTELA_AGUA := preload("res://scripts/EstelaAgua.gd")
const ROMPIENTE_COSTA := preload("res://scripts/RompienteCosta.gd")
const AVISOS_VUELO := preload("res://scripts/AvisosVuelo.gd")
const VORTICES_ALA := preload("res://scripts/VorticesAla.gd")
const CRUCE_NUBES := preload("res://scripts/CruceNubes.gd")
const SOMBRA_NAVE := preload("res://scripts/SombraNave.gd")
const BANDADAS_AVES := preload("res://scripts/BandadasAves.gd")
const ESTELEROS := preload("res://scripts/EsteleroBandada.gd")
const RAYOS_SOL := preload("res://scripts/RayosSol.gd")
const SALPICADURA := preload("res://scripts/SalpicaduraAgua.gd")
const CALOR_CABINA := preload("res://scripts/CalorCabina.gd")
# Cada cuanto se vuelve a clasificar el bioma. El bioma cambia en
# kilometros: reevaluarlo por fotograma es evaluar el terreno cinco
# veces para obtener el mismo numero.
const AMBIENTE_PERIODO := 0.35
# Rasante sobre el agua: techo de salpicadura y velocidad minima. Pasar
# despacio sobre el mar no levanta nada.
const SALPICA_TECHO := 32.0
# Hasta que altura sobre el agua se oye el mar (ShipAudio: ambiente y
# propulsores de oceano). Mucho mas alto que la salpicadura: el rumor del
# oleaje y el eco del empuje sobre el agua llegan de lejos.
const OCEANO_TECHO := 400.0
# Cuanto mar hay bajo la nave, de 0 a 1, ya descontada la altura: 1 es
# rozando el agua. Lo lee MainManager para el sonido.
var agua_bajo_nave: float = 0.0
const SALPICA_VELOCIDAD := 25.0
# Color de calima del shader de biomas sin teñir. Es el valor por
# defecto del uniforme: el tinte del bioma sale de mezclar sobre el.
const CALIMA_BASE := Color(0.30, 0.52, 0.82)
var ambiente: Node3D = null
var salpicadura: Node3D = null
var _t_ambiente: float = 0.0

func _ready() -> void:
	# Las naves se colocan ANTES que la camara, que las sigue.
	process_priority = -100
	target_position = global_position
	target_rot_y = rotation_degrees.y
	setup_eve_laser_system()
	setup_mining_beam_system()
	setup_reentry_system()
	# La red de pesca colgando del cable (solo se ve con la red echada).
	var red_visual: Node3D = load("res://scripts/RedPesca.gd").new()
	red_visual.nave = self
	add_child(red_visual)

# Cuanto llueve aqui y ahora.
#
# Sale de datos que el cliente YA tiene -el estado de la nave y la lista
# de ciudades- asi que no hace falta ningun mensaje nuevo, y como todos
# los clientes parten de los mismos numeros, todos ven la misma lluvia.
func actualiza_lluvia() -> void:
	var fuerza := 0.0
	if is_in_atmosphere:
		# Se entra en la lluvia bajando, no cruzando una linea: entre el
		# techo y el suelo del frente la intensidad sube poco a poco.
		var por_altura := clampf(
			(Ajustes.f("nave_lluvia_techo", LLUVIA_TECHO) - float(altitude)) / maxf(Ajustes.f("nave_lluvia_techo", LLUVIA_TECHO) - Ajustes.f("nave_lluvia_suelo", LLUVIA_SUELO), 1.0),
			0.0, 1.0)
		fuerza = por_altura * _sobre_ciudad_lluviosa()
		# Llovizna de la comarca de pantano (AmbientePlaneta, clima).
		if ambiente and ambiente.has_method("llovizna"):
			fuerza = maxf(fuerza, por_altura * ambiente.llovizna() * 0.5)

	# Y bajo techo no llueve: ni en la cubierta de la ciudad ni dentro de una cueva.
	fuerza *= 1.0 - maxf(_a_cubierto(), CUEVAS_LUZ.bajo_techo)

	lluvia.set_lluvia(fuerza, arriba_servidor)


# Cuanto se esta A CUBIERTO: 0 a cielo abierto, 1 bajo la cubierta de una
# ciudad.
#
# El hangar esta enterrado 34 unidades bajo la pista, asi que dentro -la
# nave bajada por el ascensor, o el piloto a pie- se queda por debajo de
# la cubierta. La lluvia y el ambiente van colgados de la CAMARA y no
# saben nada de tejados, asi que sin esto llueve dentro del hangar, y
# nieva, y entra arena.
#
# Se mide con la CAMARA y no con la nave a proposito: es donde esta el
# jugador. Mirando desde fuera el pozo mientras la nave baja se sigue
# estando a la intemperie, y ahi tiene que llover.
func _a_cubierto() -> float:
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return 0.0
	var id := landed_city_id if landed_city_id != "" else town_city_id
	if id == "":
		return 0.0
	var red := get_node_or_null("/root/NetworkManager")
	if red == null:
		return 0.0
	var c: Dictionary = red.find_city(id)
	if c.is_empty():
		return 0.0
	var cubierta := float(c.get("deckRadius", 0.0))
	if cubierta <= 0.0:
		return 0.0
	var planeta := _busca_planeta()
	if planeta == null:
		return 0.0
	var r := (cam.global_position - planeta.global_position).length()
	# Fundido de seis unidades por debajo del brocal: cruzarlo no tiene
	# que cortar la lluvia de golpe, que se lee como un fallo.
	return clampf((cubierta - r) / 6.0, 0.0, 1.0)


# Cuanto de dentro de una ciudad lluviosa se esta: 1 en el nucleo, 0
# fuera.
#
# La ciudad la dice el SERVIDOR, en `townCityId`, que ya venia en el
# estado. La primera version preguntaba a NetworkManager por las
# ciudades pasandole el id del JUGADOR, y esa funcion espera el id de un
# PLANETA: devolvia siempre una lista vacia y por tanto no llovia nunca,
# en ninguna ciudad. El banco no lo cazo porque solo probaba el caso
# negativo -sin ciudades, no llueve-, que pasaba por el motivo
# equivocado.
func _sobre_ciudad_lluviosa() -> float:
	if town_city_id == "":
		return 0.0
	var red := get_node_or_null("/root/NetworkManager")
	if red == null:
		return 0.0
	var c: Dictionary = red.find_city(town_city_id)
	if c.is_empty() or not _ciudad_lluviosa(c):
		return 0.0

	var dv := Vector3(float(c.get("nx", 0.0)), float(c.get("ny", 0.0)),
		float(c.get("nz", 0.0)))
	if dv.length_squared() < 0.5:
		return 1.0
	# Radio angular de la ciudad vista desde el centro del planeta. Sale
	# de sus propios numeros: no hace falta saber el radio del planeta
	# por otro lado.
	var ang_ciudad: float = float(c.get("cityRadius", 900.0)) 		/ maxf(float(c.get("deckRadius", 7000.0)), 1.0)
	var ang := acos(clampf(arriba_servidor.normalized().dot(dv.normalized()), -1.0, 1.0))
	# A tope en la mitad interior y deshilachandose hacia el borde, para
	# que salir de la ciudad no apague la lluvia de golpe.
	return clampf((1.0 - ang / maxf(ang_ciudad, 0.0001)) * 2.0, 0.0, 1.0)


# Que una ciudad sea lluviosa se DERIVA de su semilla, no se transmite.
# Asi dos jugadores en la misma ciudad ven el mismo tiempo sin que el
# servidor mande nada, y cada ciudad tiene su caracter fijo.
func _ciudad_lluviosa(c: Dictionary) -> bool:
	var s := float(c.get("seed", 0.0))
	return fmod(absf(sin(s * 12.9898) * 43758.5453), 1.0) < 0.6


# Al apagar el ambiente la bruma del bioma no puede quedarse puesta: la calima
# corta del terreno se veria desde orbita y la niebla seguiria en la ciudad.
func _suelta_bruma(planeta: Node) -> void:
	var luz_sitio := get_node_or_null("/root/Main/LuzSitio")
	if luz_sitio:
		luz_sitio.set("espesor", 0.0)
	if planeta and planeta.has_method("tinta_bruma"):
		planeta.tinta_bruma(AMBIENTE.BRUMA_BASE, 180.0)


# Que bioma hay debajo, y con el: color y densidad del aire, ventisca o
# calima de arena, y si el mar salpica la cabina.
#
# Los datos del planeta se leen del NODO del planeta, no del estado de la
# nave: el servidor manda `terrainSeed` y `seaLevel` dentro del estado de
# cada nave, pero para una nave de jugador esos campos no se rellenan
# nunca y llegan a cero. Con semilla cero el terreno que se clasifica no
# es el que se dibuja, y el aire saldria del color de otro planeta.
# El hielo del casco (0..1, ifcs.js HIELO_*): el de la prediccion si vuela, si
# no el ultimo que dijo el servidor.
func hielo_casco() -> float:
	if prediccion != null and prediccion.activa and not prediccion.e.is_empty():
		return float(prediccion.e.get("hielo", 0.0))
	return float(ifcs_estado.get("hielo", 0.0))


func actualiza_ambiente(delta: float) -> void:
	_t_ambiente -= delta
	if _t_ambiente > 0.0:
		return
	_t_ambiente = AMBIENTE_PERIODO

	var planeta := _busca_planeta()
	# Bajo la cubierta de una ciudad tampoco hay ventisca ni calima: es un
	# sitio cerrado. Mismo motivo que la lluvia.
	var fuera := planeta == null or not is_in_atmosphere
	if fuera or arriba_servidor.length_squared() < 0.5 or _a_cubierto() > 0.5:
		ambiente.apaga()
		_suelta_bruma(planeta)
		agua_bajo_nave = 0.0
		if salpicadura:
			salpicadura.set_salpicadura(0.0, arriba_servidor, _en_cabina)
			# Fuera del aire el cristal solo lleva el hielo del casco (en el
			# vacio no se funde: se va con la reentrada).
			if salpicadura.has_method("set_cristal") and (planeta == null or not is_in_atmosphere):
				salpicadura.set_cristal(hielo_casco(), 0.0, 0.0)
		return

	# La vertical DEL SITIO: de la camara (o la nave) al centro del planeta.
	# arriba_servidor es el "arriba" de la ACTITUD de la nave: con la nave
	# inclinada, o el piloto a pie, el bioma se clasificaba en otro punto
	# del planeta (un desierto salia "agua" al 83 %: medido 10/10/2026).
	var cam_amb := get_viewport().get_camera_3d()
	var desde: Vector3 = cam_amb.global_position if cam_amb else global_position
	var n := (desde - planeta.global_position).normalized()
	if n.length_squared() < 0.5:
		n = arriba_servidor.normalized()
	# Con get() y no por propiedad: un nodo de planeta que no las traiga
	# -los bancos usan planetas de mentira- lanzaba un error de script por
	# fotograma que enterraba cualquier otro mensaje de la consola.
	var semilla: float = float(planeta.get("terrain_seed") if planeta.get("terrain_seed") != null else 0.0)
	var mar: float = float(planeta.get("sea_level") if planeta.get("sea_level") != null else 0.0)
	var radio: float = float(planeta.get("planet_radius") if planeta.get("planet_radius") != null else 7000.0)
	# Sobre un gaseoso no hay suelo ni biomas: nada de niebla de bioma.
	if planeta.has_method("es_gaseoso") and planeta.es_gaseoso():
		ambiente.apaga()
		_suelta_bruma(planeta)
		return
	var volcanico: bool = str(planeta.get("planet_type")) == "volcanic"
	# La MISMA linea de nieve que apply_planet_profile pone en el shader.
	# Si aqui se pusiera otra, el aire se volveria blanco por encima de
	# una ladera que todavia se ve marron.
	var linea: float = planeta.linea_nieve() if planeta.has_method("linea_nieve") 		else (0.80 if volcanico else 0.70)
	# Y el color del aire, del de su suelo si el planeta es generado.
	ambiente.set_paleta_planeta(planeta.paleta_ambiente() if planeta.has_method("paleta_ambiente") else {})

	var extra: bool = bool(planeta.get("biomas_extra")) if planeta.get("biomas_extra") != null else false
	var comarca := AMBIENTE.clasifica_comarca(n, semilla, mar, radio, linea, extra)
	ambiente.set_ambiente(comarca, float(altitude), n, volcanico)
	if planeta.has_method("tinta_calima"):
		planeta.tinta_calima(ambiente.calima(), ambiente.fuerza())
	if planeta.has_method("tinta_cielo"):
		planeta.tinta_cielo(ambiente.cielo(), ambiente.fuerza())
	if planeta.has_method("tinta_aurora"):
		planeta.tinta_aurora(ambiente.aurora())
	if planeta.has_method("tinta_bruma"):
		planeta.tinta_bruma(ambiente.bruma_distancia(), ambiente.bruma_altura())
	# La misma bruma del bioma para la niebla de lo que no es terreno.
	var luz_sitio := get_node_or_null("/root/Main/LuzSitio")
	if luz_sitio and ambiente.has_method("espesor"):
		luz_sitio.set("espesor", ambiente.espesor())
		luz_sitio.set("color_denso", ambiente.color_denso())
	# Lo que el bioma deja en el cristal de la cabina, cerca del suelo.
	if salpicadura and salpicadura.has_method("set_cristal"):
		var pc: Dictionary = BIOMAS_EXTRA.pliega(ambiente.pesos())
		var f_c: float = ambiente.fuerza()
		var bajo_c := clampf((300.0 - float(altitude)) / 250.0, 0.0, 1.0)
		# La escarcha: la del bioma o el hielo del casco (ifcs.js), lo que mas.
		salpicadura.set_cristal(
			maxf((float(pc.get("nieve", 0.0)) + float(pc.get("aurora", 0.0))) * f_c, hielo_casco()),
			(float(pc.get("sabana", 0.0)) + float(pc.get("desierto", 0.0))) * f_c * bajo_c,
			float(pc.get("setas", 0.0)) * f_c * bajo_c)

	# La salpicadura mira el punto EXACTO bajo la nave, no la comarca:
	# se moja quien pasa sobre el agua, no quien pasa cerca de ella. El
	# sonido del mar, lo mismo.
	var aqui := AMBIENTE.clasifica(n, semilla, mar, radio, linea, extra)
	var sobre_agua := clampf((float(aqui["agua"]) - 0.5) / 0.4, 0.0, 1.0)
	agua_bajo_nave = sobre_agua * clampf(
		(OCEANO_TECHO - float(altitude)) / OCEANO_TECHO, 0.0, 1.0)
	if salpicadura == null:
		return
	var por_altura := clampf((Ajustes.f("nave_salpica_techo", SALPICA_TECHO) - float(altitude)) / Ajustes.f("nave_salpica_techo", SALPICA_TECHO), 0.0, 1.0)
	var por_velocidad := clampf(
		(current_speed - Ajustes.f("nave_salpica_vel", SALPICA_VELOCIDAD)) / 60.0, 0.0, 1.0)
	salpicadura.set_salpicadura(sobre_agua * por_altura * por_velocidad, n, _en_cabina)


# Tiñe la calima del planeta con el color del bioma. Es lo que hace que
# un desierto se lea como caluroso ya desde la aproximacion: el
# FogVolume del ambiente solo alcanza los 260 u de la niebla volumetrica
# del entorno, y a esa distancia la calima es todo lo que hay.
# El cielo de la comarca (el verde de la aurora). Color con alfa = cuanto
# pesa; sin comarca que lo pida, el del planeta.
func tinta_cielo(c: Color, fuerza: float) -> void:
	if _atmo_mat == null:
		return
	var k := clampf(c.a * fuerza, 0.0, 1.0)
	_atmo_mat.set_shader_parameter("atmo_color", _atmo_color_base.lerp(Color(c.r, c.g, c.b), k))


# Las cortinas de aurora del cielo, con el peso de esa comarca bajo la
# nave. De dia no se ven: lo decide el shader con el sol del sitio.
func tinta_aurora(peso: float) -> void:
	if _atmo_mat == null:
		return
	_atmo_mat.set_shader_parameter("aurora_fuerza", clampf(peso, 0.0, 1.0))


# La calima del terreno se acorta con los episodios de clima.
func tinta_bruma(distancia: float, altura_capa: float = 180.0) -> void:
	if planet_surface and planet_surface.has_method("set_bruma"):
		planet_surface.set_bruma(distancia, altura_capa)


func tinta_calima(c: Color, fuerza: float) -> void:
	if planet_surface == null or not planet_surface.has_method("set_calima"):
		return
	planet_surface.set_calima(CALIMA_BASE.lerp(c, clampf(fuerza, 0.0, 1.0) * 0.8))


# El roce y el calor del casco (ver "Reentrada" arriba). Se mide con la
# posicion que se ve, contra las capas del planeta mas cercano: vale igual
# para la nave propia que para las ajenas, sin pedirle nada al servidor.
func _actualiza_calor(delta: float) -> void:
	var roce := 0.0
	var planeta := _busca_planeta() if entity_type == "ship" else null
	if planeta != null and planeta.has_method("nubes_techo") and delta > 0.0:
		var radio := float(planeta.get("planet_radius"))
		var r := global_position.distance_to(planeta.global_position)
		if _r_centro_ant > 0.0 and absf(r - _r_centro_ant) < 2000.0:
			_vel_radial = lerpf(_vel_radial, (r - _r_centro_ant) / delta, 1.0 - exp(-4.0 * delta))
		_r_centro_ant = r
		# Las nubes de un gaseoso son su suelo: el aire empieza por encima.
		var suelo := radio_gas(radio) if planeta.es_gaseoso() else radio
		var techo: float = planeta.nubes_techo() - suelo
		var base: float = planeta.nubes_base() - suelo
		if planeta.es_gaseoso():
			techo = maxf(techo, 600.0)
			base = techo * 0.4
		var alt := r - suelo
		var borde := techo * Ajustes.f("nave_reentrada_borde", REENTRY_BORDE)
		var pleno := (borde + techo) * 0.5
		var sube := smoothstep(0.0, 1.0, clampf(inverse_lerp(borde, pleno, alt), 0.0, 1.0))
		var baja := smoothstep(0.0, 1.0, clampf(inverse_lerp(base, techo, alt), 0.0, 1.0))
		var v_min := Ajustes.f("nave_reentrada_vel", REENTRY_MIN_SPEED)
		var vel := clampf((absf(current_speed) - v_min) / maxf(REENTRY_VEL_PLENA - v_min, 1.0), 0.0, 1.0)
		var bajando := clampf(-_vel_radial / REENTRY_BAJADA, 0.0, 1.0)
		if not is_landed:
			roce = sube * baja * sqrt(vel) * bajando
	if calor_banco >= 0.0:
		roce = calor_banco
	# El fuego entra deprisa y se va algo mas despacio; el casco, despacio.
	var k_pl := 1.0 - exp(-delta * (5.0 if roce > plasma_reentrada else 1.6))
	plasma_reentrada = lerpf(plasma_reentrada, roce, k_pl)
	var tau := Ajustes.f("nave_reentrada_s", REENTRY_SECONDS) if roce > calor_casco else REENTRY_ENFRIA
	calor_casco = lerpf(calor_casco, roce, 1.0 - exp(-delta / maxf(tau, 0.05)))

	if reentry_particles:
		reentry_particles.emitting = plasma_reentrada > 0.04
		reentry_particles.amount_ratio = clampf(plasma_reentrada * 1.3, 0.05, 1.0)
	# El plasma tambien corre por la cupula (SalpicaduraAgua -> cristal).
	if salpicadura and salpicadura.has_method("set_plasma"):
		salpicadura.set_plasma(clampf(plasma_reentrada * 1.1, 0.0, 1.0))
		salpicadura.set_calor(calor_casco)
	if not is_local_player:
		return
	if _calor_cabina == null and (calor_casco > 0.01 or plasma_reentrada > 0.01):
		_calor_cabina = CALOR_CABINA.new()
		add_child(_calor_cabina)
	if _calor_cabina != null:
		_calor_cabina.pon(calor_casco, plasma_reentrada, _en_cabina and not is_on_foot)


func setup_reentry_system() -> void:
	reentry_particles = GPUParticles3D.new()
	reentry_particles.amount = 120
	reentry_particles.lifetime = 0.6
	reentry_particles.emitting = false
	
	var mat = ParticleProcessMaterial.new()
	mat.direction = Vector3(0, 0, 1)
	mat.spread = 45.0
	mat.initial_velocity_min = 8.0
	mat.initial_velocity_max = 16.0
	mat.scale_min = 0.2
	mat.scale_max = 0.8
	mat.color = Color(1.0, 0.4, 0.05, 0.8)
	reentry_particles.process_material = mat
	
	var quad = QuadMesh.new()
	quad.size = Vector2(0.4, 0.4)
	var quad_mat = ShaderMaterial.new()
	quad_mat.shader = load("res://shaders/dust_mote.gdshader")
	quad_mat.set_shader_parameter("mote_color", Color(1.0, 0.35, 0.05, 0.7))
	quad_mat.set_shader_parameter("softness", 2.2)
	quad.material = quad_mat
	reentry_particles.draw_pass_1 = quad
	
	if visual_pivot:
		visual_pivot.add_child(reentry_particles)

func setup_eve_laser_system() -> void:
	var left_nodes = create_laser_beam_assembly(Color(1.0, 0.95, 0.8), Color(0.1, 0.7, 1.0) if is_local_player else Color(1.0, 0.2, 0.1))
	beam_left_root = left_nodes["root"]
	beam_left_core = left_nodes["core"]
	beam_left_glow = left_nodes["glow"]
	muzzle_light_left = left_nodes["light"]
	add_child(beam_left_root)

	var right_nodes = create_laser_beam_assembly(Color(1.0, 0.95, 0.8), Color(0.1, 0.7, 1.0) if is_local_player else Color(1.0, 0.2, 0.1))
	beam_right_root = right_nodes["root"]
	beam_right_core = right_nodes["core"]
	beam_right_glow = right_nodes["glow"]
	muzzle_light_right = right_nodes["light"]
	add_child(beam_right_root)

	impact_light = OmniLight3D.new()
	impact_light.top_level = true
	impact_light.light_energy = 0.0
	impact_light.omni_range = 10.0
	impact_light.visible = false
	add_child(impact_light)

func setup_mining_beam_system() -> void:
	var nodes = create_laser_beam_assembly(Color(0.8, 1.0, 0.6), Color(0.1, 0.9, 0.8))
	mining_beam_root = nodes["root"]
	mining_beam_core = nodes["core"]
	mining_beam_glow = nodes["glow"]
	add_child(mining_beam_root)

func create_laser_beam_assembly(core_col: Color, glow_col: Color) -> Dictionary:
	var root = Node3D.new()
	root.top_level = true
	root.visible = false

	var core_mi = MeshInstance3D.new()
	var core_cyl = CylinderMesh.new()
	core_cyl.top_radius = 0.05
	core_cyl.bottom_radius = 0.05
	core_cyl.height = 1.0
	
	var core_mat = StandardMaterial3D.new()
	core_mat.albedo_color = core_col
	core_mat.emission_enabled = true
	core_mat.emission = core_col
	core_mat.emission_energy_multiplier = 14.0
	core_mi.mesh = core_cyl
	core_mi.set_surface_override_material(0, core_mat)
	root.add_child(core_mi)

	var glow_mi = MeshInstance3D.new()
	var glow_cyl = CylinderMesh.new()
	glow_cyl.top_radius = 0.26
	glow_cyl.bottom_radius = 0.26
	glow_cyl.height = 1.0
	
	var glow_mat = StandardMaterial3D.new()
	glow_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glow_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	glow_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	glow_mat.albedo_color = glow_col
	glow_mat.emission_enabled = true
	glow_mat.emission = glow_col
	glow_mat.emission_energy_multiplier = 6.0
	glow_mi.mesh = glow_cyl
	glow_mi.set_surface_override_material(0, glow_mat)
	root.add_child(glow_mi)

	var m_light = OmniLight3D.new()
	m_light.top_level = true
	m_light.light_color = glow_col
	m_light.light_energy = 0.0
	m_light.omni_range = 7.0
	root.add_child(m_light)

	return {
		"root": root,
		"core": core_mi,
		"glow": glow_mi,
		"light": m_light
	}

func setup(p_id: String, p_name: String, is_local: bool, datos: Dictionary = {}) -> void:
	player_id = p_id
	ship_name = p_name
	is_local_player = is_local
	# Una sola lluvia, la del que mira. Es un efecto de camara: colgarle
	# una a cada nave de la partida seria multiplicar por nada.
	if is_local and lluvia == null:
		lluvia = LLUVIA.new()
		lluvia.name = "Lluvia"
		add_child(lluvia)
	# Lo mismo para el ambiente del bioma y la salpicadura: son efectos
	# de la camara del que juega, no propiedades de cada nave.
	if is_local and ambiente == null:
		ambiente = AMBIENTE.new()
		ambiente.name = "AmbientePlaneta"
		add_child(ambiente)
		salpicadura = SALPICADURA.new()
		salpicadura.name = "Salpicadura"
		add_child(salpicadura)
		# Lo que se oye en superficie y lo que el suelo hace al pisarlo o
		# al volar encima (polvo, hierba, huellas, ondas).
		var sonido := SONIDO_AMBIENTE.new()
		sonido.name = "SonidoAmbiente"
		add_child(sonido)
		sonido.configura(self)
		var reacciones := REACCIONES_SUELO.new()
		reacciones.name = "ReaccionesSuelo"
		add_child(reacciones)
		reacciones.configura(self, sonido)
		# Vuelo rasante sobre el agua: cola de rocio, rebufo y estela.
		var estela := ESTELA_AGUA.new()
		estela.name = "EstelaAgua"
		add_child(estela)
		estela.configura(self)
		# Rociones en la orilla cuando rompe la ola.
		var rompiente := ROMPIENTE_COSTA.new()
		rompiente.name = "RompienteCosta"
		add_child(rompiente)
		rompiente.configura(self)
		# La IA avisa de terreno, descenso, rasante y fuerzas G.
		var avisos := AVISOS_VUELO.new()
		avisos.name = "AvisosVuelo"
		add_child(avisos)
		avisos.configura(self)
		# Vortices de punta de ala, cruce de nubes, sombra de apoyo, bandadas
		# que se espantan, rayos de sol / destello en el cristal y esteleros
		# que se ponen a la par de la nave (EsteleroBandada.gd).
		for par in [[VORTICES_ALA, "VorticesAla"], [CRUCE_NUBES, "CruceNubes"],
				[SOMBRA_NAVE, "SombraNave"], [BANDADAS_AVES, "BandadasAves"], [RAYOS_SOL, "RayosSol"],
				[ESTELEROS, "Esteleros"]]:
			var nodo = par[0].new()
			nodo.name = par[1]
			add_child(nodo)
			nodo.configura(self)
	# Los NPC se quedan con el casco generado: si volasen todos un NOMAD,
	# no habria forma de distinguir a un pirata de un jugador de un vistazo.
	es_nave_pilotada = str(datos.get("entityType", "ship")) == "ship" \
		and not bool(datos.get("isNPC", false))

	# QUE ES ESTA NAVE. El servidor manda una cadena y ModelosNave.gd la
	# traduce a malla, tamaño y colores. Hoy ninguna fila tiene malla y
	# todas usan el casco generado con su color; el dia que haya .glb, esto
	# no cambia -cambia la tabla.
	modelo_nave = str(datos.get("modelo", ""))
	_modelo_propio = modelo_nave
	# La CLASE de nave (server/naves.js) es otra cosa: es la nave del
	# JUGADOR, no la cosmetica de un NPC. Solo la aplica una nave real
	# -no un asteroide, no un planeta- y solo cuando de verdad cambia de
	# la de fabrica ("scout"), para no pisar el "modelo" de un NPC.
	ship_model = str(datos.get("shipModel", "scout"))
	if es_nave_pilotada and ship_model != "" and ship_model != "scout":
		modelo_nave = ship_model
	oficio_nave = str(datos.get("oficio", ""))
	if modelo_nave != "":
		var ruta := MODELOS.malla_de(modelo_nave)
		if ruta != "":
			try_load_glb_mesh([ruta], 5.0 * MODELOS.escala_de(modelo_nave))
		elif visual_pivot:
			visual_pivot.scale = Vector3.ONE * MODELOS.escala_de(modelo_nave)

	if name_label:
		name_label.text = p_name + (" (TÚ)" if is_local else "")
		name_label.modulate = Color(0.2, 1.0, 0.4) if is_local else Color(0.3, 0.8, 1.0)
		
	apply_materials()

# Cambia el casco generado por una malla de archivo.
#
# Las rutas y la escala se pasan de fuera -las dice ModelosNave.gd- en vez
# de estar escritas aqui: era la lista del jugador a mano, y con eso no
# habia forma de darle otra malla a un minero sin tocar esta funcion.
func try_load_glb_mesh(rutas: Array = [], escala: float = 5.0) -> void:
	var candidatas: Array = rutas
	if candidatas.is_empty():
		candidatas = ["res://previews/base_basic_pbr.glb",
			"res://previews/base.glb", "res://assets/ship_player.glb"]
	var glb_path := ""
	for r in candidatas:
		if FileAccess.file_exists(str(r)):
			glb_path = str(r)
			break
	if glb_path == "":
		return

	if not visual_pivot:
		visual_pivot = get_node_or_null("VisualPivot")

	if not visual_pivot:
		return
	_guarda_defectos_casco()

	# Ocultar todas las primitivas y piezas del casco procedimental original
	for child in visual_pivot.get_children():
		if child is MeshInstance3D:
			if child.name not in ["ShieldBubble", "TargetReticle", "BlenderShipMesh"]:
				child.visible = false

	# Remover modelo previo si ya existía
	var existing = visual_pivot.get_node_or_null("BlenderShipMesh")
	if existing:
		existing.queue_free()

	var abs_path := ProjectSettings.globalize_path(glb_path)
	var doc := GLTFDocument.new()
	var state := GLTFState.new()
	var err := doc.append_from_file(abs_path, state)
	if err == OK:
		var inst := doc.generate_scene(state)
		inst.name = "BlenderShipMesh"
		# Escala de nave espacial MMO (aprox. 10m de longitud)
		inst.scale = Vector3.ONE * escala
		# Orientación alineada con el vector de movimiento (+Z proa)
		inst.rotation_degrees = Vector3(0, 0, 0)
		
		visual_pivot.add_child(inst)
		print("[ShipController] ¡Modelo 3D GLTF de Blender (", glb_path, ") cargado con materiales PBR originales para: ", ship_name)
	else:
		print("[ShipController] Error al cargar GLTFDocument: ", err)

func _apply_material_recursive(node: Node, mat: Material) -> void:
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		mi.material_override = mat
	for child in node.get_children():
		_apply_material_recursive(child, mat)

func apply_materials() -> void:
	# Paleta sobria: casco oscuro casi en silueta y acentos minimos. El detalle
	# de superficie lo genera ship_hull.gdshader, no el color base.
	var hull_shader = load("res://shaders/ship_hull.gdshader")

	var hull_tint := Color(0.155, 0.165, 0.185)
	var rim_tint := Color(0.30, 0.68, 1.0)
	var accent_tint := Color(0.15, 0.75, 1.0)

	if is_local_player:
		# El jugador se distingue por el color del contraluz, no por un casco chillon.
		hull_tint = Color(0.255, 0.260, 0.275)
		rim_tint = Color(0.28, 0.70, 1.0)
		accent_tint = Color(0.20, 0.80, 1.0)
	else:
		hull_tint = Color(0.280, 0.245, 0.230)
		rim_tint = Color(0.85, 0.40, 0.30)
		accent_tint = Color(0.95, 0.35, 0.20)

	# Y si es una nave con modelo -la flota civil de los eventos- manda su
	# fila de la tabla. Es lo que hace que un minero se lea como maquinaria
	# amarilla y no como un pirata mas: el rojo de arriba significa "esto te
	# puede disparar", y un minero no.
	var fila: Dictionary = MODELOS.de(modelo_nave)
	if not fila.is_empty():
		hull_tint = fila.get("casco", hull_tint)
		rim_tint = fila.get("contraluz", rim_tint)
		accent_tint = fila.get("acento", accent_tint)

	var hull_mat := ShaderMaterial.new()
	hull_mat.shader = hull_shader
	hull_mat.set_shader_parameter("hull_color", hull_tint)
	hull_mat.set_shader_parameter("joint_color", Color(0.025, 0.025, 0.032))
	hull_mat.set_shader_parameter("rim_color", rim_tint)
	hull_mat.set_shader_parameter("accent_color", accent_tint)
	hull_mat.set_shader_parameter("rim_power", 5.5)
	hull_mat.set_shader_parameter("rim_strength", 0.05)
	hull_mat.set_shader_parameter("panel_scale", 0.8)
	hull_mat.set_shader_parameter("joint_width", 0.018)
	hull_mat.set_shader_parameter("panel_variation", 0.12)
	hull_mat.set_shader_parameter("grime", 0.45)
	hull_mat.set_shader_parameter("hull_metallic", 0.05)
	hull_mat.set_shader_parameter("hull_specular", 0.16)
	hull_mat.set_shader_parameter("hull_roughness", 0.62)
	hull_mat.set_shader_parameter("accent_energy", 0.0)
	hull_mat.set_shader_parameter("accent_coverage", 0.09)

	# Los apendices usan paneles mas pequeños: refuerza la lectura de escala.
	var trim_mat := hull_mat.duplicate() as ShaderMaterial
	trim_mat.set_shader_parameter("panel_scale", 1.6)
	trim_mat.set_shader_parameter("hull_color", hull_tint.darkened(0.25))
	trim_mat.set_shader_parameter("accent_energy", 0.0)

	var cannon_mat := hull_mat.duplicate() as ShaderMaterial
	cannon_mat.set_shader_parameter("panel_scale", 2.2)
	cannon_mat.set_shader_parameter("hull_color", Color(0.09, 0.09, 0.105))
	cannon_mat.set_shader_parameter("hull_roughness", 0.45)
	cannon_mat.set_shader_parameter("accent_energy", 0.0)
	cannon_mat.set_shader_parameter("rim_strength", 0.05)

	if cannon_left: cannon_left.set_surface_override_material(0, cannon_mat)
	if cannon_right: cannon_right.set_surface_override_material(0, cannon_mat)
	if engine_left: engine_left.set_surface_override_material(0, cannon_mat)
	if engine_right: engine_right.set_surface_override_material(0, cannon_mat)

	# Cabina: cristal oscuro con un rescoldo interior, no un foco dorado.
	var cockpit_mat := StandardMaterial3D.new()
	cockpit_mat.albedo_color = Color(0.04, 0.06, 0.09)
	cockpit_mat.metallic = 1.0
	cockpit_mat.roughness = 0.06
	cockpit_mat.emission_enabled = true
	cockpit_mat.emission = accent_tint
	cockpit_mat.emission_energy_multiplier = 0.35
	_hull_mat = hull_mat
	_glass_mat = cockpit_mat
	build_generated_hull(hull_mat, cockpit_mat)

	if shield_bubble:
		var shield_mat := ShaderMaterial.new()
		shield_mat.shader = load("res://shaders/shield.gdshader")
		shield_mat.set_shader_parameter("shield_color", Color(0.10, 0.55, 1.0))
		shield_mat.set_shader_parameter("rim_power", 3.5)
		shield_mat.set_shader_parameter("intensity", 0.55)
		shield_mat.set_shader_parameter("flash", 0.0)
		shield_bubble.material_override = shield_mat


func build_generated_hull(hull_mat: ShaderMaterial, glass_mat: StandardMaterial3D) -> void:
	if not visual_pivot:
		return
	_guarda_defectos_casco()

	# Las primitivas originales quedan ocultas, no borradas: revertir el
	# casco generado es cambiar este bloque por su contrario.
	for m in [ship_mesh, wings_mesh, wing_tip_left, wing_tip_right,
			cockpit_mesh, vertical_fin]:
		if m:
			m.visible = false

	# El NOMAD es EL modelo del explorador de siempre. Una clase de nave
	# distinta (server/naves.js) tiene que verse distinta -aunque hoy solo
	# sea el casco generado a otra escala y color- y no "el nomad, pero
	# grande".
	if es_nave_pilotada and ship_model == "scout" and (monta_freelancer() or monta_nomad()):
		return

	# Un puñado de variantes por clase en lugar de una por piloto: el
	# generador cachea por semilla, asi que N pilotos comparten N mallas.
	var variant := absi(hash(player_id)) % 6

	var hull := MeshInstance3D.new()
	hull.name = "GeneratedHull"
	hull.mesh = HullBuilder.get_hull("frigate", variant)
	hull.set_surface_override_material(0, hull_mat)
	if hull.mesh.get_surface_count() > 1:
		hull.set_surface_override_material(1, glass_mat)
	visual_pivot.add_child(hull)
	generated_hull = hull


# La clase de la nave pilotada cambio (llego tarde el dato del servidor, o
# se compro otra nave en plena partida): se desmonta el casco que hubiera
# -Freelancer, NOMAD, generado o .glb de la tabla- y se monta el de la
# nueva. Sin esto el exterior se quedaba en el de la primera clase y el
# interior (NaveInterior, que lee ship_model) en el de la actual.
func cambia_clase(nueva: String) -> void:
	if nueva == "" or nueva == ship_model:
		return
	ship_model = nueva
	# Un NPC o un asteroide no cambian de casco por esto: su aspecto lo
	# decide su "modelo", no la clase de nave de un jugador.
	if not es_nave_pilotada or visual_pivot == null:
		return
	# Sin casco todavia (setup no ha corrido): ya lo montara setup con la
	# clase que acaba de quedar apuntada.
	if _hull_mat == null:
		return
	modelo_nave = ship_model if ship_model != "scout" else _modelo_propio
	_desmonta_casco()
	if modelo_nave != "":
		var ruta := MODELOS.malla_de(modelo_nave)
		if ruta != "":
			try_load_glb_mesh([ruta], 5.0 * MODELOS.escala_de(modelo_nave))
		else:
			visual_pivot.scale = Vector3.ONE * MODELOS.escala_de(modelo_nave)
	# apply_materials y no solo build_generated_hull: el color del casco
	# tambien sale de la fila de la clase (ModelosNave.gd).
	apply_materials()
	# El casco nuevo sale con el tren recogido y la rampa cerrada. Si la
	# nave ya estaba posada no hay que verlo desplegarse: se deja al final.
	if tren_animador and (is_landed or landing_mode \
			or (is_in_atmosphere and float(altitude) <= Ajustes.f("nave_tren_altura", TREN_ALTITUD))):
		ANIMACIONES_NAVE.pon(tren_animador, _anim_tren, true, true)
		tren_fuera = true
	var rampa: AnimationPlayer = animadores.get(ANIM_RAMPA)
	if rampa and is_on_foot and (is_landed or tren_fuera):
		ANIMACIONES_NAVE.pon(rampa, ANIM_RAMPA, true, true)
		rampa_abierta = true
	# La cabina de mentira depende del casco (la Freelancer trae la suya)
	# y se ancla a su ojo: se rehace si se estaba mirando desde dentro.
	if _en_cabina:
		set_cockpit_view(true)
	print("[ShipController] casco rehecho para ", ship_name, ": ", ship_model)


func _guarda_defectos_casco() -> void:
	if not _defectos_casco.is_empty() or visual_pivot == null:
		return
	_defectos_casco["escala"] = visual_pivot.scale
	for m in [cannon_left, cannon_right, engine_left, engine_right]:
		if m:
			_defectos_casco[m] = m.visible
	if thrust_light:
		_defectos_casco["luz_pos"] = thrust_light.position
		_defectos_casco["luz_rango"] = thrust_light.omni_range
	if shield_bubble:
		_defectos_casco["escudo"] = shield_bubble.scale
	if name_label:
		_defectos_casco["rotulo_y"] = name_label.position.y


# Quita el casco montado y todo lo que su montaje cambio. Con free() y no
# queue_free(): el casco nuevo se monta en este mismo fotograma, y quien
# mire el arbol (o nomad_root) no debe encontrarse los dos.
func _desmonta_casco() -> void:
	var fuera: Array = [nomad_root, generated_hull, _interior_cabina]
	if visual_pivot:
		fuera.append(visual_pivot.get_node_or_null("BlenderShipMesh"))
	fuera.append_array(penachos)
	for n in fuera:
		if n != null and is_instance_valid(n):
			if n.get_parent():
				n.get_parent().remove_child(n)
			n.free()
	penachos.clear()
	_escudo_piel.clear()
	nomad_root = null
	generated_hull = null
	_interior_cabina = null
	# El cristal era del casco que se va (lo busca _actualiza_vision).
	_cristal = null
	_avionica = null
	es_freelancer = false
	# Sus torretas colgaban del casco que se va.
	var tor_fuera := get_node_or_null("TorretasNave")
	if tor_fuera != null:
		tor_fuera.name = "TorretasNave_vieja"
		tor_fuera.queue_free()
	asiento_topes = null
	_patas_nodos.clear()
	_patas_base.clear()
	_patas_ext.clear()
	_patas_pies.clear()
	_asiento_o = Vector3.INF
	tren_animador = null
	animadores = {}
	_anim_tren = ANIM_TREN
	tren_fuera = false
	rampa_abierta = false
	ojo_cabina = Vector3.INF
	distancia_camara = 0.0

	if _defectos_casco.is_empty():
		return
	visual_pivot.scale = _defectos_casco["escala"]
	for m in [cannon_left, cannon_right, engine_left, engine_right]:
		if m and _defectos_casco.has(m):
			m.visible = _defectos_casco[m]
	if thrust_light and _defectos_casco.has("luz_pos"):
		thrust_light.position = _defectos_casco["luz_pos"]
		thrust_light.omni_range = _defectos_casco["luz_rango"]
	if shield_bubble and _defectos_casco.has("escudo"):
		shield_bubble.scale = _defectos_casco["escudo"]
	if name_label and _defectos_casco.has("rotulo_y"):
		name_label.position.y = _defectos_casco["rotulo_y"]

# ------------------------------------------------------------
#  NOMAD
# ------------------------------------------------------------

# El speeder S-03 (naves/speeder) viaja en el pasillo de la bodega, posado
# en sus patines y mirando a la rampa. GarajeSpeeder.gd lo esconde mientras
# esta fuera, en el planeta.
const MODELO_SPEEDER := "res://assets/naves/speeder.glb"
var speeder_bodega: Node3D = null

# EL SPEEDER DE OTRO JUGADOR, fuera de su nave (lo manda su GarajeSpeeder:
# c_speeder -> "speeder" en el estado de la nave). Speeder.gd en modo
# remoto, hermano de la nave como el avatar a pie. La posicion se sigue con
# extrapolacion suave: llegan 10 por segundo y corre a 55 m/s.
const SPEEDER_JUEGO := preload("res://scripts/Speeder.gd")
var speeder_remoto: Node3D = null
var _sp_estado: Dictionary = {}
var _sp_pos := Vector3.INF
var _sp_vel := Vector3.ZERO
var _sp_t := 0.0

func _actualiza_speeder_remoto(data: Dictionary) -> void:
	var red := get_node_or_null("/root/NetworkManager")
	var es_mio: bool = red != null and player_id == str(red.local_player_id)
	if es_mio:
		return
	var e = data.get("speeder")
	if not (e is Dictionary) or not is_on_foot:
		if speeder_remoto and is_instance_valid(speeder_remoto):
			speeder_remoto.queue_free()
		speeder_remoto = null
		if is_instance_valid(speeder_bodega):
			speeder_bodega.visible = true
		return
	if speeder_remoto == null or not is_instance_valid(speeder_remoto):
		speeder_remoto = SPEEDER_JUEGO.new()
		speeder_remoto.remoto = true
		speeder_remoto.top_level = true
		var padre := get_parent()
		if padre:
			padre.add_child(speeder_remoto)
		else:
			add_child(speeder_remoto)
		speeder_remoto.name = "Speeder_" + str(player_id)
		speeder_remoto.planeta = _busca_planeta()
		speeder_remoto.pon_pintura(librea_efectiva())
		_sp_pos = Vector3.INF
	if is_instance_valid(speeder_bodega):
		speeder_bodega.visible = false
	_sp_estado = e
	var pos := Vector3(float(e.get("x", 0.0)), float(e.get("y", 0.0)), float(e.get("z", 0.0)))
	var ahora := float(Time.get_ticks_msec()) / 1000.0
	if _sp_pos == Vector3.INF or pos.distance_to(_sp_pos) > 60.0:
		speeder_remoto.global_position = pos
		_sp_vel = Vector3.ZERO
	else:
		var dt := clampf(ahora - _sp_t, 0.03, 0.5)
		_sp_vel = _sp_vel.lerp((pos - _sp_pos) / dt, 0.6)
	_sp_pos = pos
	_sp_t = ahora
	var montado := int(e.get("m", 0)) == 1
	if montado != bool(speeder_remoto.montado):
		speeder_remoto.pon_jinete(montado, str(data.get("footAtuendo", "")), str(data.get("footLook", "")))
	# Montado, el piloto va en el speeder, no andando a su lado.
	if montado and avatar_a_pie:
		avatar_a_pie.visible = false


func _avanza_speeder_remoto(delta: float) -> void:
	if speeder_remoto == null or not is_instance_valid(speeder_remoto) or _sp_pos == Vector3.INF:
		return
	var ahora := float(Time.get_ticks_msec()) / 1000.0
	var hacia := _sp_pos + _sp_vel * clampf(ahora - _sp_t, 0.0, 0.3)
	speeder_remoto.global_position = speeder_remoto.global_position.lerp(hacia, 1.0 - exp(-12.0 * delta))
	speeder_remoto.aplica_red(_sp_estado, delta)


func monta_speeder_bodega(inst: Node3D) -> void:
	if not ResourceLoader.exists(MODELO_SPEEDER):
		return
	var escena := load(MODELO_SPEEDER) as PackedScene
	if escena == null:
		return
	speeder_bodega = escena.instantiate() as Node3D
	speeder_bodega.name = "SpeederBodega"
	speeder_bodega.transform = Transform3D(Basis(Vector3.UP, PI), Vector3(0.0, 1.45, 12.6))
	inst.add_child(speeder_bodega)


# La refineria de la bodega, tambien en el modelo exterior: por la rampa
# abierta se ve la maquina igual que dentro (RefineriaNave en modo
# solo_vista). La definicion llega con s_init (NetworkManager.bodegas), que
# puede ser despues de montar la nave: se espera a tenerla.
const REFINERIA_NAVE := preload("res://scripts/RefineriaNave.gd")
var refineria_exterior: Node = null

func _monta_refineria_exterior(inst: Node3D) -> void:
	var red := get_node_or_null("/root/NetworkManager")
	if red == null:
		return
	var marco := Node3D.new()
	marco.name = "BodegaExterior"
	marco.transform = NAVE_INTERIOR.glb_a_interior("scout").affine_inverse()
	inst.add_child(marco)
	for i in 120:
		var def = red.carga_de_interior("scout").get("refineria", null)
		if def is Dictionary:
			if not is_instance_valid(marco):
				return
			refineria_exterior = REFINERIA_NAVE.new()
			refineria_exterior.solo_vista = true
			refineria_exterior.ajena = not is_local_player
			refineria_exterior.setup(null, marco, def)
			marco.add_child(refineria_exterior)
			return
		await get_tree().create_timer(1.0).timeout
		if not is_instance_valid(marco):
			return


func monta_freelancer() -> bool:
	"""La Freelancer MAX en el pivote visual. Devuelve si lo consiguio: sin
	el .glb se sigue con el NOMAD (y si tampoco, con el casco generado)."""
	if not ResourceLoader.exists(MODELO_FREELANCER):
		return false
	var escena := load(MODELO_FREELANCER) as PackedScene
	if escena == null:
		return false
	var inst := escena.instantiate() as Node3D
	if inst == null:
		return false
	PinturaNave.aplica(inst)
	inst.name = "FreelancerMesh"
	# Medio giro sobre Y (morro a +Z) y abajo lo que la nave flota posada.
	inst.transform = Transform3D(Basis(Vector3(-1, 0, 0), Vector3(0, 1, 0), Vector3(0, 0, -1)),
		Vector3(0.0, -FREELANCER_BAJADA, 0.0))
	visual_pivot.add_child(inst)
	nomad_root = inst
	es_freelancer = true
	# Las torretas dorsal y ventral, que maneja la IA de a bordo (TorretasNave.gd).
	var tor_vieja := get_node_or_null("TorretasNave")
	if tor_vieja != null:
		tor_vieja.name = "TorretasNave_vieja"
		tor_vieja.queue_free()
	var tor := TorretasNave.new()
	tor.name = "TorretasNave"
	add_child(tor)
	tor.monta(inst)
	# Sin los contenedores de adorno de la bodega: la carga que se ve por la
	# rampa es la de verdad, la misma que dentro (NaveInterior "vaciar").
	NAVE_INTERIOR.vacia_bodega(inst, "scout")
	NAVE_INTERIOR.rellena(inst, "scout")
	monta_speeder_bodega(inst)
	_monta_refineria_exterior(inst)
	if is_local_player:
		# Las tiras del techo por zonas, para el interruptor de LUCES
		# CABINA, y una luz calida sobre los asientos: de noche, sentado,
		# la cabina era un agujero negro con pantallas.
		CABINA.despeja_pantallas(inst)
		_luces_cabina_modelo = CABINA.separa_luces(inst)
		_lentes_avisos = CABINA.lentes_avisos(inst)
		_agujas = CABINA.agujas(inst)
		_tubo_racimo = CABINA.monta_tubo(inst)
		_luz_cabina = OmniLight3D.new()
		_luz_cabina.name = "LuzCabina"
		_luz_cabina.light_color = Color(1.0, 0.92, 0.80)
		_luz_cabina.light_energy = 0.55
		_luz_cabina.omni_range = 3.4
		_luz_cabina.omni_attenuation = 1.3
		_luz_cabina.position = Vector3(0.0, 5.2, -13.2)
		# Con sombra: los rincones bajo el tablero y el pedestal quedan en
		# penumbra, que es lo que da volumen a la cabina.
		_luz_cabina.shadow_enabled = true
		_luz_cabina.shadow_bias = 0.03
		inst.add_child(_luz_cabina)
		# El reflejo de las pantallas: cada una alumbra lo que tiene delante
		# con su color (CabinaFreelancer.luces_pantallas). Se apagan con la
		# avionica.
		_luz_pantallas = CABINA.luces_pantallas()
		inst.add_child(_luz_pantallas)
		# Reflejos del interior para lo metalico y el cristal de las pantallas.
		inst.add_child(CABINA.sonda_cabina())
		# La luz de la alarma general: roja, apagada hasta que haga falta.
		_luz_alarma = OmniLight3D.new()
		_luz_alarma.name = "LuzAlarma"
		_luz_alarma.light_color = Color(1.0, 0.08, 0.05)
		_luz_alarma.light_energy = 0.0
		_luz_alarma.omni_range = 4.2
		_luz_alarma.omni_attenuation = 1.1
		_luz_alarma.position = Vector3(0.0, 5.0, -14.3)
		_luz_alarma.visible = false
		inst.add_child(_luz_alarma)
		_aplica_cabina()

	# El faro delantero: para ver el terreno en los sectores oscuros de un
	# planeta, donde el suelo no tiene ninguna luz propia. Bajo la barbilla
	# del morro, apuntando hacia fuera y un poco hacia abajo. A diferencia
	# de las luces de arriba (solo para quien pilota esta nave), el faro lo
	# decide el servidor y lo lleva CUALQUIER Freelancer: otro jugador tiene
	# que poder verlo encendido igual que tu. Basis.looking_at(): su -Z (la
	# direccion del cono) apunta al vector que se le da, aqui en coordenadas
	# del .glb (como el resto de estas luces, hijas de `inst`).
	_faro = SpotLight3D.new()
	_faro.name = "Faro"
	_faro.transform = Transform3D(Basis.looking_at(Vector3(0.0, -0.12, -1.0), Vector3.UP),
		Vector3(0.0, 2.75, -19.4))
	_faro.light_color = Color(1.0, 0.98, 0.92)
	# Cono de 49.4: tan(49.4) = sqrt(3) * tan(34), el triple de superficie
	# iluminada que el de 34 de antes; y el triple de alcance y de fuerza.
	_faro.light_energy = 135.0
	_faro.spot_range = 1560.0
	_faro.spot_angle = 49.4
	_faro.spot_angle_attenuation = 1.4
	_faro.shadow_enabled = false
	_faro.visible = false
	inst.add_child(_faro)
	_aplica_faro()

	# Las cajas de colision del .glb envuelven la nave entera, interior
	# incluido: con ellas nadie podria subir por la rampa. La nave no tiene
	# cuerpo en el cliente (ver HangarCiudad.gd); dentro se camina sobre la
	# copia de NaveInterior.gd, que hornea la suya.
	for cuerpo in inst.find_children("*", "StaticBody3D", true, false):
		cuerpo.get_parent().remove_child(cuerpo)
		cuerpo.free()
	# Y en su lugar, la colision ajustada al casco (ver _pon_colision_freelancer).
	_pon_colision_freelancer(inst)
	_prepara_asiento(inst)
	var luces_nav: Node3D = load("res://scripts/LucesNavegacion.gd").new()
	luces_nav.nave = self
	inst.add_child(luces_nav)

	for m in [cannon_left, cannon_right, engine_left, engine_right]:
		if m:
			m.visible = false
	_monta_penachos(TOBERAS_FREELANCER, PENACHO_FREELANCER)
	if thrust_light:
		thrust_light.position = Vector3(0.0, 1.55, -17.5)
		thrust_light.omni_range *= 4.0
	if shield_bubble:
		shield_bubble.scale = Vector3.ONE * ESCUDO_FREELANCER
	if name_label:
		name_label.position.y = 10.0

	var ap: AnimationPlayer = null
	for a in inst.find_children("*", "AnimationPlayer", true, false):
		ap = a as AnimationPlayer
		break
	animadores = ANIMACIONES_NAVE.separa(ap)
	tren_animador = animadores.get(ANIM_TREN_FREELANCER)
	_anim_tren = ANIM_TREN_FREELANCER
	tren_fuera = false
	rampa_abierta = false
	ojo_cabina = OJO_FREELANCER
	inclina_cabina = INCLINA_FREELANCER
	asiento_topes = ASIENTO_TOPES_FREELANCER
	distancia_camara = DISTANCIA_CAMARA_FREELANCER
	print("[Freelancer] casco montado para ", ship_name)
	# La librea, al final: la nave y el speeder de la bodega ya estan.
	_pintura_puesta = "?"
	_aplica_pintura()
	var red := get_node_or_null("/root/NetworkManager")
	if red and red.has_signal("pinturas_catalogo") and not red.pinturas_catalogo.is_connected(_aplica_pintura):
		red.pinturas_catalogo.connect(_aplica_pintura)
	return true


# ------------------------------------------------------------
#  LA LIBREA (pintura) de esta nave: la que manda el servidor ("pintura"
#  en el estado de la nave) o, mientras se prueba en el astillero, la de
#  prueba (solo en este cliente). Ver PinturaNave.gd.
# ------------------------------------------------------------
signal pintura_cambio
var _pintura_servidor := ""
## La matricula del costado, la que manda el servidor (pinturas.js).
var matricula := ""
var _pintura_prueba := ""
var _pintura_puesta := "?"

func pintura_efectiva() -> String:
	return _pintura_prueba if _pintura_prueba != "" else _pintura_servidor

func librea_efectiva() -> Dictionary:
	return PinturaNave.librea(pintura_efectiva())

## Prueba una librea en la nave propia sin comprarla ("" deja de probar).
func prueba_pintura(id: String) -> void:
	_pintura_prueba = id
	_aplica_pintura()

## Repinta si cambio la librea efectiva (o llego el catalogo que faltaba).
func _aplica_pintura() -> void:
	var id := pintura_efectiva()
	var clave := id + ("" if PinturaNave.conocida(id) else "?")
	if clave == _pintura_puesta or not es_freelancer or not is_instance_valid(nomad_root):
		return
	_pintura_puesta = clave
	var canales := PinturaNave.librea(id)
	PinturaNave.pinta(nomad_root, canales)
	PinturaNave.pon_matricula(nomad_root, matricula)
	if is_instance_valid(speeder_bodega):
		PinturaNave.pinta(speeder_bodega, canales, PinturaNave.MALLAS_SPEEDER)
	if is_instance_valid(speeder_remoto) and speeder_remoto.has_method("pon_pintura"):
		speeder_remoto.pon_pintura(canales)
	pintura_cambio.emit()


# COLISION POR FUERA, para rodear la nave a pie sin atravesarla: el casco,
# la rampa y las patas del tren (cuelgan de su pieza, asi siguen la
# animacion), y una pared en el umbral de la rampa -por dentro se entra
# con [E], al interior de NaveInterior, no andando-. En su propia capa
# (CAPA_NAVE): solo la miran los pilotos a pie (PilotFPSController,
# PilotoAPie), no los rayos de aterrizaje ni el terreno. Y solo con la
# nave posada: volando no hay nadie fuera a quien parar.
const CAPA_NAVE := 16
# Las formas se calculan una vez (el casco son 71.000 triangulos) y las
# comparten todas las Freelancer.
static var _formas_freelancer := {}
var _cuerpos_casco: Array = []
var _casco_solido := false
var _cuna_rampa: StaticBody3D = null

func _pon_colision_freelancer(inst: Node3D) -> void:
	var piezas: Array = []
	for n in ["Freelancer_Exterior", "Freelancer_Rampa"]:
		var m := inst.find_child(n, true, false) as MeshInstance3D
		if m:
			piezas.append(m)
	for m in inst.find_children("Tren_Pata_*", "MeshInstance3D", true, false):
		piezas.append(m)
	for m in piezas:
		var clave := str(m.name)
		if not _formas_freelancer.has(clave):
			if clave.begins_with("Tren_"):
				_formas_freelancer[clave] = m.mesh.create_convex_shape(true, true)
			elif clave == "Freelancer_Exterior":
				_formas_freelancer[clave] = _convexas_por_celdas(m.mesh, CELDA_CASCO)
			else:
				var cc := m.mesh.create_trimesh_shape() as ConcavePolygonShape3D
				cc.backface_collision = true
				_formas_freelancer[clave] = cc
		var forma = _formas_freelancer[clave]
		if forma is Array:
			var cuerpo := _cuerpo_casco(m, forma[0], Transform3D.IDENTITY)
			for k in range(1, forma.size()):
				var col := CollisionShape3D.new()
				col.shape = forma[k]
				cuerpo.add_child(col)
			# El casco entero (cientos de convexas): sin capa, fuera del
			# espacio de fisica (ver _capa_casco).
			cuerpo.set_meta("sale_del_espacio", true)
			cuerpo.process_mode = Node.PROCESS_MODE_DISABLED
			_cuerpos_casco.append(cuerpo)
		else:
			_cuerpos_casco.append(_cuerpo_casco(m, forma, Transform3D.IDENTITY))
	# El umbral de la rampa (z 17,3 del .glb; la bodega va de x -3,9 a 3,9).
	var pared := BoxShape3D.new()
	pared.size = Vector3(8.0, 4.6, 0.3)
	_cuerpos_casco.append(_cuerpo_casco(inst, pared, Transform3D(Basis(), Vector3(0.0, 1.37 + 2.3, 17.1)), "Umbral"))
	# Cuña al pie de la rampa abierta: su canto (0,34 sobre el suelo, en
	# z 23,3 del .glb) es un escalon que la capsula no sube. Solo con la
	# rampa abajo; si no, seria un bache invisible en el suelo.
	var a := 0.36
	var b := 1.1
	var largo := sqrt(a * a + b * b)
	var eje_y := Vector3(0.0, b, a) / largo
	var base_cuna := Basis(Vector3.RIGHT, eje_y, Vector3(0.0, -a, b) / largo)
	var cuna := BoxShape3D.new()
	cuna.size = Vector3(7.0, 0.2, largo)
	_cuna_rampa = _cuerpo_casco(inst, cuna, Transform3D(base_cuna, Vector3(0.0, a * 0.5, 23.2 + b * 0.5) - eje_y * 0.1), "Cuna_Rampa")
	_casco_solido = false


# EL CASCO, EN CONVEXAS POR CELDAS. Como trimesh eran 71.000 triangulos
# solapados (torretas, faros, rejillas, remaches): el piloto del hangar
# -una capsula de 1,1 de radio- rozando el morro tocaba cientos a la vez y
# cada paso de fisica costaba 19 ms; en el juego, 6 fps junto a la cabina.
# Cada celda de CELDA_CASCO se convierte en la envolvente convexa de los
# triangulos cuyo centro cae en ella: la forma sigue el casco a esa escala,
# y los huecos entre los montantes de la cupula quedan cerrados.
const CELDA_CASCO := 2.0

static func _convexas_por_celdas(malla: Mesh, celda: float) -> Array:
	var caras := malla.get_faces()
	# celda -> {punto redondeado al cm: true}. Diccionarios y no
	# PackedVector3Array: esos se copian por valor y no se pueden llenar
	# dentro de otro diccionario.
	var celdas := {}
	for t in caras.size() / 3:
		var a := caras[t * 3]
		var b := caras[t * 3 + 1]
		var c := caras[t * 3 + 2]
		var k := Vector3i(((a + b + c) / (3.0 * celda)).floor())
		var pts: Dictionary = celdas.get(k, {})
		if pts.is_empty():
			celdas[k] = pts
		for p in [a, b, c]:
			pts[(p as Vector3).snapped(Vector3.ONE * 0.01)] = true
	var formas: Array = []
	for k in celdas:
		var pts: Dictionary = celdas[k]
		if pts.size() < 4:
			continue
		var puntos := PackedVector3Array(pts.keys())
		# Una celda plana (un panel suelto) no tiene volumen: se le da un
		# grosor minimo para que la envolvente se pueda construir.
		var caja := AABB(puntos[0], Vector3.ZERO)
		for p in puntos:
			caja = caja.expand(p)
		var eje_fino := caja.get_shortest_axis_index()
		if caja.size[eje_fino] < 0.02:
			var extra := Vector3.ZERO
			extra[eje_fino] = 0.02
			puntos.append_array(Array(puntos).map(func(p): return p + extra))
		var f := ConvexPolygonShape3D.new()
		f.points = puntos
		formas.append(f)
	return formas


func _cuerpo_casco(padre: Node3D, forma: Shape3D, t: Transform3D, nombre := "") -> StaticBody3D:
	var cuerpo := StaticBody3D.new()
	cuerpo.name = "Colision_" + (nombre if nombre != "" else str(padre.name))
	cuerpo.collision_layer = 0
	cuerpo.collision_mask = 0
	var col := CollisionShape3D.new()
	col.shape = forma
	col.transform = t
	cuerpo.add_child(col)
	padre.add_child(cuerpo)
	return cuerpo


# La capa de un cuerpo del casco. Sin capa no choca con nada ni lo ve ningun
# rayo, asi que el del casco entero (meta sale_del_espacio) ademas sale del
# espacio de fisica (process_mode desactivado; su disable_mode es quitarlo):
# moverlo con la nave en cada fotograma -686 convexas- costaba aunque no
# chocara. Con 30 naves alrededor, unas 21.000 formas recolocadas por
# fotograma (tests/arbitro_rendimiento_cliente.gd). Los pequeños (rampa,
# patas, umbral, cuña) se quedan dentro: sacados y vueltos a meter, el
# piloto ya no subia por la rampa (tests/freelancer_por_fuera.gd).
static func _capa_casco(c: CollisionObject3D, capa: int) -> void:
	if c.collision_layer == capa:
		return
	c.collision_layer = capa
	if c.has_meta("sale_del_espacio"):
		c.process_mode = Node.PROCESS_MODE_INHERIT if capa != 0 else Node.PROCESS_MODE_DISABLED


func _actualiza_colision_casco() -> void:
	var quiero := is_landed and not _cuerpos_casco.is_empty()
	if is_instance_valid(_cuna_rampa):
		_capa_casco(_cuna_rampa, CAPA_NAVE if quiero and rampa_abierta else 0)
	if quiero == _casco_solido:
		return
	_casco_solido = quiero
	for c in _cuerpos_casco:
		if is_instance_valid(c):
			_capa_casco(c, CAPA_NAVE if quiero else 0)


# LA CARGA, VISTA DESDE FUERA. Dentro de la propia la dibuja Bodega.gd;
# aqui, lo mismo en la bodega del casco que vuela, para que por la rampa
# abierta se vea lo que lleva. De cualquier Freelancer: el servidor manda
# las cajas de las bodegas del sistema con el id de su nave (`naveId`).
# Cuelgan de un nodo con la transformacion .glb -> interior, asi que van
# con las coordenadas de bodegas.json tal cual.
const CAJAS_MODELOS := preload("res://scripts/CajasModelos.gd")
var _carga_vista: Node3D = null
var _carga_nodos: Dictionary = {}   # id -> [Node3D, aspecto]

func _actualiza_carga_vista() -> void:
	if not es_freelancer or not is_instance_valid(nomad_root) or player_id == "":
		return
	var red := get_node_or_null("/root/NetworkManager")
	if red == null:
		return
	if _carga_vista == null:
		_carga_vista = Node3D.new()
		_carga_vista.name = "CargaVista"
		nomad_root.add_child(_carga_vista)
		_carga_vista.transform = NAVE_INTERIOR.glb_a_interior("scout").affine_inverse()
		red.cajas_cambiaron.connect(func(_c): _sincroniza_carga_vista())
		_sincroniza_carga_vista()


func _sincroniza_carga_vista() -> void:
	var red := get_node_or_null("/root/NetworkManager")
	if red == null or not is_instance_valid(_carga_vista):
		return
	var vigentes := {}
	for c in red.cajas.values():
		var u: Dictionary = c.get("ubicacion", {})
		if str(u.get("tipo", "")) != "bodega":
			continue
		# La de esta nave: su id, o si es la propia, la marca de mia (por si
		# el servidor aun no sabia a que nave iba).
		if str(u.get("naveId", "")) != player_id and not (is_local_player and bool(u.get("mia", false))):
			continue
		var id := str(c.get("id", ""))
		vigentes[id] = true
		var aspecto := str(c.get("talla", "")) + str(c.get("categoria", ""))
		var e: Array = _carga_nodos.get(id, [])
		if e.is_empty() or str(e[1]) != aspecto:
			if not e.is_empty() and is_instance_valid(e[0]):
				e[0].queue_free()
			var nodo := CAJAS_MODELOS.instancia(c)
			_carga_vista.add_child(nodo)
			e = [nodo, aspecto]
			_carga_nodos[id] = e
		(e[0] as Node3D).transform = Transform3D(Basis(Vector3.UP, float(u.get("giro", 0.0))),
			Vector3(float(u.get("x", 0.0)), float(u.get("y", 0.08)), float(u.get("z", 0.0))))
	for id in _carga_nodos.keys():
		if not vigentes.has(id):
			if is_instance_valid(_carga_nodos[id][0]):
				_carga_nodos[id][0].queue_free()
			_carga_nodos.erase(id)


# La rampa baja cuando el piloto esta a pie con la nave posada, y sube en
# cuanto vuelve a los mandos. Lo ven todos: sale de isOnFoot del servidor.
# En la propia, tambien mientras suben o bajan viajeros andando (fase 3 de
# pasajeros), aunque el piloto siga a los mandos.
func _actualiza_rampa() -> void:
	var ap: AnimationPlayer = animadores.get(ANIM_RAMPA)
	if ap == null:
		return
	var quiero := (is_on_foot or (is_local_player and is_landed and _viajeros_andan())) and (is_landed or tren_fuera) and not rampa_cerrada
	if quiero == rampa_abierta:
		return
	rampa_abierta = quiero
	ANIMACIONES_NAVE.pon(ap, ANIM_RAMPA, quiero)


func _viajeros_andan() -> bool:
	for c in NetworkManager.viajeros_activos:
		for v in c.get("viajeros", []):
			if str(v.get("estado", "")) in ["embarcando", "desembarcando"]:
				return true
	return false


# Pie de la rampa, en coordenadas de mundo, o Vector3.INF si este casco
# no tiene rampa. Es donde se baja y por donde se entra (ModoAPie,
# HangarInterior). En el .glb la rampa abierta llega al suelo en z=23,4.
const PIE_RAMPA_FREELANCER := Vector3(0.0, -2.9, -25.0)

func punto_rampa() -> Vector3:
	if not es_freelancer or visual_pivot == null:
		return Vector3.INF
	return visual_pivot.global_transform * PIE_RAMPA_FREELANCER


# Donde bajarse a pie, por orden de preferencia (coords del pivote): el
# pie de la rampa, a cada lado del cuello (delante de las alas), delante
# del morro y por fuera de los motores de las alas. Sacado de un mapa de
# donde cabe de pie el piloto alrededor de la nave posada: bajo las
# gondolas y los motores quedan 1,6 m y no se cabe. Vacio si esta nave no
# tiene sitios conocidos. HangarInterior se queda con el primero que este
# al nivel del suelo de la nave y libre.
const BAJADAS_FREELANCER := [Vector3(0.0, -2.9, -25.0),
	Vector3(-5.0, -2.9, 10.0), Vector3(5.0, -2.9, 10.0), Vector3(0.0, -2.9, 23.5),
	Vector3(-21.0, -2.9, -8.0), Vector3(21.0, -2.9, -8.0)]

func puntos_bajada() -> Array:
	var out: Array = []
	if not es_freelancer or visual_pivot == null:
		return out
	for p in BAJADAS_FREELANCER:
		out.append(visual_pivot.global_transform * (p as Vector3))
	return out


func monta_nomad() -> bool:
	"""Cuelga el modelo del pivote visual. Devuelve si lo consiguio: si el
	.glb no esta, se sigue con el casco generado en vez de dejar al piloto
	volando una nave invisible."""
	if not ResourceLoader.exists(MODELO_NOMAD):
		return false
	var escena := load(MODELO_NOMAD) as PackedScene
	if escena == null:
		return false
	var inst := escena.instantiate() as Node3D
	if inst == null:
		return false
	inst.name = "NomadMesh"
	inst.scale = Vector3.ONE * ESCALA_NOMAD
	visual_pivot.add_child(inst)
	nomad_root = inst

	# Los cañones y los cilindros de motor eran de la nave anterior y
	# ahora asoman por dentro del casco: el NOMAD trae los suyos.
	for m in [cannon_left, cannon_right, engine_left, engine_right]:
		if m:
			m.visible = false
	_monta_penachos()

	for a in inst.find_children("*", "AnimationPlayer", true, false):
		tren_animador = a as AnimationPlayer
		break
	_anim_tren = ANIM_TREN
	print("[NOMAD] casco montado para ", ship_name)
	if tren_animador:
		fusiona_animacion_tren(tren_animador)
		# Empezar con el tren recogido, que es como se vuela.
		tren_animador.play(ANIM_TREN)
		tren_animador.seek(0.0, true)
		tren_animador.pause()
		tren_fuera = false
	return true


func _monta_penachos(toberas: Array = TOBERAS, escala: float = 1.0) -> void:
	"""Cuatro penachos, uno por tobera.

	Los dos originales colgaban de los cilindros de motor de la nave
	vieja, asi que al esconderlos se iban con ellos. Se rehacen aqui en
	vez de reaprovecharlos porque el NOMAD tiene CUATRO motores: dejar dos
	encendidos y dos apagados canta mas que no tener ninguno.

	Siguen sirviendo: crecen con el acelerador, y es la unica señal de
	empuje que ve el piloto desde la camara de persecucion."""
	if plume_left == null or plume_left.mesh == null:
		return
	var material := plume_left.get_surface_override_material(0)
	for donde in toberas:
		var p := MeshInstance3D.new()
		p.mesh = plume_left.mesh
		if material:
			p.set_surface_override_material(0, material)
		p.position = donde
		# El cono del penacho se estrecha hacia su -Y local; tumbandolo 90
		# grados sobre X ese -Y apunta a -Z, o sea hacia la cola.
		p.rotation_degrees = Vector3(90.0, 0.0, 0.0)
		p.scale = Vector3.ONE * escala
		p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		visual_pivot.add_child(p)
		penachos.append(p)


func fusiona_animacion_tren(ap: AnimationPlayer) -> void:
	"""Deja un unico clip con TODO el movimiento del tren.

	El exportador de Blender saca una animacion por objeto: siete, una por
	pata y una por compuerta. Y cada una de las siete trae las pistas de
	las SIETE piezas, pero solo la de su propio objeto lleva movimiento; en
	las otras seis la pista existe con una pose fija.

	Eso obliga a fusionar mirando el CONTENIDO, no la ruta:

	  - Copiarlas todas dejaba siete pistas de rotacion por nodo peleandose
	    entre ellas. El resultado no era ninguna de las poses reales: el
	    tren del morro se desplegaba hacia ARRIBA y las ruedas salian
	    delante del parabrisas.
	  - Quedarse con la primera animacion que tuviera todas las rutas
	    dejaba el tren completamente quieto, porque sus pistas ajenas son
	    las fijas.

	Asi que para cada ruta se elige la pista con MAS claves, que es la que
	de verdad mueve esa pieza.

	Se copian pistas y no se reescribe el movimiento en GDScript a
	proposito: la cinematica sigue viniendo de Blender, que es donde se
	comprobo -triangulo contra triangulo, fotograma a fotograma- que las
	compuertas no chocan con las ruedas."""
	if ap.has_animation(ANIM_TREN):
		return

	# Para cada pista (ruta + tipo), la version con mas claves.
	var mejores := {}
	var largo := 0.0
	for nombre in ap.get_animation_list():
		var a: Animation = ap.get_animation(nombre)
		largo = maxf(largo, a.length)
		for i in a.get_track_count():
			var clave := str(a.track_get_path(i)) + "#" + str(a.track_get_type(i))
			var claves := a.track_get_key_count(i)
			if not mejores.has(clave) or claves > int(mejores[clave]["claves"]):
				mejores[clave] = {"anim": a, "pista": i, "claves": claves}

	if mejores.is_empty():
		return

	var unido := Animation.new()
	for clave in mejores:
		var origen: Animation = mejores[clave]["anim"]
		var i: int = mejores[clave]["pista"]
		var t := unido.add_track(origen.track_get_type(i))
		unido.track_set_path(t, origen.track_get_path(i))
		unido.track_set_interpolation_type(t, origen.track_get_interpolation_type(i))
		for k in origen.track_get_key_count(i):
			unido.track_insert_key(t, origen.track_get_key_time(i, k),
				origen.track_get_key_value(i, k), origen.track_get_key_transition(i, k))
	unido.length = largo

	var lib := AnimationLibrary.new()
	lib.add_animation(ANIM_TREN.get_slice("/", 1), unido)
	ap.add_animation_library(ANIM_TREN.get_slice("/", 0), lib)


func actualiza_tren() -> void:
	if tren_animador == null:
		return
	var quiero := (is_landed or landing_mode \
		or (is_in_atmosphere and float(altitude) <= Ajustes.f("nave_tren_altura", TREN_ALTITUD))) and not amarizada
	if quiero == tren_fuera:
		return
	tren_fuera = quiero
	ANIMACIONES_NAVE.pon(tren_animador, _anim_tren, quiero)


const AVATAR_PERSONAJE := preload("res://scripts/AvatarPersonaje.gd")
const LINTERNA_PILOTO := preload("res://scripts/LinternaPiloto.gd")
const PILOTO_SENTADO := preload("res://scripts/PilotoSentado.gd")
const CAMARA_ATERRIZAJE := preload("res://scripts/CamaraAterrizaje.gd")
const METRO_CIUDAD := preload("res://scripts/CiudadMetro.gd")
# Hasta donde se acomoda el asiento con las flechas (ejes de la nave: y
# arriba, z al morro). En la Freelancer el asiento de verdad se mueve con la
# camara: abajo para antes de que la base toque el suelo y adelante antes de
# meterse en el pedestal. Arriba hay sitio: el panel del techo queda 1,7 m
# por encima de los ojos (y el asiento sube sobre su tubo telescopico,
# PilotoSentado._monta_tubo). CameraOrbit los usa en vez de los suyos.
const ASIENTO_TOPES_FREELANCER := [Vector3(0.0, -0.17, -0.45), Vector3(0.0, 0.70, 0.18)]
var asiento_topes = null
# El piloto en su asiento (PilotoSentado.gd): cuerpo, manos en las palancas.
var piloto_sentado = null
# EL MISMO PILOTO, VISTO DESDE DENTRO por quien va de visita en esta nave.
# Dentro se ve la copia del interior (HangarInterior._vista) y el casco de
# verdad, con su piloto, se oculta. HangarInterior monta en la copia otro
# PilotoSentado y lo deja aqui: se mueve con los mismos datos que el de fuera
# (palancas, cabeza, asiento, botones, palanca de salto). Y su placa de
# botones, para que la mano tenga donde pulsar.
var piloto_espejo = null
var consola_espejo: Node3D = null


# Mientras va a los mandos (no a pie) el piloto se ve sentado en la cabina:
# para el, al mirar abajo; para los demas, por el cristal. Solo naves de
# jugador con cabina modelada (la Freelancer); los NPC no llevan a nadie.
func _actualiza_piloto_sentado(data: Dictionary) -> void:
	var quiero := es_freelancer and es_nave_pilotada and is_instance_valid(nomad_root) and not is_on_foot
	# El propio piloto puede andar por dentro de su nave sin que el servidor
	# lo sepa (HangarInterior: se arranca de pie junto al asiento): mientras
	# camina, el asiento esta vacio.
	if quiero and is_local_player:
		var main := get_node_or_null("/root/Main")
		if main != null and main.get("current_hangar_node") != null:
			quiero = false
	if piloto_sentado != null and not is_instance_valid(piloto_sentado):
		piloto_sentado = null
	if piloto_espejo != null and not is_instance_valid(piloto_espejo):
		piloto_espejo = null
	if piloto_espejo != null:
		piloto_espejo.visible = quiero
		if quiero:
			piloto_espejo.viste(str(data.get("footAtuendo", "")), str(data.get("footLook", "")))
	if not quiero:
		if piloto_sentado:
			piloto_sentado.visible = false
		return
	if piloto_sentado == null:
		piloto_sentado = PILOTO_SENTADO.new()
		piloto_sentado.monta(nomad_root)
		piloto_sentado.es_local = is_local_player
	piloto_sentado.visible = true
	piloto_sentado.viste(str(data.get("footAtuendo", "")), str(data.get("footLook", "")))
	if not is_local_player:
		_cabina_ajena(data.get("cabina"))


# Lo propio, para que lo vean los demas (piloto_visible.js): el asiento y
# hacia donde mira, solo al cambiar y como mucho diez veces por segundo.
# Las palancas no: ya viajan con los mandos de vuelo.
var _asiento_enviado := Vector3.INF
var _mirada_enviada := Vector2.INF
var _publica_t := 0.0

func _publica_cabina(cam, acomodo, en_ojos: bool, delta: float) -> void:
	_publica_t -= delta
	if _publica_t > 0.0:
		return
	var red := get_node_or_null("/root/NetworkManager")
	if red == null:
		return
	_publica_t = 0.1
	if acomodo is Vector3 and acomodo.distance_to(_asiento_enviado) > 0.005:
		_asiento_enviado = acomodo
		red.send_json({"type": "c_asiento", "y": snappedf(acomodo.y, 0.001), "z": snappedf(acomodo.z, 0.001)})
	var mira := Vector2.ZERO
	if en_ojos and cam.get("_look_yaw") != null:
		mira = Vector2(float(cam.get("_look_yaw")), float(cam.get("_look_pitch")))
	if mira.distance_to(_mirada_enviada) > 0.03:
		_mirada_enviada = mira
		red.send_json({"type": "c_mirada", "g": snappedf(mira.x, 0.01), "c": snappedf(mira.y, 0.01)})


# El piloto de OTRO jugador: lo que su cliente manda de su cabina, via el
# servidor (server/piloto_visible.js): p = mandos de vuelo (cabeceo,
# guiñada, alabeo, adelante, lateral, vertical), m = mirada (guiñada y
# cabeceo de la cabeza), a = asiento (y, z al morro), b = [boton, contador].
var _pulsa_visto := -1

func _cabina_ajena(c) -> void:
	var d: Dictionary = c if c is Dictionary else {}
	# El de fuera y, si alguien va de visita dentro, su copia (piloto_espejo).
	var pilotos: Array = [piloto_sentado]
	if piloto_espejo != null and is_instance_valid(piloto_espejo):
		pilotos.append(piloto_espejo)
	var p: Array = d.get("p", [0, 0, 0, 0, 0, 0])
	if p.size() == 6:
		for ps in pilotos:
			ps.mandos({"cabeceo": float(p[0]), "guinada": float(p[1]), "alabeo": float(p[2]),
				"adelante": float(p[3]), "lateral": float(p[4]), "vertical": float(p[5])})
	var m: Array = d.get("m", [0, 0])
	if m.size() == 2:
		for ps in pilotos:
			ps.cabeza = Vector2(float(m[0]), float(m[1]))
	var a: Array = d.get("a", [0, 0])
	if a.size() == 2:
		for ps in pilotos:
			ps.ajuste = Vector3(0.0, float(a[0]), -float(a[1]))
	var b: Array = d.get("b", [])
	if b.size() == 2:
		var n := int(b[1])
		# La primera vez solo se apunta: no se repite un boton de antes de
		# que esta nave estuviera a la vista.
		if _pulsa_visto >= 0 and n != _pulsa_visto:
			if str(b[0]) == "palanca_salto":
				# Su palanca de salto: sube y, si su salto no entra, vuelve sola.
				for ps in pilotos:
					ps.tira_palanca(Callable(), 3.0)
			else:
				_monta_consola()
				_mano_al_boton(str(b[0]))
				_mano_al_boton_espejo(str(b[0]))
		_pulsa_visto = n

const HANGAR_CIUDAD := preload("res://scripts/HangarCiudad.gd")


# El avatar del piloto a pie, visible para CUALQUIERA que mire esta nave
# -incluido, sin dano, el propio dueno, que nunca lo vera porque su
# camara es la de PilotoAPie.gd, no esta-. La nave sigue posada tal cual
# donde estaba: esto es un nodo aparte con top_level, colocado segun
# footX/Y/Z/footHeading*/footUp* del servidor.
func _actualiza_avatar_a_pie(data: Dictionary) -> void:
	# La propia camara en primera persona vive justo donde caminas: si esta
	# nave es la tuya, verte a ti mismo aqui significaria tener el casco del
	# avatar tapando el objetivo, literalmente por dentro de la cabeza.
	var red := get_node_or_null("/root/NetworkManager")
	var es_mio: bool = red != null and player_id == str(red.local_player_id)
	# Un pasajero es MIO si lo maneja mi conexion (voy de visita en otra nave).
	if entity_type == "pasajero" and red != null:
		es_mio = str(data.get("dueno", "")) == str(red.local_player_id)
	if avatar_a_pie != null and not is_instance_valid(avatar_a_pie):
		# Se lo llevo por delante el marco donde estaba colgado (una nave que
		# desaparecio): otro nuevo.
		avatar_a_pie = null
		_malla_avatar = null
		_foco_pie = null
		_pie_marco = null
		_pie_iniciado = false

	# Por dentro de una nave: la de la visita (pasajero) o la propia (footInt).
	var pose_int = null
	var anfitriona: Node3D = null
	if entity_type == "pasajero":
		anfitriona = _nave_por_id(str(data.get("insideShipId", "")))
		pose_int = [data.get("footX", 0.0), data.get("footY", 0.0), data.get("footZ", 0.0),
			data.get("footHeadingX", 0.0), data.get("footHeadingY", 0.0), data.get("footHeadingZ", 1.0)]
	elif data.get("footInt") is Array and (data["footInt"] as Array).size() == 6:
		anfitriona = self
		pose_int = data["footInt"]
	var marco: Node3D = null
	if pose_int != null and is_instance_valid(anfitriona):
		marco = anfitriona._marco_para_avatares()
	# Viajando en el subte (footTren): colgado de NUESTRO tren de esa ciudad, que va igual que el suyo
	# (server/metro.js). Con la pose del mundo el avatar iba a tirones detras del vagon. Si aqui el subte no
	# esta montado (no estamos abajo), la pose del mundo de siempre.
	if pose_int == null and data.get("footTren") is Array and (data["footTren"] as Array).size() == 7:
		var ft: Array = data["footTren"]
		var mt := METRO_CIUDAD.marco_tren_de(get_tree(), str(ft[0]))
		if mt != null:
			marco = mt
			pose_int = ft.slice(1)

	if not is_on_foot or es_mio or (pose_int != null and marco == null):
		if avatar_a_pie:
			avatar_a_pie.visible = false
		_pie_iniciado = false
		return

	if not avatar_a_pie:
		avatar_a_pie = Node3D.new()
		avatar_a_pie.name = "AvatarAPie_" + str(player_id)
		avatar_a_pie.add_to_group("avatar_remoto")
		avatar_a_pie.top_level = true
		# HERMANO de la nave, no hijo. top_level libra de su posicion, pero
		# NO de su visibilidad: al aterrizar en un hangar la nave baja al
		# almacen y se oculta (`guardada`), y con ella se ocultaba el piloto
		# que se quedaba paseando. Los demas jugadores solo lo veian el rato
		# en que la nave seguia en la plataforma. Se borra con la nave
		# (_exit_tree).
		var padre := get_parent()
		if padre:
			padre.add_child(avatar_a_pie)
		else:
			add_child(avatar_a_pie)

		# El personaje animado (25/9/2026, sustituye al astronauta
		# estatico). Ya viene con el frente en -Z, la convencion de este
		# nodo padre y del piloto a pie: no hay que girarlo aqui.
		var inst = AVATAR_PERSONAJE.new()
		inst.name = "Malla"
		avatar_a_pie.add_child(inst)
		_malla_avatar = inst

	avatar_a_pie.visible = true
	_pon_marco_pie(marco, anfitriona if pose_int != null else null)

	# Su ultimo gesto (pulsar un boton, saludar): una animacion de un solo uso.
	var g = data.get("gesto")
	if g is Array and (g as Array).size() == 2:
		var n := int(g[1])
		if _gesto_visto >= 0 and n != _gesto_visto and _malla_avatar:
			_malla_avatar.accion(str(GESTO_ANIMACION.get(str(g[0]), "Interactuar")))
		_gesto_visto = n

	# El atuendo lo elige cada jugador en su probador (MenuAtuendo.gd).
	# Prenda a prenda (footLook) si lo hay; si no, el conjunto entero.
	var look := str(data.get("footLook", ""))
	var atuendo := str(data.get("footAtuendo", ""))
	if look != "" and _malla_avatar and _malla_avatar.look != look:
		_malla_avatar.viste_look(look)
	elif look == "" and atuendo != "" and _malla_avatar and _malla_avatar.atuendo != atuendo:
		_malla_avatar.viste(atuendo)

	# LA ESCALA LA DICE QUIEN CAMINA, no este cliente. Hay dos
	# desembarcos con alturas distintas: el del hangar de ciudad
	# (PilotoAPie, 1,8 de modelo x 1,8 de escala del hangar) y el de
	# superficie/estacion (PilotFPSController, 1,8 a secas). Adivinarlo
	# desde fuera saldria mal la mitad de las veces.
	if _malla_avatar:
		var esc := float(data.get("footEscala", 1.0))
		if esc <= 0.01:
			esc = 1.0
		if not is_equal_approx(_malla_avatar.scale.x, esc):
			_malla_avatar.scale = Vector3.ONE * esc

	_pie_nado = int(data.get("footNado", 0)) if data.get("footNado") != null else 0
	_pie_cab = float(data.get("footCab", 0.0)) if data.get("footCab") != null else 0.0
	_pie_buceo = float(data.get("footBuceo", 0.0)) if data.get("footBuceo") != null else 0.0
	_pie_luz = data.get("footLuz") != null and int(data.get("footLuz")) == 1
	_pie_arma = str(data.get("footArma", "")) if data.get("footArma") != null else ""
	if _pie_luz and _foco_pie == null:
		# Sin sombras: con varios jugadores con la linterna encendida cada
		# sombra es otro render de la escena; la propia si las lleva.
		_foco_pie = LINTERNA_PILOTO.crea_foco(1.0, false)
		avatar_a_pie.add_child(_foco_pie)
	if _foco_pie:
		_foco_pie.visible = _pie_luz
		if _pie_luz:
			var esc_l: float = _malla_avatar.scale.x if _malla_avatar else 1.0
			_foco_pie.transform = LINTERNA_PILOTO.xf_remoto(esc_l, _pie_cab)
			_foco_pie.spot_range = LINTERNA_PILOTO.ALCANCE * esc_l
	var fx := float(data.get("footX", 0.0))
	var fy := float(data.get("footY", 0.0))
	var fz := float(data.get("footZ", 0.0))
	var hx := float(data.get("footHeadingX", 0.0))
	var hy := float(data.get("footHeadingY", 0.0))
	var hz := float(data.get("footHeadingZ", 1.0))
	var ux := float(data.get("footUpX", 0.0))
	var uy := float(data.get("footUpY", 1.0))
	var uz := float(data.get("footUpZ", 0.0))
	if pose_int != null:
		# En el marco del interior (o del tren), donde arriba es siempre +Y.
		fx = float(pose_int[0]); fy = float(pose_int[1]); fz = float(pose_int[2])
		hx = float(pose_int[3]); hy = float(pose_int[4]); hz = float(pose_int[5])
		ux = 0.0; uy = 1.0; uz = 0.0

	var arriba := Vector3(ux, uy, uz)
	if arriba.length_squared() < 0.001:
		arriba = Vector3.UP
	arriba = arriba.normalized()
	var mirando := Vector3(hx, hy, hz)
	mirando = (mirando - arriba * mirando.dot(arriba))
	if mirando.length_squared() < 0.001:
		mirando = Vector3.FORWARD
	mirando = mirando.normalized()
	var derecha := mirando.cross(arriba).normalized()

	# Misma formula que PilotoAPie.gd._orienta(): local -Z queda mirando
	# hacia "mirando". El modelo en si se giro 180 al montarlo (arriba)
	# para que su frente coincida con esa convencion.
	_registra_pie(Transform3D(Basis(derecha, arriba, -mirando), Vector3(fx, fy, fz)))


func _registra_pie(xf: Transform3D) -> void:
	var ahora: float = float(Time.get_ticks_msec()) / 1000.0

	if not _pie_iniciado:
		_pie_prev_xf = xf
		_pie_next_xf = xf
		_pie_iniciado = true
		_pie_u = 1.0
		_pie_t_ultimo = ahora
		_pie_pos_ok = false
		avatar_a_pie.transform = xf
		return

	if xf.origin.distance_to(_pie_next_xf.origin) > PIE_TELEPORT:
		_pie_cola.clear()
		_pie_prev_xf = xf
		_pie_next_xf = xf
		_pie_u = 1.0
		_pie_t_ultimo = ahora
		_pie_pos_ok = false
		avatar_a_pie.transform = xf
		return

	var medido: float = clampf(ahora - _pie_t_ultimo, 0.02, 0.5)
	_pie_span = lerpf(_pie_span, medido, 0.2)
	_pie_t_ultimo = ahora

	_pie_cola.append(xf)
	while _pie_cola.size() > SNAPSHOT_COLA_MAX:
		_pie_cola.pop_front()


func _avanza_avatar_a_pie(delta: float) -> void:
	if is_instance_valid(_marco_interior) and is_instance_valid(visual_pivot):
		_sigue_marco_interior()
	if not _pie_iniciado or not avatar_a_pie or not is_instance_valid(avatar_a_pie):
		return

	var paso: float = delta / maxf(_pie_span, 0.001)
	if _pie_cola.size() >= 3:
		paso *= 1.25
	elif _pie_cola.is_empty():
		paso *= 0.85
	_pie_u += paso

	while _pie_u >= 1.0 and not _pie_cola.is_empty():
		_pie_prev_xf = _pie_next_xf
		_pie_next_xf = _pie_cola.pop_front()
		_pie_u -= 1.0
	_pie_u = minf(_pie_u, 1.0)

	# `position`/`basis`: en el mundo el avatar es top_level (local = global);
	# dentro de una nave, local al marco de su interior.
	avatar_a_pie.position = _pie_prev_xf.origin.lerp(_pie_next_xf.origin, _pie_u)
	avatar_a_pie.basis = Basis(_pie_prev_xf.basis.get_rotation_quaternion().slerp(
		_pie_next_xf.basis.get_rotation_quaternion(), _pie_u))
	if _pie_nado > 0 and not _pie_en_interior:
		# Nadando: a la altura de NUESTRAS olas (cada cliente las mueve con su
		# reloj; la altura que manda el otro es la de las suyas).
		var planeta := _busca_planeta()
		if planeta != null and planeta.get("planet_radius") != null:
			var c := planeta.global_position
			var arriba := (avatar_a_pie.global_position - c).normalized()
			var r := float(planeta.get("planet_radius"))
			var rs := r + TERRENO_NAVE.MIN_HEIGHT + float(planeta.get("sea_level")) * TERRENO_NAVE.amplitud(r)
			var lamina := rs + OLAS_MAR.altura_en(planeta, avatar_a_pie.global_position)
			avatar_a_pie.global_position = c + arriba * (lamina - PIE_ALTURA_FLOTE - _pie_buceo)

	# Animacion segun lo que se ha movido. La interpolacion avanza a
	# tramos rectos entre instantaneas, asi que la velocidad cruda da
	# saltitos: se suaviza un poco antes de elegir el ciclo.
	if _malla_avatar and delta > 0.0:
		# En su marco: dentro de una nave que vuela, lo que cuenta es lo que
		# anda por el pasillo, no lo que corre la nave.
		var pos := avatar_a_pie.position
		var v := Vector3.ZERO
		if _pie_pos_ok:
			v = (pos - _pie_pos_ant) / delta
		_pie_pos_ant = pos
		_pie_pos_ok = true
		_pie_vel = _pie_vel.lerp(v, 1.0 - exp(-8.0 * delta))
		var esc: float = maxf(_malla_avatar.scale.x, 0.01)
		var local := avatar_a_pie.basis.inverse() * _pie_vel / esc
		if _pie_nado > 0:
			# En el agua: Flotar o Nadar; el vaiven de la ola no es un salto.
			_malla_avatar.nada(local, _pie_cab if _pie_nado == 2 else 0.0, delta)
		else:
			_malla_avatar.mueve_estimado(local, delta)
		_arma_pie_remota()


# El arma en la mano del otro (footArma), apuntando al frente con su
# cabeceo: AvatarPersonaje la empuña y tuerce el tronco hacia `mira`. Cada
# fotograma: el equipo se rehace al cambiar de cuerpo, y la mira se mueve
# con el avatar interpolado.
func _arma_pie_remota() -> void:
	var eq = _malla_avatar.get("equipo")
	if eq != null and is_instance_valid(eq) and str(eq.arma_actual) != _pie_arma:
		eq.equipar_arma(_pie_arma)
	if _pie_arma == "" or _pie_nado > 0:
		_malla_avatar.set("mira", null)
		return
	var b := avatar_a_pie.global_basis.orthonormalized()
	var esc: float = maxf(_malla_avatar.scale.x, 0.01)
	var dir := -b.z * cos(_pie_cab) + b.y * sin(_pie_cab)
	_malla_avatar.set("mira", avatar_a_pie.global_position + b.y * 1.5 * esc + dir * 40.0 * esc)


# Cuelga el avatar del marco que toca (null = el mundo). Cambiar de marco es
# un salto: la cola de poses de antes estaba en el otro.
func _pon_marco_pie(marco: Node3D, anfitriona: Node3D) -> void:
	_pie_anfitriona = anfitriona
	var en_interior := marco != null
	if marco == _pie_marco and en_interior == _pie_en_interior and avatar_a_pie.get_parent() != null:
		return
	_pie_marco = marco
	_pie_en_interior = en_interior
	_pie_iniciado = false
	_pie_cola.clear()
	var padre: Node = marco if en_interior else get_parent()
	if padre == null:
		padre = self
	if avatar_a_pie.get_parent() != padre:
		if avatar_a_pie.get_parent() != null:
			avatar_a_pie.get_parent().remove_child(avatar_a_pie)
		padre.add_child(avatar_a_pie)
	avatar_a_pie.top_level = not en_interior


# Una nave del sistema por su id (la anfitriona de un pasajero), o null.
func _nave_por_id(id: String) -> Node3D:
	if id == "":
		return null
	var main := get_node_or_null("/root/Main")
	if main == null or main.get("active_ships") == null:
		return null
	var n = main.active_ships.get(id)
	return n if n != null and is_instance_valid(n) else null


## El nodo del que colgar a quien camina por el interior de ESTA nave, o null
## si desde aqui no se le puede ver (ver _pie_marco arriba).
func _marco_para_avatares() -> Node3D:
	var main := get_node_or_null("/root/Main")
	var hi = main.get("current_hangar_node") if main != null else null
	if hi != null and is_instance_valid(hi) and hi.has_method("vista_de"):
		var v: Node3D = hi.vista_de(self)
		if v != null:
			return v
	if not NAVE_INTERIOR.es_integrado(ship_model) or not is_instance_valid(visual_pivot):
		return null
	if not is_instance_valid(_marco_interior):
		_marco_interior = Node3D.new()
		_marco_interior.name = "MarcoInterior"
		_marco_interior.top_level = true
		add_child(_marco_interior)
	_sigue_marco_interior()
	return _marco_interior


# Donde esta ahora el interior: el pivote del casco por su marco
# (NaveInterior.marco_en_nave), sin la escala del pivote.
func _sigue_marco_interior() -> void:
	_marco_interior.global_transform = visual_pivot.global_transform.orthonormalized() \
		* NAVE_INTERIOR.marco_en_nave(ship_model)


# Las piezas de la nave estorban en cualquier entidad que no lo sea.
func _oculta_partes_de_nave() -> void:
	for m in [ship_mesh, wings_mesh, wing_tip_left, wing_tip_right,
			cockpit_mesh, cannon_left, cannon_right, thrust_light,
			plume_left, plume_right, engine_particles, generated_hull,
			vertical_fin, engine_left, engine_right, nomad_root]:
		if m:
			m.visible = false
	for p in penachos:
		p.visible = false


func configure_as_asteroid() -> void:
	is_entity_configured = true
	_oculta_partes_de_nave()

	# Los restos -de batalla, de recompensa o de una señal de socorro-
	# mecanicamente SON un asteroide: se apuntan y se les saca carga. Pero
	# el jugador espera ver una nave partida, no una roca; el servidor ya
	# lo marca con `modelo: "restos"` y antes ese dato se ignoraba aqui.
	if modelo_nave == "restos" and generated_hull:
		var variant := absi(hash(player_id)) % 6
		generated_hull.mesh = HullBuilder.get_wreck_hull(variant)
		generated_hull.visible = true
		return

	var rock_container = Node3D.new()
	rock_container.name = "AsteroidMeshCluster"
	if visual_pivot: visual_pivot.add_child(rock_container)

	# Paleta y comportamiento del mineral segun el tipo de veta.
	var rock_col := Color(0.30, 0.27, 0.24)
	var ore_col := Color(0.46, 0.42, 0.36)
	var emis_col := Color(0.0, 0.0, 0.0)
	var emis_energy := 0.0
	var coverage := 0.18
	var metallic := 0.06
	var roughness := 0.95

	if ore_type == "Corindón":
		rock_col = Color(0.30, 0.26, 0.18)
		ore_col = Color(0.86, 0.68, 0.28)
		coverage = 0.30
		metallic = 0.75
		roughness = 0.42
	elif ore_type == "Piroxeno":
		rock_col = Color(0.24, 0.13, 0.12)
		ore_col = Color(0.85, 0.28, 0.12)
		emis_col = Color(1.0, 0.32, 0.08)
		emis_energy = 2.4
		coverage = 0.26
		metallic = 0.35
		roughness = 0.60
	else: # Feldespato
		rock_col = Color(0.34, 0.32, 0.30)
		ore_col = Color(0.55, 0.58, 0.62)
		coverage = 0.22
		metallic = 0.20
		roughness = 0.88

	var rock_shader = load("res://shaders/asteroid_rock.gdshader")
	var rng = RandomNumberGenerator.new()
	rng.seed = hash(player_id)

	# Un nucleo grande mas 3-4 fragmentos satelite. Cada uno recibe su propia
	# semilla, asi que ningun asteroide del cinturon comparte silueta.
	var chunk_count := rng.randi_range(4, 5)
	for i in range(chunk_count):
		var chunk = MeshInstance3D.new()

		var mat = ShaderMaterial.new()
		mat.shader = rock_shader

		# Asteroide de RockForm si esta el glb: el nucleo, de los redondos
		# (los que parecen un cuerpo entero); los fragmentos, de cualquiera.
		var rf: Mesh = _ROCAS_MALLA.malla_rf(rng.randi(), 3, i == 0)
		if rf:
			chunk.mesh = rf
			mat.set_shader_parameter("malla_horneada", true)
			mat.set_shader_parameter("normal_atlas", _ROCAS_MALLA.normal_rf())
		else:
			var sphere = SphereMesh.new()
			sphere.radius = 0.5
			sphere.height = 1.0
			# El nucleo se tesela mas: es el que domina la silueta en pantalla.
			sphere.radial_segments = 24 if i == 0 else 14
			sphere.rings = 14 if i == 0 else 8
			chunk.mesh = sphere
		mat.set_shader_parameter("shape_seed", rng.randf_range(0.0, 200.0))
		mat.set_shader_parameter("rock_color", rock_col)
		mat.set_shader_parameter("crevice_color", Color(0.03, 0.032, 0.04))
		mat.set_shader_parameter("ore_color", ore_col)
		mat.set_shader_parameter("ore_emission", emis_col)
		mat.set_shader_parameter("ore_emission_energy", emis_energy)
		mat.set_shader_parameter("displacement", rng.randf_range(0.42, 0.62))
		mat.set_shader_parameter("shape_scale", rng.randf_range(1.1, 1.9))
		mat.set_shader_parameter("detail_scale", rng.randf_range(6.0, 11.0))
		mat.set_shader_parameter("detail_strength", 0.85)
		mat.set_shader_parameter("ore_coverage", coverage)
		mat.set_shader_parameter("rock_metallic", metallic)
		mat.set_shader_parameter("rock_roughness", roughness)
		chunk.material_override = mat

		if i == 0:
			var core := rng.randf_range(7.0, 9.0)
			chunk.scale = Vector3(core, core * rng.randf_range(0.7, 0.95), core * rng.randf_range(0.75, 1.05))
			chunk.position = Vector3.ZERO
		else:
			var frag := rng.randf_range(2.0, 4.5)
			chunk.scale = Vector3(frag, frag * rng.randf_range(0.6, 1.0), frag * rng.randf_range(0.7, 1.1))
			chunk.position = Vector3(
				rng.randf_range(-4.5, 4.5),
				rng.randf_range(-3.0, 3.0),
				rng.randf_range(-4.5, 4.5)
			)

		chunk.rotation_degrees = Vector3(
			rng.randf_range(0, 360), rng.randf_range(0, 360), rng.randf_range(0, 360)
		)
		rock_container.add_child(chunk)

# Estaciones espaciales.
#
# Antes NO habia rama para el tipo "station": la entidad se quedaba con
# la malla por defecto de Ship.tscn, asi que una estacion comercial se
# dibujaba como un caza. Y como is_entity_configured no llegaba a
# ponerse nunca, el intento se repetia en cada fotograma.
func configure_as_station() -> void:
	is_entity_configured = true
	_oculta_partes_de_nave()

	var contenedor := Node3D.new()
	contenedor.name = "StationMesh"
	if visual_pivot:
		visual_pivot.add_child(contenedor)

	# El tipo sale del nombre que manda el servidor: no hace falta
	# cambiar el protocolo para tener variedad.
	var tipo := "comercial"
	var n := ship_name.to_lower()
	if n.find("refiner") >= 0 or n.find("miner") >= 0:
		tipo = "refineria"
	elif n.find("pirata") >= 0 or n.find("outpost") >= 0:
		tipo = "pirata"

	# El casco es la refineria de assets/estacion_refineria.glb, la misma
	# que la estacion abandonada pero encendida. Si faltase el modelo, se
	# vuelve a armar por piezas con StationBuilder.
	var esc := load(RUTA_REFINERIA) as PackedScene
	if esc != null:
		var modelo := esc.instantiate() as Node3D
		modelo.name = "Casco"
		modelo.scale = Vector3.ONE * ESCALA_REFINERIA
		# Cada estacion girada a su manera, para que dos no se vean calcadas.
		modelo.rotation_degrees.y = float(absi(hash(player_id)) % 360)
		contenedor.add_child(modelo)
		station_docks = _muelles_de_refineria(modelo)
	else:
		var constructor = load("res://scripts/StationBuilder.gd")
		var datos: Dictionary = constructor.get_station(tipo, absi(hash(player_id)))
		var mi := MeshInstance3D.new()
		mi.name = "Casco"
		mi.mesh = datos["mesh"]
		var mats: Array = constructor.materials()
		for i in range(mi.mesh.get_surface_count()):
			mi.set_surface_override_material(i, mats[mini(i, mats.size() - 1)])
		contenedor.add_child(mi)
		# Puntos de atraque. Todavia no los usa nadie: son el enganche para
		# el dia que haya comercio o misiones.
		station_docks = datos["docks"]

	# Luz propia: una estructura de 180 unidades en el vacio, iluminada
	# solo por una estrella lejana, se lee como una silueta plana.
	var farola := OmniLight3D.new()
	farola.light_color = Color(0.62, 0.74, 1.0)
	farola.light_energy = 2.4
	farola.omni_range = 210.0
	farola.omni_attenuation = 1.6
	farola.shadow_enabled = false
	contenedor.add_child(farola)

	print("[Estacion] %s: tipo %s, %d muelles" % [ship_name, tipo, station_docks.size()])


# Los muelles de la refineria son las bocas de sus cuatro brazos
# (DockRing_Tip_N). Mismo formato que StationBuilder: posicion en el
# espacio de la estacion y direccion hacia fuera.
func _muelles_de_refineria(modelo: Node3D) -> Array:
	var muelles: Array = []
	for i in 8:
		var punta := modelo.find_child("DockRing_Tip_%d" % i, true, false) as Node3D
		if punta == null:
			break
		var t := punta.transform
		var n := punta.get_parent() as Node3D
		while n != null and n != modelo:
			t = n.transform * t
			n = n.get_parent() as Node3D
		var pos := modelo.transform * t.origin
		var dir := Vector3(pos.x, 0.0, pos.z).normalized()
		muelles.append({"pos": pos + dir * 12.0, "dir": dir})
	return muelles


# ------------------------------------------------------------
#  Estacion abandonada (evento derelicto): la refineria de
#  assets/estacion_refineria.glb, apagada y a la deriva
# ------------------------------------------------------------

const RUTA_REFINERIA := "res://assets/estacion_refineria.glb"
# El modelo mide 24 x 68 x 13 m: asi queda en ~170 m de alto, del porte de
# una estacion, y la nave cabe acoplada a 100-250 m de su centro.
const ESCALA_REFINERIA := 2.5
var _abandonada_parpadeos: Array = []   # [material, energia, fase]
var _abandonada_balizas: Array = []     # [luz, material]
var _abandonada_t := 0.0


# ---------------------------------------------------------------- contenedor de botin
# La carga de una nave destruida (server/contenedores.js): una caja de carga
# blindada, naranja, girando despacio, con una baliza que parpadea. Que se
# vea de lejos: es lo que el dueño viene a buscar y lo que otros vienen a
# llevarse.
var _cont_baliza: OmniLight3D = null
var _cont_t := 0.0


func configure_as_contenedor() -> void:
	is_entity_configured = true
	_oculta_partes_de_nave()
	if visual_pivot == null:
		return
	var cont := Node3D.new()
	cont.name = "ContenedorBotin"
	visual_pivot.add_child(cont)
	var casco := StandardMaterial3D.new()
	casco.albedo_color = Color(0.95, 0.52, 0.12)
	casco.metallic = 0.55
	casco.roughness = 0.45
	var marco := StandardMaterial3D.new()
	marco.albedo_color = Color(0.16, 0.16, 0.18)
	marco.metallic = 0.8
	marco.roughness = 0.35
	var cuerpo := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(4.0, 2.6, 2.6)
	cuerpo.mesh = bm
	cuerpo.material_override = casco
	cont.add_child(cuerpo)
	# Las aristas reforzadas y las bandas: que se lea como contenedor, no como caja.
	for x in [-1.9, 1.9]:
		for y in [-1.2, 1.2]:
			var arista := MeshInstance3D.new()
			var am := BoxMesh.new()
			am.size = Vector3(0.28, 0.28, 2.75)
			arista.mesh = am
			arista.material_override = marco
			arista.position = Vector3(x, y, 0)
			cont.add_child(arista)
	for x in [-0.7, 0.7]:
		var banda := MeshInstance3D.new()
		var bb := BoxMesh.new()
		bb.size = Vector3(0.18, 2.7, 2.7)
		banda.mesh = bb
		banda.material_override = marco
		banda.position = Vector3(x, 0, 0)
		cont.add_child(banda)
	# La baliza del GPS.
	var luz_m := StandardMaterial3D.new()
	luz_m.albedo_color = Color(1.0, 0.85, 0.3)
	luz_m.emission_enabled = true
	luz_m.emission = Color(1.0, 0.75, 0.2)
	luz_m.emission_energy_multiplier = 4.0
	var bombilla := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.22
	sm.height = 0.44
	bombilla.mesh = sm
	bombilla.material_override = luz_m
	bombilla.position = Vector3(0, 1.55, 0)
	cont.add_child(bombilla)
	_cont_baliza = OmniLight3D.new()
	_cont_baliza.light_color = Color(1.0, 0.7, 0.2)
	_cont_baliza.omni_range = 30.0
	_cont_baliza.position = Vector3(0, 1.8, 0)
	cont.add_child(_cont_baliza)
	cont.rotation_degrees = Vector3(14.0, float(absi(hash(player_id)) % 360), 9.0)


func _gira_contenedor(delta: float) -> void:
	_cont_t += delta
	if visual_pivot:
		visual_pivot.rotation_degrees.y += 6.0 * delta
	if _cont_baliza != null:
		_cont_baliza.light_energy = 3.5 if fmod(_cont_t, 1.4) < 0.25 else 0.3


func configure_as_estacion_abandonada() -> void:
	is_entity_configured = true
	_oculta_partes_de_nave()
	if visual_pivot == null:
		return
	var cont := Node3D.new()
	cont.name = "EstacionAbandonadaExterior"
	visual_pivot.add_child(cont)
	var esc := load(RUTA_REFINERIA) as PackedScene
	if esc == null:
		push_warning("[Estacion abandonada] falta " + RUTA_REFINERIA)
		return
	var modelo := esc.instantiate() as Node3D
	modelo.scale = Vector3.ONE * ESCALA_REFINERIA
	# Algo escorada: nadie la mantiene en su sitio.
	modelo.rotation_degrees = Vector3(11.0, 0.0, -7.0)
	cont.add_child(modelo)
	# Apagada: las luces de las ventanas y los anillos, casi fundidas; alguna
	# todavia parpadea. Y el casco, mas sucio y oscuro.
	var azar := RandomNumberGenerator.new()
	azar.seed = absi(hash(player_id))
	for mi in modelo.find_children("*", "MeshInstance3D", true, false):
		var malla: Mesh = mi.mesh
		if malla == null:
			continue
		for k in malla.get_surface_count():
			var m := mi.get_active_material(k) as StandardMaterial3D
			if m == null:
				continue
			var d := m.duplicate() as StandardMaterial3D
			if d.emission_enabled:
				var energia := d.emission_energy_multiplier
				d.emission_energy_multiplier = energia * 0.06
				if azar.randf() < 0.15:
					_abandonada_parpadeos.append([d, energia, azar.randf() * 10.0])
			else:
				d.albedo_color = d.albedo_color.darkened(0.35)
				d.roughness = minf(1.0, d.roughness + 0.25)
			mi.set_surface_override_material(k, d)
	# Dos balizas rojas de emergencia, arriba y abajo, que se ven de lejos.
	for y in [30.0, -28.0]:
		var bola := MeshInstance3D.new()
		var esf := SphereMesh.new()
		esf.radius = 0.9
		esf.height = 1.8
		bola.mesh = esf
		var mb := StandardMaterial3D.new()
		mb.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mb.albedo_color = Color(1.0, 0.1, 0.05)
		mb.emission_enabled = true
		mb.emission = Color(1.0, 0.1, 0.05)
		mb.emission_energy_multiplier = 6.0
		bola.material_override = mb
		# En coordenadas del modelo (se escala con el): 0,9 m de radio real.
		bola.position = Vector3(0.0, y, 0.0)
		bola.scale = Vector3.ONE / ESCALA_REFINERIA
		modelo.add_child(bola)
		var luz := OmniLight3D.new()
		luz.light_color = Color(1.0, 0.15, 0.08)
		luz.light_energy = 0.0
		luz.omni_range = 60.0
		luz.shadow_enabled = false
		bola.add_child(luz)
		_abandonada_balizas.append([luz, mb])
	# Una luz fria y floja: sin ella, solo la silueta contra las estrellas.
	var farola := OmniLight3D.new()
	farola.light_color = Color(0.55, 0.65, 0.85)
	farola.light_energy = 0.9
	farola.omni_range = 220.0
	farola.omni_attenuation = 1.8
	farola.shadow_enabled = false
	cont.add_child(farola)
	# Chatarra flotando alrededor: placas y restos de lo que se fue soltando.
	var chatarra := MultiMeshInstance3D.new()
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	var placa := BoxMesh.new()
	placa.size = Vector3(2.4, 0.3, 1.6)
	var mp := StandardMaterial3D.new()
	mp.albedo_color = Color(0.22, 0.22, 0.24)
	mp.metallic = 0.6
	mp.roughness = 0.7
	placa.material = mp
	mm.mesh = placa
	mm.instance_count = 60
	for k in 60:
		var dir := Vector3(azar.randf_range(-1, 1), azar.randf_range(-0.6, 0.6), azar.randf_range(-1, 1)).normalized()
		var pos := dir * azar.randf_range(50.0, 140.0)
		var b := Basis(Vector3(azar.randf() + 0.01, azar.randf(), azar.randf()).normalized(), azar.randf() * TAU)
		b = b.scaled(Vector3.ONE * azar.randf_range(0.4, 2.2))
		mm.set_instance_transform(k, Transform3D(b, pos))
	chatarra.multimesh = mm
	cont.add_child(chatarra)
	print("[Estacion abandonada] %s: refineria a la deriva" % ship_name)


# Gira muy despacio (va a la deriva), las balizas destellan y alguna luz
# de ventana todavia chisporrotea.
func _deriva_estacion_abandonada(delta: float) -> void:
	_abandonada_t += delta
	if visual_pivot:
		visual_pivot.rotation_degrees.y += 0.8 * delta
	var on := fmod(_abandonada_t, 2.2) < 0.25
	for b in _abandonada_balizas:
		b[0].light_energy = 3.0 if on else 0.0
		b[1].emission_energy_multiplier = 8.0 if on else 0.4
	for p in _abandonada_parpadeos:
		var n := sin(_abandonada_t * 17.0 + float(p[2])) * sin(_abandonada_t * 5.3 + float(p[2]) * 2.0)
		p[0].emission_energy_multiplier = float(p[1]) * (0.7 if n > 0.6 else 0.05)


func configure_as_stargate() -> void:
	is_entity_configured = true
	
	if ship_mesh: ship_mesh.visible = false
	if wings_mesh: wings_mesh.visible = false
	if wing_tip_left: wing_tip_left.visible = false
	if wing_tip_right: wing_tip_right.visible = false
	if cockpit_mesh: cockpit_mesh.visible = false
	if cannon_left: cannon_left.visible = false
	if cannon_right: cannon_right.visible = false
	if thrust_light: thrust_light.visible = false
	if plume_left: plume_left.visible = false
	if plume_right: plume_right.visible = false
	if engine_particles: engine_particles.visible = false
	if generated_hull: generated_hull.visible = false
	if nomad_root: nomad_root.visible = false
	for _p in penachos: _p.visible = false

	var gate_container = Node3D.new()
	gate_container.name = "StargateMesh"
	if visual_pivot: visual_pivot.add_child(gate_container)

	# Anillo exterior metálico gigante
	var ring_mi = MeshInstance3D.new()
	var ring_mesh = TorusMesh.new()
	ring_mesh.inner_radius = 8.0
	ring_mesh.outer_radius = 11.0
	ring_mesh.rings = 32
	ring_mesh.ring_segments = 16
	
	var gate_mat = StandardMaterial3D.new()
	gate_mat.albedo_color = Color(0.2, 0.22, 0.25)
	gate_mat.metallic = 0.95
	gate_mat.roughness = 0.15
	ring_mi.mesh = ring_mesh
	ring_mi.set_surface_override_material(0, gate_mat)
	ring_mi.rotation_degrees.x = 90.0
	gate_container.add_child(ring_mi)

	# Horizonte de Sucesos (Portal Energético Cyan)
	var portal_mi = MeshInstance3D.new()
	var portal_mesh = CylinderMesh.new()
	portal_mesh.top_radius = 8.0
	portal_mesh.bottom_radius = 8.0
	portal_mesh.height = 0.4
	
	var portal_mat = StandardMaterial3D.new()
	portal_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	portal_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	portal_mat.albedo_color = Color(0.1, 0.7, 1.0, 0.45)
	portal_mat.emission_enabled = true
	portal_mat.emission = Color(0.1, 0.8, 1.0)
	portal_mat.emission_energy_multiplier = 1.5
	portal_mi.mesh = portal_mesh
	portal_mi.set_surface_override_material(0, portal_mat)
	portal_mi.rotation_degrees.x = 90.0
	gate_container.add_child(portal_mi)

# Color del cielo [dia, atardecer] de cada tipo de mundo. Lo leen la concha
# de atmosfera Y el terreno (la bruma sale de la misma cuenta que el cielo,
# ver shaders/cielo_planeta.gdshaderinc): si divergieran, las crestas
# lejanas dejarian de fundirse en el horizonte.
static func colores_cielo(tipo: String) -> Array[Color]:
	match tipo:
		"volcanic":
			return [Color(0.52, 0.24, 0.11), Color(0.85, 0.45, 0.20)]
		"canyon":
			# Polvo en suspension: cielo tostado, como un desierto marciano.
			return [Color(0.78, 0.56, 0.36), Color(1.0, 0.58, 0.32)]
		_:
			return [Color(0.22, 0.55, 1.0), Color(1.0, 0.55, 0.25)]


# Paleta del SUELO de cada tipo de mundo: la leen apply_planet_profile() y
# el banco de fotos (tests/planet_shots.gd), que antes llevaba su propia
# copia a mano y se habia quedado atras -fotografiaba el planeta volcanico
# con praderas verdes-.
#
# steppe_color es el PASTO SECO: las laderas al sol y las cotas altas. Con
# lowland_color (el prado de los valles humedos) y forest_color (las manchas
# de bosque) forman el reparto por humedad de planet_biomes.gdshader; `flora`
# lo enciende (1) o lo apaga (0) en los mundos sin vegetacion.
const PALETA_SUELO := {
	"default": {
		"shore_color": Color(0.56, 0.49, 0.34),
		"lowland_color": Color(0.25, 0.33, 0.13),
		"steppe_color": Color(0.52, 0.42, 0.21),
		"desert_color": Color(0.55, 0.42, 0.24),
		"rock_color": Color(0.36, 0.33, 0.30),
		"cliff_color": Color(0.24, 0.22, 0.20),
		"ice_color": Color(0.72, 0.77, 0.82),
		# Verde azulado (el mismo que el templado de server/receta_planeta.js).
		"deep_water_color": Color(0.04, 0.145, 0.137),
		"shallow_water_color": Color(0.08, 0.33, 0.32),
		"turquoise_color": Color(0.10, 0.52, 0.56),
		"forest_color": Color(0.085, 0.13, 0.06),
		"flora": 1.0,
		"lava_activity": 0.0,
		"snow_line": 0.70,
		"water_roughness": 0.06,
	},
	"volcanic": {
		"shore_color": Color(0.30, 0.20, 0.15),
		"lowland_color": Color(0.19, 0.13, 0.12),
		"steppe_color": Color(0.28, 0.20, 0.17),
		"desert_color": Color(0.34, 0.25, 0.20),
		"rock_color": Color(0.24, 0.21, 0.20),
		"cliff_color": Color(0.13, 0.11, 0.10),
		"ice_color": Color(0.58, 0.62, 0.68),
		"deep_water_color": Color(0.18, 0.03, 0.01),
		"shallow_water_color": Color(0.75, 0.20, 0.03),
		"turquoise_color": Color(0.85, 0.30, 0.05),
		"forest_color": Color(0.10, 0.08, 0.07),
		"flora": 0.0,
		"lava_activity": 0.85,
		"snow_line": 0.80,
		"water_roughness": 0.40,
	},
	# Todo el mundo es tierra firme (seaLevel=0 y la elevacion del canon
	# nunca toca 0), asi que lowland/steppe -las bandas de clima por
	# latitud- se ponen tambien en tonos de roca: sin esto asomaba
	# vegetacion verde en las latitudes medias de un mundo que deberia
	# ser desierto de punta a punta. Por encima de 1 en snow_line: nunca
	# nieva, ni en los polos.
	"canyon": {
		"shore_color": Color(0.58, 0.36, 0.20),
		"lowland_color": Color(0.52, 0.30, 0.16),
		"steppe_color": Color(0.62, 0.38, 0.20),
		"desert_color": Color(0.72, 0.42, 0.20),
		"rock_color": Color(0.56, 0.28, 0.14),
		"cliff_color": Color(0.34, 0.16, 0.10),
		"ice_color": Color(0.85, 0.78, 0.68),
		"deep_water_color": Color(0.05, 0.10, 0.14),
		"shallow_water_color": Color(0.10, 0.28, 0.30),
		"turquoise_color": Color(0.20, 0.45, 0.42),
		"forest_color": Color(0.30, 0.18, 0.10),
		"flora": 0.0,
		"lava_activity": 0.0,
		"snow_line": 1.3,
		"water_roughness": 0.10,
	},
}


static func paleta_suelo(tipo: String) -> Dictionary:
	return PALETA_SUELO.get(tipo, PALETA_SUELO["default"])


static func _color(a) -> Color:
	return Color(float(a[0]), float(a[1]), float(a[2]))


# Lee el perfil del planeta del paquete fijo de NetworkManager. Antes de
# configurar: apply_planet_profile y las capas lo necesitan ya. Es el mismo
# paquete que trae las ciudades, que configure_as_planet ya da por recibido.
func _carga_perfil() -> void:
	perfil = {}
	_paleta_amb = null
	var net := get_node_or_null("/root/NetworkManager")
	if net == null or not net.has_method("get_planet_surface_data"):
		return
	var d = net.get_planet_surface_data(player_id)
	if d is Dictionary and d.get("perfil") is Dictionary:
		perfil = d["perfil"]
	# Las comarcas de ESTE planeta (cuales, en que proporcion, cuantas
	# regiones para su radio): quien pida BiomasExtra.pesos con su semilla
	# ya recibe su reparto.
	if perfil.get("comarcas") is Dictionary:
		BIOMAS_EXTRA.registra(terrain_seed, planet_radius, perfil["comarcas"])


# Paleta del suelo y parametros de superficie: los del perfil si el planeta
# es generado, los de su tipo si no. Mismas claves en los dos casos.
#
# Las versiones estaticas (_de) son las que hacen la cuenta: las usan
# tambien los bancos (tests/galeria_planetas.gd), que asi pintan una receta
# por el MISMO camino que el juego y no con una copia que se quede atras.
static func paleta_de(tipo: String, p_perfil: Dictionary) -> Dictionary:
	var p: Dictionary = paleta_suelo(tipo).duplicate()
	if p_perfil.is_empty():
		return p
	var colores: Dictionary = p_perfil.get("colores", {})
	for clave in colores:
		p[clave] = _color(colores[clave])
	p["flora"] = float(p_perfil.get("flora", p["flora"]))
	p["lava_activity"] = float(p_perfil.get("lavaActivity", p["lava_activity"]))
	p["snow_line"] = float(p_perfil.get("snowLine", p["snow_line"]))
	p["water_roughness"] = float(p_perfil.get("waterRoughness", p["water_roughness"]))
	return p


func paleta() -> Dictionary:
	return paleta_de(planet_type, perfil)


# Niebla y calima de cada bioma (AmbientePlaneta.deriva_paleta). Vacio en
# los planetas hechos a mano. Se calcula una vez: lo pide el ambiente de la
# nave del jugador en cada actualizacion.
var _paleta_amb = null

static func paleta_ambiente_de(tipo: String, p_perfil: Dictionary) -> Dictionary:
	if p_perfil.is_empty():
		return {}
	return AMBIENTE.deriva_paleta(paleta_de(tipo, p_perfil), paleta_suelo(tipo), tipo == "volcanic",
		cielo_de(tipo, p_perfil)[0], colores_cielo(tipo)[0])


func paleta_ambiente() -> Dictionary:
	if _paleta_amb == null:
		_paleta_amb = paleta_ambiente_de(planet_type, perfil)
		if not _paleta_amb.is_empty():
			AMBIENTE.gira_comarcas(_paleta_amb, terrain_seed)
	return _paleta_amb


# [dia, atardecer] del cielo del planeta.
static func cielo_de(tipo: String, p_perfil: Dictionary) -> Array[Color]:
	var c = p_perfil.get("cielo")
	if c is Array and c.size() == 2:
		return [_color(c[0]), _color(c[1])] as Array[Color]
	return colores_cielo(tipo)


func cielo() -> Array[Color]:
	return cielo_de(planet_type, perfil)


# El aire del halo fisico (atmosphere.gdshader): espesor optico de Rayleigh
# al cenit, aerosoles y ozono. Un planeta generado lo trae en su receta
# (server/receta_planeta.js, `aire`); uno hecho a mano, el de su tipo -los
# valores centrales de la familia equivalente de la receta-. El COLOR no va
# aqui: sale de cielo().
const AIRE_TIPO := {
	"volcanic": {"espesor": 0.32, "aerosoles": 0.10, "ozono": 0.15},
	"canyon": {"espesor": 0.14, "aerosoles": 0.08, "ozono": 0.2},
	"gas": {"espesor": 0.35, "aerosoles": 0.035, "ozono": 0.0},
	"default": {"espesor": 0.22, "aerosoles": 0.02, "ozono": 1.0},
}


# Parametros del shader de atmosfera, listos para set_shader_parameter.
static func aire_de(tipo: String, p_perfil: Dictionary) -> Dictionary:
	var a = p_perfil.get("aire")
	if not (a is Dictionary):
		a = AIRE_TIPO.get(tipo, AIRE_TIPO["default"])
	var d: Dictionary = AIRE_TIPO.get(tipo, AIRE_TIPO["default"])
	return {
		"rayleigh_espesor": float(a.get("espesor", d["espesor"])),
		"aerosoles": float(a.get("aerosoles", d["aerosoles"])),
		"ozono": float(a.get("ozono", d["ozono"])),
	}


func aire() -> Dictionary:
	return aire_de(planet_type, perfil)


# El cielo FISICO de dentro (cielo_planeta.gdshaderinc, cp_cielo) lo usan el
# cielo, la bruma y el agua del terreno, las nubes, la vegetacion y los
# arboles lejanos: todos tienen que llevar el MISMO aire, o la bruma de una
# cresta deja de fundirse con el cielo de detras. SIN_CIELO_FISICO=1 vuelve
# al cielo pintado, para comparar.
func aplica_cielo_fisico(mat: ShaderMaterial) -> void:
	var a := aire()
	mat.set_shader_parameter("cp_fisico", OS.get_environment("SIN_CIELO_FISICO") != "1")
	mat.set_shader_parameter("cp_rayleigh", a["rayleigh_espesor"])
	mat.set_shader_parameter("cp_aerosoles", a["aerosoles"])
	mat.set_shader_parameter("cp_ozono", a["ozono"])


# La linea de nieve del shader. Todo lo que clasifica biomas fuera de el
# (ambiente, sonido, fauna) tiene que usar la MISMA, o el aire se vuelve
# blanco sobre una ladera que se ve marron. Antes se copiaba a mano como
# "0,80 si es volcanico, 0,70 si no", y en Kaisu (cañon, 1,3: nunca nieva)
# el ambiente clasificaba nieve donde el suelo era roca.
func linea_nieve() -> float:
	return float(paleta()["snow_line"])


# La capa de nubes: color, sombra, tinte del sol, densidad, ambiente y
# cobertura. La cobertura la leen tambien la sombra del terreno y
# CruceNubes: si difiriera, la sombra caeria donde no hay nube.
static func nubes_de(tipo: String, p_perfil: Dictionary) -> Dictionary:
	var n = p_perfil.get("nubes")
	if n is Dictionary:
		return {
			"color": _color(n["color"]), "sombra": _color(n["sombra"]), "sol": _color(n["sol"]),
			"densidad": float(n["densidad"]), "ambiente": float(n["ambiente"]),
			"cobertura": float(n["cobertura"]),
		}
	if tipo == "volcanic":
		# Mundo volcanico: cielo cargado de ceniza, no de vapor.
		return {
			"color": Color(0.58, 0.52, 0.48), "sombra": Color(0.20, 0.15, 0.14),
			"sol": Color(1.0, 0.80, 0.62), "densidad": 1.35, "ambiente": 0.45, "cobertura": 0.40,
		}
	return {
		"color": Color(1.0, 0.99, 0.97), "sombra": Color(0.42, 0.48, 0.60),
		"sol": Color(1.0, 0.95, 0.86), "densidad": 1.15, "ambiente": 0.62, "cobertura": 0.55,
	}


func nubes() -> Dictionary:
	return nubes_de(planet_type, perfil)


func es_gaseoso() -> bool:
	return planet_type == "gas" or PlanetTerrain.forma(terrain_seed) == PlanetTerrain.FORMA_GAS


# Radio de la capa de nubes de un gaseoso: el MISMO que el servidor toma por
# suelo (planet_terrain.js, forma 'gas', GAS_CAPA). La esfera se dibuja ahi:
# en el radio nominal quedaba un 2,25 % por debajo, y una nave se habria
# quedado flotando a ~300 m sobre las nubes que veia.
static func radio_gas(radio: float) -> float:
	return radio + PlanetTerrain.MIN_HEIGHT + PlanetTerrain.GAS_CAPA * PlanetTerrain.amplitud(radio)


# Bandas y tormentas de un gigante gaseoso (receta_planeta.js, recetaGas).
# Sin perfil -no deberia pasar: los gaseosos solo salen de una receta- se
# pinta un joviano por defecto en vez de un planeta en blanco.
const GAS_POR_DEFECTO := {
	"bandas": [[0.93, 0.88, 0.76], [0.84, 0.70, 0.52], [0.66, 0.46, 0.32], [0.48, 0.32, 0.24]],
	"tormenta": [0.78, 0.34, 0.22], "numBandas": 11, "turbulencia": 0.6, "tormentas": 2, "fase": 1.0,
}

static func gas_de(p_perfil: Dictionary) -> Dictionary:
	var g = p_perfil.get("gas")
	return g if g is Dictionary else GAS_POR_DEFECTO


static func aplica_gas(mat: ShaderMaterial, g: Dictionary, cielo_p: Array, radio: float) -> void:
	var bandas: Array = g["bandas"]
	for i in range(4):
		mat.set_shader_parameter("banda_%d" % i, _color(bandas[i]))
	mat.set_shader_parameter("tormenta_color", _color(g["tormenta"]))
	mat.set_shader_parameter("num_bandas", float(g["numBandas"]))
	mat.set_shader_parameter("turbulencia", float(g["turbulencia"]))
	mat.set_shader_parameter("tormentas", int(g["tormentas"]))
	mat.set_shader_parameter("fase", float(g["fase"]))
	mat.set_shader_parameter("atmo_color", cielo_p[0])
	mat.set_shader_parameter("planet_radius", radio)


func apply_gas_profile(mat: ShaderMaterial) -> void:
	aplica_gas(mat, gas_de(perfil), cielo(), planet_radius)
	var cam := get_viewport().get_camera_3d()
	if cam:
		var vh: float = maxf(1.0, float(get_viewport().get_visible_rect().size.y))
		mat.set_shader_parameter("pixel_scale", 2.0 * tan(deg_to_rad(cam.fov) * 0.5) / vh)


# Paleta y parametros segun el tipo de mundo. Dos planetas con la misma
# funcion de relieve pero distinta sustancia se leen como sitios distintos.
func apply_planet_profile(mat: ShaderMaterial) -> void:
	mat.set_shader_parameter("planet_radius", planet_radius)
	var cielo_p := cielo()
	mat.set_shader_parameter("atmo_color", cielo_p[0])
	mat.set_shader_parameter("sunset_color", cielo_p[1])
	aplica_cielo_fisico(mat)
	mat.set_shader_parameter("terrain_seed", terrain_seed)
	mat.set_shader_parameter("sea_level", sea_level)
	mat.set_shader_parameter("detail_strength", 1.0)
	OLAS_MAR.aplica(mat, terrain_seed, planet_radius)
	mat.set_shader_parameter("biomas_extra", 1.0 if biomas_extra else 0.0)
	BIOMAS_EXTRA.aplica(mat, terrain_seed)
	mat.set_shader_parameter("bioma_escala", 7000.0 / minf(maxf(planet_radius, 1.0), PlanetTerrain.RELIEVE_RADIO))

	var star := get_node_or_null("/root/Main/StarLight") as DirectionalLight3D
	if star:
		mat.set_shader_parameter("sun_direction", -star.global_transform.basis.z)

	var cam := get_viewport().get_camera_3d()
	if cam:
		var vh: float = maxf(1.0, float(get_viewport().get_visible_rect().size.y))
		mat.set_shader_parameter("pixel_scale",
			2.0 * tan(deg_to_rad(cam.fov) * 0.5) / vh)

	# --- Sombras de nubes ---
	# Los mismos numeros que recibe la capa que las dibuja, o la sombra
	# caeria donde no hay nube.
	var ruido_n = load("res://scripts/CloudNoise.gd")
	mat.set_shader_parameter("cloud_shape", ruido_n.shape_texture())
	mat.set_shader_parameter("cloud_shadow", 0.85)
	mat.set_shader_parameter("cloud_bottom", nubes_base())
	mat.set_shader_parameter("cloud_top", nubes_techo())
	mat.set_shader_parameter("cloud_shape_scale", 1500.0)
	mat.set_shader_parameter("cloud_seed", terrain_seed * 2.3)
	mat.set_shader_parameter("cloud_coverage", float(nubes()["cobertura"]))

	# --- Luces de ciudad ---
	# La MISMA lista que coloca las ciudades, no una copia: asi el
	# resplandor cae siempre donde esta el nucleo.
	var net_luz := get_node_or_null("/root/NetworkManager")
	var luces: Array[Plane] = []
	if net_luz:
		var lista_c: Array = net_luz.get_cities_for_planet(player_id)
		for c in lista_c:
			if not (c is Dictionary) or luces.size() >= 8:
				continue
			var dv := Vector3(float(c.get("nx", 0.0)), float(c.get("ny", 0.0)),
				float(c.get("nz", 0.0))).normalized()
			var radio: float = float(c.get("cityRadius", 300.0)) * 2.4
			luces.append(Plane(dv, radio))
	mat.set_shader_parameter("city_count", luces.size())
	if luces.size() > 0:
		mat.set_shader_parameter("city_lights", luces)

	var pal := paleta()
	for clave in pal:
		mat.set_shader_parameter(clave, pal[clave])


# Las capas del planeta se ajustaron para radio 7000. Para otro radio se
# escalan en proporcion, igual que el relieve (AMPLITUDE_RATIO y DOMAIN ya
# son relativos al radio): un planeta mayor es el mismo planeta ampliado.
func escala_planeta() -> float:
	return planet_radius / 7000.0


# La cota de una capa que en un planeta de 7000 esta a `cota_7000` del centro.
# Hasta 21 km es cota_7000 * escala_planeta(), lo de siempre. Por encima, el
# relieve deja de crecer (PlanetTerrain.amplitud) y las capas tambien: quedan a
# la misma altura sobre el radio que en Rens VI. Un planeta de 200 km tiene asi
# la atmosfera de 2,85 km de Rens VI, un 1,4 % del radio, como la Tierra.
func capa(cota_7000: float) -> float:
	var e := minf(escala_planeta(), PlanetTerrain.RELIEVE_RADIO / 7000.0)
	return planet_radius + (cota_7000 - 7000.0) * e

func nubes_base() -> float:
	return capa(7300.0)

func nubes_techo() -> float:
	return capa(7520.0)


func configure_as_planet() -> void:
	is_entity_configured = true
	_carga_perfil()
	
	if ship_mesh: ship_mesh.visible = false
	if wings_mesh: wings_mesh.visible = false
	if wing_tip_left: wing_tip_left.visible = false
	if wing_tip_right: wing_tip_right.visible = false
	if cockpit_mesh: cockpit_mesh.visible = false
	if cannon_left: cannon_left.visible = false
	if cannon_right: cannon_right.visible = false
	if thrust_light: thrust_light.visible = false
	if plume_left: plume_left.visible = false
	if plume_right: plume_right.visible = false
	if engine_particles: engine_particles.visible = false
	if generated_hull: generated_hull.visible = false
	if nomad_root: nomad_root.visible = false
	for _p in penachos: _p.visible = false

	var planet_container = Node3D.new()
	planet_container.name = "PlanetMesh"
	if visual_pivot: visual_pivot.add_child(planet_container)
	# Lo que los admins pongan en el planeta fuera de las ciudades (MapaEditado.gd).
	var me := get_node_or_null("/root/MapaEditado")
	if me != null and player_id != "":
		var pc: Node3D = planet_container
		var radio := planet_radius
		var contiene := func(p: Vector3) -> bool:
			return is_instance_valid(pc) and pc.global_position.distance_to(p) < radio * 1.4
		me.registra_marco.call_deferred("planeta", player_id, planet_container, 1, contiene, 3.2)

	# Esfera Planetaria Gigante (20x) con Shader Procedimental de Biomas y Montañas 3D
	var planet_mi = MeshInstance3D.new()
	var sphere = SphereMesh.new()
	var r_cuerpo: float = radio_gas(planet_radius) if es_gaseoso() else planet_radius
	sphere.radius = r_cuerpo
	sphere.height = r_cuerpo * 2.0
	sphere.radial_segments = 384
	sphere.rings = 192
	
	# Un gigante gaseoso no tiene suelo: ni relieve ni biomas, sus propias
	# bandas de nubes (planet_gas.gdshader). Sin capa de nubes aparte ni
	# parche de superficie, mas abajo.
	var gaseoso := es_gaseoso()
	var planet_shader = load("res://shaders/planet_gas.gdshader" if gaseoso else "res://shaders/planet_biomes.gdshader")
	if planet_shader:
		var mat = ShaderMaterial.new()
		mat.shader = planet_shader
		if gaseoso:
			apply_gas_profile(mat)
		else:
			apply_planet_profile(mat)
			mat.set_shader_parameter("apply_displacement", true)
			# Paso acorde a la celda de la esfera (~340 u): por debajo de eso
			# el gradiente muestrea detalle que la malla no tiene.
			mat.set_shader_parameter("normal_eps", 90.0 * escala_planeta())
			mat.set_shader_parameter("grain_scale", 260.0)
			# Celda de la esfera: 2*PI*R / radial_segments
			mat.set_shader_parameter("mesh_cell_size", TAU * planet_radius / 384.0)
		planet_mi.material_override = mat

	planet_mi.mesh = sphere
	# En un planeta grande la esfera lejana no proyecta sombra. Mide cientos de
	# km, y como emisor estira el rango de profundidad del mapa de sombras del
	# sol: la niebla volumetrica (volumetric_fog_process.glsl multiplica la
	# diferencia de profundidad por ese rango) se daba entera por sombreada a
	# menos de 400 m de la camara y se volvia negra, y con ella todo lo que
	# envuelve -ciudades, arboles, rocas-. Las sombras cercanas las da el parche.
	if planet_radius > 21000.0:
		planet_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	planet_container.add_child(planet_mi)

	# Bajo las nubes de un gaseoso: la niebla de dentro (GasInterior.gd). Se
	# puede bajar hasta el fondo de presion (server/gas.js).
	if gaseoso:
		var interior: Node3D = load("res://scripts/GasInterior.gd").new()
		interior.name = "GasInterior"
		planet_container.add_child(interior)
		interior.setup(r_cuerpo, gas_de(perfil).get("bandas", []))

	# --- Capa de nubes volumetricas ---
	#
	# La concha se coloca en el TECHO de la losa. No es una superficie
	# que se dibuje: solo sirve para que el fragmento se ejecute donde
	# la losa puede estar en pantalla; el shader marcha el rayo por
	# dentro y decide que hay.
	#
	# Ya no hace falta disolverla al acercarse, como con la version
	# plana: se puede volar a traves de ella.
	if not gaseoso:
		var NUBES_BASE := nubes_base()
		var NUBES_TECHO := nubes_techo()

		var cloud_mi = MeshInstance3D.new()
		cloud_mi.name = "Clouds"
		var cloud_sphere = SphereMesh.new()
		cloud_sphere.radius = NUBES_TECHO
		cloud_sphere.height = NUBES_TECHO * 2.0
		cloud_sphere.radial_segments = 64
		cloud_sphere.rings = 32
		cloud_mi.mesh = cloud_sphere
		cloud_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

		var cloud_mat = ShaderMaterial.new()
		cloud_mat.shader = load("res://shaders/planet_clouds_vol.gdshader")
		# Calidad alta (ver SsaoSegunSitio): los 48 pasos de antes; de serie, 20.
		# Y las opciones de video (F9), si se cambiaron.
		if OS.get_environment("CALIDAD_ALTA") == "1":
			cloud_mat.set_shader_parameter("steps", 48)
		elif OpcionesVideo.pasos_nubes != 20:
			cloud_mat.set_shader_parameter("steps", OpcionesVideo.pasos_nubes)
		var ruido_nubes = load("res://scripts/CloudNoise.gd")
		cloud_mat.set_shader_parameter("shape_noise", ruido_nubes.shape_texture())
		cloud_mat.set_shader_parameter("detail_noise", ruido_nubes.detail_texture())
		cloud_mat.set_shader_parameter("cloud_bottom", NUBES_BASE)
		cloud_mat.set_shader_parameter("cloud_top", NUBES_TECHO)
		cloud_mat.set_shader_parameter("seed_offset", terrain_seed * 2.3)
		var nb := nubes()
		cloud_mat.set_shader_parameter("cloud_color", nb["color"])
		cloud_mat.set_shader_parameter("shadow_color", nb["sombra"])
		cloud_mat.set_shader_parameter("sun_tint", nb["sol"])
		cloud_mat.set_shader_parameter("coverage", nb["cobertura"])
		cloud_mat.set_shader_parameter("density_scale", nb["densidad"])
		cloud_mat.set_shader_parameter("ambient_strength", nb["ambiente"])
		var star_c := get_node_or_null("/root/Main/StarLight") as DirectionalLight3D
		if star_c:
			cloud_mat.set_shader_parameter("sun_direction", -star_c.global_transform.basis.z)
		# El cielo del planeta: de el salen la luz y la bruma de las nubes.
		var cielo_n := cielo()
		cloud_mat.set_shader_parameter("atmo_color", cielo_n[0])
		cloud_mat.set_shader_parameter("sunset_color", cielo_n[1])
		aplica_cielo_fisico(cloud_mat)
		cloud_mat.set_shader_parameter("sea_radius",
			planet_radius + PlanetTerrain.MIN_HEIGHT + sea_level * PlanetTerrain.amplitud(planet_radius))
		# Siempre DESPUES de la atmosfera. Las dos conchas tienen el mismo
		# centro, asi que Godot (que ordena lo transparente por la distancia
		# del centro a la camara) las da por empatadas y el orden cambiaba
		# con solo girar la vista unos grados: cuando la atmosfera, que SUMA
		# luz, caia encima, lavaba las nubes hacia blanco y la misma nube
		# cambiaba de tono segun hacia donde se mirase. La bruma entre el ojo
		# y la nube ya la pone el propio shader de nubes.
		cloud_mat.render_priority = 1
		cloud_mi.material_override = cloud_mat
		planet_container.add_child(cloud_mi)

	# Teselacion fina bajo la nave para poder aterrizar sobre relieve real.
	var surface_script = load("res://scripts/PlanetSurface.gd")
	if surface_script and not gaseoso:
		var surf: Node3D = surface_script.new()
		surf.name = "PlanetSurface"
		planet_container.add_child(surf)
		surf.sea_level = sea_level
		surf.biomas_extra = biomas_extra
		surf.planet_owner = self
		surf.setup(planet_radius, terrain_seed)
		surf.far_sphere = planet_mi
		planet_surface = surf

	# Fauna: un puñado de bichos deambulando cerca de quien mira. Se
	# apoya en la MISMA paleta que ya leyo PlanetSurface del material del
	# terreno -asi el color de tierra tambien tiñe al bicho- en vez de
	# volver a leerla del material por su cuenta.
	var fauna_script = load("res://scripts/PlanetFauna.gd")
	if fauna_script and planet_surface:
		var fauna: Node3D = fauna_script.new()
		fauna.name = "PlanetFauna"
		planet_container.add_child(fauna)
		fauna.sea_level = sea_level
		fauna.linea_nieve = planet_surface._linea_nieve
		fauna._color_llano = planet_surface._col_llano
		fauna.setup(planet_radius, terrain_seed)
		planet_fauna = fauna

	# --- Ciudades ---
	# Llegan del servidor ya calculadas, con la cota exacta de su
	# cubierta: la plataforma que se dibuja y sobre la que se posa la
	# nave son la misma porque salen del mismo numero.
	var surface_data: Dictionary = {}
	var net := get_node_or_null("/root/NetworkManager")
	if net:
		surface_data = net.get_planet_surface_data(player_id)
	
	var city_list: Array = surface_data.get("cities", [])
	# El parche de terreno necesita saber donde estan: bajo cada ciudad
	# tiene que hundirse para dejarle hueco al hangar, que va enterrado
	# 34 unidades bajo la cubierta. Sin esto el relieve entra en la bahia.
	if planet_surface and planet_surface.has_method("set_ciudades"):
		planet_surface.set_ciudades(city_list)
	var puesto_list: Array = surface_data.get("puestos", [])
	if planet_surface and planet_surface.has_method("set_puestos"):
		# Las bases del desierto tambien vedan la vegetacion: su cubierta flota sobre el relieve.
		# Y las ruinas (server/ruinas.js): ni arboles ni rocas creciendo dentro de los silos o del casco.
		var vedas_ruinas: Array = []
		for poi in surface_data.get("pois", []):
			if poi is Dictionary and poi.get("plano") is Dictionary:
				vedas_ruinas.append({"nx": poi.get("nx", 0.0), "ny": poi.get("ny", 1.0), "nz": poi.get("nz", 0.0),
					"plataformaRadio": float((poi["plano"] as Dictionary).get("radio", 80)) * 0.8, "talud": 0.0})
		# Y las maravillas (server/maravillas.js): ni arboles ni rocas dentro del arco o de la geoda.
		for mv in surface_data.get("maravillas", []):
			if mv is Dictionary:
				vedas_ruinas.append({"nx": mv.get("nx", 0.0), "ny": mv.get("ny", 1.0), "nz": mv.get("nz", 0.0),
					"plataformaRadio": float(mv.get("radio", 200)) * 0.85, "talud": 0.0})
		planet_surface.set_puestos(puesto_list + (surface_data.get("bases", []) as Array) + vedas_ruinas)
	if city_list.size() > 0:
		var city_script = load("res://scripts/PlanetCity.gd")
		if city_script:
			var ciudades: Node3D = city_script.new()
			ciudades.name = "Ciudades"
			planet_container.add_child(ciudades)
			var estrella := get_node_or_null("/root/Main/StarLight") as DirectionalLight3D
			var dir_sol := -estrella.global_transform.basis.z if estrella else Vector3.ZERO
			# La semilla y el nivel del mar hacen falta porque la ciudad
			# ya no se apoya en una losa plana: cada edificio se coloca a
			# la cota que tenga el terreno debajo.
			ciudades.setup(planet_radius, surface_data, dir_sol,
				terrain_seed, sea_level)
			print("[Planeta] %s: %d ciudades, %d yacimientos y %d ruinas dibujados" % [
				ship_name,
				city_list.size(),
				(surface_data.get("deposits", []) as Array).size(),
				(surface_data.get("pois", []) as Array).size()
			])

	# --- Viviendas ---
	# Igual que las ciudades: llegan del servidor ya resueltas, con la
	# cota exacta de su cubierta. planet_housing es unico por planeta
	# instanciado (como planet_surface/planet_fauna), y se queda
	# escuchando housing_added para que una casa que se compra MIENTRAS
	# se esta jugando aparezca sin tener que recargar el planeta.
	var house_list: Array = surface_data.get("houses", [])
	var housing_script = load("res://scripts/PlanetHousing.gd")
	if housing_script:
		var viviendas: Node3D = housing_script.new()
		viviendas.name = "Viviendas"
		planet_container.add_child(viviendas)
		var estrella_h := get_node_or_null("/root/Main/StarLight") as DirectionalLight3D
		var dir_sol_h := -estrella_h.global_transform.basis.z if estrella_h else Vector3.ZERO
		viviendas.planet_id = player_id
		viviendas.setup(planet_radius, house_list, dir_sol_h)
		planet_housing = viviendas
		if net and not net.housing_added.is_connected(_on_housing_added):
			net.housing_added.connect(_on_housing_added)

	# --- Puestos de carga ---
	# Discretos como las ciudades: el servidor los manda resueltos, con su
	# marco local, su cubierta y el modelo de cada tipo.
	if puesto_list.size() > 0:
		var puestos: Node3D = load("res://scripts/PuestosCarga.gd").new()
		puestos.name = "PuestosCarga"
		planet_container.add_child(puestos)
		puestos.planet_id = player_id
		puestos.setup(planet_radius, puesto_list, terrain_seed, sea_level)
		planet_puestos = puestos

	# --- Bases del desierto ---
	# Solo en los aridos, y cambian (se mudan al limpiarlas): se escucha
	# bases_cambiadas para remontarlas sin recargar el planeta.
	var bases_list: Array = surface_data.get("bases", [])
	if bases_list.size() > 0:
		var bases: Node3D = load("res://scripts/BaseDesierto.gd").new()
		bases.name = "BasesDesierto"
		planet_container.add_child(bases)
		bases.planet_id = player_id
		bases.setup(planet_radius, bases_list, terrain_seed, sea_level)
		planet_bases = bases
	if net and not net.bases_cambiadas.is_connected(_on_bases_cambiadas):
		net.bases_cambiadas.connect(_on_bases_cambiadas)

	# --- Hitos: lo que hay entre punto y punto ---
	# Miles por planeta (server/hitos.js): se piden y montan solo los cercanos (HitosPlaneta.gd).
	if not gaseoso:
		var hitos: Node3D = load("res://scripts/HitosPlaneta.gd").new()
		hitos.name = "Hitos"
		hitos.planet_id = player_id
		hitos.planet_radius = planet_radius
		hitos.surface = planet_surface
		planet_container.add_child(hitos)
		planet_hitos = hitos
		# --- Caminos entre asentamientos y sus caravanas (server/caminos.js, caravanas.js) ---
		var caminos: Node3D = load("res://scripts/CaminosPlaneta.gd").new()
		caminos.name = "Caminos"
		caminos.planet_id = player_id
		caminos.planet_radius = planet_radius
		caminos.terrain_seed = terrain_seed
		caminos.sea_level = sea_level
		caminos.surface = planet_surface
		caminos.mats = [planet_mi.material_override]
		planet_container.add_child(caminos)
		planet_caminos = caminos
		var caravanas: Node3D = load("res://scripts/CaravanasPlaneta.gd").new()
		caravanas.name = "Caravanas"
		caravanas.planet_id = player_id
		caravanas.planet_radius = planet_radius
		caravanas.caminos = caminos
		caravanas.main = get_node_or_null("/root/Main")
		planet_container.add_child(caravanas)
		planet_caravanas = caravanas
		# --- Manadas de yermones: en casi todos los mundos, menos los volcanicos (ManadasPlaneta.gd) ---
		if planet_type != "volcanic":
			var manadas: Node3D = load("res://scripts/ManadasPlaneta.gd").new()
			manadas.name = "Manadas"
			manadas.surface = planet_surface
			manadas.nave = self
			manadas.color_suelo = planet_surface._col_llano
			manadas.setup(player_id, planet_radius, terrain_seed, sea_level, planet_surface._linea_nieve,
				city_list + puesto_list + bases_list + (surface_data.get("pois", []) as Array)
				+ (surface_data.get("maravillas", []) as Array))
			planet_container.add_child(manadas)
			planet_manadas = manadas
		# --- Cavadores de dunas: solo en los aridos y los cañones (CavadoresPlaneta.gd) ---
		var familia := str(perfil.get("familia", ""))
		if familia == "arido" or familia == "canon" or planet_type == "canyon":
			var cavadores: Node3D = load("res://scripts/CavadoresPlaneta.gd").new()
			cavadores.name = "Cavadores"
			cavadores.surface = planet_surface
			cavadores.nave = self
			cavadores.setup(player_id, planet_radius, terrain_seed, sea_level, planet_surface._linea_nieve,
				city_list + puesto_list + bases_list + (surface_data.get("pois", []) as Array))
			planet_container.add_child(cavadores)
			planet_cavadores = cavadores

	# --- Maravillas: arcos de roca, geodas de cristal... (server/maravillas.js) ---
	var maravillas_list: Array = surface_data.get("maravillas", [])
	if maravillas_list.size() > 0 and not gaseoso:
		var maravillas: Node3D = load("res://scripts/MaravillasPlaneta.gd").new()
		maravillas.name = "Maravillas"
		maravillas.planet_id = player_id
		maravillas.surface = planet_surface
		maravillas.setup(planet_radius, maravillas_list)
		planet_container.add_child(maravillas)
		planet_maravillas = maravillas

	# --- Cuevas con su tolmo y su cofre (server/cuevas.js) ---
	var cuevas_list: Array = surface_data.get("cuevas", [])
	if cuevas_list.size() > 0 and not gaseoso:
		var cuevas: Node3D = load("res://scripts/CuevasPlaneta.gd").new()
		cuevas.name = "Cuevas"
		cuevas.planet_id = player_id
		cuevas.surface = planet_surface
		cuevas.setup(planet_radius, cuevas_list)
		planet_container.add_child(cuevas)
		planet_cuevas = cuevas

	# --- Circuitos de carreras de speeders ---
	# Fijos (server/carreras_mundo.js): se montan por cercania y llevan su
	# propia HUD (CarreraHUD, una para todo el juego).
	var circuitos_list: Array = surface_data.get("circuitos", [])
	if circuitos_list.size() > 0:
		var circuitos: Node3D = load("res://scripts/CircuitoCarreras.gd").new()
		circuitos.name = "CircuitosCarreras"
		planet_container.add_child(circuitos)
		circuitos.planet_id = player_id
		circuitos.setup(planet_radius, circuitos_list, terrain_seed, sea_level, self)
		planet_circuitos = circuitos

	# Capa Atmosférica Externa (Dispersión Azul)
	var atmo_mi = MeshInstance3D.new()
	atmo_mi.name = "Atmosphere"
	var atmo_sphere = SphereMesh.new()
	# Un gaseoso lleva una concha FINA pegada a sus nubes: con la de un
	# planeta rocoso (un 13 % mas grande que el) el halo quedaba separado del
	# disco y el planeta parecia metido en una bola de cristal.
	var concha: float = radio_gas(planet_radius) * 1.035 if es_gaseoso() else capa(7950.0)
	var suelo_atmo: float = radio_gas(planet_radius) if es_gaseoso() else capa(7150.0)
	atmo_sphere.radius = concha
	atmo_sphere.height = concha * 2.0
	atmo_sphere.radial_segments = 64
	atmo_sphere.rings = 32
	
	# Dispersion por Fresnel: solo brilla en el limbo y se apaga al entrar
	# en la concha, en lugar de teñir la pantalla entera de forma uniforme.
	var atmo_mat = ShaderMaterial.new()
	atmo_mat.shader = load("res://shaders/atmosphere.gdshader")
	var cielo_a := cielo()
	atmo_mat.set_shader_parameter("atmo_color", cielo_a[0])
	atmo_mat.set_shader_parameter("sunset_color", cielo_a[1])
	aplica_cielo_fisico(atmo_mat)
	atmo_mat.set_shader_parameter("rim_power", 5.5)
	atmo_mat.set_shader_parameter("intensity", 1.15)
	# Dos densidades: 5.0 servia para tener cielo desde el suelo, pero
	# desde orbita teñia el disco entero de azul y tapaba los continentes.
	atmo_mat.set_shader_parameter("density", 1.15)
	atmo_mat.set_shader_parameter("density_inside", 4.0)
	atmo_mat.set_shader_parameter("sun_boost", 1.6)
	atmo_mat.set_shader_parameter("shell_radius", concha)
	atmo_mat.set_shader_parameter("surface_radius", suelo_atmo)
	var aire_a := aire()
	for clave in aire_a:
		atmo_mat.set_shader_parameter(clave, aire_a[clave])
	var star := get_node_or_null("/root/Main/StarLight") as DirectionalLight3D
	if star:
		atmo_mat.set_shader_parameter("sun_direction", -star.global_transform.basis.z)
	atmo_mi.mesh = atmo_sphere
	atmo_mi.material_override = atmo_mat
	_atmo_mat = atmo_mat
	_atmo_color_base = cielo_a[0]
	atmo_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	planet_container.add_child(atmo_mi)

# --- Vista de cabina ---
#
# Desde dentro, el anillo tactico y la reticula rodean la camara y
# ocupan la pantalla entera: estan dimensionados para verse DESDE FUERA.
# La burbuja de escudo, por lo mismo, envuelve al piloto.
var _en_cabina: bool = false
var _interior_cabina: MeshInstance3D = null
# Las pantallas del tablero. Solo existen para el jugador local.
var _avionica: Node3D = null

# Lo que leen los instrumentos de la cabina.
#
# Todo sale de datos que ya existen: lo que manda el servidor y la
# actitud que la nave ya dibuja. Los tres numeros que hay que calcular
# -cabeceo, alabeo y rumbo- son respecto a la VERTICAL LOCAL y al eje del
# planeta, no a los ejes del mundo: sobre una esfera, un horizonte
# artificial atado al +Y del mundo solo acierta en un punto, y el rumbo
# no significa nada.
# La placa de interruptores, sujeta al asiento (va al costado del
# reposabrazos): se mueve con el al acomodarlo con las flechas. Su sitio esta
# en coordenadas del .glb y el asiento puede estar ya desplazado: se cuelga
# respecto a su posicion de fabrica (PilotoSentado la guarda en "base").
# La monta la avionica del piloto, y en las naves AJENAS el piloto sentado:
# los demas tambien ven la placa y la mano que la pulsa.
func _monta_consola() -> void:
	if _consola != null and is_instance_valid(_consola):
		return
	_consola = CABINA.placa_consola()
	CABINA.asegura_palanca(nomad_root)
	var asiento := nomad_root.find_child("Asiento", true, false) as Node3D
	if asiento:
		var base: Transform3D = asiento.get_meta("base", asiento.transform)
		_consola.transform = base.affine_inverse() * _consola.transform
		asiento.add_child(_consola)
	else:
		nomad_root.add_child(_consola)


# El piloto sentado va a pulsar el boton con la mano (PilotoSentado.pulsa),
# sea con su tecla o con el raton. La accion no espera a la mano: es
# inmediata, como siempre; la mano llega en un cuarto de segundo y la
# tecla se hunde cuando la toca el dedo.
func _mano_al_boton(id: String) -> bool:
	if piloto_sentado == null or not is_instance_valid(piloto_sentado) or not piloto_sentado.visible:
		return false
	if _consola == null or not is_instance_valid(_consola):
		return false
	for b in _consola.find_children("Boton_*", "Node3D", false, false):
		if str(b.get_meta(CABINA.META_BOTON, "")) == id:
			var consola := _consola
			piloto_sentado.pulsa(b as Node3D, func(): CABINA.hunde([consola], id))
			return true
	return false


# Lo mismo en la copia de dentro (piloto_espejo), con su propia placa.
func _mano_al_boton_espejo(id: String) -> void:
	if piloto_espejo == null or not is_instance_valid(piloto_espejo) or not piloto_espejo.visible:
		return
	if consola_espejo == null or not is_instance_valid(consola_espejo):
		return
	for b in consola_espejo.find_children("Boton_*", "Node3D", false, false):
		if str(b.get_meta(CABINA.META_BOTON, "")) == id:
			var consola := consola_espejo
			piloto_espejo.pulsa(b as Node3D, func(): CABINA.hunde([consola], id))
			return


# ------------------------------------------------------------
#  LA PALANCA DE SALTO (MotorSalto.gd lleva el ritual)
# ------------------------------------------------------------

## El piloto tira de la palanca de salto; `al_subir` se llama cuando llega
## arriba. Sin piloto sentado a la vista (otra nave, vista sin cabina) no hay
## gesto: se llama enseguida. Los demas ven el gesto (c_pulsa).
func tira_palanca_salto(al_subir: Callable) -> void:
	var red := get_node_or_null("/root/NetworkManager")
	if piloto_sentado != null and is_instance_valid(piloto_sentado) and piloto_sentado.visible:
		piloto_sentado.tira_palanca(al_subir)
		if is_local_player and red:
			red.send_json({"type": "c_pulsa", "id": "palanca_salto"})
	elif al_subir.is_valid():
		al_subir.call()


## La palanca vuelve abajo (salto rechazado, cancelado o terminado).
func baja_palanca_salto() -> void:
	if piloto_sentado != null and is_instance_valid(piloto_sentado):
		piloto_sentado.baja_palanca()


## La palanca puesta sin gesto: 0 abajo, 1 arriba.
func pon_palanca_salto(t: float) -> void:
	if piloto_sentado != null and is_instance_valid(piloto_sentado):
		piloto_sentado.pon_palanca(t)


## La luz del cajetin de la palanca: "", "carga", "listo" o "salto".
func luz_palanca_salto(estado: String) -> void:
	_estado_salto = estado
	if es_freelancer and is_instance_valid(nomad_root):
		CABINA.luz_palanca(nomad_root.get_node_or_null("PalancaSalto") as Node3D, estado)


## Donde esta la empuñadura de la palanca de salto (mundo), o INF.
func punto_palanca_salto() -> Vector3:
	if not es_freelancer or not is_instance_valid(nomad_root):
		return Vector3.INF
	var p := nomad_root.get_node_or_null("PalancaSalto/Brazo") as Node3D
	if p == null:
		return Vector3.INF
	return p.global_transform * Vector3(0, CABINA.PALANCA_LARGO, 0)


# Un boton de la cabina. Aqui NO hay reglas nuevas: cada uno llama al
# mismo sitio al que llamaria su tecla, para que la avionica no pueda
# acabar permitiendo algo que el teclado no permite. Las reglas siguen
# viviendo en MainManager y, sobre todo, en el servidor.
func _avionica_pulsado(id: String) -> void:
	var red := get_node_or_null("/root/NetworkManager")
	var main := get_node_or_null("/root/Main")
	if red == null:
		return
	var fc = main.get("flight_controls") if main != null else null
	if id.begins_with("modo:"):
		if fc:
			fc.ordena("modo", id.substr(5))
		return
	if id.begins_with("ifcs:"):
		if fc:
			fc.ordena(id.substr(5))
		return
	if id.begins_with("limitador:"):
		if fc:
			fc.ordena("limitador", id.substr(10))
		return
	if id.begins_with("sel:"):
		if main != null and main.has_method("lock_target_by_id"):
			main.lock_target_by_id(id.substr(4))
		return
	if id.begins_with("ruta:"):
		if main != null and main.has_method("pon_ruta"):
			main.pon_ruta(id.substr(5))
		return
	if id.begins_with("ctl:"):
		accion_cabina(id.substr(4))
		return
	match id:
		"motores":
			accion_cabina("motores")
		"posar", "despegar":
			if main != null and main.has_method("toggle_landing"):
				main.toggle_landing()
		"abortar", "parar":
			red.send_stop()
		"soltar":
			red.send_unlock_target()
		"aproximar":
			if locked_target_id != "":
				red.send_approach(locked_target_id)
		"formacion":
			if locked_target_id != "" and main != null:
				main.formacion_con(locked_target_id)
		"warp":
			if locked_target_id != "":
				red.send_warp_to(locked_target_id)
		"minar":
			if locked_target_id != "":
				red.send_mine_asteroid(locked_target_id)
		"saltar":
			if locked_target_id != "":
				red.send_jump_gate(locked_target_id)
		"laser":
			if main != null and main.has_method("toggle_weapon"):
				main.toggle_weapon()
		"armas":
			if main != null and main.has_method("toggle_armamento"):
				main.toggle_armamento()
		"escanear":
			if main != null and main.has_method("activar_escaneo"):
				main.activar_escaneo()


# ------------------------------------------------------------
#  ESTADO DE LA CABINA: luces, puerta, rampa, avionica, motores
# ------------------------------------------------------------

const CABINA := preload("res://scripts/CabinaFreelancer.gd")

signal cabina_cambio(id: String)

# Lo que es solo de esta nave y de este jugador: las luces de cada zona,
# la puerta de la cabina y la avionica. La rampa y los motores los manda
# el servidor (los ven todos).
var cabina := {"avionica": true, "luces_cabina": true, "luces_trip": true, "luces_bodega": true,
	"puerta_cabina": false}
# El faro: a diferencia del resto de `cabina` (de cada piloto, nadie mas lo
# ve), lo decide el servidor para que otras naves vean si esta encendido.
var faro_on := false
# El visor del cristal de la cabina: "normal", "polarizado" (contra el sol,
# vision_polarizado.gdshader), "nocturna" o "termica" (vision_cristal.gdshader).
# Del piloto, como las luces: nadie mas lo ve.
const VISIONES := ["normal", "polarizado", "nocturna", "termica"]
# El numero de cada modo en vision_cristal.gdshader (`modo_de`, `modo_a`).
const VISION_SHADER := {"normal": 0, "nocturna": 1, "termica": 2, "polarizado": 3}
const VISION_BARRIDO := 0.45
var vision := "normal"
var _vision_de := "normal"
var _barrido := 1.0
var _cristal: MeshInstance3D = null
var _vision_mat: ShaderMaterial = null
var _polar_mat: ShaderMaterial = null
var _consola: Node3D = null
var _luces_cabina_modelo: Dictionary = {}
var _luz_cabina: OmniLight3D = null
# ALARMA GENERAL: casco por debajo de ALARMA_CASCO o perdida de
# sustentacion. La cabina late en rojo y suena la alarma (ShipAudio.alarma).
const ALARMA_CASCO := 30.0
var _luz_alarma: OmniLight3D = null
var _luz_pantallas: Node3D = null
var _faro: SpotLight3D = null
var _alarma := false
var _t_alarma := 0.0
# Alguien camina por el interior de ESTA nave y mira sus pantallas.
var avionica_a_pie := false
var disparando := false


# Todo lo que se puede encender o apagar, como lo ven los botones:
# id -> encendido.
# Las lentes de la tira de avisos (CabinaFreelancer.lentes_avisos) y lo
# que dice cada una. La de SISTEMAS mira las piezas del grafo de a bordo,
# que cambian poco: se cuenta dos veces por segundo.
var _lentes_avisos: Dictionary = {}
# Los relojes del racimo (CabinaFreelancer.agujas): fondo de escala.
const RELOJ_VEL_MAX := 300.0
const RELOJ_ALT_MAX := 3000.0
var _agujas: Dictionary = {}
var _tubo_racimo: ShaderMaterial = null
var _estado_salto := ""
var _averias := 0
var _t_averias := 0.0


## Lo que marcan los relojes del racimo (0..1). Tambien lo usa la copia de
## la cabina por la que se camina (HangarInterior).
func valores_relojes() -> Dictionary:
	return {
		"vel": absf(current_speed) / RELOJ_VEL_MAX,
		"alt": float(altitude) / RELOJ_ALT_MAX,
		"comb": (combustible / combustible_max) if combustible >= 0.0 and combustible_max > 0.0 else 1.0,
	}


## Lo que dice cada aviso de la tira (CabinaFreelancer.AVISO_*). Tambien lo
## usa la copia de la cabina por la que se camina (HangarInterior).
func avisos_cabina(delta: float) -> Dictionary:
	if not bool(cabina.get("avionica", true)):
		return {}
	const F := CABINA.AVISO_FIJO
	const L := CABINA.AVISO_LATE
	var e := {}
	var casco := hull_hp / maxf(max_hull_hp, 1.0)
	if casco < 0.3:
		e["casco"] = L if casco < 0.15 else F
	if shield_hp / maxf(max_shield_hp, 1.0) < 0.25:
		e["escudo"] = F
	if not motores_on:
		e["motor"] = F
	elif _motor_calentando > 0.0:
		e["motor"] = L
	_t_averias -= delta
	if _t_averias <= 0.0:
		_t_averias = 0.5
		_averias = _cuenta_averias()
	if _averias != 0:
		e["sistemas"] = L if _averias < 0 else F
	if stalling:
		e["perdida"] = L
	if tren_fuera:
		e["tren"] = F
	if can_land and not is_landed:
		e["posar"] = F
	if bool(ifcs_estado.get("crucero", false)):
		e["crucero"] = F
	if combustible >= 0.0 and combustible_max > 0.0:
		var c := combustible / combustible_max
		if c < 0.2:
			e["comb"] = L if c < 0.08 else F
	if cargo_capacity > 0.0 and cargo_used / cargo_capacity > 0.95:
		e["bodega"] = F
	if _nombre_objetivo() != "":
		e["objetivo"] = F
	match _estado_salto:
		"carga": e["salto"] = L
		"listo", "salto": e["salto"] = F
	return e


# Luz de combate: con las armas armadas (F5) la luz del techo pasa a un rojo
# bajo, como en los cazas: se ve el tablero sin deslumbrar y se sabe de un
# vistazo que el gatillo esta vivo. Se funde en medio segundo.
const LUZ_CABINA_NORMAL := Color(1.0, 0.92, 0.80)
const LUZ_CABINA_COMBATE := Color(1.0, 0.16, 0.10)
var _combate := 0.0


func _luz_de_combate(delta: float) -> void:
	if not is_instance_valid(_luz_cabina):
		return
	var main := get_node_or_null("/root/Main")
	var armadas := main != null and bool(main.get("armas_armadas"))
	_combate = move_toward(_combate, 1.0 if armadas else 0.0, delta * 2.0)
	_luz_cabina.light_color = LUZ_CABINA_NORMAL.lerp(LUZ_CABINA_COMBATE, _combate)
	_luz_cabina.light_energy = lerpf(0.55, 0.75, _combate)


# Piezas tocadas del grafo de sistemas: 0 ninguna, >0 dañadas, <0 alguna
# destrozada o sin servicio.
func _cuenta_averias() -> int:
	var est = _sistemas_de_main("sistemas_estado")
	if not (est is Dictionary):
		return 0
	var n := 0
	var grave := false
	var piezas = (est as Dictionary).get("piezas", {})
	if not (piezas is Dictionary):
		return 0
	for pid in piezas:
		var p = piezas[pid]
		if not (p is Dictionary):
			continue
		if (p.has("salud") and float(p["salud"]) <= 0.0) or int(p.get("op", 1)) == 0:
			grave = true
		elif p.has("salud") and float(p["salud"]) < 0.999:
			n += 1
	return -1 if grave else n


func estado_cabina() -> Dictionary:
	var e := cabina.duplicate()
	e["motores"] = motores_on
	e["rampa"] = not rampa_cerrada
	e["faro"] = faro_on
	e["vision"] = vision != "normal"
	e["desempanar"] = salpicadura != null and salpicadura.has_method("desempanando") and salpicadura.desempanando()
	return e


# Todo lo de la cabina apagado, sin sonidos: la nave sale asi del almacen del hangar.
func _apaga_cabina() -> void:
	for k in ["avionica", "luces_cabina", "luces_trip", "luces_bodega"]:
		cabina[k] = false
	cabina["puerta_cabina"] = false
	_aplica_cabina()
	for k in cabina:
		cabina_cambio.emit(k)


# Encendidos y ya calientes: para MainManager, antes de despegar.
func motores_listos() -> bool:
	return motores_on and _motor_calentando <= 0.0


# Un interruptor, venga de donde venga (placa fisica, pantalla o tecla).
# Aqui NO hay reglas nuevas: la rampa y los motores los decide el servidor.
func accion_cabina(id: String) -> void:
	var red := get_node_or_null("/root/NetworkManager")
	# Los demas ven el gesto: el servidor lo reenvia (piloto_visible.js).
	if _mano_al_boton(id) and is_local_player and red:
		red.send_json({"type": "c_pulsa", "id": id})
	match id:
		"motores":
			# Apagar solo posada: en vuelo seria quedarse tirado.
			if motores_on and not is_landed:
				_aviso_cabina("Los motores solo se apagan con la nave posada")
			elif red:
				red.send_engines(not motores_on)
				_sonido_switch(not motores_on)
		"rampa":
			if rampa_cerrada and not is_landed:
				_aviso_cabina("La rampa solo se abre con la nave posada")
			elif red:
				red.send_json({"type": "c_rampa", "cerrada": not rampa_cerrada})
				# Se ve ya, sin esperar al servidor: el siguiente world_state
				# lo corrige si no lo acepta.
				rampa_cerrada = not rampa_cerrada
				_actualiza_rampa()
				_sonido_compuerta(not rampa_cerrada)
		"faro":
			# Sin reglas: es solo una luz, y va al servidor para que otras
			# naves tambien la vean encendida (no es como avionica/luces,
			# que son de cada piloto y nadie mas ve).
			if red:
				red.send_faro(not faro_on)
			faro_on = not faro_on
			_aplica_faro()
			_sonido_switch(faro_on)
		"desempanar":
			# Pulsador: calienta el cristal unos segundos (no es un
			# interruptor que se quede puesto). Local, como el visor.
			if salpicadura and salpicadura.has_method("desempana"):
				salpicadura.desempana()
			_sonido_switch(true)
			var main_d := get_node_or_null("/root/Main")
			if main_d and main_d.has_method("avisa"):
				main_d.avisa("Desempañando el cristal")
		"vision":
			_vision_de = vision
			vision = VISIONES[(VISIONES.find(vision) + 1) % VISIONES.size()]
			_barrido = 0.0
			_sonido_switch(vision != "normal")
			var main := get_node_or_null("/root/Main")
			if main and main.has_method("avisa"):
				main.avisa({"normal": "Visor: normal", "polarizado": "Visor: polarizado",
					"nocturna": "Visor: visión nocturna",
					"termica": "Visor: térmico"}[vision])
		"avionica", "luces_cabina", "luces_trip", "luces_bodega", "puerta_cabina":
			cabina[id] = not bool(cabina.get(id, true))
			_aplica_cabina()
			if id == "puerta_cabina":
				_sonido_puerta(bool(cabina[id]))
			else:
				_sonido_switch(bool(cabina[id]))
			if id == "avionica" and cabina[id]:
				# Las pantallas arrancan con su barra de carga (MFDLienzo,
				# ARRANQUE): un sonido aparte del clic del interruptor.
				var audio := get_node_or_null("/root/Main/ShipAudio")
				if audio and audio.has_method("arranque_pantallas"):
					audio.arranque_pantallas()
	cabina_cambio.emit(id)


func _actualiza_alarma(delta: float) -> void:
	var quiero := hull_hp > 0.0 and (hull_hp < Ajustes.f("nave_alarma_casco", ALARMA_CASCO) or stalling) and not guardada
	if quiero != _alarma:
		_alarma = quiero
		_t_alarma = 0.0
		var audio := get_node_or_null("/root/Main/ShipAudio")
		if audio and audio.has_method("alarma"):
			audio.alarma(quiero)
		if quiero:
			_aviso_cabina("CASCO CRÍTICO" if hull_hp < Ajustes.f("nave_alarma_casco", ALARMA_CASCO) else "PÉRDIDA DE SUSTENTACIÓN")
	if not is_instance_valid(_luz_alarma):
		return
	_luz_alarma.visible = _alarma
	if _alarma:
		_t_alarma += delta
		# Late al ritmo de la alarma (0,5 s), fuerte al principio de cada ciclo.
		var f := fmod(_t_alarma, 0.5) / 0.5
		_luz_alarma.light_energy = 2.4 * pow(1.0 - f, 2.0)


func _exit_tree() -> void:
	if _asiento_tarea != -1:
		WorkerThreadPool.wait_for_task_completion(_asiento_tarea)
		_asiento_tarea = -1
	if avatar_a_pie and is_instance_valid(avatar_a_pie) and avatar_a_pie.get_parent() != self:
		avatar_a_pie.queue_free()
	if speeder_remoto and is_instance_valid(speeder_remoto):
		speeder_remoto.queue_free()
	if is_local_player and _alarma:
		var audio := get_node_or_null("/root/Main/ShipAudio")
		if audio and audio.has_method("alarma"):
			audio.alarma(false)


# El interruptor que se acaba de tocar, encendido o apagado: la
# grabacion que le corresponde (ver ShipAudio.enciende/apaga).
func _sonido_switch(on: bool) -> void:
	var audio := get_node_or_null("/root/Main/ShipAudio")
	if audio == null:
		return
	if on and audio.has_method("enciende"):
		audio.enciende()
	elif not on and audio.has_method("apaga"):
		audio.apaga()


# La puerta de la cabina, abriendose o cerrandose: no es un interruptor,
# es una puerta (ver ShipAudio.abre_puerta/cierra_puerta).
func _sonido_puerta(abierta: bool) -> void:
	var audio := get_node_or_null("/root/Main/ShipAudio")
	if audio == null:
		return
	if abierta and audio.has_method("abre_puerta"):
		audio.abre_puerta()
	elif not abierta and audio.has_method("cierra_puerta"):
		audio.cierra_puerta()


# La rampa, la compuerta trasera de verdad: su propio sonido de esclusa
# (ver ShipAudio.abre_compuerta/cierra_compuerta).
func _sonido_compuerta(abierta: bool) -> void:
	var audio := get_node_or_null("/root/Main/ShipAudio")
	if audio == null:
		return
	if abierta and audio.has_method("abre_compuerta"):
		audio.abre_compuerta()
	elif not abierta and audio.has_method("cierra_compuerta"):
		audio.cierra_compuerta()


func _aviso_cabina(t: String) -> void:
	var main := get_node_or_null("/root/Main")
	if main and main.has_method("avisa"):
		main.avisa("⚠ " + t)


# Luces de la cabina de la nave que vuela (la que se ve sentado).
func _aplica_cabina() -> void:
	if not _luces_cabina_modelo.is_empty():
		CABINA.pon_luces(_luces_cabina_modelo, cabina)
	if is_instance_valid(_luz_cabina):
		_luz_cabina.visible = bool(cabina.get("luces_cabina", true))
	if is_instance_valid(_luz_pantallas):
		_luz_pantallas.visible = bool(cabina.get("avionica", true))
	if _tubo_racimo != null:
		_tubo_racimo.set_shader_parameter("encendida", 1.0 if bool(cabina.get("avionica", true)) else 0.0)
	var audio := get_node_or_null("/root/Main/ShipAudio")
	if audio and audio.has_method("pon_avionica"):
		audio.pon_avionica(bool(cabina.get("avionica", true)))


# El faro: A DIFERENCIA de _aplica_cabina(), esto corre para CUALQUIER
# Freelancer (la propia y las de los demas), asi que no toca nada que sea
# solo del piloto local (luces interiores, sonido de la avionica).
func _aplica_faro() -> void:
	if is_instance_valid(_faro):
		_faro.visible = faro_on


# El visor: el cristal de la cabina cambia de material solo mientras se
# mira por el (sentado a los mandos). Fuera, la nave lleva su vidrio de
# siempre, y el modo elegido se recuerda para la proxima vez.
func _actualiza_vision(delta: float) -> void:
	if not es_freelancer or not is_instance_valid(nomad_root):
		return
	if _cristal == null:
		_cristal = nomad_root.find_child("Freelancer_Cristales", true, false) as MeshInstance3D
		if _cristal == null:
			return
	_barrido = minf(_barrido + delta / VISION_BARRIDO, 1.0)
	var activa := _en_cabina and (vision != "normal" or _barrido < 1.0)
	if not activa:
		if _cristal.get_surface_override_material(0) != null:
			_cristal.set_surface_override_material(0, null)
		return
	var sol := get_node_or_null("/root/Main/StarLight") as DirectionalLight3D
	# El polarizado filtra lo que hay detras (multiplica) en vez de rehacer
	# la imagen: se usa siempre que el otro lado del barrido sea normal o
	# polarizado. Solo entre polarizado y nocturna barre vision_cristal.
	var otro := _vision_de if _barrido < 1.0 else vision
	if vision in ["normal", "polarizado"] and otro in ["normal", "polarizado"]:
		if _polar_mat == null:
			_polar_mat = ShaderMaterial.new()
			_polar_mat.shader = load("res://shaders/vision_polarizado.gdshader")
		if _cristal.get_surface_override_material(0) != _polar_mat:
			_cristal.set_surface_override_material(0, _polar_mat)
		_polar_mat.set_shader_parameter("sol", sol.global_transform.basis.z if sol else Vector3.ZERO)
		_polar_mat.set_shader_parameter("en_atmosfera", 1.0 if is_in_atmosphere else 0.0)
		_polar_mat.set_shader_parameter("barrido", _barrido)
		_polar_mat.set_shader_parameter("entrando", 1.0 if vision == "polarizado" else 0.0)
		return
	if _vision_mat == null:
		_vision_mat = ShaderMaterial.new()
		_vision_mat.shader = load("res://shaders/vision_cristal.gdshader")
	if _cristal.get_surface_override_material(0) != _vision_mat:
		_cristal.set_surface_override_material(0, _vision_mat)
	_vision_mat.set_shader_parameter("modo_de", VISION_SHADER[_vision_de])
	_vision_mat.set_shader_parameter("modo_a", VISION_SHADER[vision])
	_vision_mat.set_shader_parameter("barrido", _barrido)
	# Las vetas de los yacimientos, que en termica se ven calientes.
	var det_v = get_node_or_null("/root/Main/DetectorYacimientos")
	var vt: Dictionary = det_v.vetas_termica() if det_v else {}
	_vision_mat.set_shader_parameter("planeta_centro", vt.get("centro", Vector3.ZERO))
	_vision_mat.set_shader_parameter("vetas", vt.get("vetas", [Vector4.ZERO, Vector4.ZERO, Vector4.ZERO, Vector4.ZERO]))
	var arriba := arriba_servidor.normalized() if arriba_servidor.length_squared() > 0.5 \
		else global_transform.basis.y
	_vision_mat.set_shader_parameter("arriba", arriba)
	# El cielo en nocturna: dentro de la atmosfera la textura de pantalla no
	# la trae (ver el shader), asi que se pone su brillo a mano: el del aire
	# de noche, y saturado de dia. En el espacio, las estrellas de verdad.
	# La ganancia del tubo baja de dia, como su control de brillo automatico.
	var cielo := -1.0
	var ganancia := 20.0
	if is_in_atmosphere:
		var dia := 0.0
		if sol:
			dia = clampf(arriba.dot(sol.global_transform.basis.z) * 4.0 + 0.3, 0.0, 1.0)
		cielo = lerpf(0.22, 4.0, dia)
		ganancia = lerpf(60.0, 2.5, dia)
	_vision_mat.set_shader_parameter("cielo_nv", cielo)
	_vision_mat.set_shader_parameter("ganancia_nv", ganancia)


# Las pantallas se dibujan si alguien las mira: sentado a los mandos o
# caminando dentro.
func _avionica_viva() -> bool:
	return _avionica != null and (_en_cabina or avionica_a_pie)


# Para HangarInterior: monta la avionica si aun no existe, la enciende y
# pone copias de sus cristales bajo `malla` (la raiz del .glb de la copia
# del interior que se ve).
func avionica_para_interior(malla: Node3D) -> Node:
	if not es_freelancer or not is_local_player or malla == null:
		return null
	if _interior_cabina == null:
		_interior_cabina = _construye_interior_cabina()
		if _interior_cabina:
			_interior_cabina.visible = _en_cabina
	if _avionica == null:
		return null
	_avionica.espejo(malla)
	avionica_a_pie = true
	_avionica.enciende(true)
	_avionica.puntero_externo = true
	return _avionica


func suelta_avionica_interior() -> void:
	avionica_a_pie = false
	if _avionica != null:
		_avionica.puntero_externo = false
		_avionica._limpia_espejos()
		_avionica.enciende(_en_cabina)


func _tipo_objetivo() -> String:
	if locked_target_id == "":
		return ""
	var main := get_node_or_null("/root/Main")
	if main == null:
		return ""
	var n = main.active_ships.get(locked_target_id)
	if n == null or not is_instance_valid(n):
		return ""
	return str(n.get("entity_type"))


# Lo que solo enseñan las pantallas de la Freelancer (MFDLienzo): lo que
# antes estaba en los paneles del HUD.
func _datos_extra_mfd(d: Dictionary) -> void:
	var t: Dictionary = prediccion.t if prediccion.activa and not prediccion.t.is_empty() else ifcs_estado
	d["g"] = Vector3(float(t.get("gAde", 0.0)), float(t.get("gLat", 0.0)), float(t.get("gVer", 0.0))).length()
	d["disparando"] = disparando
	d["armado"] = armado
	var main := get_node_or_null("/root/Main")
	if main != null:
		d["lista_contactos"] = main.get("contactos") if main.get("contactos") != null else []
		d["destinos"] = main.get("destinos") if main.get("destinos") != null else []
		d["ruta"] = str(main.get("ruta_id")) if main.get("ruta_id") != null else ""
		d["registro"] = main.get("registro") if main.get("registro") != null else []
		var fijan: Array = []
		var fs = main.get("fijando_sobre_mi")
		if fs is Dictionary:
			for fid in fs:
				var n = main.active_ships.get(fid)
				fijan.append(str(n.ship_name) if n != null and is_instance_valid(n) else str(fid))
		d["te_fijan"] = fijan
		var seg = main.get("seguimiento_contratos")
		d["contratos"] = seg.lineas() if seg != null and seg.has_method("lineas") else []
		d["eventos"] = main.get("eventos_cabina") if main.get("eventos_cabina") != null else []
		var ahora := Time.get_ticks_msec()
		d["escaner_recarga"] = maxf(0.0, (float(main.get("escaneo_disponible_ms")) - ahora) / 1000.0)
		d["escaneando"] = ahora < int(main.get("escaneo_hasta_ms"))
	var red := get_node_or_null("/root/NetworkManager")
	if red != null:
		d["cajas"] = red.cajas_en_mi_bodega()
		d["peso"] = red.kg_en_mi_bodega()
		d["peso_max"] = red.peso_max_bodega(ship_model)


func _sistemas_de_main(que: String) -> Dictionary:
	var main := get_node_or_null("/root/Main")
	if main == null:
		return {}
	var v = main.get(que)
	return v if v is Dictionary else {}


func _datos_avionica() -> Dictionary:
	var d := {
		"velocidad": current_speed,
		"altura": float(altitude),
		"casco": hull_hp,
		"escudo": shield_hp,
		"blindaje": armor_hp,
		"capacitor": cap_energy,
		"bodega": cargo_hold,
		"usado": cargo_used,
		"capacidad": cargo_capacity,
		"creditos": credits,
		"sitio": Idioma.traduce(current_biome) if current_biome != "" else ship_name,
		"objetivo": _nombre_objetivo(),
		"distancia": _distancia_objetivo(),
		"posada": is_landed,
		# Para la pagina CAMARA (la ventral): tren fuera y lo que baja (m/s).
		"tren": tren_fuera,
		"vvert": _vel_radial,
		"subiendo": taking_off,
		"posando": landing_mode,
		"puede_posar": can_land,
		"en_atmosfera": is_in_atmosphere,
		"perdida": stalling,
		"calor": calor_casco,
		"motores": motores_on,
		# Progreso del calentamiento: 0 recien encendidos, 1 listos para
		# despegar (ver MOTOR_CALENTAMIENTO). Con los motores apagados no
		# hay nada que enseñar.
		"motores_progreso": (1.0 - _motor_calentando / Ajustes.f("motores_calentamiento", MOTOR_CALENTAMIENTO)) if motores_on else 0.0,
		"motores_listos": motores_on and _motor_calentando <= 0.0,
		# Los sistemas de a bordo (server/sistemas_nave/): el estado resuelto y
		# el plano, para la pagina CUADRO de la MFD de sistemas.
		"sistemas": _sistemas_de_main("sistemas_estado"),
		"sistemas_plano": _sistemas_de_main("sistemas_plano"),
		"cabeceo": 0.0,
		"alabeo": 0.0,
		"rumbo": 0.0,
		# El sistema de vuelo, para las pantallas y los botones de la cabina:
		# la configuracion y la telemetria que manda el servidor (modo,
		# limitador, acoplado, G-safe, crucero, nivelar, reserva de
		# postcombustion, fuerza G, estres, empuje por eje...). Las ordenes
		# se dan con MainManager.flight_controls.ordena(orden, valor).
		"ifcs": ifcs_estado,
		"avionica": bool(cabina.get("avionica", true)),
		"luces_cabina": bool(cabina.get("luces_cabina", true)),
		"luces_trip": bool(cabina.get("luces_trip", true)),
		"luces_bodega": bool(cabina.get("luces_bodega", true)),
		"puerta_cabina": bool(cabina.get("puerta_cabina", false)),
		"faro": faro_on,
		"vision": vision,
		"desempanando": salpicadura != null and salpicadura.has_method("desempanando") and salpicadura.desempanando(),
		"rampa_cerrada": rampa_cerrada,
		"nave": ship_name,
		"hora": Time.get_time_string_from_system().substr(0, 5),
		"objetivo_id": locked_target_id,
		"objetivo_tipo": _tipo_objetivo(),
		# El SONAR de pesca (MFDLienzo): la red, su estado y los bancos cerca.
		"red": red_pesca,
		"pesca": pesca,
		"amarizada": amarizada,
		"sonar": _bancos_sonar(),
		# La pagina GAS (MFDLienzo): profundidad, sifon y presion.
		"gas_prof": gas_prof,
		"gas_estado": gas_estado,
		"prof_segura": prof_segura,
		"sifon": sifon,
		"carga": cargo_hold,
		"combustible": combustible,
		"combustible_max": combustible_max,
		"repostando": repostando,
	}
	if es_freelancer:
		_datos_extra_mfd(d)

	if visual_pivot == null or arriba_servidor.length_squared() < 0.5:
		return d

	var arriba := arriba_servidor.normalized()
	var base := visual_pivot.global_transform.basis
	var morro := base.z.normalized()
	var arriba_nave := base.y.normalized()

	d["cabeceo"] = rad_to_deg(asin(clampf(morro.dot(arriba), -1.0, 1.0)))

	# Alabeo: cuanto se ha girado la vertical de la NAVE respecto a la
	# local, alrededor del morro.
	var ref := arriba - morro * arriba.dot(morro)
	if ref.length_squared() > 0.000001:
		ref = ref.normalized()
		var lado := morro.cross(ref)
		d["alabeo"] = rad_to_deg(atan2(arriba_nave.dot(lado), arriba_nave.dot(ref)))

	d["contactos"] = _contactos_radar(arriba, morro)
	d["rango"] = Ajustes.f("radar_alcance", RADAR_RANGO)

	# Rumbo respecto al NORTE del planeta, que es su eje de rotacion
	# proyectado sobre el plano del suelo. Encima del polo ese vector se
	# anula y el rumbo deja de existir: se deja el anterior en vez de
	# inventar uno.
	var planeta := _busca_planeta()
	if planeta != null:
		var polo := planeta.global_transform.basis.y.normalized()
		var norte := polo - arriba * polo.dot(arriba)
		if norte.length_squared() > 0.000001:
			norte = norte.normalized()
			var este := norte.cross(arriba)
			var m := morro - arriba * morro.dot(arriba)
			if m.length_squared() > 0.000001:
				d["rumbo"] = fmod(rad_to_deg(atan2(m.dot(este), m.dot(norte))) + 360.0, 360.0)
	return d


# Los cardumenes para el sonar (Cardumenes.en_sonar), solo de la nave propia.
func _bancos_sonar() -> Array:
	if not is_local_player:
		return []
	var main := get_node_or_null("/root/Main")
	var c = main.get("cardumenes") if main else null
	return c.en_sonar if c != null and is_instance_valid(c) else []


# Lo que ve el radar de la cabina: todo lo que hay alrededor, en el
# PLANO DEL SUELO y con el morro hacia arriba de la pantalla.
#
# El orden del producto vectorial no es indiferente y no es evidente: es
# el mismo que ya se midio para el radar del HUD -morro.cross(arriba) cae
# a la DERECHA de la pantalla-. Con el orden cambiado el radar sale en
# espejo y manda al piloto al lado contrario, que es peor que no tener
# radar.
func _contactos_radar(arriba: Vector3, morro_3d: Vector3) -> Array:
	var salida: Array = []
	var main := get_node_or_null("/root/Main")
	if main == null:
		return salida

	var plano := morro_3d - arriba * morro_3d.dot(arriba)
	if plano.length_squared() < 0.000001:
		# Subiendo o bajando en vertical pura el rumbo no existe: se coge
		# una tangente cualquiera para que el radar no parpadee.
		var semilla := Vector3.UP if absf(arriba.y) < 0.9 else Vector3.RIGHT
		plano = semilla - arriba * semilla.dot(arriba)
	plano = plano.normalized()
	var derecha := plano.cross(arriba).normalized()

	for id in main.active_ships:
		if id == player_id:
			continue
		var n = main.active_ships[id]
		if n == null or not is_instance_valid(n):
			continue
		var tipo := str(n.get("entity_type"))
		# El planeta no es un contacto: es el suelo.
		if tipo == "planet":
			continue
		var v: Vector3 = n.global_position - global_position
		var vh: Vector3 = v - arriba * v.dot(arriba)
		var dist: float = vh.length()
		if dist > Ajustes.f("radar_alcance", RADAR_RANGO) * 2.0:
			continue
		salida.append({
			"x": vh.dot(derecha) / Ajustes.f("radar_alcance", RADAR_RANGO),
			"y": vh.dot(plano) / Ajustes.f("radar_alcance", RADAR_RANGO),
			"tipo": tipo,
			"sel": id == locked_target_id,
			# Por encima o por debajo, que un plano no dice: es lo que
			# separa "lo tengo delante" de "lo tengo mil unidades abajo".
			"alto": v.dot(arriba),
		})

	# Los YACIMIENTOS, solo muy cerca (DetectorYacimientos.RADAR_DESDE): hay
	# que buscarlos, el radar solo confirma el ultimo tramo.
	var det = main.get("detector_yacimientos")
	if det != null and is_local_player:
		for y in det.en_radar:
			var vy: Vector3 = (y["pos"] as Vector3) - global_position
			var vhy: Vector3 = vy - arriba * vy.dot(arriba)
			salida.append({
				"x": vhy.dot(derecha) / Ajustes.f("radar_alcance", RADAR_RANGO),
				"y": vhy.dot(plano) / Ajustes.f("radar_alcance", RADAR_RANGO),
				"tipo": "yacimiento",
				"sel": false,
				"alto": 0.0,
			})

	# Las SEÑALES de los hitos (Senales.gd): donde el radar cree que estan.
	var sen = main.get("senales")
	if sen != null and is_local_player:
		for s in sen.en_radar:
			var vs: Vector3 = (s["pos"] as Vector3) - global_position
			var vhs: Vector3 = vs - arriba * vs.dot(arriba)
			salida.append({
				"x": vhs.dot(derecha) / Ajustes.f("radar_alcance", RADAR_RANGO),
				"y": vhs.dot(plano) / Ajustes.f("radar_alcance", RADAR_RANGO),
				"tipo": "senal",
				"sel": false,
				"alto": 0.0,
			})

	# Las CARAVANAS de los caminos (CaravanasPlaneta.gd).
	if is_local_player:
		for cp in get_tree().get_nodes_in_group("caravanas_planeta"):
			for cv in cp.en_radar:
				var vc: Vector3 = (cv["pos"] as Vector3) - global_position
				var vhc: Vector3 = vc - arriba * vc.dot(arriba)
				salida.append({
					"x": vhc.dot(derecha) / Ajustes.f("radar_alcance", RADAR_RANGO),
					"y": vhc.dot(plano) / Ajustes.f("radar_alcance", RADAR_RANGO),
					"tipo": "caravana",
					"sel": false,
					"alto": 0.0,
				})

	# Y los EVENTOS abiertos, que es a donde hay que ir ahora mismo.
	#
	# Aunque caigan fuera de alcance -un cinturon esta a decenas de
	# kilometros y el radar llega a nueve- se marcan igual en el borde: la
	# direccion es justo lo que falta para poder ir, y sin esto la noticia
	# habla de algo que no aparece en ninguna pantalla.
	var red_ev := get_node_or_null("/root/NetworkManager")
	if red_ev != null and red_ev.has_method("eventos_abiertos"):
		for e in red_ev.eventos_abiertos():
			var p_ev := Vector3(float(e.get("x", 0.0)), float(e.get("y", 0.0)),
				float(e.get("z", 0.0)))
			var ve: Vector3 = p_ev - global_position
			var vhe: Vector3 = ve - arriba * ve.dot(arriba)
			salida.append({
				"x": vhe.dot(derecha) / Ajustes.f("radar_alcance", RADAR_RANGO),
				"y": vhe.dot(plano) / Ajustes.f("radar_alcance", RADAR_RANGO),
				"tipo": "evento",
				"sel": false,
				"alto": ve.dot(arriba),
			})

	# Y las ciudades del planeta, que son a donde se va.
	var red := get_node_or_null("/root/NetworkManager")
	var planeta := _busca_planeta()
	if red != null and planeta != null and red.has_method("get_cities_for_planet"):
		# Con get() y no por propiedad: el nodo de planeta puede no
		# traerla -los bancos usan planetas de mentira- y por propiedad
		# eso es un error de script por fotograma.
		for c in red.get_cities_for_planet(str(planeta.get("player_id"))):
			if not (c is Dictionary):
				continue
			var dir := Vector3(float(c.get("nx", 0.0)), float(c.get("ny", 0.0)),
				float(c.get("nz", 0.0))).normalized()
			var p: Vector3 = planeta.global_position + dir * float(c.get("deckRadius", 7000.0))
			var v2: Vector3 = p - global_position
			var vh2: Vector3 = v2 - arriba * v2.dot(arriba)
			if vh2.length() > Ajustes.f("radar_alcance", RADAR_RANGO) * 2.0:
				continue
			salida.append({
				"x": vh2.dot(derecha) / Ajustes.f("radar_alcance", RADAR_RANGO),
				"y": vh2.dot(plano) / Ajustes.f("radar_alcance", RADAR_RANGO),
				"tipo": "ciudad",
				"sel": false,
				"alto": v2.dot(arriba),
			})
	return salida


func _nombre_objetivo() -> String:
	if locked_target_id == "":
		return ""
	var main := get_node_or_null("/root/Main")
	if main == null:
		return ""
	var n = main.active_ships.get(locked_target_id)
	if n == null or not is_instance_valid(n):
		return ""
	return str(n.ship_name)


func _distancia_objetivo() -> float:
	if locked_target_id == "":
		return 0.0
	var main := get_node_or_null("/root/Main")
	if main == null:
		return 0.0
	var n = main.active_ships.get(locked_target_id)
	if n == null or not is_instance_valid(n):
		return 0.0
	return global_position.distance_to(n.global_position)


func set_cockpit_view(activa: bool) -> void:
	_en_cabina = activa

	# El interior se construye la primera vez que hace falta: la mayoria
	# de las naves en pantalla son de otros jugadores y no lo necesitan.
	if activa and _interior_cabina == null and is_local_player:
		_interior_cabina = _construye_interior_cabina()
	if _interior_cabina:
		_interior_cabina.visible = activa
	if _avionica:
		_avionica.enciende(activa)

	if target_reticle and activa:
		target_reticle.visible = false
	# El escudo solo se ve mientras encaja un golpe (ver trigger_shield_hit).
	if shield_bubble:
		shield_bubble.visible = false
	_escudo_visible(false)
	if name_label:
		name_label.visible = not activa


# El interior se ancla al OJO DEL PILOTO, no al origen de la nave: la
# geometria esta medida respecto a ese punto, asi que mover la camara
# mueve la cabina con ella y no hay dos sitios que cuadrar.
func _construye_interior_cabina() -> MeshInstance3D:
	var guion = load("res://scripts/CockpitInterior.gd")
	if guion == null or visual_pivot == null:
		return null

	var mi := MeshInstance3D.new()
	mi.name = "InteriorCabina"
	# La Freelancer trae su propia cabina modelada (asientos, consolas,
	# cupula): la de mentira quedaria flotando dentro. Solo se quedan las
	# pantallas de la avionica, que son las que dan los datos de vuelo.
	if not es_freelancer:
		mi.mesh = guion.build()
		var mats: Array = guion.materials()
		for i in range(mi.mesh.get_surface_count()):
			mi.set_surface_override_material(i, mats[mini(i, mats.size() - 1)])
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Se dibuja siempre, aunque la caja envolvente quede detras de la
	# camara por estar esta dentro de la propia malla.
	mi.extra_cull_margin = 8.0

	# El ojo lo define la camara, y su valor por defecto vive alli: la
	# cabina se construye ALREDEDOR de ese punto, asi que tenerlo escrito
	# tambien aqui garantiza que un dia se muevan por separado y el
	# interior se quede flotando detras del piloto.
	var camara := get_viewport().get_camera_3d()
	var ojo: Vector3 = load("res://scripts/CameraOrbit.gd").OJO_POR_DEFECTO
	if ojo_cabina != Vector3.INF:
		ojo = ojo_cabina
	elif camara and "cockpit_offset" in camara:
		ojo = camara.cockpit_offset
	mi.position = ojo

	# Las pantallas del tablero. Van en un nodo aparte y no en la malla
	# porque cada una lleva su propia textura, que se redibuja sola.
	var av = load("res://scripts/Avionica.gd").new()
	av.name = "Avionica"
	if es_freelancer and is_instance_valid(nomad_root):
		# La Freelancer: sobre las pantallas DEL MODELO, en alta definicion,
		# y con la consola de interruptores entre los asientos.
		nomad_root.add_child(av)
		av.monta(CABINA.sitios_pantallas())
		_monta_consola()
		av.placas = [_consola]
		# La camara ventral, para la pagina CAMARA de la MFD del piloto:
		# bajar centrado. Cuelga del casco y se va con el.
		var ventral = CAMARA_ATERRIZAJE.new()
		nomad_root.add_child(ventral)
		ventral.monta(nomad_root)
	else:
		mi.add_child(av)
		av.monta(guion.pantallas())
	av.pulsado.connect(_avionica_pulsado)
	_avionica = av

	visual_pivot.add_child(mi)
	return mi


func set_target_locked(is_locked: bool) -> void:
	if target_reticle:
		target_reticle.visible = is_locked and not _en_cabina

# Guarda la posicion recibida al final de la cola.
func _registra_instantanea(pos: Vector3) -> void:
	var ahora: float = float(Time.get_ticks_msec()) / 1000.0

	if not _snap_iniciado:
		_snap_prev_pos = pos
		_snap_next_pos = pos
		_snap_iniciado = true
		_snap_u = 1.0
		_snap_t_ultimo = ahora
		global_position = pos
		return

	# Salto grande: curvatura o cambio de sistema. Interpolar eso
	# arrastraria la nave por medio mapa a la vista del jugador.
	if pos.distance_to(_snap_next_pos) > SNAPSHOT_TELEPORT:
		_snap_cola.clear()
		_snap_prev_pos = pos
		_snap_next_pos = pos
		_snap_u = 1.0
		_snap_t_ultimo = ahora
		global_position = pos
		return

	var medido: float = clampf(ahora - _snap_t_ultimo, 0.02, 0.5)
	_snap_span = lerpf(_snap_span, medido, 0.2)
	_snap_t_ultimo = ahora

	_snap_cola.append(pos)
	# Si la cola se desborda es que el cliente no da abasto: se tira lo
	# viejo antes que acumular retraso indefinido.
	while _snap_cola.size() > SNAPSHOT_COLA_MAX:
		_snap_cola.pop_front()


func update_server_state(data: Dictionary) -> void:
	target_position = Vector3(data.get("x", 0.0), data.get("y", 0.0), data.get("z", 0.0))
	_registra_instantanea(target_position)
	target_rot_y = data.get("rotY", 0.0)
	target_rot_x = data.get("rotX", 0.0)
	is_warping_state = data.get("isWarping", false)
	
	var raw_ent_type = data.get("entityType", "ship")
	entity_type = str(raw_ent_type) if raw_ent_type != null else "ship"

	# La CLASE de nave puede llegar tarde: el primer world_state de la
	# conexion puede ganarle a la autenticacion (que es la que carga
	# shipModel de la ficha), asi que setup() -que solo corre UNA VEZ, al
	# crear la nave- puede fijarla en "scout" aunque el servidor ya sepa
	# que es un crucero. Sin esto, cualquier nave que perdiera esa
	# carrera se quedaba en "scout" toda la sesion sin importar cuantas
	# veces se reconectase -no es solo "comprar en plena partida no se
	# ve", es "a veces ni reconectando". Aqui se corrige apenas el
	# servidor manda el dato correcto, tan pronto como llegue.
	# No basta con cambiar modelo_nave y la escala: el casco ya esta
	# montado, y un crucero que perdio la carrera volaba por fuera la
	# Freelancer del explorador con el interior de crucero. cambia_clase()
	# lo desmonta y lo vuelve a montar; se llama mas abajo, con el estado
	# de este paquete ya leido, para dejar el tren tal como esta.
	var raw_ship_model = data.get("shipModel", null)
	var clase_nueva := str(raw_ship_model) if raw_ship_model != null else ""

	if data.has("combustible") and data["combustible"] != null:
		combustible = float(data["combustible"])
		combustible_max = maxf(1.0, float(data.get("combustibleMax", 100.0)))
	repostando = str(data.get("repostando", "")) if data.get("repostando") != null else ""
	sin_boost = bool(data.get("sinBoost", false))
	amarizada = bool(data.get("amarizada", false))
	red_pesca = bool(data.get("red", false))
	pesca = str(data.get("pesca", "")) if data.get("pesca") != null else ""
	gas_prof = float(data.get("gasProf", 0.0)) if data.get("gasProf") != null else 0.0
	gas_estado = str(data.get("gasEstado", "")) if data.get("gasEstado") != null else ""
	if data.get("profSegura") != null:
		prof_segura = float(data["profSegura"])
	sifon = bool(data.get("sifon", false))

	var raw_ore_type = data.get("oreType", "")
	ore_type = str(raw_ore_type) if raw_ore_type != null else ""
	
	var raw_ore_amt = data.get("oreAmount", 0)
	ore_amount = int(raw_ore_amt) if raw_ore_amt != null else 0
	
	var raw_max_ore = data.get("maxOre", 500)
	max_ore = int(raw_max_ore) if raw_max_ore != null else 500
	
	# Debe leerse antes de configurar: el relieve depende de la semilla.
	var raw_seed = data.get("terrainSeed", 0.0)
	terrain_seed = float(raw_seed) if raw_seed != null else 0.0
	var raw_ptype = data.get("planetType", "")
	if raw_ptype != null and str(raw_ptype) != "":
		planet_type = str(raw_ptype)
	var raw_sea = data.get("seaLevel", null)
	if raw_sea != null:
		sea_level = float(raw_sea)
	var raw_bx = data.get("biomasExtra", null)
	if raw_bx != null:
		biomas_extra = bool(raw_bx)
	var raw_radius = data.get("radius", 0.0)
	if raw_radius != null and float(raw_radius) > 0.0:
		planet_radius = float(raw_radius)

	if not is_entity_configured:
		if entity_type == "asteroid":
			configure_as_asteroid()
		elif entity_type == "stargate":
			configure_as_stargate()
		elif entity_type == "planet":
			configure_as_planet()
		elif entity_type == "station":
			configure_as_station()
		elif entity_type == "estacion_abandonada":
			configure_as_estacion_abandonada()
		elif entity_type == "contenedor":
			configure_as_contenedor()
		elif entity_type == "pasajero":
			# Alguien de visita en otra nave: no es una nave, es solo su avatar
			# (hermano de este nodo, ver _actualiza_avatar_a_pie). Lo demas no
			# se dibuja: estaria en el origen del mundo, donde no hay nada.
			_oculta_partes_de_nave()
			visible = false
			is_entity_configured = true
		elif entity_type == "ship":
			is_entity_configured = true
	
	is_in_atmosphere = data.get("isInAtmosphere", false)
	is_landed = data.get("isLanded", false)
	is_parked = data.get("isParked", false)
	# Subiendo en el ascensor del hangar. Sigue POSADA mientras dura: es
	# la plataforma la que la lleva. Lo unico que cambia es que el hangar
	# manda el ascensor arriba en vez de abajo.
	taking_off = data.get("takingOff", false)
	can_land = data.get("canLand", false)
	manual_flight = data.get("manualFlight", false)
	en_formacion = str(data.get("formacionId", "")) != ""
	target_rot_z = float(data.get("rotZ", 0.0))
	# Vector arriba de la nave, tal cual lo lleva el servidor. Con el, la
	# actitud se conserva tambien fuera de la atmosfera; con los angulos
	# de Euler no, porque alli rotZ vale siempre cero.
	var v_up := Vector3(
		float(data.get("upX", 0.0)),
		float(data.get("upY", 1.0)),
		float(data.get("upZ", 0.0)))
	if v_up.length_squared() > 0.5:
		arriba_servidor = v_up.normalized()
	landing_mode = data.get("landingMode", false)
	var raw_ground = data.get("groundElevation", 0)
	ground_elevation = int(raw_ground) if raw_ground != null else 0
	var raw_biome = data.get("currentBiome", "")
	current_biome = str(raw_biome) if raw_biome != null else ""
	var raw_alt = data.get("altitude", 0)
	altitude = int(raw_alt) if raw_alt != null else 0
	town_city_id = str(data.get("townCityId", ""))
	landed_city_id = str(data.get("landedCityId", ""))
	landed_puesto_id = str(data.get("landedPuestoId", ""))
	var fase_nueva := str(data.get("hangarFase", ""))
	if is_local_player and fase_nueva == "pedida_baja" and hangar_fase != "pedida_baja":
		# Pedida en el terminal: sale del almacen FRIA. Los motores y el faro los apaga el servidor
		# (Motores.apagaTodo); la avionica y las luces interiores son de aqui.
		_apaga_cabina()
	hangar_fase = fase_nueva
	hangar_t0 = float(data.get("hangarT0", 0.0))
	# Otra nave con la palanca de salto arriba (server/juego/salto.js).
	if not is_local_player:
		var salta := bool(data.get("saltando", false))
		if salta and _saltando_t < 0.0:
			_saltando_t = 0.0
		elif not salta and _saltando_t >= 0.0:
			_saltando_t = -1.0
			_pinta_salto_ajeno()
	guardada = bool(data.get("guardada", false))
	if guardada and not _oculta_por_hangar:
		_oculta_por_hangar = true
		visible = false
	elif not guardada and _oculta_por_hangar:
		_oculta_por_hangar = false
		visible = not _oculta_por_bahia
	cambia_clase(clase_nueva)
	_pintura_servidor = str(data.get("pintura", "")) if data.get("pintura") != null else ""
	var mat_nueva := str(data.get("matricula", "")) if data.get("matricula") != null else ""
	if mat_nueva != matricula:
		matricula = mat_nueva
		if es_freelancer and is_instance_valid(nomad_root):
			PinturaNave.pon_matricula(nomad_root, matricula)
	_aplica_pintura()
	# El tren se saca solo, con el estado que ya manda el servidor: no
	# hace falta una tecla ni un mensaje nuevo.
	actualiza_tren()

	is_on_foot = bool(data.get("isOnFoot", false))
	rampa_cerrada = bool(data.get("rampaCerrada", false))
	_actualiza_avatar_a_pie(data)
	_actualiza_speeder_remoto(data)
	_actualiza_piloto_sentado(data)
	_actualiza_rampa()
	_actualiza_colision_casco()
	
	current_speed = data.get("speed", 0.0)
	var raw_ifcs = data.get("ifcs", null)
	ifcs_estado = raw_ifcs if raw_ifcs is Dictionary else {}
	if is_local_player:
		_actualiza_prediccion(data)

	shield_hp = data.get("shield", 100.0)
	max_shield_hp = maxf(1.0, float(data.get("maxShield", 100.0)))
	max_armor_hp = maxf(1.0, float(data.get("maxArmor", 100.0)))
	max_hull_hp = maxf(1.0, float(data.get("maxHull", 100.0)))
	armor_hp = data.get("armor", 100.0)
	hull_hp = data.get("hull", 100.0)
	cap_energy = data.get("capacitor", 100.0)

	# Lo que leen las pantallas de la cabina. Se guarda aqui y no se le
	# pide a MainManager porque el estado llega ENTERO a esta funcion:
	# ir a buscarlo a otro sitio seria copiar la misma informacion por
	# dos caminos, que es como se acaba con dos verdades distintas.
	var raw_bodega = data.get("cargoHold", {})
	cargo_hold = raw_bodega if raw_bodega is Dictionary else {}
	cargo_used = float(data.get("cargoUsed", 0.0))
	cargo_capacity = float(data.get("cargoCapacity", 0.0))
	credits = float(data.get("credits", 0.0))
	stalling = bool(data.get("stalling", false))
	var motores_nuevo := bool(data.get("enginesOn", true))
	if motores_nuevo and not motores_on:
		# Se acaban de encender: 5 segundos de calentamiento antes de que
		# la pantalla los de por optimos para despegar.
		_motor_calentando = Ajustes.f("motores_calentamiento", MOTOR_CALENTAMIENTO)
	elif not motores_nuevo:
		_motor_calentando = 0.0
	motores_on = motores_nuevo
	var faro_nuevo := bool(data.get("faro", false))
	if faro_nuevo != faro_on:
		faro_on = faro_nuevo
		_aplica_faro()
	disparando = bool(data.get("isFiringWeapon", false))
	armado = bool(data.get("armado", false))
	var torretas_nave := TorretasNave.de(self)
	if torretas_nave != null:
		torretas_nave.actualiza(data)
	var raw_tor = data.get("torretas", null)
	torretas_estado = raw_tor if raw_tor is Dictionary else {}
	locked_target_id = str(data.get("lockedTargetId", ""))
	
	if name_label:
		if entity_type == "asteroid":
			name_label.text = ship_name + tr("\n[Mineral: ") + str(ore_amount) + " / " + str(max_ore) + tr(" u]")
			name_label.modulate = Color(0.9, 0.8, 0.3)
		elif entity_type == "stargate":
			name_label.text = ship_name
			name_label.modulate = Color(0.3, 0.9, 1.0)
		elif entity_type == "planet":
			name_label.text = ship_name + tr("\n[Planeta Multibioma | Volcánico • Glacial • Desértico • Montaña]")
			name_label.modulate = Color(0.2, 0.8, 1.0)
		elif entity_type == "estacion_abandonada":
			name_label.text = ship_name + tr("\n[Detén la nave cerca y pulsa H para acoplarte]")
			name_label.modulate = Color(1.0, 0.55, 0.35)
		elif entity_type == "contenedor":
			name_label.text = ship_name + tr("\n[Acércate (80 m) y pulsa BOTÍN en la vista general]")
			name_label.modulate = Color(1.0, 0.72, 0.25)
		else:
			name_label.text = ship_name + "\n[" + str(int(current_speed)) + tr(" m/s | E: ") + str(int(shield_hp)) + tr("% A: ") + str(int(armor_hp)) + tr("% H: ") + str(int(hull_hp)) + "%]"

func _update_surface_patch(delta: float) -> void:
	if planet_surface == null:
		return

	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return

	# El parche vive en el espacio local del planeta, que es donde
	# PlanetTerrain define las alturas.
	var viewer_local: Vector3 = planet_surface.to_local(cam.global_position)
	# La vista cenital de la casa (ColocarCasa.gd) mira desde decenas de metros:
	# con el parche centrado en esa camara, las celdas pasarian de 3 a 14 m y el
	# allanado ni se veria. Fija el foco a ras de suelo, bajo la camara.
	var foco = planet_surface.get("foco_forzado")
	if foco is Vector3:
		viewer_local = planet_surface.to_local(foco)
	var u0 := Time.get_ticks_usec()
	planet_surface.update_for_viewer(viewer_local)
	var u1 := Time.get_ticks_usec()
	if planet_fauna:
		planet_fauna.update_for_viewer(viewer_local, delta)
	# Para los bancos (fps_sitio_real): el coste de este planeta en el fotograma.
	planet_surface.perfil_ultimo["total"] = (u1 - u0) / 1000.0
	planet_surface.perfil_ultimo["fauna"] = (Time.get_ticks_usec() - u1) / 1000.0


func trigger_shield_hit() -> void:
	shield_flash_timer = 0.35
	if _escudo_del_casco():
		_escudo_visible(true)
		if shield_bubble:
			shield_bubble.visible = false
	elif shield_bubble:
		shield_bubble.visible = true


## Monta (si hace falta) la piel de escudo sobre el casco que haya ahora.
## Devuelve false si no hay casco del que copiar la forma: entonces se
## queda la burbuja esferica de siempre.
func _escudo_del_casco() -> bool:
	if not _escudo_piel.is_empty() and is_instance_valid(_escudo_piel[0]):
		return true
	_escudo_piel.clear()
	var raices: Array = [nomad_root, generated_hull]
	if visual_pivot:
		raices.append(visual_pivot.get_node_or_null("BlenderShipMesh"))
	if _escudo_mat == null:
		_escudo_mat = ShaderMaterial.new()
		_escudo_mat.shader = load("res://shaders/shield_casco.gdshader")
	# La piel crece con la nave: 0,35 m en una de caza, mas en la Freelancer.
	_escudo_mat.set_shader_parameter("grosor", 0.8 if es_freelancer else 0.35)
	_escudo_mat.set_shader_parameter("celda", 2.0 if es_freelancer else 0.9)
	for r in raices:
		if r != null and is_instance_valid(r):
			_escudo_recoge(r)
	return not _escudo_piel.is_empty()


func _escudo_recoge(n: Node) -> void:
	# Lo de dentro y lo que brilla por su cuenta no da forma al escudo.
	if n == _interior_cabina or (n is MeshInstance3D and n in penachos):
		return
	var sc = n.get_script()
	if sc != null and str(sc.resource_path).ends_with("LucesNavegacion.gd"):
		return
	var mi := n as MeshInstance3D
	var piel: MeshInstance3D = null
	if mi != null and mi.mesh != null and mi.visible and mi.name != "PielEscudo":
		var caja := mi.get_aabb()
		var esc := mi.global_basis.get_scale()
		if (caja.size * esc).length() >= ESCUDO_PIEZA_MIN:
			piel = MeshInstance3D.new()
			piel.name = "PielEscudo"
			piel.mesh = mi.mesh
			if mi.skin:
				piel.skin = mi.skin
				piel.skeleton = NodePath("../" + str(mi.skeleton))
			piel.material_override = _escudo_mat
			piel.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			piel.visible = false
			_escudo_piel.append(piel)
	for h in n.get_children():
		_escudo_recoge(h)
	# Se cuelga despues de recorrer los hijos, para no visitarla a ella.
	if piel:
		mi.add_child(piel)


func _escudo_visible(si: bool) -> void:
	for p in _escudo_piel:
		if is_instance_valid(p):
			p.visible = si

func fire_laser_at(target_global_pos: Vector3) -> void:
	laser_active_timer = 0.35
	var origin_left = cannon_left.global_position if cannon_left else global_position
	var origin_right = cannon_right.global_position if cannon_right else global_position
	
	position_beam_assembly(beam_left_root, muzzle_light_left, origin_left, target_global_pos)
	position_beam_assembly(beam_right_root, muzzle_light_right, origin_right, target_global_pos)

	if impact_light:
		impact_light.global_position = target_global_pos
		impact_light.light_color = Color(0.3, 0.8, 1.0) if is_local_player else Color(1.0, 0.3, 0.1)
		impact_light.light_energy = 12.0
		impact_light.visible = true

func fire_mining_laser_at(target_global_pos: Vector3) -> void:
	mining_beam_timer = 0.4
	var origin = cannon_left.global_position if cannon_left else global_position
	position_beam_assembly(mining_beam_root, null, origin, target_global_pos)

func position_beam_assembly(root: Node3D, light: OmniLight3D, from_pos: Vector3, to_pos: Vector3) -> void:
	root.visible = true
	var dir_vec = to_pos - from_pos
	var len = dir_vec.length()
	
	if len <= 0.001:
		root.visible = false
		return

	var forward = dir_vec / len
	var up_ref = Vector3.UP if abs(forward.y) < 0.99 else Vector3.RIGHT
	var right = forward.cross(up_ref).normalized()
	var up = right.cross(forward).normalized()
	
	var basis = Basis(right, forward * len, up)
	var midpoint = (from_pos + to_pos) * 0.5
	
	root.top_level = true
	root.global_transform = Transform3D(basis, midpoint)

	if light:
		light.top_level = true
		light.global_position = from_pos
		light.light_energy = 14.0

# ------------------------------------------------------------
#  OTRA NAVE SALTA: se estira hacia el morro, se enciende en azul y, al
#  cambiar de sistema, el servidor la quita (se va en un destello).
# ------------------------------------------------------------
var _saltando_t := -1.0
var _luz_salto_ajena: OmniLight3D = null
var _escala_antes_salto := Vector3.ZERO
const SALTO_AJENO_ESTIRA := 5.0

func _pinta_salto_ajeno() -> void:
	if not is_instance_valid(visual_pivot):
		return
	var k := clampf(_saltando_t / 2.2, 0.0, 1.0) if _saltando_t >= 0.0 else 0.0
	# La escala del modelo (cada nave la suya): se estira sobre ella.
	if k > 0.0 and _escala_antes_salto == Vector3.ZERO:
		_escala_antes_salto = visual_pivot.scale
	if _escala_antes_salto == Vector3.ZERO:
		return
	# Estirada a lo largo del morro (+Z de la nave), cada vez mas.
	visual_pivot.scale = _escala_antes_salto * Vector3(1.0 - 0.25 * k, 1.0 - 0.25 * k, 1.0 + SALTO_AJENO_ESTIRA * pow(k, 3.0))
	if k <= 0.0:
		visual_pivot.scale = _escala_antes_salto
		_escala_antes_salto = Vector3.ZERO
	if k > 0.0 and _luz_salto_ajena == null:
		_luz_salto_ajena = OmniLight3D.new()
		_luz_salto_ajena.light_color = Color(0.5, 0.7, 1.0)
		_luz_salto_ajena.omni_range = 60.0
		add_child(_luz_salto_ajena)
	if _luz_salto_ajena:
		_luz_salto_ajena.light_energy = 6.0 * pow(k, 2.0)
		if k <= 0.0:
			_luz_salto_ajena.queue_free()
			_luz_salto_ajena = null


func _process(delta: float) -> void:
	anim_time += delta
	if _saltando_t >= 0.0:
		_saltando_t += delta
		_pinta_salto_ajeno()
	if is_local_player:
		_actualiza_alarma(delta)
		_actualiza_vision(delta)
		if piloto_sentado != null and is_instance_valid(piloto_sentado) and piloto_sentado.visible:
			piloto_sentado.primera_persona = _en_cabina
			piloto_sentado.mandos(_mandos_locales())
			# Con la camara en sus ojos, el tronco la sigue (asiento, rueda,
			# inercia de la cabeza).
			var cam := get_viewport().get_camera_3d()
			var en_ojos: bool = _en_cabina and cam != null
			# El asiento acomodado con las flechas: CameraOrbit lo guarda en
			# ejes de la nave (y arriba, z al morro); el .glb va girado media
			# vuelta (morro a -Z).
			var acomodo = cam.get("_asiento") if cam != null else null
			if acomodo is Vector3:
				piloto_sentado.ajuste = Vector3(0.0, acomodo.y, -acomodo.z)
			_publica_cabina(cam, acomodo, en_ojos, delta)
			piloto_sentado.ojo = Vector3.INF
			piloto_sentado.mirada = Vector3.ZERO
			if en_ojos:
				piloto_sentado.ojo = piloto_sentado.to_local(cam.global_position)
				var hacia: Vector3 = piloto_sentado.global_transform.basis.inverse() * -cam.global_transform.basis.z
				piloto_sentado.mirada = hacia.normalized()
	if _motor_calentando > 0.0:
		_motor_calentando = maxf(0.0, _motor_calentando - delta)
		# El monitor llega al 100 %: hasta este aviso el servidor no deja
		# despegar (ni con [L] ni dando gas). Ver motores.js.
		if _motor_calentando <= 0.0 and is_local_player:
			var red := get_node_or_null("/root/NetworkManager")
			if red:
				red.send_json({"type": "c_motores_listos"})
	# Tambien aqui y no solo al llegar datos: is_landed lo toca mas gente
	# (la prediccion, el aterrizaje local).
	_actualiza_colision_casco()
	if _carga_vista == null:
		_actualiza_carga_vista()

	if lluvia:
		actualiza_lluvia()
	if ambiente:
		actualiza_ambiente(delta)
	if not is_local_player and entity_type == "ship":
		_actualiza_efectos_remotos(delta)
	# Las pantallas de la cabina, solo mientras se mira por ellas: son
	# tres viewports que se redibujan cada fotograma.
	if _avionica_viva():
		_avionica.actualiza(_datos_avionica())
	if _consola != null:
		CABINA.actualiza([_consola], estado_cabina(), delta)
	if not _lentes_avisos.is_empty():
		CABINA.pon_avisos(_lentes_avisos, avisos_cabina(delta), Time.get_ticks_msec() / 1000.0)
	_luz_de_combate(delta)
	if not _agujas.is_empty():
		CABINA.pon_agujas(_agujas, valores_relojes(), delta)

	_actualiza_calor(delta)
	
	# La nave propia en vuelo manual se VUELA aqui (PrediccionVuelo.gd): el
	# mando responde en el mismo fotograma. El resto, interpolado.
	var predicha := _prediccion_activa()
	if predicha:
		prediccion.avanza(delta, _mandos_locales(), prediccion.entorno(_busca_planeta(),
			_carga_ifcs()))
		global_position = prediccion.posicion_render()
	# Posicion interpolada consumiendo la cola a ritmo propio: dentro de
	# cada tramo el movimiento es exactamente uniforme.
	elif _snap_iniciado:
		var paso: float = delta / maxf(_snap_span, 0.001)
		# Si la cola se acumula, se avanza algo mas deprisa para no
		# quedarse cada vez mas atras; si esta vacia, algo mas despacio.
		if _snap_cola.size() >= 3:
			paso *= 1.25
		elif _snap_cola.is_empty():
			paso *= 0.85
		_snap_u += paso

		while _snap_u >= 1.0 and not _snap_cola.is_empty():
			_snap_prev_pos = _snap_next_pos
			_snap_next_pos = _snap_cola.pop_front()
			_snap_u -= 1.0
		# Sin datos nuevos se detiene en el ultimo punto conocido en vez
		# de extrapolar: inventar movimiento acaba en una correccion
		# brusca cuando llega el paquete de verdad.
		_snap_u = minf(_snap_u, 1.0)

		global_position = _snap_prev_pos + (_snap_next_pos - _snap_prev_pos) * _snap_u
	else:
		global_position = target_position
	# El final del posado (ver _actualiza_prediccion): Hermite cubica del
	# desfase con la velocidad de llegada a cero en _posado_dur segundos.
	if _posado_t >= 0.0 and not predicha:
		_posado_t += delta
		var s := _posado_t / _posado_dur
		if s >= 1.0 or not is_landed:
			_posado_t = -1.0
		else:
			var h00 := 2.0 * s * s * s - 3.0 * s * s + 1.0
			var h10 := s * s * s - 2.0 * s * s + s
			global_position += _posado_desfase * h00 + _posado_vel * (h10 * _posado_dur)

	_avanza_avatar_a_pie(delta)
	_avanza_speeder_remoto(delta)

	# La nave BAJA CON EL ASCENSOR del hangar.
	#
	# Es un desfase puramente visual sobre la posicion que manda el
	# servidor, que sigue considerando la nave posada en la cubierta. Asi
	# el hangar no toca ni la altitud, ni el contacto, ni el despegue: si
	# el ascensor se rompiera, la partida seguiria funcionando igual.
	#
	# Y como la caida se DERIVA del mismo estado que ven todos, dos
	# jugadores en la misma ciudad ven la nave a la misma altura.
	var hundida := _caida_hangar()
	if hundida > 0.0:
		global_position -= _eje_hangar() * hundida
	# Varias naves en el mismo hangar (12/10/2026): cada jugador ve la plataforma de la suya, y las de los demas
	# que estan bajo la cubierta, en su propia bahia, no se dibujan. Si no, salian unas encima de otras.
	var en_otra_bahia: bool = not is_local_player and hundida > 0.0 and is_instance_valid(_ciudades_nodo) 		and _ciudades_nodo.has_method("nave_visible_en_hangar") and not _ciudades_nodo.nave_visible_en_hangar(self)
	if en_otra_bahia != _oculta_por_bahia:
		_oculta_por_bahia = en_otra_bahia
		visible = not (_oculta_por_bahia or _oculta_por_hangar)
	
	if entity_type == "asteroid":
		if visual_pivot:
			visual_pivot.rotation_degrees.y += 2.0 * delta
		return
	elif entity_type == "stargate":
		if visual_pivot:
			visual_pivot.rotation_degrees.z += 1.5 * delta
		return
	elif entity_type == "estacion_abandonada":
		_deriva_estacion_abandonada(delta)
		return
	elif entity_type == "contenedor":
		_gira_contenedor(delta)
		return
	elif entity_type == "planet":
		# El planeta NO rota. El servidor lo trata como estatico, asi que
		# cualquier giro aqui separa progresivamente el terreno dibujado
		# del terreno con el que se colisiona: a 0.3 grados/s son ~2200
		# unidades de desfase en un minuto.
		_update_surface_patch(delta)
		return

	var current_rot_deg = rotation_degrees.y
	var diff_yaw = fmod(target_rot_y - current_rot_deg + 540.0, 360.0) - 180.0
	rotation_degrees.y = current_rot_deg + diff_yaw * clamp(6.0 * delta, 0.0, 1.0)
	
	var turn_rate = (diff_yaw) / (delta * 60.0)
	var target_bank = clamp(-turn_rate * 1.5, -28.0, 28.0)
	
	var speed_ratio = clamp(current_speed / max_speed, 0.0, 1.0)
	var target_pitch = -speed_ratio * 4.0
	current_pitch_angle = lerp(current_pitch_angle, target_pitch, 4.0 * delta)
	
	if visual_pivot:
		# En vuelo manual el alabeo lo dicta el SERVIDOR, que es quien
		# conoce la entrada del piloto. La animacion local -inclinarse al
		# virar- solo vale para las naves que van en automatico.
		#
		# Antes se aplicaban las DOS: primero la local y despues una
		# correccion hacia la del servidor. No se pisaban, tiraban del
		# mismo valor a la vez, y el alabeo dibujado se quedaba a medio
		# camino: con el servidor mandando 25 grados, el cliente dibujaba
		# 14,29. Y como la animacion local depende del error de rumbo, la
		# nave se inclinaba sola hacia un lado sin que el piloto tocase
		# nada.
		if manual_flight or en_formacion:
			current_bank_angle = lerp(current_bank_angle, target_rot_z, 8.0 * delta)
		else:
			current_bank_angle = lerp(current_bank_angle, target_bank, 5.0 * delta)
		if predicha:
			# La actitud predicha, sin suavizar: suavizarla es devolver el
			# retraso que la prediccion acaba de quitar.
			var b: Basis = prediccion.base_render()
			# Recien despegada: lo que quede del asiento se deshace suave.
			b = _asienta(b, delta)
			visual_pivot.global_transform = Transform3D(b, visual_pivot.global_position)
			rotation_degrees.y = rad_to_deg(atan2(b.z.x, b.z.z))
		else:
			_aplica_actitud(delta)

	# Las toberas se apagan y se encienden con los motores, al mismo ritmo
	# que su sonido (ShipAudio: ARRANQUE_MOTOR / PARADA_MOTOR).
	_motor_visual = move_toward(_motor_visual, 1.0 if motores_on else 0.0,
		delta / (4.5 if motores_on else 2.5))
	var mv: float = _motor_visual * _motor_visual * (3.0 - 2.0 * _motor_visual)
	var plume_scale = lerp(0.2, 1.4, speed_ratio) * mv
	if penachos.is_empty():
		if plume_left: plume_left.scale = Vector3(plume_scale, plume_scale, plume_scale)
		if plume_right: plume_right.scale = Vector3(plume_scale, plume_scale, plume_scale)
	else:
		for p in penachos:
			p.scale = Vector3.ONE * maxf(plume_scale, 0.001)
		
	if thrust_light:
		var flicker = sin(anim_time * 25.0) * 0.4
		thrust_light.light_energy = (lerp(0.8, 5.5, speed_ratio) + flicker) * mv
		
	if engine_particles:
		engine_particles.emitting = (speed_ratio > 0.05)

		
	if target_reticle and target_reticle.visible:
		target_reticle.rotation_degrees.z -= 30.0 * delta

	if laser_active_timer > 0:
		laser_active_timer -= delta
		var fade = clamp(laser_active_timer / 0.35, 0.0, 1.0)
		var pulse = sin(anim_time * 45.0) * 0.2
		
		if muzzle_light_left: muzzle_light_left.light_energy = (12.0 * fade) + pulse
		if muzzle_light_right: muzzle_light_right.light_energy = (12.0 * fade) + pulse
		if impact_light: impact_light.light_energy = (10.0 * fade) + pulse
		
		if laser_active_timer <= 0:
			if beam_left_root: beam_left_root.visible = false
			if beam_right_root: beam_right_root.visible = false
			if impact_light: impact_light.visible = false

	if mining_beam_timer > 0:
		mining_beam_timer -= delta
		if mining_beam_timer <= 0 and mining_beam_root:
			mining_beam_root.visible = false

	if shield_flash_timer > 0:
		shield_flash_timer -= delta
		var f: float = clamp(shield_flash_timer / 0.35, 0.0, 1.0)
		if shield_bubble and shield_bubble.material_override is ShaderMaterial:
			shield_bubble.material_override.set_shader_parameter("flash", f)
		if _escudo_mat:
			_escudo_mat.set_shader_parameter("flash", f)
		if shield_flash_timer <= 0:
			if shield_bubble:
				shield_bubble.visible = false
			_escudo_visible(false)


# ============================================================
#  ACTITUD DE LA NAVE
#
#  Dos formas de saber como esta orientada la nave, y hay que usar cada
#  una donde toca:
#
#  1. VUELO MANUAL. El servidor lleva la base completa de la nave y
#     publica su vector ARRIBA. Se usa tal cual. Es la unica forma de
#     que la nave conserve la actitud en la que se la deja, porque los
#     angulos de Euler no la representan: rotZ solo se calcula cerca de
#     un planeta y fuera vale cero, asi que con ellos la nave se
#     enderezaba sola al salir al espacio.
#
#  2. NAVES AUTOMATICAS. Esas no llevan base en el servidor, solo rumbo
#     y cabeceo. Se les arma la actitud con la vertical local y la
#     animacion de inclinarse al virar.
#
#  El fallo que se pago aqui: el cliente armaba SIEMPRE la base con
#  angulos de Euler alrededor del eje Y DEL MUNDO, mientras el servidor
#  medía el alabeo contra la vertical RADIAL del planeta. Solo coinciden
#  volando a lo largo de un meridiano. Medido en vuelo atmosferico: con
#  el servidor mandando 0.05 grados, la nave se dibujaba 21.8 grados
#  escorada, y SIEMPRE al mismo lado.
#
#  Se toca el PIVOTE, no el nodo: la camara de persecucion se orienta con
#  el eje Z del nodo y hay que dejarla como esta.
# ============================================================

# Limite hasta el que el servidor usa la vertical del planeta para las
# naves automaticas (ATMO_CEILING). Se desvanece en una banda por encima
# para que salir al espacio no de un tiron.
const TECHO_AIRE := 3200.0
const BANDA_SALIDA := 1000.0
var _planeta_actitud: Node3D = null
# Vector arriba que manda el servidor. Solo tiene sentido en vuelo manual.
var arriba_servidor: Vector3 = Vector3.UP


func _aplica_actitud(delta: float) -> void:
	# Morro. Convenios opuestos con el servidor en el signo del cabeceo:
	# alli rotX positivo es morro ARRIBA.
	var cabeceo := deg_to_rad(target_rot_x)
	var guinada := deg_to_rad(target_rot_y)
	var cp := cos(cabeceo)
	var morro := Vector3(sin(guinada) * cp, sin(cabeceo), cos(guinada) * cp).normalized()

	var arriba := Vector3.UP
	if (manual_flight or en_formacion) and arriba_servidor.length_squared() > 0.5:
		# --- 1. El servidor manda la base entera ---
		arriba = arriba_servidor
	else:
		# --- 2. Nave automatica: vertical local + inclinacion al virar ---
		var vertical := Vector3.UP
		var planeta := _busca_planeta()
		if planeta != null:
			var radial: Vector3 = global_position - planeta.global_position
			if radial.length_squared() > 1.0:
				var mezcla := clampf(
					(TECHO_AIRE + BANDA_SALIDA - float(altitude)) / BANDA_SALIDA, 0.0, 1.0)
				if mezcla > 0.0:
					vertical = _mezcla_direccion(Vector3.UP, radial.normalized(), mezcla)
		arriba = vertical.rotated(morro, deg_to_rad(current_bank_angle))

	# Perpendicular al morro. Hace falta en los dos casos: el vector del
	# servidor llega redondeado a cuatro decimales y el de las automaticas
	# se gira sobre una vertical que no era perpendicular del todo.
	var plano := arriba - morro * arriba.dot(morro)
	if plano.length_squared() < 0.000001:
		plano = Vector3.UP - morro * Vector3.UP.dot(morro)
	if plano.length_squared() < 0.000001:
		plano = Vector3.RIGHT - morro * Vector3.RIGHT.dot(morro)
	arriba = plano.normalized()

	# Cabeceo cosmetico con la velocidad: la nave baja un poco el morro al
	# acelerar. Se aplica girando la base entera sobre su propio eje
	# transversal, para no falsear el alabeo.
	if absf(current_pitch_angle) > 0.001:
		var eje := morro.cross(arriba).normalized()
		# El signo va invertido respecto a current_pitch_angle: girar
		# sobre morro.cross(arriba) con angulo positivo BAJA el morro, y
		# el efecto de siempre era levantarlo un poco con la velocidad.
		var a := deg_to_rad(-current_pitch_angle)
		morro = morro.rotated(eje, a).normalized()
		arriba = arriba.rotated(eje, a).normalized()
	# Columnas de la base. La X es el lado IZQUIERDO de la nave, porque su
	# morro mira a +Z: con arriba=+Y y morro=+Z, arriba.cross(morro) da +X.
	var objetivo := Basis(arriba.cross(morro).normalized(), arriba, morro)
	# Posada en terreno irregular: apoyada sobre las patas (AsientoNave.gd).
	objetivo = _asienta(objetivo, delta)

	var k := clampf(8.0 * delta, 0.0, 1.0) if delta > 0.0 else 1.0
	var actual := Quaternion(visual_pivot.global_transform.basis.orthonormalized())
	# ORTONORMALIZADA, y no por escrupulo: Godot exige que la base sea una
	# rotacion exacta -determinante 1 con tolerancia 1e-5- para convertirla
	# en cuaternion, y esta no siempre lo es.
	#
	# El caso malo es la nave subiendo o bajando EN VERTICAL sobre un
	# planeta: ahi el morro y la vertical del sitio apuntan casi a lo mismo,
	# asi que "arriba" sale de restar dos vectores casi iguales y lo que
	# queda es corto y casi todo error. Una sola pasada no lo endereza.
	# Medido en tests/actitud_base.gd: a 0,1 grados entre los dos vectores el
	# error llega a 1.2e-4, doce veces la tolerancia, y el motor suelta un
	# error POR FOTOGRAMA. Salio con la flota civil de los eventos, que baja
	# en vertical a descargar sobre la plataforma.
	var suave := actual.slerp(Quaternion(objetivo.orthonormalized()), k)
	visual_pivot.global_transform = Transform3D(Basis(suave),
		visual_pivot.global_position)


# ============================================================
#  ASIENTO SOBRE EL TERRENO (ver AsientoNave.gd)
#
#  Posada fuera de un hangar, la nave se inclina con la ladera, se alza lo
#  justo para que ninguna loma le atraviese la panza y cada pata estira o
#  encoge su amortiguador hasta tocar el suelo. Desfase VISUAL sobre lo que
#  manda el servidor, igual que la caida del ascensor del hangar: todo lo
#  que cuelga del pivote (rampa, colision del casco, puntos de bajada) lo
#  sigue solo.
# ============================================================

const ASIENTO_NAVE = preload("res://scripts/AsientoNave.gd")
const PREDICCION_VUELO = preload("res://scripts/PrediccionVuelo.gd")
const TERRENO_NAVE = preload("res://scripts/PlanetTerrain.gd")
# Rapidez con la que la nave se acomoda (1/s): el tren tarda lo mismo en
# asentarse que un amortiguador de verdad, y el despegue lo deshace igual.
const ASIENTO_RITMO := 5.0
# La panza de la Freelancer, compartida por todas (71.000 triangulos).
static var _panza_freelancer := PackedVector3Array()
var _patas_nodos: Array[Node3D] = []
var _patas_base: Array[Vector3] = []
var _patas_ext: Array[float] = []
var _patas_pies: Array = []
# Ultimo calculo: para que origen y base se hizo, y su resultado.
var _asiento_o := Vector3.INF
var _asiento_b := Basis()
var _asiento_res: Dictionary = {}
var _asiento_alza := 0.0
var _asiento_arriba := Vector3.UP
# Giro del asiento aplicado ahora mismo, suavizado. La prediccion de vuelo
# pinta la actitud sin suavizar, asi que al despegar hay que deshacerlo aqui.
var _asiento_q := Quaternion.IDENTITY
var _asiento_tarea := -1
var _asiento_caja: Dictionary = {}
static var _panza_gruesa_freelancer := PackedVector3Array()


func _prepara_asiento(inst: Node3D) -> void:
	for nombre in ASIENTO_NAVE.PIES_FREELANCER:
		var pata := inst.find_child(nombre, true, false) as Node3D
		if pata == null:
			continue
		_patas_nodos.append(pata)
		_patas_base.append(pata.position)
		_patas_ext.append(0.0)
		_patas_pies.append(ASIENTO_NAVE.PIES_FREELANCER[nombre])
	if _panza_freelancer.is_empty():
		var casco := inst.find_child("Freelancer_Exterior", true, false) as MeshInstance3D
		if casco and casco.mesh:
			# Del casco al pivote, sin depender de que ya este en el arbol.
			var xf := Transform3D.IDENTITY
			var n: Node = casco
			while n != null and n != inst:
				xf = (n as Node3D).transform * xf
				n = n.get_parent()
			_panza_freelancer = ASIENTO_NAVE.panza(casco.mesh, inst.transform * xf)
			_panza_gruesa_freelancer = ASIENTO_NAVE.panza(casco.mesh, inst.transform * xf, 3.0)
	_asiento_o = Vector3.INF


# Sobre la cubierta de un puesto o de una vivienda el suelo ya es plano:
# no hay nada que asentar (y la funcion del hilo solo sabe de terreno).
func _sobre_cubierta(planeta: Node3D) -> bool:
	var c := planeta.global_position
	var d := (target_position - c).normalized()
	var r := float(planeta.get("planet_radius")) if "planet_radius" in planeta else 7000.0
	var semilla := float(planeta.get("terrain_seed")) if "terrain_seed" in planeta else 0.0
	var mar := float(planeta.get("sea_level")) if "sea_level" in planeta else 0.0
	return absf(PREDICCION_VUELO._suelo(planeta, d, r) - TERRENO_NAVE.surface_radius(d, r, semilla, mar)) > 0.01


# --- Flotar ---
# Cuanto se hunde el casco bajo la ola media, y a que distancia del centro
# se mide la ola (la Freelancer mide 38 x 36 m: proa/popa y los costados).
const CALADO := 0.9
const FLOTA_LARGO := 14.0
const FLOTA_ANCHO := 9.0
const FLOTA_RITMO := 6.0
const FLOTA_INCLINA_MAX := 0.22   # rad: ni la marejada mas gorda la vuelca
const OLAS_MAR := preload("res://scripts/OlasMar.gd")
static var _panza_min := INF


## Como queda la nave sobre las olas ahora: {giro, alza, arriba}. El servidor
## la deja a LANDING_CLEARANCE sobre una lamina plana; esto la baja hasta que
## la panza entra CALADO metros en el agua y la inclina con la pendiente de
## la ola bajo proa, popa y costados. Es un desfase visual, como el asiento
## en tierra: sale del mismo reloj que las olas que dibuja el shader.
func _flota(planeta: Node3D, objetivo: Basis) -> Dictionary:
	var c := planeta.global_position
	var o: Vector3 = target_position + (visual_pivot.global_position - global_position)
	var arriba := (o - c).normalized()
	var fwd := objetivo.z.normalized()
	var izq := objetivo.x.normalized()
	var t := OLAS_MAR.reloj()
	var h_proa := OLAS_MAR.altura_en(planeta, o + fwd * FLOTA_LARGO, t)
	var h_popa := OLAS_MAR.altura_en(planeta, o - fwd * FLOTA_LARGO, t)
	var h_izq := OLAS_MAR.altura_en(planeta, o + izq * FLOTA_ANCHO, t)
	var h_der := OLAS_MAR.altura_en(planeta, o - izq * FLOTA_ANCHO, t)
	var media := (h_proa + h_popa + h_izq + h_der) * 0.25
	# Girar sobre la izquierda con angulo positivo BAJA el morro; sobre el
	# morro con angulo positivo SUBE la izquierda.
	var cabeceo := clampf(-atan2(h_proa - h_popa, 2.0 * FLOTA_LARGO), -FLOTA_INCLINA_MAX, FLOTA_INCLINA_MAX)
	var alabeo := clampf(atan2(h_izq - h_der, 2.0 * FLOTA_ANCHO), -FLOTA_INCLINA_MAX, FLOTA_INCLINA_MAX)
	var giro := Basis(izq, cabeceo) * Basis(fwd, alabeo)
	if _panza_min == INF:
		var m := INF
		for p in _panza_freelancer:
			m = minf(m, p.y)
		_panza_min = m if m < INF else -2.0
	var r := float(planeta.get("planet_radius"))
	var rs := r + TERRENO_NAVE.MIN_HEIGHT + float(planeta.get("sea_level")) * TERRENO_NAVE.amplitud(r)
	var sobre_mar := o.distance_to(c) - rs
	return {"giro": giro, "alza": (media - CALADO) - (sobre_mar + _panza_min), "arriba": arriba}


# La huella del casco sobre el agua, para que las olas no lo atraviesen
# (OceanoGerstner.gd la pasa al shader del mar). En el mundo: `p0` es el
# centro de la huella en la linea de flotacion (la panza mas CALADO), `u` la
# vertical de la nave, `f` su eje largo y `medio` los semiejes de la huella
# (m). Vacio si no esta amarizada.
var _huella_local := AABB()
var _huella_ok := false

func huella_flotacion() -> Dictionary:
	if not (amarizada and is_landed) or not is_instance_valid(visual_pivot):
		return {}
	if not _huella_ok:
		_huella_ok = true
		var caja := AABB()
		var primera := true
		var inv := visual_pivot.global_transform.affine_inverse()
		for n in visual_pivot.find_children("*", "MeshInstance3D", true, false):
			var mi := n as MeshInstance3D
			# `visible` del nodo, no is_visible_in_tree(): desde dentro de la
			# nave el pivote entero esta oculto (HangarInterior).
			if mi.mesh == null or not mi.visible:
				continue
			var b := (inv * mi.global_transform) * mi.get_aabb()
			if b.size.length() < 0.5:
				continue
			caja = b if primera else caja.merge(b)
			primera = false
		_huella_local = caja
	if _huella_local.size == Vector3.ZERO:
		return {}
	var xf := visual_pivot.global_transform
	var panza := _panza_min if _panza_min < INF else -2.0
	var centro := _huella_local.get_center()
	var p0 := xf * Vector3(centro.x, panza + CALADO, centro.z)
	var ex := xf.basis.x.length()
	var ez := xf.basis.z.length()
	return {"p0": p0, "u": xf.basis.y.normalized(), "f": xf.basis.z.normalized(),
		"medio": Vector2(_huella_local.size.x * 0.5 * ex, _huella_local.size.z * 0.5 * ez)}


func _asienta(objetivo: Basis, delta: float) -> Basis:
	if _patas_nodos.is_empty():
		return objetivo
	var planeta: Node3D = null
	if is_landed and landed_city_id == "":
		planeta = _busca_planeta()
	var giro := Basis()
	var alza_obj := 0.0
	var patas_obj: Array = []
	var asentada := false
	var ritmo := ASIENTO_RITMO
	if planeta != null and amarizada:
		# En el agua no hay patas que apoyar: el casco flota y se mece.
		var f := _flota(planeta, objetivo)
		asentada = true
		giro = f["giro"]
		alza_obj = float(f["alza"])
		_asiento_arriba = f["arriba"]
		_asiento_o = Vector3.INF
		_asiento_res = {}
		ritmo = FLOTA_RITMO
	elif planeta != null and not _sobre_cubierta(planeta):
		var o: Vector3 = target_position + (visual_pivot.global_position - global_position)
		if (o.distance_to(_asiento_o) > 0.05 or _asiento_b.y.dot(objetivo.y) < 0.99995
				or _asiento_b.z.dot(objetivo.z) < 0.99995) and _asiento_tarea == -1:
			_asiento_o = o
			_asiento_b = objetivo
			# En un hilo: la busqueda son unas 2.000 evaluaciones del terreno
			# (~40 ms). Solo con numeros y la funcion de terreno, que es pura:
			# nada del arbol ni de la red. Mientras, sigue la pose anterior.
			var r := float(planeta.get("planet_radius")) if "planet_radius" in planeta else 7000.0
			var semilla := float(planeta.get("terrain_seed")) if "terrain_seed" in planeta else 0.0
			var mar := float(planeta.get("sea_level")) if "sea_level" in planeta else 0.0
			var suelo := func(d: Vector3) -> float: return TERRENO_NAVE.surface_radius(d, r, semilla, mar)
			var caja := {}
			var c := planeta.global_position
			var pies := _patas_pies.duplicate()
			var fina := _panza_freelancer
			var gruesa := _panza_gruesa_freelancer
			_asiento_caja = caja
			_asiento_tarea = WorkerThreadPool.add_task(func():
				caja["res"] = ASIENTO_NAVE.calcula(o, objetivo, c, suelo, pies, fina, gruesa))
		if _asiento_tarea != -1 and WorkerThreadPool.is_task_completed(_asiento_tarea):
			WorkerThreadPool.wait_for_task_completion(_asiento_tarea)
			_asiento_tarea = -1
			_asiento_res = _asiento_caja.get("res", {})
		_asiento_arriba = (o - planeta.global_position).normalized()
		if not _asiento_res.is_empty():
			asentada = true
			giro = _asiento_res["giro"]
			alza_obj = float(_asiento_res["alza"])
			patas_obj = _asiento_res["patas"]
	else:
		# Ni posada en terreno: fuera todo (y el despegue lo deshace suave).
		_asiento_o = Vector3.INF
		_asiento_res = {}

	var k := 1.0 - exp(-ritmo * delta) if delta > 0.0 else 1.0
	_asiento_q = _asiento_q.slerp(Quaternion(giro.orthonormalized()), k).normalized()
	_asiento_alza = lerpf(_asiento_alza, alza_obj, k)
	if absf(_asiento_alza) > 0.0005:
		global_position += _asiento_arriba * _asiento_alza
	for i in _patas_nodos.size():
		var e: float = float(patas_obj[i]) if i < patas_obj.size() else 0.0
		var nuevo := lerpf(_patas_ext[i], e, k)
		if absf(nuevo - _patas_ext[i]) > 0.0001 or (e == 0.0 and _patas_ext[i] != 0.0):
			if absf(nuevo) < 0.0005 and e == 0.0:
				nuevo = 0.0
			_patas_ext[i] = nuevo
			if is_instance_valid(_patas_nodos[i]):
				# El .glb tiene la vertical de la nave como su +Y.
				_patas_nodos[i].position = _patas_base[i] - Vector3(0.0, nuevo, 0.0)
	if not asentada and _asiento_q.is_equal_approx(Quaternion.IDENTITY):
		return objetivo
	return (Basis(_asiento_q) * objetivo).orthonormalized()


# Lo que pesa la nave para el IFCS: lo calcula el SERVIDOR (mineral + cajas de
# la bodega, server.js cargaIFCS) y llega en ifcs.carga. La cuenta local con la
# tolva solo queda de respaldo, para un servidor que no lo mande.
func _carga_ifcs() -> float:
	if ifcs_estado.has("carga"):
		return float(ifcs_estado["carga"])
	return (cargo_used / cargo_capacity) if cargo_capacity > 0.0 else 0.0


func _prediccion_activa() -> bool:
	return is_local_player and prediccion.activa


# Velocidad limpia para la cabeza del piloto (CameraOrbit._mide_cabeceo): la
# de la fisica, sin los retoques del dibujo (correcciones, cola de paquetes
# que acelera o frena para no quedarse atras).
func velocidad_cabina() -> Vector3:
	if _prediccion_activa():
		return prediccion.velocidad_render()
	if _snap_iniciado and _snap_span > 0.001:
		return (_snap_next_pos - _snap_prev_pos) / _snap_span
	return Vector3.ZERO


func _mandos_locales() -> Dictionary:
	var main := get_node_or_null("/root/Main")
	var fc = main.get("flight_controls") if main else null
	if fc != null and is_instance_valid(fc) and fc.get("is_enabled"):
		# Sin combustible el servidor no da boost (combustible.js): la
		# prediccion tampoco, o volaria por delante y habria que corregirla.
		if sin_boost and bool(fc.mandos.get("boost", false)):
			var m: Dictionary = fc.mandos.duplicate()
			m["boost"] = false
			return m
		return fc.mandos
	return preload("res://scripts/IFCS.gd").mandos_vacios()


# Cuando se envio el paquete de mandos `seq` (segundos locales), o -1.
func _envio_de(seq: int) -> float:
	var main := get_node_or_null("/root/Main")
	var fc = main.get("flight_controls") if main else null
	if fc == null or not is_instance_valid(fc):
		return -1.0
	return float(fc.envios.get(seq, -1.0))


# La prediccion vuela mientras el servidor dice que la nave va en vuelo
# manual (IFCS): ni posada, ni en un modo automatico, ni con el piloto a pie.
func _actualiza_prediccion(data: Dictionary) -> void:
	var volando := manual_flight and not is_landed and not is_parked and not taking_off \
		and not is_on_foot and not ifcs_estado.is_empty()
	if not volando:
		if prediccion.activa:
			# AL POSARSE el servidor planta la nave a su altura de reposo desde
			# hasta 14 m (posado_altura). Con la carguera (20/10/2026) llega a
			# esa altura despacio y el tramo que salta es largo: interpolado en
			# un tramo de red se veia caer 1,4 m por fotograma. Se baja con una
			# curva que arranca a la velocidad que llevaba y se para suave.
			var d0: Vector3 = global_position - target_position
			if is_landed and d0.length() > 0.3 and d0.length() < 30.0:
				_posado_desfase = d0
				_posado_vel = prediccion.velocidad_render()
				# La curva va, como mucho, a ~1,5 d0/T: que no baje mas deprisa que la
				# llegada (o 2,5 m/s), o los metros que faltan se verian como una caida.
				_posado_dur = clampf(1.5 * d0.length() / maxf(_posado_vel.length(), 2.5), 0.3, 4.0)
				_posado_t = 0.0
			prediccion.para()
			# La interpolacion sigue desde donde se veia la nave, sin salto.
			_snap_cola.clear()
			_snap_prev_pos = target_position if _posado_t >= 0.0 else global_position
			_snap_next_pos = target_position
			_snap_u = 0.0
		return
	if _perfil_ifcs_de != ship_model:
		_perfil_ifcs_de = ship_model
		var red := get_node_or_null("/root/NetworkManager")
		if red and red.has_method("send_ifcs_perfil"):
			if not red.ifcs_perfil_recibido.is_connected(_al_perfil_ifcs):
				red.ifcs_perfil_recibido.connect(_al_perfil_ifcs)
			red.send_ifcs_perfil()
	if not prediccion.activa:
		prediccion.arranca(data)
		prediccion.adopta_config(ifcs_estado)
	else:
		prediccion.corrige(data, _envio_de(int(ifcs_estado.get("seq", 0))))


func _al_perfil_ifcs(_modelo: String, perfil: Dictionary) -> void:
	if not perfil.is_empty():
		prediccion.perfil_base = perfil.duplicate(true)
		prediccion.perfil = preload("res://scripts/IFCS.gd").con_danos(perfil.duplicate(true), prediccion.danos)


# Vector3.slerp construye su eje con el producto vectorial de los dos
# vectores; casi alineados ese producto es ~1e-8 y Godot rechaza el eje
# con un error por fotograma. Mismo remedio que en CameraOrbit.
func _mezcla_direccion(a: Vector3, b: Vector3, peso: float) -> Vector3:
	var d := a.dot(b)
	if d < -0.999999:
		return b
	if d > 0.999999:
		return a.lerp(b, peso).normalized()
	return a.slerp(b, peso).normalized()


# Cuanto ha bajado la plataforma del hangar bajo esta nave.
func _caida_hangar() -> float:
	if not is_landed or landed_city_id == "":
		return 0.0
	if not is_instance_valid(_ciudades_nodo):
		var planeta := _busca_planeta()
		if planeta == null:
			return 0.0
		_ciudades_nodo = planeta.find_child("Ciudades", true, false)
	if _ciudades_nodo == null or not _ciudades_nodo.has_method("caida_de_nave"):
		return 0.0
	# Por SU fase, no por la plataforma que se dibuja: con varias naves en el hangar cada una va a su ritmo.
	var propia: float = _ciudades_nodo.caida_de_nave(self)
	if propia > 0.0 or hangar_fase != "":
		return propia
	# Sin fase del servidor (los bancos que posan la nave a mano): la plataforma, como antes.
	return _ciudades_nodo.caida_hangar(landed_city_id) if is_local_player else 0.0


# Eje por el que baja la plataforma, que es por donde tiene que bajar la
# nave que esta encima.
#
# NO vale el "arriba" de la nave. El servidor no la nivela al posarse -la
# actitud se conserva en la que se la deje, a peticion del piloto-, asi
# que puede quedarse posada con diez o quince grados de inclinacion.
# Bajar 33 unidades por ese eje la corre de lado 6 u 8 sobre una
# plataforma de 12 de radio: se veia deslizarse hacia un lado mientras
# bajaba. La plataforma se mueve por la vertical del HANGAR, y la nave
# tiene que hacer lo mismo.
func _eje_hangar() -> Vector3:
	if is_instance_valid(_ciudades_nodo) and _ciudades_nodo.has_method("eje_hangar"):
		var e: Vector3 = _ciudades_nodo.eje_hangar(landed_city_id)
		if e.length_squared() > 0.5:
			return e
	# Sin hangar montado no hay caida que aplicar, pero si la hubiera el
	# arriba de la nave es lo unico que se tiene.
	return arriba_servidor.normalized()


# --- Estela y polvo de las naves de OTROS ---
#
# Lo mismo que deja la nave propia (EstelaAgua, polvo de ReaccionesSuelo),
# pero solo para las naves que estan cerca de la camara y en atmosfera:
# cada una lleva unos miles de particulas. Se crean al acercarse y se
# liberan tras un rato lejos. El polvo de una nave ajena no toca la
# hierba (solo_polvo): eso es de la del jugador.
const REMOTO_CERCA := 2500.0
const REMOTO_SUELTA := 12.0
var _estela_remota: Node3D = null
var _polvo_remoto: Node3D = null
var _vortices_remotos: Node3D = null
var _t_remoto := 0.0
var _lejos_desde := 0.0

func _actualiza_efectos_remotos(delta: float) -> void:
	_t_remoto -= delta
	if _t_remoto > 0.0:
		return
	_t_remoto = 0.5
	var cam := get_viewport().get_camera_3d()
	var cerca := cam != null and is_in_atmosphere \
		and cam.global_position.distance_to(global_position) < REMOTO_CERCA
	if cerca:
		_lejos_desde = 0.0
		if _estela_remota == null:
			_estela_remota = ESTELA_AGUA.new()
			_estela_remota.name = "EstelaRemota"
			add_child(_estela_remota)
			_estela_remota.configura(self)
			_polvo_remoto = REACCIONES_SUELO.new()
			_polvo_remoto.name = "PolvoRemoto"
			_polvo_remoto.solo_polvo = true
			add_child(_polvo_remoto)
			_polvo_remoto.configura(self, null)
			_vortices_remotos = VORTICES_ALA.new()
			_vortices_remotos.name = "VorticesRemotos"
			add_child(_vortices_remotos)
			_vortices_remotos.configura(self)
	elif _estela_remota != null:
		_lejos_desde += 0.5
		# Se deja un rato: la estela y el rocio tienen que terminar de
		# desvanecerse, no desaparecer de golpe.
		if _lejos_desde > REMOTO_SUELTA:
			_estela_remota.queue_free()
			_polvo_remoto.queue_free()
			_vortices_remotos.queue_free()
			_estela_remota = null
			_polvo_remoto = null
			_vortices_remotos = null


# Hacia donde apunta el morro, en el mundo. NO es global_basis.z: el nodo
# raiz solo lleva la guiñada sobre el Y del MUNDO (ver _process), y la
# actitud entera va en VisualPivot. Sobre un planeta cuya vertical no es
# el Y del mundo, el z de la raiz proyectado en el suelo apuntaba a
# cualquier lado: las bandadas salian detras y no se espantaban nunca.
func morro_mundo() -> Vector3:
	var b := visual_pivot.global_basis if visual_pivot else global_basis
	return b.z.normalized()


func _busca_planeta() -> Node3D:
	# NO cachear "el primer planeta que se encuentre": con un solo planeta
	# por sistema daba igual, pero Jita ya tiene dos (Jita Prime I y Kaisu).
	# Cachear el primero que se ve deja el resultado pegado a ese planeta
	# para siempre -incluso volando y aterrizando en el otro-, que es
	# exactamente el bug reportado: desembarcar en Kaisu y aparecer a pie
	# en Jita Prime, porque el desembarco calculaba el punto de apoyo
	# contra el planeta equivocado. Se busca el MAS CERCANO cada vez -son
	# unas pocas naves/planetas por sistema, recalcularlo no cuesta nada-.
	var main := get_node_or_null("/root/Main")
	if main == null:
		return _planeta_actitud if is_instance_valid(_planeta_actitud) else null
	var mejor: Node3D = null
	var mejor_d2 := INF
	for id in main.active_ships:
		var n = main.active_ships[id]
		if not is_instance_valid(n) or n.entity_type != "planet":
			continue
		var d2 := global_position.distance_squared_to(n.global_position)
		if d2 < mejor_d2:
			mejor_d2 = d2
			mejor = n
	if mejor == null:
		# active_ships todavia no tiene ningun planeta -por ejemplo, el
		# primer fotograma antes del primer world_state, o un banco que
		# inyecta el planeta a mano sin darlo de alta alli-: mejor lo que
		# ya se sabia que nada.
		return _planeta_actitud if is_instance_valid(_planeta_actitud) else null
	_planeta_actitud = mejor
	return _planeta_actitud
