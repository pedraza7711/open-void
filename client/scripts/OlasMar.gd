extends RefCounted

# ============================================================
#  LAS OLAS, EN GDSCRIPT
#
#  La altura de la lamina de agua en un punto y un instante: la MISMA suma
#  de Gerstner que desplaza la malla de oceano en el shader
#  (planet_biomes.gdshader, vertex(), rama oc_modo), copiada termino a
#  termino. Sirve para que lo que flota -la nave amarizada, el piloto
#  nadando- suba y baje con las olas que se ven, no con otras.
#
#  EL ESTADO DEL MAR SALE DEL VIENTO (8/10/2026). Antes eran seis olas con
#  la amplitud escrita a mano: el mismo temporal de ~11 m en todos los
#  planetas y a todas horas. Ahora:
#    - mar de viento: ocho olas de 200 a 4 m cuya amplitud sale del espectro
#      JONSWAP para la velocidad del viento U y el FETCH (cuanto mar recorre
#      el viento). Se integra la energia de la banda de cada ola, no se
#      muestrea: el pico de JONSWAP es estrecho y, muestreado, la altura
#      saltaria al pasar el pico de una ola a otra cuando cambia el viento.
#    - por que fetch y no mar plenamente desarrollado (Pierson-Moskowitz):
#      el planeta mide 7 km de radio y desde 2 m de ojos el horizonte esta a
#      170 m. Las olas de 500 m de un temporal oceanico no se ven como olas:
#      con 25 m/s el mar salia como una loma lisa. Con fetch de 80-250 km (en
#      un planeta de 7 km; crece con el radio) el pico queda en 30-140 m:
#      los temporales de un mar cerrado, no los del Pacifico.
#    - mar de fondo: dos olas largas y regulares, de otra direccion, que
#      llegan de temporales lejanos y no dependen del viento local.
#    - velocidad real de aguas profundas (w = sqrt(g k)): las largas
#      corren mas. Antes iban a 0,6 de la real.
#  Las amplitudes se calculan aqui y van al shader como uniforme (mar_amp):
#  una sola cuenta para lo que se ve y lo que flota.
#  El viento cambia con el reloj del sistema (ventanas de 20 min, a veces
#  temporal) igual para todos los clientes, sin red: derivar, no replicar.
#  Cambia solo la AMPLITUD; direcciones y longitudes son fijas por planeta,
#  porque mover una direccion desplaza la fase miles de radianes a 7 km del
#  centro y las olas saldrian disparadas.
#
#  Lo que se replica:
#    - el reloj: el TIME del shader son los segundos desde el arranque, que
#      Godot hace volver a cero cada time_rollover_secs (3600 por defecto);
#      RompienteCosta.gd ya cuenta con lo mismo;
#    - las rachas (vnoise lento a gran escala) y que las olas mueren en la
#      orilla;
#    - las diez olas, pesadas como en la rejilla mas fina (celda 2,5 m), que
#      es la que hay bajo la camara.
#  Lo que no: el desplazamiento horizontal de Gerstner (unos decimetros) y
#  la atenuacion junto a la camara, que solo existe para no atravesarla.
#
#  `n` es la direccion EN EL ESPACIO DEL PLANETA (la del shader): para un
#  punto del mundo, planeta.global_basis.inverse() * (p - centro).
# ============================================================

const Bosques = preload("res://scripts/Bosques.gd")
const Terreno = preload("res://scripts/PlanetTerrain.gd")

