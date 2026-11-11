extends RefCounted
class_name VegetacionMallas

# ============================================================
#  MALLAS COMPARTIDAS PARA EL SEMBRADO DE TERRENO
#
#  Una sola malla de roca y una de vegetacion, generadas una vez con
#  una semilla fija -no cambian entre partidas- y repetidas por todo
#  el planeta via MultiMesh. La variedad no sale de tener mil mallas
#  distintas, sino de la escala, la rotacion y el color por instancia
#  que pone PlanetVegetation.gd.
# ============================================================

# Roca: un icosaedro con los vertices desplazados a mano.
#
# La primera version llevaba sombreado PLANO -cada cara con su propia
# normal constante-. Con solo veinte caras grandes, cada una se lee como
# un bloque de brillo fijo: al rodear la roca caminando, la cara que
# "engancha" la luz salta de una a la siguiente en escalones grandes, y
# ese salto de brillo viajando por la superficie se percibe como si la
# piedra girase sola, aunque su transformacion no cambie un bit. Se
# corrige con sombreado SUAVE: la normal de cada vertice es su propia
# direccion desde el centro -razonable para un bulto mas o menos esferico
# como este-, compartida entre las caras que lo tocan, asi que la luz se
# desliza en gradiente en vez de saltar de golpe.
static func malla_roca() -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = 918273

	var fi := (1.0 + sqrt(5.0)) / 2.0
	var base := [
		Vector3(-1, fi, 0), Vector3(1, fi, 0), Vector3(-1, -fi, 0), Vector3(1, -fi, 0),
		Vector3(0, -1, fi), Vector3(0, 1, fi), Vector3(0, -1, -fi), Vector3(0, 1, -fi),
		Vector3(fi, 0, -1), Vector3(fi, 0, 1), Vector3(-fi, 0, -1), Vector3(-fi, 0, 1),
	]
	# Vertices normalizados a esfera unidad y luego perturbados en radio
	# y posicion: una esfera perfecta se ve pulida, una piedra no.
	#
	# El jitter anterior -hasta 30% hacia adentro, mas otro tanto de
	# desplazamiento lateral- podia hundir un vertice mas que sus cinco
	# vecinos y volver CONCAVA esa esquina. Ahi el sentido de giro de la
	# cara se invierte, el recorte de caras traseras la oculta desde
	# fuera, y se ve directamente el hueco: la "cara interna" que
	# reportó el jugador. Limitado a un jitter que no puede voltear una
	# cara de un icosaedro de este tamaño.
	var puntos := []
	for v in base:
		var n: Vector3 = v.normalized()
		var radio := 1.0 + rng.randf_range(-0.12, 0.10)
		puntos.append(n * radio + Vector3(
			rng.randf_range(-0.05, 0.05),
			rng.randf_range(-0.05, 0.05),
			rng.randf_range(-0.05, 0.05)))

	var caras := [
		[0,11,5], [0,5,1], [0,1,7], [0,7,10], [0,10,11],
		[1,5,9], [5,11,4], [11,10,2], [10,7,6], [7,1,8],
		[3,9,4], [3,4,2], [3,2,6], [3,6,8], [3,8,9],
		[4,9,5], [2,4,11], [6,2,10], [8,6,7], [9,8,1],
	]

	# El color de verdad lo pone la instancia -tiñe segun el bioma que
	# pisa la roca-, asi que aqui solo va un contraste suave de base a
	# cresta que hace de oclusion ambiental barata. Si esto fuera un gris
	# de verdad, se multiplicaria con el tinte y todo saldria casi negro.
	var oscuro := Color(0.55, 0.55, 0.55)
	var claro := Color(1.0, 1.0, 1.0)

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Un solo vertice por punto -no uno por cara y vertice-, para que la
	# normal salga compartida y el sombreado sea de verdad continuo.
	for cara in caras:
		var idxs: Array = cara.duplicate()
		# Red de seguridad ademas del jitter acotado: si el desplazamiento
		# de un vertice hundio la cara y volteo su sentido de giro, esta
		# cara se veria desde dentro -el hueco que reporto el jugador-.
		# Se detecta comparando la normal geometrica real contra el
		# promedio de las normales de vertice, y si no coinciden se
		# invierte el orden para que el recorte de caras traseras
		# vuelva a mostrar el lado de fuera.
		var p0: Vector3 = puntos[idxs[0]]
		var p1: Vector3 = puntos[idxs[1]]
		var p2: Vector3 = puntos[idxs[2]]
		var normal_geom := (p1 - p0).cross(p2 - p0)
		var normal_prom := (p0.normalized() + p1.normalized() + p2.normalized())
		# Cara de fuera = giro HORARIO visto desde fuera (el frontal de
		# Godot). Estaba al reves: con el material de doble cara no se veia
		# ningun hueco, pero Godot le daba la vuelta a la normal de esa cara
		# "trasera" y la roca se iluminaba desde dentro -oscura del lado del
		# sol-. Ver VegetacionMallas._tri.
		if normal_geom.dot(normal_prom) > 0.0:
			idxs.reverse()
		for idx in idxs:
			var p: Vector3 = puntos[idx]
			var normal := p.normalized()
			var t := clampf((p.y + 1.3) / 2.6, 0.0, 1.0)
			st.set_color(oscuro.lerp(claro, t))
			st.set_normal(normal)
			st.add_vertex(p * 0.65)
	return st.commit()


# Mata de vegetacion: tres planos cruzados en el eje vertical, tecnica
# clasica de hierba/arbusto de bajo coste. A doble cara -el material
# desactiva el recorte de la trasera- para que no se vea hueca de perfil.
static func malla_vegetacion() -> ArrayMesh:
	# Mismo criterio que en la roca: la instancia pone el verde real
	# segun el bioma, esto solo da sombra de base a cresta.
	var base := Color(0.45, 0.45, 0.45)
	var punta := Color(1.0, 1.0, 1.0)

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in range(3):
		var ang := float(i) * PI / 3.0
		var lado := Vector3(cos(ang), 0.0, sin(ang)) * 0.45
		var p0 := -lado
		var p1 := lado
		var p2 := lado + Vector3(0.0, 1.0, 0.0)
		var p3 := -lado + Vector3(0.0, 1.0, 0.0)
		var normal := Vector3(-sin(ang), 0.0, cos(ang))
		for p in [p0, p1, p2, p0, p2, p3]:
			st.set_color(base.lerp(punta, clampf(p.y, 0.0, 1.0)))
			st.set_normal(normal)
			st.add_vertex(p)
	return st.commit()


