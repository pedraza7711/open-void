extends Node3D
## MANADAS DE YERMONES (27/10/2026). Bestias lanudas del tamaño de un elefante que aguantan el frío y
## el calor: viven en casi todos los planetas (no en los gaseosos ni en los volcánicos).
##
## No se simulan ni viajan por la red: la esfera se parte en CELDAS de unos 5 km (cubo proyectado) y
## cada celda tiene o no tiene manada según un hash del planeta y la celda. La manada recorre un lazo
## de paradas alrededor de su querencia con un HORARIO (pastar en cada parada, andar a la siguiente),
## función del reloj del servidor: todos los pilotos ven la misma manada en el mismo sitio, haciendo
## lo mismo. Igual que las caravanas (CaravanasPlaneta.gd).
##
## Cada miembro tiene su hueco en la fila (andando) y su sitio de pasto (parado), y entre uno y otro
## se mezcla con suavidad. Lo único local es el SUSTO: si el jugador se acerca mucho, se alertan y
## huyen al galope, y luego vuelven poco a poco a donde dice el horario.
##
## Solo se montan las manadas a menos de ACTIVAR de la cámara y por debajo de ALTURA_MAX.
## SIN_MANADAS=1 no monta nada.

const YERMON := preload("res://scripts/Yermon.gd")
const AMBIENTE := preload("res://scripts/AmbientePlaneta.gd")
const CARAVANAS := preload("res://scripts/CaravanasPlaneta.gd")

const CELDA := 2500.0            # m de lado de una celda (04/11: era 5000, se veían muy poco)
const PROB := 0.85               # celdas con manada (si el sitio vale; 04/11: era 0,42)
const INTENTOS := 8              # sitios que se prueban en la celda antes de dejarla sin manada
const ACTIVAR := 2600.0          # se montan las manadas que ESTÁN a menos de esto (Yermon.VER)
const QUITAR := 3000.0
const PREPARA_MS := 4            # ms por repaso para calcular lazos nuevos (uno ~2,4 ms; que no dé tirón)
const ALTURA_MAX := 3500.0       # por encima, ni se calculan
const REPASO := 1.0              # s entre repasos de qué celdas hay cerca
const VEL_MANADA := 1.2          # m/s al ir de parada en parada
const PARADAS := 6
const QUERENCIA := 1400.0        # m: radio del lazo de paradas
const VEDA := 2200.0             # m: ni ciudades ni pueblos ni bases a menos de esto
const MEZCLA := 18.0             # s para pasar de la fila al pasto y al revés
const SUSTO_CERCA := 32.0        # m: huyen
const ALERTA_CERCA := 75.0       # m: levantan la cabeza y miran
const SUSTO_DURA := 28.0         # s que tarda en pasarse el susto

var planet_id := ""
var planet_radius := 70000.0
var terrain_seed := 0.0
var sea_level := 0.0
var linea_nieve := 0.70
var surface: Node = null          # PlanetSurface (altura del relieve dibujado)
var nave: Node3D = null           # la nave del jugador: posada o a ras, también asusta
var color_suelo := Color(0.42, 0.34, 0.22)   # el llano del planeta (PlanetSurface._col_llano)
var vedas: PackedVector3Array = PackedVector3Array()

var _apagado := OS.get_environment("SIN_MANADAS") == "1"
var _n_celdas := 1
var _manadas := {}                # clave de celda -> manada (Dictionary) o {} si no hay
var _montadas := {}               # clave -> true
var _repaso := 0.0


func setup(p_id: String, R: float, semilla: float, mar: float, nieve: float, sitios_vedados: Array) -> void:
	planet_id = p_id
	planet_radius = R
	terrain_seed = semilla
	sea_level = mar
	linea_nieve = nieve
	_n_celdas = maxi(1, int(ceil(PI * 0.5 * R / CELDA)))
	for v in sitios_vedados:
		if v is Dictionary:
			vedas.append(Vector3(float(v.get("nx", 0.0)), float(v.get("ny", 1.0)), float(v.get("nz", 0.0))).normalized())
	add_to_group("manadas_planeta")


# ------------------------------------------------------------ celdas (cubo proyectado)

