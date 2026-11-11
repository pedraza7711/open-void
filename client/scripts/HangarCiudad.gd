extends Node3D

# ============================================================
#  HANGAR DE CIUDAD
#
#  El modelo (assets/hangar_estacion.glb) es un edificio CERRADO de
#  31 x 31 x 18,6 con una abertura de 13,7 en el techo. Eso decide como
#  se integra: se entierra entero bajo la cubierta de la ciudad, con el
#  techo a ras, de modo que desde fuera lo unico que se ve es un pozo
#  circular en el centro de la pista. Es lo que sustituye al disco que
#  habia antes ahi.
#
#  La PLATAFORMA es el circulo sobre el que se posa la nave. En reposo
#  esta arriba, enrasada con la cubierta; cuando una nave se posa, baja
#  con ella hasta la bahia. Es un ascensor de portaaviones.
#
#  DERIVADO, NO REPLICADO. Que la plataforma este arriba o abajo sale de
#  `isLanded` y `landedCityId`, que el servidor ya manda: dos jugadores
#  en la misma ciudad ven lo mismo sin un byte nuevo. Y la nave baja solo
#  VISUALMENTE -para el servidor sigue posada en la cubierta-, asi que no
#  hay que tocar altitudes ni la autoridad del aterrizaje. Es la misma
#  regla que la lluvia, el trafico y el ambiente.
#
#  SE CARGA POR CERCANIA. Son 375 mallas, o sea 375 llamadas de dibujo.
#  Con cuatro ciudades por planeta, tenerlos todos montados serian 1500
#  permanentes por algo dentro de lo cual solo se puede estar en un sitio
#  a la vez. Se instancia al acercarse y se libera al irse, que es el
#  mismo patron que ya usan el parche de terreno y la propia ciudad.
# ============================================================

const MODELO := preload("res://assets/hangar_estacion.glb")
const METRO := preload("res://scripts/CiudadMetro.gd")
const DECORACION := preload("res://scripts/HangarDecoracion.gd")
const ALTAVOZ := preload("res://scripts/AltavozRadio.gd")

# El modelo esta hecho a escala de nave: 31 de lado para una nave de 7,
# que como interior esta bien. Pero la CIUDAD es enorme -900 de radio y
# torres de 300-, y a tamaño natural el pozo era un punto en una pista de
# 220: se leia como una alcantarilla, no como la boca de un hangar.
#
# A 1,8 el pozo mide 24,6 de diametro sobre una pista de 220 -una boca
# que se ve desde el aire- y la plataforma queda en 22 para una nave de
# 7, que es proporcion de hangar. A 2,5 el pozo lucia mejor desde fuera
# pero dentro la nave se perdia en una plataforma de 30.
#
# 25/9/2026: 3,2. La nave del explorador paso a ser la Freelancer MAX a
# tamaño real, 36 x 38, y por la boca de 24,6 no cabia. A 3,2 la boca mide
# 44 y la plataforma unos 39: la nave llena la plataforma, como la de 7
# llenaba la de 22. El hangar entero (y el piloto que camina dentro, que
# va a su escala) crece con este numero.
const ESCALA := 3.2

# Cota del techo del modelo. El hangar se baja esto para que el techo
# quede bajo la cubierta de la ciudad y solo asome el pozo.
const CIMA_MODELO := 18.60

# Cuanto queda el techo por DEBAJO de la cubierta. No puede ser cero: el
# techo mide 30x30 y la cubierta es una losa, asi que a la misma cota las
# dos caras superiores quedan coplanares y la ciudad se llena de
# destellos de profundidad. Se vio en la primera tanda de fotos: un
# cuadrado blanco parpadeando alrededor del pozo.
const HUNDIMIENTO := 0.40

# Recorrido del ascensor, en Y LOCAL del nodo Plataforma_Elevador.
#
# El cuerpo de la plataforma va de +0.00 a +0.65 respecto a ese nodo, asi
# que para que su cara superior quede enrasada con la cubierta el nodo
# tiene que subir a CIMA_MODELO + HUNDIMIENTO - 0.65.
const ELEVADOR_ABAJO := 0.15
const ELEVADOR_ARRIBA := CIMA_MODELO + HUNDIMIENTO - 0.65

