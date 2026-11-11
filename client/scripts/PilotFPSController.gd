class_name PilotFPSController
extends CharacterBody3D

# ============================================================
#  CONTROLADOR DE PILOTO EN PRIMERA PERSONA (FPS WALKING)
#
#  Implementa el movimiento estándar de un juego FPS en 1ª persona:
#  - Mirada fluida con ratón 360° no invertida (Izquierda/Derecha nativos).
#  - Caminata WASD limpia (A = Izquierda, D = Derecha, W = Adelante, S = Atrás).
#  - Esprintar (Shift), Agacharse (C/Ctrl) y Saltar (Espacio).
#  - Balanceo realista de cabeza (Head Bobbing).
# ============================================================

const TERRENO := preload("res://scripts/PlanetTerrain.gd")
const OLAS := preload("res://scripts/OlasMar.gd")

# --- Nadar ---
# El mar ya no es suelo: con mas de PROFUNDIDAD_NADO de agua se nada, con el
# pecho a flor de ola (los pies ALTURA_FLOTE por debajo de la lamina) y
# subiendo y bajando con ella; con menos, se camina por el fondo, que es
# como se sale a la playa. Sin inmersion: no se bucea.
const PROFUNDIDAD_NADO := 1.4
const ALTURA_FLOTE := 1.5   # los ojos (1,75) a un palmo del agua: la barbilla, a ras
const FLOTE_RITMO := 12.0   # con 5 se quedaba hasta 2 m detras de las olas grandes
const NADO_SPEED := 2.2
const NADO_RAPIDO := 3.2
## Nadando ahora (para el avatar, el sonido y los bancos).
var nadando: bool = false
var _lamina_r: float = 0.0
# BUCEAR: nadando, C (o Ctrl) baja y Espacio sube; sin tocar nada se vuelve
# solo a flote. Ya sumergido, avanzar mirando abajo o arriba tambien baja o
# sube. El cuerpo sigue siendo la capsula de pie: lo que se tumba es el avatar.
const VEL_BUCEO := 1.8
const EMPUJE_FLOTE := 0.7
const BUCEO_PENDIENTE := 0.2   # m bajo la flotacion desde los que manda la mirada
## Metros por debajo de la flotacion (0 = a flote).
var buceo: float = 0.0
## Mando de pruebas del buceo: +1 baja, -1 sube, 0 nada.
var bucear_mando: int = 0
var _fondo_r: float = 0.0
const CABECEO := preload("res://scripts/Cabeceo.gd")
const VISTA_TERCERA := preload("res://scripts/VistaTercera.gd")
const LINTERNA := preload("res://scripts/LinternaPiloto.gd")
const AGUA_SUBMARINA := preload("res://scripts/AguaSubmarina.gd")

const WALK_SPEED := 3.9  # 6.5 - 40%, a pedido: caminaba demasiado rapido
const SPRINT_SPEED := 6.6  # 11.0 - 40%
const CROUCH_SPEED := 1.92  # 3.2 - 40%
const JUMP_VELOCITY := 5.2
# Tope de la componente vertical de la velocidad (ver el comentario en
# _physics_process, junto a "up_mag"): sin esto, quedar atascado en una
# esquina concava con is_on_floor() en false deja acumular gravedad sin
# limite, y al soltarse esa energia se convierte en un salto horizontal
# de varios metros de un tiron.
const CAIDA_MAXIMA := 20.0
# Ver el comentario junto a "SUBIDA_MAXIMA" en _physics_process: el mismo
# problema que CAIDA_MAXIMA pero hacia arriba.
const SUBIDA_MAXIMA := 6.0
const MOUSE_SENSITIVITY := 0.0022

# Balanceo de cabeza
#
# _bob_time se acumula en UNIDADES RECORRIDAS (delta*velocidad), no en
# segundos: asi el balanceo sigue el paso real y no se acelera con la
# carrera. BOB_FREQ es entonces "radianes por unidad recorrida": a 12.0
# el seno completaba un ciclo cada ~0,5 unidades, o sea mas de un vaiven
# por paso -se veia rapido y cortado en vez de un balanceo de zancada.
# 4.4 deja un ciclo cada ~1,4 unidades, la longitud de una zancada.
const BOB_FREQ := 4.4
const BOB_AMP := 0.06
var _bob_time: float = 0.0
var _bob_y: float = 0.0

# Movimiento de cabeza: el mismo muelle que el piloto del hangar
# (PilotoAPie.gd). Al arrancar la cabeza se queda atras, al parar se
# adelanta y al girar se escora. Va ENCIMA del balanceo al caminar, que
# es otra cosa: el vaiven de la zancada.
#
# Se normaliza con la rampa del hangar (14) y no con la propia (40): aqui
# se llega a la velocidad en una decima, y normalizando con 40 el empujon
# duraba tan poco que el muelle no llegaba a moverse. Asi se siente igual
# que en el hangar, que era lo que se pedia.
const ACEL_CABEZA := 14.0
const GIRO_CABEZA := 2.5
var _cabeceo = CABECEO.new()
var _vel_ant: Vector3 = Vector3.ZERO
var _yaw_ant: float = 0.0

var camera: Camera3D
# CARGAR PESO (CargaAPie.gd): con una caja en brazos se anda mas despacio,
# no se corre, y con una mediana tampoco se salta. 1 = sin carga.
var factor_carga: float = 1.0
var sin_correr: bool = false
# El FPS (fps/ViewModel.gd): cuanto acerca la mira al apuntar (1 = nada; la
# sensibilidad del raton baja en proporcion) y si se esta esprintando.
var zoom_fov: float = 1.0
var esprintando: bool = false
var sin_saltar: bool = false
var pitch_pivot: Node3D
var collision_shape: CollisionShape3D

var default_head_y: float = 1.75
var crouch_head_y: float = 1.05
var is_crouching: bool = false
var is_mouse_captured: bool = false
var planet_node: Node3D = null

var yaw: float = 0.0
var pitch: float = 0.0
# Referencia de "derecha" del cuerpo, transportada en paralelo cada
# fotograma de fisica -ver _transporta_der()-. Nunca se reconstruye desde
# un eje fijo del mundo fuera del desembarco inicial.
var _der_ref: Vector3 = Vector3.RIGHT
var gravity: float = ProjectSettings.get_setting("physics/3d/default_gravity")

# EN EL SUELO, a mano. No hay malla de colision real bajo el terreno del
# planeta -solo esta cota analitica-, asi que is_on_floor() de
# CharacterBody3D nunca se activaba: ningun collider tocaba nunca nada.
# Consecuencia medida: la gravedad se acumulaba SIEMPRE, el piloto caia
# un fotograma entero por debajo del relieve y se corregia de un tiron
# al siguiente, lo que se veia como ir a saltitos en vez de caminar; y
# saltar no hacia nada, porque el salto exigia is_on_floor().
var _en_suelo: bool = false
# Hueco que todavia se considera "pisando": una bajada normal cae mas
# rapido que un fotograma de gravedad puede seguir, y sin esto el piloto
# quedaba un instante suspendido en cada pendiente.
const GROUND_SNAP := 0.5

