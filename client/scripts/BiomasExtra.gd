extends RefCounted

# ============================================================
#  BIOMAS EXTRA (regiones)
#
#  Cinco biomas mas, repartidos por COMARCAS de varios kilometros sobre
#  los continentes de los planetas que los tengan activados:
#
#    SABANA   - pasto dorado, baobabs y acacias, aire de polvo sepia
#    PANTANO  - charcas, sauces colgantes y juncos, niebla verde
#    PRADERA  - prado verde intenso con arboles de copa redonda
#    SETAS    - bosque de setas gigantes con girasoles, aire ocre
#    AURORA   - dunas nevadas, cactus negros y cielo verde
#
#  Las comarcas son celdas de Voronoi sobre la esfera con el borde
#  fundido (softmax de la distancia a cada centro) y alabeado con senos,
#  para que la frontera sea irregular y no un arco de circulo.
#
#  CADA PLANETA trae las suyas (server/receta_planeta.js, `comarcas` del
#  perfil): que tipos lleva y en que proporcion, que parte se queda con el
#  bioma de siempre y un giro de tono. El numero de regiones sale del radio,
#  para que una comarca mida lo mismo en una luna que en un planeta de
#  100 km. ShipController lo registra aqui con registra() al cargar el
#  perfil, por la semilla del terreno, y todo el que llama a pesos() con esa
#  semilla recibe el reparto de ese planeta sin pasar nada mas. Sin registro
#  (bancos, planetas hechos a mano) vale el reparto de siempre: las cinco, 48
#  regiones.
#
#  La MISMA cuenta vive en shaders/biomas_extra.gdshaderinc: el shader la
#  usa para el color del suelo y esto para la niebla, las particulas y lo
#  que se siembra. Solo sin/cos/sqrt/exp y aritmetica entera para elegir
#  el tipo de cada centro: nada de hash de coma flotante, que no da lo
#  mismo en GLSL que en GDScript. Es puramente visual: el servidor no la
#  conoce, no hay paridad de colision que guardar.
# ============================================================

const CAT := preload("res://scripts/ComarcasCatalogo.gd")

const SABANA := 0
const PANTANO := 1
const PRADERA := 2
const SETAS := 3
const AURORA := 4
const NINGUNO := -1

# En el orden de ComarcasCatalogo.C (lo comprueba tests/comarcas_reparto.gd).
const CLAVES := ["sabana", "pantano", "pradera", "setas", "aurora",
	"otono", "taiga", "oasis", "salar", "dunas_rojas", "pedregal",
	"tundra", "hielo_azul", "geiseres", "bosque_nevado",
	"ceniza", "azufre", "lava", "basalto", "bandas", "canon_verde",
	"cristales", "luminosa"]
const NT := 23

# Regiones del reparto de siempre (sin registro).
const N := 48
# Dureza del borde del reparto de siempre: ~0,02 rad de transicion.
const K := 180.0

# Separacion entre centros vecinos que se busca en un planeta registrado.
# Con 48 regiones fijas, en un planeta de 85 km cada comarca medía ~40 km:
# habia pocas, enormes, y medio continente era una sola.
const ESPACIADO := 20000.0
# Ancho de la transicion entre dos comarcas, en metros.
const TRANSICION := 1500.0
# Tope de regiones (el bucle del shader cuesta).
const N_MIN := 32
const N_MAX := 320
# Huecos de la lista del shader (bx_lista_a y bx_lista_b, dos ivec4).
const LISTA_MAX := 8
# Tipos distintos por planeta (los arrays de 6 del shader).
const HUECOS_MAX := 6
# Separacion angular del reparto de siempre: el alabeo se escala respecto a
# ella para que la frontera se retuerza igual con mas regiones.
const THETA_48 := 0.511663

# Latitud (|y| del centro) a partir de la que solo cabe la comarca polar.
const POLAR := 0.62


# La entrada del catalogo de un tipo.
static func def(t: int) -> Dictionary:
	return CAT.C[t]


static func indice(id: String) -> int:
	return CLAVES.find(id)


