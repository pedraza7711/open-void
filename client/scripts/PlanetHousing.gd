extends Node3D

# ============================================================
#  VIVIENDAS DE JUGADOR
#
#  Una casa NO se genera aqui: la manda el servidor ya resuelta
#  (server/viviendas.js), con su direccion, su giro y la cota del terreno
#  ALLANADO bajo ella (deckRadius). No hay losa: la casa se apoya en el
#  terreno, que PlanetSurface allana a esa cota dentro de su zona plana
#  (platformRadius) y funde con el relieve en el talud. Lo que se pisa y lo
#  que se ve salen del mismo numero.
#
#  SUELO: NINGUNO. El de la parcela lo da _suelo_bajo() en
#  PilotFPSController.gd (NetworkManager.nivela_casas). Poner aqui
#  un StaticBody3D de piso repetiria el bug de PlataformaDeckColision
#  -el piloto flotando sobre el agua porque dos sistemas de suelo no
#  se ponian de acuerdo-. Solo llevan colision real las PAREDES y el
#  TECHO: por ahi no se puede pasar, por la puerta si.
#
#  El holder de cada casa se orienta igual que el de una ciudad -+Y
#  hacia fuera del planeta, base ortonormal sin escala-, asi que la
#  caja de colision no necesita ningun truco de horneado: no hay
#  escala que la deforme.
# ============================================================

# Escala domestica, muy por debajo de la ciudad (900 de radio de
# ciudad, 170 de plataforma): una parcela de vivienda es un patio
# trasero, no un barrio.
const ANCHO := 9.0
const FONDO := 7.0
const ALTO_PARED := 3.0
const GROSOR := 0.35
const PUERTA_ANCHO := 1.8
const PUERTA_ALTO := 2.3
const TECHO_GROSOR := 0.4
const TECHO_VUELO := 0.6
# El zocalo de piedra sobre el que van las paredes: asoma un poco sobre el terreno
# allanado y baja hasta baseRadius. De cerca no se ve el terreno a traves de las
# paredes; de lejos, con celdas de parche de decenas de metros que ya no
# reproducen el allanado, tapa el hueco que se abriria debajo.
const ZOCALO_ALTO := 0.08
const ZOCALO_VUELO := 0.25

# ESTILOS DE CASA. "basica" es la caja de siempre, dibujada aqui mismo; los demas son una
# cascara modelada en Blender (assets/casas/<estilo>.glb, ver tools/blender_casas.py) que
# sustituye a las paredes y el techo VISIBLES. La colision, las medidas de dentro y la
# puerta son las mismas en todos, asi que el servidor no distingue un estilo de otro:
# colocar muebles funciona igual. Lo que cambia por estilo aqui son los colores del suelo,
# del camino y de la plataforma.
const ESTILOS := {
	"basica": {"suelo": Color(0.46, 0.36, 0.26), "camino": Color(0.55, 0.49, 0.36), "plataforma": Color(0.30, 0.28, 0.26)},
	"adobe": {"suelo": Color(0.60, 0.48, 0.32), "camino": Color(0.70, 0.60, 0.42), "plataforma": Color(0.56, 0.46, 0.33)},
	"marmol": {"suelo": Color(0.80, 0.76, 0.68), "camino": Color(0.84, 0.82, 0.76), "plataforma": Color(0.70, 0.69, 0.65)},
	"cristal": {"suelo": Color(0.34, 0.36, 0.40), "camino": Color(0.30, 0.32, 0.36), "plataforma": Color(0.32, 0.34, 0.38)},
	"generica": {"suelo": Color(0.55, 0.50, 0.42), "camino": Color(0.60, 0.60, 0.57), "plataforma": Color(0.40, 0.40, 0.38)},
	"basalto": {"suelo": Color(0.14, 0.12, 0.12), "camino": Color(0.22, 0.19, 0.19), "plataforma": Color(0.11, 0.10, 0.10)},
	# La parcela vacia, para levantar la casa a mano (ObraCasa.gd): sin caja ni cascara.
	"obra": {"suelo": Color(0.46, 0.36, 0.26), "camino": Color(0.55, 0.49, 0.36), "plataforma": Color(0.30, 0.28, 0.26)},
}

const ObraCasa := preload("res://scripts/ObraCasa.gd")


# El estilo de una casa, o "basica" si no lo dice o no se conoce.
# Las variantes de un estilo se llaman "<familia>_<variante>" (adobe_granja) y comparten
# los colores de su familia; lo que las distingue es el modelo de assets/casas.
static func familia_de(estilo: String) -> String:
	var f := estilo.get_slice("_", 0)
	return f if ESTILOS.has(f) else "basica"


static func estilo_de(h: Dictionary) -> String:
	var e := str(h.get("estilo", "basica"))
	if e == "basica":
		return e
	return e if ESTILOS.has(familia_de(e)) else "basica"


# Mas alla de esta distancia no vale la pena tener la geometria
# montada: una casa es un puñado de cajas, pero si el planeta acaba
# teniendo decenas conviene no llevarlas todas a cuestas.
const RANGO := 1500.0
# Los modelos de caja se cargan al usarlos, no con preload: CajasModelos nombra a NetworkManager y,
# precargado aqui, los bancos que montan casas sin el autoload dejaban de compilar.
const RUTA_MODELOS_CAJA := "res://scripts/CajasModelos.gd"

