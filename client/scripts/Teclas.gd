class_name Teclas
extends Node
## TECLAS REASIGNABLES (06/11/2026). El juego lee sus teclas a mano (KEY_W, KEY_E...) en
## decenas de scripts. En vez de reescribirlos, esta capa traduce: el jugador dice «la tecla
## del juego W, para mi, en la Z» y
##   - los EVENTOS (los _unhandled_input que miran event.keycode): al pulsar la Z llega una W;
##     al pulsar la W (que ya no es de nada) no llega nada;
##   - las LECTURAS de tecla mantenida: Teclas.pulsada(KEY_W) en vez de Input.is_key_pressed(KEY_W)
##     mira la Z.
## Sin nada reasignado todo pasa igual que siempre. Clase estatica (se resuelve aunque un banco
## precargue un script); el nodo (autoload «TeclasNodo») es el que cambia los eventos y se
## coloca el ULTIMO de la raiz para ver las teclas antes que nadie.
##
## Lo que se reasigna son TECLAS DEL JUEGO, no acciones: la E es «desplazarse a la derecha» a
## los mandos y «usar» a pie, y se mueve entera. Las de ACCIONES son las que salen en el panel
## (OpcionesControles.gd); las de FIJAS no se tocan (Esc, F12, Intro del chat, Tab...).
##
## Se guarda en user://controles.cfg ([teclas] tecla del juego -> la del jugador).

const ARCHIVO := "user://controles.cfg"
## Los eventos que manda esta capa (para no traducirlos otra vez). Los del gamepad son el 77.
const DISPOSITIVO := 78

## [tecla del juego, que hace]. El orden es el del panel.
const ACCIONES := [
	["Moverse", KEY_W, "Adelante (nave) · andar hacia delante · acelerar el speeder"],
	["Moverse", KEY_S, "Atrás (nave) · andar hacia atrás · frenar el speeder"],
	["Moverse", KEY_A, "Alabeo a la izquierda · andar a la izquierda · girar el speeder"],
	["Moverse", KEY_D, "Alabeo a la derecha · andar a la derecha · girar el speeder"],
	["Moverse", KEY_Q, "Desplazarse a la izquierda (nave) · botiquín · girar caja"],
	["Moverse", KEY_E, "Desplazarse a la derecha (nave) · usar · montar o bajar del speeder"],
	["Moverse", KEY_SPACE, "Subir (nave) · saltar · freno del speeder"],
	["Moverse", KEY_CTRL, "Bajar (nave) · agacharse"],
	["Moverse", KEY_SHIFT, "Postcombustión · correr · turbo del speeder"],
	["Moverse", KEY_X, "Freno espacial · quitar pieza (decoración)"],
	["Nave", KEY_B, "Modo de vuelo · carreras · decoración"],
	["Nave", KEY_V, "Acoplado / desacoplado · vivienda · radar del speeder"],
	["Nave", KEY_N, "Control de crucero · taller"],
	["Nave", KEY_G, "G-safe · transpaleta · mover pieza"],
	["Nave", KEY_J, "Nivelar · sacar el speeder · modo obra"],
	["Nave", KEY_Y, "Asistencia atmosférica · estibar caja"],
	["Nave", KEY_L, "Despegar / posarse · linterna"],
	["Nave", KEY_K, "Palanca de salto · almacén de casa"],
	["Nave", KEY_U, "Visor del cristal"],
	["Nave", KEY_EQUAL, "Limitador de velocidad +"],
	["Nave", KEY_MINUS, "Limitador de velocidad −"],
	["Vista", KEY_C, "Cabina / exterior · agacharse · cámara del speeder"],
	["Vista", KEY_P, "1ª / 3ª persona a pie"],
	["A pie", KEY_H, "Levantarse / volver a los mandos · embarcar"],
	["A pie", KEY_F, "Hangar de una ciudad: bajarse de la nave o subir"],
	["A pie", KEY_R, "Escáner · recargar · amarrar caja"],
	["A pie", KEY_O, "Probador de ropa"],
	["A pie", KEY_Z, "Escala del radar del speeder · girar pieza"],
	["A pie", KEY_1, "Arma 1"],
	["A pie", KEY_2, "Arma 2"],
	["A pie", KEY_3, "Arma 3"],
	["A pie", KEY_4, "Arma 4"],
	["Paneles", KEY_I, "Mochila"],
	["Paneles", KEY_T, "Radio (Mayús+T: dedicatoria · Ctrl+T: torre)"],
	["Paneles", KEY_M, "Silenciar la música"],
	["Paneles", KEY_F4, "Mapa galáctico"],
	["Paneles", KEY_F6, "Escuadrón y amigos"],
	["Paneles", KEY_F7, "Misiones"],
	["Paneles", KEY_F8, "Escáner de circuitos"],
	["Combate", KEY_F1, "Láser de combate · minar"],
	["Combate", KEY_F2, "Misil"],
	["Combate", KEY_F3, "Fijar al enemigo más cercano"],
	["Combate", KEY_F5, "Seguro de las armas"],
]
## No se pueden poner a nada: son de los menus, del chat o del sistema.
const FIJAS := [KEY_ESCAPE, KEY_F12, KEY_ENTER, KEY_KP_ENTER, KEY_TAB, KEY_F9, KEY_F10, KEY_F11,
	KEY_ALT, KEY_META, KEY_CAPSLOCK, KEY_PRINT]