func _celda(d: Vector3) -> Vector3i:
	var a := d.abs()
	var f := 0
	var u := 0.0
	var v := 0.0
	if a.x >= a.y and a.x >= a.z:
		f = 0 if d.x > 0 else 1
		u = d.y / a.x
		v = d.z / a.x
	elif a.y >= a.z:
		f = 2 if d.y > 0 else 3
		u = d.x / a.y
		v = d.z / a.y
	else:
		f = 4 if d.z > 0 else 5
		u = d.x / a.z
		v = d.y / a.z
	var n := _n_celdas
	return Vector3i(f, clampi(int((u + 1.0) * 0.5 * n), 0, n - 1), clampi(int((v + 1.0) * 0.5 * n), 0, n - 1))


func _centro(c: Vector3i) -> Vector3:
	var n := float(_n_celdas)
	var u := (c.y + 0.5) / n * 2.0 - 1.0
	var v := (c.z + 0.5) / n * 2.0 - 1.0
	var s := 1.0 if c.x % 2 == 0 else -1.0
	match c.x / 2:
		0: return Vector3(s, u, v).normalized()
		1: return Vector3(u, s, v).normalized()
		_: return Vector3(u, v, s).normalized()


# ------------------------------------------------------------ el sitio

func _tangentes(d: Vector3) -> Array:
	var eje := Vector3.UP if absf(d.y) < 0.9 else Vector3.RIGHT
	var t := eje.cross(d).normalized()
	return [t, d.cross(t)]


func _mueve_dir(d: Vector3, este: float, norte: float) -> Vector3:
	var tb := _tangentes(d)
	return (d + (tb[0] * este + tb[1] * norte) / planet_radius).normalized()


func _suelo(d: Vector3) -> float:
	if surface != null and is_instance_valid(surface) and surface.has_method("altura_vista"):
		var r: float = surface.altura_vista(d)
		if r > 0.0:
			return r
	return PlanetTerrain.surface_radius(d, planet_radius, terrain_seed, -1e9)


## ¿Pueden estar aquí? Ni agua, ni roca pelada, ni cuesta fuerte, ni cerca de un asentamiento.
func _vale(d: Vector3, mira_veda := true) -> bool:
	var b: Dictionary = AMBIENTE.clasifica(d, terrain_seed, sea_level, planet_radius, linea_nieve)
	if float(b["agua"]) > 0.05 or float(b["roca"]) > 0.55:
		return false
	var tb := _tangentes(d)
	var h0 := PlanetTerrain.surface_radius(d, planet_radius, terrain_seed, -1e9)
	var h1 := PlanetTerrain.surface_radius((d + tb[0] * (40.0 / planet_radius)).normalized(), planet_radius, terrain_seed, -1e9)
	var h2 := PlanetTerrain.surface_radius((d + tb[1] * (40.0 / planet_radius)).normalized(), planet_radius, terrain_seed, -1e9)
	if maxf(absf(h1 - h0), absf(h2 - h0)) / 40.0 > 0.32:
		return false
	if mira_veda:
		var cos_v := cos(VEDA / planet_radius)
		for v in vedas:
			if v.dot(d) > cos_v:
				return false
	return true


func _tramo_vale(a: Vector3, b: Vector3) -> bool:
	for k in range(1, 4):
		if not _vale(a.slerp(b, k / 4.0), false):
			return false
	return true


## Pelaje según el clima de la querencia: más claro y gris en la nieve, arena en el desierto.
func _tinte(d: Vector3) -> Color:
	var b: Dictionary = AMBIENTE.clasifica(d, terrain_seed, sea_level, planet_radius, linea_nieve)
	# en los mundos helados el suelo es blanco aunque el bioma no cuente como nieve
	# (claro Y poco saturado: una pradera verde clara no es nieve)
	var blanco := smoothstep(0.55, 0.8, color_suelo.get_luminance()) * (1.0 - smoothstep(0.12, 0.3, color_suelo.s))
	var nieve := maxf(float(b["nieve"]), blanco)
	var des := float(b["desierto"])
	var c := Color(1, 1, 1)
	# basta con que la querencia toque la nieve: la manada baja y sube por ella
	c = c.lerp(Color(2.3, 2.2, 2.25), clampf(nieve * 2.5, 0.0, 1.0))
	c = c.lerp(Color(1.9, 1.55, 1.2), clampf(des * 1.8, 0.0, 1.0) * (1.0 - clampf(nieve * 2.5, 0.0, 1.0)))
	return c


