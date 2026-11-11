extends RefCounted
class_name CockpitInterior

# ============================================================
#  INTERIOR DE CABINA
#
#  La vista en primera persona enseñaba el casco por fuera: sin
#  interior, lo unico que enmarca la vista es el morro. Esto añade lo
#  que hace que se lea como una cabina y no como una camara pegada a la
#  nave: montantes de carlinga, salpicadero e instrumentos.
#
#  Se construye alrededor del OJO DEL PILOTO, no del origen de la nave.
#  Todas las medidas de aqui son relativas a ese punto, asi que mover la
#  camara mueve la cabina con ella y no hay dos sitios que ajustar.
#
#  Dos superficies: estructura mate y pantallas emisivas. Asi los
#  instrumentos se ven encendidos de noche sin necesidad de un shader
#  propio.
# ============================================================

# Medidas, en unidades de nave. El casco mide 7.72 x 2.20 x 6.22, asi
# que una cabina de un solo piloto ronda 1.4 de ancho.
# La cabina se abre TODO lo que da el encuadre. Con 0.66 los montantes
# caian a media pantalla y partian el paisaje en tres; a 0.86 y con el
# parabrisas a 0.72 por delante, quedan justo por dentro del borde del
# cuadro (media apertura horizontal ~51 grados con el campo de vision
# del juego). Lo que enmarca la vista tiene que estar en el borde, no
# en medio de ella.
const MEDIO_ANCHO := 0.86
const ALTO_TECHO := 0.80
# El tablero, mas cerca y menos hundido que en el primer intento. A 0.92
# de distancia y 0.56 de caida quedaba a 31 grados bajo el ojo, casi
# fuera del cuadro: la vista se despejaba, si, pero los instrumentos
# dejaban de verse y el tablero pasaba a ser una franja negra sin nada.
# El tablero va CERCA y poco hundido: a 0.82 de distancia y 0.44 de
# caida quedaba 28 grados bajo el ojo, o sea al 80% de la pantalla y
# justo detras del morro de la nave, que se lo comia entero. Asi cae a
# unos 23 grados y sus instrumentos se leen por delante del morro.
const FONDO_SALPICADERO := 0.88     # por delante del ojo
const CAIDA_SALPICADERO := 0.40     # por debajo del ojo

# Muy oscuros a proposito. El interior de una cabina esta en penumbra:
# con la estrella del juego a 2.6 de energia, un albedo de 0.125 sale
# gris claro y la cabina parece de plastico blanco.
const COLOR_ESTRUCTURA := Color(0.022, 0.024, 0.028)
const COLOR_MONTANTE := Color(0.038, 0.040, 0.046)
const COLOR_MARCO := Color(0.045, 0.048, 0.055)
const COLOR_PANTALLA := Color(0.18, 0.72, 0.95)
const COLOR_PANTALLA_2 := Color(0.30, 0.55, 0.70)
const COLOR_AVISO := Color(1.0, 0.45, 0.12)
const COLOR_AMBAR := Color(1.0, 0.75, 0.20)
const COLOR_ROJO := Color(0.95, 0.18, 0.14)

# El montante CENTRAL se quito. Aunque estuviera descentrado, era una
# columna en mitad del parabrisas: en la referencia que se busca no hay
# ninguna, y es lo que mas cerraba la vista.


static func build() -> ArrayMesh:
	var mesh := ArrayMesh.new()

	# UNA sola superficie. Antes habia dos, estructura y placas
	# emisivas; las placas eran adorno y se fueron con ellas. Lo que se
	# enciende ahora son las pantallas de Avionica.gd, que no viven en
	# esta malla porque cada una lleva su propia textura.
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	_estructura(st)
	_instrumentos(st)

	st.generate_normals()
	st.commit(mesh)

	return mesh


