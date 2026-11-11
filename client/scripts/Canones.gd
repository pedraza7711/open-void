extends Node
## Los cañones de la nave propia: se apunta con el morro.
##
## Mantener el clic izquierdo con el raton en modo vuelo (el de siempre;
## [Tab] lo suelta) dispara hacia donde mira la nave, cinco veces por
## segundo, alternando cañon. El servidor (server/disparos.js) vuela cada
## proyectil y decide si pega; aqui se hace lo que tiene que ser inmediato:
##
##  - El proyectil propio se DIBUJA al pulsar, sin esperar al servidor: con
##    100-200 ms de ida y vuelta el cañon parece encasquillado. El eco del
##    servidor (s_disparo) se reconoce por `cseq` y no se dibuja dos veces.
##  - La ASISTENCIA DE PUNTERIA: si el morro pasa a menos de `cono_asistencia`
##    del punto de adelanto de una nave, el disparo va a ese punto. La
##    direccion corregida es la que se manda, y el servidor la valida.
##  - El PUNTO DE ADELANTO de cada blanco, que pinta el HUD: donde hay que
##    apuntar para que el proyectil y la nave coincidan. La velocidad de
##    cada nave se estima aqui, de como se mueve en pantalla.
##  - `tv`, el instante del servidor que se esta viendo, para que el
##    servidor pruebe el disparo contra eso (compensacion de retardo).

const VELOCIDAD := 450.0          # igual que CANON.velocidad en disparos.js
const VIDA := 0.9
const CADENCIA := 0.2
const CAP_COSTE := 1.6
const ALCANCE := VELOCIDAD * VIDA
# Variable y no constante: los bancos la abren para probar la cadena entera
# sin tener que pilotar hasta encarar al blanco.
var cono_asistencia := deg_to_rad(3.5)
# Lo que va el dibujo de las naves ajenas por detras del ultimo estado del
# servidor: interpola entre fotos de 100 ms (ShipController, _snap_span).
const RETRASO_VISTA_MS := 100.0

var main: Node = null             # MainManager
var fx: Node = null               # CombateFX

var _espera := 0.0
var _lado := 0
var _cseq := 0
var _apretado_antes := false
var _gatillo_mudo := false
# id -> {p: Vector3, v: Vector3}: la velocidad estimada de cada nave.
var _seguimiento: Dictionary = {}


func _process(delta: float) -> void:
	_espera = maxf(0.0, _espera - delta)
	_sigue_naves(delta)
	var apretado := Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)
	# Un clic que empieza sobre un boton de las pantallas es para el boton:
	# el gatillo queda mudo hasta soltarlo.
	if apretado and not _apretado_antes and _senala_pantalla():
		_gatillo_mudo = true
	if not apretado:
		_gatillo_mudo = false
	_apretado_antes = apretado
	if not puede_disparar() or _gatillo_mudo:
		return
	if apretado and _espera <= 0.0:
		_dispara()


## Si la mira esta sobre algo pulsable de la avionica de la nave propia.
func _senala_pantalla() -> bool:
	if main == null or not is_instance_valid(main.local_ship_node):
		return false
	var av = main.local_ship_node.get("_avionica")
	return av != null and is_instance_valid(av) and str(av.get("_senalado")) != ""


## Con el raton capturado para volar, en vuelo y con la nave propia.
func puede_disparar() -> bool:
	if main == null or not is_instance_valid(main.local_ship_node):
		return false
	var fc = main.get("flight_controls")
	if fc == null or not fc.mouse_captured or not fc.is_enabled:
		return false
	# Con el seguro puesto el gatillo no hace nada (el servidor tampoco
	# dejaria salir el disparo: c_armamento).
	if not bool(main.local_ship_node.get("armado")):
		return false
	return en_vuelo()


func en_vuelo() -> bool:
	if main == null or not is_instance_valid(main.local_ship_node):
		return false
	var nave: Node3D = main.local_ship_node
	if bool(nave.get("is_landed")):
		return false
	if main.current_hangar_node != null or main.estacion_sesion != null:
		return false
	return not (main.modo_a_pie != null and main.modo_a_pie.a_pie())


## Hacia donde mira el morro que se ve (la actitud predicha).
func morro() -> Vector3:
	var nave: Node3D = main.local_ship_node
	var piv = nave.get("visual_pivot")
	if piv is Node3D:
		return (piv as Node3D).global_transform.basis.z.normalized()
	return nave.global_transform.basis.z.normalized()


