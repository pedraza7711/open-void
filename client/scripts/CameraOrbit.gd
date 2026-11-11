extends Camera3D

# ============================================================
#  CAMARA ORBITAL
#
#  Orbitaba siempre alrededor del eje Y del mundo. Sobre un planeta
#  cuyo "arriba" local es radial, eso deja la camara enterrada bajo
#  el terreno al aterrizar: se veia el suelo de canto y por debajo.
#
#  Aqui el eje de orbita pasa a ser la vertical local cuando la nave
#  esta cerca de un planeta, con transicion suave, y la posicion se
#  fuerza siempre por encima del relieve.
#
#  Con la navegacion manual la camara pasa a ser de PERSECUCION: se
#  coloca detras del morro. Antes su orientacion era independiente del
#  rumbo, asi que la nave avanzaba a 90 grados de donde miraba la
#  camara y el vuelo hacia delante se veia como un deslizamiento
#  lateral o hacia arriba. El raton pilota, ya no orbita.
# ============================================================

const PREDICCION_GAS := preload("res://scripts/PrediccionVuelo.gd")
const CamTerrain = preload("res://scripts/PlanetTerrain.gd")
const CABECEO := preload("res://scripts/Cabeceo.gd")

# Maniobra plena de la nave, para normalizar el movimiento de cabeza.
# Salen de server.js: FLY_THROTTLE_ACCEL y FLY_YAW_RATE.
const ACEL_PLENA := 120.0
const GIRO_PLENO := 1.31   # 75 grados/s en radianes
# FLY_PITCH_RATE y FLY_ROLL_RATE: 85 y 140 grados/s.
const CABECEO_PLENO := 1.48
const ALABEO_PLENO := 2.44
# Cuanto mas se desplaza el ojo en cabina que el muelle a escala 1. Con
# los 11 cm de tope a secas, desde el asiento el efecto casi no se veia;
# el piloto a pie lo lleva multiplicado por la escala del hangar (3,2).
# Con 1,6 seguia sin notarse jugando.
const GANANCIA_CABEZA := 3.0
# Y la inclinacion, que el muelle topa a 2,6 grados: en cabina, con el
# horizonte entero por la cristalera, eso no se percibe.
const GANANCIA_GIRO_CABEZA := 2.5

@export var target_node: Node3D
@export var distance: float = 35.0
@export var min_distance: float = 4.0
@export var max_distance: float = 800.0
@export var sensitivity: float = 0.005
@export var zoom_sensitivity: float = 3.0

# Persecucion: la camara se sitúa detras del morro.
@export var chase_enabled: bool = true
# Suavizado. Rigida se pega demasiado y marea; lenta se queda atras.
@export var chase_follow: float = 6.0
# Altura sobre el eje de la nave, en fracciones de la distancia.
@export var chase_height: float = 0.26
# Punto de mira por delante del morro, para ver adonde se va.
@export var chase_lead: float = 26.0

# --- Mirada libre con el boton derecho ---
# Manteniendolo pulsado, el raton deja de pilotar y gira la camara
# alrededor de la nave. Al soltarlo el encuadre SE QUEDA donde se dejo.
#
# El angulo se guarda relativo al morro, no al mundo: al virar, la camara
# conserva el mismo encuadre respecto a la nave. Guardarlo respecto al
# mundo haria que la vista se deslizase sola en cuanto se girase, que es
# justo lo contrario de "quedarse donde la dejo".
@export var look_sensitivity: float = 0.006
# Velocidad de recentrado al soltar. 0 = no se recentra, se queda donde
# el piloto la deje. Con un valor > 0 vuelve sola detras del morro.
@export var look_return: float = 0.0
# Limites: mas alla de esto la camara se mete dentro de la nave.
const LOOK_YAW_LIMIT := 2.7      # ~155 grados
const LOOK_PITCH_LIMIT := 1.30   # ~75 grados

# Signos de la mirada. Separados y con nombre para poder invertirlos sin
# tocar la geometria, como en los mandos de vuelo.
const LOOK_INVERT_YAW := false
const LOOK_INVERT_PITCH := false

var _look_yaw: float = 0.0
var _look_pitch: float = 0.0
var _inclina: float = 0.0

# --- Vista de cabina ---
# Se alterna con C. La camara pasa a la carlinga y adopta la actitud
# COMPLETA de la nave: cabeceo y alabeo incluidos, que en persecucion se
# amortiguan pero desde dentro tienen que sentirse.
@export var cockpit_enabled: bool = false
# Posicion del ojo del piloto, en el espacio de la nave. El casco mide
# 7.72 x 2.20 x 6.22 y el cristal de la carlinga llega a y = 0.68: el
# ojo va justo por encima, de modo que se ve el morro por delante en
# lugar de la cara interior del fuselaje, que con descarte de caras
# traseras simplemente no se dibuja.
# Adelantado hasta 1.55 y subido a 1.18: a (0.95, 1.15) el morro del
# NOMAD ocupaba el 45% de abajo de la pantalla. Desde aqui asoma como una
# cuña en el borde inferior, que es lo que recuerda que se va dentro de
# una nave sin comerse el paisaje.
const OJO_POR_DEFECTO := Vector3(0.0, 1.18, 1.55)
@export var cockpit_offset: Vector3 = OJO_POR_DEFECTO
@export var cockpit_lead: float = 60.0

var cockpit_mode: bool = false
# La nave a la que se le dijo por ultima vez en que vista esta.
var _nave_avisada: Node3D = null

# Altura a la que la vertical local sustituye por completo a la del mundo.
# Ceñida a la atmosfera: con 1600 el encuadre ya se inclinaba estando en
# el espacio (el punto de aparicion esta a ~1170 del terreno), y ese
# bandazo se percibia como que la camara giraba sola.
const PLANET_INFLUENCE := 700.0
# Holgura minima de la camara sobre el terreno.
const GROUND_CLEARANCE := 9.0

var yaw: float = 0.0
var pitch: float = -0.3
var is_orbiting: bool = false

var _up_vector: Vector3 = Vector3.UP
# Tangente de referencia del acimut, transportada de un fotograma al
# siguiente. Reconstruirla desde un eje fijo del mundo hacia que la base
# entera rotase junto con la vertical local: al acercarse o descender a
# un planeta, el encuadre giraba solo alrededor de la nave.
var _ref_tangent: Vector3 = Vector3.FORWARD
# Temblor de la cabina: reentrada, vuelo rasante y golpes.
var _vibracion = preload("res://scripts/VibracionCabina.gd").new()