# ------------------------------------------------------------ la manada (todo de la semilla)

func _manada(c: Vector3i) -> Dictionary:
	var clave := "%d:%d:%d" % [c.x, c.y, c.z]
	if _manadas.has(clave):
		return _manadas[clave]
	var M := {}
	var rng := RandomNumberGenerator.new()
	rng.seed = CARAVANAS.hash32(planet_id + "|manada|" + clave)
	if rng.randf() < PROB:
		var centro := _centro(c)
		for intento in INTENTOS:
			var lado := CELDA * 0.32
			var q := _mueve_dir(centro, rng.randf_range(-lado, lado), rng.randf_range(-lado, lado))
			if _vale(q):
				M = {"clave": clave, "casa": q, "semilla": rng.randi(), "lista": false}
				break
	_manadas[clave] = M
	return M


## El lazo de paradas y el horario, solo cuando la manada va a verse (cuesta unas decenas de muestras).
func _prepara(M: Dictionary) -> void:
	if bool(M["lista"]):
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = int(M["semilla"])
	var casa: Vector3 = M["casa"]
	var paradas: Array = [casa]
	var tries := 0
	while paradas.size() < PARADAS and tries < 40:
		tries += 1
		var ang := rng.randf() * TAU
		var r := rng.randf_range(250.0, QUERENCIA)
		var q := _mueve_dir(casa, cos(ang) * r, sin(ang) * r)
		var prev: Vector3 = paradas[-1]
		if (q - prev).length() * planet_radius < 180.0:
			continue
		if _vale(q, false) and _tramo_vale(prev, q):
			paradas.append(q)
	# cerrar el lazo: si el último no vuelve a casa limpio, se queda en ida y vuelta
	if paradas.size() > 1 and not _tramo_vale(paradas[-1], casa):
		var vuelta := paradas.duplicate()
		vuelta.reverse()
		paradas += vuelta.slice(1, vuelta.size() - 1)
	var tramos: Array = []      # [{tipo: "pasto"/"anda", t0, dur, a, b}]
	var t := 0.0
	for k in paradas.size():
		var a: Vector3 = paradas[k]
		var b: Vector3 = paradas[(k + 1) % paradas.size()]
		var quieto := rng.randf_range(70.0, 260.0)
		tramos.append({"tipo": "pasto", "t0": t, "dur": quieto, "a": a, "b": a})
		t += quieto
		if paradas.size() > 1:
			var largo := a.angle_to(b) * planet_radius
			var dur := largo / VEL_MANADA
			tramos.append({"tipo": "anda", "t0": t, "dur": dur, "a": a, "b": b})
			t += dur
	M["tramos"] = tramos
	M["periodo"] = maxf(t, 1.0)
	M["fase"] = rng.randf() * t
	M["tinte"] = _tinte(casa)
	# miembros: tamaño, hueco en la fila, sitio de pasto, rumbo al pastar
	var n := rng.randi_range(4, 10)
	var miembros: Array = []
	for i in n:
		var cria := i > 1 and rng.randf() < 0.18
		var fila_lado := 0.0 if i == 0 else rng.randf_range(-11.0, 11.0)
		var fila_atras := 0.0 if i == 0 else -rng.randf_range(7.0, 34.0)
		if cria:   # las crías, pegadas a un adulto
			fila_lado *= 0.5
		var pa := rng.randf() * TAU
		var pr := sqrt(rng.randf()) * 32.0
		miembros.append({
			"escala": rng.randf_range(0.55, 0.65) if cria else rng.randf_range(0.88, 1.08),
			"fila": Vector2(fila_lado, fila_atras),
			"pasto": Vector2(cos(pa) * pr, sin(pa) * pr),
			"rumbo_pasto": rng.randf() * TAU,
			"semilla": rng.randi(),
			"echa": rng.randf() < 0.3,
		})
	M["miembros"] = miembros
	M["lista"] = true