# Piloto a pie visible para otros jugadores: mismo protocolo que ya usa
# PilotoAPie.gd (hangar de ciudad) -c_disembark una vez, c_foot_pose a
# 10/s mientras se camina, c_board al volver a subir-. Este controlador
# es el del desembarco en ESTACION y en CAMPO ABIERTO sobre un planeta
# (ver HangarInterior.gd); el servidor no distingue de donde viene la
# pose, asi que reutilizarlo aqui no le pide nada nuevo.
const INTERVALO_POSE_FPS := 0.1
var _reloj_pose_fps: float = 0.0

# Dentro del interior de una nave (HangarInterior._monta_interior) la pose va
# en LOCAL a `pose_frame` (el NaveInterior), no en global: el interior que se
# pisa esta cerca del origen del mundo y la nave de verdad puede estar en
# cualquier sitio, o volando. Los demas la pintan en el marco del interior
# de esa nave (ShipController._marco_para_avatares).
#   pose_dir_local  el morro y la vertical tambien en local (dentro de una
#                   nave; las estaciones abandonadas no giran y no lo usan)
#   pose_interior   es la PROPIA nave: el servidor la guarda aparte (footInt)
var pose_pausada: bool = false
var pose_frame: Node3D = null
var pose_dir_local: bool = false
var pose_interior: bool = false

# Mando de pruebas, igual que `usar_mando`/`mando` en PilotoAPie.gd: un
# banco headless no tiene teclado ni raton -capturarlo cuelga Godot sin
# avisar-, asi que la entrada se puede inyectar directamente.
var usar_mando: bool = false
var mando: Vector2 = Vector2.ZERO
var saltar_mando: bool = false

var _ultimo_aviso_salto_ms: int = -100000

# ULTIMA POSICION BUENA: ver el bloque grande en _physics_process, junto a
# "_tiempo_atascado".
var _ultima_pos_buena: Vector3 = Vector3.ZERO
var _tiempo_atascado: float = 0.0
var _tiempo_en_aire: float = 0.0
var _tiene_pos_buena: bool = false

# Tercera persona (P): el propio personaje animado, ver VistaTercera.gd.
var vista = null
# La linterna (L), LinternaPiloto.gd.
var linterna = null
# El fondo del mar y la vista bajo el agua (AguaSubmarina.gd).
var agua = null

signal interact_pressed()

func set_planet_context(p_planet_node: Node3D) -> void:
	planet_node = p_planet_node

func _ready() -> void:
	# Para los pasos y la hierba que se aparta (SonidoAmbiente, ReaccionesSuelo).
	add_to_group("piloto_a_pie")
	name = "PilotFPSController"
	up_direction = Vector3.UP
	# Mas generoso que el valor de fabrica: con colision tipo trimesh de
	# varias piezas (el interior de una nave, con costuras entre
	# vestibulo/pasillo/sala/cabina) un floor_snap chico deja al
	# personaje "rebotando" -perdiendo el contacto un instante en cada
	# costura, is_on_floor() parpadeando a false, gravedad de un fotograma,
	# y el rebote se nota como no poder caminar bien-. Sobra margen para
	# el caso outdoor -alli el suelo lo decide el calculo analitico, esto
	# solo importa con planet_node == null-.
	floor_snap_length = 0.5

	# TOPE DE RESOLUCIONES POR FOTOGRAMA DE move_and_slide().
	#
	# De fabrica son 4: en una esquina concava -donde dos o tres paredes se
	# tocan a la vez, exactamente los umbrales entre pasillo/sala/cabina- el
	# solver necesita mas de 4 pasadas para encontrar una salida limpia, y
	# se queda a mitad de camino: de ahi salen los saltos y atascos
	# reportados una y otra vez en esas costuras, mas que en cualquier otro
	# lado del interior. Es la primera vez que se toca este numero en toda
	# la sesion de arreglos de esta zona -las redes de PilotFPSController de
	# mas abajo (SALTO_MAX_FOTOGRAMA, TIEMPO_ATASCO_MAX) atacaban el
	# sintoma DESPUES de que el solver ya se habia rendido; esto le da mas
	# oportunidades de resolverlo bien ANTES de que haga falta ninguna red.
	max_slides = 16

	# Colisionador del cuerpo del piloto (cápsula humana 1.8m)
	collision_shape = CollisionShape3D.new()
	var cap = CapsuleShape3D.new()
	cap.radius = 0.4
	cap.height = 1.8
	collision_shape.shape = cap
	collision_shape.position = Vector3(0, 0.9, 0)
	add_child(collision_shape)

	# Pivote de cabeza y cámara 1ª persona
	pitch_pivot = Node3D.new()
	pitch_pivot.name = "HeadPivot"
	pitch_pivot.position = Vector3(0, default_head_y, 0)
	add_child(pitch_pivot)

	camera = Camera3D.new()
	camera.name = "FPSCamera"
	camera.fov = 85.0
	camera.near = 0.05
	# El alcance por defecto de Godot son 4000: no llega a la cara lejana de
	# la concha de atmosfera de un planeta de 21 km (Rens VI), y el cielo
	# salia negro al levantarse del asiento. Mismo motivo que PilotoAPie.gd.
	# La camara espejo del interior (HangarInterior) copia este valor.
	camera.far = 600000.0  # lunas lejanas (wipe del 15/10/2026)
	pitch_pivot.add_child(camera)
	camera.make_current()

	# Tambien choca con el casco de las naves posadas (ShipController.CAPA_NAVE).
	collision_mask |= 16
	vista = VISTA_TERCERA.new()
	vista.monta(self, camera, 1.0, collision_mask)
	# Linterna (L), colgada de la camara: ver LinternaPiloto.gd.
	linterna = LINTERNA.new()
	linterna.monta(self, camera, 1.0, func(): return pitch_pivot.position.y)
	agua = AGUA_SUBMARINA.new()
	agua.name = "AguaSubmarina"
	add_child(agua)

	# Un banco headless no tiene ventana: capturar el raton ahi cuelga
	# Godot sin un solo aviso. Misma costura que ya documenta PilotoAPie.gd.
	if DisplayServer.get_name() != "headless":
		_capture_mouse(true)
	_update_rotations()