# --- Asiento del piloto ---
#
# Las flechas mueven el asiento, y SOLO en vista de cabina: en
# persecucion no hay asiento que mover y la tecla no debe hacer nada.
#   arriba / abajo    suben y bajan el asiento
#   izquierda / derecha   lo adelantan y lo atrasan por su carril
#
# Los topes no son un adorno de seguridad: sin ellos la camara se sale
# de la cabina y se ve el interior del fuselaje desde fuera, que con
# descarte de caras traseras es "nada" -una pantalla medio vacia-. Salen
# de la geometria de CockpitInterior, con holgura:
#   - Adelante para en 0,30. El tablero empieza en 0,61.
#   - Atras para en 0,45. El mamparo esta en 0,98.
#   - Arriba para en 0,30. El techo esta en 0,83.
#   - Abajo para en 0,22, que ya deja el ojo a ras del tablero.
const ASIENTO_MIN := Vector3(0.0, -0.22, -0.45)
const ASIENTO_MAX := Vector3(0.0, 0.30, 0.30)
# Unidades por segundo. Un asiento se acomoda, no se pilota.
const ASIENTO_VELOCIDAD := 0.42
# Donde se guarda, para no tener que acomodarlo en cada partida.
const ASIENTO_ARCHIVO := "user://cabina.cfg"

var _asiento: Vector3 = Vector3.ZERO
var _asiento_sucio: bool = false
var _asiento_guardar: float = 0.0

# --- Acercarse a los paneles (rueda apretada) ---
#
# Desplazamiento del ojo hacia el tablero y campo de vision mas cerrado.
# Las dos cosas a la vez: solo moviendo la cabeza hay que meterla dentro
# del salpicadero para que se lea, y solo cerrando el campo se amplia
# tambien el paisaje, que no es lo que se pide.
const ACERCA_OJO := Vector3(0.0, -0.16, 0.30)
const ACERCA_FOV := 48.0
# Grados que se abre el campo de vision volando rasante a toda velocidad:
# el suelo parece pasar mas deprisa. Poco: mas de diez marea.
const FOV_RASANTE := 7.0
# Cuanto tiembla la camara de persecucion, en multiplos de la vibracion
# de cabina (que va en milimetros y a 40 m de distancia no se veria).
const TEMBLOR_PERSECUCION := 22.0

# --- Seguimiento de persecucion en el marco de la nave ---
# Antes la camara perseguia su punto con un lerp en el MUNDO: el retraso
# crecia con la velocidad (a 200 m/s se quedaba ~33 m mas lejos que a 20) y
# en un frenazo se echaba encima de la nave. Ahora lo que se suaviza es el
# brazo de camara respecto a la nave: la distancia es la misma a cualquier
# velocidad y solo los giros se retrasan. Rapidez del brazo (1/s).
const SEGUIMIENTO := 6.0
# Lo que se aleja el brazo acelerando a fondo (ACEL_PLENA), en fraccion de
# la distancia; frenando se acerca la mitad como mucho. Sin esto, con la
# distancia fija, acelerar no se notaria nada desde fuera.
const RETRASO_ACELERA := 0.10
# Lo que tarda ese alejamiento en llegar y en volver (1/s).
const RETRASO_RITMO := 3.0
# --- Mirar hacia la trayectoria ---
# Con aerodinamica y viento el morro y el rumbo real no coinciden. El punto
# de mira se inclina hacia el vector velocidad para que se VEA el derrape:
# fraccion del angulo morro-velocidad, con un tope para que la nave no se
# salga del encuadre, y solo a partir de cierta velocidad (parado, la
# direccion de la velocidad es ruido).
const MIRA_TRAYECTORIA := 0.6
const MIRA_TRAYECTORIA_MAX := 20.0   # grados
const MIRA_TRAYECTORIA_DESDE := 15.0  # m/s a partir de los que cuenta entera
# SIN_CAMARA_NUEVA=1 vuelve a la persecucion de antes, para comparar.
var _cam_vieja := OS.get_environment("SIN_CAMARA_NUEVA") == "1"
var _brazo_dir := Vector3.ZERO
var _brazo_largo := 0.0
var _retraso := 0.0
var _per_pos_ant := Vector3.ZERO
var _per_vel := Vector3.ZERO
var _per_acel := Vector3.ZERO
var _per_visto := false
# Mirar hacia la curva: un piloto adelanta la cabeza hacia donde gira. Topes
# en radianes (12 y 6 grados) y lo que tarda en llegar (s).
const CURVA_GUINADA := 0.21
const CURVA_CABECEO := 0.10
const CURVA_RITMO := 2.2
# Ultimo giro medido (guiñada, cabeceo), normalizado a la maniobra plena,
# y la mirada a la curva ya suavizada.
var _giro_medido := Vector2.ZERO
var _mira_curva := Vector2.ZERO
# Cuanto tarda. Un salto instantaneo marea; medio segundo largo se siente
# lento cuando se quiere mirar algo de paso.
const ACERCA_RITMO := 6.0

var _acerca_pedido: bool = false
var _acerca: float = 0.0
var _fov_normal: float = 0.0
## Campo de vision en cabina (F9). A 75 grados, como fuera, las pantallas
## laterales se salian del encuadre: "ELO CERCA" por "SUELO CERCA".
static var fov_cabina: float = 82.0

# --- El salto entre sistemas (MotorSalto.gd) ---
# Mientras la mano va a la palanca de salto, en cabina la cabeza baja a
# mirarla (peso 0..1 y donde esta, en el mundo), sin tocar la mirada libre
# del jugador: al soltar vuelve sola. Y al entrar en el hiperespacio el
# campo de vision se abre (grados de mas).
var mirada_salto_punto: Vector3 = Vector3.INF
var mirada_salto_peso: float = 0.0
var fov_salto: float = 0.0
# Cuanto por encima de la palanca queda el centro de la mirada (rad): la
# mano entra por abajo y por el cristal se siguen viendo las estrellas.
const MIRADA_SALTO_ENCIMA := 0.2

# --- Zoom de combate ---
# Cuando la reticula se pone roja (la mira dentro del circulo de adelanto)
# el campo de vision se cierra un poco para ver mejor la nave a la que se
# dispara. Lo pide CombateHUD cada fotograma con zoom_combate().
#
# Un 40 %: de 75 a 45 grados en persecucion, casi el doble de tamaño en
# pantalla. Con un 20 % (60 grados) apenas se notaba: el crucero a 220 m
# seguia siendo una mota dentro de la reticula.
const ZOOM_COMBATE := 0.6
# Entra rapido (un cuarto de segundo) y sale despacio: la reticula entra y
# sale del circulo sin parar al corregir la punteria, y un zoom que la
# siguiera al instante bombearia.
const ZOOM_ENTRA := 4.0
const ZOOM_SALE := 1.6
# Tras salir del rojo aguanta este rato antes de abrirse.
const ZOOM_AGUANTE := 0.6
# El blanco no se deja salir de este margen de la pantalla (fraccion de
# medio campo vertical): si ya estaba cerca del borde, se cierra menos.
const ZOOM_MARGEN := 0.8

var _zoom_rojo: bool = false
var _zoom_blanco: Node3D = null
var _zoom_aguante: float = 0.0
var _zoom: float = 0.0

