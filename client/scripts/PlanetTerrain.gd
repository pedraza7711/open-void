extends RefCounted
class_name PlanetTerrain

# ============================================================
#  TERRENO PLANETARIO - REPLICA EXACTA DE server/planet_terrain.js
#
#  Cualquier divergencia entre este archivo y el del servidor hace
#  que la nave aterrice sobre una superficie que no coincide con la
#  dibujada. Las tres implementaciones deben cambiarse a la vez:
#
#    server/planet_terrain.js                   (colision, autoridad)
#    client/scripts/PlanetTerrain.gd            (este archivo)
#    client/shaders/planet_terrain.gdshaderinc  (esfera lejana)
# ============================================================

const DOMAIN := 4.2
const MIN_HEIGHT := 18.0
const AMPLITUDE_RATIO := 0.045

const MASK_NORM := 1.55
# Sesgo del centro de la mascara. 0.50 daba un 34% de oceano: pocos
# mares y continentes pegados. 0.40 deja un 55%.
const MASK_BIAS := 0.40
const MASK_WEIGHT := 0.645
const RELIEF_BASE := 0.06
const RELIEF_LAND := 0.38
# Version de la forma del terreno (ver server/planet_terrain.js).
const TERRAIN_VERSION := 7
# Planetas grandes: por encima de este radio el relieve guarda su tamaño en
# metros (el de Rens VI). Ver RELIEVE_RADIO en server/planet_terrain.js.
const RELIEVE_RADIO := 21000.0


static func escala_relieve(radio: float) -> float:
	return radio / RELIEVE_RADIO if radio > RELIEVE_RADIO else 1.0


# Amplitud del relieve en metros, con tope en RELIEVE_RADIO (ver amplitud() en
# server/planet_terrain.js). TODA cuenta de metros con la elevacion pasa por aqui.
static func amplitud(radio: float) -> float:
	return minf(radio, RELIEVE_RADIO) * AMPLITUDE_RATIO

# FORMAS ESPECIALES, escondidas en el propio seed (ver server/planet_terrain.js):
#   [   0, 1000) continentes y oceanos   [1000, 2000) cañon
#   [2000, 3000) hielo                   [3000, 4000) archipielago
#   [4000, 5000) gas: sin suelo, una esfera lisa en la capa de nubes
# Quien necesite la forma pregunta a forma(); nunca "seed >= 1000", que con
# tres bases tomaria el hielo por un cañon.
const CANYON_SEED_BASE := 1000.0
const HIELO_SEED_BASE := 2000.0
const ARCHIPIELAGO_SEED_BASE := 3000.0
const GAS_SEED_BASE := 4000.0
const FORMAS_FIN := 5000.0
const GAS_CAPA := 0.5
const FORMA_NORMAL := 0
const FORMA_CANON := 1
const FORMA_HIELO := 2
const FORMA_ARCHIPIELAGO := 3
const FORMA_GAS := 4


static func forma(seed_value: float) -> int:
	if seed_value >= FORMAS_FIN or seed_value < CANYON_SEED_BASE:
		return FORMA_NORMAL
	if seed_value < HIELO_SEED_BASE:
		return FORMA_CANON
	if seed_value < ARCHIPIELAGO_SEED_BASE:
		return FORMA_HIELO
	if seed_value < GAS_SEED_BASE:
		return FORMA_ARCHIPIELAGO
	return FORMA_GAS


# --- Nivel de detalle de las formas especiales (solo cliente) ---
# Medias medidas con node sobre la esfera (6 semillas, 1,2 M de muestras):
# hacia ellas se funden la garganta y la grieta cuando la celda no resuelve
# su pared. Fundiendo a cero se moveria la cota media con la distancia.
const CANYON_HONDO_MEAN := 0.3792
const CANYON_HONDO_LOD := 40.0
# La tabica de una terraza mide ~40 m: por debajo de 2-3 celdas, serrucho.
const CANYON_TERRAZA_LOD := 15.0
const CANYON_PELDANOS := 6.0
const CANYON_TABICA := 0.30
# Un cuarto de la onda de cada octava del grano (338 m y 156 m).
const CANYON_GRANO1_LOD := 85.0
const CANYON_GRANO2_LOD := 39.0
const HIELO_PLACA := 0.42
const HIELO_GRIETA_MEAN := 0.0411
# Las paredes de una grieta miden ~30 m.
const HIELO_GRIETA_LOD := 8.0
const HIELO_SASTRUGI_LOD := 37.0


static func _canyon_grieta(px: float, pz: float, freq_a: float, freq_b: float,
		ancho: float, warp: float, fase: float, fondo: float) -> float:
	var a := px * freq_a + sin(pz * freq_b * 0.6 + 1.3 + fase) * warp
	var b := pz * freq_b - sin(px * freq_a * 0.7 - 2.1 + fase) * warp
	var v := absf(sin(a + b * 0.7))
	var t := minf(1.0, v / ancho)
	t = maxf(0.0, (t - fondo) / (1.0 - fondo))
	return 1.0 - t * t * (3.0 - 2.0 * t)


# Escalera continua y con la media corregida (ver server/planet_terrain.js).
static func _terraza(x: float, n: float, d: float) -> float:
	var f := x * n
	var i := floorf(f)
	var r := clampf((f - i - (1.0 - d)) / d, 0.0, 1.0)
	r = r * r * (3.0 - 2.0 * r)
	return (i + r) / n + (1.0 - d) / (2.0 * n)


