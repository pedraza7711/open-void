extends CharacterBody3D

# ============================================================
#  EL PILOTO A PIE
#
#  Con la nave estacionada en el fondo del hangar se puede bajar y
#  caminar por dentro, en primera persona. El modelo del hangar ya venia
#  preparado para esto: trae colision de suelo, pasarelas, mezzanina a
#  4,0, cubierta superior a 7,4, muros de 18 y hasta la plataforma del
#  ascensor. Tres niveles caminables sin tener que dibujar nada.
#
#  ARRIBA NO ES +Y DEL MUNDO. El hangar esta enterrado bajo la cubierta
#  de una ciudad que puede estar en cualquier punto de la esfera, asi que
#  la vertical se la da quien lo monta y la gravedad tira hacia ella. Es
#  el mismo problema que ya tienen la lluvia y el ambiente.
#
#  TODO A ESCALA DEL HANGAR. El interior esta escalado, asi que un piloto
#  de 1,8 "de modelo" mide 1,8 x ESCALA en el mundo. Las velocidades y la
#  gravedad van con el mismo factor: si no, caminar por una bahia de 56
#  se siente como arrastrarse.
#
#  ES LOCAL. No se replica: nadie mas ve tu avatar todavia. El servidor
#  sigue teniendo la nave posada, que es la verdad que importa, y bajarse
#  no cambia ni un byte de estado compartido. Cuando haya que verse entre
#  jugadores, esto es lo que habra que replicar.
# ============================================================

const HANGAR := preload("res://scripts/HangarCiudad.gd")
const CABECEO := preload("res://scripts/Cabeceo.gd")
const VISTA_TERCERA := preload("res://scripts/VistaTercera.gd")
const LINTERNA := preload("res://scripts/LinternaPiloto.gd")

# Medidas "de modelo": se multiplican por la escala del hangar.
const ALTURA := 1.80
const RADIO := 0.34
# El ojo va un poco por debajo de la coronilla.
const OJO := 1.66

const VELOCIDAD := 4.2
const VELOCIDAD_CORRIENDO := 7.4
const GRAVEDAD := 16.0
const SALTO := 5.2
# Cuanto tarda en alcanzar la velocidad. Sin rampa, caminar se siente
# como deslizarse: la camara arranca y para en un fotograma.
const ACELERACION := 14.0

# Escalon maximo que sube andando, en unidades de modelo.
#
# Hace falta de verdad: la pasarela que rodea la bahia es un escalon de
# 0,9 y el radio de la capsula es 0,34, asi que sin esto el piloto se
# quedaba clavado contra ella y no podia salir del centro del hangar.
# CharacterBody3D no sube escalones por su cuenta: una capsula solo
# remonta lo que le cabe por su curva inferior.
const ESCALON := 1.05

# Giro de raton vivo, para normalizar el movimiento de cabeza. Un
# barrido rapido pasa de aqui, y entonces el tope hace su trabajo.
const GIRO_PLENO := 2.5

const SENSIBILIDAD := 0.0022
const PITCH_MAXIMO := 1.45

var camara: Camera3D
# Vertical local: hacia donde esta "arriba" en este hangar.
var arriba: Vector3 = Vector3.UP
var _yaw: float = 0.0
var _pitch: float = 0.0
var _escala: float = 1.0
# Base estable para el rumbo. Se transporta en paralelo igual que en la
# lluvia: reconstruirla desde un eje fijo del mundo la haria girar sola.
var _der: Vector3 = Vector3.RIGHT

# Mando de pruebas. Un banco no tiene teclado, y lo que hay que poder
# comprobar -que el suelo sostiene y que las paredes paran- necesita
# CAMINAR de verdad, no teletransportar. Con `usar_mando` el personaje
# lee este vector en vez del teclado.
var usar_mando: bool = false
var mando: Vector2 = Vector2.ZERO

# Cuanto para el siguiente aviso de pose a otros jugadores. A 10/s de
# sobra para que el movimiento se vea fluido en la nave de otro -es el
# mismo orden que ya usa FlightControls para los ejes de vuelo- y sin
# saturar la red con un mensaje por fotograma de fisica (60/s).
const INTERVALO_POSE := 0.1
var _reloj_pose: float = 0.0

