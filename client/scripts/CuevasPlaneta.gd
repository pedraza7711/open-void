extends Node3D
## LAS CUEVAS DE UN PLANETA (28/10/2026): la boca en su ladera y, bajo tierra, el interior con el
## tolmo y el cofre (server/cuevas.js; el juego en server/juego/cuevas.js y server/tolmo_ia.js).
##
##  - LA BOCA (kit cu_, tools/blender_cuevas_kit.py) se carga en otro hilo a MONTA_BOCA m y se monta
##    en su marco (Basis(ex, n, ez) con el giro, origen en el suelo de la boca), con la colisión de la
##    roca y lo que hay delante: el campamento de la expedición, huesos y rocalla. El terreno bajo su
##    túnel ya viene rebajado (NetworkManager.get_allanados_for_planet).
##  - EL INTERIOR va bajo tierra en el propio planeta, en su marco (el de la boca con `giroInt` y
##    `prof` m más abajo): las piezas de la cadena con su colisión, las luces y el atrezo de sus
##    anclas, el cofre (con la tapa en su bisagra) y el tolmo (Tolmo.gd). Se monta a MONTA_INT m.
##  - EL PASO: en el umbral de la boca un fundido a negro lleva al piloto a la entrada del interior,
##    y en la entrada del interior, de vuelta delante de la boca. El servidor sabe que está dentro
##    por dónde tiene los pies.
##  - DENTRO: el control a pie manda la colisión de la roca (contiene(), grupo "cueva_interior"); el
##    cielo y el sol se apagan (LuzSitio.bajo_techo); para el arma es una base sin guardias
##    (grupo "bases_desierto": nodo_de/datos_de con el id `cueva:<id>`, ArmaSuperficie hace el resto).
##  - Lo que manda el servidor: el tolmo y el cofre (s_cueva_estado), las piedras en vuelo
##    (s_cueva_piedra / s_cueva_impacto), el zarpazo, el puñetazo y la muerte (s_cueva_suceso) y el
##    cofre abierto (s_cueva_cofre). [E] junto al cofre lo abre.
##
## SIN_CUEVAS=1 no monta nada.

const DIR := "res://assets/cuevas/"
const TOLMO := preload("res://scripts/Tolmo.gd")
const ROCA_SHADER := preload("res://shaders/cueva_roca.gdshader")
const AMBIENTE := preload("res://scripts/AmbientePlaneta.gd")
const BOSQUES := preload("res://scripts/Bosques.gd")
const TERRENO := preload("res://scripts/PlanetTerrain.gd")
const MONTA_BOCA := 2500.0
const DESMONTA_BOCA := 3200.0
const MONTA_INT := 700.0
const DESMONTA_INT := 900.0
const UMBRAL := 1.8          # m del umbral (o de la salida del interior) para pasar
const ALCANCE_COFRE := 3.4
const ROCAS := ["cu_boca_a", "cu_boca_b", "cu_recto", "cu_curva_i", "cu_curva_d", "cu_bajada", "cu_estrecho",
	"cu_sala", "cu_sala_lado", "cu_guarida"]
const ATREZO := {"hongos": "cu_hongos", "cristales": "cu_cristales", "rocalla": "cu_rocalla", "huesos": "cu_huesos",
	"nido": "cu_nido", "charco": "cu_charco", "charca": "cu_charco_grande", "expedicion": "cu_expedicion",
	"piedra": "cu_piedras"}
const FUNDIDO := 0.35

## Cuánto está la cámara bajo techo (0 al aire libre, 1 dentro de una cueva): lo lee LuzSitio para
## apagar el sol y el cielo. Aquí y no en LuzSitio: así este script no arrastra a ShipController.
static var bajo_techo := 0.0
# Hay un CuevasPlaneta por planeta y todos corren cada fotograma: manda el que tiene la cámara bajo
# techo (si no, el de otro planeta lo devolvía a 0 en el mismo fotograma).
static var _dueno_techo := 0

var planet_id := ""
var surface: Node = null      # PlanetSurface: los colores del planeta (la roca de la boca toma los suyos)
var planet_radius := 7000.0
var lista: Array = []

var _kit: Dictionary = {}
var _bocas: Dictionary = {}        # id -> {nodo}
var _interiores: Dictionary = {}   # id -> {nodo, cajas, tolmo, tapa, cofre_pos, piedras, abierto}
var _pedidas: Dictionary = {}      # ruta -> true (carga en otro hilo)
var _apagado := OS.get_environment("SIN_CUEVAS") == "1"
var _mat_roca: ShaderMaterial
var _mat_velo: StandardMaterial3D
var _fundido: ColorRect
var _capa: CanvasLayer
var _aviso: Label
var _t_aviso := 0.0
var _vida: ProgressBar
var _pasando := false
var _bajo := 0.0
var _linterna_nuestra := false    # la linterna del piloto la encendió la cueva al entrar
var _cueva_dentro := ""           # la cueva cuyo interior tiene ahora mismo al piloto
var _e_antes := false
var _piedra_malla: Mesh = null


func setup(radio: float, cuevas: Array) -> void:
	planet_radius = radio
	lista = cuevas.filter(func(c): return c is Dictionary)
	var j = JSON.parse_string(FileAccess.get_file_as_string(DIR + "kit.json"))
	_kit = j if j is Dictionary else {}


