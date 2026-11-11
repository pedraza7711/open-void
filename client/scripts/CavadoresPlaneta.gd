extends Node3D
## CAVADORES DE DUNAS (27/10/2026). Gusanos acorazados de 7 m que nadan bajo la arena en los planetas
## áridos y de cañones, en grupos de 2 a 5 alrededor de un nido. Molestan pero no matan.
##
## Dónde están es determinista, como las manadas (ManadasPlaneta.gd). Hay dos clases de nido:
##   - NIDOS DE YACIMIENTO: sobre los cristales de cada yacimiento de tierra (los afloramientos de
##     server/prospeccion.js, que se recogen con el speeder). Cada guardián se entierra junto a un
##     cristal que caiga en arena. Para recoger hay que pararse... y eso es lo que los despierta.
##   - NIDOS AL AZAR: la esfera se parte en CELDAS y cada celda tiene o no tiene nido según un hash
##     del planeta y la celda. No guardan nada: dan vida al desierto.
## El sitio tiene que ser arena del desierto (no roca, ni agua, ni cuesta); los nidos al azar,
## además, lejos de los pueblos y las bases.
##
## Lo que hacen es local, como el susto de las manadas. Cada cavador:
##   acecha  enterrado en su sitio (asoman la quilla y los snorkels).
##   acude   a la VIBRACIÓN: el speeder (a menos de SIENTE_SPEEDER), el piloto a pie o la nave
##           posada. Nada hacia ella y, cuando la tiene a tiro delante, sale.
##   sale    rompe la arena y se alza en arco (root motion: el cuerpo desliza por su camino).
##   alzado  mira y se gira despacio hacia el objetivo; si lo tiene al alcance de la pala, golpe.
##   golpe   embiste: si la pala da al speeder, lo empuja y lo deja aturdido un momento.
##   zambulle se mete por otro agujero y vuelve a su sitio nadando.
##   huye    si le disparan (cualquier tiro que pase cerca, ArmaMano.rayo) se encoge, se zambulle y
##           escapa con todo el grupo; luego vuelve y tarda en volver a acudir.
## Como mucho ATACAN_MAX van a la vez a por algo; el resto sigue acechando.
##
## SIN_CAVADORES=1 no monta nada.

const CAVADOR := preload("res://scripts/Cavador.gd")
const AMBIENTE := preload("res://scripts/AmbientePlaneta.gd")
const CARAVANAS := preload("res://scripts/CaravanasPlaneta.gd")

const CELDA := 3000.0
const PROB := 0.55
const ACTIVAR := 900.0
const QUITAR := 1100.0
const ALTURA_MAX := 1500.0
const REPASO := 1.0
const VEDA := 350.0               # m de pueblos, ciudades y bases
const SIENTE_SPEEDER := 140.0
const SIENTE_PIE := 35.0
const SIENTE_NAVE := 200.0
const CORREA := 170.0             # m: más lejos de su nido no persigue
const ATACAN_MAX := 2
const NADO := 3.2
const NADO_RAPIDO := 7.0
const GIRO := 60.0                # °/s nadando
const GIRO_ALZADO := 20.0         # °/s alzado (pivota en el agujero)
## A qué distancia por delante tiene que estar el objetivo para salir: la pala alcanza ~9,5 m por
## delante del sitio donde empieza a salir (4,9 m que avanza al salir + Cavador.PUNTO_GOLPE).
const SALE_DESDE := 8.0
const SALE_HASTA := 10.5
const SALE_ANGULO := 12.0
const ALZADO_MAX := 7.5           # s alzado antes de volver a la arena
const GOLPES_MAX := 2
const ALCANCE_GOLPE := 3.0        # m de la pala al speeder
const EMPUJE_GOLPE := 11.0        # m/s
const SUBE_GOLPE := 5.0
const ATURDE := 1.6               # s
const TIRO_CERCA := 4.5           # m: un tiro que pasa así de cerca lo asusta
const HUYE_DURA := 12.0
const ESCARMIENTO := 45.0         # s sin acudir tras un susto
const CONTAGIO := 150.0           # m: un susto espanta a los del grupo que estén así de cerca
const GUARDIANES_MAX := 5         # por yacimiento