## tecla del juego -> la del jugador (solo las cambiadas).
static var puestas: Dictionary = {}
static var _de_fisica: Dictionary = {}       # tecla del jugador -> tecla del juego
static var _cargado := false
## Mientras el panel espera una tecla nueva, no se traduce nada.
static var escuchando := false
## Teclas fisicas pulsadas ahora (de los eventos de verdad, sin los traducidos).
static var _fisicas: Dictionary = {}


# ------------------------------------------------------------ consultas

## La tecla del jugador para la tecla del juego `k` (la misma si no la ha cambiado).
static func de(k: Key) -> Key:
	_carga()
	return puestas.get(k, k)


## Reemplazo de Input.is_key_pressed(k) para las teclas del juego.
static func pulsada(k: Key) -> bool:
	_carga()
	# Lo que mande el gamepad con esta tecla cuenta siempre (Gamepad.gd, fase 2).
	if Gamepad.mantiene(k):
		return true
	if _de_fisica.is_empty():
		return Input.is_key_pressed(k)
	# Con algo cambiado, Input no sirve: los eventos traducidos que manda esta capa tambien
	# marcan su tecla como pulsada (al pulsar la Z, Input da la W por pulsada). Se mira la
	# cuenta propia de teclas FISICAS, sacada de los eventos de verdad.
	return _fisicas.get(puestas.get(k, k), false)


## Nombre legible de una tecla.
static func nombre(k: Key) -> String:
	if k == KEY_NONE:
		return "—"
	return OS.get_keycode_string(k)


## Un banco: ni se leen ni se guardan las teclas del jugador (SIN_TECLAS_JUGADOR, o los
## lanzadores de bancos, que ponen NAVES_DATA).
static func bancos() -> bool:
	return OS.get_environment("NAVES_DATA") != "" or OS.get_environment("SIN_TECLAS_JUGADOR") != ""


# ------------------------------------------------------------ cambiar

## Pone la tecla del jugador `fisica` a la del juego `juego`. Si `fisica` ya era de otra tecla
## del juego, se INTERCAMBIAN (nunca hay dos encima de la misma). Devuelve la del juego que
## cedio la suya, o KEY_NONE.
static func pon(juego: Key, fisica: Key) -> Key:
	_carga()
	if fisica in FIJAS:
		return KEY_NONE
	var antes: Key = de(juego)
	var otra: Key = KEY_NONE
	for a in ACCIONES:
		var g: Key = a[1]
		if g != juego and de(g) == fisica:
			otra = g
			break
	_asigna(juego, fisica)
	if otra != KEY_NONE:
		_asigna(otra, antes)
	_rehace()
	guarda()
	return otra


static func _asigna(juego: Key, fisica: Key) -> void:
	if fisica == juego:
		puestas.erase(juego)
	else:
		puestas[juego] = fisica


## Todas como venian.
static func restaura() -> void:
	_carga()
	puestas.clear()
	_rehace()
	guarda()


static func _rehace() -> void:
	_de_fisica.clear()
	for g in puestas:
		_de_fisica[puestas[g]] = g
	# Las teclas del juego que se han ido dejan su fisica libre (no hace nada), salvo que
	# otra tecla del juego la haya cogido (ya esta arriba).
	for g in puestas:
		if not _de_fisica.has(g):
			_de_fisica[g] = KEY_NONE


static func guarda() -> void:
	# Los bancos no tocan las teclas del jugador.
	if bancos():
		return
	var cfg := ConfigFile.new()
	cfg.load(ARCHIVO)
	if cfg.has_section("teclas"):
		cfg.erase_section("teclas")
	for g in puestas:
		cfg.set_value("teclas", str(int(g)), int(puestas[g]))
	cfg.save(ARCHIVO)


static func _carga() -> void:
	if _cargado:
		return
	_cargado = true
	puestas.clear()
	# Los bancos (sin datos del jugador) siempre con las de serie.
	if bancos():
		_rehace()
		return
	var cfg := ConfigFile.new()
	if cfg.load(ARCHIVO) == OK and cfg.has_section("teclas"):
		for c in cfg.get_section_keys("teclas"):
			puestas[int(c)] = int(cfg.get_value("teclas", c, int(c)))
	_rehace()


# ------------------------------------------------------------ el nodo

func _ready() -> void:
	_carga()
	# El ultimo de la raiz recibe _input el primero: hay que seguir siendolo.
	get_tree().root.child_entered_tree.connect(func(_n): _al_final.call_deferred())
	_al_final.call_deferred()


# Sin foco (Alt+Tab) no llegan las sueltas: nada se queda pulsado.
func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		_fisicas.clear()


func _al_final() -> void:
	var r := get_tree().root
	if get_parent() == r and get_index() != r.get_child_count() - 1:
		r.move_child(self, -1)


func _input(ev: InputEvent) -> void:
	if not (ev is InputEventKey) or escuchando:
		return
	var k := ev as InputEventKey
	if k.device == DISPOSITIVO or k.device == Gamepad.DISPOSITIVO_GP:
		return
	if k.echo == false:
		_fisicas[k.keycode] = k.pressed
	# Escribiendo (el chat, un buscador) las letras son letras.
	var foco := get_viewport().gui_get_focus_owner()
	if foco is LineEdit or foco is TextEdit:
		return
	if _de_fisica.is_empty() or not _de_fisica.has(k.keycode):
		return
	get_viewport().set_input_as_handled()
	var juego: Key = _de_fisica[k.keycode]
	if juego == KEY_NONE:
		return
	var nuevo := k.duplicate() as InputEventKey
	nuevo.keycode = juego
	nuevo.physical_keycode = juego
	nuevo.key_label = juego
	nuevo.unicode = 0
	nuevo.device = DISPOSITIVO
	Input.parse_input_event(nuevo)