## Dónde está la manada en el instante t: {d, rumbo, anda, tramo, dentro}.
func _estado(M: Dictionary, t: float) -> Dictionary:
	var tramos: Array = M["tramos"]
	var tt := fmod(t + float(M["fase"]), float(M["periodo"]))
	var lo := 0
	var hi := tramos.size() - 1
	while lo < hi:
		var m := (lo + hi + 1) >> 1
		if float(tramos[m]["t0"]) <= tt:
			lo = m
		else:
			hi = m - 1
	var T: Dictionary = tramos[lo]
	var dentro := tt - float(T["t0"])
	var a: Vector3 = T["a"]
	var b: Vector3 = T["b"]
	var d := a
	var rumbo := Vector3.ZERO
	if T["tipo"] == "anda":
		var k := clampf(dentro / float(T["dur"]), 0.0, 1.0)
		d = a.slerp(b, k).normalized()
		rumbo = (b - a)
	else:
		# parado: el rumbo es el de llegada (o el de salida si no hubo)
		var prev: Dictionary = tramos[(lo - 1 + tramos.size()) % tramos.size()]
		rumbo = (prev["b"] as Vector3) - (prev["a"] as Vector3)
		if rumbo.length() < 1e-9:
			var sig: Dictionary = tramos[(lo + 1) % tramos.size()]
			rumbo = (sig["b"] as Vector3) - (sig["a"] as Vector3)
	rumbo = (rumbo - d * rumbo.dot(d))
	rumbo = rumbo.normalized() if rumbo.length() > 1e-9 else _tangentes(d)[1]
	return {"d": d, "rumbo": rumbo, "anda": T["tipo"] == "anda", "tramo": lo, "dentro": dentro,
		"dur": float(T["dur"]), "tt": tt}


## Sitio deseado de un miembro (dirección) y si debería ir en fila.
func _sitio(M: Dictionary, E: Dictionary, mb: Dictionary) -> Vector3:
	var d: Vector3 = E["d"]
	var fwd: Vector3 = E["rumbo"]
	var der := fwd.cross(d).normalized()
	var fila: Vector2 = mb["fila"]
	var pasto: Vector2 = mb["pasto"]
	# de pasto a fila al arrancar, de fila a pasto al llegar (MEZCLA s)
	var k := 0.0
	if bool(E["anda"]):
		var dentro: float = E["dentro"]
		var resto: float = float(E["dur"]) - dentro
		k = smoothstep(0.0, MEZCLA, dentro) * smoothstep(0.0, MEZCLA, resto)
	var off := pasto.lerp(fila, k)
	return (d + (der * off.x + fwd * off.y) / planet_radius).normalized()


# ------------------------------------------------------------ cada fotograma

func _process(delta: float) -> void:
	if _apagado:
		return
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var cam_l := to_local(cam.global_position)
	var alt := cam_l.length() - planet_radius
	if alt > ALTURA_MAX:
		_quita_todas()
		return
	var t := CARAVANAS.ahora()
	_repaso -= delta
	if _repaso <= 0.0:
		_repaso = REPASO
		_repasa(cam_l)
	var amenazas := _amenazas(cam_l)
	for clave in _montadas.keys():
		_mueve_manada(_manadas[clave], t, delta, cam_l, amenazas)


func _repasa(cam_l: Vector3) -> void:
	var cd := cam_l.normalized()
	var vistas := {}
	var paso := CELDA * 0.5
	var radio := QUITAR + QUERENCIA + CELDA * 0.5
	var celdas := {}
	var x := -radio
	while x <= radio:
		var y := -radio
		while y <= radio:
			var c := _celda(_mueve_dir(cd, x, y))
			celdas[c] = true
			y += paso
		x += paso
	# candidatas: su lazo puede pasar cerca; las que no tienen lazo aún, de la más cercana a la más lejana
	var sin_lazo: Array = []
	var con_lazo: Array = []
	for c in celdas:
		var M := _manada(c)
		if M.is_empty():
			continue
		var dist := (M["casa"] as Vector3).angle_to(cd) * planet_radius
		if dist >= QUITAR + QUERENCIA:
			continue
		if bool(M["lista"]):
			con_lazo.append(M)
		else:
			sin_lazo.append([dist, M])
	sin_lazo.sort_custom(func(a, b): return a[0] < b[0])
	var t_lim := Time.get_ticks_msec() + PREPARA_MS
	for k in sin_lazo.size():
		if k > 0 and Time.get_ticks_msec() >= t_lim:
			break     # el resto, en el próximo repaso (empezando por las más cercanas)
		_prepara(sin_lazo[k][1])
		con_lazo.append(sin_lazo[k][1])
	# se monta según dónde ANDA la manada ahora, no según su querencia
	var t := CARAVANAS.ahora()
	for M in con_lazo:
		var clave: String = M["clave"]
		var dist: float = (_estado(M, t)["d"] as Vector3).angle_to(cd) * planet_radius
		if dist < ACTIVAR or (_montadas.has(clave) and dist < QUITAR):
			vistas[clave] = true
			if not _montadas.has(clave):
				_monta(M, t)
	for clave in _montadas.keys():
		if not vistas.has(clave):
			_desmonta(_manadas[clave])