# ------------------------------------------------------------
#  ARBOLES
#
#  Dos siluetas, las que se leen en un paisaje de colinas templadas: el
#  PINO (conos escalonados, oscuro, en las umbrias y en altura) y el arbol
#  de COPA REDONDA (encina, roble: bultos de follaje sobre un tronco corto,
#  el que salpica las laderas doradas). Poca geometria a proposito -se
#  siembran miles-; el volumen lo da el sombreado suave, no los triangulos.
#
#  Miden 1 de alto: la escala por instancia pone la altura real. El color
#  va en los vertices (tronco marron, follaje del color de bosque del
#  planeta, mas oscuro abajo -oclusion barata- y mas claro en la punta); la
#  instancia solo lo varia un poco.
# ------------------------------------------------------------

const TRONCO := Color(0.20, 0.14, 0.09)


# Un triangulo con su cara de FUERA como cara frontal de Godot, que es la
# de giro HORARIO visto desde fuera. Importa aunque el material sea de
# doble cara: con el recorte desactivado, Godot da la vuelta a la normal de
# la cara trasera, y un triangulo armado al reves se ilumina desde dentro
# -los arboles salian oscuros con el sol de frente y claros a contraluz-.
# Cada vertice es [posicion, normal, color]; la normal media dice que lado
# es el de fuera.
static func _tri(st: SurfaceTool, a: Array, b: Array, c: Array) -> void:
	var nm: Vector3 = (a[1] as Vector3) + (b[1] as Vector3) + (c[1] as Vector3)
	var geo := ((b[0] as Vector3) - (a[0] as Vector3)).cross((c[0] as Vector3) - (a[0] as Vector3))
	var orden := [a, c, b] if geo.dot(nm) > 0.0 else [a, b, c]
	for v in orden:
		st.set_color(v[2])
		st.set_normal(v[1])
		st.add_vertex(v[0])


static func _prisma(st: SurfaceTool, lados: int, r0: float, r1: float, y0: float, y1: float,
		c0: Color, c1: Color) -> void:
	for i in range(lados):
		var a0 := TAU * float(i) / float(lados)
		var a1 := TAU * float(i + 1) / float(lados)
		var d0 := Vector3(cos(a0), 0.0, sin(a0))
		var d1 := Vector3(cos(a1), 0.0, sin(a1))
		var inclina := (r0 - r1) / maxf(y1 - y0, 0.001)
		var n0 := (d0 + Vector3.UP * inclina).normalized()
		var n1 := (d1 + Vector3.UP * inclina).normalized()
		var v00 := d0 * r0 + Vector3.UP * y0
		var v10 := d1 * r0 + Vector3.UP * y0
		var v01 := d0 * r1 + Vector3.UP * y1
		var v11 := d1 * r1 + Vector3.UP * y1
		_tri(st, [v00, n0, c0], [v01, n0, c1], [v10, n1, c0])
		_tri(st, [v10, n1, c0], [v01, n0, c1], [v11, n1, c1])


# Cono de follaje con su tapa de abajo (vista desde debajo no queda hueco).
static func _cono(st: SurfaceTool, rng: RandomNumberGenerator, lados: int, r: float,
		y0: float, y1: float, c_base: Color, c_punta: Color) -> void:
	var punta := Vector3(rng.randf_range(-0.01, 0.01), y1, rng.randf_range(-0.01, 0.01))
	var fase := rng.randf() * TAU
	var aro := []
	for i in range(lados):
		var a := fase + TAU * float(i) / float(lados)
		var rr := r * rng.randf_range(0.85, 1.12)
		aro.append(Vector3(cos(a) * rr, y0 + rng.randf_range(-0.015, 0.015), sin(a) * rr))
	var pend := r / maxf(y1 - y0, 0.001)
	for i in range(lados):
		var p0: Vector3 = aro[i]
		var p1: Vector3 = aro[(i + 1) % lados]
		var n0 := (Vector3(p0.x, 0.0, p0.z).normalized() + Vector3.UP * pend).normalized()
		var n1 := (Vector3(p1.x, 0.0, p1.z).normalized() + Vector3.UP * pend).normalized()
		var np := (n0 + n1).normalized()
		_tri(st, [p0, n0, c_base], [punta, np, c_punta], [p1, n1, c_base])
		# Tapa inferior.
		var centro := Vector3(0.0, y0 + 0.02, 0.0)
		var c_tapa := c_base * 0.7
		_tri(st, [p0, Vector3.DOWN, c_tapa], [p1, Vector3.DOWN, c_tapa], [centro, Vector3.DOWN, c_tapa])


static func malla_pino(copa: Color) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = 55109
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_prisma(st, 5, 0.035, 0.022, -0.08, 0.30, TRONCO * 0.8, TRONCO)
	# Cuatro pisos que se estrechan hacia arriba y se solapan.
	var pisos := [[0.17, 0.46, 0.27], [0.34, 0.63, 0.22], [0.51, 0.80, 0.16], [0.67, 1.0, 0.10]]
	for k in range(pisos.size()):
		var p: Array = pisos[k]
		var t := float(k) / float(pisos.size() - 1)
		var c_base := copa * lerpf(0.55, 0.85, t)
		var c_punta := copa * lerpf(1.05, 1.35, t)
		c_base.a = 1.0
		c_punta.a = 1.0
		_cono(st, rng, 8, p[2], p[0], p[1], c_base, c_punta)
	return st.commit()