var planet_id := ""
var planet_radius := 70000.0
var terrain_seed := 0.0
var sea_level := 0.0
var linea_nieve := 0.70
var surface: Node = null
var nave: Node3D = null
var vedas: PackedVector3Array = PackedVector3Array()
## Bancos: lo que ha pasado (salidas, golpes que dieron, huidas).
var cuenta := {"sale": 0, "golpe": 0, "acierta": 0, "huye": 0}

var _apagado := OS.get_environment("SIN_CAVADORES") == "1"
var _n_celdas := 1
var _grupos := {}
var _montados := {}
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
	add_to_group("cavadores_planeta")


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


# ------------------------------------------------------------ geometría en la esfera

func _tangentes(d: Vector3) -> Array:
	var eje := Vector3.UP if absf(d.y) < 0.9 else Vector3.RIGHT
	var t := eje.cross(d).normalized()
	return [t, d.cross(t)]


func _mueve_dir(d: Vector3, este: float, norte: float) -> Vector3:
	var tb := _tangentes(d)
	return (d + (tb[0] * este + tb[1] * norte) / planet_radius).normalized()


func _fwd(d: Vector3, rumbo: float) -> Vector3:
	var tb := _tangentes(d)
	return (tb[0] * sin(rumbo) + tb[1] * cos(rumbo)).normalized()


func _rumbo_de(d: Vector3, v: Vector3) -> float:
	var tb := _tangentes(d)
	return atan2(v.dot(tb[0]), v.dot(tb[1]))


func _suelo(d: Vector3) -> float:
	if surface != null and is_instance_valid(surface) and surface.has_method("altura_vista"):
		var r: float = surface.altura_vista(d)
		if r > 0.0:
			return r
	return PlanetTerrain.surface_radius(d, planet_radius, terrain_seed, -1e9)


## ¿Arena donde cavar? Desierto, sin agua ni roca pelada ni cuesta, y lejos de los asentamientos.
func _vale(d: Vector3, mira_veda := true) -> bool:
	var b: Dictionary = AMBIENTE.clasifica(d, terrain_seed, sea_level, planet_radius, linea_nieve)
	if float(b["agua"]) > 0.02 or float(b["roca"]) > 0.5 or float(b["desierto"]) < 0.35:
		return false
	var tb := _tangentes(d)
	var h0 := PlanetTerrain.surface_radius(d, planet_radius, terrain_seed, -1e9)
	var h1 := PlanetTerrain.surface_radius((d + tb[0] * (30.0 / planet_radius)).normalized(), planet_radius, terrain_seed, -1e9)
	var h2 := PlanetTerrain.surface_radius((d + tb[1] * (30.0 / planet_radius)).normalized(), planet_radius, terrain_seed, -1e9)
	if maxf(absf(h1 - h0), absf(h2 - h0)) / 30.0 > 0.25:
		return false
	if mira_veda:
		var cos_v := cos(VEDA / planet_radius)
		for v in vedas:
			if v.dot(d) > cos_v:
				return false
	return true


# ------------------------------------------------------------ el grupo (todo de la semilla)

func _grupo(c: Vector3i) -> Dictionary:
	var clave := "%d:%d:%d" % [c.x, c.y, c.z]
	if _grupos.has(clave):
		return _grupos[clave]
	var G := {}
	var rng := RandomNumberGenerator.new()
	rng.seed = CARAVANAS.hash32(planet_id + "|cavador|" + clave)
	if rng.randf() < PROB:
		var centro := _centro(c)
		for intento in 5:
			var lado := CELDA * 0.35
			var q := _mueve_dir(centro, rng.randf_range(-lado, lado), rng.randf_range(-lado, lado))
			if _vale(q):
				G = {"clave": clave, "nido": q, "semilla": rng.randi(), "lista": false}
				break
	_grupos[clave] = G
	return G


## Un grupo puesto a mano (bancos): en la dirección d, con n miembros.
func grupo_en(d: Vector3, n := 3) -> Dictionary:
	var G := {"clave": "banco", "nido": d.normalized(), "semilla": 12345, "lista": false, "n": n}
	_grupos["banco"] = G
	_prepara(G)
	_monta(G)
	return G


