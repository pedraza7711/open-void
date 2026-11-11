extends Node3D

# ============================================================
#  LA OBRA DE UNA CASA: LO QUE EL JUGADOR HA LEVANTADO A MANO
#
#  Hijo del holder de la casa (PlanetHousing), en sus coordenadas: x a la
#  derecha, z hacia la puerta, y hacia arriba desde la cubierta. Las piezas
#  son las de s_obra_catalog y los modelos los del kit cv_
#  (tools/blender_vivienda_kit.py): assets/vivienda/cv_<tipo>_<acabado>.glb.
#  Las piezas de los kits de los pueblos (server/obra_kits.js: pb_, pn_, pt_,
#  pe_, pm_ y los interiores) usan el modelo del pueblo tal cual, con su color
#  (PuebloDesierto.malla), y sus cajas de colision del kit.json.
#
#  REJILLA GIRADA: este nodo va girado `rejilla` (rad) dentro del holder, y
#  todo lo de dentro esta en coordenadas de la rejilla (ObraGeometria.forma
#  hace la misma cuenta en el servidor). Las losas sueltas (losa, losa_media)
#  se dibujan con el modelo del suelo, a su tamaño.
#
#  DIBUJO: un MultiMesh por modelo, para que 400 piezas no sean 400 nodos.
#  Las puertas, que se abren, van sueltas.
#
#  SUELO: como en la cantina de los pueblos, el de los pisos de arriba y el
#  de la escalera lo da suelo_en() (grupo local_pueblo, lo consulta
#  PilotFPSController._suelo_local), con la misma cuenta que dibuja. El del
#  piso 0 es el terreno allanado: sus losas van enterradas. Las paredes, las
#  columnas y las losas de arriba llevan ademas caja de colision, para no
#  atravesarlas.
# ============================================================

const Geo := preload("res://scripts/ObraGeometria.gd")
# PuebloDesierto se carga al pedirlo, no con preload: esta clase la precargan DecoGeometria y
# PlanetHousing, y PuebloDesierto nombra autoloads que en los bancos con --script aun no existen.
const RUTA_PUEBLO := "res://scripts/PuebloDesierto.gd"
static var _pueblo: GDScript = null

const RUTA := "res://assets/vivienda/cv_%s_%s.glb"
# Las de los kits de los pueblos se piden asi a _malla().
const DE_KIT := "kit:"
# Lo que se puede subir de golpe al pisar un suelo o una escalera (un escalon).
const SUBE := 0.6
const SUBE_ESCALERA := 0.8
# Distancia a la que se abre sola una puerta, y lo que gira.
const PUERTA_CERCA := 2.2
const PUERTA_ABIERTA := deg_to_rad(-100.0)
const RANGO_DIBUJO := 600.0

static var _mallas: Dictionary = {}     # ruta -> Mesh (o null)

var datos: Dictionary = {}
var _suelos: Dictionary = {}            # "i:j:n" -> true, los que se pisan (n > 0)
var _escaleras: Array = []              # [Transform3D, piso]
var _puertas: Array = []                # Node3D de las bisagras


func _ready() -> void:
	add_to_group("local_pueblo")


# Rehace todo con los datos de la casa (lista `piezas`). Con unas pocas
# centenas de piezas es mas barato y mas seguro que tocar instancias sueltas.
func monta(h: Dictionary) -> void:
	datos = h
	transform = Transform3D(Basis(Vector3.UP, float(h.get("rejilla", 0.0))), Vector3.ZERO)
	for n in get_children():
		n.queue_free()
	_suelos.clear()
	_escaleras.clear()
	_puertas.clear()
	var red := get_node_or_null("/root/NetworkManager")
	var cat: Dictionary = red.obra_catalogo if red else {}
	var por_modelo := {}
	var cuerpo := StaticBody3D.new()
	cuerpo.name = "Obra"
	add_child(cuerpo)
	for p in h.get("piezas", []):
		if not (p is Dictionary):
			continue
		var tipo := str(p.get("tipo", ""))
		var e: Dictionary = cat.get(tipo, {})
		var xf := Geo.transform_de(p)
		var ruta := ruta_de(tipo, str(p.get("acabado", "piedra")), e)
		if not por_modelo.has(ruta):
			por_modelo[ruta] = []
		(por_modelo[ruta] as Array).append(transform_dibujo(p, e))
		var n := int(p.get("p", 0))
		if str(p.get("r", "")) == "c" and bool(e.get("pisable", false)) and n > 0:
			_suelos["%d:%d:%d" % [int(p["i"]), int(p["j"]), n]] = true
		if tipo == "escalera":
			_escaleras.append([xf, n])
		if tipo == "pared_puerta":
			_pon_puerta(xf, str(p.get("acabado", "piedra")))
		for caja in _cajas(tipo, e, n):
			var cs := CollisionShape3D.new()
			var sh := BoxShape3D.new()
			sh.size = caja[1]
			cs.shape = sh
			cs.transform = xf * (caja[0] as Transform3D)
			cuerpo.add_child(cs)
	for ruta in por_modelo:
		var malla := _malla(ruta)
		var lista: Array = por_modelo[ruta]
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		if malla == null:
			var b := BoxMesh.new()
			b.size = Vector3(1, 1, 1)
			malla = b
		mm.mesh = malla
		mm.instance_count = lista.size()
		for k in range(lista.size()):
			mm.set_instance_transform(k, lista[k])
		var mi := MultiMeshInstance3D.new()
		mi.multimesh = mm
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		mi.visibility_range_end = RANGO_DIBUJO
		add_child(mi)


