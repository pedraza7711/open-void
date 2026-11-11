# ============================================================
#  ARBOLES PROPIOS (10/11/2026)
#
#  Generador de arboles escrito de cero, sin assets de terceros: sustituye a
#  la coleccion low-poly descargada y al paquete de Rei, para que todo lo que
#  se siembra en los bosques sea del juego. Estilo "low-poly mejorado": copas
#  de matas facetadas con un borde de tarjetas de hoja (mascara dibujada aqui
#  mismo), troncos de pocos lados con raices, normales mezcladas entre la
#  faceta y la esfera de la copa (facetado, pero la copa se ilumina como un
#  volumen).
#
#    client/assets/vegetacion/arboles_propios.glb   una malla por arbol
#        (prop_<tipo>_<especie>_<n>) y su <nombre>_sombra
#    client/assets/vegetacion/hojas_propias.png     mascara de las hojas
#
#  Mismo formato que arboles_estilizados.glb, asi que el juego los carga con
#  el mismo codigo (VegetacionMallas): pie en el origen, 1 m de alto, color de
#  vertice lineal, hojas con UV >= 0 (mascara) y tronco con UV (-1,-1).
#
#  Uso:
#    E:/BLENDER/blender.exe -b --python "blender/arboles_propios.py"
#  Despues: godot --headless --path client --import
#  Son los arboles de serie desde el 10/11/2026; ARBOLES=rei vuelve a los
#  del paquete de Rei (para comparar).
#
#  Como se hace un arbol:
#   1. ESQUELETO: el tronco crece por tramos con un poco de curva y de
#      tropismo (hacia arriba o colgando); de el salen ramas en espiral
#      (angulo aureo) con el largo que dicta la forma de la copa (bola, cono,
#      columna, paraguas, jarron, ovalo), y de esas, ramitas. Cada semilla
#      cambia todo: no hay dos iguales.
#   2. TRONCO Y RAMAS: tubos de 7/5/4 lados con transporte paralelo del
#      marco; el pie se ensancha en lobulos (raices).
#   3. COPA: una mata (icosfera abollada y aplastada) en cada punta; las caras
#      que quedan dentro de otra mata se quitan. Cada mata lleva unas
#      tarjetas de hoja que rompen la silueta. Los sauces, cortinas colgando.
#   4. CONIFERAS: pisos de faldas dentadas (vertice, anillo medio y borde en
#      estrella que cae) alrededor del tronco.
#   5. COLOR: verde de referencia del juego (VegMallas.VERDE_ESTIL), con
#      variacion por mata, mas oscuro abajo y dentro (oclusion).
# ============================================================

import bpy, bmesh, os, math, random
from mathutils import Vector, Euler, Quaternion

RAIZ = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SALIDA = os.path.join(RAIZ, "client", "assets", "vegetacion")
GLB = os.path.join(SALIDA, "arboles_propios.glb")
HOJAS = os.path.join(SALIDA, "hojas_propias.png")
PREVIA = os.path.join(RAIZ, "blender", "_especies_propias.png")

# Regiones de la mascara (u0, v0, u1, v1): mata maciza, tarjeta de hojas y
# tira colgante (sauce).
UV_MACIZO = (0.02, 0.02, 0.46, 0.98)
UV_TARJETA = (0.51, 0.51, 0.99, 0.99)
UV_TIRA = (0.51, 0.01, 0.99, 0.49)

# Colores (sRGB). El juego lleva el follaje al color de bosque del planeta
# partiendo de VERDE_ESTIL = (0.45, 0.80, 0.12): los verdes giran alrededor.
VERDES = [(0.45, 0.80, 0.12), (0.40, 0.74, 0.17), (0.50, 0.82, 0.16), (0.42, 0.70, 0.10)]
OSCUROS = [(0.30, 0.56, 0.12), (0.26, 0.50, 0.15), (0.33, 0.60, 0.14)]
OLIVA = [(0.50, 0.70, 0.18), (0.46, 0.66, 0.20)]
SAUCE = [(0.52, 0.80, 0.20), (0.48, 0.78, 0.24)]
OTONO = [(0.95, 0.55, 0.10), (0.90, 0.32, 0.08), (0.96, 0.78, 0.16), (0.85, 0.45, 0.12)]
AMARILLO = [(0.96, 0.80, 0.18), (0.92, 0.70, 0.14)]
CORTEZAS = {
	"marron": (0.36, 0.26, 0.18), "gris": (0.44, 0.42, 0.38), "oscura": (0.26, 0.20, 0.15),
	"abedul": (0.86, 0.84, 0.78), "baobab": (0.56, 0.48, 0.40), "rojiza": (0.48, 0.30, 0.19),
}


def lin(c):
	return tuple(((x + 0.055) / 1.055) ** 2.4 if x > 0.04045 else x / 12.92 for x in c)


def hsv_jit(c, rng, dh, ds, dv):
	import colorsys
	h, s, v = colorsys.rgb_to_hsv(*c)
	h = (h + rng.uniform(-dh, dh)) % 1.0
	s = min(1.0, max(0.0, s * (1.0 + rng.uniform(-ds, ds))))
	v = min(1.0, max(0.0, v * (1.0 + rng.uniform(-dv, dv))))
	return colorsys.hsv_to_rgb(h, s, v)


def perp(d):
	a = Vector((1, 0, 0)) if abs(d.x) < 0.9 else Vector((0, 1, 0))
	return d.cross(a).normalized()


def suave(x):
	x = min(1.0, max(0.0, x))
	return x * x * (3 - 2 * x)