# ALMACEN. Bajo la bahia hay un pozo de 14 por el que la plataforma, con la nave encima, sigue bajando: la nave
# se GUARDA alli y la plataforma vuelve vacia a la cubierta para que otra pueda posarse (server/hangar_ciudad.js
# lleva las fases; aqui se dibujan). Sobre el pozo, dos hojas de compuerta corredizas.
const ELEVADOR_ALMACEN := ELEVADOR_ABAJO - 14.0
const HUECO := 6.4
const RECORRIDO_COMPUERTA := 6.6
const T_COMPUERTA := 1.5
# Duracion de cada fase, en segundos. TIENEN QUE SER las de server/hangar_ciudad.js (DUR).
# "sube" es el ascensor al despegar: la plataforma llega arriba en 5 s y el servidor suelta la nave a los 5,4.
const FASES := {"espera": 1.2, "baja": 5.0, "hunde": 3.5, "vuelve": 8.5,
	"pedida_baja": 5.0, "pedida_hunde": 3.5, "carga": 0.6, "pedida_sube": 3.5, "sube": 5.0}


static func _suave(k: float) -> float:
	k = clampf(k, 0.0, 1.0)
	return k * k * (3.0 - 2.0 * k)


# Altura del nodo de la plataforma en una fase del hangar, a los `t` segundos de empezar.
static func altura_de_fase(fase: String, t: float) -> float:
	var k: float = _suave(t / float(FASES.get(fase, 1.0)))
	match fase:
		"baja", "pedida_baja":
			return lerpf(ELEVADOR_ARRIBA, ELEVADOR_ABAJO, k)
		"hunde", "pedida_hunde":
			return lerpf(ELEVADOR_ABAJO, ELEVADOR_ALMACEN, k)
		"vuelve":
			return lerpf(ELEVADOR_ALMACEN, ELEVADOR_ARRIBA, k)
		"carga":
			return ELEVADOR_ALMACEN
		"pedida_sube":
			return lerpf(ELEVADOR_ALMACEN, ELEVADOR_ABAJO, k)
		"plataforma":
			return ELEVADOR_ABAJO
		"sube":
			return lerpf(ELEVADOR_ABAJO, ELEVADOR_ARRIBA, k)
	return ELEVADOR_ARRIBA


# Cuanto ha bajado (en unidades de MUNDO) una nave que va en la fase `fase` desde hace `t` segundos.
#
# 12/10/2026: cada nave lleva su propia fase (server/hangar_ciudad.js) y baja por SU cuenta, no por lo que haga
# la plataforma dibujada de la ciudad. Antes todas las naves posadas en la ciudad bajaban con la plataforma, la
# de quien fuera, y salian unas encima de otras.
static func caida_de_fase(fase: String, t: float) -> float:
	if fase == "" or fase == "guardada":
		return 0.0
	return (ELEVADOR_ARRIBA - altura_de_fase(fase, t)) * ESCALA

# Radio de la abertura del techo EN EL MODELO. Sale del CampoFuerza
# (13,7 de ancho). En el mundo hay que multiplicarlo por la escala: para
# eso esta radio_pozo().
const RADIO_POZO := 6.85


# Radio del pozo en unidades de MUNDO. Lo usa la ciudad para abrir el
# agujero en la pista, y tiene que salir de aqui: con el radio del modelo
# a secas el agujero quedaba 2,5 veces mas pequeño que el hangar y la
# pista tapaba la boca.
static func radio_pozo() -> float:
	return RADIO_POZO * ESCALA

# Cuanto tarda el ascensor en hacer el recorrido completo.
const RECORRIDO_S := 5.0
# Y cuanto espera posada la nave antes de empezar a bajar. Sin la pausa
# el movimiento arranca en el mismo fotograma del contacto y se lee como
# que la nave se hunde, no como que la plataforma la baja.
const ESPERA_S := 1.2

