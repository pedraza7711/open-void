extends Node

# ============================================================
#  MANDOS DE VUELO (IFCS, esquema Star Citizen)
#
#  El cliente no mueve la nave: lee los mandos, se los manda al servidor a
#  30 Hz (el IFCS de server/ifcs.js es quien vuela) y la PREDICCION de la
#  nave propia (PrediccionVuelo.gd) los usa en el mismo fotograma para que
#  la respuesta sea inmediata.
#
#  Mandos:
#    Raton ................ cabeceo y guiñada. De serie, como en X4: un
#                           puntero en pantalla; cuanto mas lejos del
#                           centro, mas deprisa gira, y sigue girando
#                           mientras se quede ahi (volver al centro para).
#                           Con raton_vuelo_x4 = 0, la palanca antigua que
#                           vuelve sola al centro.
#    A / D ................ alabeo
#    W / S ................ adelante / atras
#    Q / E ................ desplazamiento lateral
#    Espacio / Ctrl ....... arriba / abajo
#    Mayus ................ postcombustion (gasta reserva)
#    X (mantener) ......... freno espacial
#    V .................... acoplado / DESACOPLADO
#    B .................... modo: precision -> SCM -> NAV
#    N .................... control de crucero
#    G .................... G-safe
#    J .................... nivelar (mantiene alas y morro a nivel)
#    Y .................... asistencia atmosferica (apagada = vuelo realista)
#    + / - , Alt+rueda .... limitador de velocidad (en cabina, la rueda sola)
#    Boton derecho ........ mantener para mirar alrededor sin virar
#    Tab .................. raton entre vuelo y cursor
#
#  TODAS las ordenes pasan por ordena(): es la unica puerta, y es la que
#  llamaran los botones de la cabina. El estado de verdad (modo, limitador,
#  acoplado...) lo devuelve el servidor en cada world_state; lo que se enseña
#  sale de ahi, no de lo que se crea haber pulsado.
# ============================================================

const IFCS := preload("res://scripts/IFCS.gd")

const MOUSE_SENSITIVITY := 0.0065
const INVERT_PITCH := false
const INVERT_YAW := false
# La palanca virtual del raton vuelve sola al centro: sin esto la nave
# seguiria girando tras un unico movimiento.
const MOUSE_DECAY := 9.0
const AXIS_SNAP := 0.015
# Puntero estilo X4: 1 = encendido, 0 = palanca antigua.
const MODO_X4 := 1
# Radio del circulo de mando que se DIBUJA, en fraccion del alto de la
# pantalla: en el borde el giro es maximo.
const X4_RADIO := 0.22
# Cuentas de raton del centro al borde (giro a tope). En cuentas y no en
# pixeles de pantalla: asi cuesta lo mismo a 720p que en 4K. 600 cuentas son
# 1,9 cm a 800 ppp (el arbitro pide 1,5-5 cm: con menos, la nave tiembla con
# el pulso).
const X4_RECORRIDO := 600.0
# Multiplica lo anterior: 2 = la mitad de recorrido.
const X4_SENSIBILIDAD := 1.0
# Zona muerta del centro (fraccion del radio): ahi la nave no gira.
const X4_ZONA_MUERTA := 0.06
# Curva: 1 = lineal; mas, mas fino cerca del centro.
const X4_CURVA := 1.6
# A 60 Hz, y ademas en el acto si cambia una tecla: el servidor aplica cada
# mando desde que llega, y cada fotograma de retraso son metros de diferencia
# con la prediccion (soltar el gas en desacoplado 33 ms tarde son 2 m/s).
const SEND_HZ := 60.0
const TECLAS := ["alabeo", "adelante", "lateral", "vertical", "boost", "freno"]

signal orden_enviada(orden: String, valor)

var mouse_captured: bool = false
var is_enabled: bool = true