# ------------------------------------------------------------
#  Malla acumulada (un vertice por esquina en lo facetado)
# ------------------------------------------------------------
class Malla:
	def __init__(s):
		s.v, s.f, s.uv, s.c, s.n = [], [], [], [], []

	def vert(s, co, uv=(-1.0, -1.0), col=(0, 0, 0), nor=Vector((0, 0, 1))):
		s.v.append(Vector(co))
		s.uv.append(uv)
		s.c.append(col)
		s.n.append(Vector(nor).normalized())
		return len(s.v) - 1


# ------------------------------------------------------------
#  1. Esqueleto
# ------------------------------------------------------------
class Rama:
	def __init__(s, nivel):
		s.nivel = nivel
		s.p, s.r = [], []

	def en(s, t):
		x = t * (len(s.p) - 1)
		i = min(int(x), len(s.p) - 2)
		f = x - i
		p = s.p[i].lerp(s.p[i + 1], f)
		r = s.r[i] + (s.r[i + 1] - s.r[i]) * f
		d = (s.p[i + 1] - s.p[i]).normalized()
		return p, d, r


def forma(copa, t):
	if copa == "bola":
		return 0.35 + 0.65 * math.sin(math.pi * (0.12 + 0.8 * t))
	if copa == "cono":
		return 1.0 - 0.8 * t
	if copa == "columna":
		return 0.6 - 0.25 * t
	if copa == "paraguas":
		return 0.45 + 0.55 * t
	if copa == "jarron":
		return 0.55 + 0.45 * t
	if copa == "ovalo":
		return 0.3 + 0.7 * math.sin(math.pi * t)
	return 1.0


def crece(sp, rng, p0, d, largo, r0, nivel, ramas, puntas):
	n = sp["segs"][nivel]
	rama = Rama(nivel)
	ramas.append(rama)
	p, d = p0.copy(), d.normalized()
	paso = largo / n
	r_fin = r0 * sp["afina"][nivel]
	for i in range(n + 1):
		t = i / n
		rama.p.append(p.copy())
		rama.r.append(r0 + (r_fin - r0) * t)
		if i == n:
			break
		ruido = Vector((rng.gauss(0, 1), rng.gauss(0, 1), rng.gauss(0, 0.5))) * sp["curva"][nivel]
		d = (d + ruido + Vector((0, 0, sp["tropismo"][nivel]))).normalized()
		p = p + d * paso
	ult = nivel + 1 >= len(sp["segs"])
	nh = 0 if ult else max(0, sp["hijos"][nivel] + rng.choice((-1, 0, 0, 1)))
	if nh == 0:
		puntas.append((rama.p[-1], d, largo))
		# Las ramitas finales tambien llevan follaje a media rama.
		if ult and largo > sp["mata"] * 1.6:
			pm, dm, _ = rama.en(0.55)
			puntas.append((pm, dm, largo * 0.6))
		return
	ini = sp["inicio"][nivel]
	fi = rng.uniform(0, 2 * math.pi)
	for k in range(nh):
		t = ini + (1.0 - ini) * (k + rng.uniform(0.15, 0.85)) / nh
		ph, dh, rh = rama.en(t)
		fi += math.radians(137.5) + rng.gauss(0, 0.3)
		eje = Quaternion(dh, fi) @ perp(dh)
		ang = math.radians(sp["angulo"][nivel] * (1.0 + rng.gauss(0, 0.12)))
		dhijo = Quaternion(eje, ang) @ dh
		lh = sp["alto"] * sp["largo"][nivel + 1] * forma(sp["copa"], t) * rng.uniform(0.8, 1.15)
		if nivel > 0:
			lh = largo * sp["largo"][nivel + 1] * rng.uniform(0.8, 1.15) * (1.15 - 0.5 * t)
		rhijo = min(rh * 0.8, rh * sp["grosor"])
		crece(sp, rng, ph, dhijo, lh, rhijo, nivel + 1, ramas, puntas)
	# El guia (punta del tronco o de la rama) tambien echa hojas.
	if nivel <= 1:
		puntas.append((rama.p[-1], d, largo * 0.5))


# ------------------------------------------------------------
#  2. Tubos
# ------------------------------------------------------------
def tubo(m, puntos, radios, lados, color, raiz=False, sombra=None):
	n = len(puntos)
	tang = []
	for i in range(n):
		a, b = puntos[max(i - 1, 0)], puntos[min(i + 1, n - 1)]
		tang.append((b - a).normalized())
	nor = perp(tang[0])
	anillos = []
	for i in range(n):
		if i > 0:
			nor = tang[i - 1].rotation_difference(tang[i]) @ nor
			nor = (nor - nor.dot(tang[i]) * tang[i]).normalized()
		bi = tang[i].cross(nor)
		idx = []
		for k in range(lados):
			a = 2 * math.pi * k / lados
			dv = nor * math.cos(a) + bi * math.sin(a)
			rr = radios[i]
			if raiz and i == 0:
				rr *= 1.5 + 0.35 * math.cos(5 * a + 0.7)
			elif raiz and i == 1:
				rr *= 1.12
			idx.append(m.vert(puntos[i] + dv * rr, (-1.0, -1.0), color(i / max(n - 1, 1), k), dv))
		anillos.append(idx)
	caras = []
	for i in range(n - 1):
		for k in range(lados):
			a, b = anillos[i][k], anillos[i][(k + 1) % lados]
			c, d = anillos[i + 1][(k + 1) % lados], anillos[i + 1][k]
			caras.append([a, b, c, d])
	punta = m.vert(puntos[-1] + tang[-1] * radios[-1], (-1.0, -1.0), color(1.0, 0), tang[-1])
	for k in range(lados):
		caras.append([anillos[-1][k], anillos[-1][(k + 1) % lados], punta])
	m.f.extend(caras)
	if sombra is not None:
		base = len(sombra.v)
		mapa = {}
		for cara in caras:
			nueva = []
			for vi in cara:
				if vi not in mapa:
					mapa[vi] = len(sombra.v)
					sombra.vert(m.v[vi])
				nueva.append(mapa[vi])
			sombra.f.append(nueva)


