extends Node3D

# ============================================================
#  CIRCUITOS DE CARRERAS DE SPEEDERS (lo que se ve)
#
#  Los circuitos de un planeta. NO se generan aqui: el servidor
#  (server/carreras.js y carreras_mundo.js) manda cada uno resuelto -su sitio,
#  el marco local ex/n/ez, la cota del centro y el PLANO: la pista cada 10 m
#  con su cota, las puertas, la parrilla, los arcos, las rocas, las agujas y
#  el decorado-. Aqui se monta, por pasos (un trozo por fotograma, para no dar
#  tirones), cuando la camara se acerca a RANGO:
#
#    PISTA     una cinta pegada al terreno del color del suelo pisado, con
#              rodadas (shaders/circuito_pista); balizas a los dos lados y
#              flechas antes de las curvas cerradas.
#    PUERTAS   dos postes con una barra de luz; la siguiente del que corre,
#              en verde (marca_puerta, lo pide CarreraHUD).
#    PORTICO   de salida y meta, con el semaforo de cinco luces.
#    ARCOS     de roca, mallas hechas aqui (un tubo con ruido) con la roca
#              del circuito (shaders/circuito_roca); los dobles con su pilar.
#    ROCAS     las de RockForm (VegetacionMallas), grandes, en las chicanes y
#              por fuera de las curvas; agujas en las rectas de los dificiles.
#    GRADAS    de chatarra, madera o metal segun el sitio, con toldo y
#              publico que se agita al pasar los speeders.
#    BOXES     carpas con speeders aparcados y trastos del kit de las bases.
#    BANDERINES en la recta y en las curvas con grada.
#
#  Lo que se pinta encaja con el suelo porque es la misma cuenta: la cota de
#  la pista viene del servidor y lo demas se asienta con PlanetTerrain, el
#  relieve que dibuja el parche. La pista se veda a la vegetacion
#  (PlanetSurface.set_corredores).
#
#  LOS DE LA CASA corren con Speeder.gd en modo `remoto` (como los de otros
#  jugadores): de cada s_carrera_estado sale su distancia recorrida, su lado
#  y su velocidad; aqui se extrapola entre mensajes y se asientan en el suelo.
#
#  El holder de cada circuito es hijo del contenedor del planeta, en
#  coordenadas locales: origen en n * deckRadius, base Basis(ex, n, ez), como
#  las bases del desierto.
# ============================================================

const SPEEDER := preload("res://scripts/Speeder.gd")
const BASE := preload("res://scripts/BaseDesierto.gd")
const AMBIENTE := preload("res://scripts/AmbientePlaneta.gd")
const SH_PISTA := preload("res://shaders/circuito_pista.gdshader")
const SH_ROCA := preload("res://shaders/circuito_roca.gdshader")
const SH_BANDERIN := preload("res://shaders/circuito_banderin.gdshader")
const SH_PUBLICO := preload("res://shaders/circuito_publico.gdshader")

const RANGO := 7000.0
const RANGO_FUERA := 8000.0
# Los de la casa, solo cerca (se ven en la pantalla y el mapa igual).
const RANGO_PILOTOS := 3500.0
var _reloj := 0.0
# Lo pequeño deja de dibujarse lejos.
const LEJOS_DETALLE := 1500.0
const LEJOS_PUBLICO := 700.0
# Sin noticias de una carrera tanto rato, sus pilotos se van.
const ESTADO_CADUCA := 3.0

# Cada kit: el suelo pisado, la roca, la estructura de gradas y boxes, las telas.
# OJO: con el sol del juego un albedo de 0,5 ya sale blanco (como en las bases
# del desierto): la roca va oscura y saturada para que se lea su color.
const KITS := {
	"desierto": {"pista": Color(0.5, 0.36, 0.23), "rodada": Color(0.36, 0.25, 0.16), "roca": Color(0.4, 0.17, 0.065),
		"veta": Color(0.22, 0.075, 0.03), "estructura": Color(0.32, 0.17, 0.09), "telas": [Color(0.9, 0.45, 0.12),
		Color(0.75, 0.15, 0.1), Color(0.92, 0.85, 0.7), Color(0.1, 0.55, 0.55)], "estratos": 1.0, "chatarra": true, "rebote": 0.4},
	"hielo": {"pista": Color(0.72, 0.77, 0.84), "rodada": Color(0.55, 0.6, 0.7), "roca": Color(0.55, 0.6, 0.68),
		"veta": Color(0.4, 0.45, 0.55), "estructura": Color(0.48, 0.5, 0.54), "telas": [Color(0.15, 0.35, 0.8),
		Color(0.9, 0.92, 0.95), Color(0.95, 0.5, 0.1), Color(0.2, 0.2, 0.25)], "estratos": 0.4},
	"volcanico": {"pista": Color(0.13, 0.12, 0.11), "rodada": Color(0.07, 0.06, 0.06), "roca": Color(0.17, 0.15, 0.15),
		"veta": Color(0.3, 0.12, 0.08), "estructura": Color(0.2, 0.2, 0.22), "telas": [Color(0.85, 0.15, 0.08),
		Color(0.95, 0.75, 0.1), Color(0.12, 0.12, 0.12), Color(0.9, 0.9, 0.9)], "estratos": 0.5},
	"templado": {"pista": Color(0.36, 0.28, 0.19), "rodada": Color(0.25, 0.19, 0.13), "roca": Color(0.32, 0.3, 0.27),
		"veta": Color(0.22, 0.2, 0.18), "estructura": Color(0.42, 0.3, 0.2), "telas": [Color(0.15, 0.55, 0.25),
		Color(0.92, 0.92, 0.88), Color(0.95, 0.75, 0.15), Color(0.8, 0.2, 0.15)], "estratos": 0.3},
}
const ROPA := [Color(0.8, 0.2, 0.15), Color(0.2, 0.4, 0.8), Color(0.9, 0.75, 0.2), Color(0.25, 0.6, 0.3),
	Color(0.85, 0.85, 0.8), Color(0.3, 0.3, 0.32), Color(0.6, 0.3, 0.6), Color(0.9, 0.5, 0.15), Color(0.5, 0.35, 0.25)]
# Rocas de RockForm por tipo de obstaculo (VegetacionMallas.ROCAS_RF).
const ROCAS := ["bloque_a_low", "canto_a_low", "canto_b_low", "canto_c_low", "frag_a_low", "pico_a_low", "losa_b_low"]
const AGUJAS := ["aguja_a_low", "columna_a_low", "columna_b_low"]

var planet_radius: float = 7000.0
var terrain_seed: float = 0.0
var sea_level: float = 0.0
var planet_id: String = ""
## El planeta (ShipController): su superficie, la linea de nieve, sus biomas.
var planeta: Node3D = null

## RETRANSMISION (RetransmisionCarrera.gd, la cantina): el circuito montado en un mundo aparte, dentro de
## un SubViewport, para las camaras de la tele. Hay que ponerlo ANTES de meterlo en el arbol: asi no entra
## en el grupo "circuitos_carreras" (la HUD buscaria en el al piloto, con coordenadas de otro mundo), sus
## pilotos no van al grupo "speeder_carrera", y se pintan tambien los jugadores (aqui no se ven de otro modo).
var retransmision := false
## El sol de ese otro mundo (si no, el del juego, /root/Main/StarLight).
var estrella: DirectionalLight3D = null

var _circ: Dictionary = {}   # id -> entrada (ver _entrada)
# Los materiales de roca montados: se les dice cuanto sol hay (rebote de la arena).
var _mats_roca: Array = []
var _sol_t := 0.0
# Los focos: solo de noche (de dia no se notan y cuestan, sobre todo con mucha vegetacion).
var _luces_noche: Array = []
var _de_dia := true

static var _mat_rf: Dictionary = {}
static var _malla_publico: ArrayMesh = null
static var _tex_flecha: ImageTexture = null
static var _tex_cuadros: ImageTexture = null
static var _modelo_speeder: PackedScene = null
static var _hud: CanvasLayer = null


func _ready() -> void:
	if not retransmision:
		add_to_group("circuitos_carreras")
	# La HUD de las carreras: una para todo el juego.
	if not is_instance_valid(_hud):
		_hud = load("res://scripts/CarreraHUD.gd").new()
		get_tree().root.add_child.call_deferred(_hud)
	var red := get_node_or_null("/root/NetworkManager")
	if red and red.has_signal("carrera_estado"):
		red.carrera_estado.connect(_al_estado)


func setup(p_radius: float, lista: Array, p_seed: float, p_mar: float, p_planeta: Node3D = null) -> void:
	planet_radius = p_radius
	terrain_seed = p_seed
	sea_level = p_mar
	planeta = p_planeta
	actualiza(lista)


func actualiza(lista: Array) -> void:
	var vigentes := {}
	for c in lista:
		if not (c is Dictionary):
			continue
		var id := str(c.get("id", ""))
		if id == "":
			continue
		vigentes[id] = true
		if _circ.has(id):
			(_circ[id] as Dictionary)["datos"] = c
		else:
			_circ[id] = _entrada(c)
	for id in _circ.keys():
		if not vigentes.has(id):
			_desmonta(_circ[id])
			_circ.erase(id)
	_veda_vegetacion()


## Lo que se sabe de cada circuito ya preparado (pista en arrays, marco).
func _entrada(c: Dictionary) -> Dictionary:
	var pl: Dictionary = c.get("plano", {})
	var pts := PackedVector3Array()
	for q in pl.get("pista", []):
		pts.append(Vector3(float(q[0]), float(q[1]), float(q[2])))
	var n := pts.size()
	var tans := PackedVector3Array()
	var k := PackedFloat32Array()
	tans.resize(n)
	k.resize(n)
	for i in n:
		var a := pts[(i - 1 + n) % n]
		var b := pts[(i + 1) % n]
		var t := Vector3(b.x - a.x, 0.0, b.z - a.z).normalized()
		tans[i] = t
	for i in n:
		var t0 := tans[(i - 1 + n) % n]
		var t1 := tans[(i + 1) % n]
		var der := Vector3(-tans[i].z, 0.0, tans[i].x)
		var paso := float(pl.get("paso", 10.0))
		k[i] = (t1 - t0).dot(der) / (2.0 * paso)
	var B := BASE.base_de(c)
	return {
		"datos": c, "nodo": null, "obra": false,
		"pts": pts, "tans": tans, "k": k, "n": n,
		"paso": float(pl.get("paso", 10.0)), "L": float(n) * float(pl.get("paso", 10.0)),
		"ancho": float(pl.get("ancho", 26.0)),
		"B": B, "O": BASE.origen_de(c),
		"puertas": [], "marcada": -2, "gradas": [], "semaforo": [],
		"estado": {}, "estado_t": -100.0, "pilotos": {},
	}