func setup_orientation(p_up: Vector3, p_spawn_pos: Vector3, p_look_target: Vector3) -> void:
	up_direction = p_up.normalized()
	global_position = p_spawn_pos
	velocity = Vector3.ZERO
	# Aparecer no es moverse: sin esto la cabeza sale disparada al bajar.
	_cabeceo.asienta()
	_vel_ant = Vector3.ZERO
	_yaw_ant = yaw

	# ANCLA INICIAL PARA LA RED DE "ULTIMA POSICION BUENA".
	#
	# Sin esto, _tiene_pos_buena seguia en false hasta el primer fotograma
	# realmente bueno (en el suelo, con una sola colision) -y si el mismo
	# punto de aparicion queda embebido en algo (un muelle apretado, otra
	# nave, un edificio), ESE primer fotograma bueno nunca llega. La red de
	# rescate (PilotFPSController.gd, junto a TIEMPO_ATASCO_MAX) exige
	# _tiene_pos_buena para disparar, asi que sin ancla nunca dispara: el
	# tope de subida (SUBIDA_MAXIMA) frena la VELOCIDAD pero no pone techo a
	# CUANTO tiempo se puede subir a esa velocidad, y afuera de una nave -a
	# diferencia de su interior- no hay paredes de respaldo que corten la
	# subida en seco. Resultado medido jugando de verdad: el piloto termina
	# flotando muy por encima de la ciudad entera. El punto de aparicion en
	# si mismo es la mejor ancla posible: si resulta estar mal, es al menos
	# el mismo lugar del que ya se partia.
	_ultima_pos_buena = p_spawn_pos
	_tiene_pos_buena = true
	_tiempo_atascado = 0.0

	var up_vec := up_direction.normalized()
	var default_fwd = Vector3(0, 0, -1)
	if absf(up_vec.dot(default_fwd)) > 0.95:
		default_fwd = Vector3.RIGHT
	var right_ref = default_fwd.cross(up_vec).normalized()
	var fwd_ref = up_vec.cross(right_ref).normalized()
	# Semilla de la referencia transportada -ver _transporta_der()-: solo
	# aqui, en el desembarco, esta permitido construirla desde un eje fijo
	# del mundo. En cualquier otro momento se arrastra la de antes.
	_der_ref = right_ref

	var dir_to_target = (p_look_target - p_spawn_pos)
	dir_to_target = (dir_to_target - up_direction * dir_to_target.dot(up_direction)).normalized()

	if dir_to_target.length_squared() > 0.001:
		var cos_a = clampf(fwd_ref.dot(dir_to_target), -1.0, 1.0)
		var sin_a = clampf(right_ref.dot(dir_to_target), -1.0, 1.0)
		yaw = atan2(sin_a, cos_a)
		pitch = 0.0
	_update_rotations()


# Mantiene la referencia de "derecha" pegada al horizonte SIN reconstruirla
# desde un eje fijo del mundo -eso es justo lo que rompia el control-.
#
# `_update_rotations()` reconstruia el marco horizontal entero a partir de
# Vector3(0,0,-1) CADA VEZ que se llamaba, y solo se llamaba al mover el
# raton. Caminando en linea recta sin tocar el raton, `up_direction` seguia
# girando cada fotograma de fisica -la superficie del planeta es curva-
# pero la base del cuerpo se quedaba clavada en la orientacion de la
# ULTIMA mirada. El "adelante" del jugador dejaba de ser tangente a la
# esfera, WASD inyectaba una componente radial diminuta cada tick, y como
# nada la corregia se acumulaba: medido en banco, caminando 60 s en linea
# recta sin mover el raton, la velocidad radial diverge sin limite -de
# ~0 a mas de -170 u/s- y el piloto sale disparado del planeta. Con
# transporte paralelo -la misma tecnica que ya usa PilotoAPie.gd en
# _base_derecha()- la referencia se arrastra hacia adelante en vez de
# reconstruirse, y se mantiene tangente sola.
func _transporta_der(up_vec: Vector3) -> void:
	var d := _der_ref - up_vec * _der_ref.dot(up_vec)
	if d.length_squared() < 0.0001:
		var eje := Vector3.RIGHT if absf(up_vec.dot(Vector3.RIGHT)) < 0.9 else Vector3.FORWARD
		d = eje.cross(up_vec)
	_der_ref = d.normalized()

# QUE HAY DEBAJO: el terreno, o la CUBIERTA de una ciudad si se esta
# dentro de su plataforma.
#
# Antes esto solo miraba el terreno, y por eso el piloto se colaba por
# el suelo: una ciudad tiene su plataforma varias decenas de unidades
# POR ENCIMA del relieve, asi que caminando sobre ella el tope estaba
# muy por debajo de lo que se veia y la capsula se hundia hasta la roca.
# Es la misma regla que ya usa el servidor en `getGroundRadius`, con la
# misma comparacion de cosenos sobre el radio de la plataforma.
func _suelo_bajo(dir: Vector3, radio_planeta: float, semilla: float, mar: float) -> float:
	var red := get_node_or_null("/root/NetworkManager")
	if red and is_instance_valid(planet_node):
		var pid := str(planet_node.get("player_id")) if "player_id" in planet_node else ""
		if pid != "":
			for c in red.get_cities_for_planet(pid):
				if not (c is Dictionary):
					continue
				var n := Vector3(float(c.get("nx", 0.0)), float(c.get("ny", 0.0)), float(c.get("nz", 0.0)))
				if n.length_squared() < 0.001:
					continue
				var radio_plat := float(c.get("platformRadius", c.get("padRadius", 360.0)))
				if dir.dot(n.normalized()) >= cos(radio_plat / maxf(radio_planeta, 1.0)):
					return float(c.get("deckRadius", radio_planeta))
			# Un puesto de carga: su cubierta es un PLANO (NetworkManager.
			# suelo_de_puesto), la misma cuenta que getGroundRadius.
			for pu in red.get_puestos_for_planet(pid):
				if pu is Dictionary:
					var r_pu: float = red.suelo_de_puesto(pu, dir)
					if r_pu > 0.0:
						return r_pu
			# Una vivienda ALLANA el terreno: su zona plana a su cota y el talud
			# fundido con el relieve (NetworkManager.nivela_casas, la misma cuenta
			# que Viviendas.sueloCasas del servidor y que la malla del parche).
			var casas: Array = red.get_allanados_for_planet(pid)
			if not casas.is_empty():
				return red.nivela_casas(casas, dir, radio_planeta,
					TERRENO.surface_radius(dir, radio_planeta, semilla, mar))
	return TERRENO.surface_radius(dir, radio_planeta, semilla, mar)


# Dentro de la cantina o la tienda de un pueblo (y delante de su puerta, en rampa) se pisa la
# losa de la sala, que va un palmo por encima de la calle: LocalPueblo.suelo_en.
func _suelo_local(min_r: float, planet_pos: Vector3) -> float:
	for loc in get_tree().get_nodes_in_group("local_pueblo"):
		var n := loc as Node3D
		if n == null or not n.is_inside_tree() or n.global_position.distance_squared_to(global_position) > 900.0:
			continue
		var h: float = n.suelo_en(global_position)
		if is_nan(h):
			continue
		var l := n.to_local(global_position)
		min_r = maxf(min_r, (n.to_global(Vector3(l.x, h, l.z)) - planet_pos).length())
	return min_r