def color_corteza(sp, rng):
	base = CORTEZAS[sp["corteza"]]
	abedul = sp["corteza"] == "abedul"
	manchas = {}

	def f(t, k):
		v = 0.68 + 0.32 * suave(t * 4.0)
		c = tuple(x * v for x in base)
		if abedul:
			clave = round(t, 3)
			if clave not in manchas:
				manchas[clave] = rng.random() < 0.3
			if manchas[clave] and t > 0.05:
				c = tuple(x * 0.3 for x in base)
		return lin(c) + (1.0,)
	return f


# ------------------------------------------------------------
#  3. Copa de matas
# ------------------------------------------------------------
_ICO = None


def ico():
	global _ICO
	if _ICO is None:
		bm = bmesh.new()
		bmesh.ops.create_icosphere(bm, subdivisions=1, radius=1.0)
		bm.verts.index_update()
		_ICO = ([v.co.copy() for v in bm.verts], [[v.index for v in f.verts] for f in bm.faces])
		bm.free()
	return _ICO


class Copa:
	"""Centro y semiejes de la copa: la normal esferica sale de aqui."""

	def __init__(s, centros):
		lo = Vector((min(c.x for c in centros), min(c.y for c in centros), min(c.z for c in centros)))
		hi = Vector((max(c.x for c in centros), max(c.y for c in centros), max(c.z for c in centros)))
		s.c = (lo + hi) / 2
		s.e = Vector((max((hi.x - lo.x) / 2, 0.5), max((hi.y - lo.y) / 2, 0.5), max((hi.z - lo.z) / 2, 0.5)))
		s.zlo, s.zhi = lo.z, hi.z

	def normal(s, p):
		d = p - s.c
		return Vector((d.x / s.e.x, d.y / s.e.y, d.z / s.e.z)).normalized()

	def fuera(s, p):
		d = p - s.c
		return min(1.0, Vector((d.x / s.e.x, d.y / s.e.y, d.z / s.e.z)).length)

	def alto(s, p):
		return (p.z - s.zlo) / max(s.zhi - s.zlo, 0.01)


def tri_plano(m, pts, copa, cols, uv, mezcla, centro):
	fn = (pts[1] - pts[0]).cross(pts[2] - pts[0])
	if fn.length < 1e-9:
		return
	fn.normalize()
	if fn.dot(sum(pts, Vector()) / 3 - centro) < 0:
		pts = [pts[0], pts[2], pts[1]]
		cols = [cols[0], cols[2], cols[1]]
		fn = -fn
	ids = []
	for p, c in zip(pts, cols):
		n = fn.lerp(copa.normal(p), mezcla).normalized()
		ids.append(m.vert(p, uv, c, n))
	m.f.append(ids)


def oclusion(copa, p):
	return (0.62 + 0.38 * suave(copa.alto(p))) * (0.8 + 0.2 * copa.fuera(p))


def luz(base, copa, p):
	"""Oclusion y, en lo alto y por fuera de la copa, un verde mas calido y
	claro (la luz de arriba que atraviesa las hojas)."""
	k = oclusion(copa, p)
	brillo = suave(copa.alto(p) * 1.3 - 0.3) * copa.fuera(p) * 0.22
	return tuple(min(1.0, x * k * (1.0 + brillo) + brillo * 0.06 * w) for x, w in zip(base, (1.0, 0.8, 0.0)))


