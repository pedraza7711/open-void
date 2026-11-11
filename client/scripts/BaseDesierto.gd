extends Node3D

# ============================================================
#  BASES DEL DESIERTO (el exterior)
#
#  Las bases enemigas de los planetas aridos. NO se generan aqui: el
#  servidor (server/bases.js y bases_mundo.js) manda cada una ya resuelta
#  -su sitio, el marco local ex/n/ez, la cota de su cubierta y el PLANO
#  entero: que pieza va donde, los lanzadores, los guardias-. Aqui solo se
#  monta. No hay losa: cada pieza llega ya asentada en el terreno (su `y` es
#  la cota del relieve, calculada en el servidor con el mismo relieve que se
#  dibuja), y la que lo necesita trae un zocalo (`cim`) que baja hasta el
#  punto mas bajo de su huella.
#
#  LAS PIEZAS son los .glb de client/assets/base (tools/blender_base_kit.py).
#  Una base lleva 120-180, muchas repetidas (muros, modulos, cajas): cada
#  tipo va en UN MultiMeshInstance3D, asi una base entera cuesta unas pocas
#  decenas de llamadas de dibujo y no cientos. El acento (bd_acento,
#  bd_luz_acento) se tiñe con el color de la faccion en una copia de la
#  malla por base.
#
#  COLISION: las cajas de client/assets/base/colisiones.json -las mismas
#  que usa el servidor para saber que tapa un disparo-, puestas con el giro
#  de cada pieza, mas los zocalos. El suelo es el terreno de siempre.
#
#  El holder es hijo del contenedor del planeta, en coordenadas LOCALES al
#  planeta: origen en n * deckRadius, base Basis(ex, n, ez).
# ============================================================

const RUTA := "res://assets/base/"
const KIT := "res://assets/base/colisiones.json"

# Se monta desde lejos: la espira o las chimeneas de una base se ven a
# muchos kilometros, y son lo que se busca para no acercarse en nave.
const RANGO := 12000.0
const RANGO_FUERA := 14000.0
# Lo pequeño (cajas, bidones, barreras) deja de dibujarse lejos.
const ATREZO := ["bd_cajas", "bd_bidones", "bd_barrera", "bd_generador", "bd_foco", "bd_rover", "bd_parabolicas",
	"bd_contenedor", "bd_nido", "bd_inhibidor"]
const LEJOS_ATREZO := 1600.0
const MAX_LUCES := 28

var planet_radius: float = 7000.0
var terrain_seed: float = 0.0
var sea_level: float = 0.0
var planet_id: String = ""

var _bases: Dictionary = {}   # id -> {"datos": Dictionary, "nodo": Node3D}
var _t := 0.0

static var _mallas: Dictionary = {}
static var _tintadas: Dictionary = {}
static var _kit: Dictionary = {}


func _ready() -> void:
	add_to_group("bases_desierto")
	var red := get_node_or_null("/root/NetworkManager")
	if red and red.has_signal("missile_launched"):
		red.missile_launched.connect(_al_lanzar)


