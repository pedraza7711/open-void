extends SceneTree

# Caminar por el hangar:
#
#     "E:/godot naves/Godot_v4.7.2-stable_win64.exe" --headless \
#         --path "E:/naves mmo/client" --script tests/pie_juego.gd
#
# Lo que se comprueba es que el suelo SOSTIENE y que las paredes PARAN,
# y sobre todo que las dos cosas siguen valiendo con la vertical
# inclinada. Esto ultimo es lo que importa de verdad: el hangar esta
# enterrado bajo la cubierta de una ciudad que puede estar en cualquier
# punto de la esfera, asi que "arriba" casi nunca es +Y del mundo. Un
# personaje que diera por hecho el +Y funcionaria perfectamente en una
# ciudad del polo y atravesaria el suelo en todas las demas, y eso no da
# ningun error: simplemente se cae al vacio.
#
# Se camina de verdad, con el mando de pruebas del personaje, en vez de
# teletransportarlo: colocar la capsula ya dentro de una pared no prueba
# que la pared pare a nadie.

const Hangar = preload("res://scripts/HangarCiudad.gd")
const Piloto = preload("res://scripts/PilotoAPie.gd")

# Verticales a probar. La primera es el caso comodo; las otras dos son
# ciudades en el costado y casi en las antipodas.
const VERTICALES := [
	Vector3(0.0, 1.0, 0.0),
	Vector3(0.82, 0.31, -0.48),
	Vector3(-0.35, -0.62, 0.70),
]

var fallos := 0
var _casos: Array = []
var _idx := -1
var _reloj := 0
var _hangar: Node3D = null
var _piloto: CharacterBody3D = null
var _mundo: Node3D = null
var _fase := ""
var _y0 := 0.0
var _r0 := 0.0
var _pos_lado: Vector3 = Vector3.ZERO
var _der_lado: Vector3 = Vector3.RIGHT
var _avance_lado := 0.0


func comprueba(nombre: String, cond: bool, detalle: String = "") -> void:
	if cond:
		print("  OK   ", nombre, "   ", detalle)
	else:
		fallos += 1
		print("  MAL  ", nombre, "   ", detalle)


func _initialize() -> void:
	_mundo = Node3D.new()
	get_root().add_child(_mundo)
	for v in VERTICALES:
		_casos.append(v)