# --- Movimiento de cabeza en la cabina ---
# Solo en cabina: en persecucion la camara ya se retrasa sola y sumarle
# esto se lee como que el encuadre tiembla.
var _cabeceo = CABECEO.new()
var _cab_pos_ant: Vector3 = Vector3.ZERO
var _cab_vel: Vector3 = Vector3.ZERO
var _cab_vel_ant: Vector3 = Vector3.ZERO
var _cab_acel: Vector3 = Vector3.ZERO
var _cab_adelante: Vector3 = Vector3.ZERO
var _cab_arriba: Vector3 = Vector3.ZERO
var _cab_visto: bool = false

var _planet_node: Node3D = null
var _planet_radius: float = 7000.0
var _planet_seed: float = 0.0
# Radio del fondo de presion si el planeta es un gaseoso (server/gas.js), o
# -1. Alli el suelo no es la capa de nubes: la camara sigue a la nave dentro.
var _planet_gas_fondo: float = -1.0
var _planet_sea: float = 0.0


func _ready() -> void:
	# Wipe del 15/10/2026: lunas de 35-50 km a 200-300 km del planeta. La
	# profundidad es invertida (reverse Z), asi que un alcance largo no cuesta precision.
	far = 800000.0
	_fov_normal = fov
	_carga_asiento()
	# La camara tiene que procesarse DESPUES de las naves.
	#
	# En Main.tscn el nodo de la camara esta declarado antes que el
	# contenedor de naves, asi que por orden de arbol se colocaba usando
	# la posicion de la nave del fotograma ANTERIOR. Medido: el desfase
	# era exactamente el avance de un fotograma, 1.00 veces, a cualquier
	# velocidad. En persecucion el suavizado lo disimula, pero en cabina
	# la camara se iba hacia atras -3 unidades a 180 u/s, mas del doble
	# del propio desplazamiento del asiento- y cuanto mas rapido, peor.
	#
	# En Godot se procesa antes lo que tiene MENOR prioridad.
	process_priority = 100
	update_camera_transform()


## Lo llama CombateHUD cada fotograma: `rojo` si la reticula esta en rojo,
## y la nave a la que se apunta.
func zoom_combate(rojo: bool, blanco: Node3D) -> void:
	_zoom_rojo = rojo
	if rojo and is_instance_valid(blanco):
		_zoom_blanco = blanco


## Avanza el zoom de combate y devuelve el campo de vision final a partir
## del que tocaria sin el (`base`).
func _fov_con_zoom(base: float, delta: float) -> float:
	if delta > 0.0:
		if _zoom_rojo:
			_zoom_aguante = Ajustes.f("cam_zoom_aguante", ZOOM_AGUANTE)
		else:
			_zoom_aguante = maxf(0.0, _zoom_aguante - delta)
		var quiere := _zoom_rojo or _zoom_aguante > 0.0
		_zoom = move_toward(_zoom, 1.0 if quiere else 0.0, (Ajustes.f("cam_zoom_entra", ZOOM_ENTRA) if quiere else Ajustes.f("cam_zoom_sale", ZOOM_SALE)) * delta)
	if _zoom <= 0.0:
		return base
	var sz: float = _zoom * _zoom * (3.0 - 2.0 * _zoom)
	var cerrado := lerpf(base, base * Ajustes.f("cam_zoom_combate", ZOOM_COMBATE), sz)
	# Que el blanco no se salga del cuadro al cerrar.
	if is_instance_valid(_zoom_blanco):
		var hacia: Vector3 = _zoom_blanco.global_position - global_position
		if hacia.length_squared() > 0.01:
			var ang := rad_to_deg((-global_transform.basis.z).angle_to(hacia))
			cerrado = maxf(cerrado, minf(base, 2.0 * ang / ZOOM_MARGEN))
	return cerrado


# La nave necesita saberlo para apagar lo que estorba desde dentro.
func _avisa_a_la_nave() -> void:
	if is_instance_valid(target_node) and target_node.has_method("set_cockpit_view"):
		target_node.set_cockpit_view(cockpit_mode)


## Pone la vista de cabina (`cabina`) o la de persecucion. La usa la C y,
## al sentarse a los mandos desde el interior (HangarInterior._sientate),
## para que el piloto siga en su asiento y no salga a la vista de fuera.
func pon_vista_cabina(cabina: bool) -> void:
	if cabina == cockpit_mode:
		return
	cockpit_mode = cabina
	# Cambiar de vista es un salto de posicion, no un movimiento:
	# sin esto la cabeza sale disparada al entrar en la cabina.
	_cab_visto = false
	_cabeceo.asienta()
	# Y el acercamiento se deshace: salir a persecucion con el
	# campo de vision cerrado deja la vista de fuera mal encuadrada
	# sin que se vea por que.
	_acerca_pedido = false
	_acerca = 0.0
	fov = _fov_normal
	_look_yaw = 0.0
	_look_pitch = 0.0
	_avisa_a_la_nave()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_C:
			# La C tambien agacha al personaje a pie (PilotFPSController) y
			# en el hangar (agacharse no usa tecla, pero caminar por dentro
			# tampoco es volar). Esta camara sigue viva y escuchando aunque
			# nadie la mire: sin este filtro, agacharse en la superficie de
			# un planeta encendia y apagaba la vista de cabina de la nave
			# -lejos, parada- y con ella el volumen de motor y viento
			# (MainManager -> ShipAudio.pon_cabina), sin que el jugador
			# hiciera nada que pareciera relacionado.
			var main := get_node_or_null("/root/Main")
			var a_pie: bool = main != null and (main.get("current_hangar_node") != null
				or (main.get("modo_a_pie") != null and main.modo_a_pie.a_pie())
				or main.get("estacion_sesion") != null)
			if a_pie:
				return
			pon_vista_cabina(not cockpit_mode)
		return

	if event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_MIDDLE:
			# Apretar la rueda acerca la cara a los paneles, y soltarla
			# devuelve el encuadre. Es un GESTO SOSTENIDO y no un
			# interruptor: se usa para leer un numero un segundo, no para
			# volar asi, y un modo que se queda puesto acaba con el piloto
			# pegado al tablero sin saber por que.
			_acerca_pedido = event.pressed
		elif event.button_index == MOUSE_BUTTON_RIGHT:
			is_orbiting = event.pressed
		elif event.button_index == MOUSE_BUTTON_WHEEL_UP:
			distance = clamp(distance - zoom_sensitivity, min_distance, max_distance)
			update_camera_transform()
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			distance = clamp(distance + zoom_sensitivity, min_distance, max_distance)
			update_camera_transform()

	elif event is InputEventMouseMotion and is_orbiting:
		# Girar a la DERECHA debe llevar la vista a la derecha. Rotar
		# alrededor de la vertical local con angulo positivo la lleva a la
		# izquierda, de ahi el signo negativo.
		var dx: float = OpcionesControles.raton(event.relative).x * look_sensitivity
		if LOOK_INVERT_YAW:
			dx = -dx
		_look_yaw = clampf(_look_yaw - dx, -Ajustes.f("cam_mirar_lados", LOOK_YAW_LIMIT), Ajustes.f("cam_mirar_lados", LOOK_YAW_LIMIT))

		var dy: float = OpcionesControles.raton(event.relative).y * look_sensitivity
		if LOOK_INVERT_PITCH:
			dy = -dy
		# Rotar alrededor del eje "derecha de la pantalla" con angulo
		# positivo levanta la vista; arrastrar hacia abajo debe bajarla.
		_look_pitch = clampf(_look_pitch - dy, -Ajustes.f("cam_mirar_arriba", LOOK_PITCH_LIMIT), Ajustes.f("cam_mirar_arriba", LOOK_PITCH_LIMIT))

		# No se recoloca aqui: _process ya corre cada fotograma, y hacerlo
		# con delta 0 da un salto seco en vez de un giro suave.


