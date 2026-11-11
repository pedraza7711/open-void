extends Node3D
## LOS HITOS DE UN PLANETA (23/10/2026): lo que hay entre punto y punto.
##
## server/hitos.js reparte miles por planeta (uno por celda de ~3 km como mucho: restos de naves,
## antenas, campamentos, minas, piedras antiguas, geologia, chatarra militar, ciencia y socorro). Aqui
## solo existen los que hay cerca: al moverse unos km se piden (c_hitos_pide -> s_hitos) y se montan de
## uno en uno (un hito por fotograma, sin tirones); los que se quedan lejos se desmontan.
##
## Cada hito es como una ruina (RuinasPlaneta.gd): su marco (ex, n, ez, r0) y su plano de piezas de los
## kits de hitos (assets/hitos/<familia>/, tools/blender_hitos_*_kit.py), un MultiMesh por pieza. Ademas:
##   - el DESGASTE de su bioma (`es`: desierto, nieve, templado, exotico, ceniza): la misma pieza lleva
##     arena, nieve, musgo, barro o ceniza segun donde cae;
##   - lo alto se ve de lejos (LEJOS_GRANDE) y lo pequeño solo de cerca;
##   - luces de noche (balizas que parpadean) y efectos (humo, vapor, fuego, el chorro del geiser);
##   - la vegetacion no crece encima (PlanetSurface.set_vedas_hitos).
## SIN_HITOS=1 no monta nada.

const PUEBLO := preload("res://scripts/PuebloDesierto.gd")
const AMBIENTE := preload("res://scripts/AmbientePlaneta.gd")
const PIDE_CADA := 2000.0        # m que hay que moverse para volver a pedir
const DESMONTA := 14500.0        # m: mas lejos se desmonta
const ALTURA_MAX := 9000.0       # por encima no se piden (desde el espacio no se ven)
const LEJOS_GRANDE := 7000.0
const LEJOS_MEDIO := 2600.0
const LEJOS_CHICO := 750.0
const LEJOS_FX := 1500.0
const PARPADEO := 1.4

var planet_id := ""
var planet_radius := 7000.0
var surface: Node = null           # PlanetSurface del mismo planeta (vedas de vegetacion)

var _montados: Dictionary = {}     # id -> Node3D
var _datos: Dictionary = {}        # id -> el hito (como llega)
var _cola: Array = []              # ids por montar
var _ultima_dir := Vector3.ZERO
var _t_pide := 0.0
var _t := 0.0
var _t_sol := 0.0
var _de_dia := true
var _luces: Array = []             # [OmniLight3D, parpadea, nodo del hito]
var _apagado := OS.get_environment("SIN_HITOS") == "1"

static var _mallas_estilo: Dictionary = {}
static var _mats_estilo: Dictionary = {}


func _ready() -> void:
	var red := get_node_or_null("/root/NetworkManager")
	if red and red.has_signal("hitos"):
		red.hitos.connect(_al_llegar)


## Los hitos que hay montados ahora (para las señales y los bancos): id -> el hito.
func montados() -> Dictionary:
	var out := {}
	for id in _montados:
		out[id] = _datos[id]
	return out


## Todos los que se conocen cerca (montados o en cola): id -> el hito.
func conocidos() -> Dictionary:
	return _datos


func _process(delta: float) -> void:
	if _apagado:
		return
	_t += delta
	_t_pide -= delta
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var p := to_local(cam.global_position)
	var dist := p.length()
	if dist < 1.0:
		return
	var dir := p / dist
	if dist < planet_radius + ALTURA_MAX:
		var lejos := _ultima_dir == Vector3.ZERO or _ultima_dir.distance_to(dir) * planet_radius > PIDE_CADA
		if lejos and _t_pide <= 0.0:
			_pide(dir)
	# Un hito por fotograma.
	while not _cola.is_empty():
		var id: String = _cola.pop_front()
		if _datos.has(id) and not _montados.has(id):
			_monta(_datos[id])
			break
	# Lo que se quedo lejos, fuera (de uno en uno tambien).
	for id in _montados.keys():
		var h: Dictionary = _datos.get(id, {})
		var d := Vector3(float(h.get("nx", 0)), float(h.get("ny", 1)), float(h.get("nz", 0)))
		if d.distance_to(dir) * planet_radius > DESMONTA:
			_desmonta(id)
			break
	_luces_y_fx(delta)