func _monta(M: Dictionary, t := -1.0) -> void:
	var nodos: Array = []
	if t < 0.0:
		t = CARAVANAS.ahora()
	var E := _estado(M, t)
	for mb in M["miembros"]:
		var y: Node3D = YERMON.new()
		y.name = "Yermon"
		add_child(y)
		y.pon_pelaje(M["tinte"])
		y.scale = Vector3.ONE * float(mb["escala"])
		var d := _sitio(M, E, mb)
		mb["d"] = d
		mb["v"] = Vector3.ZERO
		mb["rumbo"] = float(mb["rumbo_pasto"]) if not bool(E["anda"]) else 0.0
		mb["susto"] = Vector2.ZERO
		mb["t_susto"] = 0.0
		mb["alerta"] = 0.0
		mb["h"] = _suelo(d)
		mb["sube"] = d
		mb["nodo"] = y
		y.add_to_group("yermon")
		nodos.append(y)
	M["nodos"] = nodos
	_montadas[M["clave"]] = true


func _desmonta(M: Dictionary) -> void:
	for n in M.get("nodos", []):
		if is_instance_valid(n):
			n.queue_free()
	M["nodos"] = []
	_montadas.erase(M["clave"])


func _quita_todas() -> void:
	for clave in _montadas.keys():
		_desmonta(_manadas[clave])


## Lo que asusta: la cámara a ras de suelo, el piloto a pie, el speeder y la nave posada o baja.
func _amenazas(cam_l: Vector3) -> Array:
	var out: Array = []
	if _a_ras(cam_l, 25.0):
		out.append(cam_l)
	var cosas: Array = get_tree().get_nodes_in_group("piloto_a_pie") + get_tree().get_nodes_in_group("speeder_montado")
	if nave != null and is_instance_valid(nave):
		cosas.append(nave)
	for n in cosas:
		if n is Node3D and (n as Node3D).is_visible_in_tree():
			var p := to_local((n as Node3D).global_position)
			if _a_ras(p, 30.0):
				out.append(p)
	return out


## ¿Está sobre la superficie y a menos de `alto` m del suelo? Lo que no está colocado (la cámara
## en el primer fotograma, un piloto oculto) suele quedarse en el origen, que aquí es el centro del
## planeta: con longitud 0 salía a -85 km de altura y a 0 m de cada yermón, y asustaba a todos.
func _a_ras(p: Vector3, alto: float) -> bool:
	if p.length() < planet_radius * 0.5:
		return false
	var sobre := p.length() - _suelo(p.normalized())
	return sobre > -5.0 and sobre < alto