# ¿Es agua lo que hay bajo `dir`? Mar de verdad (no lava) y sin cubierta
# encima: una ciudad, un puesto o una casa sobre el agua se pisan.
func _es_agua(dir: Vector3, radio: float, semilla: float, mar: float, suelo_r: float) -> bool:
	if mar <= 0.0 or str(planet_node.get("planet_type")) == "volcanic":
		return false
	# Cerca del polo el mar esta helado (banquisa, como en el shader): se pisa.
	# El mismo limite que server/mar.js (BANQUISA).
	if absf((planet_node.global_basis.inverse() * dir).normalized().y) > 0.85:
		return false
	if absf(suelo_r - TERRENO.surface_radius(dir, radio, semilla, mar)) > 0.01:
		return false
	return TERRENO.elevation(dir, semilla, radio) < mar


# El margen de colision, a la escala de la PRECISION disponible aqui.
#
# Es el mismo fallo que ya documenta PilotoAPie.gd (_ready): con el margen
# de fabrica -un milimetro- la capsula se queda hundida en el suelo y deja
# de poder moverse en horizontal, con SEIS contactos por fotograma contra la
# misma cara. Alli el motivo era la escala del hangar; aqui es la distancia
# al origen del mundo.
#
# Godot hace la fisica en coma flotante de 32 bits: a 29.500 unidades del
# origen -donde estaba la nave del caso que se reporto- el salto minimo
# entre dos numeros representables vale ~0,0035, o sea TRES VECES el margen.
# El solver no puede colocar el cuerpo con una tolerancia mas fina que la
# resolucion de sus propios numeros: cada pasada de move_and_slide() vuelve
# a encontrar penetracion, agota las seis y descarta el movimiento entero.
#
# Por que solo pasa dentro de la nave y no caminando por el planeta: el piso
# del interior esta INCLINADO (perpendicular a la vertical del sitio, no al
# eje Y del mundo), asi que cada vertice sale de combinar las tres
# coordenadas locales con la base, y al cuantizarse deja de ser un plano —
# queda una escalerilla de milimetros. Con el piso alineado al eje Y las
# coordenadas locales solo se suman al origen y el plano sobrevive entero.
# Medido en banco (tests/interior_camina_diag.gd): lejos y alineado camina,
# cerca e inclinado camina, lejos E inclinado se atasca.
#
# El factor 1,5e-6 son unos doce de esos saltos minimos. Medido en banco
# (tests/interior_margen_diag.gd) a 29.500 unidades: con 1 salto sigue
# atascado, con 3 se arrastra, con 12 camina igual que en el origen.
const MARGEN_MINIMO := 0.09
const MARGEN_POR_UNIDAD := 1.5e-6
# Tope de cordura: mas alla de esto la capsula flotaria visiblemente sobre
# el suelo. Se alcanza a ~80.000 unidades del origen; mas lejos que eso la
# unica salida de verdad es reposicionar el mundo alrededor del jugador, no
# seguir agrandando el margen.
const MARGEN_MAXIMO := 0.14

func _ajusta_margen() -> void:
	var quiero := clampf(global_position.length() * MARGEN_POR_UNIDAD, MARGEN_MINIMO, MARGEN_MAXIMO)
	# Solo se toca si cambia de verdad: es una propiedad que baja al servidor
	# de fisica, y reescribirla cada fotograma con el mismo valor no aporta.
	if absf(safe_margin - quiero) > MARGEN_MINIMO * 0.5:
		safe_margin = quiero


func _update_rotations() -> void:
	var up_vec := up_direction.normalized()

	# Marco de referencia plano: _der_ref viene YA transportado -ver
	# _transporta_der()-, nunca se reconstruye aqui desde un eje fijo.
	var right_ref = _der_ref
	var fwd_ref = up_vec.cross(right_ref).normalized()

	# Orientación plana del cuerpo mediante yaw
	var facing_fwd = (fwd_ref * cos(yaw) + right_ref * sin(yaw)).normalized()
	var facing_right = facing_fwd.cross(up_vec).normalized()
	
	transform.basis = Basis(facing_right, up_vec, -facing_fwd)
	
	# Cabeza/Pivote gira únicamente en pitch alrededor del eje local RIGHT
	pitch_pivot.transform.basis = Basis(Vector3.RIGHT, pitch)

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		if not is_mouse_captured:
			_capture_mouse(true)

	if event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		_capture_mouse(false)

	if is_mouse_captured and event is InputEventMouseMotion:
		# Ratón a la derecha -> Mirar a la derecha (+yaw)
		var sens := Ajustes.f("pie_raton", MOUSE_SENSITIVITY) / maxf(zoom_fov, 1.0)
		yaw += OpcionesControles.raton(event.relative).x * sens
		pitch = clampf(pitch - OpcionesControles.raton(event.relative).y * sens, deg_to_rad(-88.0), deg_to_rad(88.0))
		_update_rotations()

	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_P:
		vista.alterna()

	if event is InputEventKey and event.pressed and (event.keycode == KEY_E or event.keycode == KEY_H):
		ultima_tecla_interact = event.keycode
		emit_signal("interact_pressed")

# Con la vista cenital de la casa (ColocarCasa.gd) las teclas mueven la camara de
# arriba, no al piloto: se queda quieto como si estuviera escribiendo.
var quieto := false

# Que tecla disparo el ultimo interact_pressed: fuera, [E] y [H] embarcan
# igual; dentro de la nave [H] es "a los mandos" y no debe abrir nada.
var ultima_tecla_interact: int = KEY_E

# Nombre y normal de cada colision del ultimo move_and_slide(), para que
# los avisos de mas abajo digan CONTRA QUE se atasca -sin esto, cada
# reporte real obligaba a adivinar si era el terreno de un planeta, un
# edificio de ciudad, o la estructura de una estacion, y la unica forma de
# saberlo era pedirle a quien reporta que probara de nuevo con mas detalle.
func _describe_colisiones() -> String:
	var n := get_slide_collision_count()
	if n == 0:
		return ""
	var partes: Array[String] = []
	for i in range(n):
		var col := get_slide_collision(i)
		var quien := "?"
		var c = col.get_collider()
		if c:
			quien = c.name
			if c.get_parent():
				quien = c.get_parent().name + "/" + quien
		partes.append("%s normal=%s" % [quien, col.get_normal()])
	return "  [" + "; ".join(partes) + "]"


# CRONOMETRO para los bancos de rendimiento (tests/rendimiento_interior.gd):
# con `cronometro = true`, suma en `crono` los microsegundos del
# _physics_process entero y del move_and_slide. Apagado no cuesta nada.
static var cronometro := false
static var crono := {"total": 0, "slide": 0, "n": 0}

func _physics_process(delta: float) -> void:
	if cronometro:
		var t0 := Time.get_ticks_usec()
		_physics_process_de_verdad(delta)
		crono["total"] += Time.get_ticks_usec() - t0
		crono["n"] += 1
	else:
		_physics_process_de_verdad(delta)