# Bulto de follaje: un icosaedro con los vertices removidos, normales
# suaves desde su centro.
# `alfa`: va al alfa del color de vertice. Las mallas con brillo nocturno
# lo usan como mascara (vegetacion_viento.gdshader); el resto, 1.
static func _bulto(st: SurfaceTool, rng: RandomNumberGenerator, centro: Vector3, radio: Vector3,
		c_abajo: Color, c_arriba: Color, y_min: float, y_max: float, alfa: float = 1.0) -> void:
	var fi := (1.0 + sqrt(5.0)) / 2.0
	var base := [
		Vector3(-1, fi, 0), Vector3(1, fi, 0), Vector3(-1, -fi, 0), Vector3(1, -fi, 0),
		Vector3(0, -1, fi), Vector3(0, 1, fi), Vector3(0, -1, -fi), Vector3(0, 1, -fi),
		Vector3(fi, 0, -1), Vector3(fi, 0, 1), Vector3(-fi, 0, -1), Vector3(-fi, 0, 1),
	]
	var caras := [
		[0,11,5], [0,5,1], [0,1,7], [0,7,10], [0,10,11],
		[1,5,9], [5,11,4], [11,10,2], [10,7,6], [7,1,8],
		[3,9,4], [3,4,2], [3,2,6], [3,6,8], [3,8,9],
		[4,9,5], [2,4,11], [6,2,10], [8,6,7], [9,8,1],
	]
	# Una subdivision: con las 20 caras del icosaedro la copa se leia como
	# una caja facetada; con 80 ya es un bulto redondo.
	var pts := []
	for v in base:
		pts.append(v.normalized())
	var medios := {}
	var caras2 := []
	for cara in caras:
		var m := []
		for e in [[cara[0], cara[1]], [cara[1], cara[2]], [cara[2], cara[0]]]:
			var clave := Vector2i(mini(e[0], e[1]), maxi(e[0], e[1]))
			if not medios.has(clave):
				medios[clave] = pts.size()
				pts.append(((pts[e[0]] as Vector3) + (pts[e[1]] as Vector3)).normalized())
			m.append(medios[clave])
		caras2.append([cara[0], m[0], m[2]])
		caras2.append([cara[1], m[1], m[0]])
		caras2.append([cara[2], m[2], m[1]])
		caras2.append([m[0], m[1], m[2]])
	for i in range(pts.size()):
		pts[i] = (pts[i] as Vector3) * rng.randf_range(0.90, 1.08)
	for cara in caras2:
		var vs := []
		for idx in cara:
			var d: Vector3 = pts[idx]
			var p := centro + d * radio
			var t := clampf((p.y - y_min) / maxf(y_max - y_min, 0.001), 0.0, 1.0)
			var col := c_abajo.lerp(c_arriba, t)
			col.a = alfa
			vs.append([p, (d / radio).normalized(), col])
		_tri(st, vs[0], vs[1], vs[2])


static func malla_frondoso(copa: Color) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = 90331
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_prisma(st, 6, 0.06, 0.04, -0.08, 0.50, TRONCO * 0.8, TRONCO)
	# Copa ancha y algo aplastada, como las encinas de las colinas secas.
	var bultos := [
		[Vector3(0.0, 0.66, 0.0), Vector3(0.36, 0.26, 0.36)],
		[Vector3(0.24, 0.56, 0.08), Vector3(0.24, 0.20, 0.24)],
		[Vector3(-0.22, 0.58, -0.10), Vector3(0.25, 0.20, 0.25)],
		[Vector3(-0.02, 0.80, 0.10), Vector3(0.24, 0.18, 0.24)],
	]
	for b in bultos:
		_bulto(st, rng, b[0], b[1], copa * 0.55, copa * 1.35, 0.36, 1.0)
	return st.commit()


# Mata de PASTO: hojas finas en abanico, cada una un triangulo largo
# ligeramente inclinado hacia fuera. Mide 1 de alto (la instancia pone la
# altura real, medio metro). Oscura en la base -la sombra entre hojas- y
# clara en la punta; el color de verdad lo pone la instancia, el del
# pasto que pisa.
static func malla_pasto() -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = 31337
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Base apenas mas oscura que la punta: con mas contraste la mata se veia
	# parda sobre el suelo del mismo pasto, como un adorno pegado encima.
	var base := Color(0.72, 0.72, 0.70)
	var punta := Color(1.10, 1.10, 1.02)
	var hojas := 11
	for i in range(hojas):
		var ang := TAU * float(i) / float(hojas) + rng.randf_range(-0.3, 0.3)
		var dir := Vector3(cos(ang), 0.0, sin(ang))
		var lado := Vector3(-dir.z, 0.0, dir.x)
		var r0 := rng.randf_range(0.0, 0.18)
		var alto := rng.randf_range(0.65, 1.0)
		var inclina := rng.randf_range(0.15, 0.45)
		var ancho := rng.randf_range(0.035, 0.06)
		var pie := dir * r0
		var tip := pie + dir * inclina * alto + Vector3.UP * alto
		var a := pie - lado * ancho
		var b := pie + lado * ancho
		# La normal da igual: el shader del pasto usa la vertical (normal_arriba).
		_tri(st, [a, Vector3.UP, base], [b, Vector3.UP, base], [tip, Vector3.UP, punta])
	return st.commit()


# Mata de FLORES: unos tallos finos con una cabeza en la punta. Los tallos
# llevan verde en el vertice y las cabezas blanco: el color de la flor lo
# pone la instancia, que multiplica a los dos (tallo verdoso, flor del
# color de la mancha). Mide 1 de alto, como el pasto.
static func malla_flores() -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7741
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var tallo := Color(0.42, 0.62, 0.30)
	var cabeza := Color(1.0, 1.0, 1.0)
	var centro := Color(1.0, 0.85, 0.35)
	for i in range(5):
		var ang := TAU * float(i) / 5.0 + rng.randf_range(-0.4, 0.4)
		var dir := Vector3(cos(ang), 0.0, sin(ang))
		var lado := Vector3(-dir.z, 0.0, dir.x)
		var pie := dir * rng.randf_range(0.0, 0.2)
		var alto := rng.randf_range(0.6, 1.0)
		var tip := pie + dir * rng.randf_range(0.05, 0.25) + Vector3.UP * alto
		var ancho := 0.025
		_tri(st, [pie - lado * ancho, Vector3.UP, tallo * 0.7], [pie + lado * ancho, Vector3.UP, tallo * 0.7], [tip, Vector3.UP, tallo])
		# Cabeza: un octaedro aplastado, petalos alrededor de un centro.
		var r := rng.randf_range(0.07, 0.10)
		var arriba := tip + Vector3.UP * r * 0.35
		var abajo := tip - Vector3.UP * r * 0.25
		var aro := []
		for k in range(5):
			var a := TAU * float(k) / 5.0 + ang
			aro.append(tip + Vector3(cos(a), 0.0, sin(a)) * r)
		for k in range(5):
			var p0: Vector3 = aro[k]
			var p1: Vector3 = aro[(k + 1) % 5]
			_tri(st, [p0, Vector3.UP, cabeza], [p1, Vector3.UP, cabeza], [arriba, Vector3.UP, centro])
			_tri(st, [p1, Vector3.DOWN, cabeza * 0.8], [p0, Vector3.DOWN, cabeza * 0.8], [abajo, Vector3.DOWN, cabeza * 0.8])
	return st.commit()


# ------------------------------------------------------------
#  FLORA DE LAS COMARCAS (BiomasExtra.gd)
#
#  Mismas reglas que los arboles de arriba: 1 de alto, color en los
#  vertices (en sRGB, como el resto), la instancia solo lo varia. Formas
#  sencillas y siluetas claras: lo que hace que un baobab se lea como tal
#  es el tronco de botella y la copa rala, no los triangulos.
# ------------------------------------------------------------