# Caja de caras planas. Se construye a mano en vez de con BoxMesh para
# poder meterlo todo en una sola malla y un solo dibujado.
static func _caja(st: SurfaceTool, centro: Vector3, medidas: Vector3,
		giro: Vector3 = Vector3.ZERO) -> void:
	var b := Basis.from_euler(giro)
	var h := medidas * 0.5

	var caras := [
		[Vector3(0, 1, 0), [Vector3(-h.x, h.y, -h.z), Vector3(-h.x, h.y, h.z), Vector3(h.x, h.y, h.z), Vector3(h.x, h.y, -h.z)]],
		[Vector3(0, -1, 0), [Vector3(-h.x, -h.y, -h.z), Vector3(h.x, -h.y, -h.z), Vector3(h.x, -h.y, h.z), Vector3(-h.x, -h.y, h.z)]],
		[Vector3(0, 0, 1), [Vector3(-h.x, -h.y, h.z), Vector3(h.x, -h.y, h.z), Vector3(h.x, h.y, h.z), Vector3(-h.x, h.y, h.z)]],
		[Vector3(0, 0, -1), [Vector3(h.x, -h.y, -h.z), Vector3(-h.x, -h.y, -h.z), Vector3(-h.x, h.y, -h.z), Vector3(h.x, h.y, -h.z)]],
		[Vector3(1, 0, 0), [Vector3(h.x, -h.y, h.z), Vector3(h.x, -h.y, -h.z), Vector3(h.x, h.y, -h.z), Vector3(h.x, h.y, h.z)]],
		[Vector3(-1, 0, 0), [Vector3(-h.x, -h.y, -h.z), Vector3(-h.x, -h.y, h.z), Vector3(-h.x, h.y, h.z), Vector3(-h.x, h.y, -h.z)]],
	]

	for cara in caras:
		var p: Array = cara[1]
		var v0: Vector3 = centro + b * (p[0] as Vector3)
		var v1: Vector3 = centro + b * (p[1] as Vector3)
		var v2: Vector3 = centro + b * (p[2] as Vector3)
		var v3: Vector3 = centro + b * (p[3] as Vector3)
		# Bobinado horario visto desde fuera, que es el que Godot toma
		# como cara frontal.
		st.add_vertex(v0); st.add_vertex(v2); st.add_vertex(v1)
		st.add_vertex(v0); st.add_vertex(v3); st.add_vertex(v2)


# Transformada del tablero. La comparten la caja y los instrumentos: si
# cada uno la calculase por su lado, las pantallas acabarian flotando o
# enterradas en cuanto se tocase la inclinacion.
const SALP_GIRO := -24.0

static func _salpicadero_centro() -> Vector3:
	return Vector3(0.0, -CAIDA_SALPICADERO, FONDO_SALPICADERO)


static func _salpicadero_base() -> Basis:
	return Basis.from_euler(Vector3(deg_to_rad(SALP_GIRO), 0.0, 0.0))


# Punto SOBRE la superficie del tablero, no dentro de el.
static func _sobre_salpicadero(desplazamiento: Vector3) -> Vector3:
	return _salpicadero_centro() + _salpicadero_base() * desplazamiento


# Panel de instrumentos: marco oscuro con una pantalla encendida
# embutida. Es la pieza que mas se repite, asi que va en una funcion.
static func _panel(estruct: SurfaceTool, luz: SurfaceTool, centro: Vector3,
		medidas: Vector3, giro: Vector3, color_luz: Color) -> void:
	var b := Basis.from_euler(giro)
	estruct.set_color(COLOR_MARCO)
	_caja(estruct, centro, medidas, giro)
	# La pantalla sale por la cara que mira AL PILOTO, que es el -Z local
	# del panel. Con +Z quedaba en la cara de atras y desde la cabina solo
	# se veia el marco oscuro.
	luz.set_color(color_luz)
	_caja(luz, centro - b * Vector3(0.0, 0.0, medidas.z * 0.5 + 0.008),
		Vector3(medidas.x * 0.86, medidas.y * 0.78, 0.012), giro)