func _desmonta(e: Dictionary) -> void:
	for id in (e["pilotos"] as Dictionary).keys():
		var sp = e["pilotos"][id]["sp"]
		if is_instance_valid(sp):
			(sp as Node).queue_free()
	(e["pilotos"] as Dictionary).clear()
	var n = e["nodo"]
	if n != null and is_instance_valid(n):
		(n as Node).queue_free()
	e["nodo"] = null
	e["puertas"] = []
	e["gradas"] = []
	e["semaforo"] = []
	e["marcada"] = -2


# La pista, vedada a arboles y rocas del sembrado.
func _veda_vegetacion() -> void:
	if not is_instance_valid(planeta):
		return
	var ps = planeta.get("planet_surface")
	if not (ps is Node3D) or not is_instance_valid(ps) or not ps.has_method("set_corredores"):
		return
	var lista: Array = []
	var firma := ""
	for id in _circ.keys():
		var e: Dictionary = _circ[id]
		var dirs := PackedVector3Array()
		var B: Basis = e["B"]
		var O: Vector3 = e["O"]
		for p in (e["pts"] as PackedVector3Array):
			dirs.append((B * p + O).normalized())
		# Las gradas y los boxes, tambien despejados.
		var zonas: Array = []
		var pl: Dictionary = (e["datos"] as Dictionary).get("plano", {})
		for d in pl.get("deco", []):
			if not (d is Dictionary) or d.get("x") == null:
				continue
			var tipo := str(d.get("tipo", ""))
			if tipo != "grada" and tipo != "boxes":
				continue
			var largo := float(d.get("largo", 30.0))
			var s0 := float(d.get("i", 0.0)) * float(e["paso"])
			var t := rumbo_local(e, s0)
			var c0 := Vector3(float(d["x"]), 0.0, float(d["z"]))
			var lado := float(d.get("lado", 1.0))
			var fuera := Vector3(-t.z, 0.0, t.x) * lado
			var pasos := maxi(1, int(largo / 16.0))
			for k in pasos + 1:
				var q := c0 + t * lerpf(-largo * 0.5, largo * 0.5, float(k) / pasos) + fuera * 6.0
				zonas.append([(B * q + O).normalized(), 16.0])
		lista.append({"puntos": dirs, "medio": float(e["ancho"]) * 0.5 + 9.0, "zonas": zonas})
		firma += id + ";"
	ps.set_corredores(lista, firma)


# ------------------------------------------------------------
#  Para la HUD
# ------------------------------------------------------------

func entradas() -> Array:
	return _circ.values()


func entrada(id: String) -> Dictionary:
	return _circ.get(id, {})


## El circuito cuya zona (su radio mas `margen`) contiene `pos` (global), o {}.
func circuito_en(pos: Vector3, margen: float = 300.0) -> Dictionary:
	var mejor: Dictionary = {}
	var md := INF
	for e in _circ.values():
		var l := _a_holder(e, pos)
		var d := Vector2(l.x, l.z).length()
		if d < float((e["datos"] as Dictionary).get("radio", 1500)) + margen and absf(l.y) < 600.0 and d < md:
			md = d
			mejor = e
	return mejor


## Un punto (global) de la pista a `s` metros de la linea y `lat` a la derecha.
func en_pista(e: Dictionary, s: float, lat: float = 0.0, alto: float = 0.0) -> Vector3:
	var p := punto_local(e, s, lat)
	return _a_global(e, p + Vector3.UP * alto)


## El rumbo (global) de la pista a `s` metros.
func rumbo_en(e: Dictionary, s: float) -> Vector3:
	var u := fposmod(s, float(e["L"])) / float(e["paso"])
	var n: int = e["n"]
	var i := int(u) % n
	var t: Vector3 = (e["tans"][i] as Vector3).lerp(e["tans"][(i + 1) % n], u - floorf(u)).normalized()
	return (_global_basis(e) * t).normalized()


## Donde cae `pos` (global) en la pista: {s, lat, dist} (como carreras_juego.proyecta).
func proyecta(e: Dictionary, pos: Vector3) -> Dictionary:
	var l := _a_holder(e, pos)
	var pts: PackedVector3Array = e["pts"]
	var mejor := 0
	var md := INF
	for i in pts.size():
		var d := Vector2(l.x - pts[i].x, l.z - pts[i].z).length_squared()
		if d < md:
			md = d
			mejor = i
	var t: Vector3 = e["tans"][mejor]
	var dx := l.x - pts[mejor].x
	var dz := l.z - pts[mejor].z
	var a := dx * t.x + dz * t.z
	var s := fposmod(mejor * float(e["paso"]) + a, float(e["L"]))
	return {"s": s, "lat": dx * -t.z + dz * t.x, "dist": sqrt(md)}


## La puerta que toca resaltar (indice en plano.puertas; -1: ninguna).
func marca_puerta(e: Dictionary, idx: int) -> void:
	if int(e["marcada"]) == idx:
		return
	e["marcada"] = idx
	var lista: Array = e["puertas"]
	for k in lista.size():
		var g: Dictionary = lista[k]
		var mat: Material = _mat_luz(Color(0.25, 1.0, 0.35), 3.2) if k == idx else _mat_luz(Color(1.0, 0.62, 0.15), 1.2)
		for mi in g["luces"]:
			if is_instance_valid(mi):
				(mi as MeshInstance3D).material_override = mat


func _global_basis(e: Dictionary) -> Basis:
	var B: Basis = e["B"]
	return global_transform.basis * B


func _a_global(e: Dictionary, p: Vector3) -> Vector3:
	var B: Basis = e["B"]
	var O: Vector3 = e["O"]
	return global_transform * (B * p + O)


func _a_holder(e: Dictionary, g: Vector3) -> Vector3:
	var B: Basis = e["B"]
	var O: Vector3 = e["O"]
	return B.transposed() * (global_transform.affine_inverse() * g - O)


# ------------------------------------------------------------
#  El suelo
# ------------------------------------------------------------

## La cota del terreno bajo (x, z) del marco del circuito, en ese marco.
func _suelo(e: Dictionary, x: float, z: float) -> float:
	var B: Basis = e["B"]
	var O: Vector3 = e["O"]
	var q := B * Vector3(x, 0.0, z) + O
	var dir := q.normalized()
	var r := PlanetTerrain.surface_radius(dir, planet_radius, terrain_seed, sea_level)
	return (B.transposed() * (dir * r - O)).y


## Un punto de la pista en el marco del circuito (la cota, del suelo).
func punto_local(e: Dictionary, s: float, lat: float) -> Vector3:
	var pts: PackedVector3Array = e["pts"]
	var tans: PackedVector3Array = e["tans"]
	var n: int = e["n"]
	var u := fposmod(s, float(e["L"])) / float(e["paso"])
	var i := int(u) % n
	var j := (i + 1) % n
	var f := u - floorf(u)
	var c := pts[i].lerp(pts[j], f)
	if absf(lat) < 0.01:
		return c
	var t := tans[i].lerp(tans[j], f).normalized()
	var p := c + Vector3(-t.z, 0.0, t.x) * lat
	p.y = _suelo(e, p.x, p.z)
	return p


# ------------------------------------------------------------
#  Montar y desmontar con la distancia
# ------------------------------------------------------------

func _process(delta: float) -> void:
	# El reloj de la caducidad del estado: el del motor (el render del modo director va a paso
	# fijo, mas despacio que la pared, y con la pared los de la casa caducaban entre mensajes).
	_reloj += delta
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	_sol_t -= delta
	if _sol_t <= 0.0:
		_sol_t = 1.0
		_actualiza_sol()
	var ahora := Time.get_ticks_msec() / 1000.0
	for id in _circ.keys():
		var e: Dictionary = _circ[id]
		var centro := _a_global(e, Vector3.ZERO)
		var d := cam.global_position.distance_to(centro)
		var nodo = e["nodo"]
		if nodo == null and not bool(e["obra"]) and d < RANGO:
			_construye(e)
		elif nodo != null and d > RANGO_FUERA:
			_desmonta(e)
		if e["nodo"] != null:
			_pilotos(e, delta, ahora, cam, d)
			_semaforo(e, ahora)
			_animo(e, delta)


## Cuanto sol hay en los circuitos de este planeta (para el rebote de la arena).
func _actualiza_sol() -> void:
	_mats_roca = _mats_roca.filter(func(m): return m != null and m.get_reference_count() > 1)
	_luces_noche = _luces_noche.filter(func(l): return is_instance_valid(l))
	if _circ.is_empty():
		return
	var sol := estrella if is_instance_valid(estrella) else get_node_or_null("/root/Main/StarLight") as DirectionalLight3D
	if sol == null:
		return
	var al_sol := sol.global_transform.basis.z.normalized()
	var e: Dictionary = _circ.values()[0]
	var arriba: Vector3 = (global_transform.basis * (e["O"] as Vector3)).normalized()
	var dia := smoothstep(-0.05, 0.35, arriba.dot(al_sol))
	var de_dia := dia > 0.5
	if de_dia != _de_dia or _luces_noche.any(func(l): return l.visible == de_dia):
		_de_dia = de_dia
		for l in _luces_noche:
			(l as Light3D).visible = not de_dia
	for m in _mats_roca:
		(m as ShaderMaterial).set_shader_parameter("luz_dia", dia)


# ------------------------------------------------------------
#  La obra (por pasos)
# ------------------------------------------------------------

func _kit(e: Dictionary) -> Dictionary:
	var c: Dictionary = e["datos"]
	var nombre := str(c.get("kit", "templado"))
	# El bioma de verdad del sitio manda: nieve o desierto se ven.
	if is_instance_valid(planeta):
		var n := Vector3(float(c.get("nx", 0.0)), float(c.get("ny", 1.0)), float(c.get("nz", 0.0))).normalized()
		var linea: float = planeta.linea_nieve() if planeta.has_method("linea_nieve") else 0.7
		var extra: bool = bool(planeta.get("biomas_extra")) if planeta.get("biomas_extra") != null else false
		var w: Dictionary = AMBIENTE.clasifica_comarca(n, terrain_seed, sea_level, planet_radius, linea, extra)
		if float(w.get("nieve", 0.0)) > 0.5:
			nombre = "hielo"
		elif float(w.get("desierto", 0.0)) > 0.5 and nombre != "volcanico":
			nombre = "desierto"
	return KITS.get(nombre, KITS["templado"])