## Los nidos de yacimiento del planeta (de los yacimientos que manda el servidor). Cada guardián,
## a unos metros de un cristal que caiga en arena; si no cae ninguno, ese yacimiento no tiene nido.
func _grupos_yacimiento() -> Array:
	var red := get_node_or_null("/root/NetworkManager")
	if red == null or not red.has_method("get_deposits_for_planet"):
		return []
	var out: Array = []
	for dep in red.get_deposits_for_planet(planet_id):
		if not (dep is Dictionary) or bool(dep.get("marino", false)):
			continue
		var clave := "y:" + str(dep.get("id", ""))
		if not _grupos.has(clave):
			_grupos[clave] = grupo_de_yacimiento(dep)
		if not (_grupos[clave] as Dictionary).is_empty():
			out.append(_grupos[clave])
	return out


## Se calcula una vez por yacimiento: aunque luego recojan un cristal, su guardián sigue ahí.
func grupo_de_yacimiento(dep: Dictionary) -> Dictionary:
	var centro := Vector3(float(dep.get("nx", 0.0)), float(dep.get("ny", 1.0)), float(dep.get("nz", 0.0))).normalized()
	var rng := RandomNumberGenerator.new()
	rng.seed = CARAVANAS.hash32(planet_id + "|yac|" + str(dep.get("id", "")))
	var afl: Array = (dep.get("afloramientos", []) as Array).duplicate()
	afl.sort_custom(func(a, b): return int(a["i"]) < int(b["i"]))
	var miembros: Array = []
	var radio := 0.0
	for a in afl:
		if miembros.size() >= GUARDIANES_MAX:
			break
		var n := Vector3(float(a["nx"]), float(a["ny"]), float(a["nz"])).normalized()
		if not _vale(n, false):
			continue
		var ang := rng.randf() * TAU
		var r := rng.randf_range(5.0, 9.0)
		var q := _mueve_dir(n, cos(ang) * r, sin(ang) * r)
		if not _vale(q, false):
			continue
		miembros.append({"casa": q, "rumbo_casa": rng.randf() * TAU, "semilla": rng.randi(), "cristal": n})
		radio = maxf(radio, q.angle_to(centro) * planet_radius)
	if miembros.is_empty():
		return {}
	return {"clave": "y:" + str(dep.get("id", "")), "nido": centro, "semilla": rng.randi(), "lista": true,
		"miembros": miembros, "radio": radio, "yacimiento": str(dep.get("id", ""))}


func _prepara(G: Dictionary) -> void:
	if bool(G["lista"]):
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = int(G["semilla"])
	var n: int = int(G.get("n", rng.randi_range(2, 5)))
	var miembros: Array = []
	var tries := 0
	while miembros.size() < n and tries < 40:
		tries += 1
		var ang := rng.randf() * TAU
		var r := rng.randf_range(4.0, 28.0) if miembros.size() > 0 else 0.0
		var q := _mueve_dir(G["nido"], cos(ang) * r, sin(ang) * r)
		var lejos := true
		for m in miembros:
			if (m["casa"] as Vector3).angle_to(q) * planet_radius < 9.0:
				lejos = false
		if lejos and (G["clave"] == "banco" or _vale(q, false)):
			miembros.append({"casa": q, "rumbo_casa": rng.randf() * TAU, "semilla": rng.randi()})
	G["miembros"] = miembros
	G["lista"] = true


# ------------------------------------------------------------ cada fotograma

func _process(delta: float) -> void:
	if _apagado:
		return
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var cam_l := to_local(cam.global_position)
	if cam_l.length() - planet_radius > ALTURA_MAX:
		_quita_todos()
		return
	_repaso -= delta
	if _repaso <= 0.0:
		_repaso = REPASO
		_repasa(cam_l)
	paso(delta, cam_l, _fuentes())


## Un paso de todos los grupos montados (el banco sin ventana lo llama a mano).
func paso(delta: float, cam_l: Vector3, fuentes: Array) -> void:
	for clave in _montados.keys():
		_mueve_grupo(_grupos[clave], delta, cam_l, fuentes)