func _process(delta: float) -> void:
	if target_node:
		# Nave nueva (al saltar de sistema se borran todas y se crea otra):
		# hay que decirle en que vista esta. Si no, en cabina no montaba su
		# avionica y se veian las pantallas del modelo apagadas, sin botones.
		if target_node != _nave_avisada:
			_nave_avisada = target_node
			_avisa_a_la_nave()
		_ajusta_a_la_nave()
		update_camera_transform(delta)


# Cada casco dice donde van los ojos del piloto y desde que distancia
# se le ve entero (ShipController: ojo_cabina, distancia_camara). La
# Freelancer mide 38 m: con los 35 de siempre la camara quedaba dentro
# de ella, y con el ojo del NOMAD, sentado en mitad del casco.
var _nave_ajustada: Node = null
var _distancia_ajustada := 0.0

func _ajusta_a_la_nave() -> void:
	var d := float(target_node.get("distancia_camara")) if target_node.get("distancia_camara") != null else 0.0
	if target_node == _nave_ajustada and d == _distancia_ajustada:
		return
	_nave_ajustada = target_node
	_distancia_ajustada = d
	if d > 0.0:
		min_distance = maxf(min_distance, d * 0.35)
		distance = maxf(distance, d)
	var ojo = target_node.get("ojo_cabina")
	if ojo is Vector3 and ojo != Vector3.INF:
		cockpit_offset = ojo
	var inc = target_node.get("inclina_cabina")
	_inclina = deg_to_rad(float(inc)) if inc != null else 0.0
	# El asiento guardado se cargo antes de saber en que nave: sus topes.
	_asiento = _limita_asiento(_asiento)


# El asiento. Solo se llama desde la rama de cabina, que es lo que hace
# que las flechas no toquen nada en vista de persecucion.
func _mueve_asiento(delta: float) -> void:
	if delta <= 0.0 or ModoFoto.activo:
		return
	var mov := Vector3.ZERO
	if Teclas.pulsada(KEY_UP):
		mov.y += 1.0
	if Teclas.pulsada(KEY_DOWN):
		mov.y -= 1.0
	if Teclas.pulsada(KEY_RIGHT):
		mov.z += 1.0
	if Teclas.pulsada(KEY_LEFT):
		mov.z -= 1.0
	var antes := _asiento
	mueve_asiento(delta, mov)
	if _asiento != antes:
		_asiento_sucio = true
		_asiento_guardar = 1.0
	# Se guarda un segundo despues de SOLTAR, no en cada fotograma:
	# escribir en disco sesenta veces por segundo mientras se acomoda el
	# asiento es absurdo.
	if mov == Vector3.ZERO and _asiento_sucio:
		_asiento_guardar -= delta
		if _asiento_guardar <= 0.0:
			_guarda_asiento()


# Mueve el asiento. `mov` es la direccion: y arriba, z adelante.
#
# Separada del manejador de teclado para poder MEDIRLA: un banco sin
# ventana no tiene teclado. Es la misma costura que `gira()` en el
# piloto a pie.
#
# Y con la guarda de cabina DENTRO, no solo en quien la llama: es la
# unica forma de comprobar que las flechas no hacen nada en vista de
# persecucion, que es la mitad de lo que se pidio.
func mueve_asiento(delta: float, mov: Vector3) -> void:
	if not cockpit_mode or delta <= 0.0 or mov == Vector3.ZERO:
		return
	_asiento += Vector3(0.0, mov.y, mov.z) * ASIENTO_VELOCIDAD * delta
	# El tope, que es lo que impide que la camara se salga de la cabina.
	_asiento = _limita_asiento(_asiento)
	# Ojo: aqui NO se marca para guardar. Lo hace el manejador de
	# teclado, que es el unico camino por el que el jugador mueve el
	# asiento de verdad. Marcarlo aqui hacia que los bancos -que llaman a
	# esta funcion directamente- escribieran user://cabina.cfg, y a
	# partir de ahi TODOS los demas bancos de cabina arrancaban con el
	# asiento corrido: `cabina_actitud` empezo a fallar por 0,198 sin que
	# nadie hubiera tocado la actitud.


# Los topes de la cabina generica (arriba), o los que ponga el casco si
# trae los suyos: en la Freelancer el asiento de verdad se mueve con la
# camara (PilotoSentado.gd), no puede hundirse en el suelo ni meterse en
# el pedestal, y su techo esta mas alto que el de la generica
# (ShipController.asiento_topes).
func _limita_asiento(v: Vector3) -> Vector3:
	var lo := ASIENTO_MIN
	var hi := ASIENTO_MAX
	var topes = target_node.get("asiento_topes") if is_instance_valid(target_node) else null
	if topes is Array and topes.size() == 2:
		lo = topes[0]
		hi = topes[1]
	return v.clamp(lo, hi)


func _carga_asiento() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(ASIENTO_ARCHIVO) != OK:
		return
	var v = cfg.get_value("cabina", "asiento", Vector3.ZERO)
	if v is Vector3:
		# Se vuelve a limitar al cargar: un archivo de otra version, o
		# tocado a mano, no puede meter la camara dentro del fuselaje.
		_asiento = _limita_asiento(v)


func _guarda_asiento() -> void:
	_asiento_sucio = false
	var cfg := ConfigFile.new()
	cfg.load(ASIENTO_ARCHIVO)
	cfg.set_value("cabina", "asiento", _asiento)
	cfg.save(ASIENTO_ARCHIVO)