func _pide(dir: Vector3) -> void:
	var red := get_node_or_null("/root/NetworkManager")
	if red == null or not red.is_connected_to_host:
		return
	_ultima_dir = dir
	_t_pide = 1.0
	red.send_json({"type": "c_hitos_pide", "planeta": planet_id, "nx": dir.x, "ny": dir.y, "nz": dir.z})


func _al_llegar(data: Dictionary) -> void:
	if str(data.get("planeta", "")) != planet_id:
		return
	for h in data.get("hitos", []):
		if not (h is Dictionary):
			continue
		var id := str(h.get("id", ""))
		var era: Dictionary = _datos.get(id, {})
		_datos[id] = h
		if not _montados.has(id) and not _cola.has(id):
			_cola.append(id)
		elif not era.is_empty() and (era.get("r", 0) != h.get("r", 0) or era.get("b", 0) != h.get("b", 0)):
			# solo cambio lo que el piloto sabe de el (registrado, recogido): no se remonta
			pass
	_vedas()


# ------------------------------------------------------------ montaje

func _monta(h: Dictionary) -> void:
	var id := str(h.get("id", ""))
	var nodo := Node3D.new()
	nodo.name = "Hito_" + id.get_slice("_h", 1)
	var n := Vector3(float(h.get("nx", 0)), float(h.get("ny", 1)), float(h.get("nz", 0))).normalized()
	var ex: Array = h.get("ex", [1, 0, 0])
	var ez: Array = h.get("ez", [0, 0, 1])
	nodo.transform = Transform3D(Basis(Vector3(float(ex[0]), float(ex[1]), float(ex[2])), n,
		Vector3(float(ez[0]), float(ez[1]), float(ez[2]))), n * float(h.get("r0", planet_radius)))
	add_child(nodo)
	_montados[id] = nodo
	var pl: Dictionary = h.get("pl", {})
	var estilo := _estilo_visto(h, n)
	var kit := PUEBLO.kit()
	var alturas: Dictionary = kit.get("alturas", {})
	var huellas: Dictionary = kit.get("huellas", {})
	var grupos: Dictionary = {}
	for p in pl.get("piezas", []):
		if p is Dictionary:
			var nom := str(p.get("n", ""))
			if not grupos.has(nom):
				grupos[nom] = []
			grupos[nom].append(p)
	for nom in grupos:
		var m := malla_estilo(nom, estilo)
		if m == null:
			continue
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = m
		var lista: Array = grupos[nom]
		mm.instance_count = lista.size()
		for i in range(lista.size()):
			mm.set_instance_transform(i, PUEBLO.transform_pieza(lista[i]))
		var mmi := MultiMeshInstance3D.new()
		mmi.name = nom
		mmi.multimesh = mm
		var alto := float(alturas.get(nom, 2.0))
		var hu: Array = huellas.get(nom, [2, 2])
		var tam := maxf(alto, maxf(float(hu[0]), float(hu[1])) * 0.5)
		mmi.visibility_range_end = LEJOS_GRANDE if alto >= 6.0 or tam >= 9.0 else (LEJOS_MEDIO if tam >= 2.5 else LEJOS_CHICO)
		mmi.visibility_range_end_margin = 80.0
		mmi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
		if alto < 1.2:
			mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		nodo.add_child(mmi, true)
	_colision(nodo, pl)
	_luces_de(nodo, pl)
	_fx_de(nodo, pl)