func _construye(e: Dictionary) -> void:
	e["obra"] = true
	var c: Dictionary = e["datos"]
	var pl: Dictionary = c.get("plano", {})
	var holder := Node3D.new()
	holder.name = "Circuito_" + str(c.get("id", "?"))
	add_child(holder, true)
	holder.transform = Transform3D(e["B"], e["O"])
	e["nodo"] = holder
	var kit := _kit(e)
	e["kit"] = kit
	var cuerpo := StaticBody3D.new()
	cuerpo.name = "Solidos"
	holder.add_child(cuerpo)
	var pasos: Array[Callable] = [
		func(): _monta_pista(e, holder, kit),
		func(): _monta_balizas(e, holder),
		func(): _monta_puertas(e, holder, cuerpo),
		func(): _monta_portico(e, holder, cuerpo, pl),
		func(): _monta_arcos(e, holder, cuerpo, kit, pl),
		func(): _monta_rocas(e, holder, cuerpo, kit, pl),
		func(): _monta_gradas(e, holder, cuerpo, kit, pl),
		func(): _monta_boxes(e, holder, cuerpo, kit, pl),
		func(): _monta_banderines(e, holder, kit, pl),
		func(): _monta_desfiladeros(e, holder, cuerpo, kit, pl),
		func(): _monta_torres(e, holder, cuerpo, kit, pl),
		func(): _monta_focos(e, holder, cuerpo, pl),
	]
	for paso in pasos:
		if not is_instance_valid(holder) or e["nodo"] != holder:
			e["obra"] = false
			return
		paso.call()
		await get_tree().process_frame
	e["obra"] = false
	e["marcada"] = -2


# --- La cinta de la pista ---
func _monta_pista(e: Dictionary, holder: Node3D, kit: Dictionary) -> void:
	var pts: PackedVector3Array = e["pts"]
	var tans: PackedVector3Array = e["tans"]
	var n: int = e["n"]
	var h := float(e["ancho"]) * 0.5 + 1.5
	var cols := [-h, -h * 0.5, 0.0, h * 0.5, h]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in n + 1:
		var k := i % n
		var t := tans[k]
		var der := Vector3(-t.z, 0.0, t.x)
		for ci in cols.size():
			var lat: float = cols[ci]
			var p := pts[k] + der * lat
			p.y = pts[k].y if absf(lat) < 0.01 else _suelo(e, p.x, p.z)
			st.set_uv(Vector2(float(ci) / (cols.size() - 1), float(i) * float(e["paso"])))
			st.set_normal(Vector3.UP)
			st.add_vertex(p + Vector3.UP * 0.08)
	var fila := cols.size()
	for i in n:
		for ci in fila - 1:
			var a := i * fila + ci
			var b := a + fila
			st.add_index(a)
			st.add_index(b)
			st.add_index(a + 1)
			st.add_index(a + 1)
			st.add_index(b)
			st.add_index(b + 1)
	var mi := MeshInstance3D.new()
	mi.name = "Pista"
	mi.mesh = st.commit()
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var m := ShaderMaterial.new()
	m.shader = SH_PISTA
	m.set_shader_parameter("color_pista", kit["pista"])
	m.set_shader_parameter("color_rodada", kit["rodada"])
	# En la tele el suelo es liso (sin la textura del terreno): la huella se marca mas.
	if retransmision:
		m.set_shader_parameter("opacidad", 0.88)
	mi.material_override = m
	holder.add_child(mi)


# --- Balizas a los dos lados y flechas antes de las curvas ---
func _monta_balizas(e: Dictionary, holder: Node3D) -> void:
	var pts: PackedVector3Array = e["pts"]
	var tans: PackedVector3Array = e["tans"]
	var k: PackedFloat32Array = e["k"]
	var n: int = e["n"]
	var h := float(e["ancho"]) * 0.5 + 1.8
	var postes: Array = []
	var colores: Array = []
	for i in range(0, n, 2):
		var t := tans[i]
		var der := Vector3(-t.z, 0.0, t.x)
		for lado: float in [-1.0, 1.0]:
			var p := pts[i] + der * h * lado
			p.y = _suelo(e, p.x, p.z)
			postes.append(Transform3D(Basis(Vector3.UP, atan2(t.x, t.z)), p))
			# Rojo y blanco alternos, como un piano de circuito.
			colores.append(Color(0.85, 0.12, 0.08) if (i / 2) % 2 == 0 else Color(0.92, 0.92, 0.9))
	var poste := BoxMesh.new()
	poste.size = Vector3(0.28, 1.3, 0.28)
	var mp := StandardMaterial3D.new()
	mp.vertex_color_use_as_albedo = true
	mp.roughness = 0.6
	poste.material = mp
	var mm := _multimesh(poste, postes, colores, Vector3(0.0, 0.65, 0.0))
	mm.name = "Balizas"
	mm.visibility_range_end = LEJOS_DETALLE
	holder.add_child(mm)
	# El reflector de arriba: brilla de noche.
	var cap := BoxMesh.new()
	cap.size = Vector3(0.3, 0.16, 0.3)
	cap.material = _mat_luz(Color(1.0, 0.7, 0.25), 1.5)
	var mc := _multimesh(cap, postes, [], Vector3(0.0, 1.38, 0.0))
	mc.name = "Reflectores"
	mc.visibility_range_end = LEJOS_DETALLE * 1.5
	holder.add_child(mc)
	# Flechas: por fuera de cada curva cerrada, tres carteles antes del vertice.
	var flechas: Array = []
	var vistos: Array = []
	for i in n:
		var kk := absf(k[i])
		if kk < 1.0 / 95.0 or kk < absf(k[(i - 1 + n) % n]) or kk < absf(k[(i + 1) % n]):
			continue
		if vistos.any(func(v): return mini(absi(v - i), n - absi(v - i)) < 8):
			continue
		vistos.append(i)
		var fuera := -signf(k[i])
		for j: int in [-4, -3, -2]:
			var q := (i + j + n) % n
			var t := tans[q]
			var der := Vector3(-t.z, 0.0, t.x)
			var p := pts[q] + der * (h + 2.5) * fuera
			p.y = _suelo(e, p.x, p.z) + 1.9
			var b := Basis(der, Vector3.UP, -t)
			# La flecha del cartel apunta a la derecha: en las curvas a la izquierda, en espejo.
			if k[i] < 0.0:
				b = b * Basis.from_scale(Vector3(-1.0, 1.0, 1.0))
			flechas.append(Transform3D(b, p))
	if not flechas.is_empty():
		var q := QuadMesh.new()
		q.size = Vector2(2.6, 1.3)
		var mf := StandardMaterial3D.new()
		mf.albedo_texture = _textura_flecha()
		mf.cull_mode = BaseMaterial3D.CULL_DISABLED
		mf.emission_enabled = true
		mf.emission_texture = _textura_flecha()
		mf.emission_energy_multiplier = 0.25
		q.material = mf
		var mf_i := _multimesh(q, flechas, [], Vector3.ZERO)
		mf_i.name = "Flechas"
		mf_i.visibility_range_end = LEJOS_DETALLE
		holder.add_child(mf_i)
		var palo := BoxMesh.new()
		palo.size = Vector3(0.15, 1.9, 0.15)
		var mpalo := StandardMaterial3D.new()
		mpalo.albedo_color = Color(0.25, 0.25, 0.27)
		palo.material = mpalo
		var palos: Array = []
		for f in flechas:
			palos.append(Transform3D(Basis(), (f as Transform3D).origin + Vector3(0.0, -0.95, 0.0)))
		var mpi := _multimesh(palo, palos, [], Vector3.ZERO)
		mpi.visibility_range_end = LEJOS_DETALLE
		holder.add_child(mpi)


# --- Puertas ---
func _monta_puertas(e: Dictionary, holder: Node3D, cuerpo: StaticBody3D) -> void:
	var pl: Dictionary = (e["datos"] as Dictionary).get("plano", {})
	var lista: Array = []
	var h := float(e["ancho"]) * 0.5 + 2.6
	var cuerpo_m := BoxMesh.new()
	cuerpo_m.size = Vector3(0.8, 7.0, 0.8)
	var mcuerpo := StandardMaterial3D.new()
	mcuerpo.albedo_color = Color(0.16, 0.16, 0.18)
	mcuerpo.metallic = 0.6
	mcuerpo.roughness = 0.45
	cuerpo_m.material = mcuerpo
	for gi in (pl.get("puertas", []) as Array).size():
		var g := float(pl["puertas"][gi])
		var s := g * float(e["paso"])
		var g_nodo := Node3D.new()
		g_nodo.name = "Puerta_%d" % gi
		holder.add_child(g_nodo)
		var luces: Array = []
		if gi == 0:
			lista.append({"nodo": g_nodo, "luces": luces, "s": s})
			continue   # la linea: es el portico
		var cimas: Array = []
		for lado: float in [-1.0, 1.0]:
			var p := punto_local(e, s, h * lado)
			var t := (rumbo_local(e, s))
			var poste := MeshInstance3D.new()
			poste.mesh = cuerpo_m
			poste.position = p + Vector3(0.0, 3.5, 0.0)
			poste.rotation.y = atan2(t.x, t.z)
			g_nodo.add_child(poste)
			# La tira de luz, en la cara que mira a la pista.
			var tira := MeshInstance3D.new()
			var tm := BoxMesh.new()
			tm.size = Vector3(0.12, 5.0, 0.6)
			tira.mesh = tm
			tira.position = p + Vector3(0.0, 4.0, 0.0) - Vector3(-t.z, 0.0, t.x) * lado * 0.42
			tira.rotation.y = atan2(t.x, t.z)
			g_nodo.add_child(tira)
			luces.append(tira)
			cimas.append(p + Vector3(0.0, 7.0, 0.0))
			_caja(cuerpo, p + Vector3(0.0, 3.5, 0.0), Vector3(0.8, 7.0, 0.8), atan2(t.x, t.z))
		# La barra de luz de un poste al otro.
		var a: Vector3 = cimas[0]
		var b: Vector3 = cimas[1]
		var barra := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(a.distance_to(b), 0.22, 0.22)
		barra.mesh = bm
		var x := (b - a).normalized()
		var z := x.cross(Vector3.UP).normalized()
		barra.transform = Transform3D(Basis(x, z.cross(x).normalized(), z), (a + b) * 0.5)
		g_nodo.add_child(barra)
		luces.append(barra)
		lista.append({"nodo": g_nodo, "luces": luces, "s": s})
	e["puertas"] = lista
	e["marcada"] = -2
	marca_puerta(e, -1)


func rumbo_local(e: Dictionary, s: float) -> Vector3:
	var u := fposmod(s, float(e["L"])) / float(e["paso"])
	var n: int = e["n"]
	var i := int(u) % n
	return (e["tans"][i] as Vector3).lerp(e["tans"][(i + 1) % n], u - floorf(u)).normalized()