# Lo que se esta pidiendo AHORA MISMO, con las claves del IFCS. La prediccion
# lo lee cada fotograma.
var mandos: Dictionary = IFCS.mandos_vacios()
# Numero del ultimo paquete de mandos enviado.
var seq: int = 0
# Cuando se envio cada paquete (seq -> segundos del reloj local): la
# prediccion lo usa para cuadrar el estado del servidor con su historial.
var envios: Dictionary = {}

var _yaw: float = 0.0
var _pitch: float = 0.0
var _send_accum: float = 0.0
# Puntero X4: desplazamiento desde el centro, en fracciones del radio (el
# borde del circulo es 1).
var _puntero: Vector2 = Vector2.ZERO
var _capa_puntero: CanvasLayer
var _dibujo_puntero: Control
var _full_stop: bool = false


func set_flight_enabled(enabled: bool) -> void:
	is_enabled = enabled
	set_process(enabled)
	set_process_unhandled_input(enabled)
	if not enabled:
		_yaw = 0.0
		_pitch = 0.0
		_puntero = Vector2.ZERO
		_full_stop = true
		mandos = IFCS.mandos_vacios()
		_envia()
	# Aqui y no en _process: apagado ya no corre, y el circulo se quedaba
	# pintado al levantarse del asiento.
	_actualiza_dibujo()


func _ready() -> void:
	# Antes que las naves (que van a -100, y la camara a 100): la prediccion
	# lee `mandos` en el _process de la nave, y tienen que ser los de ESTE
	# fotograma, no los del anterior.
	process_priority = -200
	set_process_unhandled_input(true)
	_set_capture(true)
	_crea_dibujo_puntero()


# La unica puerta de las ordenes al IFCS: teclado hoy, cabina mañana.
func ordena(orden: String, valor = null) -> void:
	var red := get_node_or_null("/root/NetworkManager")
	if red and red.has_method("send_ifcs"):
		red.send_ifcs(orden, valor)
	orden_enviada.emit(orden, valor)


func _en_cabina() -> bool:
	var cam := get_viewport().get_camera_3d()
	# La camara del modo foto (y otras) no tiene cockpit_mode: get() da null.
	return cam != null and cam.get("cockpit_mode") == true


func _unhandled_input(event: InputEvent) -> void:
	if not is_enabled:
		return
	# Con un panel abierto (mochila, probador, mapa...) las letras son suyas:
	# antes la N del taller encendia el crucero con el probador delante.
	if UIStyle.hay_modal(get_tree()) and (event is InputEventKey or event is InputEventMouseButton):
		return
	if event is InputEventKey and event.pressed and not event.echo:
		var usada := true
		match event.keycode:
			KEY_TAB:
				_set_capture(not mouse_captured)
			KEY_V:
				ordena("desacoplado")
			KEY_B:
				ordena("modo", "siguiente")
			KEY_N:
				ordena("crucero")
			KEY_G:
				ordena("gsafe")
			KEY_J:
				ordena("nivelar")
			KEY_Y:
				ordena("asistido")
			KEY_EQUAL, KEY_PLUS, KEY_KP_ADD:
				ordena("limitador", "mas")
			KEY_MINUS, KEY_KP_SUBTRACT:
				ordena("limitador", "menos")
			_:
				usada = false
		if usada:
			get_viewport().set_input_as_handled()
		return

	if event is InputEventMouseButton and event.pressed \
			and event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
		# La rueda es el limitador en cabina, o con Alt en cualquier vista
		# (fuera, sin Alt, sigue siendo el zoom de la camara). Con el cursor
		# suelto en cabina es de las pantallas: baja sus listas.
		if _en_cabina() and not mouse_captured and not event.alt_pressed:
			return
		if event.alt_pressed or _en_cabina():
			ordena("limitador", "mas" if event.button_index == MOUSE_BUTTON_WHEEL_UP else "menos")
			get_viewport().set_input_as_handled()
		return

	# Con el boton derecho pulsado el raton gira la CAMARA, no la nave.
	if Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT):
		return

	if event is InputEventMouseMotion and mouse_captured and _x4():
		_puntero += OpcionesControles.raton(event.relative) * Ajustes.f("raton_x4_sensibilidad", X4_SENSIBILIDAD) \
				/ maxf(1.0, Ajustes.f("raton_x4_recorrido", X4_RECORRIDO))
		# Lo que se pasa del borde se tira: volver es inmediato.
		if _puntero.length() > 1.0:
			_puntero = _puntero.normalized()
		return

	if event is InputEventMouseMotion and mouse_captured:
		var px: float = OpcionesControles.raton(event.relative).x * Ajustes.f("raton_vuelo", MOUSE_SENSITIVITY)
		if INVERT_YAW:
			px = -px
		_yaw = clampf(_yaw + px, -1.0, 1.0)
		var py: float = OpcionesControles.raton(event.relative).y * Ajustes.f("raton_vuelo", MOUSE_SENSITIVITY)
		if not INVERT_PITCH:
			py = -py
		_pitch = clampf(_pitch + py, -1.0, 1.0)