const G := 9.81
# Mar de viento: longitudes (m) y desvio de su direccion respecto al viento
# (rad). Las cortas se abren mas: la mar corta se reparte en abanico y la
# larga va alineada con el viento que la levanta. Mas juntas donde caen los
# picos (30-140 m).
const LAM := [200.0, 128.0, 80.0, 50.0, 32.0, 18.0, 9.0, 4.0]
const DESVIO := [0.04, -0.16, 0.28, -0.42, 0.58, -0.78, 1.0, -1.25]
# Mar de fondo: longitudes, desvio respecto a su eje y peso de cada una.
const LAM_FONDO := [160.0, 110.0]
const DESVIO_FONDO := [0.0, 0.14]
const PESO_FONDO := [1.0, 0.55]
const N_OLAS := 10
# JONSWAP: realce del pico y anchos a cada lado.
const JS_GAMMA := 3.3
const JS_SIGMA_A := 0.07
const JS_SIGMA_B := 0.09
const FETCH_MIN := 80000.0        # m
const FETCH_MAX := 250000.0
# Cuanto se afilan las crestas (Gerstner Q*A = q * CHOP * a). Con la
# pendiente de cada ola (k a) la suma no pasa de 1 (lo vigila
# tests/olas_espectro.gd): sin bucles.
const CHOP := 1.6
const OLAS_RITMO := 1.0
const CELDA := 2.5
# Planetas grandes (14/10/2026): las olas se alargan con el radio. A 200 km,
# desde 2 m de ojos el horizonte esta a ~900 m y caben las olas largas de
# mar abierto. La mas larga del mar de viento y las de fondo se multiplican
# por la escala; la mas corta (4 m) no cambia. Igual en el shader (mar_escala).
const ESCALA_MAX := 2.0
# Rotura por fondo: con poca agua la ola no puede crecer mas que una parte
# de la profundidad (Hs <= ROMPE * fondo). Es lo que deja la orilla tranquila
# aunque mar adentro haya temporal oceanico.
const ROMPE := 0.55

# Estado del mar en el tiempo.
const VENTANA_MAR := 1200.0       # s: cada cuanto cambia el tiempo

# REMANSOS (17/10/2026): dentro de un asentamiento del mar (server/pueblos_mar.js) el oleaje se
# calma -sus plataformas son fijas y su cubierta va solo 2,2 m sobre el agua-: la amplitud baja a
# REMANSO_CALMA dentro de su radio y vuelve entera REMANSO_BORDE metros mas alla. Los pone
# PuestosCarga al montar el pueblo (por planeta: la semilla del terreno) y OceanoGerstner los pasa
# al shader (remanso_*), que hace la misma cuenta.
const REMANSO_CALMA := 0.15
const REMANSO_BORDE := 70.0
const REMANSO_MAX := 2
static var remansos: Dictionary = {}      # str(semilla) -> {id: [Vector3 dir, radio]}


static func pon_remanso(semilla: float, id: String, dir: Vector3, radio: float) -> void:
	var k := str(snappedf(semilla, 0.001))
	if not remansos.has(k):
		remansos[k] = {}
	(remansos[k] as Dictionary)[id] = [dir.normalized(), radio]


## Los remansos del planeta de `semilla` (lista de [dir, radio]).
static func remansos_de(semilla: float) -> Array:
	return ((remansos.get(str(snappedf(semilla, 0.001)), {}) as Dictionary).values())


## Cuanto queda del oleaje en `n` (direccion unitaria en el planeta): 1 en mar abierto.
static func calma(n: Vector3, radio: float, semilla: float) -> float:
	var c := 1.0
	for r in remansos_de(semilla):
		var d := n.distance_to(r[0]) * radio
		c = minf(c, lerpf(REMANSO_CALMA, 1.0, _smooth(float(r[1]), float(r[1]) + REMANSO_BORDE, d)))
	return c
const PROB_TEMPORAL := 0.08
const VIENTO_MIN := 3.0
const VIENTO_MAX := 26.0

# Bancos: fija el viento (m/s). Tambien con la variable de entorno MAR_VIENTO.
static var viento_forzado: float = -1.0


## El TIME del shader, en segundos.
static func reloj() -> float:
	# Bancos: un instante fijo, para que dos fotos sean comparables.
	var fijo := OS.get_environment("OLAS_T")
	if fijo != "":
		return float(fijo)
	var vuelta := float(ProjectSettings.get_setting("rendering/limits/time/time_rollover_secs", 3600.0))
	return fmod(Time.get_ticks_msec() / 1000.0, maxf(vuelta, 1.0))


static func _smooth(a: float, b: float, x: float) -> float:
	var t := clampf((x - a) / (b - a), 0.0, 1.0)
	return t * t * (3.0 - 2.0 * t)


static func _hash(x: float) -> float:
	return fposmod(sin(x * 12.9898) * 43758.5453, 1.0)