func _mueve_manada(M: Dictionary, t: float, delta: float, cam_l: Vector3, amenazas: Array) -> void:
	var E := _estado(M, t)
	var R := planet_radius
	for i in (M["miembros"] as Array).size():
		var mb: Dictionary = M["miembros"][i]
		var y = mb["nodo"]
		if not is_instance_valid(y):
			continue
		var d: Vector3 = mb["d"]
		var pos := d * R
		var dist_cam := (pos).distance_to(cam_l)
		var tb := _tangentes(d)
		# --- susto (lo único local) ---
		for a in amenazas:
			var ad: Vector3 = (a as Vector3).normalized()
			var dist := ad.angle_to(d) * R
			if dist < SUSTO_CERCA and float(mb["t_susto"]) <= 0.0:
				# huye en el plano del suelo, lejos de la amenaza; si la tiene justo encima (una nave
				# que baja, la cámara que pasa) esa dirección no existe: sale hacia donde mira
				var lejos := (d - ad) * R
				lejos -= d * lejos.dot(d)
				var huida := Vector2(lejos.dot(tb[0]), lejos.dot(tb[1]))
				if huida.length() < 1.0:
					huida = Vector2(sin(float(mb["rumbo"])), cos(float(mb["rumbo"])))
				mb["susto"] = huida.normalized() * 90.0
				if OS.get_environment("TRAZA_MANADAS") == "1":
					print("  SUSTO manada=%s amenaza=%s alto_amenaza=%.1f dist=%.1f" % [M["clave"], amenazas.find(a),
						(a as Vector3).length() - _suelo(ad), dist])
				mb["t_susto"] = SUSTO_DURA
			elif dist < ALERTA_CERCA and float(mb["alerta"]) <= 0.0 and float(mb["t_susto"]) <= 0.0:
				mb["alerta"] = 3.0
				var hacia := (ad - d)
				hacia = (hacia - d * hacia.dot(d)).normalized()
				mb["mira"] = atan2(hacia.dot(tb[0]), hacia.dot(tb[1]))
		mb["t_susto"] = maxf(float(mb["t_susto"]) - delta, 0.0)
		mb["alerta"] = maxf(float(mb["alerta"]) - delta, 0.0)
		var susto_k := smoothstep(0.0, SUSTO_DURA, float(mb["t_susto"]))
		var susto: Vector2 = mb["susto"] * susto_k
		# --- a dónde va ---
		var meta := _sitio(M, E, mb)
		meta = (meta + (tb[0] * susto.x + tb[1] * susto.y) / R).normalized()
		var falta := (meta - d) * R
		falta -= d * falta.dot(d)
		# huyendo, al galope; rezagado (tras un susto) trota para alcanzar a la manada, que no espera
		var vmax := 7.0 if float(mb["t_susto"]) > SUSTO_DURA * 0.5 else (3.4 if falta.length() > 20.0 else (2.4 if falta.length() > 8.0 else 1.7))
		var v: Vector3 = mb["v"]
		var quiere := falta / 2.5
		if quiere.length() > vmax:
			quiere = quiere.normalized() * vmax
		if falta.length() < 0.6:
			quiere = Vector3.ZERO
		v = v.lerp(quiere, 1.0 - exp(-delta * 1.6))
		if falta.length() > 300.0:     # muy lejos (recién montada tras un salto de reloj): aparece en su sitio
			d = meta
			v = Vector3.ZERO
		else:
			d = (d + v * delta / R).normalized()
		mb["d"] = d
		mb["v"] = v
		var rapidez := v.length()
		# --- hacia dónde mira ---
		var rumbo: float = mb["rumbo"]
		var tb2 := _tangentes(d)
		var objetivo := rumbo
		if rapidez > 0.25:
			objetivo = atan2(v.dot(tb2[0]), v.dot(tb2[1]))
		elif float(mb["alerta"]) > 0.0 and mb.has("mira"):
			objetivo = float(mb["mira"])
		elif not bool(E["anda"]):
			objetivo = float(mb["rumbo_pasto"])
		var giro := wrapf(objetivo - rumbo, -PI, PI)
		var gira_sitio := rapidez < 0.25 and absf(giro) > deg_to_rad(20.0)
		var max_giro := deg_to_rad(YERMON.GIRO_SITIO if gira_sitio else 55.0) * delta
		rumbo += clampf(giro, -max_giro, max_giro)
		mb["rumbo"] = rumbo
		# --- qué animación ---
		_elige_anim(y, M, E, mb, rapidez, gira_sitio, giro, t)
		# --- en el suelo y con la pendiente ---
		var cerca := dist_cam < 350.0
		var fwd: Vector3 = (tb2[0] * sin(rumbo) + tb2[1] * cos(rumbo)).normalized()
		# el suelo se mide a ratos (cada medida son 1 o 5 consultas al relieve); entre medida y
		# medida la altura y la inclinación se acercan con suavidad a lo último medido
		mb["t_suelo"] = float(mb.get("t_suelo", 0.0)) - delta
		if float(mb["t_suelo"]) <= 0.0:
			# al galope (7 m/s) cada 0,15 s eran 1 m sin medir: flotaba en las laderas
			mb["t_suelo"] = clampf(0.3 / maxf(rapidez, 0.5), 0.04, 0.15) if cerca else 0.5
			mb["h_obj"] = _suelo(d)
			var n := d
			if cerca:
				var largo := 2.6 * float(mb["escala"])
				var der := fwd.cross(d).normalized()
				var hf := _suelo((d + fwd * (largo / R)).normalized())
				var hb := _suelo((d - fwd * (largo / R)).normalized())
				var hd := _suelo((d + der * (1.0 / R)).normalized())
				var hi := _suelo((d - der * (1.0 / R)).normalized())
				n = (d + fwd * ((hb - hf) / (2.0 * largo)) * 0.8 + der * ((hi - hd) / 2.0) * 0.5).normalized()
			mb["n_obj"] = n
		var h_obj: float = mb["h_obj"]
		mb["h"] = h_obj if absf(float(mb["h"]) - h_obj) > 5.0 else lerpf(float(mb["h"]), h_obj, 1.0 - exp(-delta * 14.0))
		var n_obj: Vector3 = mb["n_obj"]
		var up: Vector3 = (mb["sube"] as Vector3).lerp(n_obj, 1.0 - exp(-delta * 5.0)).normalized()
		mb["sube"] = up
		var z := -(fwd - up * fwd.dot(up)).normalized()
		var x := up.cross(z).normalized()
		var bas := Basis(x, up, x.cross(up))
		y.transform = Transform3D(bas.scaled(Vector3.ONE * float(mb["escala"])), d * float(mb["h"]))
		# de lejos se anima a saltos
		y.ritmo_lejos(1 if dist_cam < 250.0 else (2 if dist_cam < 700.0 else 4))