func _ready() -> void:
	add_to_group("bases_desierto")
	add_to_group("cueva_interior")
	var red := get_node_or_null("/root/NetworkManager")
	if red:
		red.cueva_estado.connect(_al_estado)
		red.cueva_piedra.connect(_al_piedra)
		red.cueva_impacto.connect(_al_impacto)
		red.cueva_suceso.connect(_al_suceso)
		red.cueva_cofre.connect(_al_cofre)
	# la roca (shaders/cueva_roca.gdshader): el gris del kit da la luz de cada faceta y el color lo pone
	# el planeta; dentro, solo el tinte (la tierra y el polvo van en el material de cada boca, _mat_boca)
	_mat_roca = ShaderMaterial.new()
	_mat_roca.shader = ROCA_SHADER
	var ruido := NoiseTexture2D.new()
	ruido.width = 256
	ruido.height = 256
	ruido.seamless = true
	var fn := FastNoiseLite.new()
	fn.frequency = 0.03
	fn.fractal_octaves = 5
	ruido.noise = fn
	var rampa := Gradient.new()
	rampa.set_color(0, Color(0.6, 0.6, 0.6))
	rampa.set_color(1, Color(1.1, 1.1, 1.1))
	ruido.color_ramp = rampa
	_mat_roca.set_shader_parameter("ruido", ruido)
	_mat_roca.set_shader_parameter("tinte_roca", _tinte_roca())
	_mat_velo = StandardMaterial3D.new()
	_mat_velo.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_mat_velo.albedo_color = Color.BLACK
	_mat_velo.cull_mode = BaseMaterial3D.CULL_DISABLED


func _exit_tree() -> void:
	if _dueno_techo == get_instance_id():
		_dueno_techo = 0
		bajo_techo = 0.0
	var red := get_node_or_null("/root/NetworkManager")
	if red == null:
		return
	for par in [[red.cueva_estado, _al_estado], [red.cueva_piedra, _al_piedra],
			[red.cueva_impacto, _al_impacto], [red.cueva_suceso, _al_suceso], [red.cueva_cofre, _al_cofre]]:
		if par[0].is_connected(par[1]):
			par[0].disconnect(par[1])


# ------------------------------------------------------------ marcos

func _n(c: Dictionary) -> Vector3:
	return Vector3(float(c.get("nx", 0)), float(c.get("ny", 1)), float(c.get("nz", 0))).normalized()


func _base(c: Dictionary) -> Basis:
	var ex: Array = c.get("ex", [1, 0, 0])
	var ez: Array = c.get("ez", [0, 0, 1])
	return Basis(Vector3(float(ex[0]), float(ex[1]), float(ex[2])), _n(c), Vector3(float(ez[0]), float(ez[1]), float(ez[2])))


func marco_boca(c: Dictionary) -> Transform3D:
	return Transform3D(_base(c) * Basis(Vector3.UP, float(c.get("giro", 0.0))), _n(c) * float(c.get("r0", planet_radius)))


func marco_interior(c: Dictionary) -> Transform3D:
	return Transform3D(_base(c) * Basis(Vector3.UP, float(c.get("giroInt", 0.0))),
		_n(c) * (float(c.get("r0", planet_radius)) - float(c.get("prof", 60.0))))


# ------------------------------------------------------------ cada fotograma

func _process(delta: float) -> void:
	if _apagado or lista.is_empty():
		return
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var p := to_local(cam.global_position)
	for c in lista:
		var id := str(c.get("id", ""))
		var boca := marco_boca(c).origin
		var d := p.distance_to(boca)
		if _bocas.has(id):
			if d > DESMONTA_BOCA:
				(_bocas[id]["nodo"] as Node).queue_free()
				_bocas.erase(id)
		elif d < MONTA_BOCA:
			_monta_boca(id, c)
		if _interiores.has(id):
			if d > DESMONTA_INT and _cueva_dentro != id:
				(_interiores[id]["nodo"] as Node).queue_free()
				_interiores.erase(id)
		elif d < MONTA_INT:
			_monta_interior(id, c)
	_paso_y_luz(delta, cam)
	_cofre_cerca()
	if _t_aviso > 0.0:
		_t_aviso -= delta
		if _t_aviso <= 0.0 and _aviso:
			_aviso.visible = false
	_mueve_piedras(delta)


## Carga en otro hilo; devuelve el recurso cuando está (o null).
func _carga(nombre: String) -> Resource:
	var ruta := DIR + nombre + ".glb"
	if ResourceLoader.has_cached(ruta):
		return load(ruta)
	if not _pedidas.has(ruta):
		_pedidas[ruta] = true
		ResourceLoader.load_threaded_request(ruta)
		return null
	if ResourceLoader.load_threaded_get_status(ruta) == ResourceLoader.THREAD_LOAD_LOADED:
		return ResourceLoader.load_threaded_get(ruta)
	return null


func _todas(nombres: Array) -> Dictionary:
	var out := {}
	var listas := true
	for n in nombres:
		var r := _carga(n)
		if r == null:
			listas = false
		else:
			out[n] = r
	return out if listas else {}


func _pieza(nombre: String, escena: PackedScene, colision: bool) -> Node3D:
	var nodo: Node3D = escena.instantiate()
	nodo.name = nombre
	for mi in nodo.find_children("*", "MeshInstance3D", true, false):
		var m: MeshInstance3D = mi
		if nombre in ROCAS:
			m.material_override = _mat_roca
		elif nombre.ends_with("_velo"):
			m.material_override = _mat_velo
			m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if colision and m.mesh:
			var forma := ConcavePolygonShape3D.new()
			forma.set_faces(m.mesh.get_faces())
			var cuerpo := StaticBody3D.new()
			cuerpo.name = "Roca"
			var cs := CollisionShape3D.new()
			cs.shape = forma
			cuerpo.add_child(cs)
			m.add_child(cuerpo)
	return nodo


func _anclas(nombre: String) -> Array:
	return (_kit.get("anclas", {}) as Dictionary).get(nombre, [])