# CAPA DE FISICAS del interior del hangar. Solo el piloto a pie la mira:
# la nave no colisiona con nada en el cliente -de eso se encarga el
# servidor- y no debe empezar a hacerlo ahora.
const CAPA_HANGAR := 4

# Mas alla de esta distancia el hangar se libera. Tiene que ser holgada:
# soltarlo a la distancia a la que se ve produce un parpadeo al orbitar
# alrededor de la ciudad.
const RANGO := 2600.0

# Luces del interior. Van en codigo y no en el .glb porque el hangar es
# un sitio CERRADO: las tres direccionales de la escena iluminan el
# planeta desde fuera y aqui dentro no entra ninguna. Sin esto la bahia
# es una foto negra con cuatro tiras emisivas, que fue exactamente lo que
# salio en la primera tanda.
const LUZ_COLOR := Color(1.0, 0.93, 0.82)
const LUZ_PLATAFORMA := Color(0.55, 0.85, 1.0)

var _modelo: Node3D = null
var _elevador: Node3D = null
var _decoracion: Node3D = null      # franjas, carga, estandartes, pantallas... (HangarDecoracion.gd)
# Colision HORNEADA en espacio de mundo, fuera del nodo escalado.
var _fisica: Node3D = null
var _fisica_plataforma: Node3D = null
# El horneado se aplaza un fotograma. Ver _process.
var _por_hornear: bool = false
# Cota del ascensor EN EL MOMENTO DE HORNEAR su colision.
#
# Las caras se hornean en espacio de mundo tal y como estan, asi que el
# desplazamiento posterior del nodo de fisica es relativo a esa cota, no
# al fondo del recorrido. Darla por hecha -que fue la primera version-
# solo acertaba si el hangar se montaba con el ascensor ya abajo, y en el
# juego pasa justo lo contrario: se monta al acercarse volando, con el
# ascensor arriba esperando la nave. Medido con el banco
# tests/hangar_plataforma.gd: el piloto atravesaba la plataforma dibujada
# y caia al suelo de la bahia, con una losa invisible 33 unidades mas
# arriba.
var _y_horneado: float = ELEVADOR_ABAJO
# 0 arriba (enrasado, listo para recibir), 1 abajo (en la bahia).
var _pos: float = 0.0
var _objetivo: float = 0.0
var _espera: float = 0.0
# Con `_externo` la altura la mandan las FASES del servidor (pon_fase) y no el modo local de posarse.
var _externo := false
var _y := ELEVADOR_ARRIBA
var _compuertas: Array = []          # las dos hojas: {nodo, signo}
var _abierta := 0.0                  # 0 cerradas, 1 abiertas
var _tapa: StaticBody3D = null       # el hueco cerrado se puede pisar
var _borde: Array = []               # muros del borde del hueco: solo mientras la plataforma no lo llena


func _ready() -> void:
	name = "Hangar"
	# El hangar entero baja para que su techo quede en y = 0, que es la
	# cubierta de la ciudad.
	# La escala afecta a los hijos, pero la posicion del propio nodo va en
	# el espacio del padre: hay que escalarla a mano.
	scale = Vector3.ONE * ESCALA
	position = Vector3(0.0, -(CIMA_MODELO + HUNDIMIENTO) * ESCALA, 0.0)


