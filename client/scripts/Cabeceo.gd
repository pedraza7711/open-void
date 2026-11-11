extends RefCounted

# ============================================================
#  MOVIMIENTO DE CABEZA
#
#  La camara no va clavada al vehiculo ni al personaje: la cabeza tiene
#  inercia. Al acelerar se va hacia atras, al frenar hacia delante, y al
#  virar se escora hacia el exterior de la curva y se inclina hacia
#  dentro. Es lo que separa "una camara pegada a un objeto" de "ir
#  sentado dentro de algo".
#
#  MUELLE DE SEGUNDO ORDEN, no un lerp hacia un objetivo. La diferencia
#  se nota: un lerp llega y se para, y eso se lee como que la imagen se
#  arrastra. Un muelle con poco amortiguamiento se pasa un poco y vuelve,
#  que es lo que hace una cabeza de verdad. Y ademas es independiente de
#  los fotogramas por segundo, que un lerp con `k * delta` no es.
#
#  ES SOLO VISUAL. No toca la posicion de la nave ni la del piloto, ni el
#  encuadre que ve la fisica: se suma al ojo y se quita. Misma regla que
#  la lluvia, el trafico o el ascensor del hangar.
#
#  Los ejes de entrada y de salida son los del OBSERVADOR:
#      x  su derecha
#      y  su vertical
#      z  hacia donde mira
#  Quien lo use tiene que traducir a los suyos. Ojo, que no es lo mismo
#  en los dos sitios: el morro de la nave es su +Z local y su +X es el
#  lado IZQUIERDO -asi es como sale una base diestra con la vertical en
#  +Y-, mientras que el personaje mira hacia su -Z, que es el convenio de
#  camara de Godot.
# ============================================================

# Rigidez y amortiguamiento del muelle. Con estos valores la frecuencia
# propia son 6,8 rad/s -unos 0,9 s por vaiven- y el amortiguamiento 0,70:
# se pasa un 4% y vuelve, sin llegar a oscilar. Mas rigido se siente
# rigido; menos, mareante.
#
# Con 11 de amortiguamiento el rebote quedaba en un 0,4%, o sea invisible
# -y la integracion semi-implicita amortigua un poco de suyo, ademas-.
# Si no se pasa nada, esto es un lerp caro.
const RIGIDEZ := 46.0
const AMORTIGUACION := 9.5

# Cuanto se mueve y se inclina la cabeza A PLENA MANIOBRA.
#
# La entrada llega NORMALIZADA: 1 es la maniobra mas fuerte que da ese
# vehiculo, no una unidad por segundo al cuadrado. Es lo que hace que
# estos numeros signifiquen algo y que el mismo muelle valga para una
# nave que acelera a 120 u/s2 y para un piloto que anda a 25.
#
# Con gananciones absolutas -que fue el primer intento- la nave se pasaba
# de tope con solo tocar el gas y la cabeza se quedaba pegada al limite:
# un efecto de todo o nada en vez de una reaccion. Y con las ganancias
# que le iban bien a la nave, el piloto a pie no movia la cabeza.
const POR_ACELERACION := 0.075
const POR_GIRO := 0.045
const INCLINA_POR_ACEL := 0.020
const INCLINA_POR_GIRO := 0.030
# Cabeceo y alabeo del vehiculo: la cabeza se queda atras en el giro, asi
# que el horizonte gira MENOS que la carlinga y lo alcanza al parar. Solo
# los manda la nave -el piloto a pie no alabea-, pero son los que mas se
# usan volando con el raton: sin ellos, en cabina la cabeza solo se movia
# con el gas y con la guiñada, y apenas se notaba.
const INCLINA_POR_CABECEO := 0.040
const INCLINA_POR_ALABEO := 0.045
# Y el ojo se desplaza un poco al lado contrario del alabeo: va por encima
# del eje de giro, y la cabeza tarda en seguirlo.
const POR_ALABEO := 0.035

# Topes. Sin ellos, un choque o un tiron de mando manda la camara dentro
# del fuselaje o fuera del casco.
const TOPE_DESP := 0.11
const TOPE_GIRO := 0.045   # rad, unos 2,6 grados

# Paso maximo de integracion. Un fotograma perdido -una carga de malla,
# un cambio de sistema- daria un salto con el muelle disparado.
const PASO_MAXIMO := 0.05