class Cfg:
	var n := 48
	var k := 180.0
	# THETA_48 / separacion: cuanto mas finas son las regiones, mas apretado
	# el alabeo.
	var f := 1.0
	# Los tipos que lleva el planeta, uno por hueco (indices de CLAVES).
	var huecos := PackedInt32Array([SABANA, PANTANO, PRADERA, SETAS, AURORA])
	# Huecos de las regiones que no son polares, con repeticiones (la
	# proporcion). Vacia: fuera de los polos no hay comarcas.
	var lista := PackedInt32Array([0, 1, 2, 3])
	# Hueco de la comarca de los polos, o -1.
	var polar := 4
	var s := 0
	# % de regiones con el bioma de siempre.
	var libre := 20
	# Giro de tono de los colores de las comarcas, en vueltas.
	var tono := 0.0
	# Media separacion maxima a un centro mas el margen de la softmax: los
	# centros mas lejos que esto pesan menos de e^-12.
	var alcance := 1.0
	# Centros y tipos ya calculados para una semilla (pesos() se llama miles
	# de veces al sembrar: sin esto cada llamada repetia cos/sin/sqrt).
	var _semilla := NAN
	var _cen := PackedVector3Array()
	var _tip := PackedInt32Array()

	# Si el planeta lleva este tipo.
	func tiene(t: int) -> bool:
		return huecos.has(t)


static var _cfgs := {}
static var _defecto: Cfg = null


static func defecto() -> Cfg:
	if _defecto == null:
		_defecto = Cfg.new()
		_defecto.alcance = _alcance(_defecto.n, _defecto.k)
	return _defecto


static func _alcance(n: int, k: float) -> float:
	var theta := sqrt(4.0 * PI / float(n))
	return sqrt(pow(0.7 * theta, 2.0) + 24.0 / k)


static func _hueco(c: Cfg, t: int) -> int:
	var h := c.huecos.find(t)
	if h < 0 and c.huecos.size() < HUECOS_MAX:
		c.huecos.append(t)
		h = c.huecos.size() - 1
	return h


# Lo que manda el servidor en el perfil (`comarcas`): {tipos: ["pantano",...],
# polar: "aurora" | null, semilla, libre, tono}. Sin tipos ni polar, el
# planeta no tiene comarcas (lo dice biomasExtra) y no hace falta
# registrarlo. Las recetas de antes traian la aurora dentro de `tipos`.
static func registra(semilla: float, radio: float, comarcas: Dictionary) -> Cfg:
	var c := Cfg.new()
	c.n = clampi(roundi(4.0 * PI * pow(maxf(radio, 1.0) / ESPACIADO, 2.0)), N_MIN, N_MAX)
	var theta := sqrt(4.0 * PI / float(c.n))
	c.k = 2.0 * radio / (TRANSICION * theta)
	c.f = THETA_48 / theta
	c.alcance = _alcance(c.n, c.k)
	c.huecos = PackedInt32Array()
	c.lista = PackedInt32Array()
	c.polar = -1
	var polar = comarcas.get("polar")
	if polar != null and indice(str(polar)) >= 0:
		c.polar = _hueco(c, indice(str(polar)))
	var tipos = comarcas.get("tipos", [])
	if tipos is Array:
		for id in tipos:
			var t := indice(str(id))
			if t < 0:
				continue
			if t == AURORA and polar == null:
				if c.polar < 0:
					c.polar = _hueco(c, t)
				continue
			var h := _hueco(c, t)
			if h >= 0 and c.lista.size() < LISTA_MAX:
				c.lista.append(h)
	c.s = int(comarcas.get("semilla", 0))
	c.libre = int(comarcas.get("libre", 20))
	c.tono = float(comarcas.get("tono", 0.0))
	# La cache, ya aqui (hilo principal): la siembra no tendra que escribirla.
	_prepara(c, semilla)
	_cfgs[semilla] = c
	return c


static func config(semilla: float) -> Cfg:
	var c = _cfgs.get(semilla)
	return c if c != null else defecto()


static func _lineal(col: Color) -> Vector3:
	return Vector3(pow(col.r, 2.2), pow(col.g, 2.2), pow(col.b, 2.2))


const _MODOS := {"suave": 0.0, "lineal": 1.0, "dunas": 2.0, "bandas": 3.0}