# Anclado a algo que se mueve (un tren): mientras `ancla` exista, el piloto va donde ese nodo lo lleve
# -`ancla_local` es su sitio en el espacio del ancla- y la fisica de caminar no corre. Sigue pudiendo
# girar la cabeza y su pose se sigue mandando, asi que los demas ven al avatar viajar.
var ancla: Node3D = null
var ancla_local: Vector3 = Vector3.ZERO


# --- Movimiento de cabeza ---
# La camara no va clavada a la capsula: al arrancar a andar la cabeza se
# queda un poco atras, al parar se adelanta, y al girar se escora.
var _cabeceo = CABECEO.new()
var _vel_ant: Vector3 = Vector3.ZERO
var _yaw_ant: float = 0.0
var _ojo: Vector3 = Vector3.ZERO

# Tercera persona (P): el propio personaje animado, ver VistaTercera.gd.
var vista = null
# La linterna (L), LinternaPiloto.gd.
var linterna = null


func _ready() -> void:
	# Para los pasos y la hierba que se aparta (SonidoAmbiente, ReaccionesSuelo).
	add_to_group("piloto_a_pie")
	_escala = HANGAR.ESCALA

	var forma := CollisionShape3D.new()
	var capsula := CapsuleShape3D.new()
	capsula.height = ALTURA * _escala
	capsula.radius = RADIO * _escala
	forma.shape = capsula
	# El origen del CharacterBody3D queda en los PIES, que es lo comodo
	# para colocarlo sobre un suelo del que se conoce la cota.
	forma.position = Vector3(0.0, capsula.height * 0.5, 0.0)
	add_child(forma)

	# Solo choca con el hangar y con el casco de las naves posadas. Los
	# edificios de la ciudad no tienen cuerpo: si se pusiera a mirar todas
	# las capas, el piloto caeria por el mundo sin encontrar nada.
	collision_layer = 0
	# Y el casco de las naves posadas (ShipController.CAPA_NAVE).
	collision_mask = HANGAR.CAPA_HANGAR | 16

	# Margenes A ESCALA. Los de por defecto -un milimetro- estan pensados
	# para un mundo de metros; aqui el piloto mide tres unidades y el
	# suelo es una losa de media, y con el margen minimo la capsula se
	# quedaba MEDIA LOSA hundida en el suelo y ya no podia moverse en
	# horizontal: seis contactos por fotograma contra la misma cara.
	safe_margin = 0.05 * _escala
	floor_snap_length = 0.6 * _escala
	motion_mode = CharacterBody3D.MOTION_MODE_GROUNDED
	# Sin esto, quedarse quieto en una rampa lo baja resbalando.
	floor_stop_on_slope = true
	floor_max_angle = deg_to_rad(52.0)

	camara = Camera3D.new()
	camara.fov = 75.0
	# Cerca de la cara: dentro del hangar hay barandillas y consolas a
	# medio metro y con el `near` de la nave se atravesarian.
	camara.near = 0.05
	# Tiene que alcanzar la cara LEJANA de la concha de atmosfera: el cielo
	# visto desde el suelo es esa cara. En un planeta de 7 km quedaba a
	# ~3500 mirando al horizonte y 4000 bastaba; en Rens VI (21 km) esta a
	# mas de 20 km, y con 4000 el cielo salia negro desde el horizonte hasta
	# el arco donde la concha cae dentro del alcance. Profundidad invertida
	# en Godot 4: el near pequeño no pierde precision por esto.
	camara.far = 600000.0  # lunas lejanas (wipe del 15/10/2026)
	_ojo = Vector3(0.0, OJO * _escala, 0.0)
	camara.position = _ojo
	add_child(camara)

	vista = VISTA_TERCERA.new()
	vista.monta(self, camara, _escala, collision_mask)
	# Linterna (L), colgada de la camara: ver LinternaPiloto.gd.
	linterna = LINTERNA.new()
	linterna.monta(self, camara, _escala, func(): return _ojo.y)