func _repasa(cam_l: Vector3) -> void:
	var cd := cam_l.normalized()
	var vistos := {}
	var paso_c := CELDA * 0.5
	var radio := ACTIVAR + CELDA * 0.5
	var celdas := {}
	var x := -radio
	while x <= radio:
		var y := -radio
		while y <= radio:
			celdas[_celda(_mueve_dir(cd, x, y))] = true
			y += paso_c
		x += paso_c
	for c in celdas:
		var G := _grupo(c)
		if G.is_empty():
			continue
		var dist := (G["nido"] as Vector3).angle_to(cd) * planet_radius
		var clave: String = G["clave"]
		if dist < ACTIVAR or (_montados.has(clave) and dist < QUITAR):
			_prepara(G)
			vistos[clave] = true
			if not _montados.has(clave):
				_monta(G)
	for G in _grupos_yacimiento():
		var dist := (G["nido"] as Vector3).angle_to(cd) * planet_radius
		var clave: String = G["clave"]
		var radio_g := float(G.get("radio", 0.0))
		if dist < ACTIVAR + radio_g or (_montados.has(clave) and dist < QUITAR + radio_g):
			vistos[clave] = true
			if not _montados.has(clave):
				_monta(G)
	if _montados.has("banco"):
		vistos["banco"] = true
	for clave in _montados.keys():
		if not vistos.has(clave):
			_desmonta(_grupos[clave])


func _monta(G: Dictionary) -> void:
	for mb in G["miembros"]:
		var c: Node3D = CAVADOR.new()
		c.name = "Cavador"
		add_child(c)
		c.guarda = G.has("yacimiento")
		mb["nodo"] = c
		mb["d"] = mb["casa"]
		mb["rumbo"] = mb["rumbo_casa"]
		mb["h"] = _suelo(mb["casa"])
		mb["t_suelo"] = 0.0
		mb["estado"] = "acecha"
		mb["t"] = 0.0
		mb["golpes"] = 0
		mb["golpeo"] = false
		mb["huir"] = false
		mb["escarmiento"] = 0.0
		mb["blanco"] = null
		c.add_to_group("cavador")
		_coloca(mb, 0.0)
	_montados[G["clave"]] = true


func _desmonta(G: Dictionary) -> void:
	for mb in G.get("miembros", []):
		var n = mb.get("nodo")
		if n != null and is_instance_valid(n):
			n.queue_free()
		mb.erase("nodo")
	_montados.erase(G["clave"])


func _quita_todos() -> void:
	for clave in _montados.keys():
		_desmonta(_grupos[clave])


## Lo que vibra: [{p (local), tipo, nodo}]. El speeder montado, el piloto a pie y la nave posada o a
## ras. Lo que no está colocado (en el origen, que aquí es el centro del planeta) no cuenta.
func _fuentes() -> Array:
	var out: Array = []
	for n in get_tree().get_nodes_in_group("speeder_montado"):
		_anade(out, n, "speeder")
	for n in get_tree().get_nodes_in_group("piloto_a_pie"):
		_anade(out, n, "pie")
	# El modo director (escenario "presencia"): alguien a pie donde esta la camara.
	for n in get_tree().get_nodes_in_group("director_presencia"):
		_anade(out, n, "pie")
	if nave != null and is_instance_valid(nave):
		var p := to_local(nave.global_position)
		if p.length() > planet_radius * 0.5 and p.length() - _suelo(p.normalized()) < 30.0:
			out.append({"p": p, "tipo": "nave", "nodo": nave})
	return out


func _anade(out: Array, n: Node, tipo: String) -> void:
	if n is Node3D and (n as Node3D).is_visible_in_tree():
		var p := to_local((n as Node3D).global_position)
		if p.length() > planet_radius * 0.5:
			out.append({"p": p, "tipo": tipo, "nodo": n})


func _siente(tipo: String) -> float:
	match tipo:
		"speeder": return SIENTE_SPEEDER
		"pie": return SIENTE_PIE
		_: return SIENTE_NAVE


func _atacando(G: Dictionary) -> int:
	var n := 0
	for mb in G["miembros"]:
		if not str(mb.get("estado", "")) in ["acecha", "vuelve", "huye"]:
			n += 1
	return n


func _mueve_grupo(G: Dictionary, delta: float, cam_l: Vector3, fuentes: Array) -> void:
	for mb in G["miembros"]:
		if not mb.has("nodo") or not is_instance_valid(mb["nodo"]):
			continue
		var c = mb["nodo"]
		var dist_cam := (mb["d"] as Vector3 * float(mb["h"])).distance_to(cam_l)
		var lejos := dist_cam > CAVADOR.VER
		c.visible = not lejos
		if lejos and mb["estado"] == "acecha":
			c.process_mode = Node.PROCESS_MODE_DISABLED
			continue
		c.process_mode = Node.PROCESS_MODE_INHERIT
		mb["escarmiento"] = maxf(float(mb["escarmiento"]) - delta, 0.0)
		mb["t"] = float(mb["t"]) + delta
		_piensa(G, mb, c, delta, fuentes)
		_coloca(mb, delta)