# ALMACEN DE CAJAS: detras de la casa, sobre la cubierta, una rejilla de palés donde se ven apiladas
# las cajas de refinado guardadas (hasta Almacen.CAJAS_MAX = 60: 5 x 4 palés, 3 de alto). Coordenadas
# de la casa, como los muebles: z hacia la puerta, asi que detras es z negativa. Ningun mueble de
# exterior puede ocuparla: la misma zona esta en server/decoracion.js (zonaDeAlmacen) y en
# DecoGeometria.gd. Las cajas son las de s_casa_cajas, que solo recibe el dueño.
const ALMACEN_COLS := 5
const ALMACEN_FILAS := 4
const ALMACEN_NIVELES := 3
const ALMACEN_PASO := 1.3
const ALMACEN_Z0 := -5.0          # borde del lado de la casa (el vuelo del techo acaba en -4,13)
const ALMACEN_PALE := 0.15        # alto del palé
const ALMACEN_ALTO_CAJA := 0.8    # las de refinado son todas medianas (cajas_tallas.json, M)
const ALMACEN_BORDE := 0.15


# La zona que ocupa, en coordenadas de la casa: x0, x1, z0, z1.
static func almacen_zona() -> Array:
	var ax := ALMACEN_COLS * ALMACEN_PASO * 0.5 + ALMACEN_BORDE
	return [-ax, ax, ALMACEN_Z0 - ALMACEN_FILAS * ALMACEN_PASO - ALMACEN_BORDE, ALMACEN_Z0 + ALMACEN_BORDE]


# Donde va la caja numero i (0 = la primera guardada): se llena un nivel entero de palés antes de
# empezar el de encima, de la fila pegada a la casa hacia el fondo.
static func almacen_hueco(i: int) -> Vector3:
	var por_nivel := ALMACEN_COLS * ALMACEN_FILAS
	var nivel := i / por_nivel
	var k := i % por_nivel
	var col := k % ALMACEN_COLS
	var fila := k / ALMACEN_COLS
	return Vector3((col - (ALMACEN_COLS - 1) * 0.5) * ALMACEN_PASO,
		ALMACEN_PALE + nivel * ALMACEN_ALTO_CAJA,
		ALMACEN_Z0 - ALMACEN_PASO * 0.5 - fila * ALMACEN_PASO)

var planet_radius: float = 7000.0
var sun_direction: Vector3 = Vector3(0.302, -0.822, 0.483)
# Id del planeta al que pertenecen estas casas. Con el se relee la lista
# de NetworkManager: los diccionarios que llegaron en s_init se sustituyen
# por otros al llegar s_housing_list tras autenticar, y una copia vieja
# tendria `mio` falso y no veria los muebles nuevos.
var planet_id: String = ""

# Los muebles se ocultan mas alla de esto: una casa amueblada son cientos
# de mallas, y desde lejos no se distinguen.
const RANGO_MUEBLES := 160.0
const INTERVALO_SYNC := 0.5

# id -> { "datos": Dictionary, "nodo": Node3D o null, "muebles": Dictionary }
var _casas: Dictionary = {}
var _escenas: Dictionary = {}      # ruta de modelo -> PackedScene
var _reloj_sync: float = 0.0


# Energia de la luz de ambiente del interior segun haya o no sombras: con sombras parte
# de la luz la pone el foco de arriba.
const ENERGIA_SIN_SOMBRAS := 1.9
const ENERGIA_CON_SOMBRAS := 0.6


func _ready() -> void:
	add_to_group("viviendas")


static func _sombras() -> bool:
	return bool(Engine.get_meta("sombras_casa", true))


# Enciende o apaga las sombras del interior de todas las casas dibujadas. Lo llama el panel
# de filtros (PostProceso) al marcar la casilla.
func aplica_sombras(activas: bool) -> void:
	for id in _casas.keys():
		var nodo = (_casas[id] as Dictionary).get("nodo")
		if nodo == null or not is_instance_valid(nodo):
			continue
		var foco := (nodo as Node).get_node_or_null("LuzSombra")
		if foco != null:
			(foco as Light3D).visible = activas
		var omni := (nodo as Node).get_node_or_null("LuzInterior")
		if omni != null:
			(omni as Light3D).light_energy = ENERGIA_CON_SOMBRAS if activas else ENERGIA_SIN_SOMBRAS


func setup(p_radius: float, lista: Array, p_sun: Vector3 = Vector3.ZERO) -> void:
	planet_radius = p_radius
	if p_sun.length_squared() > 0.0001:
		sun_direction = p_sun.normalized()
	for h in lista:
		if h is Dictionary:
			agrega_casa(h)
	var red := get_node_or_null("/root/NetworkManager")
	if red and not red.deco_cambio.is_connected(_al_cambio_deco):
		red.deco_cambio.connect(_al_cambio_deco)
	if red and "obra_cambio" in red and not red.obra_cambio.is_connected(_al_cambio_obra):
		red.obra_cambio.connect(_al_cambio_obra)
		red.obra_catalogo_recibido.connect(_rehaz_obras)


# Llamado cuando llega s_housing_added: una casa nueva aparece para
# todo el mundo mientras se esta jugando, no solo al entrar.
func agrega_casa(h: Dictionary) -> void:
	var id := str(h.get("id", ""))
	if id == "" or _casas.has(id):
		return
	_casas[id] = {"datos": h, "nodo": null, "muebles": {}}


# El nodo de una casa YA construida -la del jugador cuando esta cerca-, o
# null. Lo pide el modo de decoracion, que necesita su transform para
# convertir el rayo de la camara a coordenadas de la casa.
func nodo_de_casa(id: String) -> Node3D:
	if not _casas.has(id):
		return null
	var n = _casas[id]["nodo"]
	return n if (n != null and is_instance_valid(n)) else null