def matas(m, sombra, sp, rng, matas_l, copa, colores):
	vs, fs = ico()
	uvm = ((UV_MACIZO[0] + UV_MACIZO[2]) / 2, (UV_MACIZO[1] + UV_MACIZO[3]) / 2)
	for j, (c, r, rot, base) in enumerate(matas_l):
		bollos = [1.0 + max(-0.25, min(0.25, rng.gauss(0, 0.12))) for _ in vs]
		# Se gira la icosfera y DESPUES se aplasta en vertical: asi la copa de
		# la acacia o del pinonero queda plana de verdad.
		esc = Vector((rng.uniform(0.85, 1.15), rng.uniform(0.85, 1.15), sp["aplana"]))
		pos = []
		for v, b in zip(vs, bollos):
			q = rot @ v
			# Fondo de la mata casi plano (nube): se lee menos como una bola.
			q = Vector((q.x, q.y, max(q.z, -0.45)))
			pos.append(c + Vector((q.x * esc.x, q.y * esc.y, q.z * esc.z)) * r * b)
		for cara in fs:
			pts = [pos[i] for i in cara]
			cc = sum(pts, Vector()) / 3
			# Fuera las caras que quedan dentro de otra mata.
			tapada = False
			for k, (c2, r2, _, _) in enumerate(matas_l):
				if k != j and (cc - c2).length < r2 * 0.9 * min(1.0, sp["aplana"] + 0.2):
					tapada = True
					break
			if tapada:
				continue
			cols = [lin(luz(base, copa, p)) + (1.0,) for p in pts]
			tri_plano(m, pts, copa, cols, uvm, sp.get("mezcla", 0.82), c)
			if sombra is not None:
				ids = [sombra.vert(c + (p - c) * 0.85) for p in pts]
				sombra.f.append(ids)
		# Tarjetas de hoja en la superficie de la mata.
		for _ in range(sp["tarjetas"]):
			u = Vector((rng.gauss(0, 1), rng.gauss(0, 1), rng.gauss(0, 1) + 0.35)).normalized()
			p = c + Vector((u.x, u.y, u.z * sp["aplana"])) * r * rng.uniform(0.8, 1.0)
			t = rng.uniform(0.85, 1.25) * r * sp.get("tam_tarjeta", 1.0)
			a = Quaternion(u, rng.uniform(0, 2 * math.pi)) @ perp(u)
			b = u.cross(a)
			# La tarjeta sale hacia fuera, algo inclinada respecto a la superficie.
			a = (a + u * rng.uniform(0.2, 0.6)).normalized()
			cs = [p - a * t * 0.2 - b * t * 0.5, p + a * t * 0.8 - b * t * 0.5,
				p + a * t * 0.8 + b * t * 0.5, p - a * t * 0.2 + b * t * 0.5]
			uvs = [(UV_TARJETA[0], UV_TARJETA[1]), (UV_TARJETA[2], UV_TARJETA[1]),
				(UV_TARJETA[2], UV_TARJETA[3]), (UV_TARJETA[0], UV_TARJETA[3])]
			col = lin(tuple(min(1.0, x * oclusion(copa, p) * 1.08) for x in base)) + (1.0,)
			ids = [m.vert(q, uvq, col, copa.normal(q)) for q, uvq in zip(cs, uvs)]
			m.f.append(ids)
		# Cortinas del sauce.
		for _ in range(sp.get("colgantes", 0)):
			ang = rng.uniform(0, 2 * math.pi)
			hor = Vector((math.cos(ang), math.sin(ang), 0))
			arriba = c + hor * r * rng.uniform(0.5, 0.95) - Vector((0, 0, r * 0.2))
			largo = sp["alto"] * rng.uniform(0.22, 0.38)
			ancho = largo * 0.28
			lado = Vector((-hor.y, hor.x, 0))
			abajo = arriba + Vector((0, 0, -largo)) + hor * largo * 0.12
			cs = [abajo - lado * ancho / 2, abajo + lado * ancho / 2, arriba + lado * ancho / 2, arriba - lado * ancho / 2]
			uvs = [(UV_TIRA[0], UV_TIRA[1]), (UV_TIRA[2], UV_TIRA[1]), (UV_TIRA[2], UV_TIRA[3]), (UV_TIRA[0], UV_TIRA[3])]
			ids = []
			for q, uvq in zip(cs, uvs):
				col = lin(tuple(x * (0.6 + 0.4 * suave(copa.alto(q) + 0.3)) for x in base)) + (1.0,)
				ids.append(m.vert(q, uvq, col, copa.normal(q).lerp(hor, 0.5)))
			m.f.append(ids)


def coloca_matas(sp, rng, puntas, colores):
	out = []
	for p, d, largo in puntas:
		r = sp["mata"] * 0.9 * rng.uniform(0.8, 1.2)
		c = p + d * r * 0.35
		if any((c - c2).length < (r + r2) * 0.32 for c2, r2, _, _ in out):
			continue
		rot = Euler((rng.uniform(0, 6.3), rng.uniform(0, 6.3), rng.uniform(0, 6.3))).to_matrix()
		base = hsv_jit(rng.choice(colores), rng, 0.012, 0.06, 0.07)
		out.append((c, r, rot, base))
	rng.shuffle(out)
	return out[:sp["max_matas"] + 6]


# ------------------------------------------------------------
#  Arbol de hoja ancha (y pinonero, acacia, baobab, sauce)
# ------------------------------------------------------------
def frondoso(sp, rng):
	m, sombra = Malla(), Malla()
	ramas, puntas = [], []
	d0 = Vector((rng.gauss(0, 0.05), rng.gauss(0, 0.05), 1.0))
	crece(sp, rng, Vector((0, 0, -0.3)), d0, sp["alto"] * sp["largo"][0], sp["tronco_r"], 0, ramas, puntas)
	color = color_corteza(sp, rng)
	min_r = sp["alto"] * 0.006
	for rama in ramas:
		if rama.r[0] < min_r:
			continue
		lados = (9 if rama.r[0] > 0.8 else 7, 5, 4, 3)[min(rama.nivel, 3)]
		tubo(m, rama.p, rama.r, lados, color, raiz=rama.nivel == 0,
			sombra=sombra if rama.nivel <= 1 else None)
	ml = coloca_matas(sp, rng, puntas, sp["hojas"])
	if ml:
		copa = Copa([c for c, _, _, _ in ml])
		matas(m, sombra, sp, rng, ml, copa, sp["hojas"])
	return m, sombra


