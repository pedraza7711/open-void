extends RefCounted

# ============================================================
#  ASIENTO DE LA NAVE SOBRE EL TERRENO
#
#  El servidor posa la nave con su origen LANDING_CLEARANCE (3 u) sobre el
#  suelo del PUNTO CENTRAL y la endereza a la vertical radial. En llano da
#  igual; en una ladera o sobre lomas, las cinco patas de la Freelancer
#  (38 x 36 m) quedaban unas en el aire y otras enterradas, y cualquier
#  loma entre ellas atravesaba la panza.
#
#  Esto calcula, con la misma funcion de suelo que el servidor
#  (PrediccionVuelo._suelo -> getGroundRadius), como tiene que quedar la
#  nave para apoyarse de verdad:
#
#    1. Plano de minimos cuadrados por el suelo bajo las patas -> giro que
#       pone el plano de las patas paralelo a el (con tope).
#    2. Con ese giro, altura de cada pie y de la PANZA sobre el suelo.
#    3. Alza a lo largo de la vertical: patas de media sobre el suelo, sin
#       comprimir ninguna mas de lo que da la amortiguacion y con la panza
#       por encima del relieve.
#    4. Lo que sobra o falta en cada pie lo absorbe su pata (amortiguador).
#
#  Es un DESFASE VISUAL, como la bajada del ascensor del hangar: el
#  servidor no se entera y nada de la partida depende de el. Como sale del
#  mismo estado y de la misma funcion de terreno, todos los jugadores ven
#  la nave apoyada igual.
# ============================================================

# Pie de cada pata con el tren fuera, en coordenadas del pivote visual (morro
# a +Z). Medido en el .glb (tests/_mide_tren.gd): un punto (x, y, z) del .glb
# queda en (-x, y - 3, -z).
const PIES_FREELANCER := {
	"Tren_Pata_Delantero": Vector3(0.0, -2.967, 13.3),
	"Tren_Pata_Gondola_D_Del": Vector3(-9.4, -2.967, -1.5),
	"Tren_Pata_Gondola_D_Tra": Vector3(-9.4, -2.967, -12.9),
	"Tren_Pata_Gondola_I_Del": Vector3(9.4, -2.967, -1.5),
	"Tren_Pata_Gondola_I_Tra": Vector3(9.4, -2.967, -12.9),
}

# Inclinacion maxima que se le da a la nave para seguir la ladera. Mas alla
# de esto el servidor ya no deja posarse (pendiente_aterrizaje) y una nave
# muy tumbada se lee como un accidente.
const INCLINACION_MAX := 0.42          # rad, ~24 grados
# Recorrido de la amortiguacion: cuanto puede subir (comprimir) o bajar
# (extender) cada pata. La parte de arriba de la pata queda dentro del pozo
# del tren (1,3 m en las gondolas, 0,95 en el morro), asi que extender hasta
# esto no deja ver un hueco.
const COMPRIME_MAX := 0.6
const EXTIENDE_MAX := 0.85
# Amortiguacion: la suma de lo que se hunden las patas que tocan con la nave
# posada (5 patas en llano: 0,12 cada una). RIGIDEZ es la del muelle en las
# mismas unidades, la que hace de PESO el equilibrio: d(alza + R*sum c^2) = 0.
const PESO := 0.6
const RIGIDEZ := 1.0 / (2.0 * PESO)
# Separacion minima entre la panza y el relieve.
const HOLGURA_PANZA := 0.35
# Rejilla con la que se muestrea la panza.
const CELDA_PANZA := 1.5


# Puntos mas bajos del casco por celdas de la rejilla (x, z), en coordenadas
# del pivote. Solo la mitad de abajo: el resto nunca toca el suelo.
static func panza(malla: Mesh, xf: Transform3D, celda: float = CELDA_PANZA) -> PackedVector3Array:
	var minimos := {}
	for p in malla.get_faces():
		var q: Vector3 = xf * p
		if q.y > 0.0:
			continue
		var k := Vector2i(floori(q.x / celda), floori(q.z / celda))
		var v: Vector3 = minimos.get(k, Vector3(0.0, INF, 0.0))
		if q.y < v.y:
			minimos[k] = q
	var out := PackedVector3Array()
	for k in minimos:
		out.append(minimos[k])
	return out


