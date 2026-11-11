extends SceneTree

# El CABLEADO del hangar:
#
#     "E:/godot naves/Godot_v4.7.2-stable_win64.exe" --headless \
#         --path "E:/naves mmo/client" --script tests/hangar_juego.gd
#
# tests/hangar_fotos.gd enseña como QUEDA; esto comprueba que funciona:
# que cada ciudad tiene su hangar, que se monta al acercarse y se suelta
# al irse -que es lo unico que hace asumible tener cuatro-, que el
# ascensor baja al posarse y vuelve arriba al despegar, y que la nave
# acompaña a la plataforma.
#
# Un ascensor que no se mueve no da ningun error: se queda arriba y el
# hangar parece decorado. Y un hangar que no se suelta tampoco: solo
# cuesta mil llamadas de dibujo que nadie relaciona con esto.

const Ciudad = preload("res://scripts/PlanetCity.gd")
const Hangar = preload("res://scripts/HangarCiudad.gd")

const R := 7000.0
const SEED := 3.7
const SEA := 0.30
# La ciudad del banco mira a +Y, asi que su cubierta esta en (0, deck, 0).
const DECK := R + 120.0
const ID := "ciudad_banco"

var fallos := 0
var _ciudad: Node3D = null
var _cam: Camera3D = null
var _paso := 0


func comprueba(nombre: String, cond: bool, detalle: String = "") -> void:
	if cond:
		print("  OK   ", nombre, "   ", detalle)
	else:
		fallos += 1
		print("  MAL  ", nombre, "   ", detalle)


func _initialize() -> void:
	var mundo := Node3D.new()
	get_root().add_child(mundo)
	_cam = Camera3D.new()
	mundo.add_child(_cam)

	_ciudad = Ciudad.new()
	mundo.add_child(_ciudad)
	_ciudad.setup(R, [{
		"id": ID, "name": "Banco", "seed": 0.42,
		"nx": 0.0, "ny": 1.0, "nz": 0.0,
		"deckRadius": DECK, "baseRadius": DECK - 40.0,
		"cityRadius": 900.0, "padRadius": 110.0, "platformRadius": 170.0,
	}], Vector3(0.302, -0.822, 0.483), SEED, SEA)


