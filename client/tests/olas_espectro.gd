extends SceneTree

# EL ESTADO DEL MAR SALE DEL VIENTO (OlasMar.gd).
#
#     godot --headless --path client --script tests/olas_espectro.gd
#
# Comprueba, sin dibujar nada, que:
#   - la altura significativa (Hs = 4 sigma) de la suma de olas sigue a la
#     de JONSWAP con el fetch del planeta (0,0016 U sqrt(F/g), con el tope
#     de Pierson-Moskowitz 0,21 U^2/g), en mar abierto;
#   - un planeta mayor (mas fetch) tiene olas mas altas con el mismo viento;
#   - mas viento, olas mas altas (monotono);
#   - el viento del reloj cambia sin saltos y se queda en su rango;
#   - ninguna pendiente de Gerstner hace bucles (sum q*CHOP*k*a < 1);
#   - las constantes del shader (planet_biomes.gdshader) son las MISMAS que
#     las de OlasMar: si no, la nave flota sobre otras olas que las que se ven.

const OlasMar = preload("res://scripts/OlasMar.gd")
const Terreno = preload("res://scripts/PlanetTerrain.gd")

var _fallos := 0


func _ok(cond: bool, msg: String) -> void:
	print(("  ok    " if cond else "  MAL   ") + msg)
	if not cond:
		_fallos += 1


func _initialize() -> void:
	var semilla := 3.7
	var mar := 0.30
	var radio := 7000.0
	# Puntos de mar abierto (fondo > 60 m), lejos de la orilla.
	var puntos: Array = []
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	while puntos.size() < 300:
		var n := Vector3(rng.randf_range(-1, 1), rng.randf_range(-1, 1), rng.randf_range(-1, 1)).normalized()
		var prof := (mar - Terreno.elevation(n, semilla)) * radio * Terreno.AMPLITUDE_RATIO
		if prof > 60.0 and absf(n.y) < 0.75:
			puntos.append(n)
	var hs_prev := 0.0
	for u: float in [4.0, 7.0, 10.0, 15.0, 20.0, 25.0]:
		OlasMar.viento_forzado = u
		var suma2 := 0.0
		var cuenta := 0
		for n in puntos:
			for t in [0.0, 3.1, 7.7, 13.9]:
				var h: float = OlasMar.altura(n, radio, mar, semilla, 0.0, t)
				suma2 += h * h
				cuenta += 1
		var hs := 4.0 * sqrt(suma2 / cuenta)
		var fe := OlasMar.fetch(semilla, radio)
		var pm := minf(0.0016 * u * sqrt(fe / 9.81), 0.21 * u * u / 9.81)
		var fo := OlasMar.fondo(semilla, u)
		print("  U=%4.1f  Hs=%5.2f m  (JONSWAP %5.2f, fondo %.2f)  amp %s" % [u, hs, pm, fo, str(OlasMar.amplitudes(u, fe))])
		_ok(hs > hs_prev, "U=%d: mas viento, olas mas altas" % int(u))
		hs_prev = hs
		if u >= 7.0:
			# Las rachas (0,45..1) recortan; el fondo suma. Banda ancha a proposito.
			_ok(hs > pm * 0.45 and hs < pm * 1.3 + 4.0 * fo, "U=%d: Hs cerca de JONSWAP" % int(u))
		var pend := 0.0
		for o in OlasMar.olas(semilla, u):
			pend += 0.8 * OlasMar.CHOP * TAU / float(o[1]) * float(o[2])
		_ok(pend < 1.0, "U=%d: Gerstner sin bucles (%.2f)" % [int(u), pend])
	# Mas planeta, mas fetch, mas mar (mismo viento, mismas olas sin fondo).
	var m7 := 0.0
	var m21 := 0.0
	for a in OlasMar.amplitudes(15.0, OlasMar.fetch(semilla, 7000.0)):
		m7 += a * a
	for a in OlasMar.amplitudes(15.0, OlasMar.fetch(semilla, 21000.0)):
		m21 += a * a
	print("  U=15: Hs viento %.2f m en 7 km, %.2f m en 21 km" % [2.83 * sqrt(m7), 2.83 * sqrt(m21)])
	_ok(m21 > m7 * 1.5, "un planeta mayor tiene mar mayor")
	_gigante(semilla, mar)
	OlasMar.viento_forzado = -1.0
	# El viento del reloj: sin saltos y en rango, durante dos dias.
	var t0 := 1.79e9
	var u_prev := OlasMar.viento(semilla, t0)
	var salto := 0.0
	var umin := 99.0
	var umax := 0.0
	var temporales := 0
	for s in range(0, 172800, 5):
		var u := OlasMar.viento(semilla, t0 + s)
		salto = maxf(salto, absf(u - u_prev))
		umin = minf(umin, u)
		umax = maxf(umax, u)
		if u > 18.0:
			temporales += 1
		u_prev = u
	print("  reloj: U de %.1f a %.1f m/s, salto maximo en 5 s %.3f, %.0f%% del tiempo con mas de 18" % [umin, umax, salto, 100.0 * temporales / (172800.0 / 5.0)])
	# Un temporal entra en minutos (~0,02 m/s por segundo); un salto de
	# ventana mal empalmado serian varios m/s de golpe.
	_ok(salto < 0.2, "el viento cambia sin saltos")
	_ok(umin >= OlasMar.VIENTO_MIN and umax <= OlasMar.VIENTO_MAX, "el viento queda en rango")
	_paridad_shader()
	print("TODO CORRECTO" if _fallos == 0 else "FALLOS: %d" % _fallos)
	quit(0 if _fallos == 0 else 1)