# Monta el modelo. Se llama al entrar en rango y se deshace al salir.
func monta() -> void:
	if _modelo != null:
		return
	_modelo = MODELO.instantiate()
	add_child(_modelo)
	_elevador = _modelo.find_child("Plataforma_Elevador", true, false) as Node3D
	_monta_almacen()
	_decoracion = DECORACION.new()
	_modelo.add_child(_decoracion)
	_decoracion.prepara(self)
	# Lo editado en la bahia (MapaEditado.gd): en unidades de modelo, donde una persona mide 1,8.
	var me := get_node_or_null("/root/MapaEditado")
	var ciudad := str(get_meta("ciudad_id", ""))
	if me != null and ciudad != "":
		var modelo := _modelo
		var contiene := func(p: Vector3) -> bool:
			if not is_instance_valid(modelo):
				return false
			var l := modelo.to_local(p)
			return absf(l.x) < 15.8 and absf(l.z) < 15.8 and l.y > -16.0 and l.y < 19.5
		me.registra_marco("hangar", ciudad, _modelo, 3, contiene, 1.0)
	if _elevador == null:
		push_warning("HangarCiudad: el modelo no trae Plataforma_Elevador")
	# El horneado se APLAZA al fotograma siguiente.
	#
	# Necesita `global_transform`, y un nodo recien añadido al arbol no la
	# tiene resuelta hasta que pasa un fotograma: montado desde el
	# _initialize de un banco, Godot devuelve la identidad y toda la
	# colision del hangar quedaba a la altura de la cubierta, treinta y
	# cuatro unidades por encima de donde se dibuja. El piloto aparecia de
	# pie sobre la pista, fuera del hangar. En el juego no pasaba, porque
	# alli se monta desde _process; justo la combinacion que no se probaba.
	_por_hornear = true
	_ilumina()
	_aplica_elevador()
	_pon_altavoces()


## La radio del mundo tambien suena en la bahia (AltavozRadio.gd): encima
## de la terminal, mirando a donde mira su pantalla. Con 25 m de alcance
## cubre la bahia entera (31 x 31).
func _pon_altavoces() -> void:
	var terminal := _modelo.get_node_or_null("TerminalNave") as Node3D
	if terminal == null:
		return
	var a := ALTAVOZ.new()
	a.name = "AltavozRadio"
	a.position = Vector3(0.0, 3.1, 0.0)
	a.rotation.y = PI
	terminal.add_child(a)