static func _estructura(st: SurfaceTool) -> void:
	st.set_color(COLOR_ESTRUCTURA)

	# --- Tablero bajo ---
	# Mas hondo y mas abajo que antes: lo que se busca es una repisa por
	# debajo de la linea de vision, no un mueble delante de la cara.
	_caja(st, _salpicadero_centro(),
		Vector3(MEDIO_ANCHO * 2.0, 0.14, 0.40), Vector3(deg_to_rad(SALP_GIRO), 0.0, 0.0))
	_caja(st, Vector3(0.0, -CAIDA_SALPICADERO - 0.30, FONDO_SALPICADERO - 0.10),
		Vector3(MEDIO_ANCHO * 2.0, 0.50, 0.34))

	# --- Consolas laterales ---
	# Pegadas al costado y por debajo del ojo: a la altura de antes
	# entraban en el cuadro como dos bloques grises.
	for lado in [-1.0, 1.0]:
		_caja(st, Vector3(lado * (MEDIO_ANCHO - 0.03), -0.46, 0.24),
			Vector3(0.20, 0.34, 0.94), Vector3(0.0, 0.0, deg_to_rad(-9.0 * lado)))

	st.set_color(COLOR_MONTANTE)

	# --- Montantes laterales ---
	# Finos. Un montante de 0.10 a 0.72 del ojo tapa unos 8 grados de
	# paisaje cada uno; a 0.05, la mitad.
	for lado in [-1.0, 1.0]:
		_caja(st, Vector3(lado * MEDIO_ANCHO, 0.14, 0.72),
			Vector3(0.052, 1.10, 0.075), Vector3(deg_to_rad(18.0), 0.0, deg_to_rad(-7.0 * lado)))
		_caja(st, Vector3(lado * (MEDIO_ANCHO + 0.04), 0.06, -0.42),
			Vector3(0.10, 1.10, 0.12), Vector3(deg_to_rad(-10.0), 0.0, deg_to_rad(-5.0 * lado)))

	# --- Techo ---
	# Una banda fina y alta, no una consola colgando por delante de la
	# frente. La de antes se comia la parte de arriba del parabrisas, que
	# es justo por donde se ven las torres al volar entre ellas.
	_caja(st, Vector3(0.0, ALTO_TECHO - 0.04, 0.62),
		Vector3(MEDIO_ANCHO * 2.0 + 0.06, 0.11, 0.26), Vector3(deg_to_rad(30.0), 0.0, 0.0))
	_caja(st, Vector3(0.0, ALTO_TECHO + 0.10, 0.05),
		Vector3(MEDIO_ANCHO * 2.0 + 0.10, 0.14, 1.25))

	# --- Cierre trasero ---
	# Mas atras: a 0.62 del ojo, el mamparo llenaba medio encuadre en
	# cuanto se giraba la cabeza.
	_caja(st, Vector3(0.0, 0.05, -1.05),
		Vector3(MEDIO_ANCHO * 2.0 + 0.12, 1.25, 0.14))

	# --- Costados: ventanilla, no muro ---
	# Antes cada costado era una plancha de 1.25 de alto pegada a la
	# oreja: mirando a izquierda o derecha se veia una pared gris y nada
	# mas. Se deja antepecho abajo, riel arriba y un montante fino en
	# medio; entre ellos, cristal.
	for lado in [-1.0, 1.0]:
		var x: float = lado * (MEDIO_ANCHO + 0.06)
		# Antepecho, por debajo de la linea de vision.
		_caja(st, Vector3(x, -0.44, -0.10), Vector3(0.09, 0.46, 1.25))
		# Riel del techo.
		_caja(st, Vector3(x, ALTO_TECHO - 0.06, -0.10), Vector3(0.09, 0.16, 1.25))
		# Montante intermedio, entre la ventanilla de delante y la de atras.
		_caja(st, Vector3(x, 0.12, -0.12), Vector3(0.07, 0.90, 0.075),
			Vector3(deg_to_rad(-6.0), 0.0, 0.0))


# Media altura de la caja del tablero: las pantallas se apoyan sobre
# ella, no dentro.
const TAPA_TABLERO := 0.07   # media altura de la caja del tablero