# Coloca al piloto y le dice cual es su vertical. `mirando` es la
# direccion hacia la que arranca mirando.
func aparece(pos: Vector3, vertical: Vector3, mirando: Vector3) -> void:
	arriba = vertical.normalized()
	global_position = pos
	_der = _base_derecha()
	# El rumbo inicial, en el plano del suelo.
	var plano := mirando - arriba * mirando.dot(arriba)
	if plano.length_squared() > 0.0001:
		plano = plano.normalized()
		var ade := arriba.cross(_der)
		_yaw = atan2(plano.dot(_der), plano.dot(ade))
	_pitch = 0.0
	velocity = Vector3.ZERO
	# Aparecer no es moverse: sin esto la cabeza sale disparada al bajar
	# de la nave, porque el primer fotograma mediria un salto de posicion
	# como si fuera una aceleracion.
	_cabeceo.asienta()
	_vel_ant = Vector3.ZERO
	_yaw_ant = _yaw
	_orienta()


func _base_derecha() -> Vector3:
	var d := _der - arriba * _der.dot(arriba)
	if d.length_squared() < 0.0001:
		var eje := Vector3.RIGHT if absf(arriba.dot(Vector3.RIGHT)) < 0.9 else Vector3.FORWARD
		d = eje.cross(arriba)
	return d.normalized()


func _unhandled_input(evento: InputEvent) -> void:
	if evento is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		gira(OpcionesControles.raton(evento.relative))
	elif evento is InputEventKey and evento.pressed and not evento.echo and evento.keycode == KEY_P:
		vista.alterna()


# Giro de la vista, separado del manejador para poder MEDIRLO.
#
# El manejador exige el raton capturado, y un banco sin ventana no puede
# capturarlo: al intentarlo, Godot en modo headless se queda colgado sin
# decir nada. Es la misma clase de costura que `usar_mando` para caminar.
#
# El signo de la guiñada iba al reves: `mira` se arma como
# ade*cos(yaw) + der*sin(yaw), asi que yaw creciente gira hacia la
# DERECHA, y restar el desplazamiento del raton hacia mirar a la
# izquierda al moverlo a la derecha. En primera persona eso no es un
# detalle: hace el modo injugable, y no da ningun error ni se ve en una
# captura.
func gira(rel: Vector2) -> void:
	_yaw += rel.x * Ajustes.f("hangar_raton", SENSIBILIDAD)
	_pitch = clampf(_pitch - rel.y * Ajustes.f("hangar_raton", SENSIBILIDAD), -PITCH_MAXIMO, PITCH_MAXIMO)