func _physics_process_de_verdad(delta: float) -> void:
	var estaba_en_suelo := _en_suelo
	_ajusta_margen()

	# 0. Ajustar altura al relieve del planeta y decidir si se pisa suelo.
	#
	# `planet_node` es "el planeta mas cercano del SISTEMA" (ver
	# ShipController._busca_planeta()), no "el planeta sobre el que estoy
	# parado". En una estacion -que puede estar a decenas de miles de
	# unidades de la superficie de cualquier planeta- eso igual devuelve
	# alguno, y sin este chequeo el piloto usaba su relieve como suelo:
	# gravedad tirando "hacia ese planeta" mientras la colision de verdad
	# de la estacion empuja en su propia normal, un tira y afloja entre dos
	# "abajo" distintos -reportado jugando de verdad, en Jita, nada mas
	# desembarcar en la estacion: saltos y atascos desde el primer
	# fotograma, sin haber entrado siquiera al interior-. UMBRAL_PLANETA
	# descarta el relieve cuando el hueco es demasiado grande para ser el
	# planeta de verdad debajo de los pies -very por encima de cualquier
	# caida real, que ya se resuelve aparte (climbMode/landingMode)-, y cae
	# al detector de suelo normal de Godot, exactamente el mismo camino que
	# ya usa el interior de una nave.
	const UMBRAL_PLANETA := 200.0
	var _usa_relieve_planeta := false
	# DENTRO DE UNA CUEVA (CuevasPlaneta.gd): el interior va bajo tierra en el propio planeta, así que
	# el relieve está POR ENCIMA de los pies y lo de abajo («penetrando el relieve: subir») lo
	# sacaría a la superficie de golpe. Ahí manda la colisión de la roca, con la vertical del planeta.
	var en_cueva := false
	for cueva in get_tree().get_nodes_in_group("cueva_interior"):
		if cueva.has_method("contiene") and cueva.contiene(global_position):
			en_cueva = true
			break
	if en_cueva and is_instance_valid(planet_node):
		var desde_centro: Vector3 = global_position - planet_node.global_position
		if desde_centro.length() > 0.001:
			up_direction = desde_centro.normalized()
	elif is_instance_valid(planet_node):
		var planet_pos: Vector3 = planet_node.global_position
		var to_player: Vector3 = global_position - planet_pos
		var dist: float = to_player.length()
		if dist > 0.001:
			var radial_up := to_player / dist
			var rad_val: float = float(planet_node.get("planet_radius")) if "planet_radius" in planet_node else 7000.0
			var seed_val: float = float(planet_node.get("terrain_seed")) if "terrain_seed" in planet_node else 0.0
			var sea_val: float = float(planet_node.get("sea_level")) if "sea_level" in planet_node else 0.0
			var min_r: float = _suelo_local(_suelo_bajo(radial_up, rad_val, seed_val, sea_val), planet_pos)
			# En el mar el suelo es el FONDO, y con agua de sobra se nada...
			# pero solo EN el agua: de pie sobre la rampa o el casco de la nave
			# amarizada, por encima de la ola, manda el suelo fisico. Con algo
			# de margen al seguir nadando, para que una ola que baja de golpe
			# no lo saque y lo vuelva a meter a cada fotograma.
			var nadaba := nadando
			nadando = false
			var sobre_agua := false
			if _es_agua(radial_up, rad_val, seed_val, sea_val, min_r):
				sobre_agua = true
				var fondo_r := rad_val + TERRENO.terrain_height(radial_up, rad_val, seed_val)
				_fondo_r = fondo_r
				var lava := float(planet_node.get("lava_activity")) if planet_node.get("lava_activity") != null else 0.0
				_lamina_r = min_r + OLAS.altura(planet_node.global_basis.inverse() * radial_up, rad_val, sea_val, seed_val, lava)
				var margen := 1.5 if nadaba else 0.3
				nadando = _lamina_r - fondo_r > PROFUNDIDAD_NADO and dist <= _lamina_r - ALTURA_FLOTE + margen
				min_r = fondo_r
			if not nadando:
				buceo = 0.0
			else:
				# Sin atravesar el fondo.
				buceo = clampf(buceo, 0.0, maxf(0.0, _lamina_r - ALTURA_FLOTE - (_fondo_r + 0.1)))
			var hueco: float = dist - (_lamina_r - ALTURA_FLOTE - buceo if nadando else min_r)
			# Sobre agua honda el fondo puede quedar a mas de UMBRAL_PLANETA: lo
			# que cuenta para saber si el planeta esta debajo es la lamina.
			var hueco_umbral: float = dist - _lamina_r if sobre_agua else hueco
			if hueco_umbral < UMBRAL_PLANETA:
				_usa_relieve_planeta = true
				up_direction = radial_up
				var v_rad := velocity.dot(radial_up)

				if nadando:
					# Flotando: el cuerpo sigue a la ola, sin gravedad (y buceando,
					# a `buceo` metros por debajo).
					var r_obj := _lamina_r - ALTURA_FLOTE - buceo
					var r_nuevo := lerpf(dist, r_obj, 1.0 - exp(-FLOTE_RITMO * delta))
					global_position = planet_pos + radial_up * r_nuevo
					velocity -= radial_up * v_rad
					_en_suelo = true
				elif hueco <= 0.0:
					# Penetrando el relieve: subir a la superficie.
					global_position = planet_pos + radial_up * min_r
					if v_rad < 0.0:
						velocity -= radial_up * v_rad
					_en_suelo = true
				elif hueco <= GROUND_SNAP and estaba_en_suelo and v_rad <= Ajustes.f("pie_salto", JUMP_VELOCITY) * 0.5:
					# Se venia pisando y el hueco es pequeño -bajada suave, o el
					# borde de una plataforma-: pegarse al momento en vez de
					# dejar que la gravedad tarde un fotograma en alcanzarlo. El
					# tope con JUMP_VELOCITY*0.5 es lo que deja despegar al saltar
					# sin que este mismo pegado lo cancele en el acto.
					global_position = planet_pos + radial_up * min_r
					if v_rad < 0.0:
						velocity -= radial_up * v_rad
					_en_suelo = true
				else:
					# Sobre el agua, lo que se pisa es fisico (la rampa, el
					# casco de una nave amarizada): lo dice move_and_slide.
					_en_suelo = is_on_floor() if sobre_agua else false
	if not _usa_relieve_planeta:
		# Sin un planeta de verdad debajo de los pies -el interior de una
		# nave, o una estacion lejos de cualquier superficie-: colision real
		# de verdad (paredes y suelo del propio modelo, o de la estacion).
		# Aqui manda el detector de suelo normal de Godot -relleno por
		# move_and_slide() del fotograma anterior-, no el relieve analitico.
		# `up_direction` se deja tal cual: la vertical correcta ya se fijo
		# al desembarcar (ver true_up en HangarInterior.gd) y no hay ningun
		# planeta relevante que deba corregirla cuadro a cuadro.
		_en_suelo = is_on_floor()

	var up_vec := up_direction.normalized()

	# La base del cuerpo tiene que seguir al horizonte CADA fotograma, no
	# solo cuando se mueve el raton -ver _transporta_der()-.
	_transporta_der(up_vec)
	_update_rotations()

	# 1. Aplicar Gravedad hacia el suelo (-up_vec)
	if not _en_suelo:
		velocity -= up_vec * (gravity * delta)

	# Escribiendo en un campo (el chat, una dedicatoria), las teclas son del
	# campo: si no, escribir "hola" echaba a andar al piloto. Igual que la nave
	# (FlightControls._escribiendo).
	var foco := get_viewport().gui_get_focus_owner()
	var escribiendo: bool = quieto or ModoFoto.activo or (not usar_mando and (foco is LineEdit or foco is TextEdit))

	# 2. Agacharse con C o Ctrl
	var wants_crouch = not escribiendo and (Teclas.pulsada(KEY_C) or Teclas.pulsada(KEY_CTRL)
		or (not usar_mando and Gamepad.boton(JOY_BUTTON_B)))
	# Gamepad: el stick derecho mira (como el raton, pero por segundo).
	if not usar_mando and not quieto:
		Gamepad.marca("pie")
	if not usar_mando and not escribiendo and not UIStyle.hay_modal(get_tree()):
		var giro := Gamepad.mirar(delta) / maxf(zoom_fov, 1.0)
		if giro != Vector2.ZERO:
			yaw += giro.x
			pitch = clampf(pitch - giro.y, deg_to_rad(-88.0), deg_to_rad(88.0))
			_update_rotations()
	if nadando:
		# En el agua la C no agacha: bucea (y Espacio sube, en vez de saltar).
		var baja: bool = bucear_mando > 0 if usar_mando else bool(wants_crouch)
		var sube: bool = bucear_mando < 0 if usar_mando else (not escribiendo
			and (Teclas.pulsada(KEY_SPACE) or Gamepad.boton(JOY_BUTTON_A)))
		var v_buceo := -Ajustes.f("pie_flote", EMPUJE_FLOTE)
		if baja:
			v_buceo = Ajustes.f("pie_buceo", VEL_BUCEO)
		elif sube:
			v_buceo = -Ajustes.f("pie_buceo", VEL_BUCEO)
		buceo = maxf(0.0, buceo + v_buceo * delta)
		wants_crouch = false
	if wants_crouch != is_crouching:
		is_crouching = wants_crouch
		# Viaja en la pose: el servidor le baja la caja de impacto (armas_mano.js).
		NetworkManager.agachado_pie = is_crouching
		var target_y = crouch_head_y if is_crouching else default_head_y
		pitch_pivot.position.y = lerpf(pitch_pivot.position.y, target_y, 14.0 * delta)
		if collision_shape.shape is CapsuleShape3D:
			(collision_shape.shape as CapsuleShape3D).height = 1.2 if is_crouching else 1.8

	# 3. Salto con Espacio
	# ui_accept incluye Intro, que es la tecla del chat: solo cuenta el Espacio.
	var pide_salto := saltar_mando if usar_mando else (not escribiendo
		and Input.is_action_just_pressed("ui_accept") and Teclas.pulsada(KEY_SPACE))
	if not usar_mando and Gamepad.toma_salto() and not escribiendo:
		pide_salto = true
	saltar_mando = false
	if pide_salto and _en_suelo and not is_crouching and not sin_saltar and not nadando:
		velocity += up_vec * Ajustes.f("pie_salto", JUMP_VELOCITY)
		_en_suelo = false

	# 4. Movimiento Horizontal WASD estándar FPS
	var input_dir = Vector2.ZERO
	if usar_mando:
		input_dir = mando
	elif not escribiendo:
		if Teclas.pulsada(KEY_W) or Teclas.pulsada(KEY_UP):
			input_dir.y -= 1.0
		if Teclas.pulsada(KEY_S) or Teclas.pulsada(KEY_DOWN):
			input_dir.y += 1.0
		if Teclas.pulsada(KEY_A) or Teclas.pulsada(KEY_LEFT):
			input_dir.x -= 1.0
		if Teclas.pulsada(KEY_D) or Teclas.pulsada(KEY_RIGHT):
			input_dir.x += 1.0
		input_dir += Gamepad.stick_izq()

	if input_dir.length_squared() > 1.0:
		input_dir = input_dir.normalized()
	# Con el stick a medias se anda despacio (el teclado siempre da 1).
	# Los bancos (usar_mando) siguen como antes: a tope.
	var analogo := 1.0 if usar_mando else clampf(input_dir.length(), 0.0, 1.0)

	# Esprintar con Shift (caminando hacia adelante); con gamepad, L3
	var is_sprinting = not usar_mando and not escribiendo and (Teclas.pulsada(KEY_SHIFT) or Gamepad.corre()) and input_dir.y < 0 and not is_crouching and not sin_correr
	var current_speed = Ajustes.f("pie_agachado", CROUCH_SPEED) if is_crouching else (Ajustes.f("pie_correr", SPRINT_SPEED) if is_sprinting else Ajustes.f("pie_caminar", WALK_SPEED))
	if nadando:
		current_speed = Ajustes.f("pie_nado_rapido", NADO_RAPIDO) if is_sprinting else Ajustes.f("pie_nado", NADO_SPEED)
		is_sprinting = false
	current_speed *= factor_carga

	# Transición dinámica de FOV al esprintar
	esprintando = is_sprinting
	var target_fov = (92.0 if is_sprinting else 85.0) / maxf(zoom_fov, 1.0)
	camera.fov = lerpf(camera.fov, target_fov, (14.0 if zoom_fov > 1.0 else 8.0) * delta)

	# Dirección de movimiento recta (A = Izquierda, D = Derecha, W = Adelante, S = Atrás)
	var fwd = -transform.basis.z
	var right = transform.basis.x
	var move_dir = (right * input_dir.x + fwd * -input_dir.y)
	if move_dir.length_squared() > 0.001:
		move_dir = move_dir.normalized() * analogo
	if nadando and buceo > BUCEO_PENDIENTE and input_dir.y < 0.0:
		# Sumergido, se nada hacia donde se mira: la parte vertical baja o sube.
		buceo = maxf(0.0, buceo - sin(pitch) * current_speed * -input_dir.y * delta)

	# Separar componente vertical y horizontal de velocidad
	var up_mag = velocity.dot(up_vec)
	# VELOCIDAD DE CAIDA, CON TOPE.
	#
	# h_vel esta acotada mas abajo (move_toward hacia current_speed), pero
	# esta componente vertical no lo estaba: se le resta gravity*delta cada
	# fotograma sin freno. Normalmente is_on_floor() la cancela enseguida,
	# pero en una esquina concava del interior de una nave -donde el ancho
	# de pasillo cambia de golpe al entrar a una sala- el personaje puede
	# quedar atascado con is_on_floor() parpadeando a false uno o dos
	# segundos SIN que move_and_slide() lo mueva un centimetro. La gravedad
	# sigue acumulando durante ese rato -medido en banco, hasta 13 m/s tras
	# 1,2 s clavado-, y en cuanto la esquina lo suelta, move_and_slide()
	# proyecta esa velocidad vertical enorme contra la superficie inclinada
	# y la convierte en un salto horizontal de varios metros de un tiron
	# (visto en interior_umbral_diag.gd: 0,79 -> -2,59 en un solo fotograma,
	# justo al cruzar el umbral pasillo-sala). Con un tope de caida a escala
	# humana esa energia nunca llega a acumularse.
	#
	# El tope de arriba faltaba: la misma esquina puede resolver la
	# colision empujando hacia ARRIBA en vez de hacia abajo, y esa
	# velocidad tampoco tenia freno -reportado jugando de verdad: el
	# piloto terminaba muy por encima de los tejados de la ciudad, fuera
	# del interior entero. Las cuatro paredes de respaldo de
	# NaveInterior._paredes_perimetro() solo llegan hasta el techo; un
	# empujon vertical lo bastante fuerte las salta por arriba antes de
	# que ninguna otra red pueda hacer nada. SUBIDA_MAXIMA esta muy por
	# encima de un salto normal (JUMP_VELOCITY=5.2) para no sentirse en el
	# juego, pero muy por debajo de lo que un rebote de esquina llega a
	# acumular.
	up_mag = clampf(up_mag, -CAIDA_MAXIMA, SUBIDA_MAXIMA)
	var h_vel = velocity - up_vec * up_mag

	if move_dir != Vector3.ZERO:
		h_vel = h_vel.move_toward(move_dir * current_speed, 40.0 * delta)
	else:
		h_vel = h_vel.move_toward(Vector3.ZERO, 35.0 * delta)

	velocity = h_vel + up_vec * up_mag

	# 5. Balanceo de cabeza al caminar (Head Bobbing). En tercera persona
	# no: la camara cuelga del brazo, que ya decide donde va.
	if vista.activa:
		pass
	elif _en_suelo and move_dir != Vector3.ZERO and not nadando:
		_bob_time += delta * current_speed
		var bob_offset = sin(_bob_time * Ajustes.f("pie_balanceo_ritmo", BOB_FREQ)) * Ajustes.f("pie_balanceo", BOB_AMP)
		# Suavizado, no asignado a lo bruto: sin esto cada fotograma salta
		# directo al valor del seno y el vaiven se nota picado en vez de
		# fluido, sobre todo si el framerate varia.
		_bob_y = lerpf(_bob_y, bob_offset, clampf(18.0 * delta, 0.0, 1.0))
	else:
		_bob_time = 0.0
		_bob_y = lerpf(_bob_y, 0.0, 10.0 * delta)

	# RED DE SEGURIDAD CONTRA EL "TELETRANSPORTE" DE move_and_slide().
	#
	# El tope de caida de arriba (CAIDA_MAXIMA) evita que la velocidad crezca
	# sin limite, pero no evita el sintoma que de verdad reporta el jugador:
	# en una esquina concava (ver interior_umbral_diag.gd) move_and_slide()
	# puede resolver mal DOS colisiones a la vez y mover la capsula varios
	# metros de golpe en un solo fotograma -medido: 0,79 -> -2,59 en z,
	# cruzando el umbral pasillo-sala-, aunque la velocidad este acotada.
	# Ni caminando ni cayendo al limite (CAIDA_MAXIMA + esprintar) se recorre
	# mas de un metro en un fotograma de fisica; cualquier salto mayor no es
	# movimiento, es el solver reventando contra una costura de la malla.
	#
	# Se RECORTA, no se deshace del todo: la primera version volvia a dejar
	# la posicion y la velocidad IDENTICAS a como estaban antes del
	# fotograma, y con el mismo mando fijo eso reproduce el mismo salto
	# exacto en el fotograma siguiente -un bucle infinito de verdad, medido
	# en banco: miles de fotogramas repitiendo "salto 1,45 m" sin que
	# _frames avance nunca al ritmo real-. Recortar el desplazamiento a
	# SALTO_MAX_FOTOGRAMA en la MISMA direccion dejaba la capsula en un
	# punto distinto cada vez -por poco que sea-, que es lo unico que hace
	# falta para que el solver no repita la misma cuenta dos veces seguidas.
	#
	# 1,2 m dejaba pasar CADENAS de saltos "legales" (0,0-1,2 m cada uno,
	# nunca bastante grande para disparar el aviso el solo) que sumados
	# empujaban al jugador varios metros fuera del piso conocido en menos
	# de un segundo -asi es como esto seguia sacando gente de la nave pese
	# al recorte-. 0,6 m sigue de sobra por encima de cualquier movimiento
	# de verdad (caida al limite + esprintar da como mucho ~0,38 m por
	# fotograma a 60 Hz), pero una cadena de saltos de 0,6 m tarda el doble
	# en acumular la misma distancia, dandole tiempo a la red de abajo
	# (TIEMPO_ATASCO_MAX) a cortarla antes de llegar a ningun borde.
	const SALTO_MAX_FOTOGRAMA := 0.6
	var _pos_antes := global_position
	if cronometro:
		var ts := Time.get_ticks_usec()
		move_and_slide()
		crono["slide"] += Time.get_ticks_usec() - ts
	else:
		move_and_slide()
	var _delta_pos := global_position - _pos_antes
	var _salto := _delta_pos.length()
	if _salto > SALTO_MAX_FOTOGRAMA:
		global_position = _pos_antes + _delta_pos * (SALTO_MAX_FOTOGRAMA / _salto)
		# La energia vertical es la que se acumula sola (gravedad) y la que
		# de verdad puede repetirse identica; la horizontal ya viene acotada
		# por current_speed mas arriba, asi que basta con anular la primera.
		velocity -= up_vec * velocity.dot(up_vec)
		# Aviso con cooldown: sin el, un atasco persistente inunda la
		# consola con miles de lineas por segundo -el propio print ya
		# demostro ser parte del problema en banco-.
		if Time.get_ticks_msec() - _ultimo_aviso_salto_ms > 1000:
			_ultimo_aviso_salto_ms = Time.get_ticks_msec()
			push_warning("[PilotFPSController] move_and_slide() salto %.2f m de golpe; se recorta%s" %
				[_salto, _describe_colisiones()])

	# RED DE SEGURIDAD CONTRA QUEDAR EMBEBIDO EN UNA PARED.
	#
	# Las dos redes de arriba (tope de caida, recorte del salto) evitan la
	# explosion, pero no el otro sintoma reportado: la camara metida DENTRO
	# de la geometria, con la vista partida en dos por un plano de pared
	# pegado al ojo. Pasa cuando move_and_slide() deja la capsula empotrada
	# en una esquina y ahi se queda, en vez de salir disparada -exactamente
	# la esquina concava documentada en interior_umbral_diag.gd, solo que
	# ahora el jugador SIGUE dandole al mando contra ella-.
	#
	# Se guarda la ultima posicion en la que se avanzaba de verdad -en el
	# suelo, sin mas de una colision a la vez- y, si se lleva mas de
	# TIEMPO_ATASCO_MAX sin volver a esas condiciones MIENTRAS se pide
	# movimiento, se vuelve ahi. Exige input activo a proposito: alguien
	# parado quieto a proposito (mirando un panel, hablando) no tiene por
	# que ser "atascado".
	#
	# 1,0 s dejaba tiempo de sobra para que la red de arriba (recorte del
	# salto) fuera empujando al jugador fuera del piso conocido ANTES de
	# reaccionar -reportado en el juego real cruzando pasillo-sala,
	# sala-cabina y cabina-sala, no solo en el banco adversarial-. 0,3 s
	# sigue siendo mas que un tropiezo normal contra una pared (eso ni
	# arranca el contador, ver la condicion de abajo) pero corta una
	# esquina concava mucho antes de que la cadena de saltos recortados
	# llegue a ningun lado.
	#
	# "Buena" es simplemente estar en el suelo. Antes exigia ademas no tocar
	# mas de una superficie a la vez, y eso hacia saltar la red en el caso
	# MAS normal de todos: parado en un rincon (dos paredes a la vez) con el
	# mando apretado contra el. Medido de punta a punta en banco
	# (interior_e2e_caminata.gd, empujando contra la pared): 116 rescates en
	# un rincon del aseo, cada uno un tironcito de ~10 cm hacia atras cada
	# 0,3 s. Apoyado en el suelo contra un rincon no es estar atascado, es
	# haber llegado a la pared.
	#
	# PERO ESTAR EN EL AIRE NO ES ESTAR ATASCADO. Contaba cualquier
	# fotograma sin suelo con el mando pulsado, y un salto dura ~1 s: todo
	# salto en marcha (sobre todo esprintando) acababa devuelto al punto de
	# despegue a los 0,3 s -reportado jugando-. Ahora solo cuenta lo que
	# delata una esquina: que el recorte de arriba haya actuado, o que se
	# este chocando con algo sin avanzar ni la tercera parte de lo pedido.
	# Una caida libre muy larga (mas de CAIDA_LIBRE_MAX) sigue rescatandose:
	# es la otra forma de salirse del piso conocido.
	const TIEMPO_ATASCO_MAX := 0.3
	const CAIDA_LIBRE_MAX := 2.5
	var _h_pedido: float = float(current_speed) * delta
	var _h_hecho := (_delta_pos - up_vec * _delta_pos.dot(up_vec)).length()
	var _sospechoso := _salto > SALTO_MAX_FOTOGRAMA 		or (get_slide_collision_count() > 0 and _h_hecho < _h_pedido * 0.33)
	if _en_suelo:
		_ultima_pos_buena = global_position
		_tiene_pos_buena = true
		_tiempo_atascado = 0.0
		_tiempo_en_aire = 0.0
	elif move_dir != Vector3.ZERO:
		_tiempo_en_aire += delta
		if _sospechoso:
			_tiempo_atascado += delta
		if _tiempo_en_aire > CAIDA_LIBRE_MAX:
			_tiempo_atascado = TIEMPO_ATASCO_MAX + delta
		if _tiempo_atascado > TIEMPO_ATASCO_MAX and _tiene_pos_buena:
			push_warning("[PilotFPSController] atascado %.1f s empujando; se vuelve a la ultima posicion buena%s" %
				[_tiempo_atascado, _describe_colisiones()])
			global_position = _ultima_pos_buena
			velocity = Vector3.ZERO
			_tiempo_atascado = 0.0
			_tiempo_en_aire = 0.0
	else:
		_tiempo_atascado = 0.0
	_mide_cabeceo(delta, up_vec)
	if not vista.activa:
		# Ejes de la CAMARA, con el frente en -Z: el `z` del cabeceo, que
		# mide hacia donde se mira, cambia de signo. Igual que PilotoAPie.
		var d: Vector3 = _cabeceo.desplazamiento
		camera.position = Vector3(d.x, _bob_y + d.y, -d.z)
		var g: Vector3 = _cabeceo.giro
		camera.rotation = g
	vista.orienta(pitch_pivot.position, pitch)
	vista.anima(velocity, _en_suelo, is_crouching, delta, nadando, pitch if buceo > BUCEO_PENDIENTE else 0.0)
	if agua:
		if is_instance_valid(planet_node) and _usa_relieve_planeta:
			agua.actualiza(camera, planet_node)
		else:
			agua.apaga()
	_manda_pose(delta)