func _pon_atrezo(holder: Node3D, base: Transform3D, anclas: Array, escenas: Dictionary, semilla: int) -> void:
	var k := 0
	for an in anclas:
		k += 1
		var tipo := str(an[0])
		var pos := Vector3(float(an[1]), float(an[2]), float(an[3]))
		if tipo == "luz":
			var luz := OmniLight3D.new()
			luz.light_color = Color(float(an[4]), float(an[5]), float(an[6]))
			luz.omni_range = float(an[7])
			luz.light_energy = 1.6
			luz.shadow_enabled = false
			luz.position = base * pos
			holder.add_child(luz)
			continue
		if not ATREZO.has(tipo) or not escenas.has(ATREZO[tipo]):
			continue
		var n := _pieza(ATREZO[tipo], escenas[ATREZO[tipo]], tipo == "rocalla" or tipo == "expedicion")
		var giro := deg_to_rad(float(an[4])) if an.size() > 4 and tipo != "charca" else float((semilla * 47 + k * 113) % 360) * PI / 180.0
		n.transform = base * Transform3D(Basis(Vector3.UP, giro), pos)
		if tipo == "charca" and an.size() > 4:
			n.scale = Vector3.ONE * float(an[4])
		holder.add_child(n)
		# lo que brilla alumbra (hongos, cristales; la baliza de la expedición, en rojo)
		for an2 in _anclas(ATREZO[tipo]):
			if str(an2[0]) == "luz":
				var luz2 := OmniLight3D.new()
				luz2.light_color = Color(float(an2[4]), float(an2[5]), float(an2[6]))
				luz2.omni_range = float(an2[7])
				luz2.light_energy = 1.2
				luz2.position = Vector3(float(an2[1]), float(an2[2]), float(an2[3]))
				n.add_child(luz2)
			elif str(an2[0]) == "baliza":
				var luz3 := OmniLight3D.new()
				luz3.light_color = Color(1.0, 0.15, 0.05)
				luz3.omni_range = 6.0
				luz3.light_energy = 2.0
				luz3.position = Vector3(float(an2[1]), float(an2[2]), float(an2[3]))
				n.add_child(luz3)


func _monta_boca(id: String, c: Dictionary) -> void:
	var boca := str(c.get("boca", "cu_boca_a"))
	var escenas := _todas([boca, boca + "_velo", "cu_expedicion", "cu_huesos", "cu_rocalla"])
	if escenas.is_empty():
		return
	var nodo := Node3D.new()
	nodo.name = "Boca_" + id
	nodo.transform = marco_boca(c)
	add_child(nodo)
	var pz := _pieza(boca, escenas[boca], true)
	var mb := _mat_boca(c)
	var rej := _rejilla_boca(c)
	mb.set_shader_parameter("relieve", rej["tex"])
	mb.set_shader_parameter("relieve_rect", rej["rect"])
	mb.set_shader_parameter("entrada_x", rej["entrada_x"])
	for mi in pz.find_children("*", "MeshInstance3D", true, false):
		(mi as MeshInstance3D).material_override = mb
		for cs in mi.find_children("*", "CollisionShape3D", true, false):
			var forma := (cs as CollisionShape3D).shape as ConcavePolygonShape3D
			if forma:
				forma.set_faces(_hunde_caras(forma.get_faces(), rej))
	nodo.add_child(pz)
	nodo.add_child(_pieza(boca + "_velo", escenas[boca + "_velo"], false))
	_pon_atrezo(nodo, Transform3D.IDENTITY, _anclas(boca), escenas, hash(id))
	_bocas[id] = {"nodo": nodo}


## El color de la roca del planeta: la de sus paredes (la que asoma en las laderas donde van las bocas),
## con algo de su roca. Con un gris igual en todos los mundos, en uno ocre salía un gris frío ajeno.
func _tinte_roca() -> Color:
	if surface == null:
		return Color(0.42, 0.38, 0.34)
	return (surface.get("_col_cliff") as Color).lerp(surface.get("_col_roca") as Color, 0.4)


## El suelo donde está la boca, como lo pinta el terreno: la clasificación de las maravillas (desierto,
## roca, nieve) y, en lo templado, el pasto verde donde hay agua y dorado donde no, con la misma
## humedad que el shader (Bosques.humedad, como el pasto sembrado de PlanetSurface). Sin eso la
## tierra de encima salía verde en una ladera dorada.
func _suelo_en(c: Dictionary) -> Color:
	if surface == null:
		return Color(0.55, 0.42, 0.24)
	var n := _n(c)
	var b: Dictionary = AMBIENTE.clasifica(n, float(surface.get("terrain_seed")), float(surface.get("sea_level")),
		planet_radius, float(surface.get("_sem_linea_nieve")), bool(surface.get("biomas_extra")))
	var col: Color = (surface.get("_col_llano") as Color).lerp(surface.get("_col_desierto") as Color, float(b.get("desierto", 0.0)))
	var temp := BOSQUES.templado(n, planet_radius, float(surface.get("_arb_flora")))
	if temp > 0.0:
		var r_mar := planet_radius + TERRENO.MIN_HEIGHT + float(surface.get("sea_level")) * TERRENO.amplitud(planet_radius)
		var alt := (marco_boca(c).origin.length() - r_mar) * float(surface.call("_escala_bioma"))
		# la ladera de la boca mira cuesta abajo (el -Z del modelo): la solana, como el shader
		var abajo := (marco_boca(c).basis * Vector3(0, 0, -1)).normalized()
		var ang_l := atan(float(c.get("pendiente", 0.7)))
		var normal := (n * cos(ang_l) + abajo * sin(ang_l)).normalized()
		var sol: Vector3 = surface.get("_pas_to_sun") if surface.get("_pas_to_sun") is Vector3 else n
		var seco := smoothstep(0.56, 0.40, BOSQUES.humedad(n, planet_radius, alt, BOSQUES.solana(normal, n, sol)))
		var pasto: Color = (surface.get("_pas_llano") as Color).lerp(surface.get("_pas_seco") as Color, seco)
		col = col.lerp(pasto, temp)
	col = col.lerp(surface.get("_col_roca") as Color, float(b.get("roca", 0.0)) * 0.5)
	# la boca va en una ladera de 24-48°: el terreno ahí ya es pared (planet_biomes: slope y roca_desde)
	var ang := atan(float(c.get("pendiente", 0.7)))
	var slope := clampf((1.0 - cos(ang)) * 3.2, 0.0, 1.0)
	var desde := lerpf(0.10, 0.30, float(surface.get("_arb_flora")))
	# (poco: bajo la boca el suelo se allana y alrededor la medida a 18 m suaviza la pendiente)
	col = col.lerp(surface.get("_col_cliff") as Color, smoothstep(desde, 0.70, slope) * 0.3)
	return col.lerp(surface.get("_col_hielo") as Color, float(b.get("nieve", 0.0)))