# El viento de una ventana: el base del planeta por un factor, o temporal
# (17-25 m/s en cualquier planeta: un mar en calma tambien tiene tormentas).
static func _tiempo_ventana(w: float, semilla: float, base: float) -> float:
	if _hash(w * 0.71 + semilla * 0.29 + 5.3) < Ajustes.f("mar_prob_temporal", PROB_TEMPORAL):
		return lerpf(17.0, 25.0, _hash(w * 2.13 + semilla * 0.07 + 3.9))
	return base * lerpf(0.55, 1.45, _hash(w * 1.37 + semilla * 0.113 + 0.9))


## Viento sobre el mar (m/s) en un planeta y un instante del reloj del sistema.
static func viento(semilla: float, t_unix: float = -1.0) -> float:
	if viento_forzado >= 0.0:
		return viento_forzado
	var env := OS.get_environment("MAR_VIENTO")
	if env != "":
		return clampf(float(env), 0.5, 40.0)
	if t_unix < 0.0:
		t_unix = Time.get_unix_time_from_system()
	var base := lerpf(5.5, 12.0, _hash(semilla * 0.731 + 0.17))
	var w := floorf(t_unix / Ajustes.f("mar_ventana_s", VENTANA_MAR))
	var fase := _smooth(0.0, 1.0, fposmod(t_unix, Ajustes.f("mar_ventana_s", VENTANA_MAR)) / Ajustes.f("mar_ventana_s", VENTANA_MAR))
	var u := lerpf(_tiempo_ventana(w, semilla, base), _tiempo_ventana(w + 1.0, semilla, base), fase)
	return clampf(u, Ajustes.f("mar_viento_min", VIENTO_MIN), Ajustes.f("mar_viento_max", VIENTO_MAX))


## Amplitud del mar de fondo (m): la de cada planeta, algo mayor con temporal.
static func fondo(semilla: float, u: float) -> float:
	var base := lerpf(0.15, 0.5, _hash(semilla * 0.377 + 2.1))
	return base * clampf(0.75 + u / 40.0, 0.75, 1.4)


## Ejes del oleaje en el espacio del planeta: viento (w), su lateral (s) y
## el del mar de fondo (f). Fijos por planeta.
static func ejes(semilla: float) -> Array:
	var a := _hash(semilla * 0.519 + 3.3) * TAU
	var b := (_hash(semilla * 0.871 + 1.7) - 0.5) * 1.0
	var w := Vector3(cos(a) * cos(b), sin(b), sin(a) * cos(b)).normalized()
	var ref := Vector3.UP if absf(w.y) < 0.9 else Vector3.RIGHT
	var s := w.cross(ref).normalized()
	var o := w.cross(s)
	var ang := 1.1 + _hash(semilla * 0.233 + 4.4) * 0.9
	var f := (w * cos(ang) + o * sin(ang)).normalized()
	return [w, s, f]


## Fetch del planeta (m): lo grande que es su mar para el viento. Crece con
## el radio: en un planeta mayor el viento recorre mas mar y las olas salen
## mas largas (Rens VI, 21 km: el triple que uno de 7 km). Hasta el
## 14/10/2026 no pasaba de RELIEVE_RADIO: en Brumal Magna (200 km) el mar
## abierto cubria al piloto en la orilla. Ahora la orilla la protege la
## rotura por fondo (rompe()) y el fetch sigue creciendo: en un gigante el
## mar llega a plenamente desarrollado (el tope de Pierson-Moskowitz de
## jonswap()), como un oceano de verdad.
static func fetch(semilla: float, radio: float = 7000.0) -> float:
	return lerpf(FETCH_MIN, FETCH_MAX, _hash(semilla * 0.613 + 6.1)) * maxf(radio, 1000.0) / 7000.0


## Cuanto se alargan las olas en un planeta grande (1 hasta 21 km).
static func escala(radio: float) -> float:
	return clampf(sqrt(radio / PlanetTerrain.RELIEVE_RADIO), 1.0, ESCALA_MAX)


## Longitud de la ola i del mar de viento con la escala del planeta.
static func lam_viento(i: int, e: float) -> float:
	return float(LAM[i]) * lerpf(e, 1.0, float(i) / 7.0)


## Factor de rotura por fondo (0..1) para una profundidad en metros y las
## amplitudes de las diez olas: Hs = 2,83 sqrt(sum a^2) <= ROMPE * fondo.
static func rompe(prof: float, amps: PackedFloat32Array) -> float:
	var s := 0.0
	for a in amps:
		s += a * a
	var hs := 2.83 * sqrt(s)
	return clampf(ROMPE * prof / maxf(hs, 0.01), 0.0, 1.0)