func _numeros(texto: String) -> Array:
	var res := []
	var rx := RegEx.new()
	rx.compile("-?[0-9]+[.][0-9]+")
	for m in rx.search_all(texto):
		res.append(float(m.get_string()))
	return res


func _linea(src: String, empieza: String) -> String:
	for l in src.split(char(10)):
		if l.strip_edges().begins_with(empieza):
			return l
	return ""


func _iguales(a: Array, b: Array) -> bool:
	if a.size() != b.size():
		return false
	for i in a.size():
		if absf(float(a[i]) - float(b[i])) > 1e-6:
			return false
	return true


func _paridad_shader() -> void:
	var src := FileAccess.get_file_as_string("res://shaders/planet_biomes.gdshader")
	var lam := _numeros(_linea(src, "const float MAR_LAM[8]"))
	var desv := _numeros(_linea(src, "const float MAR_DESVIO[8]"))
	var chop := _numeros(_linea(src, "const float MAR_CHOP"))
	var fondo := _numeros(_linea(src, "lam = primera ?"))
	var desv_f := _numeros(_linea(src, "float th = primera ?"))
	_ok(_iguales(lam, OlasMar.LAM), "shader y OlasMar: mismas longitudes %s" % str(lam))
	_ok(src.contains("MAR_LAM[i] * mix(mar_escala, 1.0, float(i) / 7.0)") and src.contains("lam *= mar_escala;"), "shader y OlasMar: misma escala de longitudes")
	_ok(src.contains("clamp(%.2f * prof / max(2.83 * sqrt(s), 0.01), 0.0, 1.0)" % OlasMar.ROMPE), "shader y OlasMar: misma rotura por fondo")
	_ok(_iguales(desv, OlasMar.DESVIO), "shader y OlasMar: mismos desvios")
	_ok(_iguales(chop, [OlasMar.CHOP]), "shader y OlasMar: mismo CHOP")
	_ok(_iguales(fondo, OlasMar.LAM_FONDO), "shader y OlasMar: mismo mar de fondo %s" % str(fondo))
	_ok(_iguales(desv_f, OlasMar.DESVIO_FONDO), "shader y OlasMar: mismos desvios del fondo")


# Planetas grandes (14/10/2026): mar abierto mar adentro, orilla tranquila.
func _gigante(semilla: float, mar: float) -> void:
	var radio := 200000.0
	var esc := OlasMar.escala(radio)
	_ok(is_equal_approx(OlasMar.escala(7000.0), 1.0) and is_equal_approx(OlasMar.escala(21000.0), 1.0), "hasta 21 km las olas no cambian")
	_ok(esc > 1.9, "en 200 km las olas se alargan (x%.2f)" % esc)
	for u: float in [7.0, 15.0, 25.0]:
		OlasMar.viento_forzado = u
		var lista: Array = OlasMar.olas(semilla, u, radio)
		var s2 := 0.0
		var pend := 0.0
		for o in lista:
			s2 += float(o[2]) * float(o[2])
			pend += 0.8 * OlasMar.CHOP * TAU / float(o[1]) * float(o[2])
		var hs := 2.83 * sqrt(s2)
		var pm := 0.21 * u * u / 9.81
		print("  200 km U=%4.1f  Hs %5.2f m (mar plenamente desarrollado %5.2f)  ola mas larga %.0f m" % [u, hs, pm, float(lista[0][1])])
		_ok(hs < pm * 1.2 + 1.0, "U=%d en 200 km: no pasa de Pierson-Moskowitz" % int(u))
		_ok(pend < 1.0, "U=%d en 200 km: Gerstner sin bucles (%.2f)" % [int(u), pend])
		var amps := PackedFloat32Array()
		for o in lista:
			amps.append(float(o[2]))
		# Un piloto de pie con 1,4 m de agua: las olas no le pasan de la cintura.
		for prof: float in [1.4, 3.0, 8.0]:
			var hs_p := hs * OlasMar.rompe(prof, amps)
			_ok(hs_p <= OlasMar.ROMPE * prof + 1e-4, "U=%d, %.1f m de fondo: rompe (Hs %.2f m)" % [int(u), prof, hs_p])
	var m21 := 0.0
	var m200 := 0.0
	for a in OlasMar.amplitudes(15.0, OlasMar.fetch(semilla, 21000.0)):
		m21 += a * a
	for a in OlasMar.amplitudes(15.0, OlasMar.fetch(semilla, radio), esc):
		m200 += a * a
	print("  U=15: Hs viento %.2f m en 21 km, %.2f m en 200 km" % [2.83 * sqrt(m21), 2.83 * sqrt(m200)])
	_ok(m200 >= m21 * 0.98, "un gigante no tiene menos mar que Rens VI")