func _blanco_mas_cerca(mb: Dictionary, fuentes: Array) -> Dictionary:
	var mejor := {}
	var md := INF
	for f in fuentes:
		var dist := (f["p"] as Vector3).normalized().angle_to(mb["d"]) * planet_radius
		if dist < _siente(str(f["tipo"])) and dist < md:
			md = dist
			mejor = f
	return mejor


## Del cavador al objetivo en el plano del suelo: [distancia, ángulo respecto al morro (rad), altura].
func _hacia(mb: Dictionary, p: Vector3) -> Array:
	var d: Vector3 = mb["d"]
	var pos := d * float(mb["h"])
	var v := p - pos
	var alto := v.dot(d)
	v -= d * alto
	var fwd := _fwd(d, float(mb["rumbo"]))
	var ang := fwd.signed_angle_to(v, d) if v.length() > 1e-3 else 0.0
	return [v.length(), -ang, alto, v]


func _cambia(mb: Dictionary, estado: String) -> void:
	mb["estado"] = estado
	mb["t"] = 0.0
	var c = mb.get("nodo")
	if c != null and is_instance_valid(c):
		c.estado = estado
	if estado in ["sale", "golpe", "huye"]:
		cuenta[estado] = int(cuenta[estado]) + 1


func _piensa(G: Dictionary, mb: Dictionary, c, delta: float, fuentes: Array) -> void:
	var estado: String = mb["estado"]
	# el objetivo de esta vuelta (se refresca: el speeder se mueve)
	var b = mb["blanco"]
	var blanco := {}
	if b != null and b is Dictionary and is_instance_valid((b as Dictionary).get("nodo")):
		for f in fuentes:
			if f["nodo"] == b["nodo"]:
				blanco = f
	match estado:
		"acecha":
			c.anima("acechar")
			_gira_hacia(mb, float(mb["rumbo_casa"]), 15.0, delta)
			if float(mb["escarmiento"]) <= 0.0 and _atacando(G) < ATACAN_MAX:
				var f := _blanco_mas_cerca(mb, fuentes)
				if not f.is_empty():
					mb["blanco"] = f
					_cambia(mb, "acude")
		"acude":
			if blanco.is_empty() or (mb["d"] as Vector3).angle_to(mb["casa"]) * planet_radius > CORREA:
				mb["blanco"] = null
				_cambia(mb, "vuelve")
				return
			var h := _hacia(mb, blanco["p"])
			var dist: float = h[0]
			var ang := rad_to_deg(float(h[1]))
			if dist > _siente(str(blanco["tipo"])) * 1.4:
				mb["blanco"] = null
				_cambia(mb, "vuelve")
				return
			if dist >= SALE_DESDE and dist <= SALE_HASTA and absf(ang) < SALE_ANGULO:
				mb["golpes"] = 0
				_cambia(mb, "sale")
				c.anima("salir", 1.0, 0.25)
				return
			# demasiado cerca para salir delante: se aleja un poco y da la vuelta
			var quiere := _rumbo_de(mb["d"], h[3])
			if dist < SALE_DESDE:
				quiere += PI
			# lejos, a toda prisa; cerca, despacio para no pasarse de la ventana de salida
			var v := NADO_RAPIDO if dist > 30.0 else NADO
			_gira_hacia(mb, quiere, GIRO, delta)
			_nada(mb, v, delta)
			c.anima("nadar_rapido" if v > 5.0 else "nadar", v)
		"vuelve":
			var h := _hacia(mb, (mb["casa"] as Vector3) * float(mb["h"]))
			if float(h[0]) < 1.5:
				_cambia(mb, "acecha")
				return
			_gira_hacia(mb, _rumbo_de(mb["d"], h[3]), GIRO, delta)
			_nada(mb, NADO if float(h[0]) > 6.0 else 1.6, delta)
			c.anima("nadar", NADO)
		"huye":
			var lejos: Vector3 = mb.get("huye_de", Vector3.ZERO)
			var h := _hacia(mb, lejos)
			_gira_hacia(mb, _rumbo_de(mb["d"], h[3]) + PI, GIRO * 1.5, delta)
			_nada(mb, NADO_RAPIDO, delta)
			c.anima("nadar_rapido", NADO_RAPIDO)
			if float(mb["t"]) > HUYE_DURA:
				_cambia(mb, "vuelve")
		"sale", "zambulle":
			if float(mb["t"]) <= delta * 1.5:
				mb["sale_desde"] = mb["d"]
			_avanza(mb, c)
			if OS.get_environment("TRAZA_CAVADORES") == "1" and c.queda() <= 0.02:
				print("  %s: el nodo avanzó %.2f m" % [estado, (mb["sale_desde"] as Vector3).angle_to(mb["d"]) * planet_radius])
			if c.queda() <= 0.02 and float(mb["t"]) > 0.3:
				if estado == "sale":
					_cambia(mb, "respingo" if bool(mb["huir"]) else "alzado")
					c.anima("respingo" if bool(mb["huir"]) else "alzado", 1.0, 0.2)
				else:
					mb["t_suelo"] = 0.0
					_cambia(mb, "huye" if bool(mb["huir"]) else "vuelve")
					mb["huir"] = false
		"alzado":
			c.anima("alzado")
			if not blanco.is_empty():
				var h := _hacia(mb, blanco["p"])
				_gira_hacia(mb, _rumbo_de(mb["d"], h[3]), GIRO_ALZADO, delta)
				var pg: Vector3 = to_local(c.punto_golpe())
				var cerca := (blanco["p"] as Vector3).distance_to(pg) < 5.5
				if cerca and int(mb["golpes"]) < GOLPES_MAX and float(mb["t"]) > 0.6:
					mb["golpeo"] = false
					_cambia(mb, "golpe")
					c.anima("golpe", 1.0, 0.15)
					return
				if float(h[0]) > 25.0:
					_zambulle(mb, c)
					return
			if float(mb["t"]) > ALZADO_MAX or int(mb["golpes"]) >= GOLPES_MAX:
				_zambulle(mb, c)
		"golpe":
			if not bool(mb["golpeo"]) and c.en() >= CAVADOR.T_GOLPE:
				mb["golpeo"] = true
				mb["golpes"] = int(mb["golpes"]) + 1
				if not blanco.is_empty():
					_embiste(mb, c, blanco)
			if c.queda() <= 0.02 and float(mb["t"]) > 0.3:
				_cambia(mb, "alzado")
				c.anima("alzado", 1.0, 0.2)
		"respingo":
			if c.queda() <= 0.02 and float(mb["t"]) > 0.3:
				_zambulle(mb, c)