func _set_capture(on: bool) -> void:
	mouse_captured = on
	# Al soltar o recoger el raton, el puntero vuelve al centro: si no, al
	# volver de un panel la nave arrancaria girando.
	_puntero = Vector2.ZERO
	_actualiza_dibujo()
	# Sin ventana (bancos) no se captura nada: colgaria Godot.
	if DisplayServer.get_name() == "headless":
		return
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if on else Input.MOUSE_MODE_VISIBLE


static func _eje(pos: Key, neg: Key) -> float:
	var v := 0.0
	if Teclas.pulsada(pos):
		v += 1.0
	if Teclas.pulsada(neg):
		v -= 1.0
	return v


func _process(delta: float) -> void:
	if not is_enabled:
		return
	Gamepad.marca("nave")
	if _x4():
		# Un panel, el modo foto o escribir: el puntero vuelve al centro, para
		# que al acabar la nave no arranque girando sola.
		if _escribiendo():
			_puntero = Vector2.ZERO
		_ejes_x4()
	else:
		var decay: float = clampf(Ajustes.f("raton_vuelo_centra", MOUSE_DECAY) * delta, 0.0, 1.0)
		_yaw = lerpf(_yaw, 0.0, decay)
		_pitch = lerpf(_pitch, 0.0, decay)
		if absf(_yaw) < AXIS_SNAP:
			_yaw = 0.0
		if absf(_pitch) < AXIS_SNAP:
			_pitch = 0.0
	_actualiza_dibujo()

	var m := IFCS.mandos_vacios()
	m["guinada"] = _yaw
	m["cabeceo"] = _pitch
	# A alabea a la izquierda: en el IFCS el alabeo positivo baja el ala
	# izquierda (ver server/ifcs.js). Q y E, desplazamiento lateral.
	m["alabeo"] = _eje(KEY_A, KEY_D)
	m["adelante"] = _eje(KEY_W, KEY_S)
	m["lateral"] = _eje(KEY_E, KEY_Q)
	m["vertical"] = _eje(KEY_SPACE, KEY_CTRL)
	m["boost"] = Teclas.pulsada(KEY_SHIFT)
	m["freno"] = Teclas.pulsada(KEY_X)
	_suma_gamepad(m)
	# Escribiendo en un campo (la dedicatoria de la radio, un buscador),
	# las teclas son del campo: si no, escribir "sad" movia la nave.
	if _escribiendo():
		for k in ["alabeo", "adelante", "lateral", "vertical"]:
			m[k] = 0.0
		m["boost"] = false
		m["freno"] = false
	if absf(m["adelante"]) + absf(m["lateral"]) + absf(m["vertical"]) > 0.0 or m["freno"]:
		_full_stop = false
	var cambia_tecla := false
	for k in TECLAS:
		if m[k] != mandos[k]:
			cambia_tecla = true
	mandos = m

	_send_accum += delta
	if _send_accum < 1.0 / SEND_HZ * 0.95 and not cambia_tecla:
		return
	_send_accum = 0.0
	# Se envia siempre, tambien con todo a cero: el servidor se queda con el
	# ULTIMO mando recibido.
	_envia()