## El desgaste segun lo que PINTA el terreno alli (AmbientePlaneta.clasifica, la cuenta del shader):
## el servidor no sabe la cota de nieve que usa el cliente, y un hito "templado" sobre nieve desentonaba.
func _estilo_visto(h: Dictionary, n: Vector3) -> String:
	var estilo := str(h.get("es", "desierto"))
	if surface == null or estilo == "ceniza":
		return estilo
	var b: Dictionary = AMBIENTE.clasifica(n, float(surface.terrain_seed), float(surface.sea_level), planet_radius,
		float(surface.get("_linea_nieve")))
	if float(b.get("nieve", 0.0)) > 0.5:
		return "nieve"
	if float(b.get("desierto", 0.0)) > 0.6 and estilo == "templado":
		return "desierto"
	return estilo


func _desmonta(id: String) -> void:
	var nodo: Node3D = _montados.get(id)
	_montados.erase(id)
	_datos.erase(id)
	_luces = _luces.filter(func(e): return e[2] != nodo)
	if is_instance_valid(nodo):
		nodo.queue_free()


func _colision(nodo: Node3D, pl: Dictionary) -> void:
	var cuerpo := StaticBody3D.new()
	cuerpo.name = "Estructura"
	for p in pl.get("piezas", []):
		if not (p is Dictionary):
			continue
		for c in PUEBLO.cajas_de(p):
			var cs := CollisionShape3D.new()
			var box := BoxShape3D.new()
			box.size = Vector3(maxf(c[1].x, 0.05), maxf(c[1].y, 0.05), maxf(c[1].z, 0.05))
			cs.shape = box
			cs.position = c[0]
			if float(c[2]) != 0.0:
				cs.basis = Basis(Vector3.UP, -float(c[2]))
			cuerpo.add_child(cs)
	if cuerpo.get_child_count() > 0:
		nodo.add_child(cuerpo)
	else:
		cuerpo.free()


## La malla de la pieza con el desgaste de su bioma (cacheada por pieza y estilo).
static func malla_estilo(nombre: String, estilo: String) -> Mesh:
	var clave := nombre + "|" + estilo
	if _mallas_estilo.has(clave):
		return _mallas_estilo[clave]
	var base := PUEBLO.malla(nombre)
	var m: Mesh = base
	if base is ArrayMesh:
		var copia := (base as ArrayMesh).duplicate() as ArrayMesh
		for s in range(copia.get_surface_count()):
			var mat := copia.surface_get_material(s)
			if mat is ShaderMaterial and mat.resource_name == "ht_unido":
				copia.surface_set_material(s, material_estilo(mat as ShaderMaterial, estilo))
		m = copia
	_mallas_estilo[clave] = m
	return m


## El material unico de los kits de hitos con el polvo, la nieve o el musgo de su sitio.
static func material_estilo(base: ShaderMaterial, estilo: String) -> ShaderMaterial:
	if _mats_estilo.has(estilo):
		return _mats_estilo[estilo]
	var sm := base.duplicate() as ShaderMaterial
	match estilo:
		"nieve":
			sm.set_shader_parameter("nieve", true)
			sm.set_shader_parameter("color_polvo", Color(0.78, 0.82, 0.88))
			sm.set_shader_parameter("chorretones", 0.2)
		"templado":
			sm.set_shader_parameter("color_polvo", Color(0.22, 0.27, 0.15))
			sm.set_shader_parameter("color_mugre", Color(0.12, 0.14, 0.08))
			sm.set_shader_parameter("suciedad", 0.6)
			sm.set_shader_parameter("chorretones", 0.35)
		"exotico":
			sm.set_shader_parameter("color_polvo", Color(0.20, 0.17, 0.13))
			sm.set_shader_parameter("color_mugre", Color(0.10, 0.12, 0.10))
			sm.set_shader_parameter("suciedad", 0.6)
		"ceniza":
			sm.set_shader_parameter("color_polvo", Color(0.13, 0.12, 0.12))
			sm.set_shader_parameter("color_mugre", Color(0.06, 0.05, 0.05))
			sm.set_shader_parameter("suciedad", 0.7)
			sm.set_shader_parameter("chorretones", 0.5)
		_:
			sm.set_shader_parameter("color_polvo", Color(0.58, 0.44, 0.29))
			sm.set_shader_parameter("suciedad", 0.6)
	_mats_estilo[estilo] = sm
	return sm