# Desplazamiento del ojo, en unidades del mundo y en ejes del observador.
var desplazamiento: Vector3 = Vector3.ZERO
# Inclinacion de la cabeza: x cabeceo, y guiñada, z alabeo. Radianes.
var giro: Vector3 = Vector3.ZERO

var _v_desp: Vector3 = Vector3.ZERO
var _v_giro: Vector3 = Vector3.ZERO


# `acel` es la aceleracion del observador en sus propios ejes y `guinada`
# su velocidad de giro alrededor de la vertical, POSITIVA GIRANDO A LA
# IZQUIERDA. Las dos van NORMALIZADAS: 1 es lo mas fuerte que da ese
# vehiculo. Cada uno divide por lo suyo, que es lo unico que sabe. `escala` es el tamaño del mundo: el
# piloto a pie vive en un hangar escalado y su cabeza tiene que moverse
# en la misma proporcion.
#
# `cabeceo` y `alabeo` son las velocidades de giro del VEHICULO,
# normalizadas igual: cabeceo positivo levantando el morro, alabeo
# positivo bajando el ala derecha. Por defecto cero, que es lo que tiene
# quien va de pie.
#
# La guiñada entra como numero suelto y no dentro de un vector de
# velocidad angular a proposito: es lo unico que se usa, y un vector con
# dos componentes que nadie lee es una trampa esperando a que alguien las
# rellene y no pase nada.
func actualiza(delta: float, acel: Vector3, guinada: float, escala: float = 1.0,
		cabeceo: float = 0.0, alabeo: float = 0.0) -> void:
	var dt: float = minf(maxf(delta, 0.0), PASO_MAXIMO)
	if dt <= 0.0:
		return

	# --- A donde querria irse la cabeza ---
	var obj_desp := Vector3(
		# La curva la echa hacia FUERA, y una aceleracion lateral la echa
		# al lado contrario.
		guinada * POR_GIRO - acel.x * POR_ACELERACION - alabeo * POR_ALABEO,
		-acel.y * POR_ACELERACION,
		# Acelerar hacia delante la deja atras.
		-acel.z * POR_ACELERACION)
	obj_desp = _limita(obj_desp, TOPE_DESP) * escala

	var obj_giro := Vector3(
		# Acelerando, la barbilla sube. Levantando el morro, la cabeza se
		# queda atras y mira algo mas abajo que la carlinga.
		acel.z * INCLINA_POR_ACEL - cabeceo * INCLINA_POR_CABECEO,
		# La cabeza se retrasa al girar, poco.
		-guinada * INCLINA_POR_GIRO * 0.4,
		# Y se inclina hacia DENTRO de la curva, como en una moto. Alabeando,
		# la cabeza se queda derecha mientras la carlinga gira: respecto a
		# ella, ladeada al lado contrario.
		-guinada * INCLINA_POR_GIRO - alabeo * INCLINA_POR_ALABEO)
	obj_giro = _limita(obj_giro, TOPE_GIRO)

	# --- Muelle ---
	var a_desp := (obj_desp - desplazamiento) * RIGIDEZ - _v_desp * AMORTIGUACION
	_v_desp += a_desp * dt
	desplazamiento += _v_desp * dt

	var a_giro := (obj_giro - giro) * RIGIDEZ - _v_giro * AMORTIGUACION
	_v_giro += a_giro * dt
	giro += _v_giro * dt

	# El muelle puede pasarse del objetivo, que es justo lo que se busca,
	# pero no del tope: ahi es donde la camara se sale del casco.
	desplazamiento = _limita(desplazamiento, TOPE_DESP * 1.6 * escala)
	giro = _limita(giro, TOPE_GIRO * 1.6)


# Vuelve al reposo de golpe. Para cambios de vista o de sistema, donde el
# salto de posicion no es movimiento y no debe sacudir la cabeza.
func asienta() -> void:
	desplazamiento = Vector3.ZERO
	giro = Vector3.ZERO
	_v_desp = Vector3.ZERO
	_v_giro = Vector3.ZERO


# Tope por COMPONENTE, no por longitud del vector: cada eje tiene su
# propio sentido y limitar el modulo dejaria que uno solo se comiera todo
# el margen.
static func _limita(v: Vector3, tope: float) -> Vector3:
	return Vector3(
		clampf(v.x, -tope, tope),
		clampf(v.y, -tope, tope),
		clampf(v.z, -tope, tope))