# Al dia con lo que tiene NetworkManager: casas nuevas, y datos frescos de
# las que ya estaban. Si cambia quien es el dueño -`mio`-, se reconstruye.
func _sincroniza() -> void:
	if planet_id == "":
		return
	var red := get_node_or_null("/root/NetworkManager")
	if red == null:
		return
	# El terreno se allana bajo cada casa: la superficie del planeta (hermana de
	# este nodo) solo rehace el parche si la lista cambio.
	var superficie := get_parent().get_node_or_null("PlanetSurface") if get_parent() else null
	if superficie != null and superficie.has_method("set_casas"):
		superficie.set_casas(red.get_allanados_for_planet(planet_id))
	var vigentes := {}
	for h in red.get_houses_for_planet(planet_id):
		if not (h is Dictionary):
			continue
		var id := str(h.get("id", ""))
		vigentes[id] = true
		if not _casas.has(id):
			agrega_casa(h)
			continue
		var entrada: Dictionary = _casas[id]
		var vieja: Dictionary = entrada["datos"]
		# Mudada a otro sitio del mismo planeta: es la misma casa, pero hay que levantarla de nuevo alli.
		if entrada["nodo"] != null and (str(vieja.get("nx")) != str(h.get("nx")) or str(vieja.get("ny")) != str(h.get("ny")) 				or str(vieja.get("nz")) != str(h.get("nz")) or str(vieja.get("deckRadius")) != str(h.get("deckRadius")) 				or str(vieja.get("giro")) != str(h.get("giro"))):
			entrada["datos"] = h
			_derriba(entrada)
			continue
		# El estilo llega a veces como un cambio EN el mismo diccionario, asi que no se puede
		# detectar comparando con la copia vieja: se compara con el que se dibujo.
		if entrada["nodo"] != null and str(entrada.get("estilo_dibujado", "")) != estilo_de(h):
			entrada["datos"] = h
			_derriba(entrada)
			continue
		if vieja != h:
			var cambio_dueno := bool(vieja.get("mio", false)) != bool(h.get("mio", false))
			# Otro estilo es otra cascara: se rehace la casa entera.
			cambio_dueno = cambio_dueno or estilo_de(vieja) != estilo_de(h)
			entrada["datos"] = h
			if cambio_dueno and entrada["nodo"] != null:
				_derriba(entrada)
			elif entrada["nodo"] != null:
				_reconcilia(entrada)
	# Derribadas o mudadas a otro planeta: fuera de este.
	for id in _casas.keys():
		if not vigentes.has(id):
			_derriba(_casas[id])
			_casas.erase(id)


# Deja los muebles dibujados iguales a los datos. Hace falta cuando llega una
# lista de casas NUEVA -tras autenticar, o al reconectar-: la verdad es la
# lista, asi que un mueble que ya no esta en ella se quita, y uno que cambio
# se recoloca. Los avisos sueltos no bastan: no se puede avisar de lo que
# ocurrio mientras no se estaba escuchando.
func _reconcilia(entrada: Dictionary) -> void:
	_monta_obra(entrada)
	var muebles: Dictionary = entrada["muebles"]
	var vigentes := {}
	for o in (entrada["datos"] as Dictionary).get("objetos", []):
		if not (o is Dictionary):
			continue
		var id := str(o.get("id", ""))
		vigentes[id] = true
		var m = muebles.get(id)
		var igual := false
		if m != null and is_instance_valid(m):
			var nm := m as Node3D
			var donde := Vector3(float(o.get("x", 0.0)), float(o.get("y", 0.0)), float(o.get("z", 0.0)))
			igual = str(nm.get_meta("deco_tipo", "")) == str(o.get("tipo", "")) \
				and nm.position.distance_to(donde) < 1e-4 \
				and absf(nm.rotation.y - float(o.get("giro", 0.0))) < 1e-4
		if not igual:
			_pon_mueble(entrada, o)
	for id in muebles.keys():
		if not vigentes.has(id):
			var sobra = muebles[id]
			if sobra != null and is_instance_valid(sobra):
				sobra.queue_free()
			muebles.erase(id)


func _derriba(entrada: Dictionary) -> void:
	var nodo = entrada["nodo"]
	if nodo != null and is_instance_valid(nodo):
		nodo.queue_free()
	entrada["nodo"] = null
	entrada["muebles"] = {}


func _process(delta: float) -> void:
	_reloj_sync -= delta
	if _reloj_sync <= 0.0:
		_reloj_sync = INTERVALO_SYNC
		_sincroniza()
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var construidas := 0
	for id in _casas.keys():
		var entrada: Dictionary = _casas[id]
		var h: Dictionary = entrada["datos"]
		var dir := Vector3(
			float(h.get("nx", 0.0)), float(h.get("ny", 1.0)), float(h.get("nz", 0.0))
		).normalized()
		var deck_r := float(h.get("deckRadius", planet_radius))
		# to_global(), no la resta a mano: dir*deck_r es una posicion
		# LOCAL a este nodo (hijo de planet_container, que esta en la
		# posicion real del planeta en el mundo, lejos del origen). Sin
		# pasarla por el transform del nodo, la distancia se media contra
		# el origen del mundo y la casa nunca se consideraba "cerca" -se
		# veia en el radar, que si usa la posicion global del planeta,
		# pero nunca se llegaba a construir.
		var pos_mundo := to_global(dir * deck_r)
		var nodo: Node3D = entrada["nodo"]
		# Con histeresis (se derriba un 15 % mas lejos de donde se construye)
		# y una casa nueva por fotograma: al entrar en rango de un barrio se
		# construian todas en el mismo fotograma.
		var cerca := cam.global_position.distance_to(pos_mundo) < RANGO * (1.15 if nodo != null else 1.0)
		if cerca and nodo == null and construidas > 0:
			continue
		if cerca and nodo == null:
			construidas += 1
			entrada["nodo"] = _construye_casa(h, dir, deck_r)
			entrada["estilo_dibujado"] = estilo_de(h)
			entrada["muebles"] = {}
			entrada["firma_almacen"] = "-"
			entrada["firma_obra"] = ""
			_coloca_muebles(entrada)
			_monta_obra(entrada)
			# La propia: pide lo que hay guardado para apilarlo en el almacen.
			if bool(h.get("mio", false)):
				var red_c := get_node_or_null("/root/NetworkManager")
				if red_c != null and red_c.has_method("send_casa_cajas_pide"):
					red_c.send_casa_cajas_pide()
		elif nodo != null and bool(h.get("mio", false)):
			_pon_cajas_almacen(entrada)
		elif not cerca and nodo != null:
			_derriba(entrada)