# --- El portico de salida y meta, con el semaforo ---
func _monta_portico(e: Dictionary, holder: Node3D, cuerpo: StaticBody3D, pl: Dictionary) -> void:
	var c: Dictionary = e["datos"]
	var h := float(e["ancho"]) * 0.5 + 3.5
	var t := rumbo_local(e, 0.0)
	var der := Vector3(-t.z, 0.0, t.x)
	var base := punto_local(e, 0.0, 0.0)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.2, 0.2, 0.22)
	mat.metallic = 0.7
	mat.roughness = 0.4
	var torre := BoxMesh.new()
	torre.size = Vector3(1.4, 12.0, 1.4)
	torre.material = mat
	var cimas: Array = []
	for lado: float in [-1.0, 1.0]:
		var p := punto_local(e, 0.0, h * lado)
		var mi := MeshInstance3D.new()
		mi.mesh = torre
		mi.position = p + Vector3(0.0, 6.0, 0.0)
		holder.add_child(mi)
		cimas.append(p + Vector3(0.0, 11.0, 0.0))
		_caja(cuerpo, p + Vector3(0.0, 6.0, 0.0), Vector3(1.4, 12.0, 1.4), 0.0)
	var a: Vector3 = cimas[0]
	var b: Vector3 = cimas[1]
	var medio := (a + b) * 0.5
	var x := (b - a).normalized()
	var z := x.cross(Vector3.UP).normalized()   # hacia atras de la marcha (-t) o adelante, segun lado
	if z.dot(t) > 0.0:
		z = -z
	var y := z.cross(x).normalized()
	var giro := Basis(x, y, z)
	var viga := MeshInstance3D.new()
	var vm := BoxMesh.new()
	vm.size = Vector3(a.distance_to(b) + 1.4, 1.5, 1.5)
	vm.material = mat
	viga.mesh = vm
	viga.transform = Transform3D(giro, medio)
	holder.add_child(viga)
	# La pancarta de cuadros bajo la viga, por las dos caras.
	var panc := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(a.distance_to(b) - 1.6, 1.8)
	var mq := StandardMaterial3D.new()
	mq.albedo_texture = _textura_cuadros()
	mq.cull_mode = BaseMaterial3D.CULL_DISABLED
	mq.uv1_scale = Vector3(1.0, 1.0, 1.0)
	q.material = mq
	panc.mesh = q
	panc.transform = Transform3D(giro, medio + Vector3(0.0, -1.7, 0.0))
	holder.add_child(panc)
	# El cartel con el nombre, sobre la viga, con su texto a las dos caras.
	var largo_v := a.distance_to(b)
	var cartel := MeshInstance3D.new()
	var cm := BoxMesh.new()
	cm.size = Vector3(largo_v * 0.8, 2.4, 0.3)
	var mcar := StandardMaterial3D.new()
	mcar.albedo_color = Color(0.08, 0.07, 0.07)
	mcar.roughness = 0.7
	cm.material = mcar
	cartel.mesh = cm
	cartel.transform = Transform3D(giro, medio + y * 2.0)
	holder.add_child(cartel)
	for cara: float in [1.0, -1.0]:
		var lb := Label3D.new()
		lb.text = str(c.get("nombre", "Circuito")).to_upper()
		lb.font_size = 128
		lb.pixel_size = 0.012
		lb.outline_size = 0
		lb.double_sided = false
		lb.modulate = Color(1.0, 0.82, 0.35)
		lb.width = largo_v * 0.78 / 0.012
		lb.autowrap_mode = TextServer.AUTOWRAP_OFF
		lb.transform = Transform3D(giro * Basis(Vector3.UP, 0.0 if cara > 0.0 else PI), medio + y * 2.0 + z * 0.17 * cara)
		holder.add_child(lb)
	# El semaforo: cinco luces mirando a la parrilla (que esta detras de la linea).
	var luces: Array = []
	var esfera := SphereMesh.new()
	esfera.radius = 0.38
	esfera.height = 0.76
	for k in 5:
		var mi := MeshInstance3D.new()
		mi.mesh = esfera
		mi.position = medio + x * (float(k) - 2.0) * 1.1 - t * 0.9 + Vector3(0.0, -0.1, 0.0)
		mi.material_override = _mat_luz(Color(0.15, 0.05, 0.05), 0.0)
		holder.add_child(mi)
		luces.append(mi)
	e["semaforo"] = luces
	e["sem_estado"] = ""
	# Luces de noche.
	for lado: float in [-1.0, 1.0]:
		var luz := OmniLight3D.new()
		luz.light_color = Color(1.0, 0.9, 0.75)
		luz.omni_range = 38.0
		luz.light_energy = 1.4
		luz.distance_fade_enabled = true
		luz.distance_fade_begin = 700.0
		luz.distance_fade_length = 200.0
		luz.position = base + der * h * 0.6 * lado + Vector3(0.0, 9.0, 0.0)
		holder.add_child(luz)


# --- Arcos de roca ---
func _monta_arcos(e: Dictionary, holder: Node3D, cuerpo: StaticBody3D, kit: Dictionary, pl: Dictionary) -> void:
	for a in pl.get("arcos", []):
		if not (a is Dictionary):
			continue
		var s := float(a.get("i", 0)) * float(e["paso"])
		var t := rumbo_local(e, s)
		var der := Vector3(-t.z, 0.0, t.x)
		var y0 := float(a.get("y", 0.0))
		var origen := Vector3(float(a.get("x", 0.0)), y0, float(a.get("z", 0.0)))
		var malla := _malla_arco(a)
		var mi := MeshInstance3D.new()
		mi.name = "Arco"
		mi.mesh = malla
		mi.transform = Transform3D(Basis(der, Vector3.UP, -t), origen)
		mi.material_override = _mat_roca(kit, float(a.get("forma", 0)))
		holder.add_child(mi)
		# Peñascos al pie de cada pata.
		var azar := RandomNumberGenerator.new()
		azar.seed = int(a.get("forma", 0)) + 77
		for lado: float in [-1.0, 1.0]:
			var vano := float(a.get("vano", 16.0))
			for j in 2:
				var lat := lado * (vano + azar.randf_range(2.0, 6.0))
				var adel := azar.randf_range(-6.0, 6.0)
				var p := origen + der * lat + t * adel
				p.y = _suelo(e, p.x, p.z)
				_roca(holder, ROCAS[azar.randi() % ROCAS.size()], p, azar.randf_range(2.0, 4.0), azar.randf() * TAU, kit, Vector3.ONE)
	# Lo solido: las patas y los pilares.
	for o in pl.get("obst", []):
		if not (o is Dictionary):
			continue
		var tipo := str(o.get("tipo", ""))
		if tipo != "pie" and tipo != "pilar":
			continue
		_cilindro(cuerpo, Vector3(float(o["x"]), float(o["y"]) + 8.0, float(o["z"])), float(o["r"]), 24.0)


## Un arco de roca en su marco (x de una pata a la otra cruzando la pista, y
## arriba): un tubo grueso con ruido, mas gordo en las patas, que se hunde en
## el suelo. Con pilar en medio si es doble.
func _malla_arco(a: Dictionary) -> ArrayMesh:
	var vano := float(a.get("vano", 16.0))
	var alto := float(a.get("alto", 20.0))
	var grueso := float(a.get("grueso", 6.0))
	var y0 := float(a.get("y", 0.0))
	var yi := float(a.get("yi", y0)) - y0
	var yd := float(a.get("yd", y0)) - y0
	var ruido := FastNoiseLite.new()
	ruido.seed = int(a.get("forma", 0))
	ruido.frequency = 0.07
	ruido.fractal_octaves = 3
	var eje: Array = []
	var radios: Array = []
	eje.append(Vector3(-vano, yi - 4.0, 0.0))
	radios.append(grueso * 0.95)
	var tramos := 30
	for k in tramos + 1:
		var u := float(k) / tramos
		var y := lerpf(yi, yd, u) + alto * pow(sin(PI * u), 0.75)
		eje.append(Vector3(lerpf(-vano, vano, u), y, 0.0))
		radios.append(grueso * 0.5 * (1.0 + 0.9 * pow(1.0 - sin(PI * u), 2.0)))
	eje.append(Vector3(vano, yd - 4.0, 0.0))
	radios.append(grueso * 0.95)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_contador = 0
	_tubo(st, eje, radios, ruido, 1.35)
	if str(a.get("tipo", "")) == "arco_doble":
		var arriba := lerpf(yi, yd, 0.5) + alto - grueso * 0.3
		var pilar: Array = []
		var rp: Array = []
		for k in 9:
			var u := float(k) / 8.0
			pilar.append(Vector3(sin(u * 5.0) * 0.4, lerpf(-4.0, arriba, u), 0.0))
			rp.append(grueso * 0.45 * (1.0 + 0.7 * pow(1.0 - u, 3.0) + 0.5 * pow(u, 4.0)))
		_tubo(st, pilar, rp, ruido, 1.2)
	st.generate_normals()
	return st.commit()


## Un tubo por los puntos `eje` (con su radio), seccion achatada `fondo` a
## lo largo de z, y ruido en la superficie. Los indices siguen a `_contador`.
func _tubo(st: SurfaceTool, eje: Array, radios: Array, ruido: FastNoiseLite, fondo: float) -> void:
	var lados := 14
	var n := eje.size()
	var inicio := _contador
	for k in n:
		var p: Vector3 = eje[k]
		var tg: Vector3 = ((eje[mini(k + 1, n - 1)] as Vector3) - (eje[maxi(k - 1, 0)] as Vector3)).normalized()
		var b1 := Vector3(0.0, 0.0, 1.0)
		var b2 := tg.cross(b1).normalized()
		for j in lados:
			var th := TAU * float(j) / lados
			var dir := b2 * cos(th) + b1 * sin(th) * fondo
			var q := p + dir * float(radios[k])
			var r := float(radios[k]) * (1.0 + 0.32 * ruido.get_noise_3dv(q) + 0.1 * ruido.get_noise_3dv(q * 3.3))
			st.set_uv(Vector2(float(j) / lados, float(k) / n))
			st.add_vertex(p + dir * r)
	for k in n - 1:
		for j in lados:
			var a := inicio + k * lados + j
			var b := inicio + k * lados + (j + 1) % lados
			var c := a + lados
			var d := b + lados
			st.add_index(a)
			st.add_index(c)
			st.add_index(b)
			st.add_index(b)
			st.add_index(c)
			st.add_index(d)
	_contador += n * lados


var _contador := 0


func _mat_roca(kit: Dictionary, semilla: float) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = SH_ROCA
	m.set_shader_parameter("rebote", (kit["pista"] as Color) * float(kit.get("rebote", 0.2)))
	_mats_roca.append(m)
	m.set_shader_parameter("color_roca", kit["roca"])
	m.set_shader_parameter("color_veta", kit["veta"])
	m.set_shader_parameter("estratos", float(kit.get("estratos", 1.0)))
	m.set_shader_parameter("semilla", fmod(semilla, 97.0))
	return m