## Densidad espectral JONSWAP (m^2 s) a la frecuencia w.
static func jonswap(w: float, u: float, f: float) -> float:
	u = maxf(u, 0.5)
	# Mas alla del fetch de pleno desarrollo (~17000 U^2/g, donde el pico de
	# JONSWAP llega al de Pierson-Moskowitz) el mar ya no crece. Sin este
	# tope, con fetch largo el pico se quedaba en el de PM pero alfa seguia
	# bajando: un gigante de 200 km tenia MENOS mar que Rens VI, y Rens VI
	# mas que un oceano de verdad.
	var f_pm := 17037.0 * u * u / G
	# El realce del pico (gamma) es de mar joven: con el mar maduro el
	# espectro se ensancha hasta el de PM (gamma 1). Con 3,3 siempre, el
	# oceano de un gigante salia un 40 % mas alto que uno de verdad.
	var gamma := lerpf(JS_GAMMA, 1.0, _smooth(0.3, 1.0, f / f_pm))
	f = minf(f, f_pm)
	var wp := maxf(22.0 * pow(G * G / (u * f), 1.0 / 3.0), 0.855 * G / u)
	var alfa := 0.076 * pow(u * u / (f * G), 0.22)
	var r := wp / w
	var sg := JS_SIGMA_A if w <= wp else JS_SIGMA_B
	var e := exp(-(w - wp) * (w - wp) / (2.0 * sg * sg * wp * wp))
	return alfa * G * G / pow(w, 5.0) * exp(-1.25 * r * r * r * r) * pow(gamma, e)


## Amplitudes del mar de viento: la energia de la banda de cada ola
## (bordes en la media geometrica con las vecinas), integrada.
static func amplitudes(u: float, f: float, e: float = 1.0) -> PackedFloat32Array:
	var res := PackedFloat32Array()
	var n := LAM.size()
	var lam := []
	for i in n:
		lam.append(lam_viento(i, e))
	for i in n:
		var l_lar: float = lam[i] * (sqrt(lam[i - 1] / lam[i]) if i > 0 else 1.25)
		var l_cor: float = lam[i] / (sqrt(lam[i] / lam[i + 1]) if i < n - 1 else 1.25)
		var w0 := sqrt(G * TAU / l_lar)
		var w1 := sqrt(G * TAU / l_cor)
		var m0 := 0.0
		var pasos := 24
		var dw := (w1 - w0) / pasos
		for j in pasos:
			m0 += jonswap(w0 + (j + 0.5) * dw, u, f) * dw
		res.append(sqrt(2.0 * m0))
	return res


static var _cache_clave := Vector3(INF, INF, INF)
static var _cache_olas: Array = []


## Las diez olas: [direccion, longitud, amplitud, lleva alabeo]. Se piden
## varias veces por fotograma (flotacion, nado...): se guarda la ultima.
static func olas(semilla: float, u: float, radio: float = 7000.0) -> Array:
	var clave := Vector3(semilla, u, radio)
	if clave == _cache_clave:
		return _cache_olas
	var e := ejes(semilla)
	var w: Vector3 = e[0]
	var s: Vector3 = e[1]
	var f: Vector3 = e[2]
	var sf := f.cross(w).normalized()
	var fo := fondo(semilla, u)
	var esc := escala(radio)
	var amp := amplitudes(u, fetch(semilla, radio), esc)
	var res := []
	for i in 8:
		var th: float = DESVIO[i]
		res.append([(w * cos(th) + s * sin(th)).normalized(), lam_viento(i, esc), amp[i], true])
	for j in 2:
		var th: float = DESVIO_FONDO[j]
		res.append([(f * cos(th) + sf * sin(th)).normalized(), float(LAM_FONDO[j]) * esc, fo * float(PESO_FONDO[j]), false])
	_cache_clave = clave
	_cache_olas = res
	return res


## El origen local del mar para un observador (espacio del planeta):
## redondeado a ORIGEN_PASO, que en float32 es exacto.
const ORIGEN_PASO := 256.0


