extends RefCounted

# ============================================================
#  LA BALISTICA DE LAS ARMAS DE MANO, COMO LA CUENTA EL SERVIDOR
#
#  Copia de lo que hace server/armas_mano.js con un disparo de piloto: el
#  cono segun como se dispara (apuntando, moviendose, en el aire, agachado,
#  la rafaga) y la desviacion sacada de una SEMILLA (la sal de la visita,
#  que llega en s_mano_estado, y el numero de tiro). Con la misma semilla y
#  el mismo generador (mulberry32 en enteros de 32 bits), el rayo que se
#  pinta al apretar el gatillo va a donde el servidor dira que fue: antes
#  cada uno sacaba su azar y se veia dar y no daba.
#
#  Si se toca algo aqui, tocarlo alli (y al reves): el arbitro del combate
#  (server/tests/arbitro_combate.js) y bancos/balistica.gd comprueban los
#  mismos vectores de referencia.
# ============================================================

const M32 := 0xFFFFFFFF


## Multiplicacion de 32 bits como Math.imul (sin desbordar los 64 de GDScript).
static func imul(a: int, b: int) -> int:
	a &= M32
	b &= M32
	var bajo := a * (b & 0xFFFF)
	var alto := ((a * (b >> 16)) & 0xFFFF) << 16
	return (bajo + alto) & M32


## La semilla del tiro numero `n` con la sal `sal`.
static func semilla(sal: int, n: int) -> int:
	return ((sal & M32) ^ imul(n, 0x9E3779B1)) & M32


## Los dos numeros (0..1) que saca mulberry32 de `s`.
static func dos(s: int) -> Vector2:
	var out := Vector2.ZERO
	for k in 2:
		s = (s + 0x6D2B79F5) & M32
		var t := imul(s ^ (s >> 15), s | 1)
		t = (t ^ ((t + imul(t ^ (t >> 7), t | 61)) & M32)) & M32
		var v := float((t ^ (t >> 14)) & M32) / 4294967296.0
		if k == 0:
			out.x = v
		else:
			out.y = v
	return out


## `d` desviado como mucho `ang` radianes con la semilla (Armas.desviaSemilla).
static func desvia(d: Vector3, ang: float, sem: int) -> Vector3:
	if not (ang > 0.0):
		return d
	var r := dos(sem)
	var aux := Vector3.UP if absf(d.y) < 0.9 else Vector3.RIGHT
	var u := d.cross(aux).normalized()
	var w := d.cross(u)
	var radio := ang * sqrt(r.x)
	var a := r.y * TAU
	var tu := tan(radio) * cos(a)
	var tw := tan(radio) * sin(a)
	return (d + u * tu + w * tw).normalized()


## El cono de un disparo (Armas.dispersionTiro). `ficha`: la del arma.
static func dispersion(ficha: Dictionary, apunta: bool, mueve: float, salto: bool, agacha: bool, calor: float) -> float:
	var base := float(ficha.get("dispersion", 0.01))
	if not apunta and ficha.has("dispersionCadera"):
		base = float(ficha.get("dispersionCadera", base))
	var m := clampf(mueve, 0.0, 1.0)
	var c := clampf(calor, 0.0, 1.5)
	var mult := 1.0 + m * (0.9 if apunta else 1.6) + (2.5 if salto else 0.0) + c * (0.8 if apunta else 1.4)
	if agacha:
		mult *= 0.72
	return base * mult


## La rafaga que queda en `ahora_ms` de la que habia en `antes_ms` (Armas.calorAntes).
static func calor_antes(ficha: Dictionary, calor: float, antes_ms: int, ahora_ms: int) -> float:
	var enfria := float(ficha.get("enfria", 2.0))
	return maxf(0.0, calor - maxf(0.0, float(ahora_ms - antes_ms) / 1000.0) * enfria)