func _physics_process(delta: float) -> void:
	_der = _base_derecha()
	var ade := arriba.cross(_der)

	# Rumbo en el plano del suelo, y la camara ademas cabecea.
	var mira_plano := (ade * cos(_yaw) + _der * sin(_yaw)).normalized()

	if ancla != null and is_instance_valid(ancla):
		global_position = ancla.to_global(ancla_local)
		velocity = Vector3.ZERO
		_orienta()
		vista.anima(Vector3.ZERO, true, false, delta)
		_manda_pose(mira_plano, delta)
		return

	var entrada := Vector2.ZERO
	# Escribiendo en un campo (la dedicatoria de la radio), las teclas son
	# del campo, no de las piernas.
	var escribiendo := ModoFoto.activo or get_viewport().gui_get_focus_owner() is LineEdit 		or get_viewport().gui_get_focus_owner() is TextEdit
	if usar_mando:
		entrada = mando
	elif not escribiendo:
		if Teclas.pulsada(KEY_W):
			entrada.y += 1.0
		if Teclas.pulsada(KEY_S):
			entrada.y -= 1.0
		if Teclas.pulsada(KEY_D):
			entrada.x += 1.0
		if Teclas.pulsada(KEY_A):
			entrada.x -= 1.0
		Gamepad.marca("pie")
		# Gamepad: aqui adelante es +y (al reves que el stick).
		var gp: Vector2 = Gamepad.stick_izq()
		entrada += Vector2(gp.x, -gp.y)
		if not UIStyle.hay_modal(get_tree()):
			var giro: Vector2 = Gamepad.mirar(delta)
			if giro != Vector2.ZERO:
				_yaw += giro.x
				_pitch = clampf(_pitch - giro.y, -PITCH_MAXIMO, PITCH_MAXIMO)
	if entrada.length_squared() > 1.0:
		entrada = entrada.normalized()

	# `lado` es la DERECHA del piloto: con la mirada en -Z y la vertical
	# en +Y, mira.cross(arriba) da +X, que es la derecha en pantalla. Iba
	# restado, asi que la D llevaba a la izquierda y la A a la derecha.
	# Medido en el banco: 2,2 unidades hacia su izquierda pulsando D.
	var lado := mira_plano.cross(arriba).normalized()
	var deseada := (mira_plano * entrada.y + lado * entrada.x)
	var vel := Ajustes.f("hangar_correr", VELOCIDAD_CORRIENDO) if (Teclas.pulsada(KEY_SHIFT) or Gamepad.corre()) else Ajustes.f("hangar_caminar", VELOCIDAD)
	deseada *= vel * _escala

	# Se separa la velocidad en su parte horizontal y su parte vertical:
	# la horizontal la manda el jugador, la vertical la gravedad.
	var v_vert := arriba * velocity.dot(arriba)
	var v_horiz := velocity - v_vert
	v_horiz = v_horiz.move_toward(deseada, Ajustes.f("hangar_aceleracion", ACELERACION) * _escala * delta)

	if is_on_floor():
		if not usar_mando and not escribiendo and (Teclas.pulsada(KEY_SPACE) or Gamepad.boton(JOY_BUTTON_A)):
			v_vert = arriba * Ajustes.f("hangar_salto", SALTO) * _escala
		else:
			# Un poco de empuje contra el suelo: sin el, al bajar una
			# rampa el personaje se despega y baja a saltitos. Poco: con
			# medio metro de empuje se clavaba contra la losa.
			v_vert = -arriba * 0.1 * _escala
	else:
		v_vert -= arriba * Ajustes.f("hangar_gravedad", GRAVEDAD) * _escala * delta

	velocity = v_horiz + v_vert
	up_direction = arriba
	move_and_slide()
	if deseada.length_squared() > 0.01:
		_sube_escalon(deseada.normalized(), delta)
	_mide_cabeceo(delta)
	_orienta()
	vista.anima(velocity, is_on_floor(), false, delta)
	_manda_pose(mira_plano, delta)


# Si la pared que ha frenado al piloto es en realidad un escalon, se sube.
#
# Se comprueba ANTES de mover: que haya hueco libre subiendo, y que desde
# ahi arriba se pueda avanzar. Si cualquiera de las dos falla es una
# pared de verdad y no se toca nada, asi que esto no puede colar al
# personaje a traves de nada.
func _sube_escalon(dir: Vector3, delta: float) -> void:
	if not is_on_wall():
		return
	# El casco de una nave no es un escalon: a escala del hangar el escalon
	# mide 3,4 y el piloto trepaba por el morro hasta el lomo de la nave.
	for i in get_slide_collision_count():
		var otro := get_slide_collision(i).get_collider() as CollisionObject3D
		if otro != null and (otro.collision_layer & 16) != 0:
			return
	var alto := ESCALON * _escala
	var paso := maxf(velocity.length() * delta, RADIO * _escala * 0.5)
	var t := global_transform
	if test_move(t, arriba * alto):
		return
	if not test_move(t.translated(arriba * alto), dir * paso):
		global_position += arriba * alto


