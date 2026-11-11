extends Node3D

# ============================================================
#  PEATONES DE AMBIENTE
#
#  Grupos de 2 a 5 personas que pasean cerca del jugador cuando la camara
#  esta a ras de suelo en un planeta (a pie, posado o rozando el suelo).
#  Como el trafico de naves (TraficoAmbiental.gd), es SOLO VISUAL y solo
#  del cliente: el servidor no los conoce, no chocan y no se les habla.
#
#  Tres sitios por donde se camina:
#
#    - CALLES de una ciudad. Por la calzada de la reticula, sobre las
#      rampas y los cruces: la cuenta es la de PlanetCity (_cota_calle, _suelo,
#      _lado_manzana, _borde_ciudad), llamada en el mismo script para que
#      el suelo que pisan sea exactamente el que se dibuja. En los cruces
#      pueden torcer. La calzada y no la acera: en la acera estan las
#      farolas, los arboles y los bancos, y por la calzada no circula
#      nada (el trafico de las ciudades es aereo).
#    - La RONDA de la pista, sobre la losa plana, para quien se posa en la
#      plataforma: las calles empiezan pasado el talud.
#    - CAMPO abierto, sobre el relieve exacto (PlanetTerrain), evitando el
#      agua, las pendientes, las ciudades, las casas, los puestos y las
#      naves posadas.
#
#  Aparecen a ~150 m, preferiblemente fuera de la vista, con un fundido
#  por distancia, y solo se borran lejos. Si su camino se acaba antes, se
#  quedan parados charlando hasta que nadie mira.
#
#  El cuerpo es AvatarPersonaje (el mismo de los jugadores a pie), con
#  atuendos civiles. Las prendas se precargan en segundo plano al llegar
#  a un planeta: un grupo solo sale cuando su ropa ya esta cargada.
#
#  Se apaga desde el panel de ajustes (F10): Engine.get_meta("peatones_ambiente").
# ============================================================

const AVATAR := preload("res://scripts/AvatarPersonaje.gd")

const ESPERA_MIN := 8.0
const ESPERA_MAX := 16.0
const ESPERA_PRIMERA := Vector2(2.0, 4.0)
const MAX_GRUPOS := 3
# Cada vez que toca sacar un grupo, solo sale con esta probabilidad: con el
# 100 % el campo estaba demasiado concurrido (pedido del usuario, 6/10/2026).
const PROBABILIDAD := 0.2

# Por encima de esta altura sobre el suelo, no se crean grupos.
const ALTURA_MAXIMA := 60.0

# Distancias (m): donde aparecen, por donde pasan y cuando se borran.
const APARECE := Vector2(135.0, 165.0)
const BORRA := 180.0
const BORRA_SIEMPRE := 400.0
# Fundido por distancia de cada malla: visible del todo hasta ALCANCE,
# desaparece en MARGEN mas.
const ALCANCE := 140.0
const MARGEN := 30.0

const VELOCIDAD := Vector2(1.15, 1.55)
# Huecos dentro del grupo: de dos en dos, una fila detras de otra.
const LADO_PAR := 0.85
const FILA := 1.45
const RADIO_ESQUINA := 4.0

const LARGO_RUTA := 450.0
# Mas cerca que APARECE solo si el punto de salida no se ve.
const CERCA_FUERA_DE_VISTA := 50.0
# Por la calzada: a un lado de la tira encendida del centro.
const CARRIL_MIN := 2.3
# Lo mas que puede cambiar el suelo entre dos sondeos del camino (cada 2 m). Las calles
# ya no tienen peldaños (son rampas, y los cruces losas compartidas): lo que queda es la
# cuesta, hasta PlanetCity.PENDIENTE_CALLE (0,6 m en 2 m), mas el bordillo de una acera
# que cruza la calzada en un cruce (0,25). Donde una manzana es mas empinada que eso, el
# grupo no pasa.
const PELDANO_MAX := 0.9
const ANCHO_GRUPO := 0.6

# Atuendos de diario. Una patrulla de seguridad sale de vez en cuando,
# todos con el mismo uniforme.
const CIVILES := ["Colono", "Mercader", "Tecnico", "Piloto", "Noble", "Explorador",
	"Contrabandista", "Ingeniero_Droides", "Medico_Campana", "Minero_Asteroides",
	"Camarero_Cantina", "Musico_Cantina", "Jugador_Sabacc", "Diplomatico_Republica",
	"Astronomo", "Nomada_Desierto", "Piloto_Carreras", "Guardabosques", "Carronero",
	"Dama_Aristocrata"]
const PATRULLAS := ["Oficial_Seguridad", "Soldado_Republica"]
const PRENDAS_A_LA_VEZ := 10

var activo := true
# Los bancos lo apagan para medir la cota exacta, sin el retardo del suavizado.
var suaviza_altura := true

var _main: Node
var _pc: GDScript       # PlanetCity.gd, por sus funciones estaticas
var _planeta: Node3D
var _busca_en := 0.0
var _espera := 0.0
var _activo_antes := false
var _grupos: Array = []
var _ciudades: Array = []
var _casas: Array = []      # [{n, cos}]
var _puestos: Array = []

# Precarga de la ropa: ruta -> true cuando esta lista. _pool son los
# atuendos (con el cuerpo delante) que ya se pueden vestir.
var _pendientes := {}
var _cargado := {}
var _pool: Array = []
var _pool_pedido := false


