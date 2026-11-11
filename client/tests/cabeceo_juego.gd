extends SceneTree

# EL MOVIMIENTO DE CABEZA, CABLEADO:
#
#     "E:/godot naves/Godot_v4.7.2-stable_win64.exe" --headless \
#         --path "E:/naves mmo/client" --script tests/cabeceo_juego.gd
#
# tests/cabeceo.gd prueba el muelle en abstracto. Esto prueba que llega a
# las dos camaras que lo tienen que llevar -la de cabina y la del piloto
# a pie- y, sobre todo, que MIDE bien: el muelle puede estar perfecto y
# alimentarse con una aceleracion de cero, o con el signo cambiado, y no
# fallaria nada. Solo se notaria jugando.

const Piloto = preload("res://scripts/PilotoAPie.gd")
const Camara = preload("res://scripts/CameraOrbit.gd")
const Cabeceo = preload("res://scripts/Cabeceo.gd")

var fallos := 0
var _paso := 0
var _mundo: Node3D = null
var _piloto: CharacterBody3D = null
var _suelo: StaticBody3D = null
var _fase := "prepara"
# Las fases del piloto se cuentan por FOTOGRAMAS DE FISICA, no por
# vueltas de _process.
#
# Sin ventana, _process corre a miles de vueltas por segundo mientras la
# fisica sigue a sesenta: contando vueltas, la comprobacion de "parado"
# se hacia con el piloto todavia cayendo, y el banco marcaba un fallo que
# no existia. Costo un rato encontrarlo, y el codigo estaba bien.
var _reloj := 0
var _ojo0: Vector3 = Vector3.ZERO


func comprueba(nombre: String, cond: bool, detalle: String = "") -> void:
	if cond:
		print("  OK   ", nombre, "   ", detalle)
	else:
		fallos += 1
		print("  MAL  ", nombre, "   ", detalle)


func _initialize() -> void:
	_mundo = Node3D.new()
	get_root().add_child(_mundo)


func _process(_d: float) -> bool:
	_paso += 1
	if _paso < 2:
		return false

	if _fase == "prepara":
		_cabina()
		_monta_piloto()
		_fase = "quieto"
		_marca()
		return false

	# El piloto cae al suelo y se queda quieto: la cabeza tiene que estar
	# en su sitio, no colgando de la caida.
	if _fase == "quieto":
		if _fisica() < 90:
			return false
		print("")
		print("--- A pie, parado ---")
		_ojo0 = Vector3(0.0, Piloto.OJO * Piloto.HANGAR.ESCALA, 0.0)
		comprueba("parado, el ojo esta en su sitio",
			_piloto.camara.position.distance_to(_ojo0) < 0.02,
			"a %.4f del reposo" % _piloto.camara.position.distance_to(_ojo0))
		_piloto.usar_mando = true
		_piloto.mando = Vector2(0.0, 1.0)
		_fase = "arranca"
		_marca()
		return false

	# Al arrancar a andar la cabeza se queda atras.
	if _fase == "arranca":
		if _fisica() < 8:
			return false
		print("")
		print("--- A pie, arrancando ---")
		var d: Vector3 = _piloto.camara.position - _ojo0
		# En ejes de la camara el frente es -Z, asi que quedarse atras es
		# z POSITIVO. Con el signo cambiado la cabeza se iria hacia
		# delante al acelerar, que es lo contrario de lo que hace una.
		comprueba("la cabeza se queda atras al arrancar", d.z > 0.001,
			"z = %.4f" % d.z)
		comprueba("y no se va de madre",
			d.length() < Cabeceo.TOPE_DESP * 1.6 * Piloto.HANGAR.ESCALA * 1.8,
			"desplazada %.4f" % d.length())
		_fase = "crucero"
		_marca()
		return false

	# A velocidad constante vuelve al centro: es una reaccion a los
	# cambios, no un desplazamiento fijo.
	if _fase == "crucero":
		if _fisica() < 150:
			return false
		print("")
		print("--- A pie, a velocidad constante ---")
		comprueba("andando parejo, la cabeza vuelve al centro",
			_piloto.camara.position.distance_to(_ojo0) < 0.05,
			"a %.4f del reposo" % _piloto.camara.position.distance_to(_ojo0))
		_piloto.mando = Vector2.ZERO
		_fase = "frena"
		_marca()
		return false

	if _fase == "frena":
		if _fisica() < 6:
			return false
		print("")
		print("--- A pie, frenando ---")
		var d: Vector3 = _piloto.camara.position - _ojo0
		comprueba("al parar, la cabeza se va hacia delante", d.z < -0.001,
			"z = %.4f" % d.z)
		print("")
		print("TODO CORRECTO" if fallos == 0 else "%d FALLOS" % fallos)
		quit(0 if fallos == 0 else 1)
		return true

	return false