# c = 0: exacto, como el servidor. c > 0: tamaño de celda del parche.
static func canyon_elevation_c(n: Vector3, seed_value: float, c: float, f: float = 1.0) -> float:
	var rx := n.x * DOMAIN + seed_value
	var ry := n.y * DOMAIN + seed_value * 0.7
	var rz := n.z * DOMAIN - seed_value * 1.3
	var px := rx + sin(ry * 1.7 + 2.1) * cos(rz * 1.3) * 0.80
	var py := ry + sin(rz * 1.9 + 4.3) * cos(rx * 1.1) * 0.80
	var pz := rz + sin(rx * 2.3 + 1.7) * cos(ry * 1.5) * 0.80
	px *= f
	py *= f
	pz *= f

	var mesa := sin(px * 0.55) * cos(pz * 0.62) \
		+ 0.5 * sin(pz * 0.9 - py * 0.7) * cos(px * 0.8)
	mesa = mesa / 1.5
	mesa = clampf(mesa * 0.5 + 0.55, 0.0, 1.0)
	mesa = mesa * mesa * (3.0 - 2.0 * mesa)
	mesa = mesa * mesa * (3.0 - 2.0 * mesa)

	var canon_pral := _canyon_grieta(px, pz, 0.85, 0.65, 0.55, 1.1, 0.0, 0.30)
	var afluente1 := _canyon_grieta(px, pz, 1.7, 1.35, 0.40, 0.9, 3.3, 0.25)
	var afluente2 := _canyon_grieta(px, pz, 2.6, 3.1, 0.28, 0.7, 6.6, 0.20)
	var hondo := clampf(maxf(canon_pral, maxf(afluente1 * 0.85, afluente2 * 0.6)), 0.0, 1.0)
	hondo = CANYON_HONDO_MEAN + (hondo - CANYON_HONDO_MEAN) * _peso(CANYON_HONDO_LOD, c)

	var rampa := 1.0 - hondo * 0.92
	var perfil := rampa + (_terraza(rampa, CANYON_PELDANOS, CANYON_TABICA) - rampa) \
		* _peso(CANYON_TERRAZA_LOD, c)

	var grano := _gy(px * 31.0 + 2.9, py * 31.0 + 7.7, pz * 31.0 + 5.1) * 0.65 * _peso(CANYON_GRANO1_LOD, c) \
		+ _gy(px * 67.0 + 6.4, py * 67.0 + 1.8, pz * 67.0 + 3.3) * 0.35 * _peso(CANYON_GRANO2_LOD, c)

	var h := mesa * perfil
	h += grano * (0.008 + 0.022 * hondo)
	return clampf(h, 0.03, 1.0)


static func ice_elevation_c(n: Vector3, seed_value: float, c: float, f: float = 1.0) -> float:
	var rx := n.x * DOMAIN + seed_value
	var ry := n.y * DOMAIN + seed_value * 0.7
	var rz := n.z * DOMAIN - seed_value * 1.3
	var px := rx + sin(ry * 1.7 + 2.1) * cos(rz * 1.3) * 0.80
	var py := ry + sin(rz * 1.9 + 4.3) * cos(rx * 1.1) * 0.80
	var pz := rz + sin(rx * 2.3 + 1.7) * cos(ry * 1.5) * 0.80
	px *= f
	py *= f
	pz *= f

	var placa := HIELO_PLACA \
		+ 0.07 * _gy(px * 0.9 + 1.3, py * 0.9 + 4.2, pz * 0.9 + 2.7) \
		+ 0.03 * _gy(px * 2.7 + 5.5, py * 2.7 + 0.6, pz * 2.7 + 8.1)

	var g1 := _canyon_grieta(px, pz, 2.1, 1.7, 0.050, 1.4, 0.5, 0.20)
	var g2 := _canyon_grieta(pz, py, 3.3, 2.9, 0.042, 1.2, 2.2, 0.20)
	var g3 := _canyon_grieta(py, px, 5.1, 4.4, 0.034, 1.0, 4.4, 0.15)
	var grieta := maxf(g1, maxf(g2 * 0.85, g3 * 0.65))
	grieta = HIELO_GRIETA_MEAN + (grieta - HIELO_GRIETA_MEAN) * _peso(HIELO_GRIETA_LOD, c)

	var sastrugi := _gy(px * 70.0 + 3.1, py * 24.0 + 8.2, pz * 24.0 + 0.4) * _peso(HIELO_SASTRUGI_LOD, c)

	var h := placa * (1.0 - grieta * 0.88) + sastrugi * 0.005
	return clampf(h, 0.0, 1.0)


static func archipelago_elevation_c(n: Vector3, seed_value: float, c: float, f: float = 1.0) -> float:
	var rx := n.x * DOMAIN + seed_value
	var ry := n.y * DOMAIN + seed_value * 0.7
	var rz := n.z * DOMAIN - seed_value * 1.3
	var px := rx + sin(ry * 1.7 + 2.1) * cos(rz * 1.3) * 0.80
	var py := ry + sin(rz * 1.9 + 4.3) * cos(rx * 1.1) * 0.80
	var pz := rz + sin(rx * 2.3 + 1.7) * cos(ry * 1.5) * 0.80

	var m := _gy(px * 1.7 + 2.0, py * 1.7 + 5.0, pz * 1.7 + 1.0) * 0.65 \
		+ _gy(px * 3.9 + 7.3, py * 3.9 + 2.2, pz * 3.9 + 4.8) * 0.35
	var isla := clampf((m - 0.27) / 0.40, 0.0, 1.0)
	isla = isla * isla * (3.0 - 2.0 * isla)

	var relief := _relieve(px * f, py * f, pz * f, c, CARACTER_NEUTRO)
	var h := 0.12 + isla * 0.34 + relief * (0.04 + 0.52 * isla)
	return clampf(h, 0.0, 1.0)


# La forma especial que toque, o -1.0 si el seed es de continentes.
static func _forma_especial(n: Vector3, seed_value: float, c: float, f: float = 1.0) -> float:
	match forma(seed_value):
		FORMA_CANON:
			return canyon_elevation_c(n, seed_value - CANYON_SEED_BASE, c, f)
		FORMA_HIELO:
			return ice_elevation_c(n, seed_value - HIELO_SEED_BASE, c, f)
		FORMA_ARCHIPIELAGO:
			return archipelago_elevation_c(n, seed_value - ARCHIPIELAGO_SEED_BASE, c, f)
		FORMA_GAS:
			return GAS_CAPA
	return -1.0