func _ready() -> void:
	_main = get_parent()
	_pc = load("res://scripts/PlanetCity.gd")
	_espera = randf_range(ESPERA_PRIMERA.x, ESPERA_PRIMERA.y)


func _process(delta: float) -> void:
	activo = bool(Engine.get_meta("peatones_ambiente", true))
	if not activo:
		if not _grupos.is_empty():
			_borra_todos()
		return
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	_atiende_precarga()

	_busca_en -= delta
	if _busca_en <= 0.0 or not is_instance_valid(_planeta):
		_busca_en = 0.5
		var nuevo := _planeta_cercano(cam.global_position)
		if nuevo != _planeta:
			_borra_todos()
			_planeta = nuevo
			_lee_sitios()
	if not is_instance_valid(_planeta):
		_activo_antes = false
		return

	var cam_pos := cam.global_position
	var a_ras := _a_ras(cam_pos)
	if a_ras and not _activo_antes:
		_espera = randf_range(ESPERA_PRIMERA.x, ESPERA_PRIMERA.y)
		_pide_pool()
	_activo_antes = a_ras

	if a_ras:
		_espera -= delta
		if _espera <= 0.0 and _grupos.size() < Ajustes.i("peatones_max", MAX_GRUPOS):
			if randf() >= Ajustes.f("peatones_prob", PROBABILIDAD):
				_espera = randf_range(Ajustes.f("peatones_espera_min", ESPERA_MIN), Ajustes.f("peatones_espera_max", ESPERA_MAX))
			elif _crea_grupo(cam):
				_espera = randf_range(Ajustes.f("peatones_espera_min", ESPERA_MIN), Ajustes.f("peatones_espera_max", ESPERA_MAX))
			else:
				_espera = 1.0

	var i := _grupos.size() - 1
	while i >= 0:
		var g: Dictionary = _grupos[i]
		if not _mueve(g, delta, cam):
			_borra(g)
			_grupos.remove_at(i)
		i -= 1


## Para los bancos: un grupo ya. modo: "", "calle", "ronda" o "campo".
func fuerza_grupo(modo: String = "", atuendo: String = "") -> bool:
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return false
	if not is_instance_valid(_planeta):
		_planeta = _planeta_cercano(cam.global_position)
		_lee_sitios()
	if not is_instance_valid(_planeta):
		return false
	return _crea_grupo(cam, modo, atuendo)


func num_personas() -> int:
	var n := 0
	for g in _grupos:
		n += (g["miembros"] as Array).size()
	return n


# ------------------------------------------------------------
#  Planeta y sitios
# ------------------------------------------------------------

func _planeta_cercano(desde: Vector3) -> Node3D:
	if _main == null or not ("active_ships" in _main):
		return null
	var mejor: Node3D = null
	var mejor_d := INF
	for n in _main.active_ships.values():
		if not is_instance_valid(n) or str(n.get("entity_type")) != "planet":
			continue
		var d: float = (n as Node3D).global_position.distance_to(desde)
		if d < mejor_d:
			mejor_d = d
			mejor = n
	return mejor


func _radio() -> float:
	var r = _planeta.get("planet_radius")
	return float(r) if r != null else 7000.0


func _semilla() -> float:
	var s = _planeta.get("terrain_seed")
	return float(s) if s != null else 0.0


func _mar() -> float:
	var m = _planeta.get("sea_level")
	return float(m) if m != null else 0.3


func _a_local(p: Vector3) -> Vector3:
	return _planeta.global_transform.affine_inverse() * p


func _a_mundo(p: Vector3) -> Vector3:
	return _planeta.global_transform * p


func _lee_sitios() -> void:
	_ciudades.clear()
	_casas.clear()
	_puestos.clear()
	if not is_instance_valid(_planeta):
		return
	var red := get_node_or_null("/root/NetworkManager")
	if red == null:
		return
	var pid := str(_planeta.get("player_id"))
	var radio := _radio()
	for c in red.get_cities_for_planet(pid):
		if not (c is Dictionary):
			continue
		# El mismo marco que PlanetCity._add_city, en coordenadas del planeta.
		var up := Vector3(float(c.get("nx", 0.0)), float(c.get("ny", 1.0)), float(c.get("nz", 0.0))).normalized()
		var eje_semilla := Vector3.UP if absf(up.y) < 0.9 else Vector3.RIGHT
		var der := eje_semilla.cross(up).normalized()
		var ade := up.cross(der)
		var deck := float(c.get("deckRadius", radio))
		var city_r := float(c.get("cityRadius", 900.0))
		var pad_r := float(c.get("padRadius", 110.0))
		var plat_r := float(c.get("platformRadius", pad_r + 60.0))
		var estilo := str(c.get("estilo", ""))
		var ctx := {"dir": up, "der": der, "ade": ade, "cubierta": deck, "radio": radio,
			"semilla": _semilla(), "mar": _mar()}
		var manzana: float = _pc._lado_manzana(city_r, plat_r)
		_ciudades.append({
			"id": str(c.get("id", c.get("name", "?"))),
			"up": up, "der": der, "ade": ade, "deck": deck, "city_r": city_r,
			"plat_r": plat_r, "libre": _pc._radio_libre(plat_r), "manzana": manzana,
			"calle": _pc.CALLE * (manzana / _pc.MANZANA),
			"aceras": not _pc._catalogo_de(estilo).is_empty() and not _pc._props_de(estilo).is_empty(),
			"ctx": ctx,
		})
	for h in red.get_houses_for_planet(pid):
		if h is Dictionary:
			var n := Vector3(float(h.get("nx", 0.0)), float(h.get("ny", 0.0)), float(h.get("nz", 0.0)))
			if n.length_squared() > 0.001:
				_casas.append({"n": n.normalized(), "cos": cos((float(h.get("platformRadius", 26.0)) + 8.0) / radio)})
	for p in red.get_puestos_for_planet(pid):
		if p is Dictionary:
			var n2 := Vector3(float(p.get("nx", 0.0)), float(p.get("ny", 0.0)), float(p.get("nz", 0.0)))
			if n2.length_squared() > 0.001:
				_puestos.append({"n": n2.normalized(), "cos": cos((float(p.get("plataformaRadio", 60.0)) + 10.0) / radio)})