# ------------------------------------------------------------
#  Muebles
#
#  Cada mueble es un GLB instanciado dentro de la casa, en SUS
#  coordenadas: x a la derecha, z hacia la puerta, y sobre la cubierta.
#  El giro es alrededor de la vertical y con giro 0 el frente del modelo
#  (-Z de Godot) mira al fondo de la casa. Son las mismas que usa el
#  servidor para validar, asi que colocar y dibujar no pueden desviarse.
#  No llevan colision: la casa ya es lo unico solido del sitio.
# ------------------------------------------------------------

func _coloca_muebles(entrada: Dictionary) -> void:
	var nodo: Node3D = entrada["nodo"]
	if nodo == null:
		return
	var cont := Node3D.new()
	cont.name = "Muebles"
	nodo.add_child(cont)
	for o in (entrada["datos"] as Dictionary).get("objetos", []):
		if o is Dictionary:
			_pon_mueble(entrada, o)


func _escena_de(tipo: String) -> PackedScene:
	var red := get_node_or_null("/root/NetworkManager")
	if red == null or not red.deco_catalogo.has(tipo):
		return null
	var ruta := str(red.deco_catalogo[tipo].get("modelo", ""))
	if ruta == "":
		return null
	if not _escenas.has(ruta):
		_escenas[ruta] = load(ruta) if ResourceLoader.exists(ruta) else null
	return _escenas[ruta]


func instancia_modelo(tipo: String) -> Node3D:
	var escena := _escena_de(tipo)
	if escena != null:
		var n := escena.instantiate() as Node3D
		if n != null:
			return n
	# Sin modelo -importacion pendiente, ruta rota-: una caja con las medidas
	# del catalogo, para que la pieza no desaparezca sin dejar rastro.
	var red := get_node_or_null("/root/NetworkManager")
	var mi := MeshInstance3D.new()
	var box := BoxMesh.new()
	var e: Dictionary = red.deco_catalogo.get(tipo, {}) if red else {}
	var w := float(e.get("ancho", 1.0))
	var d := float(e.get("fondo", 1.0))
	var h := float(e.get("alto", 1.0))
	box.size = Vector3(w, h, d)
	mi.mesh = box
	mi.position = Vector3(0.0, h / 2.0, 0.0)
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.9, 0.3, 0.9)
	mi.material_override = m
	var raiz := Node3D.new()
	raiz.add_child(mi)
	return raiz


func _pon_mueble(entrada: Dictionary, o: Dictionary) -> void:
	var nodo: Node3D = entrada["nodo"]
	if nodo == null or not nodo.has_node("Muebles"):
		return
	var id := str(o.get("id", ""))
	var muebles: Dictionary = entrada["muebles"]
	if muebles.has(id):
		var previo = muebles[id]
		if previo != null and is_instance_valid(previo):
			previo.queue_free()
		muebles.erase(id)
	var m := instancia_modelo(str(o.get("tipo", "")))
	m.name = "Mueble_" + id
	m.set_meta("deco_id", id)
	m.set_meta("deco_tipo", str(o.get("tipo", "")))
	m.transform = Transform3D(Basis(Vector3.UP, float(o.get("giro", 0.0))),
		Vector3(float(o.get("x", 0.0)), float(o.get("y", 0.0)), float(o.get("z", 0.0))))
	_limita_rango(m)
	nodo.get_node("Muebles").add_child(m)
	muebles[id] = m


# Los muebles se apagan solos desde lejos.
func _limita_rango(n: Node) -> void:
	if n is GeometryInstance3D:
		(n as GeometryInstance3D).visibility_range_end = RANGO_MUEBLES
		(n as GeometryInstance3D).visibility_range_end_margin = 20.0
	for h in n.get_children():
		_limita_rango(h)


func _al_cambio_deco(pid: String, casa_id: String, op: String, obj: Dictionary) -> void:
	if planet_id != "" and pid != planet_id:
		return
	if not _casas.has(casa_id):
		return
	var entrada: Dictionary = _casas[casa_id]
	if entrada["nodo"] == null:
		return   # se dibujaran enteros al construirla
	if op == "remove":
		var id := str(obj.get("id", ""))
		var muebles: Dictionary = entrada["muebles"]
		if muebles.has(id):
			var m = muebles[id]
			if m != null and is_instance_valid(m):
				m.queue_free()
			muebles.erase(id)
	else:
		_pon_mueble(entrada, obj)


# ------------------------------------------------------------
#  Obra: lo levantado a mano (ObraCasa.gd)
# ------------------------------------------------------------

func _monta_obra(entrada: Dictionary) -> void:
	var nodo = entrada["nodo"]
	if nodo == null or not is_instance_valid(nodo):
		return
	var obra := (nodo as Node).get_node_or_null("ObraCasa")
	if obra == null:
		obra = ObraCasa.new()
		obra.name = "ObraCasa"
		(nodo as Node).add_child(obra)
	# Sin cambios no se rehace: _reconcilia llega cada vez que cambia algo de la casa.
	var firma := JSON.stringify((entrada["datos"] as Dictionary).get("piezas", [])) + "@" + str((entrada["datos"] as Dictionary).get("rejilla", 0.0))
	if str(entrada.get("firma_obra", "")) == firma and obra.get_child_count() > 0:
		return
	entrada["firma_obra"] = firma
	obra.monta(entrada["datos"])