# ------------------------------------------------------------ gamepad

# Se suma a las teclas y al raton (va a la vez, sin modos) y se recorta a
# -1..1. Esquema en Gamepad.gd. El cabeceo va como en un avion de serie
# (empujar el stick = morro abajo); el ajuste lo da la vuelta.
func _suma_gamepad(m: Dictionary) -> void:
	# Con un panel, el modo foto o un campo de texto delante, nada.
	if not Gamepad.conectado() or _escribiendo():
		return
	var izq: Vector2 = Gamepad.cuadrado(Gamepad.stick_izq())
	var der: Vector2 = Gamepad.cuadrado(Gamepad.stick_der())
	var guinada := izq.x
	if INVERT_YAW:
		guinada = -guinada
	var cabeceo := izq.y if Ajustes.i("gamepad_cabeceo_avion", 1) != 0 else -izq.y
	m["guinada"] = clampf(m["guinada"] + guinada, -1.0, 1.0)
	m["cabeceo"] = clampf(m["cabeceo"] + cabeceo, -1.0, 1.0)
	var alabeo := 0.0
	if Gamepad.boton(JOY_BUTTON_LEFT_SHOULDER):
		alabeo += 1.0
	if Gamepad.boton(JOY_BUTTON_RIGHT_SHOULDER):
		alabeo -= 1.0
	m["alabeo"] = clampf(m["alabeo"] + alabeo, -1.0, 1.0)
	m["adelante"] = clampf(m["adelante"] + Gamepad.gatillos(), -1.0, 1.0)
	m["lateral"] = clampf(m["lateral"] + der.x, -1.0, 1.0)
	m["vertical"] = clampf(m["vertical"] - der.y, -1.0, 1.0)
	m["boost"] = m["boost"] or Gamepad.boton(JOY_BUTTON_A)
	m["freno"] = m["freno"] or Gamepad.boton(JOY_BUTTON_X)


# ------------------------------------------------------------ puntero X4

func _x4() -> bool:
	return Ajustes.i("raton_vuelo_x4", MODO_X4) != 0


# Sin foco (Alt+Tab, otra ventana delante) el raton ya no es del juego: si el
# puntero se quedara fuera del centro, la nave seguiria girando sola.
func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_APPLICATION_FOCUS_IN:
		_puntero = Vector2.ZERO


func _radio_x4() -> float:
	var alto := 720.0
	var vp := get_viewport()
	if vp:
		alto = vp.get_visible_rect().size.y
	return maxf(40.0, alto * Ajustes.f("raton_x4_radio", X4_RADIO))


# Del puntero a los ejes: direccion = hacia donde gira, distancia al centro =
# lo deprisa (con zona muerta y curva). Con el boton derecho se mira sin virar.
func _ejes_x4() -> void:
	_yaw = 0.0
	_pitch = 0.0
	if not mouse_captured or Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT) or _escribiendo():
		return
	var d := _puntero.length()
	var zm := clampf(Ajustes.f("raton_x4_zona_muerta", X4_ZONA_MUERTA), 0.0, 0.9)
	if d <= zm:
		return
	var k := pow(clampf((d - zm) / (1.0 - zm), 0.0, 1.0), Ajustes.f("raton_x4_curva", X4_CURVA))
	var dir := _puntero / d
	# Esquina de palanca: el circulo se estira a un cuadrado, para que en
	# diagonal el borde de a tope los dos ejes (con el circulo solo llegaba
	# al 71 % de cada uno). En los ejes no cambia nada.
	var cuadra := 1.0 / maxf(absf(dir.x), absf(dir.y))
	_yaw = clampf(dir.x * k * cuadra, -1.0, 1.0)
	_pitch = clampf(dir.y * k * cuadra, -1.0, 1.0)
	if INVERT_YAW:
		_yaw = -_yaw
	if not INVERT_PITCH:
		_pitch = -_pitch