# Mide lo que necesita el movimiento de cabeza: la aceleracion de la
# nave en los ejes del piloto y a que ritmo esta virando.
#
# La posicion de la nave viene INTERPOLADA de instantaneas del servidor a
# 10 por segundo, asi que derivarla dos veces da picos. Por eso la
# velocidad se suavisa antes de derivarla otra vez, y por eso el muelle
# de la cabeza -que ya es un filtro paso-bajo- absorbe el resto.
#
# El suavizado va con 1 - exp(-k*dt) y no con k*dt: lo segundo da
# resultados distintos segun los fotogramas por segundo, que es
# exactamente lo que el banco del cabeceo comprueba que no pasa.
# ------------------------------------------------------------
#  MIRAR AL OBJETIVO (Alt sostenido, en cabina)
#
#  Como el "padlock" de los simuladores: mientras se mantiene Alt, la mirada
#  libre (_look_yaw, _look_pitch) va sola hacia el objetivo fijado o, si no
#  hay, hacia el destino de la navegacion (MapaMovil.destino: el pasillo, la
#  ruta o el contrato). Al soltar vuelve al frente. Es un gesto sostenido,
#  como acercarse a los paneles: no deja la cabeza girada por sorpresa.
# ------------------------------------------------------------
const MIRA_RITMO := 6.0
var _mirando_objetivo := false


func _mira_objetivo(delta: float, _base: Basis, arriba_n: Vector3, adelante: Vector3, derecha: Vector3) -> void:
	if delta <= 0.0:
		return
	var quiere := Teclas.pulsada(KEY_ALT)
	var donde := Vector3.INF
	if quiere:
		var main := get_node_or_null("/root/Main")
		var obj_id = target_node.get("locked_target_id")
		if main != null and obj_id != null and str(obj_id) != "":
			var n = main.active_ships.get(str(obj_id))
			if n != null and is_instance_valid(n):
				donde = (n as Node3D).global_position
		if donde == Vector3.INF:
			var mapa := get_tree().get_first_node_in_group("mapa_movil")
			var d: Dictionary = mapa.destino(global_position) if mapa else {}
			if d.has("pos"):
				donde = d["pos"]
	var k := 1.0 - exp(-MIRA_RITMO * delta)
	if donde != Vector3.INF:
		var v := (donde - global_position).normalized()
		var l_der := v.dot(derecha)
		var l_arr := v.dot(arriba_n)
		var l_ade := v.dot(adelante)
		# + guiñada es mirar a la IZQUIERDA; + cabeceo, arriba. El cabeceo del
		# ojo ya lleva _inclina sumado: se descuenta.
		var yaw := clampf(atan2(-l_der, l_ade), -Ajustes.f("cam_mirar_lados", LOOK_YAW_LIMIT), Ajustes.f("cam_mirar_lados", LOOK_YAW_LIMIT))
		var pitch := clampf(atan2(l_arr, Vector2(l_der, l_ade).length()) - _inclina, -Ajustes.f("cam_mirar_arriba", LOOK_PITCH_LIMIT), Ajustes.f("cam_mirar_arriba", LOOK_PITCH_LIMIT))
		_look_yaw = lerp_angle(_look_yaw, yaw, k)
		_look_pitch = lerpf(_look_pitch, pitch, k)
		_mirando_objetivo = true
	elif _mirando_objetivo:
		_look_yaw = lerpf(_look_yaw, 0.0, k)
		_look_pitch = lerpf(_look_pitch, 0.0, k)
		if absf(_look_yaw) < 0.01 and absf(_look_pitch) < 0.01:
			_look_yaw = 0.0
			_look_pitch = 0.0
			_mirando_objetivo = false


const CABECEO_TELETRANSPORTE := 400.0

func _mide_cabeceo(delta: float, pos: Vector3, base: Basis) -> void:
	var arriba_n: Vector3 = base.y.normalized()
	var adelante: Vector3 = base.z.normalized()
	var derecha: Vector3 = -base.x.normalized()

	# Un teletransporte (cambio de sistema al saltar, warp) no es un frenazo:
	# se vuelve a empezar la medida. Si no, la cabeza daba un cabezazo al
	# pecho justo en el tunel del salto.
	if delta <= 0.0 or not _cab_visto or pos.distance_to(_cab_pos_ant) > CABECEO_TELETRANSPORTE:
		_cab_visto = true
		_cab_pos_ant = pos
		_cab_adelante = adelante
		_cab_arriba = arriba_n
		_cab_vel = Vector3.ZERO
		_cab_vel_ant = Vector3.ZERO
		_cab_acel = Vector3.ZERO
		_cabeceo.asienta()
		return

	# La velocidad de la FISICA, no la de la posicion dibujada. Lo dibujado
	# lleva encima las correcciones del servidor (el desfase que se apaga
	# solo), el reloj propio de la prediccion y el acelerar/frenar de la cola
	# de paquetes: derivado dos veces, cada uno de esos retoques era un
	# acelerón falso que llevaba la cabeza al tope, y el piloto, el asiento
	# y las pantallas daban saltitos adelante y atras.
	var vel := (pos - _cab_pos_ant) / delta
	if target_node != null and target_node.has_method("velocidad_cabina"):
		vel = target_node.velocidad_cabina()
	_cab_pos_ant = pos
	_cab_vel = _cab_vel.lerp(vel, 1.0 - exp(-12.0 * delta))
	# Y la aceleracion tambien suavizada: lo que queda de ruido entre
	# fotogramas no debe llegar al muelle de la cabeza.
	_cab_acel = _cab_acel.lerp((_cab_vel - _cab_vel_ant) / delta, 1.0 - exp(-10.0 * delta))
	var acel_mundo := _cab_acel
	_cab_vel_ant = _cab_vel

	# Guiñada: positiva girando a la IZQUIERDA. Se mide por cuanto se ha
	# movido el morro hacia la derecha del piloto, que no necesita ningun
	# convenio de signos de matrices.
	var giro_morro := (adelante - _cab_adelante) / delta
	var guinada := -giro_morro.dot(derecha)
	# Cabeceo: cuanto sube el morro. Alabeo: cuanto se va la vertical de la
	# nave hacia su derecha, que es bajar el ala derecha.
	var cabeceo := giro_morro.dot(arriba_n)
	var alabeo := ((arriba_n - _cab_arriba) / delta).dot(derecha)
	_cab_adelante = adelante
	_cab_arriba = arriba_n
	_giro_medido = Vector2(guinada / GIRO_PLENO, cabeceo / CABECEO_PLENO)

	# Normalizado a la maniobra mas fuerte de la nave, que es lo que
	# espera el muelle: el gas da 120 u/s2 y la guiñada 75 grados/s
	# (server.js, FLY_THROTTLE_ACCEL y FLY_YAW_RATE).
	_cabeceo.actualiza(delta, Vector3(
		acel_mundo.dot(derecha),
		acel_mundo.dot(arriba_n),
		acel_mundo.dot(adelante)) / ACEL_PLENA, guinada / GIRO_PLENO,
		Ajustes.f("cam_cabeza_aceleracion", GANANCIA_CABEZA), cabeceo / CABECEO_PLENO, alabeo / ALABEO_PLENO)