func _al_cambio_obra(pid: String, casa_id: String, _op: String, _info: Dictionary) -> void:
	if planet_id != "" and pid != "" and pid != planet_id:
		return
	if _casas.has(casa_id):
		_monta_obra(_casas[casa_id])


func _rehaz_obras() -> void:
	for id in _casas.keys():
		(_casas[id] as Dictionary)["firma_obra"] = ""
		_monta_obra(_casas[id])


# El nodo de la obra de una casa construida, o null (lo usa ObraModo).
func obra_de_casa(id: String) -> Node3D:
	var n := nodo_de_casa(id)
	return n.get_node_or_null("ObraCasa") as Node3D if n != null else null


# Los muebles que hay AHORA dibujados en una casa, por id. Lo usa el modo de
# decoracion para elegir uno apuntandolo, y los bancos para contarlos.
func muebles_de(casa_id: String) -> Dictionary:
	if not _casas.has(casa_id):
		return {}
	return _casas[casa_id]["muebles"]


func _construye_casa(h: Dictionary, dir: Vector3, deck_r: float) -> Node3D:
	var base_r := float(h.get("baseRadius", deck_r - 11.0))
	var mio: bool = bool(h.get("mio", false))
	var dueno := str(h.get("ownerName", "?"))

	var holder := Node3D.new()
	holder.name = "Vivienda_" + str(h.get("id", "?"))
	add_child(holder)
	holder.transform = marco_casa(dir, deck_r, float(h.get("giro", 0.0)))

	# Esta malla usa un StandardMaterial3D corriente con transparencia
	# desactivada -a diferencia de planet_city.gdshader, aqui el alfa del
	# color de vertice no significa nada especial-, asi que se deja en 1.
	var m := Malla.new()
	var col_mia := Color(0.62, 0.46, 0.20)
	var col_ajena := Color(0.30, 0.32, 0.36)
	var col_pared: Color = col_mia if mio else col_ajena
	var col_techo := Color(0.62, 0.58, 0.52)
	var estilo := estilo_de(h)
	var col_plataforma: Color = ESTILOS[familia_de(estilo)]["plataforma"]
	if estilo == "obra":
		return _construye_parcela(holder, h, mio, dueno)
	var cascara: PackedScene = _escena_casa(estilo) if estilo != "basica" else null

	_add_zocalo(m, maxf(deck_r - base_r, 2.0), col_plataforma)
	# Con cascara, las paredes y el techo de aqui NO se dibujan -los pone el modelo-,
	# pero siguen siendo la colision: se construyen aparte, solo para sus cajas.
	var cajas: Array
	if cascara != null:
		var solo_colision := Malla.new()
		_add_casa(solo_colision, col_pared, col_techo)
		cajas = solo_colision.cajas_colision
	else:
		_add_casa(m, col_pared, col_techo)
		cajas = m.cajas_colision
	_add_acabados(m, mio, estilo, cascara != null)

	var mi := MeshInstance3D.new()
	mi.name = "Geometria"
	mi.mesh = m.hacer_malla()
	mi.material_override = _material()
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	holder.add_child(mi)

	# Colision real: solo paredes y techo. Nada de suelo -eso lo da el
	# analitico de _suelo_bajo-, y nada del zocalo -asoma unos centimetros-.
	var cuerpo := StaticBody3D.new()
	cuerpo.name = "Estructura"
	for caja in cajas:
		var cs := CollisionShape3D.new()
		var shape := BoxShape3D.new()
		shape.size = caja["tam"]
		cs.shape = shape
		cs.position = caja["centro"]
		cuerpo.add_child(cs)
	holder.add_child(cuerpo)

	if cascara != null:
		var forma := cascara.instantiate() as Node3D
		forma.name = "Estilo"
		holder.add_child(forma)

	# Luz de dentro. La casa tiene techo y las paredes tapan al sol, asi que
	# sin esto el interior -y todo lo que se ponga en el- es un pozo negro
	# aunque fuera sea de dia. Sin sombras: es una bombilla de ambiente, no
	# una fuente que haya que ocluir, y una casa amueblada ya cuesta bastante.
	var luz := OmniLight3D.new()
	luz.name = "LuzInterior"
	luz.position = Vector3(0.0, ALTO_PARED - 0.4, 0.0)
	luz.omni_range = 11.0
	luz.omni_attenuation = 0.7
	luz.light_energy = ENERGIA_SIN_SOMBRAS if not _sombras() else ENERGIA_CON_SOMBRAS
	luz.light_color = Color(1.0, 0.92, 0.78)
	luz.shadow_enabled = false
	holder.add_child(luz)

	# Sombras de los muebles: un foco en el techo que mira al suelo y SI proyecta
	# sombra -un solo mapa de sombras, no seis como una omni-. Se puede apagar en
	# los ajustes de imagen (F10); encendido, la omni de arriba baja de energia
	# para que la habitacion no quede mas clara que antes. Con la casa lejos se
	# desvanece solo, para no pagar sombras que nadie ve.
	var foco := SpotLight3D.new()
	foco.name = "LuzSombra"
	foco.position = Vector3(0.0, ALTO_PARED - 0.25, 0.0)
	foco.rotation_degrees = Vector3(-90.0, 0.0, 0.0)
	foco.spot_angle = 84.0
	foco.spot_range = 9.0
	foco.spot_attenuation = 0.6
	foco.light_energy = 2.2
	foco.light_color = Color(1.0, 0.92, 0.78)
	foco.shadow_enabled = true
	foco.shadow_bias = 0.04
	foco.shadow_normal_bias = 1.0
	foco.distance_fade_enabled = true
	foco.distance_fade_begin = 30.0
	foco.distance_fade_shadow = 25.0
	foco.distance_fade_length = 15.0
	foco.visible = _sombras()
	holder.add_child(foco)

	# Farol sobre la puerta: de noche y de lejos es lo que dice por donde se entra.
	var farol := OmniLight3D.new()
	farol.name = "LuzPuerta"
	farol.position = Vector3(0.0, PUERTA_ALTO + 0.35, FONDO * 0.5 + 0.7)
	farol.omni_range = 7.0
	farol.omni_attenuation = 0.9
	farol.light_energy = 1.8
	farol.light_color = Color(1.0, 0.86, 0.55)
	farol.shadow_enabled = false
	holder.add_child(farol)

	var rotulo := Label3D.new()
	rotulo.text = ("🏠 Tu casa" if mio else tr("🏠 Casa de ") + dueno)
	rotulo.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	rotulo.font_size = 64
	rotulo.outline_size = 16
	rotulo.modulate = Color(1.0, 0.92, 0.68) if mio else Color(0.82, 0.85, 0.90)
	rotulo.outline_modulate = Color(0.0, 0.0, 0.0, 0.9)
	# Del mismo tamaño en pantalla a cualquier distancia: con letras de 25 m (pixel_size
	# 0.35 sin fijar) de cerca tapaban la casa entera.
	rotulo.fixed_size = true
	rotulo.pixel_size = 0.0008
	rotulo.no_depth_test = false
	rotulo.position = Vector3(0.0, ALTO_PARED + TECHO_GROSOR + 2.2, 0.0)
	rotulo.visibility_range_begin = 30.0
	rotulo.visibility_range_end = RANGO
	holder.add_child(rotulo)

	_monta_almacen(holder, mio)

	return holder