# ------------------------------------------------------------
#  4. Coniferas
# ------------------------------------------------------------
def conifera(sp, rng):
	m, sombra = Malla(), Malla()
	H = sp["alto"]
	inclina = Vector((rng.gauss(0, 0.03), rng.gauss(0, 0.03), 0))

	def eje(z):
		return Vector((0, 0, z)) + inclina * z

	n = 6
	pts = [eje(-0.3 + (H * 0.97 + 0.3) * i / n) for i in range(n + 1)]
	rad = [sp["tronco_r"] * (1.0 - 0.85 * i / n) for i in range(n + 1)]
	tubo(m, pts, rad, 6, color_corteza(sp, rng), raiz=True, sombra=sombra)
	pisos = sp["pisos"] + rng.choice((-1, 0, 1))
	z0 = H * sp["base"] * rng.uniform(0.9, 1.1)
	hp = (H - z0) / pisos
	solape = sp.get("solape", 1.6)
	faldas = []
	for i in range(pisos):
		t = i / max(pisos - 1, 1)
		if sp["perfil"] == "columna":
			R = sp["radio"] * (1.0 if t < 0.65 else 1.0 - 0.8 * (t - 0.65) / 0.35)
		else:
			R = sp["radio"] * (1.0 - 0.82 * t)
		R *= rng.uniform(0.85, 1.12)
		zb = z0 + hp * i
		zt = min(H, zb + hp * solape)
		desv = Vector((rng.gauss(0, 1), rng.gauss(0, 1), 0)) * R * sp.get("desorden", 0.0)
		faldas.append((zb, zt, R, desv))
	cen = [eje((zb + zt) / 2) + desv for zb, zt, _, desv in faldas]
	copa = Copa(cen + [eje(z0) + Vector((sp["radio"], 0, 0)), eje(z0) - Vector((sp["radio"], 0, 0)),
		eje(z0) + Vector((0, sp["radio"], 0)), eje(z0) - Vector((0, sp["radio"], 0)), eje(H)])
	for i, (zb, zt, R, desv) in enumerate(faldas):
		base = hsv_jit(rng.choice(sp["hojas"]), rng, 0.015, 0.08, 0.1)
		k = sp["puntas"] + 2 * rng.choice((-1, 0, 1))
		a0 = rng.uniform(0, 2 * math.pi)
		h = zt - zb
		apice = eje(zt) + desv
		bajo = eje(zb + 0.3 * h) + desv * 0.5
		medio, borde = [], []
		for j in range(k):
			a = a0 + 2 * math.pi * j / k + rng.gauss(0, 0.08)
			hor = Vector((math.cos(a), math.sin(a), 0))
			pico = j % 2 == 0
			rr = R * (rng.uniform(0.95, 1.1) if pico else rng.uniform(0.62, 0.75))
			zz = zb - (R * sp.get("caida", 0.18) if pico else -h * 0.1)
			borde.append(eje(zz) + desv + hor * rr)
			am = a + math.pi / k
			medio.append(eje(zt - 0.45 * h) + desv + Vector((math.cos(am), math.sin(am), 0)) * R * rng.uniform(0.5, 0.62))
		ctr = eje((zb + zt) / 2) + desv

		def cols(ps, k_ao=1.0):
			return [lin(tuple(x * oclusion(copa, p) * k_ao for x in base)) + (1.0,) for p in ps]
		uvm = ((UV_MACIZO[0] + UV_MACIZO[2]) / 2, (UV_MACIZO[1] + UV_MACIZO[3]) / 2)
		tris = []
		for j in range(k):
			j2 = (j + 1) % k
			# medio[j] queda entre borde[j] y borde[j2]
			tris.append(([apice, medio[j - 1], medio[j]], 1.0))
			tris.append(([medio[j - 1], borde[j], medio[j]], 1.0))
			tris.append(([medio[j], borde[j], borde[j2]], 1.0))
			tris.append(([borde[j], bajo, borde[j2]], 0.55))
		for ps, ao in tris:
			centro = ctr if ao == 1.0 else ctr + Vector((0, 0, h))
			tri_plano(m, ps, copa, cols(ps, ao), uvm, sp.get("mezcla", 0.5), centro)
			if ao == 1.0:
				ids = [sombra.vert(ctr + (p - ctr) * 0.9) for p in ps]
				sombra.f.append(ids)
	return m, sombra


# ------------------------------------------------------------
#  Arbustos
# ------------------------------------------------------------
def arbusto(sp, rng):
	m, sombra = Malla(), Malla()
	n = rng.randint(sp["n"][0], sp["n"][1])
	ml = []
	color = color_corteza(sp, rng)
	for i in range(n):
		a = rng.uniform(0, 2 * math.pi)
		d = rng.uniform(0.0, sp["ancho"]) * (0.3 if i == 0 else 1.0)
		r = sp["mata"] * rng.uniform(0.7, 1.15)
		c = Vector((math.cos(a) * d, math.sin(a) * d, r * sp["aplana"] * rng.uniform(0.7, 1.1) + sp["alto"] * 0.1))
		rot = Euler((rng.uniform(0, 6.3), rng.uniform(0, 6.3), rng.uniform(0, 6.3))).to_matrix()
		ml.append((c, r, rot, hsv_jit(rng.choice(sp["hojas"]), rng, 0.025, 0.1, 0.14)))
		if i < 3:
			tubo(m, [Vector((0, 0, -0.1)), c * 0.5, c], [0.05, 0.035, 0.02], 3, color)
	copa = Copa([c for c, _, _, _ in ml] + [Vector((0, 0, 0))])
	matas(m, sombra, sp, rng, ml, copa, sp["hojas"])
	return m, sombra


# ------------------------------------------------------------
#  Especies
# ------------------------------------------------------------
def F(**k):
	base = dict(gen=frondoso, segs=[5, 4, 3], afina=[0.45, 0.4, 0.3], curva=[0.06, 0.15, 0.2],
		tropismo=[0.0, 0.06, 0.04], grosor=0.55, tarjetas=9, aplana=0.85, max_matas=22,
		corteza="marron", hojas=VERDES)
	base.update(k)
	return base