# ------------------------------------------------------------
#  RELIEVE v2 -replica de _relieve() en server/planet_terrain.js-
#  Giroides en vez de senos de onda plana: lomas en todas direcciones en
#  vez de franjas paralelas. El porque, alli.
# ------------------------------------------------------------
# Filo redondeado de las crestas (ver server/planet_terrain.js).
const CRESTA_K := 0.08
const CRESTA_MEAN := 0.39434
# Redondeo que crece con la celda y media compensada (ver _cresta en
# server/planet_terrain.js).
const CRESTA_CELDAS := 24.0
const CRESTA_CELDA_EXACTA := 7.0
const CRESTA_K_MAX := 0.6
const R1_ONDA := 2436.0
const R2_ONDA := 1151.0
const R3_ONDA := 543.0


static func _cresta_media(k: float) -> float:
	return 0.330678 + k * (0.863483 + k * (-0.889270 + k * (0.733610 + k * -0.324525)))


static func _cresta(g: float, onda: float, c: float, k0: float) -> float:
	var k := k0
	if c > CRESTA_CELDA_EXACTA:
		k = minf(CRESTA_K_MAX, maxf(k0, CRESTA_CELDAS * (c - CRESTA_CELDA_EXACTA) / onda))
	var r := 1.0 + k - sqrt(g * g + k * k)
	r = r * r
	if k > k0:
		r -= _cresta_media(k) - _cresta_media(k0)
	return r


# ------------------------------------------------------------
#  CARACTER (v4) -replica de caracter() en server/planet_terrain.js-
#  Hash de ENTEROS de 32 bits sobre round(|seed|*10): los productos quedan
#  por debajo de 2^59 y se enmascaran, asi que da lo mismo que Math.imul.
# ------------------------------------------------------------
const H_MAX := 1.9
const ALTO_K := 0.90
const PICO_DESDE := 0.35
const ROQ_TABICA := 0.70  # v7: antes 0,16 (ver el servidor)
const TERR_TABICA := 0.60
const ESCALON_LOD := 5.0
# Indices del caracter (PackedFloat64Array).
const CA_ARQ := 0
const CA_MONTES := 1
const CA_POT := 2
const CA_ALTO := 3
const CA_FILO := 4
const CA_ROQUEDO := 5
const CA_ROQ_N := 6
const CA_TERRAZAS := 7
const CA_TERR_N := 8
const CA_ESCALA := 9
const CA_WARP := 10
const CA_PEINE := 11
const CA_MICRO := 12
const CA_TORSION := 13
const CA_SURCOS := 14
const CA_EROSION := 15
# [peso (65536 avos), montes, pot, alto, filo, roquedo, terrazas, escala, warp]
const ARQUETIPOS := [
	[15729, [-0.30, -0.15], [1.05, 1.25], [0.00, 0.15], [0.12, 0.20], [0.0, 0.0], [0.0, 0.0], [1.05, 1.35], [0.45, 0.70]],
	[15729, [0.20, 0.40], [1.45, 1.75], [0.65, 1.00], [0.05, 0.08], [0.0, 0.0], [0.0, 0.0], [0.80, 1.05], [0.55, 0.85]],
	[13107, [-0.10, 0.10], [1.00, 1.20], [0.15, 0.40], [0.08, 0.12], [0.60, 0.90], [0.0, 0.0], [0.90, 1.20], [0.45, 0.75]],
	[10486, [0.00, 0.20], [1.25, 1.45], [0.25, 0.55], [0.07, 0.10], [0.0, 0.0], [0.45, 0.80], [0.90, 1.15], [0.55, 0.85]],
	[10485, [-0.10, 0.20], [1.20, 1.45], [0.10, 0.45], [0.07, 0.12], [0.00, 0.35], [0.00, 0.30], [0.90, 1.20], [0.50, 0.85]],
]
# v5: los dos arquetipos de las recetas de TrueTERRAIN (alienigena y carcavas),
# con dos columnas mas: [torsion, surcos]. Sorteo aparte (ver el servidor).
const ARQUETIPOS_TT := [
	[32768, [0.10, 0.30], [1.30, 1.60], [0.30, 0.70], [0.05, 0.09], [0.0, 0.0], [0.0, 0.0], [0.85, 1.10], [0.55, 0.85], [0.45, 0.75], [0.0, 0.0]],
	[32768, [-0.05, 0.15], [1.10, 1.35], [0.10, 0.35], [0.08, 0.14], [0.0, 0.0], [0.00, 0.35], [0.90, 1.20], [0.50, 0.80], [0.00, 0.10], [0.40, 0.65]],
]
const TT_PROB := 19661
const EROSION_ARQ := [[0.45, 0.80], [1.00, 1.50], [0.70, 1.10], [0.80, 1.20], [0.60, 1.20], [0.60, 1.00], [1.00, 1.50]]
const NOMBRES_ARQUETIPO := ["colinas", "alpino", "mesetas", "estratos", "mixto", "alienigena", "carcavas"]
# El de la v3 (archipielago y bancos).
const CARACTER_NEUTRO: PackedFloat64Array = [-1.0, 0.0, 1.35, 0.0, 0.08, 0.0, 4.0, 0.0, 7.0, 1.0, 0.80, 1.0, 0.0, 0.0, 0.0, 0.0]

# La malla del parche se arma en varios hilos a la vez: la cache va con cerrojo.
static var _cache_caracter := {}
static var _cerrojo_caracter := Mutex.new()


static func _hash32(v: int) -> int:
	var x := v & 0xFFFFFFFF
	x = ((((x >> 16) ^ x) & 0xFFFFFFFF) * 0x45d9f3b) & 0xFFFFFFFF
	x = ((((x >> 16) ^ x) & 0xFFFFFFFF) * 0x45d9f3b) & 0xFFFFFFFF
	return ((x >> 16) ^ x) & 0xFFFFFFFF


static func _e_car(base: int, k: int) -> int:
	return _hash32(base * 16 + k) & 65535


static func _u_car(base: int, k: int) -> float:
	return float(_e_car(base, k)) / 65535.0