# --- Rocas, agujas ---
func _monta_rocas(e: Dictionary, holder: Node3D, cuerpo: StaticBody3D, kit: Dictionary, pl: Dictionary) -> void:
	for o in pl.get("obst", []):
		if not (o is Dictionary):
			continue
		var tipo := str(o.get("tipo", ""))
		var p := Vector3(float(o.get("x", 0.0)), float(o.get("y", 0.0)), float(o.get("z", 0.0)))
		var r := float(o.get("r", 3.0))
		var forma := int(o.get("forma", 0))
		if tipo == "roca":
			_roca(holder, ROCAS[forma % ROCAS.size()], p, r / 0.65, float(forma) * 1.7, kit, Vector3.ONE)
			_cilindro(cuerpo, p + Vector3(0.0, r * 0.6, 0.0), r * 0.85, r * 2.0)
		elif tipo == "aguja":
			var alto := float(o.get("alto", 12.0))
			_roca(holder, AGUJAS[forma % AGUJAS.size()], p, r / 0.65, float(forma) * 0.9, kit, Vector3(1.0, alto, 1.0))
			_cilindro(cuerpo, p + Vector3(0.0, alto * 0.5, 0.0), r * 0.9, alto + 2.0)


## Una roca de RockForm en `p` con semiancho `escala`*0.65 (y `estira` en
## alto: si estira.y > 1, es la altura en metros que debe tener).
func _roca(holder: Node3D, nombre: String, p: Vector3, escala: float, giro: float, kit: Dictionary, estira: Vector3) -> void:
	var mallas: Dictionary = VegetacionMallas.mallas_rocas_rf()
	var m: Mesh = mallas.get(nombre)
	if m == null:
		return
	var mi := MeshInstance3D.new()
	mi.mesh = m
	mi.material_override = _material_rf(kit)
	var sy := escala
	if estira.y > 1.5:
		var alto_malla := maxf(m.get_aabb().size.y, 0.1)
		sy = estira.y / alto_malla
	mi.transform = Transform3D(Basis(Vector3.UP, giro).scaled(Vector3(escala, sy, escala)), p)
	holder.add_child(mi)


func _material_rf(kit: Dictionary) -> StandardMaterial3D:
	var clave: String = (kit["roca"] as Color).to_html()
	if _mat_rf.has(clave):
		return _mat_rf[clave]
	var m := StandardMaterial3D.new()
	m.albedo_color = (kit["roca"] as Color) * 1.05
	m.vertex_color_use_as_albedo = true
	m.vertex_color_is_srgb = true
	m.roughness = 0.95
	if ResourceLoader.exists(VegetacionMallas.ROCAS_NORMAL):
		m.normal_enabled = true
		m.normal_texture = load(VegetacionMallas.ROCAS_NORMAL)
	_mat_rf[clave] = m
	return m


# --- Gradas, con su publico ---
func _monta_gradas(e: Dictionary, holder: Node3D, cuerpo: StaticBody3D, kit: Dictionary, pl: Dictionary) -> void:
	var gradas: Array = []
	var azar := RandomNumberGenerator.new()
	azar.seed = int(pl.get("semilla", 1))
	for d in pl.get("deco", []):
		if not (d is Dictionary) or str(d.get("tipo", "")) != "grada":
			continue
		var lado := float(d.get("lado", 1.0))
		var s := float(d.get("i", 0.0)) * float(e["paso"])
		var t := rumbo_local(e, s)
		var der := Vector3(-t.z, 0.0, t.x)
		# El marco de la grada: x a lo largo de la pista, z hacia fuera (las filas suben hacia atras).
		var bx := t * lado
		var bz := der * lado
		var largo := float(d.get("largo", 30.0))
		var filas := int(d.get("filas", 5))
		var fondo := float(filas) * 0.95 + 1.5
		var centro := Vector3(float(d.get("x", 0.0)), 0.0, float(d.get("z", 0.0)))
		# Asiento a la cota mas alta de su planta (y un zocalo hasta la mas baja).
		var alto := -INF
		var bajo := INF
		for fx: float in [-0.5, 0.0, 0.5]:
			for fz: float in [0.0, 0.5, 1.0]:
				var q := centro + bx * largo * fx + bz * fondo * fz
				var y := _suelo(e, q.x, q.z)
				alto = maxf(alto, y)
				bajo = minf(bajo, y)
		centro.y = alto + 0.15
		var marco := Transform3D(Basis(bx, Vector3.UP, bz), centro)
		var g := Node3D.new()
		g.name = "Grada"
		g.transform = marco
		holder.add_child(g)
		var mi := MeshInstance3D.new()
		mi.mesh = _malla_grada(largo, filas, centro.y - bajo + 0.6, kit, azar)
		g.add_child(mi)
		_caja(cuerpo, marco * Vector3(0.0, filas * 0.3, fondo * 0.5), Vector3(largo, filas * 0.6 + 1.0, fondo), atan2(-bx.z, bx.x))
		# Publico: casi lleno en la recta, a ratos en las curvas.
		var lleno := 0.8 if not bool(d.get("curva", false)) else 0.6
		var sitios: Array = []
		var colores: Array = []
		for f in filas:
			var x := -largo * 0.5 + 0.6
			while x < largo * 0.5 - 0.6:
				if azar.randf() < lleno:
					sitios.append(Transform3D(Basis(Vector3.UP, azar.randf_range(-0.25, 0.25)),
						Vector3(x + azar.randf_range(-0.1, 0.1), 0.55 * (f + 1), 0.95 * f + 0.5)))
					colores.append(ROPA[azar.randi() % ROPA.size()])
				x += 0.72
		var mp := ShaderMaterial.new()
		mp.shader = SH_PUBLICO
		var mmi := _multimesh(_publico(), sitios, colores, Vector3.ZERO)
		mmi.material_override = mp
		mmi.visibility_range_end = LEJOS_PUBLICO
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		g.add_child(mmi)
		# Luz de noche bajo el toldo.
		var luz := OmniLight3D.new()
		luz.light_color = Color(1.0, 0.85, 0.65)
		luz.omni_range = largo * 0.7
		luz.light_energy = 1.0
		luz.distance_fade_enabled = true
		luz.distance_fade_begin = 600.0
		luz.distance_fade_length = 200.0
		luz.position = Vector3(0.0, filas * 0.55 + 4.0, fondo * 0.4)
		g.add_child(luz)
		gradas.append({"mat": mp, "pos": marco * Vector3(0.0, 0.0, fondo * 0.5), "animo": 0.05})
	e["gradas"] = gradas


## Una grada: escalones (asiento y frente), patas, zocalo, barandilla y toldo.
func _malla_grada(largo: float, filas: int, zocalo: float, kit: Dictionary, azar: RandomNumberGenerator) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var est: Color = kit["estructura"]
	var fondo := float(filas) * 0.95
	var chatarra := bool(kit.get("chatarra", false))
	var chapas := [est, est.lightened(0.18), Color(0.42, 0.41, 0.39), Color(0.58, 0.34, 0.16), est.darkened(0.25)]
	for f in filas:
		var y := 0.55 * (f + 1)
		var z0 := 0.95 * f
		var tono := est * (0.85 + azar.randf() * 0.3)
		tono.a = 1.0
		# El escalon entero, del suelo hasta su asiento (asi no queda hueco).
		# En el desierto, de chapas de chatarra de colores distintos.
		if chatarra:
			var x0 := -largo * 0.5
			while x0 < largo * 0.5 - 0.01:
				var x1 := minf(x0 + azar.randf_range(1.8, 4.2), largo * 0.5)
				var ch: Color = chapas[azar.randi() % chapas.size()] * (0.85 + azar.randf() * 0.3)
				ch.a = 1.0
				_caja_st(st, Vector3(x0, -zocalo, z0), Vector3(x1, y, z0 + 0.95), ch)
				x0 = x1
		else:
			_caja_st(st, Vector3(-largo * 0.5, -zocalo, z0), Vector3(largo * 0.5, y, z0 + 0.95), tono)
		# Tablones de asiento, un poco mas claros.
		_caja_st(st, Vector3(-largo * 0.5, y, z0 + 0.15), Vector3(largo * 0.5, y + 0.06, z0 + 0.55), tono.lightened(0.18))
	# Barandilla de atras y postes del toldo.
	var arriba := 0.55 * filas
	_caja_st(st, Vector3(-largo * 0.5, arriba, fondo), Vector3(largo * 0.5, arriba + 1.1, fondo + 0.12), est.darkened(0.2))
	var alto_toldo := arriba + 4.2
	var postes := maxi(2, int(largo / 8.0) + 1)
	for k in postes:
		var x := lerpf(-largo * 0.5 + 0.3, largo * 0.5 - 0.3, float(k) / (postes - 1))
		_caja_st(st, Vector3(x - 0.12, arriba, fondo - 0.1), Vector3(x + 0.12, alto_toldo, fondo + 0.14), est.darkened(0.35))
		_caja_st(st, Vector3(x - 0.1, 0.0, -0.4), Vector3(x + 0.1, alto_toldo - 1.6, -0.2), est.darkened(0.35))
	# El toldo: franjas de tela de colores, inclinado hacia la pista.
	var telas: Array = kit["telas"]
	var franjas := maxi(3, int(largo / 3.0))
	for k in franjas:
		var x0 := lerpf(-largo * 0.5 - 0.5, largo * 0.5 + 0.5, float(k) / franjas)
		var x1 := lerpf(-largo * 0.5 - 0.5, largo * 0.5 + 0.5, float(k + 1) / franjas)
		var col: Color = telas[k % 2] if k % 4 != 3 else telas[2]
		_tela(st, Vector3(x0, alto_toldo, fondo + 0.3), Vector3(x1, alto_toldo, fondo + 0.3),
			Vector3(x1, alto_toldo - 1.6, -0.6), Vector3(x0, alto_toldo - 1.6, -0.6), col)
	st.generate_normals()
	var m := st.commit()
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 0.8
	mat.metallic = 0.2
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.surface_set_material(0, mat)
	return m