## La roca de una boca: la del planeta, con tierra del suelo de allí encima y polvo en la base.
func _mat_boca(c: Dictionary) -> ShaderMaterial:
	var m: ShaderMaterial = _mat_roca.duplicate()
	var suelo := _suelo_en(c)
	# el terreno lo oscurece con su sombreado (la hierba, las calvas, el pedregal): igual que él, más oscuro
	m.set_shader_parameter("color_suelo", suelo.darkened(0.2))
	# fuera, la roca tira al suelo de allí (la de dentro se queda con el tinte del planeta)
	m.set_shader_parameter("tinte_roca", _tinte_roca().lerp(suelo, 0.35))
	m.set_shader_parameter("cubre_fuerza", 0.9)
	m.set_shader_parameter("polvo_fuerza", 1.0)
	m.set_shader_parameter("polvo_alto", 3.5)
	m.set_shader_parameter("base_y", -3.8)
	return m


const REJILLA_BOCA := 24
const ASOMA := 2.5
const APLASTA := 0.45
const HUNDE := 5.0
const PEGA_ALTO := 10.0
const BASE_Y := -3.8


## Lo que sube o baja el terreno bajo cada punto del modelo de la boca (su y, en su marco), en una
## rejilla que cubre la boca; con el allanado de debajo del túnel (server/cuevas.js rebajaDe: círculo con
## talud de 5 m), que el terreno del cliente también rebaja. Para hundir la boca en la ladera.
func _rejilla_boca(c: Dictionary) -> Dictionary:
	var m := marco_boca(c)
	var o := m.origin
	var X := m.basis.x.normalized()
	var Y := m.basis.y.normalized()
	var Z := m.basis.z.normalized()
	var semilla := float(surface.get("terrain_seed")) if surface else 0.0
	var mar := float(surface.get("sea_level")) if surface else 0.0
	var rect := Vector4(-24.0, -12.0, 24.0, 28.0)
	var reb: Array = []
	var ux := 0.0
	for an in _anclas(str(c.get("boca", "cu_boca_a"))):
		if str(an[0]) == "rebaja":
			reb = an
		elif str(an[0]) == "umbral":
			ux = float(an[1])
	var N := REJILLA_BOCA
	var h := PackedFloat32Array()
	h.resize(N * N)
	for j in N:
		for i in N:
			var x := lerpf(rect.x, rect.z, float(i) / (N - 1))
			var z := lerpf(rect.y, rect.w, float(j) / (N - 1))
			var d := (o + X * x + Z * z).normalized()
			var v := (d * TERRENO.surface_radius(d, planet_radius, semilla, mar) - o).dot(Y)
			if not reb.is_empty():
				var cx := (float(reb[1]) + float(reb[2])) * 0.5
				var cz := (float(reb[3]) + float(reb[4])) * 0.5
				var pr := maxf(float(reb[2]) - float(reb[1]), float(reb[4]) - float(reb[3])) * 0.5 * 0.9
				var dc := Vector2(x - cx, z - cz).length()
				v = lerpf(float(reb[5]), v, smoothstep(pr, pr + 5.0, dc))
			h[j * N + i] = v
	var img := Image.create_from_data(N, N, false, Image.FORMAT_RF, h.to_byte_array())
	return {"tex": ImageTexture.create_from_image(img), "rect": rect, "h": h, "n": N, "entrada_x": ux}


## El suelo bajo (x, z) del modelo, de la rejilla (lo que el shader lee de `relieve`).
func _bajo_rejilla(rej: Dictionary, x: float, z: float) -> float:
	var h: PackedFloat32Array = rej["h"]
	var N: int = rej["n"]
	var r: Vector4 = rej["rect"]
	var fx := clampf((x - r.x) / (r.z - r.x) * (N - 1), 0.0, N - 1.001)
	var fz := clampf((z - r.y) / (r.w - r.y) * (N - 1), 0.0, N - 1.001)
	var i := int(fx)
	var j := int(fz)
	return lerpf(lerpf(h[j * N + i], h[j * N + i + 1], fx - i), lerpf(h[(j + 1) * N + i], h[(j + 1) * N + i + 1], fx - i), fz - j)


## Una caja negra alrededor del interior, vista solo desde dentro. Las piezas casan, pero en las juntas
## queda alguna raja de nada entre las dos conchas; bajo tierra, detrás de la roca no hay nada y por
## ella se veía la atmósfera clara: un anillo de luz en cada junta. Ahora se ve negro, como roca en
## sombra. Sin sombra ni colisión; desde fuera (y desde la ladera) no se pinta.
func _envuelve(nodo: Node3D, cajas: Array) -> void:
	if cajas.is_empty():
		return
	var todo: AABB = cajas[0]
	for c in cajas:
		todo = todo.merge(c)
	todo = todo.grow(4.0)
	var caja := BoxMesh.new()
	caja.size = todo.size
	caja.flip_faces = true
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	# ENVOLTURA_ROJA=1 la pinta de rojo: así se ve en los bancos por dónde asoma la nada
	m.albedo_color = Color(1.0, 0.0, 0.0) if OS.get_environment("ENVOLTURA_ROJA") == "1" else Color(0.0, 0.0, 0.0)
	caja.material = m
	var mi := MeshInstance3D.new()
	mi.name = "Envoltura"
	mi.mesh = caja
	mi.position = todo.get_center()
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	nodo.add_child(mi)