func _suelo_campo(n_local: Vector3) -> float:
	return PlanetTerrain.surface_radius(n_local, _radio(), _semilla(), _mar())


func _ciudad_en(pl: Vector3) -> Dictionary:
	"""La ciudad cuyo contorno contiene este punto (coordenadas del planeta), o {}."""
	for c in _ciudades:
		var rel: Vector3 = pl - (c["up"] as Vector3) * float(c["deck"])
		var x := rel.dot(c["der"])
		var z := rel.dot(c["ade"])
		if Vector2(x, z).length() < float(c["city_r"]) + 40.0 and absf(rel.dot(c["up"])) < 600.0:
			return c
	return {}


func _en_ciudad(c: Dictionary, pl: Vector3) -> Vector3:
	var rel: Vector3 = pl - (c["up"] as Vector3) * float(c["deck"])
	return Vector3(rel.dot(c["der"]), rel.dot(c["up"]), rel.dot(c["ade"]))


func _de_ciudad(c: Dictionary, l: Vector3) -> Vector3:
	return (c["up"] as Vector3) * (float(c["deck"]) + l.y) + (c["der"] as Vector3) * l.x + (c["ade"] as Vector3) * l.z


func _a_ras(cam_pos: Vector3) -> bool:
	var pl := _a_local(cam_pos)
	var c := _ciudad_en(pl)
	var suelo := 0.0
	var alto := 0.0
	if not c.is_empty():
		var l := _en_ciudad(c, pl)
		if Vector2(l.x, l.z).length() < float(c["plat_r"]):
			suelo = 0.0
		else:
			suelo = _pc._suelo(l.x, l.z, c["ctx"])
		alto = l.y - suelo
	else:
		alto = pl.length() - _suelo_campo(pl.normalized())
	# Bajo cero: dentro del hangar enterrado, o de algo; ahi no se ve el cielo.
	return alto > -3.0 and alto < ALTURA_MAXIMA


# ------------------------------------------------------------
#  Ropa
# ------------------------------------------------------------

func _pide_pool() -> void:
	if _pool_pedido:
		return
	_pool_pedido = true
	var elegidos: Array = []
	var civiles := CIVILES.duplicate()
	civiles.shuffle()
	for i in mini(PRENDAS_A_LA_VEZ, civiles.size()):
		elegidos.append(civiles[i])
	elegidos.append(PATRULLAS[randi() % PATRULLAS.size()])
	for a in elegidos:
		for cuerpo in AVATAR.CUERPOS:
			var nombre: String = AVATAR.con_cuerpo(a, cuerpo)
			var ruta := "%s/%s_%s.tres" % [AVATAR.CARPETA_CONJUNTOS, cuerpo, a]
			if not ResourceLoader.exists(ruta):
				continue
			var conjunto = load(ruta)
			if conjunto == null:
				continue
			var rutas: Array = [AVATAR.MODELO % cuerpo]
			for item in conjunto.items:
				if item != null and str(item.escena_suelta) != "":
					rutas.append(str(item.escena_suelta))
			_pendientes[nombre] = rutas
			for r in rutas:
				if not _cargado.has(r) and ResourceLoader.exists(r):
					if ResourceLoader.load_threaded_request(r) == OK:
						_cargado[r] = null


func _atiende_precarga() -> void:
	if _pendientes.is_empty():
		return
	for nombre in _pendientes.keys():
		var listo := true
		for r in _pendientes[nombre]:
			if _cargado.get(r) != null:
				continue
			if not _cargado.has(r):
				continue   # no se pudo pedir: lo cargara load() al vestir
			var estado := ResourceLoader.load_threaded_get_status(r)
			if estado == ResourceLoader.THREAD_LOAD_LOADED:
				# Se guarda la referencia: mientras viva, load() la da de la cache.
				_cargado[r] = ResourceLoader.load_threaded_get(r)
			elif estado == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
				listo = false
			else:
				_cargado.erase(r)
		if listo:
			_pool.append(nombre)
			_pendientes.erase(nombre)


func _elige_atuendos(n: int, forzado: String) -> Array:
	var lista: Array = []
	if forzado != "":
		for i in n:
			lista.append(forzado)
		return lista
	if _pool.is_empty():
		return []
	var patrullas: Array = _pool.filter(func(a): return AVATAR.sin_cuerpo(a) in PATRULLAS)
	var civiles: Array = _pool.filter(func(a): return not (AVATAR.sin_cuerpo(a) in PATRULLAS))
	if not patrullas.is_empty() and randf() < 0.12:
		var p: String = patrullas[randi() % patrullas.size()]
		for i in n:
			lista.append(p)
		return lista
	if civiles.is_empty():
		return []
	for i in n:
		lista.append(civiles[randi() % civiles.size()])
	return lista