# La parcela vacia (estilo obra): ni caja, ni luces de dentro, ni farol de puerta. Lo que se
# levante lo pone ObraCasa; aqui solo el rotulo, unas estacas en las esquinas de la zona
# allanada para ver hasta donde se puede construir, y el almacen de cajas.
func _construye_parcela(holder: Node3D, h: Dictionary, mio: bool, dueno: String) -> Node3D:
	var m := Malla.new()
	var r := float(h.get("platformRadius", 20.0)) - 0.3
	var col := Color(0.95, 0.74, 0.12) if mio else Color(0.6, 0.62, 0.66)
	for k in range(16):
		var a := TAU * k / 16.0
		m.caja(Vector3(cos(a) * r, 0.35, sin(a) * r), Vector3(0.12, 0.7, 0.12), col)
	var mi := MeshInstance3D.new()
	mi.name = "Geometria"
	mi.mesh = m.hacer_malla()
	mi.material_override = _material()
	holder.add_child(mi)
	var rotulo := Label3D.new()
	rotulo.text = ("🏗 Tu parcela" if mio else tr("🏗 Parcela de ") + dueno)
	rotulo.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	rotulo.font_size = 64
	rotulo.outline_size = 16
	rotulo.modulate = Color(1.0, 0.92, 0.68) if mio else Color(0.82, 0.85, 0.90)
	rotulo.outline_modulate = Color(0.0, 0.0, 0.0, 0.9)
	rotulo.fixed_size = true
	rotulo.pixel_size = 0.0008
	rotulo.position = Vector3(0.0, 6.0, 0.0)
	rotulo.visibility_range_begin = 30.0
	rotulo.visibility_range_end = RANGO
	holder.add_child(rotulo)
	_monta_almacen(holder, mio)
	return holder


# Los palés y las marcas del suelo del almacen (en todas las casas: es parte de la parcela) y, en
# la propia, un nodo "Cajas" que se rellena con lo guardado (_pon_cajas_almacen).
func _monta_almacen(holder: Node3D, mio: bool) -> void:
	var raiz := Node3D.new()
	raiz.name = "Almacen"
	holder.add_child(raiz)
	var m := Malla.new()
	var z := almacen_zona()
	var amarillo := Color(0.95, 0.74, 0.12)
	var madera := Color(0.55, 0.40, 0.24)
	var y_linea := 0.035
	var gr := 0.12
	# Marco amarillo pintado en la cubierta, como el de un muelle.
	m.caja(Vector3((z[0] + z[1]) * 0.5, y_linea, z[2] + gr * 0.5), Vector3(z[1] - z[0], 0.02, gr), amarillo)
	m.caja(Vector3((z[0] + z[1]) * 0.5, y_linea, z[3] - gr * 0.5), Vector3(z[1] - z[0], 0.02, gr), amarillo)
	m.caja(Vector3(z[0] + gr * 0.5, y_linea, (z[2] + z[3]) * 0.5), Vector3(gr, 0.02, z[3] - z[2]), amarillo)
	m.caja(Vector3(z[1] - gr * 0.5, y_linea, (z[2] + z[3]) * 0.5), Vector3(gr, 0.02, z[3] - z[2]), amarillo)
	# Un palé por hueco del suelo: tres tablas sobre tres tacos.
	for i in range(ALMACEN_COLS * ALMACEN_FILAS):
		var p := almacen_hueco(i)
		for t in [-0.4, 0.0, 0.4]:
			m.caja(Vector3(p.x + t, 0.035, p.z), Vector3(0.18, 0.07, 1.2), madera.darkened(0.25))
			m.caja(Vector3(p.x, 0.11, p.z + t), Vector3(1.2, 0.08, 0.32), madera)
	var mi := MeshInstance3D.new()
	mi.name = "Pales"
	mi.mesh = m.hacer_malla()
	mi.material_override = _material()
	mi.visibility_range_end = RANGO_MUEBLES
	raiz.add_child(mi)
	var cartel := Label3D.new()
	cartel.text = "ALMACÉN"
	cartel.font_size = 48
	cartel.outline_size = 10
	cartel.pixel_size = 0.012
	cartel.modulate = amarillo
	cartel.position = Vector3(0.0, 0.03, z[3] + 0.35)
	cartel.rotation_degrees = Vector3(-90.0, 0.0, 0.0)
	cartel.visibility_range_end = RANGO_MUEBLES
	raiz.add_child(cartel)
	if mio:
		var cajas := Node3D.new()
		cajas.name = "Cajas"
		raiz.add_child(cajas)