ESPECIES = [
	# [tipo, nombre, variantes, parametros]
	["fron", "roble", 3, F(alto=11, tronco_r=0.38, hijos=[6, 4], inicio=[0.35, 0.3], angulo=[58, 42],
		largo=[0.62, 0.42, 0.45], copa="bola", mata=1.7, corteza="oscura")],
	["fron", "abedul", 3, F(alto=12, tronco_r=0.18, segs=[6, 3, 2], hijos=[9, 3], inicio=[0.4, 0.3],
		angulo=[40, 35], largo=[0.85, 0.28, 0.45], curva=[0.04, 0.12, 0.2], tropismo=[0.0, 0.08, 0.02],
		copa="ovalo", mata=1.05, aplana=1.1, max_matas=24, corteza="abedul", tarjetas=6)],
	["fron", "alamo", 2, F(alto=14, tronco_r=0.26, segs=[6, 3, 2], hijos=[12, 2], inicio=[0.2, 0.4],
		angulo=[22, 25], largo=[0.9, 0.22, 0.4], tropismo=[0.0, 0.15, 0.1], copa="columna", mata=1.1,
		aplana=1.4, max_matas=26, corteza="gris")],
	["fron", "arce", 3, F(alto=10, tronco_r=0.3, hijos=[5, 4], inicio=[0.3, 0.25], angulo=[52, 45],
		largo=[0.6, 0.45, 0.45], copa="bola", mata=1.55, max_matas=20)],
	["fron", "olmo", 2, F(alto=12, tronco_r=0.3, hijos=[5, 3], inicio=[0.35, 0.3], angulo=[34, 38],
		largo=[0.5, 0.5, 0.5], tropismo=[0.0, 0.1, 0.03], copa="jarron", mata=1.5, corteza="gris")],
	["otono", "arce", 2, F(alto=10, tronco_r=0.3, hijos=[5, 4], inicio=[0.3, 0.25], angulo=[52, 45],
		largo=[0.6, 0.45, 0.45], copa="bola", mata=1.55, max_matas=20, hojas=OTONO)],
	["otono", "roble", 2, F(alto=11, tronco_r=0.38, hijos=[6, 4], inicio=[0.35, 0.3], angulo=[58, 42],
		largo=[0.62, 0.42, 0.45], copa="bola", mata=1.7, corteza="oscura", hojas=OTONO[:2] + OTONO[3:])],
	["otono", "abedul", 2, F(alto=12, tronco_r=0.18, segs=[6, 3, 2], hijos=[9, 3], inicio=[0.4, 0.3],
		angulo=[40, 35], largo=[0.85, 0.28, 0.45], curva=[0.04, 0.12, 0.2], tropismo=[0.0, 0.08, 0.02],
		copa="ovalo", mata=1.05, aplana=1.1, max_matas=24, corteza="abedul", tarjetas=6, hojas=AMARILLO)],
	["pino", "abeto", 4, dict(gen=conifera, alto=13, tronco_r=0.28, pisos=7, base=0.12, radio=2.6,
		perfil="cono", puntas=12, caida=0.2, solape=1.7, corteza="rojiza", hojas=OSCUROS)],
	["pino", "pino", 3, dict(gen=conifera, alto=14, tronco_r=0.3, pisos=5, base=0.42, radio=2.4,
		perfil="cono", puntas=10, caida=0.12, solape=1.5, desorden=0.18, corteza="rojiza", hojas=OSCUROS)],
	["pino", "cipres", 2, dict(gen=conifera, alto=12, tronco_r=0.2, pisos=11, base=0.05, radio=1.0,
		perfil="columna", puntas=8, caida=0.1, solape=2.0, corteza="marron", hojas=OSCUROS)],
	["pino", "pinonero", 3, F(alto=12, tronco_r=0.3, curva=[0.1, 0.12, 0.15], hijos=[5, 3],
		inicio=[0.62, 0.3], angulo=[46, 48], largo=[0.8, 0.28, 0.3], tropismo=[0.0, 0.03, 0.1],
		copa="paraguas", mata=1.25, max_matas=14, aplana=0.45, corteza="rojiza", hojas=OSCUROS)],
	["arbusto", "mata", 3, dict(gen=arbusto, alto=1.4, n=(7, 11), ancho=0.55, mata=0.36, aplana=0.8,
		tarjetas=7, tam_tarjeta=1.3, corteza="marron", hojas=VERDES)],
	["arbusto", "seto", 3, dict(gen=arbusto, alto=2.2, n=(9, 14), ancho=1.0, mata=0.5, aplana=0.95,
		tarjetas=7, tam_tarjeta=1.3, corteza="marron", hojas=OSCUROS + VERDES[:1])],
	["comarca", "acacia", 3, F(alto=8, tronco_r=0.22, hijos=[4, 3], inicio=[0.35, 0.2], angulo=[42, 55],
		largo=[0.45, 0.7, 0.45], tropismo=[0.0, 0.1, 0.02], copa="paraguas", mata=1.45, aplana=0.35,
		corteza="gris", hojas=OLIVA, tarjetas=4)],
	["comarca", "baobab", 3, F(alto=10, tronco_r=1.25, segs=[4, 3, 2], afina=[0.55, 0.35, 0.3],
		hijos=[5, 2], inicio=[0.85, 0.3], angulo=[62, 40], largo=[0.72, 0.3, 0.35], grosor=0.3,
		copa="paraguas", mata=0.95, max_matas=12, corteza="baobab", hojas=OLIVA)],
	["comarca", "sauce", 3, F(alto=10, tronco_r=0.35, hijos=[6, 4], inicio=[0.35, 0.3], angulo=[55, 40],
		largo=[0.58, 0.45, 0.35], tropismo=[0.0, 0.04, -0.05], copa="bola", mata=1.15, max_matas=18,
		colgantes=4, tarjetas=3, hojas=SAUCE, corteza="gris")],
]