# El .glb trae veinte StaticBody3D: suelo, pasarelas, mezzanina, cubierta
# superior, muros, oficinas y la propia plataforma del ascensor. O sea,
# tres niveles caminables con sus paredes.
#
# La primera version las BORRABA, dandolas por peso muerto: en este juego
# la colision de la NAVE la resuelve el servidor y nada del cliente la
# consulta. Era verdad para la nave y falso para el hangar, porque el
# piloto puede bajarse a caminar por dentro y entonces son justo lo que
# hace falta.
#
# Y no basta con conservarlas: hay que SACARLAS del nodo escalado.
#
# El hangar se dibuja con escala 1,8, y una malla de colision concava
# bajo un nodo escalado no la resuelve bien Godot. Se veia clarisimo: el
# piloto caia sobre el suelo, se quedaba medio hundido en la losa y
# despues no podia moverse un milimetro en horizontal, con velocidad
# 7,56 y `is_on_floor()` diciendo que si. Ni un error por consola.
#
# Asi que las caras se transforman a espacio de MUNDO y se cuelgan de un
# nodo hermano sin escala. Se hace una vez al montar y son veinte mallas
# de unos cientos de caras: no se nota.
func _hornea_colisiones() -> void:
	_fisica = Node3D.new()
	_fisica.name = "FisicaHangar"
	get_parent().add_child(_fisica)
	# Misma posicion y orientacion que el hangar, pero SIN su escala y,
	# sobre todo, DIESTRA.
	#
	# La base local de una ciudad es zurda: se arma como
	# Basis(der, arriba, arriba.cross(der)), cuyo determinante es -1. Una
	# transformada especular INVIERTE las normales de una malla de
	# colision, asi que el suelo de la bahia se comportaba como un techo:
	# el piloto lo atravesaba al caer, se quedaba encajado media losa por
	# debajo y no podia moverse un milimetro en horizontal, con seis
	# contactos por fotograma contra la misma cara y sin un solo error por
	# consola. Aqui se endereza, y como las caras se hornean usando la
	# inversa de ESTA transformada, todo queda consistente.
	var b := global_transform.basis.orthonormalized()
	if b.determinant() < 0.0:
		b.z = -b.z
	_fisica.global_transform = Transform3D(b, global_position)

	# La plataforma se mueve, asi que su colision va en un nodo aparte
	# que se desplaza con ella.
	_fisica_plataforma = Node3D.new()
	_fisica_plataforma.name = "FisicaPlataforma"
	_fisica.add_child(_fisica_plataforma)

	if _elevador != null:
		_y_horneado = _elevador.position.y

	var inv := _fisica.global_transform.affine_inverse()
	for n in _modelo.find_children("*", "CollisionShape3D", true, false):
		var cs := n as CollisionShape3D
		if cs.shape == null or not (cs.shape is ConcavePolygonShape3D):
			continue
		# El suelo original de la bahia no tiene hueco para el pozo: lo sustituye el de hangar_suelo.glb,
		# cuyas cajas de colision se ponen en _hornea_almacen.
		if str(cs.get_parent().name) == "Suelo":
			continue
		var origen: ConcavePolygonShape3D = cs.shape
		var caras := origen.get_faces()
		var mundo := PackedVector3Array()
		mundo.resize(caras.size())
		var t := inv * cs.global_transform
		for i in range(caras.size()):
			mundo[i] = t * caras[i]

		# Si la transformada es ESPECULAR hay que invertir el bobinado de
		# cada triangulo, o las normales de la malla apuntan al reves y el
		# suelo se comporta como un techo: el piloto lo atravesaba al caer
		# y se quedaba encajado media losa por debajo, con seis contactos
		# por fotograma y sin poder moverse. Ni un error por consola.
		#
		# Aqui pasa porque la base local de una ciudad es zurda -se arma
		# como Basis(der, arriba, arriba.cross(der)), determinante -1-.
		if t.basis.determinant() < 0.0:
			for i in range(0, mundo.size() - 2, 3):
				var tmp := mundo[i + 1]
				mundo[i + 1] = mundo[i + 2]
				mundo[i + 2] = tmp

		var forma := ConcavePolygonShape3D.new()
		forma.set_faces(mundo)
		var cuerpo := StaticBody3D.new()
		cuerpo.name = str(cs.get_parent().name)
		# Solo el piloto a pie mira esta capa: la nave no colisiona con
		# nada en el cliente y no debe empezar a hacerlo ahora.
		cuerpo.collision_layer = CAPA_HANGAR
		cuerpo.collision_mask = 0
		var forma_nodo := CollisionShape3D.new()
		forma_nodo.shape = forma
		cuerpo.add_child(forma_nodo)
		# La plataforma cuelga del nodo movil; el resto, del fijo.
		if _es_de_la_plataforma(cs):
			_fisica_plataforma.add_child(cuerpo)
		else:
			_fisica.add_child(cuerpo)

	# Y las originales se desconectan: si se quedaran activas habria dos
	# copias de cada muro, una bien puesta y otra mal escalada.
	for n in _modelo.find_children("*", "CollisionObject3D", true, false):
		n.collision_layer = 0
		n.collision_mask = 0

	_hornea_almacen()
	if is_instance_valid(_decoracion):
		_decoracion.hornea()

	# Y la plataforma se coloca donde este AHORA, que no tiene por que ser
	# donde se acaba de hornear si el ascensor se movio entre el montaje y
	# el horneado.
	_aplica_elevador()


func _es_de_la_plataforma(cs: Node) -> bool:
	var n: Node = cs
	while n != null:
		if n == _elevador:
			return true
		n = n.get_parent()
	return false


# Luz de la bahia. Pocas y de alcance corto: son 31 unidades de lado, y
# una sola luz enorme en el centro aplana el volumen y borra las sombras
# que dan profundidad a las columnas y a la mezzanina.
func _ilumina() -> void:
	# Cenital sobre la plataforma, que es donde se mira.
	#
	# Las energias estan subidas respecto a lo que pedia el hangar a
	# tamaño natural: la caida de una omni va con el cuadrado de la
	# distancia, asi que en una bahia 2,5 veces mayor la misma luz llega
	# a las paredes seis veces mas floja. Alargar el alcance no basta.
	_omni(Vector3(0.0, 11.0, 0.0), 26.0, 6.5, LUZ_COLOR)
	# Cuatro de relleno en las esquinas de la bahia, bajo la mezzanina.
	for x in [-9.5, 9.5]:
		for z in [-9.5, 9.5]:
			_omni(Vector3(x, 5.2, z), 19.0, 3.2, LUZ_COLOR)
	# Y una fria pegada a la plataforma, que baja CON ella: es lo que
	# hace que el ascensor se lea como una pieza viva y no como un disco
	# que se desliza.
	if _elevador:
		var l := _luz(20.0, 3.0, LUZ_PLATAFORMA)
		l.position = Vector3(0.0, 3.0, 0.0)
		_elevador.add_child(l)