# --- Boxes: carpas, speeders aparcados y trastos ---
func _monta_boxes(e: Dictionary, holder: Node3D, cuerpo: StaticBody3D, kit: Dictionary, pl: Dictionary) -> void:
	var azar := RandomNumberGenerator.new()
	azar.seed = int(pl.get("semilla", 1)) + 9
	if _modelo_speeder == null and ResourceLoader.exists(SPEEDER.MODELO):
		_modelo_speeder = load(SPEEDER.MODELO)
	for d in pl.get("deco", []):
		if not (d is Dictionary) or str(d.get("tipo", "")) != "boxes":
			continue
		var lado := float(d.get("lado", 1.0))
		var s0 := float(d.get("i", 0.0)) * float(e["paso"])
		var t := rumbo_local(e, s0)
		var der := Vector3(-t.z, 0.0, t.x)
		var bx := t * lado
		var bz := der * lado
		var largo := float(d.get("largo", 80.0))
		var n_carpas := maxi(3, int(largo / 15.0))
		var telas: Array = kit["telas"]
		for k in n_carpas:
			var xk := lerpf(-largo * 0.5, largo * 0.5, (float(k) + 0.5) / n_carpas)
			var p := Vector3(float(d["x"]), 0.0, float(d["z"])) + bx * xk
			p.y = _suelo(e, p.x, p.z)
			var marco := Transform3D(Basis(bx, Vector3.UP, bz), p)
			var st := SurfaceTool.new()
			st.begin(Mesh.PRIMITIVE_TRIANGLES)
			var est: Color = (kit["estructura"] as Color).darkened(0.3)
			for cx: float in [-5.0, 5.0]:
				for cz: float in [-3.5, 3.5]:
					_caja_st(st, Vector3(cx - 0.1, -1.0, cz - 0.1), Vector3(cx + 0.1, 3.6, cz + 0.1), est)
			var col: Color = telas[k % telas.size()]
			_tela(st, Vector3(-5.4, 3.6, -3.9), Vector3(5.4, 3.6, -3.9), Vector3(5.4, 4.6, 0.0), Vector3(-5.4, 4.6, 0.0), col)
			_tela(st, Vector3(-5.4, 4.6, 0.0), Vector3(5.4, 4.6, 0.0), Vector3(5.4, 3.6, 3.9), Vector3(-5.4, 3.6, 3.9), col.darkened(0.15))
			_tela(st, Vector3(-5.4, 3.6, 3.9), Vector3(5.4, 3.6, 3.9), Vector3(5.4, 0.2, 3.9), Vector3(-5.4, 0.2, 3.9), col.darkened(0.3))
			st.generate_normals()
			var carpa := MeshInstance3D.new()
			var cm := st.commit()
			var mat := StandardMaterial3D.new()
			mat.vertex_color_use_as_albedo = true
			mat.roughness = 0.85
			mat.cull_mode = BaseMaterial3D.CULL_DISABLED
			cm.surface_set_material(0, mat)
			carpa.mesh = cm
			carpa.transform = marco
			holder.add_child(carpa)
			# Un speeder aparcado bajo cada carpa, mirando a la pista.
			if _modelo_speeder and azar.randf() < 0.8:
				var sp := _modelo_speeder.instantiate() as Node3D
				for cuerpo_glb in sp.find_children("*", "CollisionObject3D", true, false):
					(cuerpo_glb as Node).free()
				sp.transform = marco * Transform3D(Basis(Vector3.UP, PI + azar.randf_range(-0.4, 0.4)), Vector3(azar.randf_range(-2.0, 2.0), 0.0, 0.5))
				holder.add_child(sp)
			# Trastos del kit de las bases.
			for tr in 3:
				var nombre: String = ["bd_bidones", "bd_cajas", "bd_contenedor", "bd_barrera", "bd_foco"][azar.randi() % 5]
				var malla := BASE.malla(nombre)
				if malla == null:
					continue
				var mt := MeshInstance3D.new()
				mt.mesh = malla
				var lx := azar.randf_range(-4.0, 4.0)
				var lz := azar.randf_range(4.8, 8.0)
				var q := marco * Vector3(lx, 0.0, lz)
				q.y = _suelo(e, q.x, q.z)
				mt.transform = Transform3D(marco.basis * Basis(Vector3.UP, float(azar.randi() % 4) * PI * 0.5), q)
				mt.visibility_range_end = LEJOS_DETALLE
				holder.add_child(mt)
		for lado_l: float in [-0.35, 0.35]:
			var luz := OmniLight3D.new()
			luz.light_color = Color(1.0, 0.8, 0.55)
			luz.omni_range = 30.0
			luz.light_energy = 1.2
			luz.distance_fade_enabled = true
			luz.distance_fade_begin = 600.0
			luz.distance_fade_length = 200.0
			var lp := Vector3(float(d["x"]), 0.0, float(d["z"])) + bx * largo * lado_l
			lp.y = _suelo(e, lp.x, lp.z) + 5.0
			luz.position = lp
			holder.add_child(luz)


# --- Banderines ---
func _monta_banderines(e: Dictionary, holder: Node3D, kit: Dictionary, pl: Dictionary) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var palos: Array = []
	var telas: Array = kit["telas"]
	var hay := false
	var n: int = e["n"]
	var paso := float(e["paso"])
	for d in pl.get("deco", []):
		if not (d is Dictionary) or str(d.get("tipo", "")) != "banderines":
			continue
		var lado := float(d.get("lado", 1.0))
		var desde := float(d.get("desde", 0.0)) * paso
		var hasta := float(d.get("hasta", 0.0)) * paso
		if hasta < desde:
			hasta += float(e["L"])
		var lat := lado * (float(e["ancho"]) * 0.5 + 5.0)
		var cimas: Array = []
		var s := desde
		while s <= hasta + 0.1:
			var p := punto_local(e, s, lat)
			palos.append(Transform3D(Basis(), p + Vector3(0.0, 2.4, 0.0)))
			cimas.append(p + Vector3(0.0, 4.8, 0.0))
			s += paso
		var ci := 0
		for k in cimas.size() - 1:
			var a: Vector3 = cimas[k]
			var b: Vector3 = cimas[k + 1]
			var largo := a.distance_to(b)
			var m := int(largo / 0.9)
			for j in m:
				var u0 := (float(j) + 0.1) / m
				var u1 := (float(j) + 0.9) / m
				var cae := func(u: float) -> Vector3:
					return a.lerp(b, u) + Vector3(0.0, -0.6 * 4.0 * u * (1.0 - u), 0.0)
				var p0: Vector3 = cae.call(u0)
				var p1: Vector3 = cae.call(u1)
				var punta: Vector3 = (p0 + p1) * 0.5 + Vector3(0.0, -0.75, 0.0)
				var col: Color = telas[ci % telas.size()]
				ci += 1
				var fase := randf()
				for v in [[p0, 0.0], [p1, 0.0], [punta, 1.0]]:
					st.set_color(col)
					st.set_uv2(Vector2(float(v[1]), fase))
					st.set_normal(Vector3.UP)
					st.add_vertex(v[0])
				hay = true
	if not hay:
		return
	var mi := MeshInstance3D.new()
	mi.name = "Banderines"
	mi.mesh = st.commit()
	var mb := ShaderMaterial.new()
	mb.shader = SH_BANDERIN
	mi.material_override = mb
	mi.visibility_range_end = LEJOS_DETALLE
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	holder.add_child(mi)
	var palo := CylinderMesh.new()
	palo.top_radius = 0.06
	palo.bottom_radius = 0.08
	palo.height = 4.8
	var mp := StandardMaterial3D.new()
	mp.albedo_color = (kit["estructura"] as Color).darkened(0.2)
	palo.material = mp
	var mpi := _multimesh(palo, palos, [], Vector3.ZERO)
	mpi.visibility_range_end = LEJOS_DETALLE
	holder.add_child(mpi)


# --- Desfiladeros (desierto): paredes de arenisca a los dos lados de un tramo ---
func _monta_desfiladeros(e: Dictionary, holder: Node3D, cuerpo: StaticBody3D, kit: Dictionary, pl: Dictionary) -> void:
	var lista: Array = pl.get("desfiladeros", [])
	if lista.is_empty():
		return
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var base_idx := 0
	var L := float(e["L"])
	var paso := float(e["paso"])
	for d in lista:
		var lado := float(d.get("lado", 1.0))
		var sep := float(d.get("sep", 20.0))
		var alto := float(d.get("alto", 30.0))
		var s0 := float(d.get("desde", 0.0)) * paso
		var s1 := float(d.get("hasta", 0.0)) * paso
		if s1 < s0:
			s1 += L
		var ruido := FastNoiseLite.new()
		ruido.seed = int(d.get("forma", 0))
		ruido.frequency = 0.035
		var filas := 0
		var s := s0 - 25.0
		var segs: Array = []
		while s <= s1 + 25.01:
			var u := clampf((s - (s0 - 25.0)) / maxf(s1 - s0 + 50.0, 1.0), 0.0, 1.0)
			# Las puntas bajan a nada: se entra y se sale del cañon.
			var h := alto * smoothstep(0.0, 0.2, u) * smoothstep(1.0, 0.8, u) * (0.85 + 0.3 * (ruido.get_noise_1d(s * 0.7) * 0.5 + 0.5))
			var t := rumbo_local(e, s)
			var der := Vector3(-t.z, 0.0, t.x) * lado
			var c := punto_local(e, s, 0.0)
			var n1 := ruido.get_noise_2d(s, 11.0) * 2.5
			var n2 := ruido.get_noise_2d(s, 37.0) * 3.5
			# El perfil, de la pista hacia fuera: pie, pared, borde, lomo y talud.
			var perfil := [[sep + n1 * 0.4, -3.0], [sep + 1.2 + n1, 0.5], [sep + 2.5 + n1, h * 0.55],
				[sep + 4.0 + n2, h * 0.92], [sep + 7.0 + n2, h], [sep + 12.0 + n2, h * 0.9], [sep + 12.0 + h * 0.75, -3.0]]
			for k in perfil.size():
				var q: Vector3 = c + der * float(perfil[k][0])
				var g := _suelo(e, q.x, q.z)
				q.y = g + float(perfil[k][1])
				st.set_uv(Vector2(float(k) / (perfil.size() - 1), s * 0.05))
				st.add_vertex(q)
			segs.append([c + der * (sep + 3.5), t, h, c.y])
			filas += 1
			s += 5.0
		var m := 7
		for i in filas - 1:
			for k in m - 1:
				var a := base_idx + i * m + k
				var b := a + m
				st.add_index(a)
				st.add_index(b)
				st.add_index(a + 1)
				st.add_index(a + 1)
				st.add_index(b)
				st.add_index(b + 1)
		base_idx += filas * m
		# Lo solido: la cara que da a la pista, a tramos de 5 m.
		for i in segs.size() - 1:
			var sa: Array = segs[i]
			if float(sa[2]) < 2.0:
				continue
			var tg: Vector3 = sa[1]
			var centro: Vector3 = (sa[0] as Vector3).lerp(segs[i + 1][0], 0.5)
			centro.y = float(sa[3]) + float(sa[2]) * 0.5
			_caja(cuerpo, centro + Vector3(-tg.z, 0.0, tg.x) * lado * 2.0, Vector3(5.4, float(sa[2]) + 4.0, 5.0), atan2(-tg.z, tg.x))
	st.generate_normals()
	var mi := MeshInstance3D.new()
	mi.name = "Desfiladeros"
	mi.mesh = st.commit()
	mi.material_override = _mat_roca(kit, 13.0)
	holder.add_child(mi)