def varia(sp, rng):
	"""Cada semilla mueve un poco las proporciones de la especie."""
	s = dict(sp)
	s["alto"] = sp["alto"] * rng.uniform(0.88, 1.12)
	for k in ("mata", "radio", "tronco_r"):
		if k in s:
			s[k] = sp[k] * rng.uniform(0.9, 1.1)
	if "angulo" in s:
		s["angulo"] = [a * rng.uniform(0.9, 1.1) for a in sp["angulo"]]
	return s


# ------------------------------------------------------------
#  Mascara de hojas (dibujada aqui)
# ------------------------------------------------------------
def mascara(ruta, tam=512):
	import numpy as np
	img = np.zeros((tam, tam), dtype=np.float32)
	yy, xx = np.mgrid[0:tam, 0:tam].astype(np.float32)
	rng = random.Random(4242)

	def hoja(cx, cy, ang, largo, ancho):
		ca, sa = math.cos(ang), math.sin(ang)
		x = (xx - cx) * ca + (yy - cy) * sa
		y = -(xx - cx) * sa + (yy - cy) * ca
		u = x / largo
		dentro = (u > 0) & (u < 1) & (np.abs(y) < ancho * np.sin(np.clip(u, 0, 1) * math.pi) ** 0.8)
		img[dentro] = 1.0

	def tallo(x0, y0, x1, y1, g):
		d = np.hypot(x1 - x0, y1 - y0)
		t = np.clip(((xx - x0) * (x1 - x0) + (yy - y0) * (y1 - y0)) / (d * d), 0, 1)
		px, py = x0 + t * (x1 - x0), y0 + t * (y1 - y0)
		img[np.hypot(xx - px, yy - py) < g] = 1.0

	h = tam // 2
	# Mata maciza: mitad izquierda.
	img[:, : int(tam * 0.48)] = 1.0
	# Tarjeta: racimo de hojas desde la esquina interior (la base de la
	# tarjeta va pegada a la mata).
	# La base de la tarjeta es su borde izquierdo (u baja, v media): de ahi
	# sale un abanico de ramitas con hojas sueltas que llena el cuadro.
	ox, oy = h + 14, h + h // 2
	for i in range(9):
		ang = math.radians(-62 + 124 * i / 8 + rng.gauss(0, 5))
		largo = rng.uniform(0.55, 0.8) * h
		ex, ey = ox + math.cos(ang) * largo, oy + math.sin(ang) * largo * 0.85
		tallo(ox, oy, ex, ey, 1.6)
		for j in range(3):
			t = 0.4 + 0.3 * j
			cx, cy = ox + (ex - ox) * t, oy + (ey - oy) * t
			lado = 1 if (i + j) % 2 else -1
			hoja(cx, cy, ang + lado * 0.7, rng.uniform(0.13, 0.18) * h, rng.uniform(0.05, 0.065) * h)
		hoja(ex - math.cos(ang) * 6, ey - math.sin(ang) * 6, ang, rng.uniform(0.16, 0.22) * h, 0.07 * h)
	# Tira colgante: tres hilos con hojas que caen (v baja = punta de la tira).
	for s in range(3):
		x = h + h * (0.25 + 0.25 * s) + rng.uniform(-6, 6)
		tallo(x, 8, x + rng.uniform(-8, 8), h - 4, 1.6)
		for j in range(9):
			y = 14 + (h - 30) * j / 8
			lado = 1 if j % 2 else -1
			hoja(x, y, math.pi / 2 * 1.0 + lado * 0.5 + math.pi, rng.uniform(0.14, 0.2) * h, 0.05 * h)
			hoja(x, y, -math.pi / 2 + lado * 0.6, rng.uniform(0.1, 0.14) * h, 0.045 * h)
	img[:, int(tam * 0.48): h + 4] = 0.0
	im = bpy.data.images.new("hojas_propias", tam, tam, alpha=False)
	px = np.ones((tam, tam, 4), dtype=np.float32)
	px[..., 0] = img
	px[..., 1] = img
	px[..., 2] = img
	im.pixels.foreach_set(px.ravel())
	im.filepath_raw = ruta
	im.file_format = 'PNG'
	im.save()
	# El cuadro de la tarjeta suelto, para las copas de las maravillas
	# (maravilla_hojas.gdshader usa la tarjeta entera, UV 0..1).
	t = img[h:, h:]
	it = bpy.data.images.new("hojas_tarjeta", h, h, alpha=False)
	pt = np.ones((h, h, 4), dtype=np.float32)
	for k in range(3):
		pt[..., k] = t
	it.pixels.foreach_set(pt.ravel())
	it.filepath_raw = os.path.join(os.path.dirname(ruta), "hojas_tarjeta.png")
	it.file_format = 'PNG'
	it.save()
	return im


# ------------------------------------------------------------
#  A Blender
# ------------------------------------------------------------
def a_objetos(nombre, m, sombra):
	alto = max(v.z for v in m.v)
	esc = 1.0 / alto
	me = bpy.data.meshes.new(nombre)
	me.from_pydata([tuple(v * esc) for v in m.v], [], m.f)
	uv = me.uv_layers.new(name="UVMap")
	for li, l in enumerate(me.loops):
		uv.data[li].uv = m.uv[l.vertex_index]
	ca = me.color_attributes.new("Col", 'FLOAT_COLOR', 'POINT')
	for i, c in enumerate(m.c):
		ca.data[i].color = c if len(c) == 4 else tuple(c) + (1.0,)
	me.color_attributes.active_color = ca
	for p in me.polygons:
		p.use_smooth = True
	me.update()
	me.normals_split_custom_set_from_vertices([tuple(n) for n in m.n])
	ob = bpy.data.objects.new(nombre, me)

	sme = bpy.data.meshes.new(nombre + "_sombra")
	sme.from_pydata([tuple(v * esc) for v in sombra.v], [], sombra.f)
	suv = sme.uv_layers.new(name="UVMap")
	for d in suv.data:
		d.uv = (-1.0, -1.0)
	sca = sme.color_attributes.new("Col", 'FLOAT_COLOR', 'POINT')
	for d in sca.data:
		d.color = (0.0, 0.0, 0.0, 1.0)
	sme.color_attributes.active_color = sca
	sme.update()
	sob = bpy.data.objects.new(nombre + "_sombra", sme)
	tris = sum(len(f) - 2 for f in m.f)
	return ob, sob, tris, sum(len(f) - 2 for f in sombra.f)