# El portal de todas las piezas (tools/blender_cuevas_kit.py): elipse de semiejes PORTAL_ANCHO x
# PORTAL_ALTO con el centro a PORTAL_ZC del suelo.
const PORTAL_ANCHO := 2.6
const PORTAL_ALTO := 2.9
const PORTAL_ZC := 1.6
const COLLAR_HOLGURA := 0.2      # m por fuera de la pared
const COLLAR_LARGO := 4.0


## En cada junta, roca detrás de la costura: un collar por fuera de la pared. Las dos piezas no acaban igual (en las curvas el escalón llega a
## medio metro) y entre sus conchas queda nada, que con la envoltura se veía como una media luna negra;
## ahora por ahí se ve roca iluminada por la linterna.
func _collares(nodo: Node3D, piezas: Array) -> void:
	if piezas.size() < 2:
		return
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var N := 40
	var gris := Color(0.10, 0.10, 0.10)
	for k in range(1, piezas.size()):
		var p: Dictionary = piezas[k]
		var t := Transform3D(Basis(Vector3.UP, float(p.get("a", 0.0))), Vector3(float(p.get("x", 0)), float(p.get("y", 0)), float(p.get("z", 0))))
		var a := PORTAL_ANCHO + COLLAR_HOLGURA
		var b := PORTAL_ALTO + COLLAR_HOLGURA
		for i in N:
			var q := []
			for j in [i, i + 1]:
				var th := TAU * float(j) / N
				for zz in [-COLLAR_LARGO * 0.5, COLLAR_LARGO * 0.5]:
					q.append(Vector3(a * cos(th), PORTAL_ZC + b * sin(th), zz))
			# q: (i, -z), (i, +z), (i+1, -z), (i+1, +z); la normal mira al eje (hacia dentro del túnel)
			for idx in [0, 1, 2, 2, 1, 3]:
				var v: Vector3 = q[idx]
				var nrm := -Vector3(v.x / (a * a), (v.y - PORTAL_ZC) / (b * b), 0.0).normalized()
				st.set_color(gris)
				st.set_normal(t.basis * nrm)
				st.add_vertex(t * v)
	var mi := MeshInstance3D.new()
	mi.name = "Collares"
	mi.mesh = st.commit()
	mi.material_override = _mat_roca
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	nodo.add_child(mi)


## La cuenta del shader (cueva_roca.gdshader, vertex) para la colisión de la boca: los mismos triángulos.
func _hunde_caras(caras: PackedVector3Array, rej: Dictionary) -> PackedVector3Array:
	var h: PackedFloat32Array = rej["h"]
	var N: int = rej["n"]
	var r: Vector4 = rej["rect"]
	var ux: float = rej["entrada_x"]
	for k in caras.size():
		var v := caras[k]
		v.y += minf(_bajo_rejilla(rej, v.x, v.z), 0.0) * (1.0 - smoothstep(0.0, PEGA_ALTO, v.y - BASE_Y))
		var resp := (1.0 - smoothstep(8.0, 13.0, absf(v.x - ux))) * (1.0 - smoothstep(5.0, 12.0, v.z))
		v.y -= HUNDE * (1.0 - resp)
		var fx := clampf((v.x - r.x) / (r.z - r.x) * (N - 1), 0.0, N - 1.001)
		var fz := clampf((v.z - r.y) / (r.w - r.y) * (N - 1), 0.0, N - 1.001)
		var i := int(fx)
		var j := int(fz)
		var a := lerpf(h[j * N + i], h[j * N + i + 1], fx - i)
		var b := lerpf(h[(j + 1) * N + i], h[(j + 1) * N + i + 1], fx - i)
		var suelo := lerpf(a, b, fz - j) + ASOMA
		var sobra := v.y - suelo
		if sobra > 0.0:
			v.y = suelo + sobra * lerpf(APLASTA, 1.0, resp)
		caras[k] = v
	return caras