# --- Torres de roca (desierto): agujas de arenisca alrededor del circuito ---
func _monta_torres(e: Dictionary, holder: Node3D, cuerpo: StaticBody3D, kit: Dictionary, pl: Dictionary) -> void:
	var lista: Array = pl.get("torres", [])
	if lista.is_empty():
		return
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_contador = 0
	for o in lista:
		var r := float(o.get("r", 10.0))
		var alto := float(o.get("alto", 40.0))
		var base := Vector3(float(o.get("x", 0.0)), float(o.get("y", 0.0)), float(o.get("z", 0.0)))
		var ruido := FastNoiseLite.new()
		ruido.seed = int(o.get("forma", 0))
		ruido.frequency = 0.05
		ruido.fractal_octaves = 3
		var eje: Array = []
		var radios: Array = []
		var tramos := 12
		var ladeo := Vector3(ruido.get_noise_1d(1.0), 0.0, ruido.get_noise_1d(9.0)) * r * 0.6
		for k in tramos + 1:
			var u := float(k) / tramos
			eje.append(base + Vector3(0.0, lerpf(-5.0, alto, u), 0.0) + ladeo * u * u)
			# Ancha abajo, cintura, y una mesa algo mas ancha arriba (como las de los cañones).
			var rr := r * (1.35 - 0.5 * u + 0.35 * smoothstep(0.78, 0.92, u))
			if k == tramos:
				rr = r * 0.25
			radios.append(rr)
		_tubo_vertical(st, eje, radios, ruido)
		_cilindro(cuerpo, base + Vector3(0.0, alto * 0.5, 0.0), r * 1.1, alto + 5.0)
	st.generate_normals()
	var mi := MeshInstance3D.new()
	mi.name = "TorresRoca"
	mi.mesh = st.commit()
	mi.material_override = _mat_roca(kit, 29.0)
	holder.add_child(mi)


## Como _tubo, pero de pie: la seccion es horizontal (un tubo vertical con
## _tubo tendria la seccion de canto).
func _tubo_vertical(st: SurfaceTool, eje: Array, radios: Array, ruido: FastNoiseLite) -> void:
	var lados := 16
	var n := eje.size()
	var inicio := _contador
	for k in n:
		var p: Vector3 = eje[k]
		for j in lados:
			var th := TAU * float(j) / lados
			var dir := Vector3(cos(th), 0.0, sin(th))
			var q := p + dir * float(radios[k])
			var r := float(radios[k]) * (1.0 + 0.28 * ruido.get_noise_3dv(q) + 0.1 * ruido.get_noise_3dv(q * 3.1))
			st.set_uv(Vector2(float(j) / lados, float(k) / n))
			st.add_vertex(p + dir * r)
	for k in n - 1:
		for j in lados:
			var a := inicio + k * lados + j
			var b := inicio + k * lados + (j + 1) % lados
			st.add_index(a)
			st.add_index(b)
			st.add_index(a + lados)
			st.add_index(b)
			st.add_index(b + lados)
			st.add_index(a + lados)
	_contador += n * lados


# --- Torres de focos: para correr de noche ---
func _monta_focos(e: Dictionary, holder: Node3D, cuerpo: StaticBody3D, pl: Dictionary) -> void:
	if OS.get_environment("SIN_FOCOS") == "1":
		return
	var L := float(e["L"])
	var paso := float(e["paso"])
	var interior := float(pl.get("interior", 1))
	var lat := -interior * (float(e["ancho"]) * 0.5 + 7.0)
	# Donde no van: los tramos con paredes y junto a gradas, boxes y arcos.
	var tapados: Array = []
	for d in pl.get("desfiladeros", []):
		var a := float(d.get("desde", 0.0)) * paso
		var b := float(d.get("hasta", 0.0)) * paso
		tapados.append([a - 30.0, (b if b >= a else b + L) + 30.0])
	var sitios: Array = []
	for d in pl.get("deco", []):
		if d is Dictionary and d.get("i") != null:
			sitios.append(float(d["i"]) * paso)
	for a in pl.get("arcos", []):
		sitios.append(float(a.get("i", 0)) * paso)
	var poste := BoxMesh.new()
	poste.size = Vector3(0.5, 15.0, 0.5)
	var mp := StandardMaterial3D.new()
	mp.albedo_color = Color(0.22, 0.22, 0.24)
	mp.metallic = 0.6
	poste.material = mp
	var cabeza := BoxMesh.new()
	cabeza.size = Vector3(2.6, 1.0, 0.7)
	cabeza.material = _mat_luz(Color(1.0, 0.93, 0.78), 5.0)
	var s := 90.0
	while s < L - 60.0:
		var vale := true
		for tp in tapados:
			var sr := s if s >= float(tp[0]) else s + L
			if sr >= float(tp[0]) and sr <= float(tp[1]):
				vale = false
		for si in sitios:
			var dd := absf(fposmod(s - float(si) + L * 0.5, L) - L * 0.5)
			if dd < 45.0:
				vale = false
		if vale:
			var p := punto_local(e, s, lat)
			var t := rumbo_local(e, s)
			var hacia := Vector3(-t.z, 0.0, t.x) * interior   # hacia la pista
			var mi := MeshInstance3D.new()
			mi.mesh = poste
			mi.position = p + Vector3(0.0, 7.5, 0.0)
			holder.add_child(mi)
			var ca := MeshInstance3D.new()
			ca.mesh = cabeza
			ca.transform = Transform3D(Basis(Vector3.UP, atan2(hacia.x, hacia.z)) * Basis(Vector3.RIGHT, -0.5), p + Vector3(0.0, 15.0, 0.0) + hacia * 0.6)
			holder.add_child(ca)
			var luz := OmniLight3D.new()
			luz.light_color = Color(1.0, 0.92, 0.78)
			# Potencia de estadio: a 14 m de alto tiene que alumbrar la pista entera.
			luz.omni_range = 80.0
			luz.omni_attenuation = 0.6
			luz.light_energy = 10.0
			luz.distance_fade_enabled = true
			luz.distance_fade_begin = 350.0
			luz.distance_fade_length = 120.0
			luz.position = p + Vector3(0.0, 14.0, 0.0) + hacia * 5.0
			luz.visible = not _de_dia
			holder.add_child(luz)
			_luces_noche.append(luz)
			_caja(cuerpo, p + Vector3(0.0, 7.5, 0.0), Vector3(0.6, 15.0, 0.6), 0.0)
		s += 110.0
	# Dentro de los desfiladeros, lamparas colgadas de la pared (cada 60 m, a un lado y a otro).
	var lado_l := 1.0
	for d in pl.get("desfiladeros", []):
		if float(d.get("lado", 1.0)) < 0.0:
			continue
		var a := float(d.get("desde", 0.0)) * paso
		var b := float(d.get("hasta", 0.0)) * paso
		if b < a:
			b += L
		var sl := a + 25.0
		while sl < b - 15.0:
			var sep := float(d.get("sep", 20.0))
			var p2 := punto_local(e, sl, lado_l * (sep + 1.0))
			var t2 := rumbo_local(e, sl)
			var hacia2 := Vector3(-t2.z, 0.0, t2.x) * -lado_l
			var ca2 := MeshInstance3D.new()
			ca2.mesh = cabeza
			ca2.transform = Transform3D(Basis(Vector3.UP, atan2(hacia2.x, hacia2.z)) * Basis(Vector3.RIGHT, -0.6), p2 + Vector3(0.0, 11.0, 0.0))
			holder.add_child(ca2)
			var luz2 := OmniLight3D.new()
			luz2.light_color = Color(1.0, 0.85, 0.6)
			luz2.omni_range = 70.0
			luz2.omni_attenuation = 0.6
			luz2.light_energy = 8.0
			luz2.distance_fade_enabled = true
			luz2.distance_fade_begin = 450.0
			luz2.distance_fade_length = 150.0
			luz2.position = p2 + Vector3(0.0, 10.0, 0.0) + hacia2 * 4.0
			luz2.visible = not _de_dia
			holder.add_child(luz2)
			_luces_noche.append(luz2)
			lado_l = -lado_l
			sl += 60.0


# ------------------------------------------------------------
#  Piezas
# ------------------------------------------------------------

func _multimesh(malla: Mesh, xfs: Array, colores: Array, desplaza: Vector3) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = not colores.is_empty()
	mm.mesh = malla
	mm.instance_count = xfs.size()
	for i in xfs.size():
		var xf: Transform3D = xfs[i]
		xf.origin += xf.basis * desplaza
		mm.set_instance_transform(i, xf)
		if mm.use_colors:
			mm.set_instance_color(i, colores[i])
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	return mi


func _caja(cuerpo: StaticBody3D, centro: Vector3, tam: Vector3, giro: float) -> void:
	var cs := CollisionShape3D.new()
	var b := BoxShape3D.new()
	b.size = tam
	cs.shape = b
	cs.transform = Transform3D(Basis(Vector3.UP, giro), centro)
	cuerpo.add_child(cs)


func _cilindro(cuerpo: StaticBody3D, centro: Vector3, radio: float, alto: float) -> void:
	var cs := CollisionShape3D.new()
	var c := CylinderShape3D.new()
	c.radius = maxf(radio, 0.3)
	c.height = alto
	cs.shape = c
	cs.position = centro
	cuerpo.add_child(cs)