# Lo que necesita el movimiento de cabeza, como en PilotoAPie: la
# aceleracion sale de `velocity`. Pisando el suelo no se mira la vertical:
# el pegado al relieve la cambia a saltos todos los fotogramas y la cabeza
# se quedaria subida contra el tope estando quieto.
func _mide_cabeceo(delta: float, up_vec: Vector3) -> void:
	if delta <= 0.0:
		return
	var v := velocity
	if _en_suelo:
		v -= up_vec * v.dot(up_vec)
	var acel := (v - _vel_ant) / delta
	_vel_ant = v
	# El cuerpo mira por su -Z; `yaw` crece girando a la derecha y el muelle
	# quiere la guiñada positiva a la izquierda.
	var mira := -transform.basis.z
	var derecha := transform.basis.x
	var guinada := -(yaw - _yaw_ant) / delta
	_yaw_ant = yaw
	_cabeceo.actualiza(delta, Vector3(
		acel.dot(derecha), acel.dot(up_vec), acel.dot(mira)) / ACEL_CABEZA,
		guinada / GIRO_CABEZA)


# Avisa al servidor de donde esta y hacia donde mira, para que otros
# jugadores vean caminar a este piloto. `-transform.basis.z` es el
# frente -Godot mira por su -Z local- y coincide con `facing_fwd` de
# `_update_rotations()`, asi que no hace falta duplicar ese calculo.
func _manda_pose(delta: float) -> void:
	_reloj_pose_fps += delta
	if _reloj_pose_fps < INTERVALO_POSE_FPS:
		return
	_reloj_pose_fps = 0.0
	if pose_pausada:
		return
	var red := get_node_or_null("/root/NetworkManager")
	if red:
		var pos := global_position
		var mira := -transform.basis.z
		var arriba := transform.basis.y
		if is_instance_valid(pose_frame):
			pos = pose_frame.to_local(global_position)
			if pose_dir_local:
				var inv := pose_frame.global_basis.orthonormalized().inverse()
				mira = inv * mira
				arriba = inv * arriba
		var nado := 0
		if nadando:
			nado = 2 if buceo > BUCEO_PENDIENTE else 1
		red.send_foot_pose(pos, mira, arriba, nado, pitch, buceo,
			linterna != null and linterna.encendida(), pose_interior and is_instance_valid(pose_frame))


func _capture_mouse(capture: bool) -> void:
	is_mouse_captured = capture
	if capture:
		Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)
	else:
		Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)

func _exit_tree() -> void:
	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