static func caracter(seed_value: float) -> PackedFloat64Array:
	var base := int(round(absf(seed_value) * 10.0))
	_cerrojo_caracter.lock()
	var hecho = _cache_caracter.get(base)
	_cerrojo_caracter.unlock()
	if hecho != null:
		return hecho
	var i := 0
	var A: Array
	if _e_car(base, 13) < TT_PROB:
		i = 0 if _e_car(base, 14) < int(ARQUETIPOS_TT[0][0]) else 1
		A = ARQUETIPOS_TT[i]
		i += ARQUETIPOS.size()
	else:
		var t := _e_car(base, 0)
		var acc: int = ARQUETIPOS[0][0]
		while i < ARQUETIPOS.size() - 1 and t >= acc:
			i += 1
			acc += int(ARQUETIPOS[i][0])
		A = ARQUETIPOS[i]
	var c := PackedFloat64Array()
	c.resize(16)
	c[CA_ARQ] = float(i)
	c[CA_MONTES] = A[1][0] + (A[1][1] - A[1][0]) * _u_car(base, 1)
	c[CA_POT] = A[2][0] + (A[2][1] - A[2][0]) * _u_car(base, 2)
	c[CA_ALTO] = A[3][0] + (A[3][1] - A[3][0]) * _u_car(base, 3)
	c[CA_FILO] = A[4][0] + (A[4][1] - A[4][0]) * _u_car(base, 4)
	c[CA_ROQUEDO] = A[5][0] + (A[5][1] - A[5][0]) * _u_car(base, 5)
	c[CA_ROQ_N] = float(3 + (_e_car(base, 6) * 3) / 65536)
	c[CA_TERRAZAS] = A[6][0] + (A[6][1] - A[6][0]) * _u_car(base, 7)
	c[CA_TERR_N] = float(6 + (_e_car(base, 8) * 5) / 65536)
	c[CA_ESCALA] = A[7][0] + (A[7][1] - A[7][0]) * _u_car(base, 9)
	c[CA_WARP] = A[8][0] + (A[8][1] - A[8][0]) * _u_car(base, 10)
	c[CA_PEINE] = 0.20 + 0.25 * _u_car(base, 11)
	c[CA_MICRO] = 0.05 + 0.04 * _u_car(base, 12)
	c[CA_TORSION] = A[9][0] + (A[9][1] - A[9][0]) * _u_car(base, 16) if A.size() > 9 else 0.0
	c[CA_SURCOS] = A[10][0] + (A[10][1] - A[10][0]) * _u_car(base, 17) if A.size() > 10 else 0.0
	var er: Array = EROSION_ARQ[i]
	c[CA_EROSION] = er[0] + (er[1] - er[0]) * _u_car(base, 15)
	_cerrojo_caracter.lock()
	_cache_caracter[base] = c
	_cerrojo_caracter.unlock()
	return c
const R2_LOD := 290.0
const R3_LOD := 135.0
const C1_LOD := 240.0
const C2_LOD := 114.0
const C3_LOD := 56.0
const D1_LOD := 37.0
const D2_LOD := 23.0
const SURCO1_ONDA := 806.0
const SURCO2_ONDA := 380.0
const SURCO1_LOD := 200.0
const SURCO2_LOD := 95.0


static func _gy(x: float, y: float, z: float) -> float:
	return (sin(x) * cos(y) + sin(y) * cos(z) + sin(z) * cos(x)) / 1.5


# Escalones: entero hasta ESCALON_LOD, nada desde el doble (ver _pesoEscalon en el servidor).
static func _peso_escalon(c: float) -> float:
	return clampf(2.0 - c / ESCALON_LOD, 0.0, 1.0) if c > 0.0 else 1.0


static func _peso(lod: float, c: float) -> float:
	return clampf(lod / c, 0.0, 1.0) if c > 0.0 else 1.0