# --- Cabina ---
#
# Se hace de una vez, con pasos de tiempo a mano: la camara de cabina no
# necesita fisica, solo que le vayan cambiando la posicion de la nave.
func _cabina() -> void:
	print("--- En cabina ---")
	var nave := Node3D.new()
	_mundo.add_child(nave)
	var pivote := Node3D.new()
	pivote.name = "VisualPivot"
	nave.add_child(pivote)

	var cam = Camara.new()
	_mundo.add_child(cam)
	cam.target_node = nave
	cam.cockpit_mode = true
	# El asiento a cero: CameraOrbit carga el guardado del jugador al
	# arrancar, asi que un piloto que se haya acomodado el asiento haria
	# fallar este banco en su maquina y no en la mia. Lo que se mide aqui
	# es el movimiento de cabeza, no la preferencia de nadie.
	cam._asiento = Vector3.ZERO

	var dt := 1.0 / 60.0
	# Primer fotograma: solo fija la referencia, sin sacudida.
	cam.update_camera_transform(dt)
	var base: Basis = pivote.global_transform.basis
	var ideal: Vector3 = nave.global_position + base * cam.cockpit_offset
	comprueba("quieta, el ojo esta donde siempre",
		cam.global_position.distance_to(ideal) < 0.001,
		"a %.5f" % cam.global_position.distance_to(ideal))

	# Acelerando de frente. El morro de la nave es su +Z.
	var v := 0.0
	for i in range(40):
		v += 60.0 * dt          # medio gas: 60 de los 120 que da el motor
		nave.global_position += Vector3(0.0, 0.0, 1.0) * v * dt
		cam.update_camera_transform(dt)
	base = pivote.global_transform.basis
	ideal = nave.global_position + base * cam.cockpit_offset
	var d: Vector3 = cam.global_position - ideal
	# Quedarse atras es ir hacia -Z, que es el morro cambiado de signo.
	comprueba("acelerando, el ojo se queda atras",
		d.dot(-base.z) > 0.001, "%.4f por detras del ojo" % d.dot(-base.z))
	# Y sin saturar: si con una aceleracion normal ya se pega al tope, el
	# efecto es un salto de todo o nada en vez de una reaccion.
	# Y sin saturar: si a medio gas ya se pega al tope, el efecto es un
	# salto de todo o nada en vez de una reaccion. Fue el primer intento,
	# con ganancias absolutas: la nave acelera a 120 u/s2 y la cabeza se
	# quedaba clavada contra el limite en cuanto se tocaba el gas.
	comprueba("a medio gas no llega al tope",
		d.length() < Cabeceo.TOPE_DESP * Camara.GANANCIA_CABEZA * 0.9,
		"desplazado %.4f, tope %.4f" % [d.length(), Cabeceo.TOPE_DESP * Camara.GANANCIA_CABEZA])

	# Virando a la izquierda: la cabeza se va al exterior, o sea a la
	# derecha del piloto, que con el morro en +Z es -X.
	var ang := 0.0
	for i in range(40):
		ang += 0.6 * dt
		pivote.global_transform = Transform3D(Basis(Vector3.UP, ang), Vector3.ZERO)
		nave.global_position += pivote.global_transform.basis.z * 30.0 * dt
		cam.update_camera_transform(dt)
	base = pivote.global_transform.basis
	ideal = nave.global_position + base * cam.cockpit_offset
	d = cam.global_position - ideal
	var derecha: Vector3 = -base.x.normalized()
	comprueba("virando, el ojo se va al exterior de la curva",
		d.dot(derecha) > 0.001, "%.4f hacia su derecha" % d.dot(derecha))

	# Alabeando a la derecha la cabeza se queda atras: respecto a la
	# carlinga, ladeada a la IZQUIERDA. Volando con el raton es lo que mas
	# se usa, y antes no movia la cabeza nada.
	cam._cab_visto = false
	var giro_n := Basis(Vector3.UP, ang)
	var alabeo := 0.0
	for i in range(20):
		alabeo += 1.2 * dt
		pivote.global_transform = Transform3D(giro_n * Basis(Vector3(0, 0, 1), alabeo), Vector3.ZERO)
		cam.update_camera_transform(dt)
	base = pivote.global_transform.basis
	var ladeo: float = cam.global_basis.y.dot(-base.x.normalized())
	comprueba("alabeando a la derecha, la cabeza se ladea a la izquierda",
		ladeo < -0.005, "%.4f hacia su derecha" % ladeo)

	# Levantando el morro, la mirada se queda algo por debajo de el.
	# Se mide respecto a la NAVE: con ella quieta, cuanto mira hacia su
	# techo; levantando el morro, menos.
	cam._cab_visto = false
	var base0: Basis = pivote.global_transform.basis
	cam.update_camera_transform(dt)
	for i in range(240):
		cam.update_camera_transform(dt)
	var mira0: float = (-cam.global_basis.z).dot(base0.y.normalized())
	var cab := 0.0
	for i in range(20):
		cab += 1.0 * dt
		pivote.global_transform = Transform3D(base0 * Basis(Vector3(-1, 0, 0), cab), Vector3.ZERO)
		cam.update_camera_transform(dt)
	base = pivote.global_transform.basis
	var mira1: float = (-cam.global_basis.z).dot(base.y.normalized())
	comprueba("levantando el morro, la mirada se queda atras",
		mira1 < mira0 - 0.005, "de %.4f a %.4f hacia su techo" % [mira0, mira1])

	# --- Acercarse a los paneles con la rueda apretada ---
	#
	# Se mide contra el TABLERO, no contra un numero fijo: lo que se pide
	# es "ver los paneles mas de cerca", asi que lo que tiene que
	# acortarse es la distancia del ojo a las pantallas.
	print("")
	print("--- Acercarse a los paneles ---")
	pivote.global_transform = Transform3D(Basis(), Vector3.ZERO)
	nave.global_position = Vector3.ZERO
	# Volver la nave al origen es un SALTO, no un movimiento: sin
	# reiniciar el muelle de la cabeza, la sacudida de ese salto seguia
	# viva al medir y el ojo no volvia del todo a su sitio. Es lo mismo
	# que hace el juego al cambiar de vista.
	cam._cab_visto = false
	cam._cabeceo.asienta()
	for i in range(30):
		cam.update_camera_transform(dt)
	base = pivote.global_transform.basis
	# El tablero se mide DESDE EL OJO, que es donde esta anclada la
	# geometria de la cabina, no desde el origen de la nave: sin sumar
	# cockpit_offset el punto de referencia cae 1,7 por detras y el banco
	# medía otra cosa.
	var tablero: Vector3 = nave.global_position 		+ base * (cam.cockpit_offset + Vector3(0.0, -0.40, 0.88))
	var lejos: float = cam.global_position.distance_to(tablero)
	var fov0: float = cam.fov

	cam._unhandled_input(_boton(MOUSE_BUTTON_MIDDLE, true))
	for i in range(60):
		cam.update_camera_transform(dt)
	var cerca: float = cam.global_position.distance_to(tablero)
	comprueba("apretando la rueda, el ojo se acerca al tablero",
		cerca < lejos - 0.10, "de %.3f a %.3f" % [lejos, cerca])
	comprueba("y el campo de vision se cierra", cam.fov < fov0 - 5.0,
		"de %.1f a %.1f grados" % [fov0, cam.fov])

	cam._unhandled_input(_boton(MOUSE_BUTTON_MIDDLE, false))
	for i in range(60):
		cam.update_camera_transform(dt)
	comprueba("y al soltarla vuelve",
		absf(cam.global_position.distance_to(tablero) - lejos) < 0.01
			and absf(cam.fov - fov0) < 0.1,
		"a %.3f y %.1f grados" % [cam.global_position.distance_to(tablero), cam.fov])

	# --- El asiento, con las flechas ---
	#
	# Se llama a mueve_asiento() y no al teclado: un banco sin ventana no
	# tiene teclas. La guarda de "solo en cabina" vive DENTRO de esa
	# funcion justamente para poder comprobarla aqui.
	print("")
	print("--- El asiento del piloto ---")
	var Interior = load("res://scripts/CockpitInterior.gd")
	cam._asiento = Vector3.ZERO
	var ojo0: Vector3 = cam.global_position

	# Arriba, mucho mas de lo que da el tope.
	for i in range(240):
		cam.mueve_asiento(dt, Vector3(0.0, 1.0, 0.0))
		cam.update_camera_transform(dt)
	base = pivote.global_transform.basis
	comprueba("las flechas suben el asiento",
		(cam.global_position - ojo0).dot(base.y) > 0.1,
		"ha subido %.3f" % (cam.global_position - ojo0).dot(base.y))
	comprueba("y hay tope arriba", cam._asiento.y <= cam.ASIENTO_MAX.y + 0.0001,
		"%.3f, tope %.3f" % [cam._asiento.y, cam.ASIENTO_MAX.y])

	# Adelante, tambien pasandose.
	for i in range(240):
		cam.mueve_asiento(dt, Vector3(0.0, 0.0, 1.0))
		cam.update_camera_transform(dt)
	comprueba("y lo adelantan", cam._asiento.z > 0.1, "%.3f" % cam._asiento.z)
	comprueba("con tope adelante", cam._asiento.z <= cam.ASIENTO_MAX.z + 0.0001,
		"%.3f, tope %.3f" % [cam._asiento.z, cam.ASIENTO_MAX.z])

	# LA CAMARA NO SE SALE DE LA CABINA. Es lo que se pidio, y se mide
	# contra la geometria de verdad, no contra los numeros del asiento:
	# si mañana se mueve el tablero, esto avisa.
	var techo: float = Interior.ALTO_TECHO
	var tapa: float = -Interior.CAIDA_SALPICADERO + Interior.TAPA_TABLERO
	var morro_tablero: float = Interior.FONDO_SALPICADERO - 0.10 - 0.34 * 0.5
	for esquina in [Vector3(0, 1, 0), Vector3(0, -1, 0), Vector3(0, 0, 1), Vector3(0, 0, -1)]:
		cam._asiento = Vector3.ZERO
		for i in range(240):
			cam.mueve_asiento(dt, esquina)
		var o: Vector3 = cockpit_ojo(cam)
		var dentro: bool = o.y < techo - 0.05 and o.y > tapa + 0.02 			and o.z < morro_tablero - 0.05 and o.z > -0.98 + 0.05 			and absf(o.x) < Interior.MEDIO_ANCHO
		comprueba("en el tope %s el ojo sigue dentro de la cabina" % str(esquina),
			dentro, "ojo en %s" % str(o.snapped(Vector3.ONE * 0.001)))

	# Y en persecucion las flechas no hacen nada.
	cam._asiento = Vector3.ZERO
	cam.cockpit_mode = false
	for i in range(120):
		cam.mueve_asiento(dt, Vector3(0.0, 1.0, 1.0))
	comprueba("fuera de cabina las flechas no mueven nada",
		cam._asiento == Vector3.ZERO, str(cam._asiento))
	cam.cockpit_mode = true
	cam._asiento = Vector3.ZERO

	cam.queue_free()
	nave.queue_free()