# ------------------------------------------------------------
#  Rutas
# ------------------------------------------------------------

func _crea_grupo(cam: Camera3D, modo: String = "", atuendo: String = "") -> bool:
	var n := randi_range(2, 5)
	var atuendos := _elige_atuendos(n, atuendo)
	if atuendos.is_empty():
		return false
	var cam_pos := cam.global_position
	var pl := _a_local(cam_pos)
	var c := _ciudad_en(pl)
	var ruta := {}
	if not c.is_empty():
		var l := _en_ciudad(c, pl)
		var cerca_pista := Vector2(l.x, l.z).length() < float(c["libre"]) + 60.0
		if modo == "ronda" or (modo == "" and cerca_pista and randf() < 0.5):
			ruta = _ruta_ronda(c, l)
		if ruta.is_empty() and modo != "ronda" and modo != "campo":
			for intento in 8:
				ruta = _ruta_calle(c, l, cam)
				if not ruta.is_empty():
					break
		if ruta.is_empty() and modo == "" and cerca_pista:
			ruta = _ruta_ronda(c, l)
	elif modo == "" or modo == "campo":
		for intento in 10:
			ruta = _ruta_campo(cam)
			if not ruta.is_empty():
				break
	if ruta.is_empty():
		return false

	var filas := int(ceil(n / 2.0))
	ruta["s"] = FILA * float(filas - 1) + 0.5
	ruta["vel"] = randf_range(VELOCIDAD.x, VELOCIDAD.y) * (1.1 if AVATAR.sin_cuerpo(atuendos[0]) in PATRULLAS else 1.0)
	ruta["pausa"] = 0.0
	ruta["siguiente_pausa"] = randf_range(40.0, 90.0)
	ruta["saludo"] = false
	ruta["fin"] = false
	# Hasta que no se han acercado una vez, la distancia no los borra: salen a ~150 m.
	ruta["visto"] = false
	ruta["miembros"] = []
	for i in n:
		var fila := int(i / 2.0)
		var col := 0.0
		if not (i == n - 1 and n % 2 == 1):
			col = -0.5 if i % 2 == 0 else 0.5
		var raiz := Node3D.new()
		raiz.name = "Peaton"
		add_child(raiz)
		var av = AVATAR.new()
		av.name = "Cuerpo"
		av.viste(atuendos[i])
		raiz.add_child(av)
		(ruta["miembros"] as Array).append({
			"nodo": raiz, "av": av, "fila": fila, "col": col * LADO_PAR,
			"fase": randf_range(0.0, TAU), "atras": randf_range(-0.25, 0.25),
			"fundido": 1,
		})
	_grupos.append(ruta)
	return true


func _ruta_calle(c: Dictionary, l: Vector3, cam: Camera3D) -> Dictionary:
	"""Una ruta por la reticula que pasa por una calle cercana a la camara:
	se traza desde alli hacia delante y hacia atras (sin cuestas ni bordillos
	de mas de PELDANO_MAX), y el grupo sale del extremo de atras."""
	var m: float = c["manzana"]
	var calle: float = c["calle"]
	var eje := randi() % 2
	var a_traves := l.z if eje == 0 else l.x
	var a_lo_largo := l.x if eje == 0 else l.z
	var k0 := roundf((a_traves - m * 0.5) / m)
	var linea := (k0 + float(randi_range(-1, 1))) * m + m * 0.5
	if absf(linea - a_traves) > 70.0:
		linea = k0 * m + m * 0.5
	var u := a_lo_largo + randf_range(-25.0, 25.0)
	if not _calle_valida(c, eje, linea, u):
		return {}
	# Carril, respecto al sentido de la marcha: por la calzada y sin pisar la
	# tira encendida del centro (2,2 de ancho, medio metro por encima).
	var mitad := calle * 0.31 - 1.2 if c["aceras"] else calle * 0.5 - 3.0
	var carril := randf_range(CARRIL_MIN, maxf(CARRIL_MIN, mitad)) * (1.0 if randf() < 0.5 else -1.0)
	var sentido := 1.0 if randf() < 0.5 else -1.0
	var cam2 := Vector2(l.x, l.z)
	var atras := _extiende(c, eje, linea, u, -sentido, -carril, randf_range(APARECE.x, APARECE.y), cam2)
	var adelante := _extiende(c, eje, linea, u, sentido, carril, LARGO_RUTA, Vector2.INF)
	var p_atras: Array = atras["puntos"]
	var ini: Vector2 = p_atras[p_atras.size() - 1]
	# Lejos, o al menos fuera de la vista: en una ciudad con cuestas las
	# calles transitables pueden ser cortas.
	var d_ini := ini.distance_to(cam2)
	if d_ini < APARECE.x - 10.0:
		var ini_w := _a_mundo(_de_ciudad(c, Vector3(ini.x, _altura_calle(c, ini, {"eje": 0}, c["aceras"]) + 1.0, ini.y)))
		if d_ini < CERCA_FUERA_DE_VISTA or cam.is_position_in_frustum(ini_w):
			return {}
	if float(adelante["largo"]) < 40.0:
		return {}
	p_atras.reverse()
	var t_atras: Array = atras["tramos"]
	t_atras.reverse()
	var puntos: Array = p_atras
	var p_adelante: Array = adelante["puntos"]
	for i in range(1, p_adelante.size()):
		puntos.append(p_adelante[i])
	var tramos: Array = t_atras + (adelante["tramos"] as Array)
	return _ruta_de(puntos, tramos, {"modo": "calle", "ciudad": c, "carril": carril})