func _zambulle(mb: Dictionary, c) -> void:
	_cambia(mb, "zambulle")
	c.anima("zambullirse", 1.0, 0.2)


func _embiste(mb: Dictionary, c, blanco: Dictionary) -> void:
	var pg: Vector3 = to_local(c.punto_golpe())
	var p: Vector3 = blanco["p"]
	if OS.get_environment("TRAZA_CAVADORES") == "1":
		var h := _hacia(mb, p)
		print("  GOLPE pala->blanco %.2f m | blanco a %.2f m del nodo, %.1f° del morro, %.2f m de alto | nodo %.2f m sobre el suelo"
			% [p.distance_to(pg), h[0], rad_to_deg(float(h[1])), h[2], c.position.length() - _suelo(c.position.normalized())])
	if p.distance_to(pg) > ALCANCE_GOLPE:
		return
	cuenta["acierta"] = int(cuenta["acierta"]) + 1
	var n = blanco["nodo"]
	if n != null and is_instance_valid(n) and n.has_method("golpe_externo"):
		var d: Vector3 = mb["d"]
		var fwd := _fwd(d, float(mb["rumbo"]))
		var lado := (p - pg)
		lado -= d * lado.dot(d)
		var dir := (fwd * 0.6 + (lado.normalized() if lado.length() > 0.1 else fwd) * 0.8).normalized()
		var imp_local := dir * EMPUJE_GOLPE + d * SUBE_GOLPE
		n.golpe_externo(global_basis * imp_local, ATURDE)


func _nada(mb: Dictionary, v: float, delta: float) -> void:
	var d: Vector3 = mb["d"]
	var fwd := _fwd(d, float(mb["rumbo"]))
	var d2 := (d + fwd * (v * delta / planet_radius)).normalized()
	mb["rumbo"] = _rumbo_de(d2, fwd)
	mb["d"] = d2