def previa(obs, ruta, img):
	sc = bpy.context.scene
	mat = bpy.data.materials.new("previa_propios")
	mat.use_nodes = True
	nt = mat.node_tree
	bsdf = nt.nodes["Principled BSDF"]
	at = nt.nodes.new('ShaderNodeAttribute')
	at.attribute_name = "Col"
	nt.links.new(at.outputs["Color"], bsdf.inputs["Base Color"])
	tex = nt.nodes.new('ShaderNodeTexImage')
	tex.image = img
	tex.extension = 'CLIP'
	uvn = nt.nodes.new('ShaderNodeUVMap')
	sep = nt.nodes.new('ShaderNodeSeparateXYZ')
	nt.links.new(uvn.outputs[0], sep.inputs[0])
	nt.links.new(uvn.outputs[0], tex.inputs[0])
	menor = nt.nodes.new('ShaderNodeMath')
	menor.operation = 'LESS_THAN'
	menor.inputs[1].default_value = 0.0
	nt.links.new(sep.outputs[0], menor.inputs[0])
	maxi = nt.nodes.new('ShaderNodeMath')
	maxi.operation = 'MAXIMUM'
	nt.links.new(tex.outputs["Color"], maxi.inputs[0])
	nt.links.new(menor.outputs[0], maxi.inputs[1])
	nt.links.new(maxi.outputs[0], bsdf.inputs["Alpha"])
	try:
		mat.surface_render_method = 'DITHERED'
	except AttributeError:
		mat.blend_method = 'CLIP'
	cols = 10
	for i, o in enumerate(obs):
		o.data.materials.clear()
		o.data.materials.append(mat)
		o.location = ((i % cols) * 1.15, 0.0, -(i // cols) * 1.25)
	filas = (len(obs) + cols - 1) // cols
	sol = bpy.data.objects.new("sol_previa", bpy.data.lights.new("sol_previa", 'SUN'))
	sc.collection.objects.link(sol)
	sol.data.energy = 4.0
	sol.rotation_euler = (math.radians(50), 0.0, math.radians(-30))
	cam = bpy.data.objects.new("cam_previa", bpy.data.cameras.new("cam_previa"))
	sc.collection.objects.link(cam)
	cam.data.type = 'ORTHO'
	cam.data.ortho_scale = max(cols * 1.15 + 0.4, (filas * 1.25 + 0.3) * 2400 / 1800)
	cam.data.clip_end = 500.0
	cam.rotation_euler = (math.radians(80), 0.0, 0.0)
	cam.location = ((cols - 1) * 1.15 / 2, -60.0, 0.5 - (filas - 1) * 1.25 / 2 + 60.0 * math.tan(math.radians(10)))
	sc.camera = cam
	sc.render.resolution_x = 2400
	sc.render.resolution_y = int(2400 * (filas * 1.25 + 0.3) / cam.data.ortho_scale)
	w = bpy.data.worlds.new("cielo_previa")
	w.use_nodes = True
	w.node_tree.nodes["Background"].inputs[0].default_value = (0.55, 0.7, 0.9, 1.0)
	sc.world = w
	sc.render.filepath = ruta
	bpy.ops.render.render(write_still=True)


def main():
	bpy.ops.wm.read_factory_settings(use_empty=True)
	os.makedirs(SALIDA, exist_ok=True)
	img = mascara(HOJAS)
	sc = bpy.context.scene
	col = bpy.data.collections.new("ARBOLES_PROPIOS")
	sc.collection.children.link(col)
	visibles, total = [], 0
	for e, (tipo, nombre, n, sp) in enumerate(ESPECIES):
		for v in range(n):
			semilla = 1000 * e + 37 * v + 11
			rng = random.Random(semilla)
			s = varia(sp, rng)
			m, sombra = s["gen"](s, rng)
			nodo = "prop_%s_%s_%d" % (tipo, nombre, v + 1)
			ob, sob, t, ts = a_objetos(nodo, m, sombra)
			col.objects.link(ob)
			col.objects.link(sob)
			ob.select_set(True)
			sob.select_set(True)
			sob.location = (0.0, 3.0, 0.0)
			visibles.append(ob)
			total += t
			print("ARBOL", nodo, t, "tris; sombra", ts)
	bpy.ops.export_scene.gltf(filepath=GLB, use_selection=True, export_format="GLB",
		export_materials="NONE", export_vertex_color="ACTIVE", export_normals=True,
		export_texcoords=True, export_apply=True)
	print("hecho:", GLB, len(visibles), "arboles,", total // max(len(visibles), 1), "tris de media")
	if os.environ.get("PREVIA", "1") != "0":
		for o in col.objects:
			if o.name.endswith("_sombra"):
				o.hide_render = True
		previa(visibles, PREVIA, img)


main()