# Deja las cajas dibujadas iguales a las guardadas: una por hueco, en el orden en que llegan, y una
# colision por pila para no atravesarlas caminando.
func _pon_cajas_almacen(entrada: Dictionary) -> void:
	var nodo = entrada["nodo"]
	if nodo == null or not is_instance_valid(nodo) or not (nodo as Node3D).has_node("Almacen/Cajas"):
		return
	var red := get_node_or_null("/root/NetworkManager")
	if red == null:
		return
	var lista: Array = red.get("cajas_casa") if red.get("cajas_casa") != null else []
	var firma := ""
	for c in lista:
		if c is Dictionary:
			firma += str(c.get("id", "")) + ","
	if str(entrada.get("firma_almacen", "-")) == firma:
		return
	entrada["firma_almacen"] = firma
	var cajas: Node3D = (nodo as Node3D).get_node("Almacen/Cajas")
	for h in cajas.get_children():
		h.queue_free()
	var modelos: GDScript = load(RUTA_MODELOS_CAJA)
	var por_nivel := ALMACEN_COLS * ALMACEN_FILAS
	var altos := {}
	var n := 0
	for c in lista:
		if not (c is Dictionary) or n >= por_nivel * ALMACEN_NIVELES:
			continue
		var caja: Node3D = modelos.instancia(c)
		caja.position = almacen_hueco(n)
		caja.set_meta("caja_id", str(c.get("id", "")))
		_limita_rango(caja)
		cajas.add_child(caja)
		altos[n % por_nivel] = int(altos.get(n % por_nivel, 0)) + 1
		n += 1
	var cuerpo := StaticBody3D.new()
	cuerpo.name = "Pilas"
	for k in altos:
		var cs := CollisionShape3D.new()
		var forma := BoxShape3D.new()
		var alto := ALMACEN_PALE + int(altos[k]) * ALMACEN_ALTO_CAJA
		forma.size = Vector3(1.05, alto, 1.05)
		cs.shape = forma
		cs.position = almacen_hueco(k) + Vector3(0.0, alto * 0.5 - ALMACEN_PALE, 0.0)
		cuerpo.add_child(cs)
	cajas.add_child(cuerpo)


# El marco de una casa en coordenadas del PLANETA: origen en dir * cota, +Y hacia
# fuera y girada `giro` radianes alrededor de la vertical (con giro 0, la base de
# siempre: la misma que una ciudad). Lo usan tambien el fantasma de la vista
# cenital (ColocarCasa.gd) y los bancos: lo que se previsualiza es lo que queda.
static func marco_casa(dir: Vector3, cota: float, giro: float) -> Transform3D:
	var up := dir.normalized()
	var seed_axis := Vector3.UP if absf(up.y) < 0.9 else Vector3.RIGHT
	var right := seed_axis.cross(up).normalized()
	var fwd := up.cross(right)
	return Transform3D(Basis(right, up, fwd) * Basis(Vector3.UP, giro), up * cota)


# El zocalo: un bloque de piedra bajo las paredes que asoma ZOCALO_ALTO sobre el
# terreno allanado y baja `hondo` metros, enterrado. Sustituye a la losa gris de
# antes: la casa ya no flota sobre un disco, se apoya en el suelo.
func _add_zocalo(m: Malla, hondo: float, col: Color) -> void:
	var ancho := ANCHO + GROSOR + ZOCALO_VUELO * 2.0
	var fondo := FONDO + GROSOR + ZOCALO_VUELO * 2.0
	m.caja(Vector3(0.0, (ZOCALO_ALTO - hondo) * 0.5, 0.0), Vector3(ancho, ZOCALO_ALTO + hondo, fondo), col)


# La casa en si: cuatro paredes -la delantera con un hueco de puerta-
# y un techo con vuelo. Cada caja se registra dos veces: una en la
# malla visual y otra (salvo la puerta) en cajas_colision.
func _add_casa(m: Malla, col_pared: Color, col_techo: Color) -> void:
	var hp := ALTO_PARED * 0.5

	m.caja_solida(Vector3(0.0, hp, -FONDO * 0.5), Vector3(ANCHO + GROSOR, ALTO_PARED, GROSOR), col_pared)
	m.caja_solida(Vector3(-ANCHO * 0.5, hp, 0.0), Vector3(GROSOR, ALTO_PARED, FONDO), col_pared)
	m.caja_solida(Vector3(ANCHO * 0.5, hp, 0.0), Vector3(GROSOR, ALTO_PARED, FONDO), col_pared)

	var lado_ancho := (ANCHO - PUERTA_ANCHO) * 0.5
	var lado_x := (ANCHO + PUERTA_ANCHO) * 0.25
	m.caja_solida(Vector3(-lado_x, hp, FONDO * 0.5), Vector3(lado_ancho, ALTO_PARED, GROSOR), col_pared)
	m.caja_solida(Vector3(lado_x, hp, FONDO * 0.5), Vector3(lado_ancho, ALTO_PARED, GROSOR), col_pared)
	var dintel_alto := ALTO_PARED - PUERTA_ALTO
	if dintel_alto > 0.05:
		m.caja_solida(Vector3(0.0, PUERTA_ALTO + dintel_alto * 0.5, FONDO * 0.5),
			Vector3(ANCHO + GROSOR, dintel_alto, GROSOR), col_pared)

	m.caja_solida(Vector3(0.0, ALTO_PARED + TECHO_GROSOR * 0.5, 0.0),
		Vector3(ANCHO + TECHO_VUELO * 2.0, TECHO_GROSOR, FONDO + TECHO_VUELO * 2.0), col_techo)