func _extiende(c: Dictionary, eje: int, linea: float, u: float, sentido: float, carril: float,
		largo_max: float, lejos_de: Vector2) -> Dictionary:
	"""Camina la reticula desde (eje, linea, u): recto o torciendo en los
	cruces, sin salir de la ciudad ni subir de golpe mas de PELDANO_MAX por
	sondeo (cuestas de mas de PlanetCity.PENDIENTE_CALLE, o bordillos)."""
	var m: float = c["manzana"]
	var origen := _punto(eje, linea, u)
	var puntos: Array = [origen]
	var tramos: Array = []
	var largo := 0.0
	var vueltas := 0
	var h_ant := _h_carril(c, eje, linea, u, sentido, carril)
	while largo < largo_max and vueltas < 40:
		vueltas += 1
		var j := floorf((u - m * 0.5) / m) + (1.0 if sentido > 0.0 else 0.0)
		var cruce := j * m + m * 0.5
		if absf(cruce - u) < 0.01:
			cruce += sentido * m
		var hasta := u
		var corte := false
		while absf(cruce - hasta) > 0.01:
			var sig := hasta + sentido * minf(2.0, absf(cruce - hasta))
			if not _calle_valida(c, eje, linea, sig):
				corte = true
				break
			var h := _h_carril(c, eje, linea, sig, sentido, carril)
			if absf(h - h_ant) > PELDANO_MAX:
				corte = true
				break
			h_ant = h
			hasta = sig
			# Para el extremo de salida basta con quedar a largo_max de la camara.
			if lejos_de != Vector2.INF and _punto(eje, linea, hasta).distance_to(lejos_de) >= largo_max:
				corte = true
				break
		if absf(hasta - u) > 0.5:
			puntos.append(_punto(eje, linea, hasta))
			tramos.append({"eje": eje, "linea": linea})
			largo += absf(hasta - u)
		u = hasta
		if corte:
			break
		var opciones: Array = []
		if randf() < 0.6:
			opciones = [[eje, linea, sentido], [1 - eje, cruce, 1.0], [1 - eje, cruce, -1.0]]
		else:
			opciones = [[1 - eje, cruce, 1.0 if randf() < 0.5 else -1.0], [eje, linea, sentido]]
			opciones.append([1 - eje, cruce, -float(opciones[0][2])])
		var elegido = null
		for op in opciones:
			var e2: int = op[0]
			var l2: float = op[1]
			var s2: float = op[2]
			var u2 := u if e2 == eje else linea
			if not (_calle_valida(c, e2, l2, u2 + s2 * 20.0) and _calle_valida(c, e2, l2, u2 + s2 * 8.0)):
				continue
			if absf(_h_carril(c, e2, l2, u2 + s2 * 4.0, s2, carril) - h_ant) > PELDANO_MAX:
				continue
			elegido = [e2, l2, s2, u2]
			break
		if elegido == null:
			break
		if int(elegido[0]) != eje:
			u = float(elegido[3])
		eje = elegido[0]
		linea = elegido[1]
		sentido = elegido[2]
	return {"puntos": puntos, "tramos": tramos, "largo": largo}


func _h_carril(c: Dictionary, eje: int, linea: float, u: float, sentido: float, carril: float) -> float:
	"""Cota del suelo en el carril (respecto a la marcha), lo mas alto bajo
	el ancho del grupo."""
	var t := Vector2(sentido, 0.0) if eje == 0 else Vector2(0.0, sentido)
	var nrm := Vector2(-t.y, t.x)
	var base := _punto(eje, linea, u)
	var tramo := {"eje": eje, "linea": linea}
	var h := -INF
	for lado in [-ANCHO_GRUPO, ANCHO_GRUPO]:
		h = maxf(h, _altura_calle(c, base + nrm * (carril + lado), tramo, c["aceras"]))
	return h


func _calle_valida(c: Dictionary, eje: int, linea: float, u: float) -> bool:
	var city_r: float = c["city_r"]
	if absf(linea) >= city_r - 10.0:
		return false
	var media := sqrt(maxf(city_r * city_r - linea * linea, 1.0)) - 12.0
	if absf(u) > media - 2.0:
		return false
	var p := _punto(eje, linea, u)
	var r := p.length()
	if r < float(c["libre"]) + 3.0:
		return false
	return r < _pc._borde_ciudad(atan2(p.y, p.x), city_r, float(c["ctx"]["semilla"])) - 3.0


static func _punto(eje: int, linea: float, u: float) -> Vector2:
	return Vector2(u, linea) if eje == 0 else Vector2(linea, u)