# `o`: origen del pivote tal como lo pone el servidor; `b`: su base (columnas
# lado, arriba, morro); `c`: centro del planeta; `suelo`: Callable(dir) ->
# radio del suelo en esa direccion. `panza_gruesa`, la misma panza con menos
# puntos, para la busqueda (la final se comprueba con la fina).
#
# Devuelve {"giro": Basis a premultiplicar por la base, "alza": metros a lo
# largo de la vertical, "patas": Array[float] extension de cada pata en el
# orden de `pies` (positivo = sale hacia abajo)}.
#
# Un plano de minimos cuadrados por el suelo de las patas no basta: sobre
# lomas, con una joroba bajo la panza, la nave tiene que subir y con esa
# inclinacion ya no llegan las patas (medido: pies a 6 m del suelo). Se parte
# del plano y se BUSCA la inclinacion que deja todas las patas dentro de su
# recorrido con la panza libre.
static func calcula(o: Vector3, b: Basis, c: Vector3, suelo: Callable,
		pies: Array, panza_pts: PackedVector3Array,
		panza_gruesa: PackedVector3Array = PackedVector3Array()) -> Dictionary:
	if panza_gruesa.is_empty():
		panza_gruesa = panza_pts
	var bi := b.inverse()
	# --- 1. Plano del suelo bajo las patas, en el marco de la nave ---
	var sxx := 0.0; var sxz := 0.0; var szz := 0.0; var sx := 0.0; var sz := 0.0
	var sy := 0.0; var sxy := 0.0; var szy := 0.0
	var n := float(pies.size())
	for f in pies:
		var w: Vector3 = o + b * (f as Vector3)
		var dir := (w - c).normalized()
		var l: Vector3 = bi * (c + dir * float(suelo.call(dir)) - o)
		sxx += l.x * l.x; sxz += l.x * l.z; szz += l.z * l.z
		sx += l.x; sz += l.z
		sy += l.y; sxy += l.x * l.y; szy += l.z * l.y
	# y = a + gx*x + gz*z. Matriz simetrica: filas = columnas.
	var m := Basis(Vector3(n, sx, sz), Vector3(sx, sxx, sxz), Vector3(sz, sxz, szz))
	var centro := Vector2.ZERO
	if absf(m.determinant()) > 1e-6:
		var sol: Vector3 = m.inverse() * Vector3(sy, sxy, szy)
		centro = Vector2(sol.y, sol.z)

	# --- 2. Busqueda de la inclinacion, gruesa y luego fina ---
	# Se busca la pose de MENOR ENERGIA, como se asentaria de verdad: el
	# centro de masas lo mas bajo posible mas lo que cuesta comprimir los
	# amortiguadores. Minimizar "cuanto cuelga cada pata" no es eso: en una
	# cresta dejaba la nave en equilibrio sobre las dos patas del medio, con
	# morro y cola en el aire. Con la energia, se vence hacia el lado en el
	# que de verdad se apoyaria.
	var mejor := _prueba(centro, o, b, bi, c, suelo, pies, panza_gruesa)
	var llano := _prueba(Vector2.ZERO, o, b, bi, c, suelo, pies, panza_gruesa)
	if llano["coste"] < mejor["coste"]:
		mejor = llano
	for fase in [[0.08, 4], [0.025, 2]]:
		var paso: float = fase[0]
		var ancho: int = fase[1]
		var base: Vector2 = mejor["pendiente"]
		for i in range(-ancho, ancho + 1):
			for j in range(-ancho, ancho + 1):
				if i == 0 and j == 0:
					continue
				var r := _prueba(base + Vector2(i, j) * paso, o, b, bi, c, suelo, pies, panza_gruesa)
				if r["coste"] < mejor["coste"]:
					mejor = r
	# La elegida, con la panza fina.
	return _prueba(mejor["pendiente"], o, b, bi, c, suelo, pies, panza_pts)


# Pendiente (gx, gz) del plano de las patas en el marco de la nave -> pose y
# su energia. El giro es alrededor del origen del pivote, que se toma como
# centro de masas: su altura es el alza.
static func _prueba(g: Vector2, o: Vector3, b: Basis, bi: Basis, c: Vector3,
		suelo: Callable, pies: Array, panza_pts: PackedVector3Array) -> Dictionary:
	var normal := Vector3(-g.x, 1.0, -g.y).normalized()
	var ang := acos(clampf(normal.y, -1.0, 1.0))
	if ang > INCLINACION_MAX:
		normal = Vector3.UP.slerp(normal, INCLINACION_MAX / ang).normalized()
		ang = INCLINACION_MAX
		g = Vector2(-normal.x, -normal.z) / normal.y
	var giro := Basis()
	if ang > 1e-5:
		giro = b * Basis(Quaternion(Vector3.UP, normal)) * bi
	var bg := giro * b
	# t: alza a la que cada pie justo toca el suelo.
	var t: Array[float] = []
	for f in pies:
		t.append(-_altura(o + bg * (f as Vector3), c, suelo))
	var panza_min := INF
	for p in panza_pts:
		panza_min = minf(panza_min, _altura(o + bg * p, c, suelo))
	# Equilibrio: el peso lo aguantan las patas que tocan, cada una
	# comprimida lo que le corresponde. Suma de compresiones = PESO:
	# sum(max(0, t_i - a)) = PESO, que es lineal a trozos en a.
	var orden: Array[float] = t.duplicate()
	orden.sort()
	orden.reverse()
	var alza: float = orden[0] - PESO
	var suma := 0.0
	for k in orden.size():
		suma += orden[k]
		var a := (suma - PESO) / float(k + 1)
		var siguiente: float = orden[k + 1] if k + 1 < orden.size() else -INF
		if a >= siguiente:
			alza = a
			break
	# Limites duros: ninguna pata mas alla de su recorrido y la panza libre.
	var suelo_alza: float = orden[0] - COMPRIME_MAX
	if panza_min < INF:
		suelo_alza = maxf(suelo_alza, HOLGURA_PANZA - panza_min)
	alza = maxf(alza, suelo_alza)
	var energia := alza
	var patas: Array[float] = []
	for ti in t:
		var comp := maxf(0.0, ti - alza)
		energia += RIGIDEZ * comp * comp
		# Cada pata sale hasta el suelo (la que no carga, colgando a tope).
		patas.append(clampf(alza - ti, -COMPRIME_MAX, EXTIENDE_MAX))
	return {"giro": giro, "alza": alza, "patas": patas, "coste": energia, "pendiente": g}


static func _altura(p: Vector3, c: Vector3, suelo: Callable) -> float:
	var r := p - c
	var d := r.length()
	return d - float(suelo.call(r / d))