## Un VLS de una base ha disparado (s_missile_launched con baseId): fogonazo y
## nube de humo en la boca del lanzador, si la base esta montada.
func _al_lanzar(d: Dictionary) -> void:
	var id := str(d.get("baseId", ""))
	var holder := nodo_de(id)
	if holder == null:
		return
	for v in (datos_de(id).get("plano", {}) as Dictionary).get("vls", []):
		if str(v.get("id", "")) != str(d.get("vls", "")):
			continue
		var pos := Vector3(float(v.get("x", 0)), float(v.get("y", 0)) + 0.3, float(v.get("z", 0)))
		var nube := humo(pos)
		nube.one_shot = true
		nube.amount = 24
		nube.lifetime = 7.0
		nube.preprocess = 0.0
		nube.explosiveness = 0.85
		var pm := (nube.process_material as ParticleProcessMaterial)
		pm.spread = 75.0
		pm.initial_velocity_min = 3.0
		pm.initial_velocity_max = 9.0
		holder.add_child(nube)
		nube.emitting = true
		var luz := OmniLight3D.new()
		luz.position = pos + Vector3(0, 2, 0)
		luz.light_color = Color(1.0, 0.6, 0.25)
		luz.omni_range = 40.0
		luz.light_energy = 12.0
		holder.add_child(luz)
		var tw := luz.create_tween()
		tw.tween_property(luz, "light_energy", 0.0, 0.6)
		tw.tween_callback(luz.queue_free)
		get_tree().create_timer(8.0).timeout.connect(nube.queue_free)
		# El rugido del lanzamiento: se oye de lejos, apagado por la distancia.
		var voz := AudioStreamPlayer3D.new()
		voz.stream = rugido_lanzamiento()
		voz.unit_size = 120.0
		voz.max_distance = 6000.0
		voz.volume_db = 4.0
		voz.attenuation_filter_cutoff_hz = 2500.0
		voz.attenuation_filter_db = -14.0
		holder.add_child(voz)
		voz.position = pos
		voz.play()
		voz.finished.connect(voz.queue_free)
		break


static var _rugido: AudioStreamWAV = null