func _elige_anim(y, M: Dictionary, E: Dictionary, mb: Dictionary, rapidez: float, gira_sitio: bool,
		giro: float, t: float) -> void:
	if y.queda() > 0.15 and y.anim in ["tumbarse", "levantarse"]:
		return
	# sacudirse, bramar o mirar se hacen parado: si echa a andar, se cortan (si no, patina sacudiéndose)
	if y.queda() > 0.15 and y.anim in ["alerta", "sacudirse", "bramido"] and rapidez <= 0.6:
		return
	if rapidez > 4.6:
		y.anima("galope", rapidez)
	elif rapidez > 2.1:
		y.anima("trotar", rapidez)
	elif rapidez > 0.25:
		y.anima("caminar", rapidez)
	elif gira_sitio:
		y.anima("girar_izq" if giro > 0.0 else "girar_der")
	elif float(mb["alerta"]) > 2.6 and y.anim != "alerta":
		y.anima("alerta", 1.0, 0.3)
	elif float(mb["alerta"]) > 0.0:
		pass
	else:
		_reposo(y, E, mb, t)


## Qué hace parado, del reloj: así todos los clientes ven al mismo pastando o echado.
func _reposo(y, E: Dictionary, mb: Dictionary, t: float) -> void:
	var dentro: float = E["dentro"]
	var dur: float = E["dur"]
	if not bool(E["anda"]) and bool(mb["echa"]) and dur > 150.0:
		var a := 30.0 + float(int(mb["semilla"]) % 20)
		var b := dur - 26.0
		if dentro >= a and dentro < b:
			if dentro < a + 3.4:
				y.anima("tumbarse", 1.0, 0.4, dentro - a)
			elif dentro >= b - 3.2:
				y.anima("levantarse", 1.0, 0.3, dentro - (b - 3.2))
			else:
				y.anima("tumbado", 1.0, 0.3)
			return
	var bloque := floori((t + float(int(mb["semilla"]) % 997)) / 22.0)
	var r := float(CARAVANAS.hash32("%d|%d" % [int(mb["semilla"]), bloque]) % 1000) / 1000.0
	var nombre := "pastar"
	if r > 0.95:
		nombre = "sacudirse"
	elif r > 0.80:
		nombre = "reposo_mirar"
	elif r > 0.55:
		nombre = "reposo"
	if nombre == "sacudirse" and y.anim == "sacudirse" and y.queda() <= 0.15:
		nombre = "reposo"
	y.anima(nombre)


## Para los bancos: [{pos (global), anim, manada}] de los yermones montados.
func montados() -> Array:
	var out: Array = []
	for clave in _montadas.keys():
		for mb in _manadas[clave]["miembros"]:
			var y = mb.get("nodo")
			if is_instance_valid(y):
				out.append({"pos": (y as Node3D).global_position, "anim": y.anim, "manada": clave})
	return out