# Rama: un prisma entre dos puntos cualesquiera, no solo en vertical.
static func _rama(st: SurfaceTool, a: Vector3, b: Vector3, r0: float, r1: float, lados: int,
		c0: Color, c1: Color) -> void:
	var eje := (b - a).normalized()
	var ref := Vector3.UP if absf(eje.y) < 0.95 else Vector3.RIGHT
	var u := ref.cross(eje).normalized()
	var v := eje.cross(u)
	for i in range(lados):
		var a0 := TAU * float(i) / float(lados)
		var a1 := TAU * float(i + 1) / float(lados)
		var d0 := u * cos(a0) + v * sin(a0)
		var d1 := u * cos(a1) + v * sin(a1)
		_tri(st, [a + d0 * r0, d0, c0], [b + d0 * r1, d0, c1], [a + d1 * r0, d1, c0])
		_tri(st, [a + d1 * r0, d1, c0], [b + d0 * r1, d0, c1], [b + d1 * r1, d1, c1])


# Tronco de perfil libre: lista de [altura, radio], de abajo arriba.
static func _tronco(st: SurfaceTool, perfil: Array, lados: int, c_pie: Color, c_alto: Color) -> void:
	var y_fin: float = perfil[perfil.size() - 1][0]
	for k in range(perfil.size() - 1):
		var p0: Array = perfil[k]
		var p1: Array = perfil[k + 1]
		_prisma(st, lados, p0[1], p1[1], p0[0], p1[0],
			c_pie.lerp(c_alto, clampf(float(p0[0]) / y_fin, 0.0, 1.0)),
			c_pie.lerp(c_alto, clampf(float(p1[0]) / y_fin, 0.0, 1.0)))


# BAOBAB: tronco de botella, ramas cortas que se abren en la punta y
# matas de hoja pequeñas y ralas.
static func malla_baobab() -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = 40411
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var corteza := Color(0.40, 0.33, 0.29)
	_tronco(st, [[-0.06, 0.15], [0.10, 0.17], [0.30, 0.165], [0.48, 0.13], [0.62, 0.095], [0.70, 0.08]],
		9, corteza * 0.7, corteza * 1.1)
	var hoja := Color(0.30, 0.38, 0.13)
	for i in range(7):
		var ang := TAU * float(i) / 7.0 + rng.randf_range(-0.25, 0.25)
		var dir := Vector3(cos(ang), 0.0, sin(ang))
		var base := Vector3(0.0, 0.66, 0.0) + dir * 0.04
		var codo := base + dir * rng.randf_range(0.10, 0.16) + Vector3.UP * rng.randf_range(0.08, 0.14)
		var punta := codo + dir * rng.randf_range(0.06, 0.12) + Vector3.UP * rng.randf_range(0.04, 0.10)
		_rama(st, base, codo, 0.035, 0.022, 5, corteza, corteza * 1.05)
		_rama(st, codo, punta, 0.022, 0.012, 4, corteza * 1.05, corteza * 1.1)
		# Mata de hojas aplastada en la punta de cada rama.
		_bulto(st, rng, punta + Vector3.UP * 0.02, Vector3(0.09, 0.035, 0.09),
			hoja * 0.6, hoja * 1.3, punta.y - 0.04, punta.y + 0.05)
	return st.commit()


# ACACIA: tronco fino algo inclinado que se abre en tres ramas, y una copa
# ancha y PLANA como una sombrilla.
static func malla_acacia() -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = 77013
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var corteza := Color(0.26, 0.20, 0.15)
	var horquilla := Vector3(0.05, 0.48, 0.02)
	_rama(st, Vector3(0.0, -0.06, 0.0), horquilla, 0.035, 0.026, 6, corteza * 0.8, corteza)
	var hoja := Color(0.17, 0.30, 0.12)
	for i in range(3):
		var ang := TAU * float(i) / 3.0 + 0.4
		var dir := Vector3(cos(ang), 0.0, sin(ang))
		var punta := horquilla + dir * rng.randf_range(0.22, 0.32) + Vector3.UP * rng.randf_range(0.28, 0.36)
		_rama(st, horquilla, punta, 0.024, 0.012, 5, corteza, corteza * 1.1)
	# Copa: varios bultos muy aplastados a la misma altura.
	var copa := [[Vector3(0.0, 0.86, 0.0), Vector3(0.42, 0.07, 0.42)],
		[Vector3(0.26, 0.84, 0.10), Vector3(0.28, 0.06, 0.28)],
		[Vector3(-0.22, 0.85, -0.16), Vector3(0.30, 0.06, 0.30)],
		[Vector3(-0.08, 0.88, 0.26), Vector3(0.26, 0.06, 0.26)]]
	for b in copa:
		_bulto(st, rng, b[0], b[1], hoja * 0.55, hoja * 1.35, 0.80, 0.93)
	return st.commit()


# SAUCE DEL PANTANO: tronco corto y torcido, una copa oscura y una melena
# de lianas FINAS que cuelgan casi a plomo hasta media altura. La primera
# version hacia las lianas anchas y abiertas en arco: de lejos se leian como
# paneles verdes formando arcos cuadrados, no como un arbol.
static func malla_sauce() -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = 12207
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var corteza := Color(0.12, 0.13, 0.10, 0.0)
	var p0 := Vector3(0.0, -0.05, 0.0)
	var p1 := Vector3(0.05, 0.38, -0.02)
	var p2 := Vector3(-0.02, 0.74, 0.03)
	_rama(st, p0, p1, 0.06, 0.045, 6, corteza * 0.8, corteza)
	_rama(st, p1, p2, 0.045, 0.03, 6, corteza, corteza * 1.1)
	var hoja := Color(0.16, 0.30, 0.18)
	# Copa: dos bultos achatados, oscuros por debajo.
	_bulto(st, rng, Vector3(0.0, 0.80, 0.0), Vector3(0.30, 0.13, 0.30), hoja * 0.45, hoja * 1.1, 0.68, 0.93, 0.0)
	_bulto(st, rng, Vector3(0.10, 0.76, -0.08), Vector3(0.20, 0.10, 0.20), hoja * 0.45, hoja * 1.0, 0.66, 0.86, 0.0)
	for i in range(30):
		var ang := TAU * float(i) / 30.0 + rng.randf_range(-0.15, 0.15)
		var dir := Vector3(cos(ang), 0.0, sin(ang))
		var lado := Vector3(-dir.z, 0.0, dir.x)
		var r0 := rng.randf_range(0.16, 0.30)
		var y0 := rng.randf_range(0.70, 0.78)
		var largo := rng.randf_range(0.35, 0.60)
		var ancho := rng.randf_range(0.012, 0.02)
		var tramos := 5
		for k in range(tramos):
			var t0 := float(k) / float(tramos)
			var t1 := float(k + 1) / float(tramos)
			# Cae casi recta, con una leve curva hacia fuera.
			var q0 := dir * (r0 + 0.05 * sin(t0 * PI * 0.5)) + Vector3.UP * (y0 - largo * t0)
			var q1 := dir * (r0 + 0.05 * sin(t1 * PI * 0.5)) + Vector3.UP * (y0 - largo * t1)
			var w0 := ancho * (1.0 - t0 * 0.6)
			var w1 := ancho * (1.0 - t1 * 0.6)
			var c0 := hoja * lerpf(0.7, 1.35, t0)
			var c1 := hoja * lerpf(0.7, 1.35, t1)
			# Solo el ultimo tercio de cada liana brilla de noche.
			c0.a = smoothstep(0.6, 1.0, t0)
			c1.a = smoothstep(0.6, 1.0, t1)
			_tri(st, [q0 - lado * w0, dir, c0], [q0 + lado * w0, dir, c0], [q1 - lado * w1, dir, c1])
			_tri(st, [q0 + lado * w0, dir, c0], [q1 + lado * w1, dir, c1], [q1 - lado * w1, dir, c1])
	return st.commit()