func _omni(pos: Vector3, alcance: float, energia: float, color: Color) -> void:
	var l := _luz(alcance, energia, color)
	l.position = pos
	_modelo.add_child(l)


func _luz(alcance: float, energia: float, color: Color) -> OmniLight3D:
	var l := OmniLight3D.new()
	# El alcance va en unidades del MODELO, igual que las posiciones, y se
	# multiplica por la escala a mano: la escala del nodo mueve a los
	# hijos pero no estira el radio de una luz, asi que al pasar el hangar
	# de 1 a 2,5 el interior se quedo a oscuras sin tocar ninguna luz.
	l.omni_range = alcance * ESCALA
	l.light_energy = energia
	l.light_color = color
	# Sin sombras: son cinco luces en un sitio con 375 mallas, y el mapa
	# de sombras de una omni cuesta seis caras. La profundidad ya la dan
	# las propias luces desde sitios distintos.
	l.shadow_enabled = false
	return l


func _process(_delta: float) -> void:
	if _por_hornear and _modelo != null and is_inside_tree():
		_por_hornear = false
		_hornea_colisiones()


func desmonta() -> void:
	_por_hornear = false
	if _metro != null and is_instance_valid(_metro):
		_metro.desmonta()
	_metro = null
	if _modelo == null:
		return
	_modelo.queue_free()
	_modelo = null
	_elevador = null
	_decoracion = null
	if is_instance_valid(_fisica):
		_fisica.queue_free()
	_fisica = null
	_fisica_plataforma = null


func montado() -> bool:
	return _modelo != null



# El subte (CiudadMetro.gd) solo existe mientras alguien camina por la bahia: tiene unas treinta luces y
# unas cincuenta mil caras que no hay por que tener montadas para quien pasa volando.
var _metro: Node3D = null


func _actualiza_metro() -> void:
	var modo := get_node_or_null("/root/Main/ModoAPie")
	var a_pie: bool = modo != null and modo.has_method("a_pie") and modo.a_pie()
	if a_pie and _metro == null and montado():
		_metro = METRO.new()
		add_child(_metro)
		_metro.monta()
	elif not a_pie and _metro != null and is_instance_valid(_metro):
		_metro.desmonta()
		_metro = null


# Estado del ascensor. `posada` es si hay una nave posada en ESTA ciudad.
# La altura de la plataforma la manda una FASE del servidor (aterrizando, guardando, pidiendo la nave...).
func pon_fase(fase: String, t: float) -> void:
	_externo = true
	_y = altura_de_fase(fase, t)
	_aplica_elevador()


# Vuelve al modo local (posarse / despegar) sin que la plataforma pegue un salto.
func suelta_fase() -> void:
	if not _externo:
		return
	_externo = false
	_pos = clampf((ELEVADOR_ARRIBA - _y) / (ELEVADOR_ARRIBA - ELEVADOR_ABAJO), 0.0, 1.0)
	_objetivo = _pos
	_espera = ESPERA_S


func actualiza(posada: bool, delta: float) -> void:
	_mueve_compuertas(delta)
	_actualiza_metro()
	if posada:
		# La cuenta atras corre solo mientras la nave sigue posada: un
		# toque y despegue inmediato no debe llegar a mover nada.
		_espera = minf(_espera + delta, ESPERA_S)
		_objetivo = 1.0 if _espera >= ESPERA_S else 0.0
	else:
		_espera = 0.0
		_objetivo = 0.0

	_pos = move_toward(_pos, _objetivo, delta / RECORRIDO_S)
	_aplica_elevador()


# ------------------------------------------------------------
#  Almacen: suelo con hueco, pozo y compuertas
# ------------------------------------------------------------