# c: tamaño de celda del nivel de detalle; 0 = exacto (lo que se pisa).
# Las octavas con peso cero NI SE CALCULAN: de lejos la malla del parche
# ahorra asi la mitad del coste. `car`: caracter del planeta (v4).
# grueso (v5): sin las octavas finas, solo para la pendiente de los surcos (ver el servidor).
static func _relieve(px0: float, py0: float, pz0: float, c: float, car: PackedFloat64Array, grueso: bool = false) -> float:
	var E := car[CA_ESCALA]
	var px := px0 * E
	var py := py0 * E
	var pz := pz0 * E
	var ga1 := px * 3.1 + 1.7
	var gb1 := py * 3.1 + 9.2
	var gc1 := pz * 3.1 + 4.4
	var g1 := (sin(ga1) * cos(gb1) + sin(gb1) * cos(gc1) + sin(gc1) * cos(ga1)) / 1.5
	var qx := px + g1 * 0.14
	var ga2 := py * 3.3 + 5.1
	var gb2 := pz * 3.3 + 2.8
	var gc2 := px * 3.3 + 7.6
	var g2 := (sin(ga2) * cos(gb2) + sin(gb2) * cos(gc2) + sin(gc2) * cos(ga2)) / 1.5
	var qy := py + g2 * 0.14
	var ga3 := pz * 2.9 + 8.3
	var gb3 := px * 2.9 + 3.9
	var gc3 := py * 2.9 + 6.1
	var g3 := (sin(ga3) * cos(gb3) + sin(gb3) * cos(gc3) + sin(gc3) * cos(ga3)) / 1.5
	var qz := pz + g3 * 0.14
	# Torsion (v5, receta "Alien Ridges"; ver el servidor).
	var tor := car[CA_TORSION]
	if tor > 0.0:
		var tx := _gy(qx * 1.6 + 4.7, qy * 1.6 + 0.9, qz * 1.6 + 6.2)
		var ty := _gy(qy * 1.7 + 2.3, qz * 1.7 + 7.4, qx * 1.7 + 1.1)
		var tz := _gy(qz * 1.5 + 8.8, qx * 1.5 + 5.6, qy * 1.5 + 3.0)
		qx += tx * tor
		qy += ty * tor
		qz += tz * tor
	var ax := 0.80 * qy + 0.60 * qz
	var ay := -0.80 * qx + 0.36 * qy - 0.48 * qz
	var az := -0.60 * qx - 0.48 * qy + 0.64 * qz
	var bx := 0.80 * ay + 0.60 * az
	var by := -0.80 * ax + 0.36 * ay - 0.48 * az
	var bz := -0.60 * ax - 0.48 * ay + 0.64 * az
	var cx := 0.80 * by + 0.60 * bz
	var cy := -0.80 * bx + 0.36 * by - 0.48 * bz
	var cz := -0.60 * bx - 0.48 * by + 0.64 * bz

	# Deformacion de las octavas finas (ver server/planet_terrain.js).
	var fbx := bx
	var fby := by
	var fbz := bz
	var fax := ax
	var fay := ay
	var faz := az
	var m_micro := car[CA_MICRO]
	if m_micro > 0.0 and not grueso:
		var wx := _gy(ax * 6.1 + 3.3, ay * 6.1 + 7.1, az * 6.1 + 1.9) * m_micro
		var wy := _gy(ay * 5.7 + 0.8, az * 5.7 + 4.6, ax * 5.7 + 9.0) * m_micro
		var wz := _gy(az * 6.4 + 6.2, ax * 6.4 + 2.5, ay * 6.4 + 5.3) * m_micro
		cx += wx
		cy += wy
		cz += wz
		fbx += wy
		fby += wz
		fbz += wx
		fax += wz
		fay += wx
		faz += wy

	var ga4 := qx * 1.25 + 11.0
	var gb4 := qy * 1.25 + 3.0
	var gc4 := qz * 1.25 + 7.0
	var g4 := (sin(ga4) * cos(gb4) + sin(gb4) * cos(gc4) + sin(gc4) * cos(ga4)) / 1.5
	var montes := g4
	montes = clampf((montes + 0.10 + car[CA_MONTES]) / 0.70, 0.0, 1.0)
	montes = montes * montes * (3.0 - 2.0 * montes)

	var k0 := car[CA_FILO]
	var media_k := _cresta_media(k0)
	var ga5 := ax * 4.3 + 0.3
	var gb5 := ay * 4.3 + 1.9
	var gc5 := az * 4.3 + 5.2
	var g5 := (sin(ga5) * cos(gb5) + sin(gb5) * cos(gc5) + sin(gc5) * cos(ga5)) / 1.5
	var r1 := _cresta(g5, R1_ONDA / E, c, k0)
	var r2 := media_k
	var w := (clampf(R2_LOD / E / c, 0.0, 1.0) if c > 0.0 else 1.0)
	if w > 0.0:
		var ga6 := bx * 9.1 + 4.1
		var gb6 := by * 9.1 + 0.7
		var gc6 := bz * 9.1 + 2.6
		var g6 := (sin(ga6) * cos(gb6) + sin(gb6) * cos(gc6) + sin(gc6) * cos(ga6)) / 1.5
		r2 = media_k + (_cresta(g6, R2_ONDA / E, c, k0) - media_k) * w
	var r3 := media_k
	w = (clampf(R3_LOD / E / c, 0.0, 1.0) if c > 0.0 else 1.0)
	if w > 0.0 and not grueso:
		var ga7 := cx * 19.3 + 1.3
		var gb7 := cy * 19.3 + 6.6
		var gc7 := cz * 19.3 + 3.9
		var g7 := (sin(ga7) * cos(gb7) + sin(gb7) * cos(gc7) + sin(gc7) * cos(ga7)) / 1.5
		r3 = media_k + (_cresta(g7, R3_ONDA / E, c, k0) - media_k) * w
	var crestas := r1 * 0.58 + r2 * r1 * 0.30 + r3 * r2 * 0.12

	var c1 := 0.0
	w = (clampf(C1_LOD / E / c, 0.0, 1.0) if c > 0.0 else 1.0)
	if w > 0.0:
		var ga8 := fbx * 11.0 + 2.2
		var gb8 := fby * 11.0 + 5.5
		var gc8 := fbz * 11.0 + 0.9
		var g8 := (sin(ga8) * cos(gb8) + sin(gb8) * cos(gc8) + sin(gc8) * cos(ga8)) / 1.5
		c1 = g8 * w
	var c2 := 0.0
	w = (clampf(C2_LOD / E / c, 0.0, 1.0) if c > 0.0 else 1.0)
	if w > 0.0:
		var ga9 := cx * 23.0 + 6.1
		var gb9 := cy * 23.0 + 3.3
		var gc9 := cz * 23.0 + 8.8
		var g9 := (sin(ga9) * cos(gb9) + sin(gb9) * cos(gc9) + sin(gc9) * cos(ga9)) / 1.5
		c2 = g9 * w
	var c3 := 0.0
	w = (clampf(C3_LOD / E / c, 0.0, 1.0) if c > 0.0 else 1.0)
	if w > 0.0 and not grueso:
		var ga10 := fax * 47.0 + 9.4
		var gb10 := fay * 47.0 + 2.8
		var gc10 := faz * 47.0 + 4.7
		var g10 := (sin(ga10) * cos(gb10) + sin(gb10) * cos(gc10) + sin(gc10) * cos(ga10)) / 1.5
		c3 = g10 * w
	var colinas := 0.5 + 0.5 * (c1 * 0.58 + c2 * 0.40 + c3 * 0.24)

	var d1 := 0.0
	w = (clampf(D1_LOD / E / c, 0.0, 1.0) if c > 0.0 else 1.0)
	if w > 0.0 and not grueso:
		var ga11 := cx * 71.0 + 3.7
		var gb11 := cy * 71.0 + 8.1
		var gc11 := cz * 71.0 + 1.2
		var g11 := (sin(ga11) * cos(gb11) + sin(gb11) * cos(gc11) + sin(gc11) * cos(ga11)) / 1.5
		d1 = g11 * w
	var d2 := 0.0
	w = (clampf(D2_LOD / E / c, 0.0, 1.0) if c > 0.0 else 1.0)
	if w > 0.0 and not grueso:
		var ga12 := fbx * 113.0 + 7.9
		var gb12 := fby * 113.0 + 4.4
		var gc12 := fbz * 113.0 + 6.3
		var g12 := (sin(ga12) * cos(gb12) + sin(gb12) * cos(gc12) + sin(gc12) * cos(ga12)) / 1.5
		d2 = g12 * w
	var detalle := d1 * 0.6 + d2 * 0.4

	var relief := colinas * 0.70 * (1.0 - montes) \
		+ (crestas * 0.92 + colinas * 0.20) * montes \
		+ detalle * 0.03

	# Roquedo: altiplanos en escalones con cantiles (ver el servidor).
	var roq := car[CA_ROQUEDO]
	if roq > 0.0:
		var mm := _gy(bx * 7.5 + 2.4, by * 7.5 + 6.1, bz * 7.5 + 0.8) * 0.7
		w = (clampf(C1_LOD / E / c, 0.0, 1.0) if c > 0.0 else 1.0)
		if w > 0.0 and not grueso:
			mm += _gy(cx * 16.0 + 5.5, cy * 16.0 + 1.4, cz * 16.0 + 3.3) * 0.3 * w
		var t := clampf((mm + 0.15) / 0.70, 0.0, 1.0)
		t = t * t * (3.0 - 2.0 * t)
		var mesa := t + (_terraza(t, car[CA_ROQ_N], ROQ_TABICA) - t) * _peso_escalon(c)
		relief = relief * (1.0 - roq) + (0.12 + mesa * 0.78 + detalle * 0.02) * roq

	# Surcos (v5, receta "Hills" de TrueTERRAIN; ver el servidor).
	var sur := car[CA_SURCOS]
	if sur > 0.0:
		var s1 := media_k
		var s2 := media_k
		w = (clampf(SURCO1_LOD / E / c, 0.0, 1.0) if c > 0.0 else 1.0)
		if w > 0.0:
			s1 = media_k + (_cresta(_gy(bx * 13.0 + 5.3, by * 13.0 + 2.2, bz * 13.0 + 7.1), SURCO1_ONDA / E, c, k0) - media_k) * w
		w = (clampf(SURCO2_LOD / E / c, 0.0, 1.0) if c > 0.0 else 1.0)
		if w > 0.0 and not grueso:
			s2 = media_k + (_cresta(_gy(fax * 27.6 + 1.6, fay * 27.6 + 8.4, faz * 27.6 + 3.7), SURCO2_ONDA / E, c, k0) - media_k) * w
		var vs := s1 * 0.75 + s2 * 0.25
		relief *= 1.0 + sur * ((1.0 - vs) / (1.0 - media_k) - 1.0)

	relief = pow(clampf(relief, 0.0, 1.0), car[CA_POT])

	var terr := car[CA_TERRAZAS]
	if terr > 0.0:
		relief += (_terraza(relief, car[CA_TERR_N], TERR_TABICA) - relief) * terr * _peso_escalon(c)
	return relief