# SETA GIGANTE: pie liso que se ensancha arriba, sombrero aplastado y un
# disco oscuro de laminas por debajo.
static func malla_seta() -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = 66001
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Alfa = mascara de brillo nocturno: el pie y el sombrero no brillan,
	# las laminas un poco y las motas del sombrero del todo.
	var pie := Color(0.50, 0.44, 0.40, 0.0)
	_tronco(st, [[-0.05, 0.10], [0.05, 0.075], [0.40, 0.065], [0.66, 0.08], [0.74, 0.11]],
		9, pie * 0.75, pie * 1.05)
	var sombrero := Color(0.34, 0.24, 0.22)
	_bulto(st, rng, Vector3(0.0, 0.80, 0.0), Vector3(0.46, 0.13, 0.46),
		sombrero * 0.8, sombrero * 1.25, 0.70, 0.92, 0.0)
	# Laminas: un cono muy plano, mirando abajo.
	# Con 0.30 la cara inferior del sombrero cercano era una media luna
	# naranja que llenaba media pantalla: apenas un rescoldo.
	var laminas := Color(0.18, 0.13, 0.12, 0.05)
	var lados := 14
	for i in range(lados):
		var a0 := TAU * float(i) / float(lados)
		var a1 := TAU * float(i + 1) / float(lados)
		var q0 := Vector3(cos(a0) * 0.44, 0.74, sin(a0) * 0.44)
		var q1 := Vector3(cos(a1) * 0.44, 0.74, sin(a1) * 0.44)
		_tri(st, [q0, Vector3.DOWN, laminas], [q1, Vector3.DOWN, laminas],
			[Vector3(0.0, 0.70, 0.0), Vector3.DOWN, laminas * 0.6])
	# Motas anaranjadas en el sombrero, como las de la captura.
	var mota := Color(0.85, 0.42, 0.20)
	for i in range(9):
		var ang := rng.randf() * TAU
		var rr := rng.randf_range(0.08, 0.36)
		var c := Vector3(cos(ang) * rr, 0.0, sin(ang) * rr)
		c.y = 0.80 + 0.13 * sqrt(maxf(1.0 - (rr / 0.46) * (rr / 0.46), 0.0)) + 0.005
		_bulto(st, rng, c, Vector3(0.028, 0.012, 0.028), mota * 0.9, mota * 1.1, c.y - 0.01, c.y + 0.01, 1.0)
	return st.commit()


# CACTUS CANDELABRO: columna con cuatro brazos que suben, negro casi mate
# contra la nieve.
static func malla_cactus() -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = 30517
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var piel := Color(0.09, 0.09, 0.10)
	_rama(st, Vector3(0.0, -0.05, 0.0), Vector3(0.0, 0.92, 0.0), 0.075, 0.062, 7, piel * 0.8, piel * 1.2)
	_bulto(st, rng, Vector3(0.0, 0.93, 0.0), Vector3(0.062, 0.05, 0.062), piel * 1.1, piel * 1.3, 0.88, 0.98)
	for i in range(4):
		var ang := TAU * float(i) / 4.0 + rng.randf_range(-0.4, 0.4)
		var dir := Vector3(cos(ang), 0.0, sin(ang))
		var y0 := rng.randf_range(0.28, 0.55)
		var codo := dir * rng.randf_range(0.16, 0.24) + Vector3.UP * (y0 + 0.04)
		var punta := codo + Vector3.UP * rng.randf_range(0.18, 0.34)
		_rama(st, Vector3.UP * y0, codo, 0.05, 0.045, 6, piel, piel)
		_rama(st, codo, punta, 0.045, 0.04, 6, piel, piel * 1.2)
		_bulto(st, rng, punta, Vector3(0.04, 0.035, 0.04), piel * 1.1, piel * 1.3, punta.y - 0.03, punta.y + 0.04)
	return st.commit()


# Arbol de PRADERA: tronco fino y alto con una copa redonda, de lamina de
# libro de cuentos.
static func malla_piruleta(copa: Color) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = 24680
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_rama(st, Vector3(0.0, -0.06, 0.0), Vector3(0.02, 0.60, 0.0), 0.045, 0.03, 6, TRONCO * 0.8, TRONCO * 1.2)
	_rama(st, Vector3(0.01, 0.40, 0.0), Vector3(0.14, 0.58, 0.05), 0.022, 0.014, 5, TRONCO, TRONCO * 1.2)
	_bulto(st, rng, Vector3(0.0, 0.76, 0.0), Vector3(0.30, 0.26, 0.30), copa * 0.6, copa * 1.35, 0.50, 1.0)
	_bulto(st, rng, Vector3(0.16, 0.62, 0.06), Vector3(0.13, 0.12, 0.13), copa * 0.6, copa * 1.2, 0.50, 0.75)
	return st.commit()