func _marca() -> void:
	_reloj = Engine.get_physics_frames()


func _fisica() -> int:
	return Engine.get_physics_frames() - _reloj


func _monta_piloto() -> void:
	# Un suelo llano y ancho en la capa del hangar, que es la unica que
	# mira el piloto.
	_suelo = StaticBody3D.new()
	_suelo.collision_layer = Piloto.HANGAR.CAPA_HANGAR
	_suelo.collision_mask = 0
	var forma := CollisionShape3D.new()
	var caja := BoxShape3D.new()
	caja.size = Vector3(400.0, 4.0, 400.0)
	forma.shape = caja
	forma.position = Vector3(0.0, -2.0, 0.0)
	_suelo.add_child(forma)
	_mundo.add_child(_suelo)

	_piloto = Piloto.new()
	_mundo.add_child(_piloto)
	_piloto.aparece(Vector3(0.0, 3.0, 0.0), Vector3.UP, Vector3(0.0, 0.0, -1.0))


func _boton(indice: int, apretado: bool) -> InputEventMouseButton:
	var e := InputEventMouseButton.new()
	e.button_index = indice
	e.pressed = apretado
	return e


# El ojo en el espacio de la CABINA, que es donde esta medida su
# geometria: el asiento sumado al ojo por defecto.
func cockpit_ojo(cam) -> Vector3:
	return cam.cockpit_offset + cam._asiento - load("res://scripts/CameraOrbit.gd").OJO_POR_DEFECTO