func _ruta_ronda(c: Dictionary, l: Vector3) -> Dictionary:
	var radio := float(c["plat_r"]) - 8.0
	if radio < 30.0:
		return {}
	var sentido := 1.0 if randf() < 0.5 else -1.0
	# Arranca en el punto de la ronda mas apartado de la camara que quede a
	# APARECE de ella, y camina hacia donde esta.
	var cam2 := Vector2(l.x, l.z)
	var candidatos: Array = []
	var lejano_a := 0.0
	var lejano_d := -1.0
	for i in 72:
		var a := TAU * float(i) / 72.0
		var d := (Vector2(cos(a), sin(a)) * radio).distance_to(cam2)
		if d >= APARECE.x and d <= APARECE.y + 20.0:
			candidatos.append(a)
		if d > lejano_d:
			lejano_d = d
			lejano_a = a
	var a0 := lejano_a
	if not candidatos.is_empty():
		a0 = candidatos[randi() % candidatos.size()]
	elif lejano_d < APARECE.x - 15.0:
		return {}
	# Hacia la camara: el sentido en que la distancia baja.
	var d_mas := (Vector2(cos(a0 + 0.05), sin(a0 + 0.05)) * radio).distance_to(cam2)
	var d_ahora := (Vector2(cos(a0), sin(a0)) * radio).distance_to(cam2)
	sentido = -1.0 if d_mas > d_ahora else 1.0
	var puntos: Array = []
	var tramos: Array = []
	var pasos := 40
	var total := minf(LARGO_RUTA, TAU * radio * 0.95)
	for i in pasos + 1:
		var a := a0 + sentido * (total / radio) * float(i) / float(pasos)
		puntos.append(Vector2(cos(a), sin(a)) * radio)
		if i > 0:
			tramos.append({"eje": -1, "linea": 0.0})
	return _ruta_de(puntos, tramos, {"modo": "ronda", "ciudad": c, "carril": randf_range(-2.0, 2.0)})


func _ruta_campo(cam: Camera3D) -> Dictionary:
	var centro := _planeta.global_position
	var cam_pos := cam.global_position
	var up := (cam_pos - centro).normalized()
	var f := -cam.global_transform.basis.z
	f = f - up * f.dot(up)
	if f.length_squared() < 0.0001 or randf() < 0.4:
		f = up.cross(Vector3.RIGHT if absf(up.x) < 0.9 else Vector3.FORWARD).rotated(up, randf_range(-PI, PI))
	f = f.normalized()
	var lado := f.cross(up).normalized()
	var paso := cam_pos + f * randf_range(10.0, 40.0) + lado * randf_range(-35.0, 35.0)
	var t := f.rotated(up, randf_range(deg_to_rad(40.0), deg_to_rad(140.0)) * (1.0 if randf() < 0.5 else -1.0))
	var ini := paso - t * randf_range(APARECE.x + 15.0, APARECE.y + 10.0)
	var fin := paso + t * randf_range(150.0, 220.0)
	if ini.distance_to(cam_pos) < APARECE.x:
		return {}
	var puntos: Array = [ini, paso, fin]
	# Que se pueda andar por ahi.
	var largo := ini.distance_to(paso) + paso.distance_to(fin)
	var d := 0.0
	var h_ant := NAN
	while d <= largo:
		var p: Vector3 = ini.lerp(paso, d / ini.distance_to(paso)) if d < ini.distance_to(paso) \
			else paso.lerp(fin, (d - ini.distance_to(paso)) / paso.distance_to(fin))
		var n := _a_local(p).normalized()
		var h := _suelo_campo(n)
		if h <= _radio_mar() + 0.3:
			return {}
		if not is_nan(h_ant) and absf(h - h_ant) > 4.5:
			return {}
		h_ant = h
		if not _campo_libre(n, centro + (p - centro).normalized() * h):
			return {}
		d += 8.0
	return _ruta_de(puntos, [{"eje": -2}, {"eje": -2}], {"modo": "campo", "ciudad": {}, "carril": 0.0})


func _radio_mar() -> float:
	var r := _radio()
	return r + PlanetTerrain.MIN_HEIGHT + _mar() * PlanetTerrain.amplitud(r)


func _campo_libre(n: Vector3, p_mundo: Vector3) -> bool:
	for c in _ciudades:
		if n.dot(c["up"]) > cos((float(c["city_r"]) + 40.0) / _radio()):
			return false
	for h in _casas:
		if n.dot(h["n"]) > float(h["cos"]):
			return false
	for pu in _puestos:
		if n.dot(pu["n"]) > float(pu["cos"]):
			return false
	if _main != null and "active_ships" in _main:
		for s in _main.active_ships.values():
			if is_instance_valid(s) and str(s.get("entity_type")) == "ship" \
					and (s as Node3D).global_position.distance_to(p_mundo) < 30.0:
				return false
	return true


func _ruta_de(puntos: Array, tramos: Array, base: Dictionary) -> Dictionary:
	var acum: Array = [0.0]
	for i in range(1, puntos.size()):
		acum.append(float(acum[i - 1]) + (puntos[i] - puntos[i - 1]).length())
	base["puntos"] = puntos
	base["tramos"] = tramos
	base["acum"] = acum
	base["total"] = float(acum[acum.size() - 1])
	return base


# ------------------------------------------------------------
#  Movimiento
# ------------------------------------------------------------