func _monta_interior(id: String, c: Dictionary) -> void:
	var piezas: Array = (c.get("plano", {}) as Dictionary).get("piezas", [])
	var nombres := {}
	for p in piezas:
		nombres[str(p.get("n", ""))] = true
	for n in ATREZO.values():
		nombres[n] = true
	nombres["cu_cofre"] = true
	nombres["cu_cofre_tapa"] = true
	var escenas := _todas(nombres.keys())
	if escenas.is_empty():
		return
	var nodo := Node3D.new()
	nodo.name = "Interior_" + id
	nodo.transform = marco_interior(c)
	add_child(nodo)
	var cajas: Array = []
	var k := 0
	for p in piezas:
		k += 1
		var n := str(p.get("n", ""))
		var t := Transform3D(Basis(Vector3.UP, float(p.get("a", 0.0))), Vector3(float(p.get("x", 0)), float(p.get("y", 0)), float(p.get("z", 0))))
		var pieza := _pieza(n, escenas[n], true)
		pieza.set_meta("pieza", n)      # con dos iguales, Godot renombra la segunda
		pieza.transform = t
		nodo.add_child(pieza)
		_pon_atrezo(nodo, t, _anclas(n), escenas, hash(id) + k)
		cajas.append(_caja(n, t))
	# el velo de la entrada: por ahí se sale
	var velo := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(5.5, 4.8)
	velo.mesh = q
	velo.material_override = _mat_velo
	velo.position = Vector3(0, 2.3, 0.6)
	nodo.add_child(velo)
	# el cofre, con la tapa en su bisagra
	var g: Dictionary = c.get("guarida", {})
	var cf: Dictionary = g.get("cofre", {})
	var cofre := _pieza("cu_cofre", escenas["cu_cofre"], true)
	cofre.transform = Transform3D(Basis(Vector3.UP, float(cf.get("yaw", 0.0))), Vector3(float(cf.get("x", 0)), float(cf.get("y", 0)), float(cf.get("z", 0))))
	nodo.add_child(cofre)
	var bisagra := Node3D.new()
	var tapa_an: Array = []
	for an in _anclas("cu_cofre"):
		if str(an[0]) == "tapa":
			tapa_an = an
	bisagra.position = Vector3(float(tapa_an[1]), float(tapa_an[2]), float(tapa_an[3])) if not tapa_an.is_empty() else Vector3(0, 0.68, 0.5)
	cofre.add_child(bisagra)
	var tapa := _pieza("cu_cofre_tapa", escenas["cu_cofre_tapa"], false)
	bisagra.add_child(tapa)
	var luz_cofre := OmniLight3D.new()
	luz_cofre.light_color = Color(0.2, 1.0, 0.55)
	luz_cofre.omni_range = 5.0
	luz_cofre.light_energy = 1.4
	luz_cofre.position = Vector3(0, 0.7, -0.9)
	cofre.add_child(luz_cofre)
	# el tolmo
	var tolmo: Node3D = TOLMO.new()
	tolmo.name = "Tolmo"
	nodo.add_child(tolmo)
	var tm: Dictionary = g.get("tolmo", {})
	tolmo.position = Vector3(float(tm.get("x", 0)), float(tm.get("y", 0)), float(tm.get("z", 0)))
	tolmo.basis = Basis(Vector3.UP, float(tm.get("yaw", 0.0)) + PI)
	tolmo.libre_l = cofre.position      # el cadáver no tapa el cofre (Tolmo._physics_process)
	tolmo.cae.connect(func(donde: Vector3):
		# el golpe del cuerpo contra el suelo: una nube grande y otra a ras de suelo, más ancha
		_polvo(nodo, nodo.to_local(donde), 6.0)
		_polvo(nodo, nodo.to_local(donde) + Vector3(0, -0.5, 0), 9.0)
		TOLMO.suelta_sonido(nodo, donde, "cae", 6.0))
	var esc_piedras: PackedScene = escenas["cu_piedras"]
	if _piedra_malla == null:
		var muestra: Node3D = esc_piedras.instantiate()
		var mm := muestra.find_children("*", "MeshInstance3D", true, false)
		if not mm.is_empty():
			_piedra_malla = (mm[0] as MeshInstance3D).mesh
		muestra.free()
	_envuelve(nodo, cajas)
	_collares(nodo, piezas)
	_interiores[id] = {"nodo": nodo, "cajas": cajas, "tolmo": tolmo, "bisagra": bisagra, "cofre": cofre,
		"piedras": {}, "abierto": false, "c": c}


## La caja de una pieza en el marco del interior (la cuenta de cuevas.js cajaDe, con 1 m de margen).
func _caja(n: String, t: Transform3D) -> AABB:
	var k: Array = (_kit.get("cajas", {}) as Dictionary).get(n, [-3, 3, -1, 6, -12, 0])
	var aabb := AABB()
	var primero := true
	for x in [k[0], k[1]]:
		for y in [k[2], k[3]]:
			for z in [k[4], k[5]]:
				var w: Vector3 = t * Vector3(float(x), float(y), float(z))
				if primero:
					aabb = AABB(w, Vector3.ZERO)
					primero = false
				else:
					aabb = aabb.expand(w)
	return aabb.grow(1.0)


## ¿Está este punto (mundo) dentro del interior de alguna cueva? (PilotFPSController lo pregunta.)
func contiene(pos: Vector3) -> bool:
	return _cueva_de(pos) != ""


func _cueva_de(pos: Vector3) -> String:
	for id in _interiores:
		var e: Dictionary = _interiores[id]
		var nodo: Node3D = e["nodo"]
		if not is_instance_valid(nodo):
			continue
		var l := nodo.to_local(pos)
		for caja in e["cajas"]:
			if (caja as AABB).has_point(l):
				return id
	return ""


# ------------------------------------------------------------ el paso por el umbral, y la luz

func _piloto() -> CharacterBody3D:
	for p in get_tree().get_nodes_in_group("piloto_a_pie"):
		if p is CharacterBody3D and p.is_inside_tree() and p.has_method("setup_orientation") and p.get("planet_node") != null:
			return p
	return null


func _paso_y_luz(delta: float, cam: Camera3D) -> void:
	var dentro := _cueva_de(cam.global_position)
	_bajo = move_toward(_bajo, 1.0 if dentro != "" else 0.0, delta * 3.0)
	var yo := get_instance_id()
	if _bajo > 0.0 and (_dueno_techo == yo or _bajo >= bajo_techo or not is_instance_id_valid(_dueno_techo)):
		_dueno_techo = yo
		bajo_techo = _bajo
	elif _dueno_techo == yo:
		_dueno_techo = 0
		bajo_techo = 0.0
	var pil := _piloto()
	if pil == null or _pasando:
		return
	_cueva_dentro = _cueva_de(pil.global_position)
	var pos := pil.global_position
	for c in lista:
		var id := str(c.get("id", ""))
		if _cueva_dentro == id and _interiores.has(id):
			# a la salida (la entrada del interior, z > -0.8): fuera, delante de la boca
			var l := (_interiores[id]["nodo"] as Node3D).to_local(pos)
			if l.z > -0.6 and absf(l.x) < 3.0 and l.y < 4.0:
				_pasa(pil, c, false)
				return
		elif _bocas.has(id) and _interiores.has(id):
			var umb := _umbral(c)
			var lb := (_bocas[id]["nodo"] as Node3D).to_local(pos)
			if lb.distance_to(umb) < UMBRAL:
				_pasa(pil, c, true)
				return