# ------------------------------------------------------------ luces y efectos

func _luces_de(nodo: Node3D, pl: Dictionary) -> void:
	var anclas: Dictionary = PUEBLO.kit().get("anclas", {})
	for p in pl.get("piezas", []):
		if not (p is Dictionary):
			continue
		var an: Dictionary = anclas.get(str(p.get("n", "")), {})
		if an.is_empty():
			continue
		var t := PUEBLO.transform_pieza(p)
		var baliza: bool = an.has("baliza")
		for l in an.get("luz", []):
			_luz(nodo, t * Vector3(float(l[0]), float(l[1]), float(l[2])), Color(float(l[3]), float(l[4]), float(l[5])),
				float(l[6]), baliza)
		if not an.has("luz"):
			for b in an.get("baliza", []):
				_luz(nodo, t * Vector3(float(b[0]), float(b[1]), float(b[2])), Color(1.0, 0.12, 0.05), 7.0, true)


func _luz(nodo: Node3D, pos: Vector3, color: Color, alcance: float, parpadea: bool) -> void:
	var luz := OmniLight3D.new()
	luz.position = pos
	luz.light_color = color
	luz.omni_range = alcance
	luz.omni_attenuation = 1.4
	# Las de largo alcance son los focos de las instalaciones grandes (kit hf_): con la energia de una
	# baliza no se veian desde el aire.
	luz.light_energy = 2.0 if alcance <= 20.0 else 6.0
	luz.shadow_enabled = false
	luz.distance_fade_enabled = true
	luz.distance_fade_begin = 600.0
	luz.distance_fade_length = 200.0
	luz.visible = not _de_dia
	nodo.add_child(luz)
	_luces.append([luz, parpadea, nodo])


func _fx_de(nodo: Node3D, pl: Dictionary) -> void:
	var anclas: Dictionary = PUEBLO.kit().get("anclas", {})
	for p in pl.get("piezas", []):
		if not (p is Dictionary):
			continue
		var an: Dictionary = anclas.get(str(p.get("n", "")), {})
		var t := PUEBLO.transform_pieza(p)
		for f in an.get("fx", []):
			var pos := t * Vector3(float(f[0]), float(f[1]), float(f[2]))
			var e := _particulas(str(f[3]))
			if e:
				e.position = pos
				nodo.add_child(e)


## Particulas baratas por tipo de efecto (o null si el tipo no lleva).
static func _particulas(tipo: String) -> GPUParticles3D:
	var cfg := {
		"humo": [24, 6.0, Color(0.22, 0.21, 0.20, 0.55), Vector3(0, 1.2, 0), 0.3, 1.6, 4.0],
		"vapor": [20, 3.0, Color(0.92, 0.92, 0.9, 0.45), Vector3(0, 1.6, 0), 0.5, 1.2, 3.0],
		"fuego": [16, 0.9, Color(1.0, 0.5, 0.15, 0.9), Vector3(0, 1.4, 0), 0.25, 0.35, 0.1],
		"geiser": [90, 3.2, Color(0.92, 0.95, 1.0, 0.6), Vector3(0, 16.0, 0), 1.2, 1.4, 2.5],
		"chispas": [12, 0.6, Color(1.0, 0.75, 0.3, 1.0), Vector3(0, 3.0, 0), 2.0, 0.08, 0.0],
	}
	if not cfg.has(tipo):
		return null
	var c: Array = cfg[tipo]
	var e := GPUParticles3D.new()
	e.amount = int(c[0])
	e.lifetime = float(c[1])
	var pm := ParticleProcessMaterial.new()
	pm.direction = (c[3] as Vector3).normalized()
	pm.spread = 12.0 if tipo != "chispas" else 60.0
	pm.initial_velocity_min = (c[3] as Vector3).length() * 0.7
	pm.initial_velocity_max = (c[3] as Vector3).length()
	pm.gravity = Vector3(0, -9.8, 0) if tipo in ["geiser", "chispas"] else Vector3(0, 0.15, 0)
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	pm.emission_sphere_radius = float(c[4])
	pm.scale_min = float(c[5])
	pm.scale_max = float(c[5]) * 1.8
	var crece := Curve.new()
	crece.add_point(Vector2(0.0, 0.4))
	crece.add_point(Vector2(1.0, 1.0 + float(c[6])))
	var ct := CurveTexture.new()
	ct.curve = crece
	pm.scale_curve = ct
	var g := Gradient.new()
	var col: Color = c[2]
	g.set_color(0, col)
	g.set_color(1, Color(col.r, col.g, col.b, 0.0))
	var gt := GradientTexture1D.new()
	gt.gradient = g
	pm.color_ramp = gt
	e.process_material = pm
	var q := QuadMesh.new()
	q.size = Vector2(1, 1)
	var mat := StandardMaterial3D.new()
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mat.vertex_color_use_as_albedo = true
	if tipo in ["fuego", "chispas"]:
		mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	q.material = mat
	e.draw_pass_1 = q
	e.visibility_range_end = LEJOS_FX
	e.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if tipo == "geiser":
		e.set_meta("geiser", true)
		e.emitting = false
	return e