# Lo que necesita el movimiento de cabeza. Aqui la aceleracion sale de
# `velocity`, que la lleva el propio cuerpo: no hay que derivar posiciones
# ni suavizar nada, como si hay que hacer con la nave.
func _mide_cabeceo(delta: float) -> void:
	if delta <= 0.0:
		return
	# Pisando el suelo NO se mira la componente vertical.
	#
	# Estando de pie, _physics_process fija cada fotograma un empujoncito
	# contra la losa -0,1 hacia abajo- que la colision cancela acto
	# seguido. Visto como velocidad, eso es un escalon de ida y vuelta
	# todos los fotogramas, o sea una aceleracion hacia abajo constante:
	# la cabeza se quedaba subida contra su tope, quieto y todo, a 0,11
	# del reposo. En el aire si se mira, que ahi caer es caer de verdad.
	var v := velocity
	if is_on_floor():
		v -= arriba * v.dot(arriba)
	var acel_mundo := (v - _vel_ant) / delta
	_vel_ant = v

	var mira := (arriba.cross(_der) * cos(_yaw) + _der * sin(_yaw)).normalized()
	# Su derecha, la misma que usa el desplazamiento lateral.
	var derecha := mira.cross(arriba).normalized()

	# Guiñada positiva a la IZQUIERDA. `_yaw` crece girando a la derecha.
	var guinada := -(_yaw - _yaw_ant) / delta
	_yaw_ant = _yaw

	# Normalizado a lo mas fuerte que da el piloto: su propia rampa de
	# aceleracion, y un giro de raton vivo. Sin normalizar, con las
	# ganancias que le van bien a la nave -que acelera a 120- el piloto
	# no movia la cabeza en absoluto.
	_cabeceo.actualiza(delta, Vector3(
		acel_mundo.dot(derecha),
		acel_mundo.dot(arriba),
		acel_mundo.dot(mira)) / (Ajustes.f("hangar_aceleracion", ACELERACION) * _escala),
		guinada / GIRO_PLENO, _escala)


func _orienta() -> void:
	var ade := arriba.cross(_der)
	var mira := (ade * cos(_yaw) + _der * sin(_yaw)).normalized()
	# El cuerpo solo gira en el plano; el cabeceo es de la camara, o el
	# personaje entero se inclinaria y la capsula dejaria de estar de pie.
	global_basis = Basis(mira.cross(arriba).normalized(), arriba, -mira)
	if vista and vista.activa:
		vista.orienta(_ojo, _pitch)
	elif camara:
		# El desplazamiento va en ejes de la CAMARA, donde el frente es
		# -Z: el `z` del cabeceo, que mide hacia donde se mira, cambia de
		# signo al aplicarlo. Sin cambiarlo, acelerar echaba la cabeza
		# hacia delante en vez de hacia atras.
		var d: Vector3 = _cabeceo.desplazamiento
		camara.position = _ojo + Vector3(d.x, d.y, -d.z)
		var g: Vector3 = _cabeceo.giro
		camara.rotation = Vector3(_pitch + g.x, g.y, g.z)


# Viajando en el subte (anclado al tren): la pose en el marco del tren (CiudadMetro.marco_tren), o {} si no.
func _pose_en_tren(mira_plano: Vector3) -> Dictionary:
	if ancla == null or not is_instance_valid(ancla) or not ancla.has_meta("marco_red"):
		return {}
	var marco = ancla.get_meta("marco_red")
	if not (marco is Node3D) or not is_instance_valid(marco) or not (marco as Node3D).is_inside_tree():
		return {}
	var m := marco as Node3D
	# Su sitio anclado, tal cual (no la posicion fisica, que puede ir un fotograma por detras del tren).
	return {"ciudad": str(ancla.get_meta("subte_ciudad", "")), "pos": m.to_local(ancla.to_global(ancla_local)),
		"mira": (m.global_transform.basis.inverse() * mira_plano).normalized()}


# Avisa al servidor de donde esta y hacia donde mira, para que otros
# jugadores en el mismo hangar lo vean moverse. `mira_plano` ya es el
# rumbo en el plano del suelo -no hace falta el cabeceo de la camara,
# que es solo cosmetico y local-.
func _manda_pose(mira_plano: Vector3, delta: float) -> void:
	_reloj_pose += delta
	if _reloj_pose < INTERVALO_POSE:
		return
	_reloj_pose = 0.0
	# Por ruta y no por su nombre global: asi el script compila tambien
	# cargado desde un banco (--script), donde el autoload aun no existe.
	var red := get_node_or_null("/root/NetworkManager")
	if red:
		red.send_foot_pose(global_position, mira_plano, arriba, 0, _pitch, 0.0,
			linterna != null and linterna.encendida(), false, _pose_en_tren(mira_plano))