# Velocidad y aceleracion de la nave para la persecucion. La de la fisica
# (velocidad_cabina) si la hay: la de la posicion dibujada lleva encima las
# correcciones del servidor y derivada dos veces da acelerones falsos.
func _mide_persecucion(delta: float, pos: Vector3) -> void:
	if delta <= 0.0 or not _per_visto or pos.distance_to(_per_pos_ant) > CABECEO_TELETRANSPORTE:
		_per_visto = true
		_per_pos_ant = pos
		_per_vel = Vector3.ZERO
		_per_acel = Vector3.ZERO
		return
	var vel := (pos - _per_pos_ant) / delta
	if target_node != null and target_node.has_method("velocidad_cabina"):
		vel = target_node.velocidad_cabina()
	_per_pos_ant = pos
	var antes := _per_vel
	_per_vel = _per_vel.lerp(vel, 1.0 - exp(-8.0 * delta))
	_per_acel = _per_acel.lerp((_per_vel - antes) / delta, 1.0 - exp(-6.0 * delta))


# Giro que lleva la mirada desde el morro hacia la velocidad: una fraccion
# del angulo entre los dos, con tope. Volando marcha atras no se gira
# (la velocidad apunta detras de la camara).
func _giro_trayectoria(nose: Vector3) -> Quaternion:
	var v := _per_vel.length()
	if v < 0.5:
		return Quaternion.IDENTITY
	var vd := _per_vel / v
	var c := nose.dot(vd)
	if c > 0.99999 or c < 0.0:
		return Quaternion.IDENTITY
	var eje := nose.cross(vd)
	if eje.length_squared() < 1e-10:
		return Quaternion.IDENTITY
	var ang := acos(clampf(c, -1.0, 1.0))
	var peso := Ajustes.f("cam_mira_trayectoria", MIRA_TRAYECTORIA) \
		* smoothstep(0.0, Ajustes.f("cam_mira_trayectoria_desde", MIRA_TRAYECTORIA_DESDE), v) \
		* smoothstep(0.0, 0.35, c)
	var giro := minf(ang * peso, deg_to_rad(Ajustes.f("cam_mira_trayectoria_max", MIRA_TRAYECTORIA_MAX)))
	return Quaternion(eje.normalized(), giro)


func _find_planet() -> void:
	var main := get_node_or_null("/root/Main")
	if main == null:
		return
	for id in main.active_ships:
		var n = main.active_ships[id]
		if is_instance_valid(n) and n.entity_type == "planet":
			_planet_node = n
			_planet_radius = n.planet_radius
			_planet_seed = n.terrain_seed
			_planet_sea = n.sea_level
			_planet_gas_fondo = n.radio_gas(n.planet_radius) - PREDICCION_GAS.GAS_PROF_FONDO if n.has_method("es_gaseoso") and n.es_gaseoso() else -1.0
			return


# Radio del suelo bajo `n` para la camara: el terreno, o el fondo de un gaseoso.
func _suelo_cam(n: Vector3) -> float:
	if _planet_gas_fondo > 0.0:
		return _planet_gas_fondo
	var r := CamTerrain.surface_radius(n, _planet_radius, _planet_seed, _planet_sea)
	# Junto a una casa el terreno esta allanado (rellenado en parte): la camara no
	# puede quedarse bajo ese relleno.
	var red := get_node_or_null("/root/NetworkManager")
	if red != null and is_instance_valid(_planet_node):
		var casas: Array = red.get_allanados_for_planet(str(_planet_node.get("player_id")))
		if not casas.is_empty():
			r = red.nivela_casas(casas, n, _planet_radius, r)
	return r


# Interpolacion esferica segura entre dos direcciones.
#
# Vector3.slerp construye su eje de giro con el producto vectorial de los
# dos vectores. Casi alineados -el caso normal, la vertical de la camara
# siguiendo a la deseada- ese producto vale ~1e-8 y al normalizarlo la
# cancelacion deja un eje de longitud 0.999 que Godot rechaza, con un
# error por fotograma. Por debajo de ese angulo la recta y el arco son
# indistinguibles, asi que se interpola linealmente.
static func _safe_slerp(from_dir: Vector3, to_dir: Vector3, weight: float) -> Vector3:
	var a := from_dir.normalized()
	var b := to_dir.normalized()
	if a.length_squared() < 0.5 or b.length_squared() < 0.5:
		return b if b.length_squared() > 0.5 else Vector3.UP
	var d := clampf(a.dot(b), -1.0, 1.0)
	# Opuestos: el eje de giro no esta definido y la recta pasa por el
	# origen, asi que no hay nada que normalizar. Se salta al destino.
	if d < -0.999999:
		return b
	# Casi paralelos: recta y arco son indistinguibles.
	if d > 0.999999:
		return a.lerp(b, weight).normalized()
	return a.slerp(b, weight).normalized()