# ------------------------------------------------------------
#  SURCOS POR PENDIENTE (v5) -replica de _surcos() en server/planet_terrain.js-
#  Ondas de Gabor orientadas con la pendiente del relieve grueso. El porque y
#  los detalles, alli. Todo en doble y con el mismo orden de operaciones.
# ------------------------------------------------------------
const FE_CELDA_1 := 220.0
const FE_CELDA_2 := 70.0
const FE_PESO_1 := 1.0
const FE_PESO_2 := 0.25
const FE_METROS := 30.0
const FE_GRAD_C := 140.0
const FE_GRAD_PASO := 45.0
const FE_PEND_MIN := 0.06
const FE_PEND_MAX := 0.35
const FE_TORCE := 0.3
const FE_UMBRAL := 0.1
const FE_VISTA := 0.6
const FE_ONDAS := 1.6
# Fundido con la celda: entera hasta L/9,6 y nada desde L/4,8 (ver el servidor).
const FE_FUNDE := 6.0 * FE_ONDAS
# Surcos apagados en la v6 (ver SURCOS_ACTIVOS en el servidor).
const SURCOS_ACTIVOS := false
const DOS_PI := 6.283185307179586


static func _fe_funde(L: float, c: float) -> float:
	return clampf(2.0 - c * FE_FUNDE / L, 0.0, 1.0) if c > 0.0 else 1.0


static func _fe_hash(ix: int, iy: int, k: int) -> int:
	return _hash32((((ix * 73856093) & 0xFFFFFFFF) ^ ((iy * 19349663) & 0xFFFFFFFF) ^ ((k * 83492791) & 0xFFFFFFFF)) & 0xFFFFFFFF)


# Una octava: (valor, derivada en a, derivada en b). El hash va en linea: en
# GDScript la llamada cuesta tanto como la cuenta (es lo que mas pesa del parche).
static func _fe_onda(a: float, b: float, dx: float, dy: float, k: int) -> Vector3:
	var fa0 := floorf(a)
	var fb0 := floorf(b)
	var ia := int(fa0)
	var ib := int(fb0)
	var fa := a - fa0
	var fb := b - fb0
	var va := 0.0
	var da := 0.0
	var db := 0.0
	var wt := 0.0
	var hk := (k * 83492791) & 0xFFFFFFFF
	var fq := DOS_PI * FE_ONDAS
	for i in 3:
		var hi := (((ia + i - 1) * 73856093) & 0xFFFFFFFF) ^ hk
		var pa0 := fa - float(i - 1)
		for j in 3:
			var x := (hi ^ (((ib + j - 1) * 19349663) & 0xFFFFFFFF)) & 0xFFFFFFFF
			x = ((((x >> 16) ^ x) & 0xFFFFFFFF) * 0x45d9f3b) & 0xFFFFFFFF
			x = ((((x >> 16) ^ x) & 0xFFFFFFFF) * 0x45d9f3b) & 0xFFFFFFFF
			x = ((x >> 16) ^ x) & 0xFFFFFFFF
			var pa := pa0 - float(x & 65535) / 131072.0
			var pb := fb - float(j - 1) - float(x >> 16) / 131072.0
			var d := pa * pa + pb * pb
			if d >= 1.0:
				continue
			var w := (1.0 - d) * (1.0 - d)
			var fase := fq * (pa * dx + pb * dy)
			var sn := sin(fase)
			va += cos(fase) * w
			da -= sn * dx * w
			db -= sn * dy * w
			wt += w
	return Vector3(va / wt, fq * da / wt, fq * db / wt)