## El modelo de una pieza: el del kit cv_ con su acabado, o el del pueblo si sale de un kit de pueblo.
static func ruta_de(tipo: String, acabado: String, e: Dictionary) -> String:
	if es_de_kit(e):
		return DE_KIT + tipo
	if LOSAS_SUELTAS.has(tipo):
		return RUTA % ["suelo", acabado]
	return RUTA % [tipo, acabado]


## Donde se DIBUJA una pieza. Igual que Geo.transform_de, salvo las losas del piso 0: su
## cara de arriba cae justo en el terreno allanado (que, por la curva del planeta, queda a
## lo sumo 3 mm por debajo) y las dos se pisaban al pintarse, con un parpadeo. Se suben
## ALZA_LOSA_0 solo en el dibujo; se sigue pisando el terreno, sin colision propia.
## SIN_ALZA_LOSA=1 lo deja como estaba, para comparar (client/tests/obra_losas_real.gd).
static var ALZA_LOSA_0 := 0.0 if OS.get_environment("SIN_ALZA_LOSA") != "" else 0.03
# Las losas sueltas: el modelo del suelo (3 x 3 m) a su tamaño, y un poco mas arriba que
# las de rejilla del piso 0 para no pisarse con ellas ni con el suelo de un piso.
const LOSAS_SUELTAS := ["losa", "losa_media"]
const ALZA_LOSA_SUELTA := 0.05


static func transform_dibujo(p: Dictionary, e: Dictionary) -> Transform3D:
	var xf := Geo.transform_de(p)
	if str(p.get("r", "")) == "c" and bool(e.get("pisable", false)) and int(p.get("p", 0)) == 0:
		xf.origin.y += ALZA_LOSA_0
	elif LOSAS_SUELTAS.has(str(p.get("tipo", ""))):
		var k := float(e.get("ancho", Geo.CELDA)) / Geo.CELDA
		xf.basis = xf.basis.scaled_local(Vector3(k, 1.0, k))
		xf.origin.y += ALZA_LOSA_SUELTA
	return xf


static func _pueblo_gd() -> GDScript:
	if _pueblo == null:
		_pueblo = load(RUTA_PUEBLO) as GDScript
	return _pueblo


static func es_de_kit(e: Dictionary) -> bool:
	return str(e.get("kit", "vivienda")) != "vivienda"


static func _malla(ruta: String) -> Mesh:
	if _mallas.has(ruta):
		return _mallas[ruta]
	var m: Mesh = null
	if ruta.begins_with(DE_KIT):
		m = _pueblo_gd().malla(ruta.substr(DE_KIT.length()))
	elif ResourceLoader.exists(ruta):
		var esc := load(ruta) as PackedScene
		if esc != null:
			var raiz := esc.instantiate()
			var mi := _primera_malla(raiz)
			if mi != null:
				m = mi.mesh
			raiz.free()
	_mallas[ruta] = m
	return m


static func _primera_malla(n: Node) -> MeshInstance3D:
	if n is MeshInstance3D:
		return n
	for h in n.get_children():
		var r := _primera_malla(h)
		if r != null:
			return r
	return null