# Solo con la nave en las manos: sentado a los mandos (is_enabled; a pie,
# en el hangar o en una estacion se apaga), con el raton capturado y sin
# panel ni modo foto delante.
func _puntero_visible() -> bool:
	return is_enabled and _x4() and mouse_captured and not ModoFoto.activo \
			and is_inside_tree() and not UIStyle.hay_modal(get_tree())


func _actualiza_dibujo() -> void:
	if _dibujo_puntero == null:
		return
	_dibujo_puntero.visible = _puntero_visible()
	if _dibujo_puntero.visible:
		_dibujo_puntero.queue_redraw()


func _crea_dibujo_puntero() -> void:
	_capa_puntero = CanvasLayer.new()
	_capa_puntero.layer = 5
	add_child(_capa_puntero)
	_dibujo_puntero = Control.new()
	_dibujo_puntero.set_anchors_preset(Control.PRESET_FULL_RECT)
	_dibujo_puntero.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_dibujo_puntero.visible = false
	_dibujo_puntero.draw.connect(_dibuja_puntero)
	_capa_puntero.add_child(_dibujo_puntero)


# Como en X4: circulo tenue del limite, el de la zona muerta, una linea hasta
# el puntero y el puntero, mas vivo cuanto mas gira.
func _dibuja_puntero() -> void:
	var c := _dibujo_puntero.size * 0.5
	var r := _radio_x4()
	var zm := clampf(Ajustes.f("raton_x4_zona_muerta", X4_ZONA_MUERTA), 0.0, 0.9)
	var base := Color(0.55, 0.85, 1.0)
	_dibujo_puntero.draw_arc(c, r, 0.0, TAU, 96, Color(base, 0.10), 1.5, true)
	_dibujo_puntero.draw_arc(c, r * zm, 0.0, TAU, 32, Color(base, 0.25), 1.0, true)
	var p := c + _puntero * r
	var giro := clampf(Vector2(_yaw, _pitch).length(), 0.0, 1.0)
	var col := Color(base.lerp(Color(1.0, 0.75, 0.35), giro), 0.35 + 0.55 * giro)
	if Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT):
		col = Color(0.7, 0.7, 0.7, 0.35)
	if _puntero.length() > zm:
		_dibujo_puntero.draw_line(c + _puntero.normalized() * r * zm, p, Color(col, col.a * 0.5), 1.5, true)
	# Puntero: un rombo pequeño con la punta hacia donde gira.
	var ang := _puntero.angle() if _puntero.length() * r > 1.0 else -PI * 0.5
	var f := Vector2.from_angle(ang)
	var l := f.orthogonal()
	var pts := PackedVector2Array([p + f * 13.0, p + l * 7.0, p - f * 6.0, p - l * 7.0])
	_dibujo_puntero.draw_colored_polygon(pts, Color(col, col.a * 0.35))
	pts.append(pts[0])
	_dibujo_puntero.draw_polyline(pts, col, 2.0, true)


func _escribiendo() -> bool:
	# En el modo foto las teclas mueven la camara, no la nave.
	if ModoFoto.activo:
		return true
	if UIStyle.hay_modal(get_tree()):
		return true
	var vp := get_viewport()
	if vp == null:
		return false
	var foco := vp.gui_get_focus_owner()
	return foco is LineEdit or foco is TextEdit


func _envia() -> void:
	seq += 1
	envios[seq] = Time.get_ticks_usec() / 1e6
	# Solo hace falta el historial de los ultimos segundos.
	if envios.size() > 240:
		envios.erase(seq - 240)
	var red := get_node_or_null("/root/NetworkManager")
	if red and red.has_method("send_mandos_vuelo"):
		red.send_mandos_vuelo(mandos, seq, _full_stop)