## Un misil que sale del pozo: golpe seco, siseo que crece y el rugido del
## motor alejandose (sintetizado, sin archivos).
static func rugido_lanzamiento() -> AudioStreamWAV:
	if _rugido:
		return _rugido
	var fs := 22050
	var dur := 3.2
	var n := int(fs * dur)
	var datos := PackedByteArray()
	datos.resize(n * 2)
	var semilla := 777
	var lp := 0.0
	var fase := 0.0
	for i in n:
		var t := float(i) / fs
		semilla = (semilla * 1103515245 + 12345) & 0x7fffffff
		var ruido := float(semilla) / 0x7fffffff * 2.0 - 1.0
		# Ruido filtrado cada vez mas grave (el motor se aleja hacia arriba).
		var k := lerpf(0.5, 0.06, clampf(t / dur, 0.0, 1.0))
		lp += (ruido - lp) * k
		var env := minf(1.0, t * 6.0) * exp(-maxf(0.0, t - 0.6) * 0.9)
		fase += TAU * lerpf(70.0, 40.0, t / dur) / fs
		var golpe := sin(fase) * exp(-t * 7.0)
		var v := lp * env * 1.6 + golpe * 0.8
		datos.encode_s16(i * 2, int(clampf(v, -1.0, 1.0) * 30000.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = fs
	w.data = datos
	_rugido = w
	return w


func setup(p_radius: float, lista: Array, p_seed: float, p_mar: float) -> void:
	planet_radius = p_radius
	terrain_seed = p_seed
	sea_level = p_mar
	actualiza(lista)


## La lista de bases del planeta ha cambiado (s_bases): las nuevas se apuntan,
## las que ya no estan se desmontan y a las que siguen se les cambian los datos
## (y se remontan si su plano es otro).
func actualiza(lista: Array) -> void:
	var vigentes := {}
	for b in lista:
		if not (b is Dictionary):
			continue
		var id := str(b.get("id", ""))
		if id == "":
			continue
		vigentes[id] = true
		if _bases.has(id):
			var e: Dictionary = _bases[id]
			var antes: Dictionary = e["datos"]
			e["datos"] = b
			var semilla_antes = (antes.get("plano", {}) as Dictionary).get("semilla", -1)
			if semilla_antes != (b.get("plano", {}) as Dictionary).get("semilla", -1) and e["nodo"] != null:
				(e["nodo"] as Node).queue_free()
				e["nodo"] = null
		else:
			_bases[id] = {"datos": b, "nodo": null}
	for id in _bases.keys():
		if not vigentes.has(id):
			var n = _bases[id]["nodo"]
			if n != null and is_instance_valid(n):
				(n as Node).queue_free()
			_bases.erase(id)


func nodo_de(id: String) -> Node3D:
	if not _bases.has(id):
		return null
	var n = _bases[id]["nodo"]
	return n if (n != null and is_instance_valid(n)) else null


func datos_de(id: String) -> Dictionary:
	return _bases[id]["datos"] if _bases.has(id) else {}


static func base_de(p: Dictionary) -> Basis:
	var ex: Array = p.get("ex", [1.0, 0.0, 0.0])
	var ez: Array = p.get("ez", [0.0, 0.0, 1.0])
	var n := Vector3(float(p.get("nx", 0.0)), float(p.get("ny", 1.0)), float(p.get("nz", 0.0))).normalized()
	return Basis(Vector3(float(ex[0]), float(ex[1]), float(ex[2])), n,
		Vector3(float(ez[0]), float(ez[1]), float(ez[2])))


static func origen_de(p: Dictionary) -> Vector3:
	var n := Vector3(float(p.get("nx", 0.0)), float(p.get("ny", 1.0)), float(p.get("nz", 0.0))).normalized()
	return n * float(p.get("deckRadius", 7000.0))


func _process(delta: float) -> void:
	_t += delta
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	# Dentro de una estacion (o del interior de una base) la camara esta en
	# otro sitio: no se monta ni se desmonta nada hasta volver fuera.
	var n: Node = cam
	while n != null:
		if n.name == "EstacionSesion":
			return
		n = n.get_parent()
	for id in _bases.keys():
		var e: Dictionary = _bases[id]
		var b: Dictionary = e["datos"]
		var d := cam.global_position.distance_to(to_global(origen_de(b)))
		var nodo = e["nodo"]
		if nodo == null and d < RANGO:
			e["nodo"] = _construye(b)
		elif nodo != null and d > RANGO_FUERA:
			(nodo as Node).queue_free()
			e["nodo"] = null
		elif nodo != null:
			anima(nodo as Node3D, delta)


func _construye(b: Dictionary) -> Node3D:
	var holder := Node3D.new()
	holder.name = "Base_" + str(b.get("id", "?"))
	add_child(holder, true)
	holder.transform = Transform3D(base_de(b), origen_de(b))
	var plano := monta_plano(b.get("plano", {}))
	holder.add_child(plano)
	holder.set_meta("plano", plano)
	return holder


# ------------------------------------------------------------
#  El plano (sin planeta: lo usa tambien el banco de fotos)
# ------------------------------------------------------------

static func kit() -> Dictionary:
	if _kit.is_empty():
		var f := FileAccess.open(KIT, FileAccess.READ)
		if f:
			var j = JSON.parse_string(f.get_as_text())
			if j is Dictionary:
				_kit = j
	return _kit


static func malla(nombre: String) -> Mesh:
	if _mallas.has(nombre):
		return _mallas[nombre]
	var m: Mesh = null
	var ruta := RUTA + nombre + ".glb"
	if ResourceLoader.exists(ruta):
		var esc = load(ruta)
		if esc is PackedScene:
			var inst: Node = (esc as PackedScene).instantiate()
			var mi := _primera_malla(inst)
			if mi and mi.mesh is ArrayMesh:
				m = _con_materiales_de_base(mi.mesh as ArrayMesh)
			elif mi:
				m = mi.mesh
			inst.free()
	_mallas[nombre] = m
	return m


# Que materiales del kit pasan al shader de hormigon/chapa con polvo, y cuanto
# se oscurecen: con el sol del juego, un albedo de 0,5 ya sale blanco.
const SUCIOS := {
	"bd_hormigon": [0.62, 0.55, 0.45], "bd_hormigon_osc": [0.7, 0.6, 0.35], "bd_panel": [0.6, 0.45, 0.35],
	"bd_panel_osc": [0.85, 0.35, 0.3], "bd_metal": [0.75, 0.3, 0.25], "bd_metal_osc": [1.0, 0.25, 0.2],
	"bd_blanco": [0.62, 0.4, 0.4], "bd_acento": [0.8, 0.35, 0.4], "bd_oxido": [0.9, 0.3, 0.2],
	"bd_amarillo": [0.8, 0.3, 0.35], "bd_rojo": [0.85, 0.3, 0.3], "bd_lona": [0.8, 0.4, 0.2],
	"bd_saco": [0.8, 0.3, 0.1], "bd_goma": [1.0, 0.2, 0.0],
}
static var _shader_base: Shader = null
static var _ruido_base: NoiseTexture2D = null
static var _materiales_base: Dictionary = {}


## [factor de albedo, suciedad, chorretones] del material del kit `nombre`, o null.
static func material_de_base(orig: StandardMaterial3D) -> ShaderMaterial:
	var nm := orig.resource_name
	if not SUCIOS.has(nm):
		return null
	if _materiales_base.has(nm):
		return _materiales_base[nm]
	if _shader_base == null:
		_shader_base = load("res://shaders/base_desierto.gdshader")
		_ruido_base = NoiseTexture2D.new()
		var fn := FastNoiseLite.new()
		fn.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
		fn.frequency = 0.012
		fn.fractal_octaves = 4
		_ruido_base.noise = fn
		_ruido_base.seamless = true
		_ruido_base.width = 256
		_ruido_base.height = 256
		_ruido_base.generate_mipmaps = true
	var cfg: Array = SUCIOS[nm]
	var sm := ShaderMaterial.new()
	sm.resource_name = nm
	sm.shader = _shader_base
	var c := orig.albedo_color
	sm.set_shader_parameter("albedo", Color(c.r * cfg[0], c.g * cfg[0], c.b * cfg[0]))
	sm.set_shader_parameter("roughness", orig.roughness)
	sm.set_shader_parameter("metallic", orig.metallic)
	sm.set_shader_parameter("ruido", _ruido_base)
	sm.set_shader_parameter("suciedad", cfg[1])
	sm.set_shader_parameter("chorretones", cfg[2])
	_materiales_base[nm] = sm
	return sm


static func _con_materiales_de_base(am: ArrayMesh) -> ArrayMesh:
	var copia := am.duplicate() as ArrayMesh
	for s in range(copia.get_surface_count()):
		var mat := am.surface_get_material(s)
		if mat is StandardMaterial3D:
			var sm := material_de_base(mat as StandardMaterial3D)
			if sm:
				copia.surface_set_material(s, sm)
	return copia


static func _primera_malla(n: Node) -> MeshInstance3D:
	if n is MeshInstance3D:
		return n
	for h in n.get_children():
		var r := _primera_malla(h)
		if r:
			return r
	return null


## La malla con el acento teñido del color `acento` (una copia por color).
static func malla_tintada(nombre: String, acento: Color) -> Mesh:
	var base := malla(nombre)
	if base == null or not (base is ArrayMesh):
		return base
	var clave := nombre + "|" + acento.to_html(false)
	if _tintadas.has(clave):
		return _tintadas[clave]
	var am := base as ArrayMesh
	var tiene := false
	for s in range(am.get_surface_count()):
		var mat := am.surface_get_material(s)
		if mat and mat.resource_name.begins_with("bd_") and "acento" in mat.resource_name:
			tiene = true
	if not tiene:
		_tintadas[clave] = base
		return base
	var copia := am.duplicate() as ArrayMesh
	for s in range(copia.get_surface_count()):
		var mat := am.surface_get_material(s)
		if mat == null:
			continue
		var nm := mat.resource_name
		if nm == "bd_acento" and mat is ShaderMaterial:
			var m1 := (mat as ShaderMaterial).duplicate() as ShaderMaterial
			m1.set_shader_parameter("albedo", acento * 0.8)
			copia.surface_set_material(s, m1)
		elif nm == "bd_acento" and mat is StandardMaterial3D:
			var m2 := (mat as StandardMaterial3D).duplicate() as StandardMaterial3D
			m2.albedo_color = acento
			copia.surface_set_material(s, m2)
		elif nm == "bd_luz_acento" and mat is StandardMaterial3D:
			var m3 := (mat as StandardMaterial3D).duplicate() as StandardMaterial3D
			m3.albedo_color = acento.lightened(0.3)
			m3.emission = acento.lightened(0.25)
			copia.surface_set_material(s, m3)
	_tintadas[clave] = copia
	return copia


static func transform_pieza(p: Dictionary) -> Transform3D:
	var r := int(p.get("r", 0))
	var t := Transform3D(Basis(Vector3.UP, -float(r) * PI * 0.5),
		Vector3(float(p.get("x", 0.0)), float(p.get("y", 0.0)), float(p.get("z", 0.0))))
	return t


## Las cajas solidas de una pieza puesta (mismo calculo que Bases.cajasDe en el servidor):
## [centro, medidas] en el marco de la base.
static func cajas_de(p: Dictionary) -> Array:
	var out := []
	var piezas: Dictionary = kit().get("piezas", {})
	var r := int(p.get("r", 0)) % 4
	var cim := float(p.get("cim", 0.0))
	if cim > 0.0:
		# El zocalo: toda la huella, de la pieza hacia abajo (Bases.cajasDe).
		var h: Array = (kit().get("huellas", {}) as Dictionary).get(str(p.get("n", "")), [2, 2])
		var w := float(h[1]) if r % 2 == 1 else float(h[0])
		var d := float(h[0]) if r % 2 == 1 else float(h[1])
		out.append([Vector3(float(p.get("x", 0.0)), float(p.get("y", 0.0)) - cim * 0.5, float(p.get("z", 0.0))),
			Vector3(w, cim, d)])
	for c in piezas.get(str(p.get("n", "")), []):
		var x := float(c[0])
		var z := float(c[2])
		for _i in range(r):
			var t := x
			x = -z
			z = t
		var sx := float(c[3])
		var sz := float(c[5])
		if r % 2 == 1:
			var t2 := sx
			sx = sz
			sz = t2
		out.append([Vector3(float(p.get("x", 0.0)) + x, float(p.get("y", 0.0)) + float(c[1]), float(p.get("z", 0.0)) + z),
			Vector3(sx, float(c[4]), sz)])
	return out


## Monta el plano de una base en un Node3D (y = 0 es la cubierta).
static func monta_plano(plano: Dictionary) -> Node3D:
	var raiz := Node3D.new()
	raiz.name = "Plano"
	var ac: Array = plano.get("acento", [0.85, 0.4, 0.07])
	var acento := Color(float(ac[0]), float(ac[1]), float(ac[2]))
	# --- Piezas, agrupadas por tipo
	var grupos: Dictionary = {}
	for p in plano.get("piezas", []):
		if p is Dictionary:
			var n := str(p.get("n", ""))
			if not grupos.has(n):
				grupos[n] = []
			grupos[n].append(transform_pieza(p))
	for n in grupos.keys():
		var m := malla_tintada(n, acento)
		if m == null:
			continue
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = m
		var lista: Array = grupos[n]
		mm.instance_count = lista.size()
		for i in range(lista.size()):
			mm.set_instance_transform(i, lista[i])
		var mmi := MultiMeshInstance3D.new()
		mmi.name = n
		mmi.multimesh = mm
		if n in ATREZO:
			mmi.visibility_range_end = LEJOS_ATREZO
			mmi.visibility_range_end_margin = 100.0
		raiz.add_child(mmi, true)
	# --- Zocalos de hormigon donde el terreno baja
	var zocalos := malla_zocalos(plano.get("piezas", []))
	if zocalos:
		var zm := MeshInstance3D.new()
		zm.name = "Zocalos"
		zm.mesh = zocalos
		raiz.add_child(zm)
	# --- Colision
	var cuerpo := StaticBody3D.new()
	cuerpo.name = "Estructura"
	for p in plano.get("piezas", []):
		if not (p is Dictionary):
			continue
		for c in cajas_de(p):
			var cs := CollisionShape3D.new()
			var box := BoxShape3D.new()
			box.size = Vector3(maxf(c[1].x, 0.05), maxf(c[1].y, 0.05), maxf(c[1].z, 0.05))
			cs.shape = box
			cs.position = c[0]
			cuerpo.add_child(cs)
	raiz.add_child(cuerpo)
	# --- Luces (sin sombra; las mas cercanas al centro primero)
	var luces: Array = (plano.get("luces", []) as Array).duplicate()
	luces.sort_custom(func(a, b): return Vector2(a[0], a[2]).length() < Vector2(b[0], b[2]).length())
	for i in range(mini(luces.size(), MAX_LUCES)):
		var l: Array = luces[i]
		var luz := OmniLight3D.new()
		luz.position = Vector3(float(l[0]), float(l[1]), float(l[2]))
		luz.light_color = Color(float(l[3]), float(l[4]), float(l[5]))
		luz.omni_range = float(l[6])
		luz.omni_attenuation = 1.2
		luz.light_energy = 1.6
		luz.distance_fade_enabled = true
		luz.distance_fade_begin = 900.0
		luz.distance_fade_length = 300.0
		raiz.add_child(luz)
	# --- Radares que giran
	var giran: Array = []
	for g in plano.get("giran", []):
		var m := malla_tintada(str(g[3]), acento)
		if m == null:
			continue
		var mi := MeshInstance3D.new()
		mi.mesh = m
		mi.position = Vector3(float(g[0]), float(g[1]), float(g[2]))
		mi.set_meta("vel", float(g[4]))
		raiz.add_child(mi)
		giran.append(mi)
	raiz.set_meta("giran", giran)
	# --- Humo de las chimeneas y de la espira
	for h in plano.get("humos", []):
		raiz.add_child(humo(Vector3(float(h[0]), float(h[1]), float(h[2]))))
	return raiz


## Anima una base montada: radares y luces de baliza.
static func anima(nodo: Node3D, delta: float) -> void:
	var plano = nodo.get_meta("plano", nodo) if nodo.has_meta("plano") else nodo
	if not (plano is Node3D) or not (plano as Node3D).has_meta("giran"):
		return
	for mi in (plano as Node3D).get_meta("giran"):
		if is_instance_valid(mi):
			(mi as Node3D).rotate_y(float((mi as Node3D).get_meta("vel", 0.8)) * delta)


static var _mat_humo: StandardMaterial3D = null

## Una columna de humo: carteles que suben, crecen y se desvanecen. Local al
## nodo (la base esta inclinada sobre el planeta: "arriba" es su y).
static func humo(pos: Vector3) -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.name = "Humo"
	p.position = pos
	p.amount = 36
	p.lifetime = 16.0
	p.preprocess = 16.0
	p.local_coords = true
	p.visibility_aabb = AABB(Vector3(-60, -5, -60), Vector3(120, 140, 120))
	var pm := ParticleProcessMaterial.new()
	pm.direction = Vector3(0, 1, 0)
	pm.spread = 8.0
	pm.initial_velocity_min = 4.0
	pm.initial_velocity_max = 6.5
	pm.gravity = Vector3(0.6, 0.15, 0.2)
	pm.damping_min = 0.15
	pm.damping_max = 0.3
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	pm.emission_sphere_radius = 2.5
	pm.scale_min = 5.0
	pm.scale_max = 7.0
	var curva := Curve.new()
	curva.add_point(Vector2(0.0, 0.5))
	curva.add_point(Vector2(1.0, 3.2))
	var ct := CurveTexture.new()
	ct.curve = curva
	pm.scale_curve = ct
	var grad := Gradient.new()
	grad.set_color(0, Color(0.55, 0.52, 0.48, 0.0))
	grad.set_color(1, Color(0.6, 0.56, 0.5, 0.0))
	grad.add_point(0.08, Color(0.5, 0.48, 0.45, 0.42))
	grad.add_point(0.6, Color(0.6, 0.55, 0.48, 0.22))
	var gt := GradientTexture1D.new()
	gt.gradient = grad
	pm.color_ramp = gt
	pm.angle_min = -180.0
	pm.angle_max = 180.0
	p.process_material = pm
	var q := QuadMesh.new()
	q.size = Vector2(1, 1)
	if _mat_humo == null:
		_mat_humo = StandardMaterial3D.new()
		_mat_humo.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
		_mat_humo.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_mat_humo.vertex_color_use_as_albedo = true
		_mat_humo.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_mat_humo.cull_mode = BaseMaterial3D.CULL_DISABLED
		var rg := Gradient.new()
		rg.set_color(0, Color(1, 1, 1, 1))
		rg.set_color(1, Color(1, 1, 1, 0))
		var tx := GradientTexture2D.new()
		tx.gradient = rg
		tx.fill = GradientTexture2D.FILL_RADIAL
		tx.fill_from = Vector2(0.5, 0.5)
		tx.fill_to = Vector2(1.0, 0.5)
		tx.width = 64
		tx.height = 64
		_mat_humo.albedo_texture = tx
	q.material = _mat_humo
	p.draw_pass_1 = q
	return p


# ------------------------------------------------------------
#  Zocalos
# ------------------------------------------------------------

static var _mat_zocalo: ShaderMaterial = null

## Una malla con el zocalo de cada pieza que lo lleve: una caja de la huella
## de la pieza, del suelo de la pieza hacia abajo, en hormigon con polvo. Un
## pelo mas estrecha que la huella para no asomar por las esquinas.
static func malla_zocalos(piezas: Array) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var hay := false
	var huellas: Dictionary = kit().get("huellas", {})
	for p in piezas:
		if not (p is Dictionary) or float(p.get("cim", 0.0)) <= 0.0:
			continue
		var r := int(p.get("r", 0)) % 4
		var h: Array = huellas.get(str(p.get("n", "")), [2, 2])
		var w := (float(h[1]) if r % 2 == 1 else float(h[0])) * 0.98
		var d := (float(h[0]) if r % 2 == 1 else float(h[1])) * 0.98
		var c := Vector3(float(p.get("x", 0.0)), float(p.get("y", 0.0)), float(p.get("z", 0.0)))
		_caja(st, c + Vector3(-w * 0.5, -float(p.get("cim", 0.0)), -d * 0.5), c + Vector3(w * 0.5, 0.02, d * 0.5))
		hay = true
	if not hay:
		return null
	st.generate_normals()
	var m := st.commit()
	if _mat_zocalo == null:
		var base := StandardMaterial3D.new()
		base.resource_name = "bd_hormigon_osc"
		base.albedo_color = Color(0.36, 0.33, 0.29)
		base.roughness = 0.95
		_mat_zocalo = material_de_base(base)
	m.surface_set_material(0, _mat_zocalo)
	return m


static func _caja(st: SurfaceTool, a: Vector3, b: Vector3) -> void:
	var v := [Vector3(a.x, a.y, a.z), Vector3(b.x, a.y, a.z), Vector3(b.x, a.y, b.z), Vector3(a.x, a.y, b.z),
		Vector3(a.x, b.y, a.z), Vector3(b.x, b.y, a.z), Vector3(b.x, b.y, b.z), Vector3(a.x, b.y, b.z)]
	# Caras laterales y la de arriba (la de abajo va enterrada)
	for q in [[0, 1, 5, 4], [1, 2, 6, 5], [2, 3, 7, 6], [3, 0, 4, 7], [4, 5, 6, 7]]:
		st.add_vertex(v[q[0]])
		st.add_vertex(v[q[1]])
		st.add_vertex(v[q[2]])
		st.add_vertex(v[q[0]])
		st.add_vertex(v[q[2]])
		st.add_vertex(v[q[3]])