func boca(lado: int) -> Vector3:
	var nave: Node3D = main.local_ship_node
	var c = nave.get("cannon_left") if lado == 0 else nave.get("cannon_right")
	if c is Node3D and is_instance_valid(c):
		return c.global_position
	return nave.global_position + morro() * 3.0


func _dispara() -> void:
	var nave: Node3D = main.local_ship_node
	if float(nave.get("cap_energy")) < CAP_COSTE:
		return
	_espera = CADENCIA
	_lado = 1 - _lado
	_cseq += 1
	var o := boca(_lado)
	var d := direccion_asistida(o)
	if fx:
		fx.disparo_propio(o, d, VELOCIDAD, VIDA, _cseq)
	NetworkManager.send_disparo(o, d, _instante_visto(), _cseq)


## El morro, o el punto de adelanto de la nave mas alineada si queda dentro
## del cono de asistencia.
func direccion_asistida(o: Vector3) -> Vector3:
	var f := morro()
	var mejor := f
	var mejor_ang := cono_asistencia
	for id in main.active_ships:
		var n = main.active_ships[id]
		if not _es_blanco(id, n):
			continue
		var p = punto_adelanto(n, o)
		if p == null:
			continue
		var hacia: Vector3 = (p - o)
		if hacia.length() > ALCANCE * 1.05:
			continue
		var ang := f.angle_to(hacia)
		if ang < mejor_ang:
			mejor_ang = ang
			mejor = hacia.normalized()
	return mejor


## Donde hay que apuntar, desde `o`, para darle a `n`. null si no se puede.
func punto_adelanto(n: Node3D, o: Vector3):
	if not is_instance_valid(n):
		return null
	var v: Vector3 = velocidad_de(n)
	var r := n.global_position - o
	var a := v.length_squared() - VELOCIDAD * VELOCIDAD
	var b := 2.0 * r.dot(v)
	var c := r.length_squared()
	var disc := b * b - 4.0 * a * c
	if disc < 0.0 or absf(a) < 0.0001:
		return null
	var s := sqrt(disc)
	var t1 := (-b - s) / (2.0 * a)
	var t2 := (-b + s) / (2.0 * a)
	var t := minf(t1, t2) if minf(t1, t2) > 0.0 else maxf(t1, t2)
	if t <= 0.0:
		return null
	return n.global_position + v * t


func velocidad_de(n: Node3D) -> Vector3:
	for id in _seguimiento:
		if _seguimiento[id]["n"] == n:
			return _seguimiento[id]["v"]
	return Vector3.ZERO


## Las naves que se pueden tomar como blanco: pilotos y NPC, visibles, no
## la propia.
func _es_blanco(id: String, n) -> bool:
	if id == NetworkManager.local_player_id or not is_instance_valid(n) or not n.visible:
		return false
	var t := str(n.get("entity_type"))
	return t == "ship" or t == "npc"


## La velocidad de cada nave, de su movimiento dibujado, suavizada: un
## fotograma suelto miente mucho (las fotos del servidor llegan a saltos).
func _sigue_naves(delta: float) -> void:
	if main == null or delta <= 0.0:
		return
	var vistos := {}
	for id in main.active_ships:
		var n = main.active_ships[id]
		if not _es_blanco(id, n):
			continue
		vistos[id] = true
		var p: Vector3 = n.global_position
		if not _seguimiento.has(id) or _seguimiento[id]["n"] != n:
			_seguimiento[id] = {"n": n, "p": p, "v": Vector3.ZERO}
			continue
		var s: Dictionary = _seguimiento[id]
		var v: Vector3 = (p - s["p"]) / delta
		# Un salto (curvatura, reaparicion) no es una velocidad.
		if v.length() < 600.0:
			s["v"] = s["v"].lerp(v, clampf(delta * 6.0, 0.0, 1.0))
		s["p"] = p
	for id in _seguimiento.keys():
		if not vistos.has(id):
			_seguimiento.erase(id)


## El instante del servidor que se esta viendo de las naves ajenas.
func _instante_visto() -> float:
	return Time.get_unix_time_from_system() * 1000.0 + NetworkManager.reloj_servidor_ms - RETRASO_VISTA_MS