# Los uniforms de biomas_extra.gdshaderinc, para cualquier material que lo
# incluya. El color de cada hueco ya va girado y en lineal.
static func aplica(mat: ShaderMaterial, semilla: float) -> void:
	var c := config(semilla)
	var l := PackedInt32Array(c.lista)
	l.resize(LISTA_MAX)
	mat.set_shader_parameter("bx_n", c.n)
	mat.set_shader_parameter("bx_k", c.k)
	mat.set_shader_parameter("bx_f", c.f)
	mat.set_shader_parameter("bx_lista_a", Vector4i(l[0], l[1], l[2], l[3]))
	mat.set_shader_parameter("bx_lista_b", Vector4i(l[4], l[5], l[6], l[7]))
	mat.set_shader_parameter("bx_lista_n", c.lista.size())
	mat.set_shader_parameter("bx_polar", c.polar)
	mat.set_shader_parameter("bx_s", c.s)
	mat.set_shader_parameter("bx_libre", c.libre)
	mat.set_shader_parameter("bx_alcance", c.alcance)
	var sa := PackedVector3Array()
	var sb := PackedVector3Array()
	var modo := PackedVector4Array()
	var charca := PackedVector4Array()
	var emis := PackedVector4Array()
	for h in range(HUECOS_MAX):
		if h >= c.huecos.size():
			sa.append(Vector3.ZERO)
			sb.append(Vector3.ZERO)
			modo.append(Vector4.ZERO)
			charca.append(Vector4.ZERO)
			emis.append(Vector4.ZERO)
			continue
		var d := def(c.huecos[h])
		var giro := 0.0 if d.get("sin_giro", false) else c.tono
		var suelo: Array = d["suelo"]
		sa.append(_lineal(_gira(suelo[0], giro)))
		sb.append(_lineal(_gira(suelo[1], giro)))
		var m: Array = d.get("manchas", [0.0, 1.0])
		var cod: float = _MODOS.get(d.get("modo", "suave"), 0.0)
		var bits := (1 if d.get("sin_playa", false) else 0) + (2 if d.get("tapa_nieve", false) else 0)
		modo.append(Vector4(m[0], m[1], cod, bits))
		var ch: Array = d.get("charcas", [Color.BLACK, 0.0])
		var chl := _lineal(_gira(ch[0], giro))
		charca.append(Vector4(chl.x, chl.y, chl.z, ch[1]))
		var br := _lineal(_gira(d.get("brillo", Color.BLACK), giro))
		emis.append(Vector4(br.x, br.y, br.z, d.get("lava", 0.0)))
	mat.set_shader_parameter("bx_suelo_a", sa)
	mat.set_shader_parameter("bx_suelo_b", sb)
	mat.set_shader_parameter("bx_modo", modo)
	mat.set_shader_parameter("bx_charcas", charca)
	mat.set_shader_parameter("bx_emis", emis)


static func centro(i: int, semilla: float, c: Cfg = null) -> Vector3:
	var n := c.n if c != null else N
	var fi := float(i)
	var z := 1.0 - 2.0 * (fi + 0.5) / float(n)
	var r := sqrt(maxf(1.0 - z * z, 0.0))
	var a := fi * 2.399963 + semilla * 1.7
	return Vector3(r * cos(a), z, r * sin(a))


# Mezcla entera de (i, s) en 0..46336. 46337^2 cabe en un int de 32 bits
# con signo: el GLSL da lo mismo sin desbordar.
static func _mezcla(i: int, s: int) -> int:
	var h := (i * 7919 + s * 104729 + 12345) % 46337
	h = (h * h + 7) % 46337
	return (h * 31 + i) % 46337


# Que hueco pone cada centro. Cerca de los polos solo la comarca polar (o
# el bioma de siempre); en el resto, uno de la lista del planeta. Un
# `libre` % se queda como estaba, para que lo de siempre siga existiendo.
static func hueco(i: int, cen: Vector3, c: Cfg) -> int:
	var h := _mezcla(i, c.s)
	if h % 100 < c.libre:
		return -1
	var h2 := h / 100
	if absf(cen.y) > POLAR:
		return c.polar if c.polar >= 0 and h2 % 2 == 0 else -1
	if c.lista.is_empty():
		return -1
	return c.lista[h2 % c.lista.size()]


# El tipo (indice de CLAVES) de cada centro, o NINGUNO.
static func tipo(i: int, cen: Vector3, c: Cfg = null) -> int:
	if c == null:
		c = defecto()
	var h := hueco(i, cen, c)
	return c.huecos[h] if h >= 0 else NINGUNO


static func alabeo(n: Vector3, semilla: float, f: float = 1.0) -> Vector3:
	var q := n + Vector3(sin(n.y * 9.0 * f + semilla), sin(n.z * 11.0 * f + semilla * 1.3),
		sin(n.x * 10.0 * f + semilla * 0.7)) * (0.06 / f) \
		+ Vector3(sin(n.z * 31.0 * f + semilla * 2.1), sin(n.x * 29.0 * f + semilla * 0.4),
		sin(n.y * 33.0 * f + semilla * 1.9)) * (0.018 / f)
	return q.normalized()


# Indices de los centros cuya y cae a menos de `alcance` de la del punto: la
# espiral de Fibonacci va de polo a polo, asi que son un tramo seguido. Un
# centro mas lejano en y lo esta tambien en angulo y no pesa nada.
static func tramo(qy: float, c: Cfg) -> Vector2i:
	var fn := float(c.n)
	var z_alto := minf(qy + c.alcance, 1.0)
	var z_bajo := maxf(qy - c.alcance, -1.0)
	var i0 := maxi(int(floor((fn * (1.0 - z_alto) - 1.0) * 0.5)), 0)
	var i1 := mini(int(ceil((fn * (1.0 - z_bajo) - 1.0) * 0.5)), c.n - 1)
	return Vector2i(i0, i1)