func _monta_almacen() -> void:
	# Fuera el suelo original (sin hueco) y dentro el del pozo.
	var suelo := _modelo.find_child("Suelo_Bahia", true, false) as Node3D
	if suelo != null:
		suelo.visible = false
	var ps := load("res://assets/metro/hangar_suelo.glb") as PackedScene
	if ps != null:
		_modelo.add_child(ps.instantiate())
	var pc := load("res://assets/metro/hangar_compuerta.glb") as PackedScene
	_compuertas.clear()
	if pc != null:
		for s in [1.0, -1.0]:
			var h := pc.instantiate() as Node3D
			h.rotation.y = 0.0 if s > 0.0 else PI
			_modelo.add_child(h)
			_compuertas.append({"nodo": h, "signo": s})
	_monta_terminal()
	# Luz del pozo, para verlo cuando se abre.
	_omni(Vector3(0.0, -8.0, 0.0), 20.0, 2.6, Color(0.7, 0.85, 1.0))
	_abierta = 1.0 if _y < ELEVADOR_ABAJO + 8.0 else 0.0
	_pon_compuertas()


# El terminal donde se pide la nave guardada: pedestal con pantalla luminosa, un rotulo grande y una baliza
# de luz para verlo desde toda la bahia. Coordenadas del modelo; ver CiudadMetro.TERMINAL.
func _monta_terminal() -> void:
	var t := Node3D.new()
	t.name = "TerminalNave"
	t.position = Vector3(5.7, 0.9, 11.6)
	_modelo.add_child(t)
	var mat_c := StandardMaterial3D.new()
	mat_c.albedo_color = Color(0.12, 0.14, 0.18)
	mat_c.metallic = 0.6
	mat_c.roughness = 0.4
	var mat_p := StandardMaterial3D.new()
	mat_p.albedo_color = Color(0.2, 0.75, 1.0)
	mat_p.emission_enabled = true
	mat_p.emission = Color(0.2, 0.75, 1.0)
	mat_p.emission_energy_multiplier = 3.0
	var pie := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(1.4, 1.2, 0.8)
	pie.mesh = bm
	pie.material_override = mat_c
	pie.position = Vector3(0, 0.6, 0)
	t.add_child(pie)
	var pant := MeshInstance3D.new()
	var qm := QuadMesh.new()
	qm.size = Vector2(1.2, 0.7)
	pant.mesh = qm
	pant.material_override = mat_p
	pant.position = Vector3(0, 1.45, -0.05)
	pant.rotation.x = -0.35
	pant.rotation.y = PI
	t.add_child(pant)
	var baliza := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.05
	cm.bottom_radius = 0.05
	cm.height = 4.0
	baliza.mesh = cm
	baliza.material_override = mat_p
	baliza.position = Vector3(0, 4.7, 0)
	t.add_child(baliza)
	var rot := Label3D.new()
	rot.text = "TERMINAL
PEDIR MI NAVE"
	rot.font_size = 48
	rot.pixel_size = 0.0045
	rot.modulate = Color(0.6, 0.95, 1.0)
	rot.outline_size = 6
	rot.no_depth_test = false
	rot.position = Vector3(0, 2.15, 0)
	rot.rotation.y = PI
	if global_transform.basis.determinant() < 0.0:
		rot.scale.x = -1.0
	t.add_child(rot)
	_omni(t.position + Vector3(0, 2.0, -0.8), 12.0, 2.0, Color(0.4, 0.85, 1.0))


func _pon_compuertas() -> void:
	for c in _compuertas:
		(c["nodo"] as Node3D).position.x = float(c["signo"]) * RECORRIDO_COMPUERTA * _abierta
	if is_instance_valid(_tapa):
		for c in _tapa.get_children():
			if c is CollisionShape3D:
				(c as CollisionShape3D).disabled = _abierta > 0.02
	var llena := absf(_y - ELEVADOR_ABAJO) < 0.4
	for b in _borde:
		if is_instance_valid(b):
			for c in b.get_children():
				if c is CollisionShape3D:
					(c as CollisionShape3D).disabled = not (_abierta > 0.02 and not llena)