static func _fe_plano(a: float, b: float, ga: float, gb: float, k: int, w1: float, w2: float) -> float:
	var gl := sqrt(ga * ga + gb * gb)
	if gl < 1e-9:
		return 0.0
	var dx := -gb / gl
	var dy := ga / gl
	var o1 := _fe_onda(a / FE_CELDA_1, b / FE_CELDA_1, dx, dy, k)
	var r := o1.x * FE_PESO_1 * w1
	if w2 > 0.0:
		var kd := FE_TORCE * FE_METROS / FE_CELDA_1
		var ta := ga + o1.y * kd
		var tb := gb + o1.z * kd
		var tl := sqrt(ta * ta + tb * tb)
		if tl > 1e-9:
			dx = -tb / tl
			dy = ta / tl
		r += _fe_onda(a / FE_CELDA_2, b / FE_CELDA_2, dx, dy, k + 1).x * FE_PESO_2 * w2
	return r


# Surcos en metros (ver _surcos en el servidor).
static func _surcos(n: Vector3, s: float, c: float, car: PackedFloat64Array, f: float, R: float) -> float:
	var w1 := _fe_funde(FE_CELDA_1, c)
	if w1 <= 0.0:
		return 0.0
	var w2 := _fe_funde(FE_CELDA_2, c)
	var e := FE_GRAD_PASO / R
	var A := amplitud(R) / FE_GRAD_PASO
	var nx := n.x
	var ny := n.y
	var nz := n.z
	var h0 := _elev_base(nx, ny, nz, s, FE_GRAD_C, car, f, true).x
	var ql := sqrt((nx + e) * (nx + e) + ny * ny + nz * nz)
	var gx0 := (_elev_base((nx + e) / ql, ny / ql, nz / ql, s, FE_GRAD_C, car, f, true).x - h0) * A
	ql = sqrt(nx * nx + (ny + e) * (ny + e) + nz * nz)
	var gy0 := (_elev_base(nx / ql, (ny + e) / ql, nz / ql, s, FE_GRAD_C, car, f, true).x - h0) * A
	ql = sqrt(nx * nx + ny * ny + (nz + e) * (nz + e))
	var gz0 := (_elev_base(nx / ql, ny / ql, (nz + e) / ql, s, FE_GRAD_C, car, f, true).x - h0) * A
	var gr := gx0 * nx + gy0 * ny + gz0 * nz
	var Gx := gx0 - gr * nx
	var Gy := gy0 - gr * ny
	var Gz := gz0 - gr * nz
	var pend := sqrt(Gx * Gx + Gy * Gy + Gz * Gz)
	var kp := clampf((pend - FE_PEND_MIN) / (FE_PEND_MAX - FE_PEND_MIN), 0.0, 1.0)
	if kp <= 0.0:
		return 0.0
	kp = kp * kp * (3.0 - 2.0 * kp)
	var X := nx * R + s * 311.7
	var Y := ny * R + s * 173.3
	var Z := nz * R + s * 529.1
	var px := nx * nx
	var py := ny * ny
	var pz := nz * nz
	px *= px
	py *= py
	pz *= pz
	var sum := px + py + pz
	var qx := minf(1.0, sqrt(Gy * Gy + Gz * Gz) / (FE_VISTA * pend))
	var qy := minf(1.0, sqrt(Gz * Gz + Gx * Gx) / (FE_VISTA * pend))
	var qz := minf(1.0, sqrt(Gx * Gx + Gy * Gy) / (FE_VISTA * pend))
	px = maxf(0.0, px / sum - FE_UMBRAL) * qx * qx
	py = maxf(0.0, py / sum - FE_UMBRAL) * qy * qy
	pz = maxf(0.0, pz / sum - FE_UMBRAL) * qz * qz
	var r := 0.0
	if px > 0.0:
		r += _fe_plano(Y, Z, Gy, Gz, 0, w1, w2) * px
	if py > 0.0:
		r += _fe_plano(Z, X, Gz, Gx, 2, w1, w2) * py
	if pz > 0.0:
		r += _fe_plano(X, Y, Gx, Gy, 4, w1, w2) * pz
	return r / (px + py + pz) * kp * car[CA_EROSION] * FE_METROS


# La v3 mas las cumbres (ver _continentes en el servidor).
static func _continentes(rel: float, mask: float, car: PackedFloat64Array) -> float:
	var h := mask * MASK_WEIGHT + rel * (RELIEF_BASE + RELIEF_LAND * mask)
	var alto := car[CA_ALTO]
	if alto > 0.0:
		var p := maxf(0.0, (rel - PICO_DESDE) / (1.0 - PICO_DESDE))
		h += alto * ALTO_K * mask * p * sqrt(p)
	return clampf(h, 0.0, H_MAX)


# Continentes con caracter; c = celda (0 = exacto). Con los surcos (v5).
static func _elevacion_continentes(n: Vector3, seed_value: float, c: float, car: PackedFloat64Array, f: float = 1.0, radio: float = 7000.0) -> float:
	var hb := _elev_base(n.x, n.y, n.z, seed_value, c, car, f)
	if not SURCOS_ACTIVOS or car[CA_EROSION] <= 0.0 or hb.y <= 0.0:
		return hb.x
	var R := radio if radio > 0.0 else 7000.0
	var e := _surcos(n, seed_value, c, car, f, R)
	if e == 0.0:
		return hb.x
	return clampf(hb.x + e * hb.y / amplitud(R), 0.0, H_MAX)


# La elevacion sin los surcos (la de la v4) y la mascara continental: (h, mascara).
static func _elev_base(nx: float, ny: float, nz: float, seed_value: float, c: float, car: PackedFloat64Array, f: float, grueso: bool = false) -> Vector2:
	var rx := nx * DOMAIN + seed_value
	var ry := ny * DOMAIN + seed_value * 0.7
	var rz := nz * DOMAIN - seed_value * 1.3

	# Deformacion del dominio, con la fuerza del caracter (0,80 en la v3).
	var W := car[CA_WARP]
	var px := rx + sin(ry * 1.7 + 2.1) * cos(rz * 1.3) * W
	var py := ry + sin(rz * 1.9 + 4.3) * cos(rx * 1.1) * W
	var pz := rz + sin(rx * 2.3 + 1.7) * cos(ry * 1.5) * W

	# --- Mascara continental ---
	var mask := (
		sin(px * 1.15) * cos(pz * 0.95)
		+ 0.55 * sin(pz * 1.9 + py * 1.5) * cos(px * 1.35)
	)
	mask = mask / MASK_NORM
	mask = clampf(mask * 0.5 + MASK_BIAS, 0.0, 1.0)
	mask = mask * mask * (3.0 - 2.0 * mask)
	mask = mask * mask * (3.0 - 2.0 * mask)

	# --- Relieve --- con solo parte de la deformacion (car[CA_PEINE]).
	var K := car[CA_PEINE]
	var relief := _relieve((rx + (px - rx) * K) * f, (ry + (py - ry) * K) * f, (rz + (pz - rz) * K) * f, c, car, grueso)
	return Vector2(_continentes(relief, mask, car), mask)