func _muestra(g: Dictionary, s: float):
	"""[punto, tangente, tramo] a la distancia s del camino. Punto y
	tangente en 2D (ciudad) o 3D (campo)."""
	var puntos: Array = g["puntos"]
	var acum: Array = g["acum"]
	s = clampf(s, 0.0, float(g["total"]))
	var i := 0
	while i < acum.size() - 2 and s > float(acum[i + 1]):
		i += 1
	var a = puntos[i]
	var b = puntos[i + 1]
	var largo: float = float(acum[i + 1]) - float(acum[i])
	var t = (b - a) / maxf(largo, 0.001)
	var p = a + t * (s - float(acum[i]))
	# Esquina redondeada para el desplazamiento lateral.
	var tan_ = t
	if i + 2 < puntos.size() and float(acum[i + 1]) - s < RADIO_ESQUINA:
		var t2 = (puntos[i + 2] - b).normalized()
		var k := 0.5 * (1.0 - (float(acum[i + 1]) - s) / RADIO_ESQUINA)
		tan_ = (t.lerp(t2, k)).normalized()
	elif i > 0 and s - float(acum[i]) < RADIO_ESQUINA:
		var t0 = (a - puntos[i - 1]).normalized()
		var k2 := 0.5 + 0.5 * (s - float(acum[i])) / RADIO_ESQUINA
		tan_ = (t0.lerp(t, k2)).normalized()
	return [p, tan_, i]


func _altura_calle(c: Dictionary, p: Vector2, tramo: Dictionary, aceras: bool) -> float:
	"""Lo que se pisa en (x, z) de la ciudad: lo mas alto de lo que dibujan
	las dos calles mas cercanas (una por eje) en ese punto. Asi da igual de
	que calle venga el peaton: en un cruce o una esquina manda lo que hay."""
	if int(tramo["eje"]) == -1:
		return 0.0   # la ronda, sobre la losa
	var calle: float = c["calle"]
	var h := -INF
	for eje in [0, 1]:
		var cd := _cota_de(c, eje, p)
		if is_nan(cd[1]):
			continue
		var d: float = cd[0]
		var y: float = cd[1]
		if d < 1.1:
			h = maxf(h, y + _pc.TIRA_SOBRE_CALZADA + (0.02 if eje == 1 else 0.0))   # la tira encendida
		if not aceras:
			continue
		if d < calle * 0.31:
			h = maxf(h, y + _pc.CALZADA_SOBRE)
		elif d > calle * 0.5 - 3.2 and d < calle * 0.5:
			h = maxf(h, y + _pc.ACERA_SOBRE)
	if not aceras or is_inf(h):
		h = maxf(h, _pc._suelo(p.x, p.y, c["ctx"]))
	return h


func _cota_de(c: Dictionary, eje: int, p: Vector2) -> Array:
	"""[distancia a la calle mas cercana de ese eje, cota de la calle en ese
	punto] (la cota NAN si ahi no se dibuja calle). En doble precision: un
	Vector2 la redondearia a 32 bits."""
	var m: float = c["manzana"]
	var a_traves := p.y if eje == 0 else p.x
	var u := p.x if eje == 0 else p.y
	var linea := roundf((a_traves - m * 0.5) / m) * m + m * 0.5
	if not _tramo_dibujado(c, eje, linea, u):
		return [INF, NAN]
	return [absf(a_traves - linea), _cota(c, eje, linea, u)]


func _tramo_dibujado(c: Dictionary, eje: int, linea: float, u: float) -> bool:
	"""Si PlanetCity._add_calles dibujo la pieza de calle en que cae u (lo
	decide por su CENTRO, sin margenes)."""
	var city_r: float = c["city_r"]
	if absf(linea) >= city_r - 10.0:
		return false
	var media := sqrt(maxf(city_r * city_r - linea * linea, 1.0)) - 12.0
	if absf(u) > media:
		return false
	var pieza: Array = _pc._pieza_en(u, media, c["manzana"], c["calle"])
	return _pc._pieza_dibujada(eje, linea, pieza[0], pieza[1], city_r, c["libre"], c["ctx"])


func _cota(c: Dictionary, eje: int, linea: float, u: float) -> float:
	"""Cota de la calle (la de la calzada, sin su medio metro) en u: la MISMA
	funcion con la que PlanetCity._add_calles dibuja las rampas y las losas
	de los cruces. Guarda lo calculado en el ctx de la ciudad."""
	return _pc._cota_calle(eje, linea, u, c["manzana"], c["calle"], c["ctx"])


func _coloca(g: Dictionary, s: float, lateral: float) -> Array:
	"""[posicion, adelante, arriba] en el mundo."""
	var mu = _muestra(g, s)
	if g["modo"] == "campo":
		var p: Vector3 = mu[0]
		var t: Vector3 = mu[1]
		var centro := _planeta.global_position
		var up := (p - centro).normalized()
		var lado := t.cross(up).normalized()
		var q := p + lado * lateral
		var n_l := _a_local(q).normalized()
		var r := _suelo_campo(n_l)
		var up2 := (q - centro).normalized()
		var pos := centro + up2 * r
		var adelante := (t - up2 * t.dot(up2)).normalized()
		return [pos, adelante, up2]
	var c: Dictionary = g["ciudad"]
	var p2: Vector2 = mu[0]
	var t2: Vector2 = mu[1]
	var nrm := Vector2(-t2.y, t2.x)
	var q2 := p2 + nrm * (float(g["carril"]) + lateral)
	var tramos: Array = g["tramos"]
	var y := _altura_calle(c, q2, tramos[mini(int(mu[2]), tramos.size() - 1)], c["aceras"])
	var pos_l := _de_ciudad(c, Vector3(q2.x, y, q2.y))
	var base := _planeta.global_transform.basis
	var ade := (base * ((c["der"] as Vector3) * t2.x + (c["ade"] as Vector3) * t2.y)).normalized()
	return [_a_mundo(pos_l), ade, (base * (c["up"] as Vector3)).normalized()]