# GIRASOL: tallo, dos hojas y una cabeza que mira de lado y algo arriba.
# Mide 1 de alto, como el pasto: la instancia pone la altura real.
static func malla_girasol() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var tallo := Color(0.30, 0.45, 0.16)
	var cabeza := Vector3(0.05, 0.92, 0.0)
	_rama(st, Vector3(0.0, -0.02, 0.0), cabeza, 0.018, 0.014, 4, tallo * 0.8, tallo)
	for s in [-1.0, 1.0]:
		var y := 0.45 if s < 0.0 else 0.62
		var base := Vector3(0.0, y, 0.0)
		var punta := Vector3(0.0, y + 0.06, 0.22 * s)
		var lado := Vector3(0.07, 0.0, 0.0)
		_tri(st, [base, Vector3.UP, tallo], [punta + lado, Vector3.UP, tallo * 1.2],
			[punta - lado, Vector3.UP, tallo * 1.2])
	# La cara de la flor mira a +X, inclinada hacia arriba.
	var cara := Vector3(1.0, 0.45, 0.0).normalized()
	var u := Vector3(0.0, 0.0, 1.0)
	var v := cara.cross(u).normalized()
	var centro := cabeza + cara * 0.01
	var disco := Color(0.20, 0.12, 0.05)
	var petalo := Color(0.98, 0.80, 0.10)
	var lados := 12
	for i in range(lados):
		var a0 := TAU * float(i) / float(lados)
		var a1 := TAU * float(i + 1) / float(lados)
		var d0 := u * cos(a0) + v * sin(a0)
		var d1 := u * cos(a1) + v * sin(a1)
		_tri(st, [centro, cara, disco], [centro + d0 * 0.085, cara, disco * 1.3],
			[centro + d1 * 0.085, cara, disco * 1.3])
		# Un petalo por sector, en punta.
		var dm := (d0 + d1).normalized()
		_tri(st, [centro + d0 * 0.08, cara, petalo * 0.85], [centro + dm * 0.20, cara, petalo],
			[centro + d1 * 0.08, cara, petalo * 0.85])
	return st.commit()


# JUNCOS: hojas largas y rectas, y unas espigas pardas en la punta.
static func malla_junco() -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = 8086
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var hoja := Color(0.34, 0.44, 0.20)
	var espiga := Color(0.36, 0.22, 0.12)
	for i in range(9):
		var ang := TAU * float(i) / 9.0 + rng.randf_range(-0.3, 0.3)
		var dir := Vector3(cos(ang), 0.0, sin(ang))
		var lado := Vector3(-dir.z, 0.0, dir.x)
		var pie := dir * rng.randf_range(0.0, 0.12)
		var alto := rng.randf_range(0.7, 1.0)
		var tip := pie + dir * rng.randf_range(0.04, 0.18) + Vector3.UP * alto
		var ancho := rng.randf_range(0.02, 0.035)
		_tri(st, [pie - lado * ancho, Vector3.UP, hoja * 0.7], [pie + lado * ancho, Vector3.UP, hoja * 0.7],
			[tip, Vector3.UP, hoja * 1.15])
		if i % 3 == 0:
			var e0 := pie + (tip - pie) * 0.78
			_rama(st, e0, tip - (tip - pie) * 0.04, 0.03, 0.028, 5, espiga, espiga * 1.1)
	return st.commit()


# ------------------------------------------------------------
#  ARBOLES DE LA COLECCION LOW-POLY (assets/vegetacion/arboles_bosque.glb)
#
#  Sale de blender/Low-Poly_Tree_Collection_01_color.blend: una seleccion de
#  la coleccion, cada arbol con el pie en el origen y un metro de alto, como
#  las mallas de arriba (la instancia los escala). El glb trae las UV
#  originales, que apuntan a una paleta; aqui esa paleta se convierte en
#  color de vertice, porque el sembrado tiñe por vertice y por instancia
#  (vegetacion_viento.gdshader no lee texturas).
# ------------------------------------------------------------

const ARBOLES_GLB := "res://assets/vegetacion/arboles_bosque.glb"

# [nodo del glb, tipo]. "pino": conifera (altura, umbria). "fron": copa
# redonda. "otono": copa redonda dorada o roja, solo en las manchas de otoño.
const ESPECIES_ARBOL := [
	["arbol_022", "pino"], ["arbol_086", "pino"], ["arbol_089", "pino"], ["arbol_093", "pino"],
	["arbol_151", "pino"], ["arbol_154", "pino"], ["arbol_191", "pino"],
	["arbol_072", "fron"], ["arbol_087", "fron"], ["arbol_100", "fron"], ["arbol_110", "fron"],
	["arbol_135", "fron"], ["arbol_136", "fron"], ["arbol_144", "fron"], ["arbol_147", "fron"],
	["arbol_150", "fron"], ["arbol_192", "fron"], ["arbol_193", "fron"], ["arbol_200", "fron"],
	["arbol_132", "otono"], ["arbol_134", "otono"], ["arbol_137", "otono"], ["arbol_199", "otono"],
]

# Muestras de la paleta, en las coordenadas de Blender (v hacia arriba):
# u0, u1, v0, v1, color abajo, color arriba (sRGB), es follaje. Son las mismas
# que pinta el script que genero textures/color_1024x1024.png.
const PALETA_ARBOL := [
	[0.235, 0.325, 0.860, 0.975, Color(0.231, 0.145, 0.086), Color(0.478, 0.322, 0.200), false],
	[0.280, 0.385, 0.690, 0.785, Color(0.114, 0.290, 0.169), Color(0.247, 0.490, 0.271), true],
	[0.470, 0.565, 0.690, 0.785, Color(0.184, 0.420, 0.165), Color(0.475, 0.710, 0.271), true],
	[0.690, 0.765, 0.690, 0.785, Color(0.541, 0.478, 0.118), Color(0.851, 0.753, 0.290), true],
	# El rojo de la paleta va aqui a naranja quemado: oscurecido al brillo del
	# bosque y con la calima azul encima, el rojo se leia magenta desde el aire.
	[0.915, 0.995, 0.690, 0.785, Color(0.604, 0.247, 0.071), Color(0.910, 0.541, 0.173), true],
]
# El verde de referencia de la paleta (centro de la muestra "verde fresco").
# El follaje se lleva al color de bosque del planeta girando el tono y
# escalando saturacion y brillo lo que separa este verde de aquel: en un
# planeta de bosque verde sale la paleta casi tal cual; en uno de bosque
# rosa, los pinos son rosas y el otoño se corre con ellos.
const VERDE_REF := Color(0.33, 0.565, 0.218)
# Cada copa por separado, algo mas clara y viva que la mancha de bosque vista
# de lejos (que suma los huecos de sombra entre copas).
const COPA_BRILLO := 1.3
const COPA_SATURACION := 1.12
# El tronco, al brillo de TRONCO: la corteza de la paleta es mas clara.
const CORTEZA_BRILLO := 0.62

static var _glb_arboles: Dictionary = {}


# Mallas del glb por nombre de nodo. Se carga una vez por partida.
static func mallas_arboles() -> Dictionary:
	if not _glb_arboles.is_empty():
		return _glb_arboles
	if not ResourceLoader.exists(ARBOLES_GLB):
		return _glb_arboles
	var escena := load(ARBOLES_GLB) as PackedScene
	if escena == null:
		return _glb_arboles
	var raiz := escena.instantiate()
	var pila: Array = [raiz]
	while not pila.is_empty():
		var n: Node = pila.pop_back()
		pila.append_array(n.get_children())
		if n is MeshInstance3D and (n as MeshInstance3D).mesh is ArrayMesh:
			_glb_arboles[String(n.name)] = (n as MeshInstance3D).mesh
	raiz.free()
	return _glb_arboles