static func _mat_luz(color: Color, energia: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.emission_enabled = energia > 0.0
	m.emission = color
	m.emission_energy_multiplier = energia
	return m


static func _caja_st(st: SurfaceTool, a: Vector3, b: Vector3, col: Color) -> void:
	var v := [Vector3(a.x, a.y, a.z), Vector3(b.x, a.y, a.z), Vector3(b.x, a.y, b.z), Vector3(a.x, a.y, b.z),
		Vector3(a.x, b.y, a.z), Vector3(b.x, b.y, a.z), Vector3(b.x, b.y, b.z), Vector3(a.x, b.y, b.z)]
	for q in [[0, 1, 5, 4], [1, 2, 6, 5], [2, 3, 7, 6], [3, 0, 4, 7], [4, 5, 6, 7]]:
		for k: int in [0, 1, 2, 0, 2, 3]:
			st.set_color(col)
			st.add_vertex(v[q[k]])


static func _tela(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, col: Color) -> void:
	for p in [a, b, c, a, c, d]:
		st.set_color(col)
		st.add_vertex(p)


## La figura del publico (sentada, mirando a -z): tronco, cabeza y brazos (los
## vertices de las manos con UV2.x = 1, que el shader levanta).
static func _publico() -> ArrayMesh:
	if _malla_publico:
		return _malla_publico
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var trozos := [
		[Vector3(-0.2, 0.0, -0.12), Vector3(0.2, 0.62, 0.14), 0.0, 0.0],      # tronco
		[Vector3(-0.11, 0.66, -0.1), Vector3(0.11, 0.9, 0.12), 1.0, 0.0],     # cabeza
		[Vector3(-0.31, 0.25, -0.06), Vector3(-0.21, 0.6, 0.06), 0.0, 1.0],   # brazo
		[Vector3(0.21, 0.25, -0.06), Vector3(0.31, 0.6, 0.06), 0.0, 1.0],
		[Vector3(-0.18, -0.1, -0.45), Vector3(0.18, 0.06, -0.05), 0.0, 0.0],  # muslos
	]
	for tr in trozos:
		var a: Vector3 = tr[0]
		var b: Vector3 = tr[1]
		var v := [Vector3(a.x, a.y, a.z), Vector3(b.x, a.y, a.z), Vector3(b.x, a.y, b.z), Vector3(a.x, a.y, b.z),
			Vector3(a.x, b.y, a.z), Vector3(b.x, b.y, a.z), Vector3(b.x, b.y, b.z), Vector3(a.x, b.y, b.z)]
		for q in [[0, 1, 5, 4], [1, 2, 6, 5], [2, 3, 7, 6], [3, 0, 4, 7], [4, 5, 6, 7]]:
			for k: int in [0, 1, 2, 0, 2, 3]:
				var p: Vector3 = v[q[k]]
				st.set_uv(Vector2(0.0, float(tr[2])))
				# Solo las puntas de los brazos se levantan.
				st.set_uv2(Vector2(float(tr[3]) * (1.0 if p.y > 0.5 else 0.3), 0.0))
				st.set_color(Color.WHITE)
				st.add_vertex(p)
	st.generate_normals()
	_malla_publico = st.commit()
	return _malla_publico


static func _textura_flecha() -> ImageTexture:
	if _tex_flecha:
		return _tex_flecha
	var img := Image.create(128, 64, false, Image.FORMAT_RGBA8)
	img.fill(Color(0.82, 0.1, 0.08))
	for k in 3:
		var x0 := 14 + k * 38
		for y in 64:
			var dx := int(absf(y - 32.0) * 0.55)
			for w in 12:
				var x := x0 + (16 - dx) + w
				if x >= 0 and x < 128 and y > 6 and y < 58:
					img.set_pixel(x, y, Color(0.96, 0.96, 0.92))
	img.generate_mipmaps()
	_tex_flecha = ImageTexture.create_from_image(img)
	return _tex_flecha


static func _textura_cuadros() -> ImageTexture:
	if _tex_cuadros:
		return _tex_cuadros
	var img := Image.create(256, 32, false, Image.FORMAT_RGBA8)
	for x in 256:
		for y in 32:
			var negro := ((x / 16) + (y / 16)) % 2 == 0
			img.set_pixel(x, y, Color(0.05, 0.05, 0.05) if negro else Color(0.95, 0.95, 0.95))
	img.generate_mipmaps()
	_tex_cuadros = ImageTexture.create_from_image(img)
	return _tex_cuadros


# ------------------------------------------------------------
#  Lo que se mueve: semaforo, publico y los de la casa
# ------------------------------------------------------------

func _al_estado(d: Dictionary) -> void:
	var id := str(d.get("circuitoId", ""))
	if not _circ.has(id):
		return
	var e: Dictionary = _circ[id]
	e["estado"] = d
	e["estado_t"] = _reloj


func estado_de(e: Dictionary) -> Dictionary:
	if _reloj - float(e["estado_t"]) > ESTADO_CADUCA:
		return {}
	return e["estado"]


func _semaforo(e: Dictionary, _ahora: float) -> void:
	var luces: Array = e["semaforo"]
	if luces.is_empty():
		return
	var est := estado_de(e)
	var fase := str(est.get("estado", ""))
	var quiere := ""
	if fase == "salida":
		var quedan := float(est.get("quedan", 0)) / 1000.0
		quiere = "r%d" % clampi(5 - int(ceil(quedan)) + 1, 0, 5)
	elif fase == "corriendo" and float(est.get("reloj", 0)) < 4000.0:
		quiere = "v"
	if quiere == str(e.get("sem_estado", "")):
		return
	e["sem_estado"] = quiere
	for k in luces.size():
		var mi := luces[k] as MeshInstance3D
		if not is_instance_valid(mi):
			continue
		if quiere == "v":
			mi.material_override = _mat_luz(Color(0.2, 1.0, 0.3), 4.0)
		elif quiere.begins_with("r") and k < int(quiere.substr(1)):
			mi.material_override = _mat_luz(Color(1.0, 0.12, 0.08), 4.0)
		else:
			mi.material_override = _mat_luz(Color(0.15, 0.05, 0.05), 0.0)


func _animo(e: Dictionary, delta: float) -> void:
	var gradas: Array = e["gradas"]
	if gradas.is_empty():
		return
	var cerca: Array = []
	for id in (e["pilotos"] as Dictionary).keys():
		var sp = e["pilotos"][id]["sp"]
		if is_instance_valid(sp):
			cerca.append(_a_holder(e, (sp as Node3D).global_position))
	var mio := get_tree().get_first_node_in_group("speeder_montado") as Node3D
	if mio:
		cerca.append(_a_holder(e, mio.global_position))
	var en_carrera := str(estado_de(e).get("estado", "")) in ["corriendo", "salida"]
	for g in gradas:
		var quiere := 0.25 if en_carrera else 0.05
		for p in cerca:
			if (p as Vector3).distance_to(g["pos"]) < 70.0:
				quiere = 1.0
		g["animo"] = lerpf(float(g["animo"]), quiere, 1.0 - exp(-(4.0 if quiere > float(g["animo"]) else 0.8) * delta))
		(g["mat"] as ShaderMaterial).set_shader_parameter("animo", g["animo"])


## Los de la casa: aparecen al haber carrera y estar cerca, y se mueven con
## lo que manda el servidor (extrapolado entre mensajes).
func _pilotos(e: Dictionary, delta: float, _ahora: float, _cam: Camera3D, d_cam: float) -> void:
	var est := estado_de(e)
	var lista: Array = est.get("pilotos", []) if (d_cam < RANGO_PILOTOS and is_instance_valid(planeta)) else []
	if OS.get_environment("SIN_RIVALES") == "1":
		lista = []
	var vivos := {}
	var pl: Dictionary = (e["datos"] as Dictionary).get("plano", {})
	for p in lista:
		if int(p[2]) != 0 and not retransmision:
			continue   # los jugadores ya se ven con su speeder
		var id := str(p[0])
		vivos[id] = true
		var r: Dictionary = (e["pilotos"] as Dictionary).get(id, {})
		if r.is_empty():
			r = _nuevo_piloto(e, id, pl)
			if r.is_empty():
				continue
			if int(p[2]) != 0:
				r["nombre"] = str(p[1])
				r["jugador"] = true
			e["pilotos"][id] = r
			r["d"] = float(p[3])
			r["lat"] = float(p[4])
		# Lo del servidor, a la hora en que llego; aqui se sigue a su velocidad.
		if float(r.get("visto", -1.0)) != float(e["estado_t"]):
			r["visto"] = float(e["estado_t"])
			r["d_srv"] = float(p[3])
			r["lat_srv"] = float(p[4])
			r["v"] = float(p[5])
			r["pos"] = int(p[7])
			r["est"] = str(p[8])
		r["d_srv"] = float(r["d_srv"]) + float(r["v"]) * delta
		r["d"] = float(r["d"]) + float(r["v"]) * delta
		r["d"] = lerpf(float(r["d"]), float(r["d_srv"]), 1.0 - exp(-3.0 * delta))
		r["lat"] = lerpf(float(r["lat"]), float(r["lat_srv"]), 1.0 - exp(-4.0 * delta))
		_coloca_piloto(e, r, delta)
	for id in (e["pilotos"] as Dictionary).keys():
		if not vivos.has(id):
			var sp = e["pilotos"][id]["sp"]
			if is_instance_valid(sp):
				(sp as Node).queue_free()
			(e["pilotos"] as Dictionary).erase(id)


func _nuevo_piloto(e: Dictionary, id: String, pl: Dictionary) -> Dictionary:
	var rival: Dictionary = {}
	for r in pl.get("rivales", []):
		if r is Dictionary and str(r.get("id", "")) == id:
			rival = r
	var sp = SPEEDER.new()
	sp.remoto = true
	sp.top_level = true
	sp.planeta = planeta
	if not retransmision:
		sp.add_to_group("speeder_carrera")
	(e["nodo"] as Node3D).add_child(sp)
	sp.name = "Rival_" + id
	sp._patas = 0.0
	sp._patas_red = 0.0
	sp.pon_jinete(true, str(rival.get("atuendo", "Bandido_Swoop")))
	var polvo = sp.get("_polvo")
	if polvo is CPUParticles3D:
		(polvo as CPUParticles3D).amount = 30
	var etiqueta := Label3D.new()
	etiqueta.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	etiqueta.fixed_size = true
	etiqueta.pixel_size = 0.0011
	etiqueta.font_size = 24
	etiqueta.outline_size = 6
	etiqueta.no_depth_test = false
	var col: Array = rival.get("color", [1.0, 1.0, 1.0])
	etiqueta.modulate = Color(float(col[0]), float(col[1]), float(col[2]))
	etiqueta.position = Vector3(0.0, 3.0, 0.0)
	etiqueta.visibility_range_begin = 8.0
	etiqueta.visibility_range_end = 300.0
	if retransmision:
		# En la tele ya estan los rotulos: el nombre solo de cerca, y pequeño.
		etiqueta.pixel_size = 0.0005
		etiqueta.font_size = 20
		etiqueta.outline_size = 4
		etiqueta.visibility_range_end = 90.0
	sp.add_child(etiqueta)
	return {"sp": sp, "etiqueta": etiqueta, "nombre": str(rival.get("nombre", id)), "d": 0.0, "lat": 0.0,
		"d_srv": 0.0, "lat_srv": 0.0, "v": 0.0, "pos": 0, "visto": -1.0, "h": NAN}


func _coloca_piloto(e: Dictionary, r: Dictionary, delta: float) -> void:
	var sp = r["sp"]
	if not is_instance_valid(sp):
		return
	var s := float(r["d"])
	var p := punto_local(e, s, float(r["lat"]))
	var objetivo := p.y + SPEEDER.LEVITA
	var h: float = r["h"]
	h = objetivo if is_nan(h) else maxf(lerpf(h, objetivo, 1.0 - exp(-10.0 * delta)), objetivo - 0.05)
	r["h"] = h
	p.y = h
	var g := _a_global(e, p)
	var antes: Vector3 = sp.adelante
	var arriba: Vector3 = (g - planeta.global_position).normalized() if is_instance_valid(planeta) else Vector3.UP
	var ade := rumbo_en(e, s + 6.0)
	ade = (ade - arriba * ade.dot(arriba)).normalized()
	sp.global_position = g
	sp.arriba = arriba
	sp.adelante = ade
	sp.rapidez = float(r["v"])
	if delta > 0.0:
		var giro := antes.signed_angle_to(ade, arriba) / delta
		var k := 1.0 - exp(-4.0 * delta)
		sp._giro = lerpf(sp._giro, clampf(giro / SPEEDER.GIRO_RAPIDO, -1.0, 1.0), k)
		sp._alabeo = lerpf(sp._alabeo, -clampf(giro / 1.2, -1.0, 1.0) * SPEEDER.ALABEO_MAX * clampf(float(r["v"]) / 30.0, 0.0, 1.0), k)
	var et := r["etiqueta"] as Label3D
	if is_instance_valid(et):
		et.text = (Idioma.t("%d · %s") % [int(r["pos"]), str(r["nombre"])]) if int(r["pos"]) > 0 else str(r["nombre"])