func _mueve(g: Dictionary, delta: float, cam: Camera3D) -> bool:
	if not is_instance_valid(_planeta):
		return false
	var cam_pos := cam.global_position
	var miembros: Array = g["miembros"]

	# Pausas: de vez en cuando se paran a charlar; y saludan al pasar.
	var andando := true
	if float(g["pausa"]) > 0.0:
		g["pausa"] = float(g["pausa"]) - delta
		andando = false
	elif bool(g["fin"]):
		andando = false
	else:
		g["s"] = float(g["s"]) + float(g["vel"]) * delta
		if float(g["s"]) >= float(g["total"]):
			g["s"] = float(g["total"])
			g["fin"] = true
		g["siguiente_pausa"] = float(g["siguiente_pausa"]) - float(g["vel"]) * delta
		if float(g["siguiente_pausa"]) <= 0.0:
			g["siguiente_pausa"] = randf_range(40.0, 90.0)
			if randf() < 0.35:
				g["pausa"] = randf_range(4.0, 9.0)
				var quien = miembros[randi() % miembros.size()]["av"]
				quien.accion(["Encogerse_Hombros", "Estirarse", "Interactuar"][randi() % 3])

	var lejos := true
	var centro_g := Vector3.ZERO
	var colocados: Array = []
	for mb in miembros:
		var s_i := float(g["s"]) - float(mb["fila"]) * FILA + float(mb["atras"]) * sin(float(g["s"]) * 0.15 + float(mb["fase"]))
		var lat: float = float(mb["col"]) + sin(float(g["s"]) * 0.21 + float(mb["fase"])) * 0.12
		var r := _coloca(g, s_i, lat)
		colocados.append(r)
		centro_g += r[0]
		var d: float = (r[0] as Vector3).distance_to(cam_pos)
		if d > BORRA_SIEMPRE:
			return false
		if d < BORRA:
			lejos = false
			if d < BORRA - 10.0:
				g["visto"] = true
	# Mas alla de BORRA ya no se dibujan (fundido), asi que borrarlos no se ve.
	g["vida"] = float(g.get("vida", 0.0)) + delta
	if lejos and (bool(g["visto"]) or float(g["vida"]) > 60.0):
		return false
	centro_g /= float(miembros.size())

	if andando and not bool(g["saludo"]) and centro_g.distance_to(cam_pos) < 12.0:
		g["saludo"] = true
		if randf() < 0.4:
			g["pausa"] = 2.6
			andando = false
			var mb0 = miembros[randi() % miembros.size()]
			mb0["mira_cam"] = true
			mb0["av"].accion("Saludar")

	for i in miembros.size():
		var mb: Dictionary = miembros[i]
		var r: Array = colocados[i]
		var nodo: Node3D = mb["nodo"]
		var pos: Vector3 = r[0]
		var adelante: Vector3 = r[1]
		var arriba: Vector3 = r[2]
		if not andando:
			# Parados, se miran entre ellos (o a quien saludan).
			var mira: Vector3 = (cam_pos if mb.get("mira_cam", false) else centro_g) - pos
			mira = mira - arriba * mira.dot(arriba)
			if mira.length() > 0.3:
				adelante = mira.normalized()
		elif mb.has("mira_cam"):
			mb.erase("mira_cam")
		# Suaviza el giro y la altura (el bordillo de una acera en un cruce).
		var tf := nodo.global_transform
		if bool(mb.get("puesto", false)) and suaviza_altura:
			var ant_adelante := -tf.basis.z
			adelante = ant_adelante.slerp(adelante, 1.0 - exp(-6.0 * delta)) if ant_adelante.angle_to(adelante) > 0.001 else adelante
			var ant := tf.origin
			var dv := (pos - ant).dot(arriba)
			pos = pos - arriba * dv + arriba * lerpf(0.0, dv, 1.0 - exp(-12.0 * delta)) if absf(dv) < PELDANO_MAX + 0.3 else pos
		mb["puesto"] = true
		var z := -adelante
		var x := arriba.cross(z).normalized()
		var y := z.cross(x).normalized()
		nodo.global_transform = Transform3D(Basis(x, y, z).orthonormalized(), pos)
		mb["av"].mueve(Vector3(0.0, 0.0, -float(g["vel"])) if andando else Vector3.ZERO, true, false, delta)
		# El fundido por distancia, cuando la ropa ya esta puesta.
		if int(mb["fundido"]) > 0:
			mb["fundido"] = int(mb["fundido"]) - 1
			if int(mb["fundido"]) == 0:
				for gi in nodo.find_children("*", "GeometryInstance3D", true, false):
					var geo := gi as GeometryInstance3D
					geo.visibility_range_end = ALCANCE
					geo.visibility_range_end_margin = MARGEN
					geo.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
	return true


func _borra(g: Dictionary) -> void:
	for mb in g["miembros"]:
		var nodo: Node3D = mb["nodo"]
		if is_instance_valid(nodo):
			remove_child(nodo)
			nodo.queue_free()


func _borra_todos() -> void:
	for g in _grupos:
		_borra(g)
	_grupos.clear()