## Root motion de la toma (salir, zambullirse): el nodo avanza lo que diga la animación.
func _avanza(mb: Dictionary, c) -> void:
	var av: Vector3 = global_basis.inverse() * c.avance()
	if av.length() < 1e-6:
		return
	var d: Vector3 = mb["d"]
	var fwd := _fwd(d, float(mb["rumbo"]))
	var p := d * float(mb["h"]) + av
	var d2 := p.normalized()
	mb["rumbo"] = _rumbo_de(d2, fwd)
	mb["d"] = d2


func _gira_hacia(mb: Dictionary, objetivo: float, grados_s: float, delta: float) -> void:
	var r: float = mb["rumbo"]
	var g := wrapf(objetivo - r, -PI, PI)
	var m := deg_to_rad(grados_s) * delta
	mb["rumbo"] = r + clampf(g, -m, m)


func _coloca(mb: Dictionary, delta: float) -> void:
	var c = mb["nodo"]
	var d: Vector3 = mb["d"]
	# en la brecha la altura se queda la del agujero: si siguiera las dunas, el arco subiría y
	# bajaría con el relieve que pasa por debajo
	if not str(mb["estado"]) in ["sale", "alzado", "golpe", "respingo", "zambulle"]:
		mb["t_suelo"] = float(mb["t_suelo"]) - delta
		if float(mb["t_suelo"]) <= 0.0:
			# nadando a 7 m/s por las dunas hay que medir a menudo; quieto, de vez en cuando
			mb["t_suelo"] = 0.5 if str(mb["estado"]) == "acecha" else 0.05
			var h_obj := _suelo(d)
			mb["h"] = h_obj if absf(float(mb["h"]) - h_obj) > 3.0 else lerpf(float(mb["h"]), h_obj, 0.8)
	var up := d
	var fwd := _fwd(d, float(mb["rumbo"]))
	var z := -fwd
	var x := up.cross(z).normalized()
	c.transform = Transform3D(Basis(x, up, x.cross(up)), d * float(mb["h"]))


# ------------------------------------------------------------ disparos

## Un tiro de alguien (ArmaMano.rayo, en global): si pasa cerca de un cavador, huye con su grupo.
func tiro(a: Vector3, b: Vector3) -> void:
	var la := to_local(a)
	var lb := to_local(b)
	for clave in _montados.keys():
		var G: Dictionary = _grupos[clave]
		var tocado: Array = []
		for mb in G["miembros"]:
			if not mb.has("nodo"):
				continue
			var d: Vector3 = mb["d"]
			var base := d * float(mb["h"])
			var fuera := str(mb["estado"]) in ["sale", "alzado", "golpe"]
			var centro := base + d * (1.6 if fuera else 0.3) + _fwd(d, float(mb["rumbo"])) * (3.0 if fuera else 0.0)
			if Geometry3D.get_closest_point_to_segment(centro, la, lb).distance_to(centro) < TIRO_CERCA + (1.5 if fuera else 0.0):
				tocado.append(mb["d"])
		if tocado.is_empty():
			continue
		# se espantan los del grupo que estén cerca (un yacimiento abarca hasta 1,5 km)
		for mb in G["miembros"]:
			if not mb.has("nodo"):
				continue
			for t in tocado:
				if (mb["d"] as Vector3).angle_to(t) * planet_radius < CONTAGIO:
					_asusta(mb, la)
					break


func _asusta(mb: Dictionary, de: Vector3) -> void:
	if not mb.has("nodo"):
		return
	mb["huye_de"] = de
	mb["escarmiento"] = ESCARMIENTO
	mb["blanco"] = null
	var c = mb["nodo"]
	match str(mb["estado"]):
		"acecha", "acude", "vuelve":
			_cambia(mb, "huye")
		"alzado", "golpe":
			mb["huir"] = true
			_cambia(mb, "respingo")
			c.anima("respingo", 1.0, 0.1)
		"sale", "zambulle", "respingo":
			mb["huir"] = true
		"huye":
			mb["t"] = 0.0


## Para los bancos: [{pos (global), estado, anim}] de los cavadores montados.
func montados() -> Array:
	var out: Array = []
	for clave in _montados.keys():
		for mb in _grupos[clave]["miembros"]:
			var c = mb.get("nodo")
			if c != null and is_instance_valid(c):
				out.append({"pos": (c as Node3D).global_position, "estado": mb["estado"], "anim": c.anim, "grupo": clave})
	return out