# Color de la paleta en la UV (de Godot: v hacia abajo). Fuera de una muestra
# vale la mas cercana, como en la textura.
static func _color_paleta(uv: Vector2) -> Array:
	var u := uv.x
	var v := 1.0 - uv.y
	var mejor: Array = PALETA_ARBOL[0]
	var d_min := INF
	for m in PALETA_ARBOL:
		var du := maxf(maxf(m[0] - u, 0.0), u - m[1])
		var dv := maxf(maxf(m[2] - v, 0.0), v - m[3])
		var d := du * du + dv * dv
		if d < d_min:
			d_min = d
			mejor = m
	var t := clampf((v - mejor[2]) / (mejor[3] - mejor[2]), 0.0, 1.0)
	var s := clampf((u - mejor[0]) / (mejor[1] - mejor[0]), 0.0, 1.0)
	var c: Color = (mejor[4] as Color).lerp(mejor[5], t) * (0.94 + 0.12 * s)
	return [c, mejor[6]]


static func _a_copa(c: Color, copa: Color) -> Color:
	var dh := copa.h - VERDE_REF.h
	var ks := copa.s / maxf(VERDE_REF.s, 0.01) * COPA_SATURACION
	var kv := copa.v / maxf(VERDE_REF.v, 0.01) * COPA_BRILLO
	return Color.from_hsv(fposmod(c.h + dh, 1.0), clampf(c.s * ks, 0.0, 1.0),
		clampf(c.v * kv, 0.0, 1.0))


# La malla del glb con la paleta pasada a color de vertice, el follaje
# llevado al color de bosque `copa` (sRGB, el mismo que reciben malla_pino y
# malla_frondoso).
static func malla_arbol(base: ArrayMesh, copa: Color) -> ArrayMesh:
	var malla := ArrayMesh.new()
	for s in range(base.get_surface_count()):
		var a := base.surface_get_arrays(s)
		var verts: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		var uvs: PackedVector2Array = a[Mesh.ARRAY_TEX_UV]
		var cols := PackedColorArray()
		cols.resize(verts.size())
		for i in range(verts.size()):
			var cp: Array = _color_paleta(uvs[i] if i < uvs.size() else Vector2.ZERO)
			var c: Color = cp[0]
			c = _a_copa(c, copa) if cp[1] else c * CORTEZA_BRILLO
			c.a = 1.0
			cols[i] = c
		var nuevo := []
		nuevo.resize(Mesh.ARRAY_MAX)
		nuevo[Mesh.ARRAY_VERTEX] = verts
		nuevo[Mesh.ARRAY_NORMAL] = a[Mesh.ARRAY_NORMAL]
		nuevo[Mesh.ARRAY_COLOR] = cols
		nuevo[Mesh.ARRAY_INDEX] = a[Mesh.ARRAY_INDEX]
		malla.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, nuevo)
	return malla


# ------------------------------------------------------------
#  ARBOLES ESTILIZADOS (9/10/2026; los de serie, SIN_ESTILIZADOS=1 los quita)
#
#  Del paquete "Stylized Tree Generator" (blender/arboles_estilizados.py):
#  copas de tarjetas con una mascara de hojas y normales esfericas. Mismas
#  medidas que la coleccion low-poly (pie en el origen, 1 m de alto). El glb
#  trae el color en el vertice (lineal) y la UV de la hoja; el tronco va con
#  UV (-1,-1), que vegetacion_viento.gdshader (usa_hojas) deja opaco.
# ------------------------------------------------------------

# Desde el 10/11/2026 los de serie son los del generador propio
# (blender/arboles_propios.py), sin assets de terceros. Mismo formato de glb
# (prop_<tipo>_<nombre>_<n> y su _sombra) y mismo verde de referencia.
# ARBOLES=rei: los del paquete de Rei, para comparar.
const _GLB_REI := "res://assets/vegetacion/arboles_estilizados.glb"
const _HOJAS_REI := "res://assets/vegetacion/hojas_estilizadas.png"
const _GLB_PROPIOS := "res://assets/vegetacion/arboles_propios.glb"
const _HOJAS_PROPIAS := "res://assets/vegetacion/hojas_propias.png"
static var ESTILIZADOS_GLB: String = _GLB_REI if OS.get_environment("ARBOLES") == "rei" else _GLB_PROPIOS
static var HOJAS_TEX: String = _HOJAS_REI if OS.get_environment("ARBOLES") == "rei" else _HOJAS_PROPIAS

# La lista de especies sale del propio glb: estil_<tipo>_<nombre> (tipo pino,
# fron, otono, arbusto o comarca), y las "_sombra" son las mallas de sombra.
# El verde de las hojas del paquete es mucho mas vivo que VERDE_REF: este es
# el que se lleva al color de bosque del planeta.
const VERDE_ESTIL := Color(0.45, 0.80, 0.12)

static var _glb_estil: Dictionary = {}
static var _arrays_estil: Dictionary = {}


## Empieza a cargar el glb de los estilizados en segundo plano (una vez por
## sesion): PlanetSurface lo pide al acercarse a un planeta, mucho antes de
## necesitarlo. Cargar, instanciar y recorrer sus 112 mallas eran ~25-50 ms
## en el fotograma de los 2600 m; ahora va en un hilo del pool.
static var _tarea_estil: int = -1
static var _estil_hilo: Dictionary = {}


static func precarga_estilizadas() -> void:
	if not _glb_estil.is_empty() or _tarea_estil != -1 or not ResourceLoader.exists(ESTILIZADOS_GLB):
		return
	_tarea_estil = WorkerThreadPool.add_task(_extrae_estilizadas, false, "Arboles estilizados")


static func _extrae_estilizadas() -> void:
	var out := {}
	var escena := load(ESTILIZADOS_GLB) as PackedScene
	if escena != null:
		var raiz := escena.instantiate()
		var pila: Array = [raiz]
		while not pila.is_empty():
			var n: Node = pila.pop_back()
			pila.append_array(n.get_children())
			if n is MeshInstance3D and (n as MeshInstance3D).mesh is ArrayMesh:
				out[String(n.name)] = (n as MeshInstance3D).mesh
		raiz.free()
	_estil_hilo = out


## Si ya se puede pedir mallas_estilizadas() sin esperar a la carga.
static func estilizadas_cargadas() -> bool:
	if not _glb_estil.is_empty() or _tarea_estil == -1:
		return true
	return WorkerThreadPool.is_task_completed(_tarea_estil)