func _process(_d: float) -> bool:
	# Los _ready de lo que se cuelga en _initialize no han corrido aun.
	_paso += 1
	if _paso < 2:
		return false

	var hg: Node3D = _ciudad._hangares.get(ID)
	if hg == null:
		comprueba("la ciudad monta su hangar", false)
		return _fin()

	if _paso == 2:
		comprueba("la ciudad monta su hangar", true)
		# Se monta y se deja pasar UN fotograma: la colision se hornea en
		# el _process del hangar, no al montarlo, porque necesita una
		# transformada global ya resuelta.
		print("")
		print("--- Se carga por cercania ---")
		_pon_camara(DECK + 60.0)
		return false

	comprueba("de cerca se monta", hg.montado())
	comprueba("y trae el ascensor", hg._elevador != null)
	# Y trae las 375 mallas, que es de lo que va todo esto.
	var mallas := hg.find_children("*", "MeshInstance3D", true, false).size()
	comprueba("con la geometria del modelo", mallas > 300, "%d mallas" % mallas)
	# CON colision, HORNEADA y fuera del nodo escalado.
	#
	# La primera version exigia lo contrario -que no quedara ninguna-,
	# porque la colision de la nave la resuelve el servidor y parecia peso
	# muerto. Al poder bajarse a caminar por el hangar dejo de serlo: el
	# modelo trae suelo, pasarelas, mezzanina, cubierta y muros, o sea
	# justo lo que necesita un personaje.
	var fisica: Node3D = hg._fisica
	comprueba("hornea la colision fuera del nodo escalado", fisica != null)
	if fisica != null:
		var formas := fisica.find_children("*", "CollisionShape3D", true, false).size()
		comprueba("conserva la colision para caminarla", formas >= 20,
			"%d formas" % formas)
		# Sin escala: una malla concava bajo un nodo escalado no la
		# resuelve bien Godot, y fue lo que tuvo al piloto hundido en el
		# suelo sin poder moverse.
		var esc: Vector3 = fisica.global_transform.basis.get_scale()
		comprueba("y sin escala", (esc - Vector3.ONE).length() < 0.01,
			"escala %s" % str(esc.snapped(Vector3(0.01, 0.01, 0.01))))
		# Y DIESTRA: una base especular invierte las normales de la malla
		# y el suelo se comporta como un techo.
		var det: float = fisica.global_transform.basis.determinant()
		comprueba("y con base diestra", det > 0.0, "determinante %.2f" % det)
		var mal := 0
		for c in fisica.find_children("*", "CollisionObject3D", true, false):
			if c.collision_layer != Hangar.CAPA_HANGAR or c.collision_mask != 0:
				mal += 1
		comprueba("toda en la capa del hangar y sin mascara", mal == 0,
			"%d mal puestos" % mal)
	# Las originales, desconectadas: dos copias de cada muro -una bien
	# puesta y otra mal escalada- serian peores que ninguna.
	var vivas := 0
	for c in hg.find_children("*", "CollisionObject3D", true, false):
		if c.collision_layer != 0:
			vivas += 1
	comprueba("las del modelo quedan desconectadas", vivas == 0,
		"%d vivas" % vivas)

	_pon_camara(DECK + Hangar.RANGO + 400.0)
	comprueba("de lejos se suelta", not hg.montado())

	_pon_camara(DECK + 60.0)
	comprueba("y se vuelve a montar al volver", hg.montado())

	print("")
	print("--- El ascensor ---")
	comprueba("en reposo esta arriba", absf(hg.caida()) < 0.01,
		"caida %.2f" % hg.caida())
	var arriba_y: float = hg._elevador.position.y

	# Posada: primero la pausa, luego el recorrido.
	_corre(hg, true, Hangar.ESPERA_S * 0.5)
	comprueba("no arranca antes de la pausa", absf(hg.caida()) < 0.01,
		"caida %.2f" % hg.caida())
	_corre(hg, true, Hangar.ESPERA_S + Hangar.RECORRIDO_S + 1.0)
	var abajo: float = hg.caida()
	# caida() va en unidades de MUNDO, o sea con la escala del hangar
	# aplicada; el recorrido del ascensor esta en unidades del modelo.
	# Comparar los dos sin escalar hacia fallar esta prueba en cuanto se
	# toco la escala, sin que hubiera nada roto.
	var recorrido: float = (Hangar.ELEVADOR_ARRIBA - Hangar.ELEVADOR_ABAJO) * Hangar.ESCALA
	comprueba("posada, baja el recorrido entero",
		absf(abajo - recorrido) < 0.05,
		"caida %.2f de %.2f" % [abajo, recorrido])
	comprueba("y la plataforma se ha movido de verdad",
		absf(hg._elevador.position.y - arriba_y) > 10.0,
		"y de %.2f a %.2f" % [arriba_y, hg._elevador.position.y])

	_corre(hg, false, Hangar.RECORRIDO_S + 1.0)
	comprueba("al despegar vuelve arriba", absf(hg.caida()) < 0.01,
		"caida %.2f" % hg.caida())

	print("")
	print("--- Un toque y despegue no mueve nada ---")
	# La pausa existe para esto: rozar la pista y salir no debe arrancar
	# el ascensor, o cada aterrizaje fallido deja el hangar a medio bajar.
	_corre(hg, true, Hangar.ESPERA_S * 0.6)
	_corre(hg, false, 0.5)
	comprueba("sigue arriba", absf(hg.caida()) < 0.01, "caida %.2f" % hg.caida())

	print("")
	print("--- La NAVE baja con la plataforma ---")
	# Es la mitad que no se ve en ningun otro sitio: la plataforma puede
	# funcionar perfectamente y la nave quedarse flotando en la cubierta
	# mientras el ascensor se hunde debajo. No daria ningun error.
	_corre(hg, false, Hangar.RECORRIDO_S + 1.0)
	var nave: Node3D = load("res://scenes/Ship.tscn").instantiate()
	get_root().add_child(nave)
	nave.setup("player_1", "PRUEBA", true)
	# El planeta de mentira: lo unico que la nave le pide es el hijo
	# "Ciudades", que es donde pregunta cuanto ha bajado el ascensor.
	var planeta: Node3D = load("res://scenes/Ship.tscn").instantiate()
	get_root().add_child(planeta)
	nave._planeta_actitud = planeta
	_ciudad.reparent(planeta)
	_ciudad.name = "Ciudades"

	nave.arriba_servidor = Vector3.UP
	nave.target_position = Vector3(0.0, DECK, 0.0)
	nave.is_landed = true
	nave.landed_city_id = ID
	nave._process(0.05)
	var y_arriba := nave.global_position.y
	comprueba("con el ascensor arriba, la nave esta en la cubierta",
		absf(y_arriba - DECK) < 0.01, "y = %.2f" % y_arriba)

	_corre(hg, true, Hangar.ESPERA_S + Hangar.RECORRIDO_S + 1.0)
	nave._process(0.05)
	var y_abajo := nave.global_position.y
	comprueba("con el ascensor abajo, la nave ha bajado con el",
		absf((y_arriba - y_abajo) - hg.caida()) < 0.05,
		"ha bajado %.2f, el ascensor %.2f" % [y_arriba - y_abajo, hg.caida()])

	# Y volando -no posada- no la toca nadie, aunque el ascensor este
	# abajo porque haya otro en el hangar.
	nave.is_landed = false
	nave._process(0.05)
	comprueba("volando no se aplica ningun desfase",
		absf(nave.global_position.y - DECK) < 0.01,
		"y = %.2f" % nave.global_position.y)

	print("")
	print("--- Posada TORCIDA sigue centrada en la plataforma ---")
	# El caso de verdad. El servidor no nivela la nave al posarse: la
	# actitud se conserva en la que se la deje, asi que lo normal es
	# quedarse con unos grados de inclinacion. Si la caida se aplicase
	# por el "arriba" de la NAVE, bajar 33 unidades por un eje torcido la
	# correria de lado varias unidades sobre una plataforma de 12 de
	# radio. Se veia deslizarse mientras bajaba.
	#
	# Antes esta prueba se hacia con arriba_servidor = UP, o sea con el
	# unico valor con el que el fallo no puede aparecer.
	_corre(hg, false, Hangar.RECORRIDO_S + 1.0)
	nave.is_landed = true
	# Doce grados de alabeo, que es poco para lo que permite el vuelo.
	nave.arriba_servidor = Vector3(sin(deg_to_rad(12.0)), cos(deg_to_rad(12.0)), 0.0)
	nave.target_position = Vector3(0.0, DECK, 0.0)
	nave._process(0.05)
	var centro_arriba := Vector2(nave.global_position.x, nave.global_position.z)
	_corre(hg, true, Hangar.ESPERA_S + Hangar.RECORRIDO_S + 1.0)
	nave._process(0.05)
	var centro_abajo := Vector2(nave.global_position.x, nave.global_position.z)
	var deriva: float = centro_arriba.distance_to(centro_abajo)
	comprueba("no se desliza de lado al bajar", deriva < 0.05,
		"se ha corrido %.2f (el radio de la plataforma es %.1f)"
			% [deriva, Hangar.radio_pozo()])
	comprueba("y baja el recorrido entero igual",
		absf((DECK - nave.global_position.y) - hg.caida()) < 0.05,
		"ha bajado %.2f de %.2f" % [DECK - nave.global_position.y, hg.caida()])

	print("")
	print("--- La ciudad lo sabe decir ---")
	_corre(hg, true, Hangar.ESPERA_S + Hangar.RECORRIDO_S + 1.0)
	comprueba("caida_hangar responde por id",
		absf(_ciudad.caida_hangar(ID) - hg.caida()) < 0.001,
		"%.2f" % _ciudad.caida_hangar(ID))
	comprueba("y da cero para una ciudad que no existe",
		_ciudad.caida_hangar("no_existe") == 0.0)

	return _fin()


func _pon_camara(altura: float) -> void:
	_cam.global_position = Vector3(0.0, altura, 0.0)
	# Dos pasos: uno monta o suelta, el siguiente ya opera sobre eso.
	for i in range(2):
		_ciudad._hangares_cerca(_cam, 0.05)


# Le da tiempo al ascensor. Va por SEGUNDOS y no por pasos: el recorrido
# esta en segundos y un banco sin ventana no tiene fotogramas de 16 ms.
func _corre(hg: Node3D, posada: bool, segundos: float) -> void:
	var paso := 0.05
	for i in range(int(segundos / paso)):
		hg.actualiza(posada, paso)


func _fin() -> bool:
	print("")
	print("TODO CORRECTO" if fallos == 0 else "%d FALLOS" % fallos)
	quit(0 if fallos == 0 else 1)
	return true