# Todo por FOTOGRAMAS de fisica: caminar es fisica, y forzarla a mano
# saltandose move_and_slide no probaria nada de lo que se quiere probar.
func _process(_d: float) -> bool:
	_reloj += 1

	if _fase == "":
		_idx += 1
		if _idx >= _casos.size():
			print("")
			print("TODO CORRECTO" if fallos == 0 else "%d FALLOS" % fallos)
			quit(0 if fallos == 0 else 1)
			return true
		_prepara(_casos[_idx])
		_fase = "cae"
		_reloj = 0
		return false

	if _fase == "cae":
		# Se suelta por encima del suelo de la bahia y se le deja caer.
		if _reloj < 90:
			return false
		var arriba: Vector3 = _piloto.arriba
		var altura := (_piloto.global_position - _hangar.global_position).dot(arriba)
		comprueba("el suelo lo sostiene", _piloto.is_on_floor(),
			"altura sobre el hangar: %.2f" % altura)
		# Y no se ha ido al infinito por debajo.
		comprueba("no atraviesa el suelo", altura > -1.0,
			"altura %.2f" % altura)
		_y0 = altura
		_r0 = _radial()
		# Primero, andar de LADO. Es lo que este banco no probaba: se
		# caminaba siempre hacia delante, con mando = (0, 1), o sea con la
		# unica entrada cuyo signo no puede estar equivocado.
		_pos_lado = _piloto.global_position
		_der_lado = _piloto.global_basis.x
		_fase = "lado"
		_reloj = 0
		_piloto.usar_mando = true
		_piloto.mando = Vector2(1.0, 0.0)
		return false

	if _fase == "lado":
		if _reloj < 60:
			return false
		var desp := _piloto.global_position - _pos_lado
		# La D lleva a la derecha del piloto. Con el signo cambiado se
		# camina a la izquierda, que no da ningun error y hace el modo
		# injugable igual que el raton invertido.
		_avance_lado = desp.dot(_der_lado)
		comprueba("la D lleva a su derecha", _avance_lado > 1.0,
			"se ha movido %.2f hacia su derecha" % _avance_lado)
		# Y vuelta al centro para no falsear la prueba de andar.
		_piloto.mando = Vector2(-1.0, 0.0)
		_fase = "vuelve"
		_reloj = 0
		return false

	if _fase == "vuelve":
		# Mas tiempo que la ida: la velocidad tiene rampa, asi que al
		# invertir el mando el piloto sigue corriendose un poco hacia el
		# lado de antes mientras frena. Con 60 fotogramas la prueba fallaba
		# con el codigo bien, que es peor que no tenerla.
		if _reloj < 150:
			return false
		var desp2 := _piloto.global_position - _pos_lado
		# Contra el AVANCE de antes, no contra cero: "menos de 1" lo
		# cumple tambien alguien que no se haya movido.
		# Y hasta PASARSE al otro lado del punto de partida, no solo
		# frenar: "menos que antes" lo cumple tambien quien se queda
		# quieto por haberse encajado en algo.
		comprueba("y la A a su izquierda", desp2.dot(_der_lado) < -1.0,
			"de %.2f pasa a %.2f" % [_avance_lado, desp2.dot(_der_lado)])
		_fase = "anda"
		_reloj = 0
		# Andar recto hacia delante: hay pared a 15 del centro (por la
		# escala, 15 x ESCALA en el mundo).
		_piloto.mando = Vector2(0.0, 1.0)
		return false

	if _fase == "anda":
		if _reloj < 600:
			return false
		var arriba: Vector3 = _piloto.arriba
		var altura := (_piloto.global_position - _hangar.global_position).dot(arriba)
		var r := _radial()
		# La pasarela empieza a 6,8 en el modelo: pasar de ahi significa
		# haber cruzado la bahia Y haber subido su escalon, que es de 0,9
		# y no lo remonta una capsula por su cuenta.
		var borde_pasarela: float = 7.5 * Hangar.ESCALA
		comprueba("cruza la bahia y sube a la pasarela", r > borde_pasarela,
			"a %.2f del centro, la pasarela empieza en %.2f" % [r, borde_pasarela])
		comprueba("y ha subido el escalon", altura - _y0 > 1.0,
			"ha subido %.2f" % (altura - _y0))
		# El muro esta a 15 en el modelo. Con margen para el radio de la
		# capsula y para el deslizamiento.
		var tope: float = 16.0 * Hangar.ESCALA
		comprueba("la pared lo para", r < tope,
			"a %.2f del centro, tope %.2f" % [r, tope])
		_limpia()
		_fase = ""
		return false

	return false


func _prepara(vertical: Vector3) -> void:
	print("")
	print("--- vertical (%.2f, %.2f, %.2f) ---" % [vertical.x, vertical.y, vertical.z])
	var arriba := vertical.normalized()

	# El hangar se orienta con esa vertical, igual que lo orienta la
	# ciudad: su +Y hacia fuera del planeta.
	var eje := Vector3.UP if absf(arriba.y) < 0.9 else Vector3.RIGHT
	var der := eje.cross(arriba).normalized()
	var ade := arriba.cross(der)
	var soporte := Node3D.new()
	_mundo.add_child(soporte)
	soporte.transform = Transform3D(Basis(der, arriba, ade), Vector3.ZERO)

	_hangar = Hangar.new()
	soporte.add_child(_hangar)
	_hangar.monta()

	_piloto = Piloto.new()
	_mundo.add_child(_piloto)
	# El ORIGEN del nodo del hangar ya esta a la cota del suelo de la
	# bahia: _ready lo baja (CIMA + HUNDIMIENTO) para que el techo del
	# modelo quede bajo la cubierta. Sumar esa bajada otra vez -que fue
	# el primer intento- soltaba al piloto treinta y cuatro unidades por
	# DEBAJO del suelo, y caia al vacio en las tres verticales.
	# Sobre la PLATAFORMA, en el centro, que es donde deja la nave al
	# piloto. Antes aparecia a radio 9, que en el modelo cae justo en el
	# canto de la pasarela: el piloto se quedaba encajado en el escalon y
	# el banco media "no se mueve" sin que hubiera nada roto en el
	# caminar.
	var pos := _hangar.global_position + arriba * 4.0
	_piloto.aparece(pos, arriba, der)


# Distancia al eje vertical del hangar: es lo que crece al caminar hacia
# una pared, sin depender de en que direccion del mundo caiga.
func _radial() -> float:
	var d := _piloto.global_position - _hangar.global_position
	var arriba: Vector3 = _piloto.arriba
	return (d - arriba * d.dot(arriba)).length()


func _limpia() -> void:
	if is_instance_valid(_piloto):
		_piloto.queue_free()
	if is_instance_valid(_hangar) and _hangar.get_parent():
		_hangar.get_parent().queue_free()
	_piloto = null
	_hangar = null