func update_camera_transform(delta: float = 0.0) -> void:
	var target_pos: Vector3 = target_node.global_position if target_node else Vector3.ZERO

	if not is_instance_valid(_planet_node):
		_find_planet()

	# --- Vertical de referencia ---
	#
	# La camara sigue a la NAVE, no al planeta. Antes forzaba su vertical
	# a la radial del planeta: por muy escorada que se dejase la nave, el
	# mundo se enderezaba solo y el encuadre volvia a su sitio de siempre.
	# Ahora, si se suelta con 30 grados de alabeo, el horizonte se ve con
	# 30 grados. La vertical del planeta se sigue usando de reserva -naves
	# automaticas, o antes del primer paquete- y para no enterrar la
	# camara bajo el terreno.
	var desired_up := Vector3.UP
	var near_planet := false
	var sigue_a_la_nave := false

	if target_node:
		var pivote := target_node.get_node_or_null("VisualPivot") as Node3D
		if pivote and target_node.get("manual_flight"):
			var arriba_nave: Vector3 = pivote.global_transform.basis.y
			if arriba_nave.length_squared() > 0.5:
				desired_up = arriba_nave.normalized()
				sigue_a_la_nave = true

	if is_instance_valid(_planet_node):
		var to_ship: Vector3 = target_pos - _planet_node.global_position
		var d := to_ship.length()
		if d > 0.001:
			var n := to_ship / d
			var floor_r: float = _suelo_cam(n)
			var altitude := d - floor_r
			if altitude < PLANET_INFLUENCE:
				near_planet = true
				if not sigue_a_la_nave:
					# Mezcla progresiva para que el giro del encuadre al
					# entrar en la atmosfera no sea un salto brusco.
					var blend: float = clampf(1.0 - altitude / PLANET_INFLUENCE, 0.0, 1.0)
					desired_up = _safe_slerp(Vector3.UP, n, blend)

	if delta > 0.0:
		# Siguiendo a la nave el ritmo es el de su propia actitud: mas
		# lento, el horizonte se queda atras al alabear y parece que la
		# camara resbala.
		var ritmo := 8.0 if sigue_a_la_nave else 3.0
		_up_vector = _safe_slerp(_up_vector, desired_up, clampf(ritmo * delta, 0.0, 1.0))
	else:
		_up_vector = desired_up

	# --- Transporte paralelo de la tangente de referencia ---
	# Reconstruirla desde un eje fijo del mundo hacia que la base entera
	# rotase con la vertical y el encuadre girase solo.
	var tangent := _ref_tangent - _up_vector * _ref_tangent.dot(_up_vector)
	if tangent.length_squared() < 0.000001:
		var fallback := Vector3.RIGHT if absf(_up_vector.x) < 0.9 else Vector3.FORWARD
		tangent = fallback - _up_vector * fallback.dot(_up_vector)
	tangent = tangent.normalized()
	_ref_tangent = tangent
	var bitangent := tangent.cross(_up_vector)

	var look_target := target_pos

	if cockpit_mode and target_node:
		# --- Vista de cabina ---
		#
		# La actitud sale del PIVOTE VISUAL, no del nodo de la nave: el
		# nodo solo lleva guiñada, mientras que el cabeceo y el alabeo
		# viven en el pivote. Usando el nodo, desde la cabina se volaria
		# siempre horizontal por muy inclinada que fuese la nave.
		var pivote := target_node.get_node_or_null("VisualPivot") as Node3D
		var base: Basis = pivote.global_transform.basis if pivote 			else target_node.global_transform.basis

		# Movimiento de cabeza. El ojo NO va clavado a la carlinga: se
		# retrasa al acelerar, se adelanta al frenar y se escora al virar.
		_mide_cabeceo(delta, target_pos, base)

		var arriba_nave: Vector3 = base.y.normalized()
		var adelante: Vector3 = base.z.normalized()
		# La derecha del piloto. Con el morro en +Z y la vertical en +Y,
		# el +X local es el lado IZQUIERDO de la nave, asi que la derecha
		# es -X. Equivocarse aqui escora la cabeza al lado contrario de la
		# curva y se siente rarisimo sin que nada falle.
		var derecha: Vector3 = -base.x.normalized()

		_mueve_asiento(delta)

		# Acercamiento a los paneles. Suavizado en los extremos: arrancar
		# y frenar de golpe se lee como un tiron de la camara.
		if delta > 0.0:
			_acerca = move_toward(_acerca, 1.0 if _acerca_pedido else 0.0,
				Ajustes.f("cam_acerca_ritmo", ACERCA_RITMO) * delta)
		var sa: float = _acerca * _acerca * (3.0 - 2.0 * _acerca)
		fov = _fov_con_zoom(lerpf(fov_cabina + Ajustes.f("cam_fov_rasante", FOV_RASANTE) * _vibracion.rasante, Ajustes.f("cam_acerca_fov", ACERCA_FOV), sa), delta) + fov_salto

		var main := get_node_or_null("/root/Main")
		var fc = main.get("flight_controls") if main != null else null
		_vibracion.actualiza(delta, target_node, fc != null and bool(fc.mandos.get("boost", false)))
		var vb: Vector3 = _vibracion.desplazamiento
		var d: Vector3 = _cabeceo.desplazamiento + vb
		global_position = target_pos 			+ base * (cockpit_offset + _asiento + ACERCA_OJO * sa) 			+ derecha * d.x + arriba_nave * d.y + adelante * d.z

		# La mirada libre gira alrededor de los ejes DE LA NAVE, que es
		# como se mira alrededor sentado dentro de ella.
		var mirar: Vector3 = base.z
		# `_inclina`: la cabeza algo baja por defecto, para que las
		# pantallas del tablero entren en el cuadro (la Freelancer).
		# Mirar hacia la curva: + guiñada es girar a la izquierda y + en
		# _look_yaw es mirar a la izquierda; + cabeceo es morro arriba y + en
		# el cabeceo del ojo es mirar arriba. Mismo signo en los dos casos.
		if delta > 0.0:
			var obj_c := Vector2(clampf(_giro_medido.x, -1.0, 1.0) * Ajustes.f("cam_mira_curva", CURVA_GUINADA),
				clampf(_giro_medido.y, -1.0, 1.0) * Ajustes.f("cam_mira_curva_cabeceo", CURVA_CABECEO))
			_mira_curva = _mira_curva.lerp(obj_c, 1.0 - exp(-Ajustes.f("cam_mira_curva_ritmo", CURVA_RITMO) * delta))
		# Alt sostenido: la cabeza se vuelve hacia el objetivo fijado o el
		# destino de la navegacion, y al soltar vuelve al frente.
		_mira_objetivo(delta, base, arriba_nave, adelante, derecha)
		var cabeceo_ojo := _look_pitch + _inclina + _mira_curva.y
		var guinada_ojo := _look_yaw + _mira_curva.x
		# La palanca de salto: la cabeza baja a mirar la mano que tira.
		if mirada_salto_peso > 0.0 and mirada_salto_punto != Vector3.INF:
			var hacia := (mirada_salto_punto - global_position).normalized()
			var l_der := hacia.dot(derecha)
			var l_ade := hacia.dot(adelante)
			var yaw_p := atan2(-l_der, l_ade)
			var pitch_p := atan2(hacia.dot(arriba_nave), Vector2(l_der, l_ade).length()) + MIRADA_SALTO_ENCIMA
			var w := mirada_salto_peso * mirada_salto_peso * (3.0 - 2.0 * mirada_salto_peso)
			guinada_ojo = lerp_angle(guinada_ojo, yaw_p * 0.8, w)
			cabeceo_ojo = lerpf(cabeceo_ojo, pitch_p, w)
		if guinada_ojo != 0.0 or cabeceo_ojo != 0.0:
			mirar = mirar.rotated(arriba_nave, guinada_ojo)
			var eje_c := mirar.cross(arriba_nave)
			if eje_c.length_squared() > 0.000001:
				mirar = mirar.rotated(eje_c.normalized(), cabeceo_ojo)
			mirar = mirar.normalized()

		# Y la cabeza tambien se inclina. El alabeo va en la vertical de
		# referencia del look_at, que es como se inclina una cabeza sin
		# torcer la direccion de la mirada.
		var g: Vector3 = _cabeceo.giro * Ajustes.f("cam_cabeza_giro", GANANCIA_GIRO_CABEZA) + _vibracion.giro
		var arriba_ojo: Vector3 = arriba_nave
		if g.length_squared() > 0.0:
			mirar = mirar.rotated(arriba_nave, g.y)
			var eje_g := mirar.cross(arriba_nave)
			if eje_g.length_squared() > 0.000001:
				mirar = mirar.rotated(eje_g.normalized(), g.x)
			mirar = mirar.normalized()
			arriba_ojo = arriba_nave.rotated(mirar, g.z)

		look_at(global_position + mirar * cockpit_lead, arriba_ojo)
		return

	# La vibracion tambien fuera de la cabina: el rasante se siente en la
	# vista de persecucion (ver el temblor tras el look_at, al final).
	if target_node and delta > 0.0:
		var main_v := get_node_or_null("/root/Main")
		var fc_v = main_v.get("flight_controls") if main_v != null else null
		_vibracion.actualiza(delta, target_node, fc_v != null and bool(fc_v.mandos.get("boost", false)))
	fov = _fov_con_zoom(_fov_normal + Ajustes.f("cam_fov_rasante", FOV_RASANTE) * _vibracion.rasante, delta) + fov_salto

	if chase_enabled and target_node:
		# --- Camara de persecucion ---
		# El morro de la nave es su eje +Z local.
		var nose: Vector3 = target_node.global_transform.basis.z.normalized()

		# El recentrado automatico esta desactivado por defecto: la mirada
		# se queda donde el piloto la deje.
		if look_return > 0.0 and not is_orbiting and delta > 0.0:
			var vuelta := clampf(look_return * delta, 0.0, 1.0)
			_look_yaw = lerpf(_look_yaw, 0.0, vuelta)
			_look_pitch = lerpf(_look_pitch, 0.0, vuelta)
			if absf(_look_yaw) < 0.001:
				_look_yaw = 0.0
			if absf(_look_pitch) < 0.001:
				_look_pitch = 0.0

		# Direccion de la vista: el morro, girado por la mirada libre.
		var view_dir := nose
		if _look_yaw != 0.0 or _look_pitch != 0.0:
			view_dir = view_dir.rotated(_up_vector, _look_yaw)
			# Eje de cabeceo: el "derecha de la pantalla" de la vista ya
			# guiñada, no un eje fijo, o al mirar hacia atras el cabeceo
			# se invertiria.
			var eje := view_dir.cross(_up_vector)
			if eje.length_squared() > 0.000001:
				view_dir = view_dir.rotated(eje.normalized(), _look_pitch)
			view_dir = view_dir.normalized()

		var desired: Vector3 = target_pos - view_dir * distance + _up_vector * (distance * chase_height)

		if _cam_vieja:
			# Al orbitar activamente con botón derecho, la cámara se fija de forma rígida
			# a la nave para no estirarse ni quedarse atrás al acelerar.
			if is_orbiting or delta <= 0.0:
				global_position = desired
			else:
				global_position = global_position.lerp(desired, clampf(chase_follow * delta, 0.0, 1.0))
		else:
			_mide_persecucion(delta, target_pos)
			var brazo := desired - target_pos
			var largo := brazo.length()
			var dir_b := brazo / largo if largo > 0.001 else -nose
			if is_orbiting or delta <= 0.0 or _brazo_largo <= 0.0:
				_brazo_dir = dir_b
				_brazo_largo = largo
			else:
				var k := 1.0 - exp(-Ajustes.f("cam_seguimiento", SEGUIMIENTO) * delta)
				_brazo_dir = _safe_slerp(_brazo_dir, dir_b, k)
				_brazo_largo = lerpf(_brazo_largo, largo, k)
			# Acelerando, el brazo se alarga un poco; frenando, se acorta.
			var a_morro := _per_acel.dot(nose) / ACEL_PLENA
			var objetivo := clampf(a_morro, -0.5, 1.0) * Ajustes.f("cam_retraso_acelera", RETRASO_ACELERA)
			if is_orbiting or delta <= 0.0:
				_retraso = 0.0
			else:
				_retraso = lerpf(_retraso, objetivo, 1.0 - exp(-Ajustes.f("cam_retraso_ritmo", RETRASO_RITMO) * delta))
			global_position = target_pos + _brazo_dir * (_brazo_largo * (1.0 + _retraso))

		# Al orbitar con botón derecho, el eje de rotación y mirada es el centro de la nave.
		if is_orbiting:
			look_target = target_pos
		elif _cam_vieja:
			look_target = target_pos + view_dir * chase_lead
		else:
			# El giro se aplica a la MIRADA de la camara, no al punto de
			# delante de la nave: girando solo ese punto, a 26 m del morro y
			# con la camara a 40 detras, el encuadre giraba un tercio.
			var mira := target_pos + view_dir * chase_lead - global_position
			look_target = global_position + _giro_trayectoria(nose) * mira
	else:
		var offset: Vector3 = (
			tangent * (distance * cos(pitch) * sin(yaw))
			+ bitangent * (distance * cos(pitch) * cos(yaw))
			+ _up_vector * (distance * sin(-pitch))
		)
		global_position = target_pos + offset

	# --- La camara nunca atraviesa el relieve ---
	#
	# Comprobar solo el punto final no basta: posado en una ladera, el
	# brazo de camara puede pasar por dentro de la colina aunque su
	# extremo quede por encima del suelo. Se recorre el segmento y la
	# camara se acerca hasta el primer punto libre.
	if near_planet and is_instance_valid(_planet_node):
		var origin_local: Vector3 = _planet_node.to_local(target_pos)
		var end_local: Vector3 = _planet_node.to_global(Vector3.ZERO)  # placeholder
		end_local = _planet_node.to_local(global_position)

		var blocked_at := 1.0
		var steps := 8
		for i in range(1, steps + 1):
			var t := float(i) / float(steps)
			var p: Vector3 = origin_local.lerp(end_local, t)
			var pd := p.length()
			if pd < 0.001:
				continue
			var pn := p / pd
			var floor_r: float = _suelo_cam(pn)
			if pd < floor_r + GROUND_CLEARANCE:
				blocked_at = float(i - 1) / float(steps)
				break

		if blocked_at < 1.0:
			var safe_local: Vector3 = origin_local.lerp(end_local, maxf(blocked_at, 0.12))
			global_position = _planet_node.to_global(safe_local)

		# Ademas, nunca por debajo del suelo en su propia vertical.
		var cam_local: Vector3 = _planet_node.to_local(global_position)
		var cd := cam_local.length()
		if cd > 0.001:
			var cn := cam_local / cd
			var min_r: float = _suelo_cam(cn) + GROUND_CLEARANCE
			if cd < min_r:
				global_position = _planet_node.to_global(cn * min_r)

	var look_up := _up_vector
	var dir := (look_target - global_position).normalized()
	if absf(dir.dot(look_up)) > 0.999:
		look_up = tangent
	look_at(look_target, look_up)
	# Temblor de persecucion: solo el del rasante (el resto de la vibracion
	# es de la cabina). Un giro pequeño, no un desplazamiento: moviendo la
	# camara a 40 m se notaria como un tiron del encuadre entero.
	if chase_enabled and _vibracion.rasante > 0.01:
		var gv: Vector3 = _vibracion.giro * Ajustes.f("cam_temblor_persecucion", TEMBLOR_PERSECUCION) * _vibracion.rasante
		rotate_object_local(Vector3.RIGHT, gv.x)
		rotate_object_local(Vector3.UP, gv.y)
		rotate_object_local(Vector3.FORWARD, gv.z * 0.5)