static func _instrumentos(estruct: SurfaceTool) -> void:
	# Ya no hay placas de color.
	#
	# Lo que habia aqui eran nueve rectangulos encendidos -dos pantallas,
	# un radar, una cinta de avisos, cuatro testigos y dos tiras- que no
	# decian nada: color fijo, tamaño fijo, y ni uno solo conectado al
	# estado de la nave. Se veian bien en una foto y eran mentira.
	#
	# En su lugar van instrumentos de verdad, en Avionica.gd: pantallas
	# con su propio lienzo, que leen velocidad, altura, actitud, rumbo,
	# integridad, bodega y objetivo. Aqui solo queda el MARCO de cada
	# una, que si es geometria.
	for p in pantallas():
		var b: Basis = p["base"]
		var an: float = float(p["ancho"])
		var al: float = float(p["alto"])
		# Reborde: un cajetin detras del cristal.
		#
		# HONDO, 0.145. Con los 0.014 de antes, una pantalla girada hacia
		# el piloto levantaba un canto del tablero y se veia flotando en el
		# aire. Asi el cajetin baja hasta enterrarse en la tapa por su lado
		# corto y la pantalla parece encastrada, que es lo que es.
		estruct.set_color(COLOR_MARCO)
		_caja(estruct, p["centro"] - b * Vector3(0.0, 0.0, 0.075),
			Vector3(an + 0.030, al + 0.030, 0.145), b.get_euler())


# Donde va cada pantalla, en el espacio del OJO DEL PILOTO.
#
# Vive aqui y no en Avionica porque es GEOMETRIA de la cabina: el marco
# se dibuja a partir de esta misma lista, asi que cristal y reborde no
# pueden separarse por mucho que se muevan.
#
# La base gira el rectangulo -que nace mirando a +Z- hasta apoyarlo sobre
# la tapa del tablero, y luego le da media vuelta para que su lado de
# arriba sea el LEJANO. Sin esa media vuelta los instrumentos salen del
# reves, que en un horizonte artificial no es un detalle.
static func pantallas() -> Array:
	var alto_tapa := TAPA_TABLERO + 0.006
	# Cuanto se gira cada pantalla hacia el piloto, de 0 -tumbada del
	# todo, como estaban- a 1 -mirandole a la cara-. Crece con lo
	# apartada que este: la que tiene delante casi no necesita giro y las
	# de los extremos si, que es lo que hace que la avionica RODEE al
	# piloto en vez de estar tirada sobre una mesa.
	#
	# Es un giro PEQUEÑO, tope 0,35. Con 0,55 las de los extremos
	# levantaban tanto el canto lejano que asomaban por encima del
	# tablero contra el cielo, y ademas se quedaban casi de canto: se
	# leian peor que tumbadas, que es justo lo contrario de lo que se
	# busca.
	var sitios := [
		{"modo": "nave", "x": 0.58, "ancho": 0.44, "alto": 0.22,
			"lienzo": Vector2i(256, 128)},
		{"modo": "vuelo", "x": 0.10, "ancho": 0.46, "alto": 0.23,
			"lienzo": Vector2i(256, 128)},
		{"modo": "radar", "x": -0.36, "ancho": 0.36, "alto": 0.23,
			"lienzo": Vector2i(190, 121)},
		{"modo": "avisos", "x": -0.70, "ancho": 0.28, "alto": 0.14,
			"lienzo": Vector2i(128, 64)},
	]

	var arriba_tapa := _salpicadero_base().y
	var plana := _base_pantalla(Vector3.ZERO, 0.0)

	var salida: Array = []
	for p in sitios:
		var centro: Vector3 = _sobre_salpicadero(
			Vector3(float(p["x"]), alto_tapa, 0.0))
		var mezcla: float = clampf(absf(float(p["x"])) * 0.55, 0.0, 0.35)
		var base := _base_pantalla(centro, mezcla)

		# LA PANTALLA SE SUBE HASTA QUE NINGUN CANTO QUEDA BAJO LA TAPA.
		#
		# Inclinandola sin mas, la parte que se acerca al piloto se hunde
		# por debajo del tablero y el tablero la TAPA: se perdia la fila
		# de abajo de las tres pantallas de los extremos. En una captura
		# de frente al tablero no se nota nada; se ve jugando.
		#
		# Y la subida no sale de una formula con el alto: la inclinacion
		# no es un cabeceo limpio, porque el ojo tambien esta a un LADO de
		# las pantallas de los extremos, asi que tuercen en las dos
		# direcciones a la vez. Compensando solo el alto seguian hundidas
		# 25 milimetros. Se miden las cuatro esquinas y se sube lo que
		# baje la peor, que ademas no hay que rehacer si se cambian los
		# tamaños.
		centro += arriba_tapa * (_hundimiento(base, arriba_tapa,
			float(p["ancho"]), float(p["alto"])) + 0.004)
		# Y se rehace la orientacion desde el sitio definitivo: el angulo
		# hacia el ojo cambia al subirla, poco, pero cambia.
		base = _base_pantalla(centro, mezcla)

		salida.append({
			"modo": p["modo"],
			"centro": centro,
			"base": base,
			"ancho": p["ancho"],
			"alto": p["alto"],
			"lienzo": p["lienzo"],
		})
	return salida