# Cajas de colision de una pieza, en sus coordenadas: [Transform3D, tamaño].
static func _cajas(tipo: String, e: Dictionary, piso: int) -> Array:
	if es_de_kit(e):
		# Las mismas cajas que en el pueblo: [cx, cy, cz, ancho, alto, fondo] del kit.json.
		var out: Array = []
		for b in (_pueblo_gd().kit().get("piezas", {}) as Dictionary).get(tipo, []):
			if b is Array and b.size() >= 6:
				out.append([Transform3D(Basis(), Vector3(float(b[0]), float(b[1]), float(b[2]))),
					Vector3(maxf(float(b[3]), 0.05), maxf(float(b[4]), 0.05), maxf(float(b[5]), 0.05))])
		return out
	var C := Geo.CELDA
	var H := Geo.ALTO
	var L := C + Geo.GROSOR_PARED
	match tipo:
		"suelo":
			# La del piso 0 la pone el terreno allanado.
			return [] if piso == 0 else [[Transform3D(Basis(), Vector3(0, -Geo.GROSOR_SUELO * 0.5, 0)), Vector3(C, Geo.GROSOR_SUELO, C)]]
		"techo_inclinado":
			var ang := atan2(1.5, C)
			var largo := sqrt(C * C + 1.5 * 1.5)
			return [[Transform3D(Basis(Vector3.RIGHT, ang), Vector3(0, 0.75, 0)), Vector3(C, 0.12, largo)]]
		"escalera":
			# Por debajo de la rampa (que la pisa suelo_en), para no colarse por un lado.
			var ang_e := atan2(H, 2.0 * C)
			var largo_e := sqrt(4.0 * C * C + H * H)
			var bajo := 0.3
			return [[Transform3D(Basis(Vector3.RIGHT, ang_e), Vector3(0, H * 0.5, -C * 0.5)) * Transform3D(Basis(), Vector3(0, -bajo * 0.5 - 0.05, 0)),
				Vector3(1.8, bajo, largo_e)]]
		"pared", "pared_ventana":
			return [[Transform3D(Basis(), Vector3(0, H * 0.5, 0)), Vector3(L, H, Geo.GROSOR_PARED)]]
		"pared_puerta":
			var lado := (L - 1.2) * 0.5
			return [[Transform3D(Basis(), Vector3(-(0.6 + lado * 0.5), H * 0.5, 0)), Vector3(lado, H, Geo.GROSOR_PARED)],
				[Transform3D(Basis(), Vector3(0.6 + lado * 0.5, H * 0.5, 0)), Vector3(lado, H, Geo.GROSOR_PARED)],
				[Transform3D(Basis(), Vector3(0, (2.2 + H) * 0.5, 0)), Vector3(1.2, H - 2.2, Geo.GROSOR_PARED)]]
		"toldo", "losa", "losa_media":
			return []
	if e.is_empty():
		return []
	var y0 := float(e.get("elevacion", 0.0))
	var y1 := float(e.get("alto", 1.0))
	var w := float(e.get("ancho", 1.0))
	if str(e.get("ranura", "")) == "borde":
		w = L
	return [[Transform3D(Basis(), Vector3(0, (y0 + y1) * 0.5, 0)), Vector3(w, maxf(y1 - y0, 0.05), float(e.get("fondo", 1.0)))]]


func _pon_puerta(xf: Transform3D, acabado: String) -> void:
	var bisagra := Node3D.new()
	bisagra.name = "Puerta"
	bisagra.transform = xf * Transform3D(Basis(), Vector3(-0.6, 0, 0))
	var malla := _malla(RUTA % ["hoja", acabado])
	if malla != null:
		var mi := MeshInstance3D.new()
		mi.mesh = malla
		bisagra.add_child(mi)
	bisagra.set_meta("abierta", 0.0)
	bisagra.set_meta("base", bisagra.transform.basis)
	add_child(bisagra)
	_puertas.append(bisagra)


func _process(delta: float) -> void:
	if _puertas.is_empty():
		return
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	# El piloto es lo que abre; la camara esta en su cabeza.
	var yo := to_local(cam.global_position)
	for b in _puertas:
		var bis := b as Node3D
		var base: Basis = bis.get_meta("base")
		var centro := bis.transform.origin + base * Vector3(0.6, 1.1, 0)
		var quiere := 1.0 if centro.distance_to(yo) < PUERTA_CERCA else 0.0
		var a := move_toward(float(bis.get_meta("abierta")), quiere, delta * 2.5)
		if a == float(bis.get_meta("abierta")):
			continue
		bis.set_meta("abierta", a)
		bis.transform = Transform3D(base * Basis(Vector3.UP, PUERTA_ABIERTA * smoothstep(0.0, 1.0, a)), bis.transform.origin)


# Altura (en coordenadas de esta obra) del suelo que se pisa en `g`, o NAN
# si ahi no hay nada de la obra: un suelo de arriba o una escalera, nunca
# mas de un escalon por encima de los pies.
func suelo_en(g: Vector3) -> float:
	if _suelos.is_empty() and _escaleras.is_empty():
		return NAN
	var l := to_local(g)
	var mejor := NAN
	var i := int(roundf(l.x / Geo.CELDA))
	var j := int(roundf(l.z / Geo.CELDA))
	for n in range(1, 9):
		if _suelos.has("%d:%d:%d" % [i, j, n]):
			var h := n * Geo.ALTO
			if h <= l.y + SUBE and (is_nan(mejor) or h > mejor):
				mejor = h
	for es in _escaleras:
		var s: Vector3 = (es[0] as Transform3D).affine_inverse() * l
		if absf(s.x) > 1.0 or s.z > Geo.CELDA * 0.5 or s.z < -Geo.CELDA * 1.5:
			continue
		var t := clampf((Geo.CELDA * 0.5 - s.z) / (2.0 * Geo.CELDA), 0.0, 1.0)
		var h2 := int(es[1]) * Geo.ALTO + Geo.ALTO * t
		if h2 <= l.y + SUBE_ESCALERA and (is_nan(mejor) or h2 > mejor):
			mejor = h2
	return mejor