func _umbral(c: Dictionary) -> Vector3:
	for an in _anclas(str(c.get("boca", "cu_boca_a"))):
		if str(an[0]) == "umbral":
			return Vector3(float(an[1]), float(an[2]) + 1.0, float(an[3]))
	return Vector3(0, 1, 8)


func _pasa(pil: CharacterBody3D, c: Dictionary, hacia_dentro: bool) -> void:
	_pasando = true
	_asegura_capa()
	var tw := create_tween()
	tw.tween_property(_fundido, "color:a", 1.0, FUNDIDO)
	await tw.finished
	var id := str(c.get("id", ""))
	var arriba := _n(c)
	if hacia_dentro and _interiores.has(id):
		var nodo: Node3D = _interiores[id]["nodo"]
		pil.setup_orientation(arriba, nodo.to_global(Vector3(0, 0.25, -3.0)), nodo.to_global(Vector3(0, 1.0, -12.0)))
		_cueva_dentro = id
		# la linterna se enciende sola al entrar (y se apaga al salir si la encendió la cueva)
		var lin = pil.get("linterna")
		if lin != null and not lin.encendida():
			lin.alterna()
			_linterna_nuestra = true
	elif _bocas.has(id):
		var bn: Node3D = _bocas[id]["nodo"]
		pil.setup_orientation(arriba, bn.to_global(Vector3(0, 0.4, -4.5)), bn.to_global(Vector3(0, 1.0, -14.0)))
		_cueva_dentro = ""
		var lin = pil.get("linterna")
		if _linterna_nuestra and lin != null and lin.encendida():
			lin.alterna()
		_linterna_nuestra = false
	await get_tree().create_timer(0.15).timeout
	var tw2 := create_tween()
	tw2.tween_property(_fundido, "color:a", 0.0, FUNDIDO)
	await tw2.finished
	_pasando = false


func _asegura_capa() -> void:
	if _capa and is_instance_valid(_capa):
		return
	_capa = CanvasLayer.new()
	_capa.layer = 60
	add_child(_capa)
	_fundido = ColorRect.new()
	_fundido.color = Color(0, 0, 0, 0)
	_fundido.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fundido.set_anchors_preset(Control.PRESET_FULL_RECT)
	_capa.add_child(_fundido)
	_aviso = Label.new()
	_aviso.add_theme_font_size_override("font_size", 22)
	_aviso.add_theme_color_override("font_outline_color", Color.BLACK)
	_aviso.add_theme_constant_override("outline_size", 6)
	_aviso.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_aviso.set_anchors_preset(Control.PRESET_CENTER)
	_aviso.position = Vector2(-300, 120)
	_aviso.size = Vector2(600, 40)
	_aviso.visible = false
	_capa.add_child(_aviso)
	_vida = ProgressBar.new()
	_vida.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_vida.position = Vector2(-220, 52)
	_vida.size = Vector2(440, 16)
	_vida.max_value = 1.0
	_vida.show_percentage = false
	var fondo := StyleBoxFlat.new()
	fondo.bg_color = Color(0, 0, 0, 0.55)
	var lleno := StyleBoxFlat.new()
	lleno.bg_color = Color(0.75, 0.18, 0.12)
	_vida.add_theme_stylebox_override("background", fondo)
	_vida.add_theme_stylebox_override("fill", lleno)
	_vida.visible = false
	_capa.add_child(_vida)


func avisa(txt: String, segundos := 3.0) -> void:
	_asegura_capa()
	_aviso.text = txt
	_aviso.visible = true
	_t_aviso = segundos


# ------------------------------------------------------------ para ArmaSuperficie: una base sin guardias

func nodo_de(base_id: String) -> Node3D:
	if not base_id.begins_with("cueva:"):
		return null
	var id := base_id.substr(6)
	return _interiores[id]["nodo"] if _interiores.has(id) else null


func datos_de(base_id: String) -> Dictionary:
	return {"plano": {}} if base_id.begins_with("cueva:") else {}


# ------------------------------------------------------------ lo que manda el servidor

func _al_estado(d: Dictionary) -> void:
	var id := str(d.get("cuevaId", ""))
	if not _interiores.has(id):
		return
	var e: Dictionary = _interiores[id]
	var tm: Dictionary = d.get("tolmo", {})
	(e["tolmo"] as Node3D).pon_estado(tm)
	var abierto := bool((d.get("cofre", {}) as Dictionary).get("abierto", false))
	if abierto != bool(e["abierto"]):
		e["abierto"] = abierto
		var tw := create_tween()
		tw.tween_property(e["bisagra"], "rotation:x", deg_to_rad(105.0) if abierto else 0.0, 0.8 if abierto else 0.01)
	if _cueva_dentro == id:
		_asegura_capa()
		var viva := str(tm.get("estado", "")) not in ["dormido", "muerto"]
		_vida.visible = viva
		_vida.value = float(tm.get("salud", 0)) / maxf(1.0, float(tm.get("max", 1)))


func _al_piedra(d: Dictionary) -> void:
	var id := str(d.get("cuevaId", ""))
	if not _interiores.has(id) or _piedra_malla == null:
		return
	var e: Dictionary = _interiores[id]
	var o: Dictionary = d.get("o", {})
	var v: Dictionary = d.get("v", {})
	var mi := MeshInstance3D.new()
	mi.mesh = _piedra_malla
	mi.scale = Vector3.ONE * 0.55
	mi.position = Vector3(float(o.get("x", 0)), float(o.get("y", 0)), float(o.get("z", 0)))
	(e["nodo"] as Node3D).add_child(mi)
	e["piedras"][int(d.get("id", 0))] = {"nodo": mi, "v": Vector3(float(v.get("x", 0)), float(v.get("y", 0)), float(v.get("z", 0)))}