static func origen(viewer_local: Vector3) -> Vector3:
	# Bancos: SIN_ORIGEN_MAR=1, como antes del 14/10/2026 (para comparar).
	if OS.get_environment("SIN_ORIGEN_MAR") == "1":
		return Vector3.ZERO
	return (viewer_local / ORIGEN_PASO).round() * ORIGEN_PASO


## Los uniformes del oleaje para un material de planet_biomes.
## `origen`: el del shader (mar_origen), junto a la camara; ZERO en la esfera
## lejana. La fase de cada ola en el origen va en doble precision.
static func aplica(mat: ShaderMaterial, semilla: float, radio: float = 7000.0, t_unix: float = -1.0,
		org: Vector3 = Vector3.ZERO) -> void:
	if mat == null:
		return
	var u := viento(semilla, t_unix)
	var e := ejes(semilla)
	var amp := PackedFloat32Array()
	var fase0 := PackedFloat32Array()
	for o in olas(semilla, u, radio):
		amp.append(float(o[2]))
		fase0.append(fposmod(org.dot(o[0]) * TAU / float(o[1]), TAU))
	mat.set_shader_parameter("mar_origen", org)
	mat.set_shader_parameter("mar_fase0", fase0)
	mat.set_shader_parameter("mar_viento", u)
	mat.set_shader_parameter("mar_escala", escala(radio))
	mat.set_shader_parameter("mar_amp", amp)
	mat.set_shader_parameter("mar_eje_w", e[0])
	mat.set_shader_parameter("mar_eje_s", e[1])
	mat.set_shader_parameter("mar_eje_f", e[2])


## Altura de las olas sobre el nivel del mar en metros (puede ser negativa).
## `lava`: la actividad de lava del planeta, que frena el oleaje como en el shader.
static func altura(n: Vector3, radio: float, mar: float, semilla: float,
		lava: float = 0.0, t: float = -1.0) -> float:
	if t < 0.0:
		t = reloj()
	n = n.normalized()
	var elev := Terreno.elevation(n, semilla, radio)
	var prof := maxf((mar - elev) * Terreno.amplitud(radio), 0.0)
	var orilla := _smooth(1.0, 45.0, prof)
	if orilla <= 0.0:
		return 0.0
	var lista := olas(semilla, viento(semilla), radio)
	var amps := PackedFloat32Array()
	for o in lista:
		amps.append(float(o[2]))
	orilla *= rompe(prof, amps)
	orilla *= calma(n, radio, semilla)
	var wp0 := n * radio
	var lento := lerpf(1.0, 0.12, clampf(lava, 0.0, 1.0))
	var t_g := t * OLAS_RITMO * lento
	# Las rachas van al ritmo de siempre (wave_speed), como en el shader.
	var t_v := t * 1.1 * lento
	var racha := 0.45 + 0.75 * _smooth(0.25, 0.75, Bosques.vnoise(wp0 / 520.0 + Vector3(t_v * 0.015, 0.0, 0.0)))
	var h := 0.0
	for i in N_OLAS:
		var o: Array = lista[i]
		var lam: float = o[1]
		var a: float = o[2]
		if a < 0.002:
			continue
		var wv := _smooth(2.5 * CELDA, 7.0 * CELDA, lam)
		if wv < 0.01:
			continue
		var d: Vector3 = o[0]
		var k := TAU / lam
		var om := sqrt(G * k)
		var warp := 0.0
		if o[3]:
			warp = (Bosques.vnoise(wp0 / (lam * 0.55) + Vector3(float(i) * 7.3, 1.7, 3.1)) - 0.5) * (5.5 - 0.5 * float(i))
		var ph := wp0.dot(d) * k - om * t_g + warp + float(i) * 1.9
		var rf := minf(racha, 1.0) if o[3] else 1.0
		h += a * wv * rf * orilla * sin(ph)
	return h


## La altura en un punto del MUNDO, para el planeta (nodo) dado.
static func altura_en(planeta: Node3D, p: Vector3, t: float = -1.0) -> float:
	var n: Vector3 = planeta.global_basis.inverse() * (p - planeta.global_position)
	return altura(n, float(planeta.get("planet_radius")), float(planeta.get("sea_level")),
		float(planeta.get("terrain_seed")), float(planeta.get("lava_activity")) if planeta.get("lava_activity") != null else 0.0, t)
