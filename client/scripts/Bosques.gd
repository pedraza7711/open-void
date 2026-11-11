extends RefCounted

# ============================================================
#  MASCARA DE BOSQUE -REPLICA DE planet_biomes.gdshader-
#
#  El shader del terreno pinta, en los mundos con vegetacion, manchas de
#  bosque oscuro donde hay mas humedad (ver "Humedad: prado, pasto seco y
#  bosque" en el shader). De lejos esas manchas SON el bosque. De cerca
#  hacen falta arboles de verdad, y tienen que crecer EXACTAMENTE encima de
#  las manchas: un bosque que se ve oscuro desde el aire y al posarse
#  resulta ser pasto dorado con arboles cien metros mas alla se lee como un
#  fallo.
#
#  Por eso esto es una copia linea a linea de la cuenta del shader, con su
#  mismo ruido (hash13 con el envoltorio de 289, vnoise, fbm3). Si se toca
#  una, tocar la otra. Solo la version "de cerca" (sin peso_seguro): es la
#  que se ve donde hay arboles.
#
#  Lo que NO se replica: el ruido de bordes de edge_break en el pasto seco
#  (no afecta al bosque) y la nieve (el bosque se acaba antes, en la linea
#  de arbolado, y en latitudes de tundra `templado` ya es cero).
# ============================================================

const TERRENO := preload("res://scripts/PlanetTerrain.gd")


static func hash13(p3: Vector3) -> float:
	p3 = p3 - (p3 / 289.0).floor() * 289.0
	p3 = p3 * 0.1031
	p3 = p3 - p3.floor()
	p3 += Vector3.ONE * p3.dot(Vector3(p3.z, p3.y, p3.x) + Vector3.ONE * 31.32)
	var v := (p3.x + p3.y) * p3.z
	return v - floor(v)


static func vnoise(x: Vector3) -> float:
	var i := x.floor()
	var f := x - i
	f = f * f * (Vector3.ONE * 3.0 - 2.0 * f)
	var a := lerpf(hash13(i), hash13(i + Vector3(1, 0, 0)), f.x)
	var b := lerpf(hash13(i + Vector3(0, 1, 0)), hash13(i + Vector3(1, 1, 0)), f.x)
	var c := lerpf(hash13(i + Vector3(0, 0, 1)), hash13(i + Vector3(1, 0, 1)), f.x)
	var d := lerpf(hash13(i + Vector3(0, 1, 1)), hash13(i + Vector3(1, 1, 1)), f.x)
	return lerpf(lerpf(a, b, f.y), lerpf(c, d, f.y), f.z)


static func fbm3(p: Vector3) -> float:
	var v := 0.0
	var a := 0.5
	for i in range(4):
		v += a * vnoise(p)
		p = p * 2.07 + Vector3(1.3, 7.1, 3.9)
		a *= 0.5
	return v


# Clima templado (0..1): fuera de los cinturones aridos y de la tundra. Es
# lo primero que se mira porque descarta la mayor parte del planeta con
# solo dos fbm3.
static func templado(n: Vector3, radio: float, flora: float) -> float:
	if flora <= 0.0:
		return 0.0
	var wp := n * radio
	var lat := absf(n.y)
	var arid := smoothstep(0.16, 0.38, lat) * (1.0 - smoothstep(0.40, 0.62, lat))
	arid = clampf(arid * 1.35 + (fbm3(wp / 83.0 + Vector3.ONE * 7.0) - 0.5) * 0.9, 0.0, 1.0)
	var tundra := smoothstep(0.58, 0.82, lat)
	return (1.0 - arid) * (1.0 - tundra) * flora


# Humedad del shader. `solana` > 0 en las laderas que miran al sol.
static func humedad(n: Vector3, radio: float, alt: float, solana: float) -> float:
	var wp := n * radio
	var w70 := wp / 70.0
	var q := wp / 150.0 + (Vector3(vnoise(w70 + Vector3.ONE * 3.1), vnoise(w70 + Vector3.ONE * 17.9),
		vnoise(w70 + Vector3.ONE * 41.3)) - Vector3.ONE * 0.5) * 1.4
	var mancha := vnoise(q + Vector3(53.1, 11.7, 29.3)) * 0.60 \
		+ vnoise(wp / 47.0 + Vector3(17.3, 71.9, 5.1)) * 0.28 \
		+ vnoise(wp / 13.0 + Vector3(7.7, 2.3, 61.1)) * 0.12
	return mancha - solana * 0.30 \
		+ (1.0 - smoothstep(8.0, 80.0, alt)) * 0.12 \
		- smoothstep(40.0, 110.0, alt) * 0.10


static func solana(normal: Vector3, n: Vector3, to_sun: Vector3) -> float:
	return clampf((normal.dot(to_sun) - n.dot(to_sun)) * 3.0, -1.0, 1.0)


static func pendiente(normal: Vector3, n: Vector3) -> float:
	return clampf((1.0 - clampf(normal.dot(n), 0.0, 1.0)) * 3.2, 0.0, 1.0)


# Cuanto bosque hay aqui (0..1), sin contar `templado`. alt: metros sobre
# el mar, como `alt` en el shader.
static func bosque(n: Vector3, radio: float, alt: float, slope: float, hum: float) -> float:
	if alt < 2.0 or alt > 130.0 or slope > 0.55:
		return 0.0
	var wobble := (fbm3(n * radio / 29.0 + Vector3.ONE * 19.0) - 0.5) * 30.0
	return smoothstep(0.600, 0.650, hum) \
		* (1.0 - smoothstep(0.30, 0.55, slope)) \
		* (1.0 - smoothstep(95.0, 125.0, alt + wobble)) \
		* smoothstep(2.0, 8.0, alt)