# Las compuertas se abren cuando la plataforma esta en la bahia o por debajo, y se cierran cuando sube.
func _mueve_compuertas(delta: float) -> void:
	if _compuertas.is_empty():
		return
	var objetivo := 1.0 if _y < ELEVADOR_ABAJO + 8.0 else 0.0
	_abierta = move_toward(_abierta, objetivo, delta / T_COMPUERTA)
	_pon_compuertas()


# Cajas de colision del suelo con hueco, la tapa del hueco, el borde de seguridad y el fondo del pozo.
func _caja_fisica(x0: float, x1: float, y0: float, y1: float, z0: float, z1: float, padre: Node3D) -> StaticBody3D:
	var c := Vector3((x0 + x1) * 0.5, (y0 + y1) * 0.5, (z0 + z1) * 0.5)
	var cuerpo := StaticBody3D.new()
	cuerpo.collision_layer = CAPA_HANGAR
	cuerpo.collision_mask = 0
	var forma := CollisionShape3D.new()
	var caja := BoxShape3D.new()
	caja.size = Vector3(absf(x1 - x0), absf(y1 - y0), absf(z1 - z0)) * ESCALA
	forma.shape = caja
	cuerpo.add_child(forma)
	padre.add_child(cuerpo)
	cuerpo.position = _fisica.to_local(to_global(c))
	return cuerpo


func _hornea_almacen() -> void:
	var S := 15.6
	var H := HUECO
	_caja_fisica(-S, -H + 0.4, -0.4, 0.0, -S, S, _fisica)
	_caja_fisica(H - 0.4, S, -0.4, 0.0, -S, S, _fisica)
	_caja_fisica(-H, H, -0.4, 0.0, -S, -H + 0.4, _fisica)
	_caja_fisica(-H, H, -0.4, 0.0, H - 0.4, S, _fisica)
	_caja_fisica(-H - 0.4, H + 0.4, ELEVADOR_ALMACEN - 1.2, ELEVADOR_ALMACEN - 0.7, -H - 0.4, H + 0.4, _fisica)   # fondo del pozo
	_tapa = _caja_fisica(-H, H, -0.4, 0.19, -H, H, _fisica)
	_borde.clear()
	for s in [-1.0, 1.0]:
		_borde.append(_caja_fisica(-H - 0.3, H + 0.3, 0.0, 3.0, s * H - 0.3 if s > 0.0 else s * H - 0.3, s * H + 0.3 if s > 0.0 else s * H + 0.3, _fisica))
		_borde.append(_caja_fisica(s * H - 0.3, s * H + 0.3, 0.0, 3.0, -H, H, _fisica))
	_pon_compuertas()


func _aplica_elevador() -> void:
	if _elevador == null:
		return
	# Suavizado en los extremos: un ascensor que arranca y para de golpe
	# se ve como un salto. Arrancar y frenar es lo que le da masa.
	var s := _pos * _pos * (3.0 - 2.0 * _pos)
	var y := _y if _externo else lerpf(ELEVADOR_ARRIBA, ELEVADOR_ABAJO, s)
	_y = y
	_elevador.position.y = y
	# La colision de la plataforma vive fuera del nodo escalado, asi que
	# hay que moverla aparte y en unidades de mundo. Sin esto se puede
	# caminar sobre una plataforma que ya no esta ahi.
	if is_instance_valid(_fisica_plataforma):
		_fisica_plataforma.position.y = (y - _y_horneado) * ESCALA


# Cuanto ha bajado la plataforma respecto a la cubierta, en unidades y en
# positivo. Lo usa ShipController para que la nave baje con ella.
func caida() -> float:
	# En unidades de MUNDO: quien la usa -la nave- vive fuera del hangar
	# y no sabe nada de su escala.
	if _externo:
		return (ELEVADOR_ARRIBA - _y) * ESCALA
	var s := _pos * _pos * (3.0 - 2.0 * _pos)
	return (ELEVADOR_ARRIBA - ELEVADOR_ABAJO) * s * ESCALA