# radio: solo cuenta por encima de RELIEVE_RADIO (escala_relieve).
static func elevation(n: Vector3, seed_value: float, radio: float = 0.0) -> float:
	var f := escala_relieve(radio)
	if forma(seed_value) != FORMA_NORMAL:
		return _forma_especial(n, seed_value, 0.0, f)
	return _elevacion_continentes(n, seed_value, 0.0, caracter(seed_value), f, radio)


# Por debajo del nivel del mar devuelve la lamina de agua, no el fondo:
# la nave ameriza sobre el oceano en vez de hundirse hasta el lecho.
static func surface_radius(n: Vector3, planet_radius: float, seed_value: float,
		sea_level: float = 0.0) -> float:
	var h := maxf(elevation(n, seed_value, planet_radius), sea_level)
	return planet_radius + MIN_HEIGHT + h * amplitud(planet_radius)


static func terrain_height(n: Vector3, planet_radius: float, seed_value: float) -> float:
	return MIN_HEIGHT + elevation(n, seed_value, planet_radius) * amplitud(planet_radius)


# Normal geometrica por diferencias finitas sobre la superficie
# desplazada. Necesaria porque el relieve deforma la esfera y la
# normal radial dejaria el terreno plano ante la luz.
static func surface_normal(n: Vector3, planet_radius: float, seed_value: float,
		sea_level: float = 0.0) -> Vector3:
	var up := Vector3.UP if absf(n.y) < 0.9 else Vector3.RIGHT
	var t := up.cross(n).normalized()
	var b := n.cross(t)

	# Paso angular equivalente a ~2 unidades de mundo en superficie.
	var eps := 2.0 / planet_radius

	var p0 := n * surface_radius(n, planet_radius, seed_value, sea_level)
	var nt := (n + t * eps).normalized()
	var nb := (n + b * eps).normalized()
	var pt := nt * surface_radius(nt, planet_radius, seed_value, sea_level)
	var pb := nb * surface_radius(nb, planet_radius, seed_value, sea_level)

	var normal := (pt - p0).cross(pb - p0).normalized()
	if normal.dot(n) < 0.0:
		normal = -normal
	return normal


# ------------------------------------------------------------
#  NIVEL DE DETALLE PARA LA MALLA DEL PARCHE
#
#  El parche cubre hasta el horizonte, asi que en altura sus celdas
#  llegan a ser mayores que la longitud de onda de las dunas. Meter
#  en la malla un relieve que no puede representar produce normales
#  ruidosas: manchas negras y tramado.
#
#  Estas versiones funden los terminos finos hacia su media cuando la
#  celda no da para resolverlos. La altura promedio se conserva, asi
#  que la silueta y la costa no se mueven. Al descender, la celda se
#  encoge y el detalle vuelve por completo, de modo que en el momento
#  del posado la malla coincide de nuevo con el servidor.
#
#  Las medias son analiticas: la de pow(abs(sin x), p) sobre un
#  periodo vale Gamma((p+1)/2) / (sqrt(pi) * Gamma(p/2 + 1)).
# ------------------------------------------------------------

const DUNES_MEAN := 0.5000    # p = 2.0
const MICRO_MEAN := 0.5000    # p = 2.0

# Longitud de onda de cada termino, en unidades de mundo, dividida por
# cuatro: por debajo de eso el accidente no llega a leerse y solo aporta
# centelleo.
const DUNES_LOD := 22.0
const MICRO_LOD := 14.0


static func elevation_lod(n: Vector3, seed_value: float, cell_size: float, radio: float = 0.0) -> float:
	# Las formas especiales funden sus rasgos finos (paredes, terrazas,
	# grietas, grano) hacia su media con la celda: ver *_elevation_c.
	var f := escala_relieve(radio)
	if forma(seed_value) != FORMA_NORMAL:
		return _forma_especial(n, seed_value, maxf(cell_size, 0.001), f)
	return _elevacion_continentes(n, seed_value, maxf(cell_size, 0.001), caracter(seed_value), f, radio)


static func surface_radius_lod(n: Vector3, planet_radius: float, seed_value: float,
		sea_level: float, cell_size: float) -> float:
	var h := maxf(elevation_lod(n, seed_value, cell_size, planet_radius), sea_level)
	return planet_radius + MIN_HEIGHT + h * amplitud(planet_radius)


static func surface_normal_lod(n: Vector3, planet_radius: float, seed_value: float,
		sea_level: float, cell_size: float) -> Vector3:
	var up := Vector3.UP if absf(n.y) < 0.9 else Vector3.RIGHT
	var t := up.cross(n).normalized()
	var b := n.cross(t)

	# El paso del gradiente sigue al tamaño de celda: muestrear mas fino
	# que la malla devuelve detalle que la geometria no tiene.
	var eps := maxf(cell_size * 0.75, 1.0) / planet_radius

	var p0 := n * surface_radius_lod(n, planet_radius, seed_value, sea_level, cell_size)
	var nt := (n + t * eps).normalized()
	var nb := (n + b * eps).normalized()
	var pt := nt * surface_radius_lod(nt, planet_radius, seed_value, sea_level, cell_size)
	var pb := nb * surface_radius_lod(nb, planet_radius, seed_value, sea_level, cell_size)

	var normal := (pt - p0).cross(pb - p0).normalized()
	if normal.dot(n) < 0.0:
		normal = -normal
	return normal