func _mueve_piedras(delta: float) -> void:
	for id in _interiores:
		var ps: Dictionary = _interiores[id]["piedras"]
		for k in ps.keys():
			var p: Dictionary = ps[k]
			var n: Node3D = p["nodo"]
			if not is_instance_valid(n):
				ps.erase(k)
				continue
			p["v"] = (p["v"] as Vector3) + Vector3(0, -9.8 * delta, 0)
			n.position += (p["v"] as Vector3) * delta
			n.rotate_x(delta * 7.0)


func _al_impacto(d: Dictionary) -> void:
	var id := str(d.get("cuevaId", ""))
	if not _interiores.has(id):
		return
	var e: Dictionary = _interiores[id]
	var k := int(d.get("id", 0))
	var p: Dictionary = d.get("p", {})
	var donde := Vector3(float(p.get("x", 0)), float(p.get("y", 0)), float(p.get("z", 0)))
	if e["piedras"].has(k):
		var n: Node3D = e["piedras"][k]["nodo"]
		if is_instance_valid(n):
			n.queue_free()
		e["piedras"].erase(k)
	_polvo(e["nodo"], donde, 1.4)
	TOLMO.suelta_sonido(e["nodo"], (e["nodo"] as Node3D).to_global(donde), "piedra_rompe", 2.0)


func _al_suceso(d: Dictionary) -> void:
	var id := str(d.get("cuevaId", ""))
	var que := str(d.get("que", ""))
	if que == "muere":
		if _cueva_dentro == id:
			avisa(tr("☠ El tolmo cae") + (" (" + str(d.get("por", "")) + ")" if str(d.get("por", "")) != "" else "") + tr(". El cofre ya se puede abrir."), 5.0)
		return
	if que == "puno" and _interiores.has(id):
		var p = d.get("p")
		if p is Dictionary:
			_polvo(_interiores[id]["nodo"], Vector3(float(p.get("x", 0)), float(p.get("y", 0)), float(p.get("z", 0))), 4.0)


func _al_cofre(d: Dictionary) -> void:
	if not bool(d.get("ok", false)):
		avisa(str(d.get("razon", "No se abre.")))
		return
	if _cueva_dentro == str(d.get("cuevaId", "")):
		var cosas: Array = d.get("botin", [])
		avisa("🗝 " + str(d.get("por", "")) + tr(" abre el cofre: ") + str(cosas.size()) + tr(" cosas en la bolsa de al lado"), 5.0)


static var _tex_polvo: Texture2D


## Una bola blanda (el centro opaco, el borde transparente) para el polvo: con el cuadro entero se veían
## losetas marrones.
static func _bola_polvo() -> Texture2D:
	if _tex_polvo == null:
		var g := Gradient.new()
		g.set_color(0, Color(1, 1, 1, 1))
		g.set_color(1, Color(1, 1, 1, 0))
		g.add_point(0.45, Color(1, 1, 1, 0.55))
		var t := GradientTexture2D.new()
		t.gradient = g
		t.fill = GradientTexture2D.FILL_RADIAL
		t.fill_from = Vector2(0.5, 0.5)
		t.fill_to = Vector2(1.0, 0.5)
		t.width = 64
		t.height = 64
		_tex_polvo = t
	return _tex_polvo


func _polvo(holder: Node3D, donde: Vector3, tam: float) -> void:
	var p := CPUParticles3D.new()
	p.one_shot = true
	p.amount = 40
	p.lifetime = 1.4
	p.explosiveness = 0.9
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = tam * 0.4
	p.direction = Vector3(0, 1, 0)
	p.spread = 70.0
	p.initial_velocity_min = 1.0
	p.initial_velocity_max = 4.0
	p.gravity = Vector3(0, -3.0, 0)
	p.scale_amount_min = tam * 0.4
	p.scale_amount_max = tam
	var q := QuadMesh.new()
	q.size = Vector2(1, 1)
	var m := StandardMaterial3D.new()
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.albedo_color = Color(0.45, 0.4, 0.34, 0.5)
	m.albedo_texture = _bola_polvo()
	m.vertex_color_use_as_albedo = true
	m.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	q.material = m
	p.mesh = q
	# se deshace: crece y se apaga
	var crece := Curve.new()
	crece.add_point(Vector2(0, 0.5))
	crece.add_point(Vector2(1, 1.4))
	p.scale_amount_curve = crece
	var apaga := Gradient.new()
	apaga.set_color(0, Color(1, 1, 1, 0.9))
	apaga.set_color(1, Color(1, 1, 1, 0.0))
	p.color_ramp = apaga
	p.position = donde
	holder.add_child(p)
	p.emitting = true
	get_tree().create_timer(2.0).timeout.connect(p.queue_free)


# ------------------------------------------------------------ el cofre: [E]

func _cofre_cerca() -> void:
	if _cueva_dentro == "" or not _interiores.has(_cueva_dentro):
		return
	var pil := _piloto()
	if pil == null:
		return
	var e: Dictionary = _interiores[_cueva_dentro]
	var d := (e["cofre"] as Node3D).global_position.distance_to(pil.global_position)
	var e_ahora := Teclas.pulsada(KEY_E)
	if d < ALCANCE_COFRE and not bool(e["abierto"]):
		if _t_aviso <= 0.0:
			avisa("[E] Abrir el cofre de la expedición", 0.3)
		if e_ahora and not _e_antes:
			var red := get_node_or_null("/root/NetworkManager")
			if red:
				red.abre_cofre_cueva()
	_e_antes = e_ahora