func _luces_y_fx(delta: float) -> void:
	_t_sol -= delta
	if _t_sol <= 0.0:
		_t_sol = 2.0
		var sol := get_node_or_null("/root/Main/StarLight") as DirectionalLight3D
		var cam := get_viewport().get_camera_3d()
		if sol and cam:
			var arriba := to_local(cam.global_position).normalized()
			var up_g := (global_transform.basis * arriba).normalized()
			_de_dia = up_g.dot(sol.global_transform.basis.z.normalized()) > 0.08
		for e in _luces:
			if is_instance_valid(e[0]):
				(e[0] as Light3D).visible = not _de_dia
	if not _de_dia:
		var encendida := fmod(_t, PARPADEO) < PARPADEO * 0.35
		for e in _luces:
			if e[1] and is_instance_valid(e[0]):
				(e[0] as Light3D).visible = encendida
	# Los geiseres: un chorro de ~5 s cada ~25 s, cada uno a su hora.
	for id in _montados:
		var nodo: Node3D = _montados[id]
		for h in nodo.get_children():
			if h is GPUParticles3D and h.has_meta("geiser"):
				var fase := fmod(_t + float(hash(id) % 1000) * 0.025, 25.0)
				(h as GPUParticles3D).emitting = fase < 5.0


# ------------------------------------------------------------ vegetacion

## Que no crezcan arboles ni rocas encima de las piezas (PlanetSurface.set_vedas_hitos).
func _vedas() -> void:
	if surface == null or not surface.has_method("set_vedas_hitos"):
		return
	var zonas: Array = []
	var huellas: Dictionary = PUEBLO.kit().get("huellas", {})
	for id in _datos:
		var h: Dictionary = _datos[id]
		var n := Vector3(float(h.get("nx", 0)), float(h.get("ny", 1)), float(h.get("nz", 0))).normalized()
		var ex: Array = h.get("ex", [1, 0, 0])
		var ez: Array = h.get("ez", [0, 0, 1])
		var vx := Vector3(float(ex[0]), float(ex[1]), float(ex[2]))
		var vz := Vector3(float(ez[0]), float(ez[1]), float(ez[2]))
		for p in (h.get("pl", {}) as Dictionary).get("piezas", []):
			var hu: Array = huellas.get(str(p.get("n", "")), [2, 2])
			var r := Vector2(float(hu[0]), float(hu[1])).length() * 0.5 * float(p.get("s", 1.0)) + 1.5
			var d := (n * planet_radius + vx * float(p.get("x", 0)) + vz * float(p.get("z", 0))).normalized()
			zonas.append([d, r])
	surface.set_vedas_hitos(zonas)