static func mallas_estilizadas() -> Dictionary:
	if not _glb_estil.is_empty() or not ResourceLoader.exists(ESTILIZADOS_GLB):
		return _glb_estil
	if _tarea_estil == -1:
		_extrae_estilizadas()
	else:
		WorkerThreadPool.wait_for_task_completion(_tarea_estil)
		_tarea_estil = -1
	_glb_estil = _estil_hilo
	_estil_hilo = {}
	return _glb_estil


# [[nodo, tipo], ...] de las especies del glb, con los tipos INTERCALADOS: el
# atlas de impostores solo tiene sitio para las primeras ~31, y asi entran
# especies de los tres tipos.
static func especies_estilizadas() -> Array:
	var por_tipo := {"pino": [], "fron": [], "otono": [], "arbusto": [], "comarca": []}
	var nombres := mallas_estilizadas().keys()
	nombres.sort()
	for n in nombres:
		var partes := String(n).split("_")
		if partes.size() < 3 or String(n).ends_with("_sombra") or not por_tipo.has(partes[1]):
			continue
		(por_tipo[partes[1]] as Array).append(n)
	var out: Array = []
	var k := 0
	while true:
		var alguno := false
		for t in ["pino", "fron", "otono", "arbusto", "comarca"]:
			var l: Array = por_tipo[t]
			if k < l.size():
				out.append([l[k], t])
				alguno = true
		if not alguno:
			break
		k += 1
	return out


# Como malla_arbol: el follaje al color de bosque `copa` (sRGB), el tronco al
# brillo de los troncos. Conserva la UV (mascara de la hoja).
static func malla_estilizada(base: ArrayMesh, copa: Color) -> ArrayMesh:
	var malla := ArrayMesh.new()
	var dh := copa.h - VERDE_ESTIL.h
	var ks := copa.s / maxf(VERDE_ESTIL.s, 0.01) * COPA_SATURACION
	var kv := copa.v / maxf(VERDE_ESTIL.v, 0.01) * COPA_BRILLO
	# Los arrays de la malla base, una vez por sesion: surface_get_arrays los
	# copia desde el servidor de render, y en cada planeta se repetia por
	# especie (56) en el mismo fotograma.
	var id := base.get_instance_id()
	if not _arrays_estil.has(id):
		var lista := []
		for s in range(base.get_surface_count()):
			lista.append(base.surface_get_arrays(s))
		_arrays_estil[id] = lista
	for a in _arrays_estil[id]:
		var uvs: PackedVector2Array = a[Mesh.ARRAY_TEX_UV]
		var cols := PackedColorArray(a[Mesh.ARRAY_COLOR])
		for i in range(cols.size()):
			var c := cols[i].linear_to_srgb()
			if i < uvs.size() and uvs[i].x >= 0.0:
				c = Color.from_hsv(fposmod(c.h + dh, 1.0), clampf(c.s * ks, 0.0, 1.0),
					clampf(c.v * kv, 0.0, 1.0))
			else:
				c = c * CORTEZA_BRILLO
			c.a = 1.0
			cols[i] = c
		var nuevo := []
		nuevo.resize(Mesh.ARRAY_MAX)
		nuevo[Mesh.ARRAY_VERTEX] = a[Mesh.ARRAY_VERTEX]
		nuevo[Mesh.ARRAY_NORMAL] = a[Mesh.ARRAY_NORMAL]
		nuevo[Mesh.ARRAY_COLOR] = cols
		nuevo[Mesh.ARRAY_TEX_UV] = uvs
		nuevo[Mesh.ARRAY_INDEX] = a[Mesh.ARRAY_INDEX]
		malla.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, nuevo)
	return malla


# ------------------------------------------------------------
#  ROCAS DE ROCKFORM (prototipo, 8/10/2026)
#
#  Doce rocas generadas en Blender con los nodos del add-on RockForm
#  (blender/rocas_rockform.py), reducidas a 700 triangulos y con el
#  detalle de la alta horneado en un mapa de normales comun (un atlas 4x3:
#  una sola textura para todas). El color de vertice lleva la oclusion
#  horneada por el mismo criterio que malla_roca: la instancia pone el
#  color del bioma y esto solo oscurece grietas y base.
#
#  Medidas como malla_roca: semiancho horizontal 0,65 y el origen a un 20 %
#  de la altura (esa parte queda enterrada).
# ------------------------------------------------------------

const ROCAS_GLB := "res://assets/rocas/rockform_rocas.glb"
const ROCAS_NORMAL := "res://assets/rocas/rockform_normal.png"

# [nodo del glb, familia]. La familia decide en que suelo sale (PlanetSurface).
const ROCAS_RF := [
	["canto_a_low", "canto"], ["canto_b_low", "canto"], ["canto_c_low", "canto"],
	["losa_a_low", "losa"], ["losa_b_low", "losa"], ["bloque_a_low", "bloque"],
	["pico_a_low", "pico"], ["aguja_a_low", "pico"],
	["columna_a_low", "columna"], ["columna_b_low", "columna"],
	["frag_a_low", "canto"], ["laja_a_low", "losa"],
]

static var _glb_rocas: Dictionary = {}


## Mallas de roca de RockForm por nombre de nodo; vacio si falta el glb.
static func mallas_rocas_rf() -> Dictionary:
	if not _glb_rocas.is_empty():
		return _glb_rocas
	if not ResourceLoader.exists(ROCAS_GLB):
		return _glb_rocas
	var escena := load(ROCAS_GLB) as PackedScene
	if escena == null:
		return _glb_rocas
	var raiz := escena.instantiate()
	var pila: Array = [raiz]
	while not pila.is_empty():
		var n: Node = pila.pop_back()
		pila.append_array(n.get_children())
		if n is MeshInstance3D and (n as MeshInstance3D).mesh is ArrayMesh:
			_glb_rocas[String(n.name)] = _color_a_srgb((n as MeshInstance3D).mesh)
	raiz.free()
	return _glb_rocas


# El glTF guarda el color de vertice en lineal y el material del sembrado lo
# lee como sRGB (vertex_color_is_srgb): sin pasarlo, la oclusion sale al
# cuadrado y la roca casi negra.
static func _color_a_srgb(m: ArrayMesh) -> ArrayMesh:
	var out := ArrayMesh.new()
	for s in m.get_surface_count():
		var arr := m.surface_get_arrays(s)
		var cols = arr[Mesh.ARRAY_COLOR]
		if cols is PackedColorArray:
			var c2 := PackedColorArray(cols)
			for i in c2.size():
				c2[i] = c2[i].linear_to_srgb()
			arr[Mesh.ARRAY_COLOR] = c2
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return out