# Cuanto baja la esquina mas honda de una pantalla inclinada respecto de
# su centro. Cero si esta tumbada.
static func _hundimiento(base: Basis, arriba: Vector3, ancho: float, alto: float) -> float:
	var peor := 0.0
	for sx in [-1.0, 1.0]:
		for sy in [-1.0, 1.0]:
			var d: float = (base.x * (sx * ancho * 0.5)
				+ base.y * (sy * alto * 0.5)).dot(arriba)
			peor = minf(peor, d)
	return -peor


# Orientacion de una pantalla: entre tumbada sobre el tablero y mirando
# al ojo del piloto.
#
# El ojo es el ORIGEN de toda esta geometria, asi que la direccion hacia
# el es simplemente el centro de la pantalla cambiado de signo.
#
# El "arriba" de la pantalla se saca proyectando el de la version
# tumbada, no de un eje fijo: asi los instrumentos no se ladean al
# girarlos. Un horizonte artificial escorado 20 grados por el soporte
# seria peor que no tenerlo.
static func _base_pantalla(centro: Vector3, mezcla: float) -> Basis:
	# Tumbada: el rectangulo nace mirando a +Z, se apoya sobre la tapa y
	# se le da media vuelta para que su lado de arriba sea el LEJANO.
	var plana := _salpicadero_base() 		* Basis(Vector3(1.0, 0.0, 0.0), -PI * 0.5) 		* Basis(Vector3(0.0, 0.0, 1.0), PI)
	if mezcla <= 0.0001 or centro.length_squared() < 0.000001:
		return plana

	var al_ojo := (-centro).normalized()
	var n := plana.z.lerp(al_ojo, mezcla)
	if n.length_squared() < 0.000001:
		return plana
	n = n.normalized()

	var arr := plana.y - n * plana.y.dot(n)
	if arr.length_squared() < 0.000001:
		return plana
	arr = arr.normalized()
	# Base diestra: derecha x arriba = normal.
	return Basis(arr.cross(n).normalized(), arr, n)


# Materiales: estructura mate y pantallas emisivas.
static func materials() -> Array:
	var estructura := StandardMaterial3D.new()
	# UN SOLO tono para toda la estructura, en el albedo del material y no
	# en el color de vertice.
	#
	# La malla lleva sus colores -comprobado: la superficie 0 tiene COLOR
	# y su primer valor es (0.0196, 0.0235, 0.0275)- pero con sombreado
	# normal no se aplicaban: la cabina salia gris claro, como de plastico
	# blanco, que es justo lo que los comentarios de arriba dicen que se
	# queria evitar. Se vio tiñendo el material de rojo: si los colores de
	# vertice contasen, un albedo rojo por 0.02 seria casi negro, y salio
	# rojo claro.
	#
	# Los tres tonos de estructura que habia se diferenciaban en 0.02 de
	# albedo: no se distinguian ni de cerca. Uno solo, y a la vista.
	estructura.vertex_color_use_as_albedo = false
	estructura.albedo_color = COLOR_MONTANTE
	# Sin brillo especular: con metallic 0.25 la estructura devolvia luz
	# de la estrella y la cabina salia gris claro en vez de en penumbra.
	estructura.roughness = 0.94
	estructura.metallic = 0.0
	# Se ve desde dentro: sin esto, las caras que dan al piloto se
	# descartan y la cabina se vuelve invisible.
	estructura.cull_mode = BaseMaterial3D.CULL_DISABLED

	return [estructura]