# Lo que no es estructura, solo para que se lea: suelo de madera dentro, marco
# oscuro y un camino claro hasta la puerta. Es visual (sin colision, y a un
# centimetro de la cubierta): el suelo de verdad sigue siendo el analitico.
func _add_acabados(m: Malla, mio: bool, estilo: String = "basica", con_cascara: bool = false) -> void:
	var col_suelo: Color = ESTILOS[familia_de(estilo)]["suelo"]
	var col_marco := Color(0.26, 0.15, 0.07) if mio else Color(0.16, 0.17, 0.20)
	var col_camino: Color = ESTILOS[familia_de(estilo)]["camino"]
	if estilo == "basica" and not mio:
		col_camino = Color(0.5, 0.52, 0.56)
	m.caja(Vector3(0.0, ZOCALO_ALTO + 0.005, 0.0), Vector3(ANCHO - GROSOR, 0.01, FONDO - GROSOR), col_suelo)
	var z := FONDO * 0.5
	var f := 0.16
	if con_cascara:
		# El marco de la puerta lo trae el modelo.
		m.caja(Vector3(0.0, 0.02, z + 2.6), Vector3(PUERTA_ANCHO + 0.6, 0.04, 5.0), col_camino)
		return
	m.caja(Vector3(-PUERTA_ANCHO * 0.5 - f * 0.5, PUERTA_ALTO * 0.5, z + GROSOR * 0.5 + 0.02), Vector3(f, PUERTA_ALTO, 0.06), col_marco)
	m.caja(Vector3(PUERTA_ANCHO * 0.5 + f * 0.5, PUERTA_ALTO * 0.5, z + GROSOR * 0.5 + 0.02), Vector3(f, PUERTA_ALTO, 0.06), col_marco)
	m.caja(Vector3(0.0, PUERTA_ALTO + f * 0.5, z + GROSOR * 0.5 + 0.02), Vector3(PUERTA_ANCHO + f * 2.0, f, 0.06), col_marco)
	m.caja(Vector3(0.0, 0.02, z + 2.6), Vector3(PUERTA_ANCHO + 0.6, 0.04, 5.0), col_camino)


# La cascara de un estilo, o null si no hay modelo (importacion pendiente, ruta rota).
func _escena_casa(estilo: String) -> PackedScene:
	var ruta := "res://assets/casas/%s.glb" % estilo
	if _escenas.has(ruta):
		return _escenas[ruta]
	var ps: PackedScene = null
	if ResourceLoader.exists(ruta):
		ps = load(ruta) as PackedScene
	_escenas[ruta] = ps
	return ps


func _material() -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 0.9
	return mat


# Acumulador de malla, igual que el de PlanetCity.Malla, mas una lista
# de cajas para la colision. No hace falta hilo aparte: una casa son
# unas pocas decenas de vertices, muy por debajo de lo que tarda una
# ciudad en montarse.
class Malla:
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var c := PackedColorArray()
	var i := PackedInt32Array()
	var cajas_colision: Array = []

	func push(pos: Vector3, nrm: Vector3, col: Color) -> int:
		var idx := v.size()
		v.append(pos)
		n.append(nrm)
		c.append(col)
		return idx

	func tri(a: int, b: int, d: int) -> void:
		i.append(a); i.append(b); i.append(d)

	func caja(centro: Vector3, tam: Vector3, col: Color) -> void:
		var h := tam * 0.5
		var caras := [
			[Vector3(0, 1, 0), [Vector3(-h.x, h.y, -h.z), Vector3(-h.x, h.y, h.z), Vector3(h.x, h.y, h.z), Vector3(h.x, h.y, -h.z)]],
			[Vector3(0, -1, 0), [Vector3(-h.x, -h.y, -h.z), Vector3(h.x, -h.y, -h.z), Vector3(h.x, -h.y, h.z), Vector3(-h.x, -h.y, h.z)]],
			[Vector3(0, 0, 1), [Vector3(-h.x, -h.y, h.z), Vector3(h.x, -h.y, h.z), Vector3(h.x, h.y, h.z), Vector3(-h.x, h.y, h.z)]],
			[Vector3(0, 0, -1), [Vector3(h.x, -h.y, -h.z), Vector3(-h.x, -h.y, -h.z), Vector3(-h.x, h.y, -h.z), Vector3(h.x, h.y, -h.z)]],
			[Vector3(1, 0, 0), [Vector3(h.x, -h.y, h.z), Vector3(h.x, -h.y, -h.z), Vector3(h.x, h.y, -h.z), Vector3(h.x, h.y, h.z)]],
			[Vector3(-1, 0, 0), [Vector3(-h.x, -h.y, -h.z), Vector3(-h.x, -h.y, h.z), Vector3(-h.x, h.y, h.z), Vector3(-h.x, h.y, -h.z)]],
		]
		for cara in caras:
			var nrm: Vector3 = cara[0]
			var base := v.size()
			for punto in cara[1]:
				push(centro + punto, nrm, col)
			# Bobinado horario visto desde fuera, igual que PlanetCity: al
			# reves, la caja se ve hueca desde dentro.
			tri(base, base + 2, base + 1)
			tri(base, base + 3, base + 2)

	# Una caja visual Y con colision real: registra la misma caja en
	# cajas_colision. Se usa para todo lo que un jugador no puede
	# atravesar -paredes, dintel, techo-.
	func caja_solida(centro: Vector3, tam: Vector3, col: Color) -> void:
		caja(centro, tam, col)
		cajas_colision.append({"centro": centro, "tam": tam})

	func hacer_malla() -> ArrayMesh:
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = v
		arrays[Mesh.ARRAY_NORMAL] = n
		arrays[Mesh.ARRAY_COLOR] = c
		arrays[Mesh.ARRAY_INDEX] = i
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		return mesh