# Peso de cada tipo de comarca (NT, indices de CLAVES) en la direccion `n`
# (suman <= 1; lo que falta es el bioma de siempre). Softmax en una sola pasada: el maximo
# se va corrigiendo sobre la marcha.
# La siembra llama a pesos() desde varios hilos a la vez: los arrays se
# construyen aparte y se cambian de una vez, nunca se redimensionan en sitio
# (asi un hilo que lee nunca ve uno a medias).
static func _prepara(c: Cfg, semilla: float) -> void:
	if semilla == c._semilla and c._cen.size() == c.n and c._tip.size() == c.n:
		return
	var cen := PackedVector3Array()
	var tip := PackedInt32Array()
	cen.resize(c.n)
	tip.resize(c.n)
	for i in range(c.n):
		var v := centro(i, semilla, c)
		cen[i] = v
		tip[i] = tipo(i, v, c)
	c._cen = cen
	c._tip = tip
	c._semilla = semilla


static func pesos(n: Vector3, semilla: float) -> PackedFloat32Array:
	var c := config(semilla)
	_prepara(c, semilla)
	var cens := c._cen
	var tips := c._tip
	if cens.size() != c.n or tips.size() != c.n:
		return _pesos_lentos(n, semilla, c)
	var q := alabeo(n, semilla, c.f)
	var w := PackedFloat32Array()
	w.resize(NT)
	var tot := 0.0
	var dmax := -2.0
	var tr := tramo(q.y, c)
	for i in range(tr.x, tr.y + 1):
		var d := q.dot(cens[i])
		if d > dmax:
			var esc := exp((dmax - d) * c.k)
			tot *= esc
			for t in c.huecos:
				w[t] *= esc
			dmax = d
		var e := exp((d - dmax) * c.k)
		tot += e
		var ti := tips[i]
		if ti >= 0:
			w[ti] += e
	if tot > 0.0:
		for t in c.huecos:
			w[t] /= tot
	return w


# Sin la cache (otro hilo la esta cambiando): la misma cuenta, a pelo.
static func _pesos_lentos(n: Vector3, semilla: float, c: Cfg) -> PackedFloat32Array:
	var q := alabeo(n, semilla, c.f)
	var w := PackedFloat32Array()
	w.resize(NT)
	var tot := 0.0
	var dmax := -2.0
	var tr := tramo(q.y, c)
	for i in range(tr.x, tr.y + 1):
		var cen := centro(i, semilla, c)
		var d := q.dot(cen)
		if d > dmax:
			var esc := exp((dmax - d) * c.k)
			tot *= esc
			for t in c.huecos:
				w[t] *= esc
			dmax = d
		var e := exp((d - dmax) * c.k)
		tot += e
		var ti := tipo(i, cen, c)
		if ti >= 0:
			w[ti] += e
	if tot > 0.0:
		for t in c.huecos:
			w[t] /= tot
	return w


# Direccion del centro mas cercano de un bioma dado, para que los bancos de
# fotos encuentren cada comarca sin llevarla escrita.
static func centros_de(t: int, semilla: float) -> Array[Vector3]:
	var c := config(semilla)
	var lista: Array[Vector3] = []
	for i in range(c.n):
		var cen := centro(i, semilla, c)
		if tipo(i, cen, c) == t:
			lista.append(cen)
	return lista


static func _gira(col: Color, tono: float) -> Color:
	if absf(tono) < 0.0005:
		return col
	return Color.from_hsv(fposmod(col.h + tono, 1.0), col.s, col.v, col.a)


# El giro de tono de las comarcas del planeta (sin las que lo rehusan), para
# los colores del aire.
static func gira(col: Color, semilla: float, t: int = -1) -> Color:
	if t >= 0 and def(t).get("sin_giro", false):
		return col
	return _gira(col, config(semilla).tono)


# Los pesos de AmbientePlaneta.clasifica con cada comarca nueva sumada al
# bioma o comarca cuyo comportamiento hereda (`como`): para lo que no lee
# el catalogo -lechos de sonido, pasos, clima, particulas, cristal-.
static func pliega(pesos: Dictionary) -> Dictionary:
	var r := pesos.duplicate()
	for t in range(5, NT):
		var k: String = CLAVES[t]
		var p := float(r.get(k, 0.0))
		if p <= 0.0:
			continue
		var como: String = def(t).get("como", "verde")
		r[como] = float(r.get(como, 0.0)) + p
		r[k] = 0.0
	return r
