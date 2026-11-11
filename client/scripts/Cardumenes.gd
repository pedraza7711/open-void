extends Node3D

# ============================================================
#  CARDUMENES
#
#  Los bancos de peces del mar (server/cardumenes.js). El agua es opaca y no
#  hay nada que ver debajo, asi que un banco se lee por lo que asoma: aletas
#  que giran en corro a flor de agua, algun pez que salta y una mancha de
#  espuma y destellos encima. Todo se mueve con el banco, que el servidor
#  manda cada pocos segundos con rumbo y velocidad; entre medias se
#  extrapola.
#
#  Ademas: el aviso al pasar por encima (con lo que hace falta para pescar),
#  el texto del escaneo (R), los puntos del radar atmosferico (`en_radar`) y
#  lo que va entrando en la red. Lo crea MainManager, como el detector de
#  yacimientos.
# ============================================================

const PatchTerrain = preload("res://scripts/PlanetTerrain.gd")

const VER_DESDE := 2500.0        # m de la camara al banco para dibujarlo
const RADAR_DESDE := 1500.0      # m para salir en el radar
const SONAR_DESDE := 3000.0      # m para salir en el sonar de pesca (MFD)
const AVISO_ALTURA := 80.0       # m: por encima no se avisa de lo que hay debajo
const ESCANEO_ALCANCE := 30000.0 # m por la superficie
const ALETAS := 30
const SALTOS := 10
# Las olas (planet_biomes.gdshader) suben y bajan casi un metro: lo que asoma
# va por encima, o las crestas lo tapan.
const SOBRE_OLAS := 0.7

const COLOR_PEZ := {
	"Sardina Estelar": Color(0.78, 0.84, 0.9),
	"Atún de Plata": Color(0.62, 0.68, 0.78),
	"Bacalao Polar": Color(0.52, 0.5, 0.42),
	"Calamar Abisal": Color(0.7, 0.3, 0.42),
}

const SHADER_ESPUMA := """
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;
uniform float lleno = 1.0;
void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float borde = smoothstep(1.0, 0.45, r);
	float a = atan(p.y, p.x);
	float ondas = 0.5 + 0.5 * sin(r * 30.0 - TIME * 3.2 + sin(a * 5.0 + TIME) * 1.6);
	vec2 celda = floor(p * 38.0) + floor(TIME * 5.0);
	float chispa = step(0.982, fract(sin(dot(celda, vec2(12.9898, 78.233))) * 43758.5453));
	ALBEDO = vec3(0.9, 0.96, 1.0);
	ALPHA = borde * (ondas * 0.16 + chispa * 0.8) * (0.35 + 0.65 * lleno);
}
"""

# La masa del cardumen bajo el agua: una mancha oscura que respira.
const SHADER_SOMBRA := """
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;
uniform float lleno = 1.0;
float ruido(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p);
	float a = fract(sin(dot(i, vec2(12.9898, 78.233))) * 43758.5453);
	float b = fract(sin(dot(i + vec2(1, 0), vec2(12.9898, 78.233))) * 43758.5453);
	float c = fract(sin(dot(i + vec2(0, 1), vec2(12.9898, 78.233))) * 43758.5453);
	float d = fract(sin(dot(i + vec2(1, 1), vec2(12.9898, 78.233))) * 43758.5453);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}
void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float n = ruido(p * 4.0 + vec2(TIME * 0.3, -TIME * 0.2)) * 0.6 + ruido(p * 9.0 - TIME * 0.5) * 0.4;
	float masa = smoothstep(0.95, 0.2, length(p) + (n - 0.5) * 0.5);
	ALBEDO = vec3(0.02, 0.06, 0.1);
	ALPHA = masa * 0.42 * (0.3 + 0.7 * lleno);
}
"""

var main: Node = null
## Para el radar: [{x, y, dist, especie}] en metros sobre el plano local
## (a la derecha, hacia el morro), solo los de menos de RADAR_DESDE.
var en_radar: Array = []
## Para el SONAR de pesca (MFDLienzo): [{x, y, dist, especie, restante,
## cantidad, radio}] igual que en_radar pero hasta SONAR_DESDE.
var en_sonar: Array = []

var _malla_aleta: ArrayMesh
var _malla_pez: ArrayMesh
var _mat_aleta: StandardMaterial3D
var _mat_espuma: ShaderMaterial
var _mat_sombra: ShaderMaterial
var _vis: Dictionary = {}        # id de banco -> {nodo, aletas, saltos, espuma, ruedas, fases}
var _aviso_id := ""
var _ultimo_pulso_ms := 0
var _t := 0.0


func _ready() -> void:
	name = "Cardumenes"
	top_level = true
	_malla_aleta = _aleta()
	_malla_pez = _pez()
	_mat_aleta = StandardMaterial3D.new()
	_mat_aleta.albedo_color = Color(0.12, 0.14, 0.17)
	_mat_aleta.roughness = 0.35
	_mat_aleta.metallic_specular = 0.8
	_mat_aleta.cull_mode = BaseMaterial3D.CULL_DISABLED
	_mat_espuma = ShaderMaterial.new()
	var sh := Shader.new()
	sh.code = SHADER_ESPUMA
	_mat_espuma.shader = sh
	_mat_sombra = ShaderMaterial.new()
	var sh2 := Shader.new()
	sh2.code = SHADER_SOMBRA
	_mat_sombra.shader = sh2
	var red := get_node_or_null("/root/NetworkManager")
	if red != null and red.has_signal("pesca_pulso"):
		red.pesca_pulso.connect(_al_pulso)


# Una aleta dorsal: un triangulo vertical, con la punta hacia atras.
static func _aleta() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for v in [Vector3(0, 0, 0.22), Vector3(0, 0.32, -0.12), Vector3(0, 0, -0.2)]:
		st.set_normal(Vector3.RIGHT)
		st.add_vertex(v)
	return st.commit()


# Un pez para los saltos: un huso de seis caras y la cola. Morro en +Z.
static func _pez() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var morro := Vector3(0, 0, 0.32)
	var cola := Vector3(0, 0, -0.28)
	var aro: Array = []
	for i in 6:
		var a := TAU * i / 6.0
		aro.append(Vector3(cos(a) * 0.05, sin(a) * 0.09, 0.0))
	for i in 6:
		var p0: Vector3 = aro[i]
		var p1: Vector3 = aro[(i + 1) % 6]
		for tri in [[morro, p0, p1], [cola, p1, p0]]:
			var n: Vector3 = (tri[1] - tri[0]).cross(tri[2] - tri[0]).normalized()
			for v in tri:
				st.set_normal(n)
				st.add_vertex(v)
	for tri in [[cola, Vector3(0, 0.1, -0.42), Vector3(0, -0.1, -0.42)]]:
		for v in tri:
			st.set_normal(Vector3.RIGHT)
			st.add_vertex(v)
	return st.commit()


func _planeta_cerca(pos: Vector3) -> Node3D:
	var mejor: Node3D = null
	var md := INF
	for n in main.active_ships.values():
		if not is_instance_valid(n) or str(n.get("entity_type")) != "planet":
			continue
		var d: float = n.global_position.distance_to(pos) - float(n.planet_radius)
		if d < md:
			md = d
			mejor = n
	return mejor if md < 6000.0 else null


func _limpia(id: String) -> void:
	if _vis.has(id):
		(_vis[id]["nodo"] as Node).queue_free()
		_vis.erase(id)


func _limpia_todo() -> void:
	for id in _vis.keys():
		_limpia(id)


## Los bancos del planeta de debajo, ya movidos hasta ahora:
## [{b, n (direccion), h (rumbo), centro, planeta}]. Vacio sin planeta con mar.
func _bancos_ahora(pos: Vector3) -> Array:
	var out: Array = []
	if main == null:
		return out
	var planeta := _planeta_cerca(pos)
	var red := get_node_or_null("/root/NetworkManager")
	if planeta == null or red == null or float(planeta.get("sea_level")) <= 0.0:
		return out
	var pid := str(planeta.player_id)
	var r := float(planeta.planet_radius)
	var r_mar := r + PatchTerrain.MIN_HEIGHT + float(planeta.sea_level) * PatchTerrain.amplitud(r)
	var ahora := Time.get_ticks_msec()
	var desde := clampf((ahora - int(red.cardumenes_ms.get(pid, ahora))) / 1000.0, 0.0, 12.0)
	for b in red.get_cardumenes_for_planet(pid):
		if not (b is Dictionary):
			continue
		var n := Vector3(float(b.get("nx", 0)), float(b.get("ny", 0)), float(b.get("nz", 0))).normalized()
		var h := Vector3(float(b.get("hx", 0)), float(b.get("hy", 0)), float(b.get("hz", 1)))
		n = (n + h * (float(b.get("vel", 0.0)) * desde / r)).normalized()
		h = (h - n * h.dot(n)).normalized()
		out.append({"b": b, "n": n, "h": h, "centro": planeta.global_position + n * r_mar,
			"planeta": planeta, "r": r})
	return out


func _process(delta: float) -> void:
	_t += delta
	en_radar = []
	en_sonar = []
	var nave: Node3D = main.local_ship_node if main != null else null
	if nave == null or not is_instance_valid(nave):
		_limpia_todo()
		return
	var lista := _bancos_ahora(nave.global_position)
	if lista.is_empty():
		_limpia_todo()
		return
	var cam := get_viewport().get_camera_3d()
	var ref: Vector3 = cam.global_position if cam != null else nave.global_position
	var centro_pl: Vector3 = (lista[0]["planeta"] as Node3D).global_position
	var arriba := (nave.global_position - centro_pl).normalized()
	var morro: Vector3 = nave.global_transform.basis.z
	morro = morro - arriba * morro.dot(arriba)
	if morro.length_squared() < 0.000001:
		morro = (Vector3.UP if absf(arriba.y) < 0.9 else Vector3.RIGHT)
		morro = morro - arriba * morro.dot(arriba)
	morro = morro.normalized()
	var derecha := morro.cross(arriba).normalized()
	var alt := float(nave.get("altitude")) if nave.get("altitude") != null else 9999.0
	var encima := ""
	var vistos := {}
	for x in lista:
		var b: Dictionary = x["b"]
		var id := str(b.get("id", ""))
		var centro: Vector3 = x["centro"]
		var arco: float = acos(clampf((x["n"] as Vector3).dot(arriba), -1.0, 1.0)) * float(x["r"])
		if arco < Ajustes.f("peces_sonar", SONAR_DESDE):
			var v := centro - nave.global_position
			var vh := v - arriba * v.dot(arriba)
			var punto := {"x": vh.dot(derecha), "y": vh.dot(morro), "dist": arco,
				"especie": str(b.get("especie", "")), "restante": int(b.get("restante", 0)),
				"cantidad": int(b.get("cantidad", 0)), "radio": float(b.get("radio", 120.0))}
			en_sonar.append(punto)
			if arco < Ajustes.f("peces_radar", RADAR_DESDE):
				en_radar.append(punto)
		if arco < float(b.get("radio", 80.0)) and alt < AVISO_ALTURA:
			encima = id
			if id != _aviso_id and Time.get_ticks_msec() - _ultimo_pulso_ms > 3000 and main.has_method("avisa"):
				main.avisa(tr("🐟 Cardumen de %s bajo la nave (%d peces). Con la red: en rasante —menos de 25 m, entre 15 y 45 m/s— o amarizada al pairo. Mira el SONAR.") % [
					str(b.get("especie", "")), int(b.get("restante", 0))])
		if centro.distance_to(ref) < Ajustes.f("peces_ver", VER_DESDE):
			vistos[id] = true
			_pinta(id, x, delta)
	_aviso_id = encima if encima != "" else ""
	for id in _vis.keys():
		if not vistos.has(id):
			_limpia(id)


func _nuevo(id: String, especie: String, radio := 80.0) -> Dictionary:
	# Lo que se ve, tan grande como donde se pesca (el dibujo se hizo para 80 m).
	var k := radio / 80.0
	var nodo := Node3D.new()
	nodo.name = "Banco_" + id
	nodo.top_level = true
	add_child(nodo)
	var sombra := MeshInstance3D.new()
	var plano_s := PlaneMesh.new()
	plano_s.size = Vector2(150, 150) * k
	sombra.mesh = plano_s
	sombra.material_override = _mat_sombra.duplicate()
	sombra.position = Vector3(0, SOBRE_OLAS - 0.05, 0)
	sombra.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	nodo.add_child(sombra)
	var espuma := MeshInstance3D.new()
	var plano := PlaneMesh.new()
	plano.size = Vector2(130, 130) * k
	espuma.mesh = plano
	espuma.material_override = _mat_espuma.duplicate()
	espuma.position = Vector3(0, SOBRE_OLAS, 0)
	espuma.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	nodo.add_child(espuma)
	var mm_a := MultiMesh.new()
	mm_a.transform_format = MultiMesh.TRANSFORM_3D
	mm_a.mesh = _malla_aleta
	mm_a.instance_count = ALETAS
	var mi_a := MultiMeshInstance3D.new()
	mi_a.multimesh = mm_a
	mi_a.material_override = _mat_aleta
	mi_a.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	nodo.add_child(mi_a)
	var mm_s := MultiMesh.new()
	mm_s.transform_format = MultiMesh.TRANSFORM_3D
	mm_s.mesh = _malla_pez
	mm_s.instance_count = SALTOS
	var mi_s := MultiMeshInstance3D.new()
	mi_s.multimesh = mm_s
	var mat_pez := StandardMaterial3D.new()
	mat_pez.albedo_color = COLOR_PEZ.get(especie, Color(0.7, 0.75, 0.8))
	mat_pez.metallic = 0.7
	mat_pez.roughness = 0.25
	mi_s.material_override = mat_pez
	nodo.add_child(mi_s)
	# Cada aleta gira en corro: radio, angulo inicial, velocidad y vaiven propios.
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(id)
	var ruedas: Array = []
	for i in ALETAS:
		ruedas.append([rng.randf_range(6.0, 50.0) * k, rng.randf() * TAU, rng.randf_range(0.12, 0.35)
			* (1.0 if rng.randf() < 0.85 else -1.0), rng.randf() * TAU, rng.randf_range(0.7, 1.3)])
	var fases: Array = []
	for i in SALTOS:
		fases.append([rng.randf() * 10.0, rng.randf_range(2.5, 5.0), rng.randf() * TAU, rng.randf_range(10.0, 40.0) * k])
	return {"nodo": nodo, "aletas": mm_a, "saltos": mm_s, "espuma": espuma, "sombra": sombra,
		"ruedas": ruedas, "fases": fases}


func _pinta(id: String, x: Dictionary, _delta: float) -> void:
	var b: Dictionary = x["b"]
	if not _vis.has(id):
		_vis[id] = _nuevo(id, str(b.get("especie", "")), float(b.get("radio", 80.0)))
	var v: Dictionary = _vis[id]
	var n: Vector3 = x["n"]
	var h: Vector3 = x["h"]
	var lado := n.cross(h).normalized()
	(v["nodo"] as Node3D).global_transform = Transform3D(Basis(lado, n, h), x["centro"])
	var r := float(x["r"])
	var lleno := clampf(float(b.get("restante", 1)) / maxf(1.0, float(b.get("cantidad", 1))), 0.0, 1.0)
	((v["espuma"] as MeshInstance3D).material_override as ShaderMaterial).set_shader_parameter("lleno", lleno)
	((v["sombra"] as MeshInstance3D).material_override as ShaderMaterial).set_shader_parameter("lleno", lleno)
	# Aletas: tantas como peces le quedan, en corro y siguiendo la curvatura.
	var mm_a: MultiMesh = v["aletas"]
	var cuantas := int(ceil(ALETAS * (0.25 + 0.75 * lleno)))
	for i in ALETAS:
		if i >= cuantas:
			mm_a.set_instance_transform(i, Transform3D(Basis().scaled(Vector3.ZERO), Vector3.ZERO))
			continue
		var w: Array = v["ruedas"][i]
		var a: float = float(w[1]) + _t * float(w[2])
		var rho: float = float(w[0]) + sin(_t * 0.4 + float(w[3])) * 4.0
		var p := Vector3(cos(a) * rho, 0.0, sin(a) * rho)
		p.y = SOBRE_OLAS - 0.3 + sin(_t * 1.7 + float(w[3])) * 0.12 - rho * rho / (2.0 * r)
		var dir := Vector3(-sin(a), 0.0, cos(a)) * signf(float(w[2]))
		# Aletas de 1 m: de lejos, mas pequeñas no se ven entre las olas.
		var s: float = float(w[4]) * 2.6
		mm_a.set_instance_transform(i, Transform3D(Basis(Vector3.UP.cross(dir) * s, Vector3.UP * s, dir * s), p))
	# Saltos: cada pez sale del agua un momento, en parabola, de vez en cuando.
	var mm_s: MultiMesh = v["saltos"]
	for i in SALTOS:
		var f: Array = v["fases"][i]
		var periodo: float = f[1]
		var u := fmod(_t + float(f[0]), periodo)
		const DURA := 0.75
		if u > DURA or i >= cuantas / 3 + 1:
			mm_s.set_instance_transform(i, Transform3D(Basis().scaled(Vector3.ZERO), Vector3.ZERO))
			continue
		var k := u / DURA
		var a2: float = f[2] + floor((_t + float(f[0])) / periodo) * 1.7
		var rho2: float = f[3]
		var base := Vector3(cos(a2) * rho2, 0.0, sin(a2) * rho2)
		var adelante := Vector3(-sin(a2), 0.0, cos(a2))
		var p2 := base + adelante * (k - 0.5) * 4.0 + Vector3.UP * (SOBRE_OLAS - 0.4 + 4.0 * k * (1.0 - k) * 2.4)
		var cab := -2.2 * (k - 0.5)   # morro arriba al salir, abajo al entrar
		var fwd := (adelante + Vector3.UP * cab).normalized()
		var arr := fwd.cross(adelante.cross(Vector3.UP)).normalized() * -1.0
		mm_s.set_instance_transform(i, Transform3D(Basis(arr.cross(fwd) * 2.0, arr * 2.0, fwd * 2.0), p2))


func _al_pulso(d: Dictionary) -> void:
	var red := get_node_or_null("/root/NetworkManager")
	if main == null or red == null or str(d.get("pescadorId", "")) != str(red.local_player_id):
		return
	_ultimo_pulso_ms = Time.get_ticks_msec()
	if main.has_method("avisa"):
		var queda := int(d.get("restante", 0))
		main.avisa(tr("🐟 +%d %s · %s · bodega %d/%d m³") % [int(d.get("extraida", 0)), str(d.get("especie", "")),
			(tr("quedan %d en el banco") % queda) if queda > 0 else tr("banco agotado"),
			int(d.get("cargoUsed", 0)), int(d.get("cargoCapacity", 0))])


## El escaneo sobre un planeta con mar: el banco mas cercano, con su especie
## y la direccion aproximada. "" si no hay ninguno al alcance.
func escaneo() -> String:
	var nave: Node3D = main.local_ship_node if main != null else null
	if nave == null or not is_instance_valid(nave):
		return ""
	var lista := _bancos_ahora(nave.global_position)
	if lista.is_empty():
		return ""
	var centro_pl: Vector3 = (lista[0]["planeta"] as Node3D).global_position
	var arriba := (nave.global_position - centro_pl).normalized()
	var mejor: Dictionary = {}
	var md := INF
	for x in lista:
		var arco: float = acos(clampf((x["n"] as Vector3).dot(arriba), -1.0, 1.0)) * float(x["r"])
		if arco < md:
			md = arco
			mejor = x
	if mejor.is_empty() or md > Ajustes.f("peces_escaneo", ESCANEO_ALCANCE):
		return ""
	var especie := str(mejor["b"].get("especie", ""))
	if md < float(mejor["b"].get("radio", 80.0)):
		return tr("🐟 Cardumen de %s justo debajo") % especie
	var morro: Vector3 = nave.global_transform.basis.z
	morro = (morro - arriba * morro.dot(arriba))
	if morro.length_squared() < 0.000001:
		return tr("🐟 Cardumen de %s a unos %d km") % [especie, int(maxf(1.0, round(md / 1000.0)))]
	morro = morro.normalized()
	var derecha := morro.cross(arriba).normalized()
	var v: Vector3 = (mejor["centro"] as Vector3) - nave.global_position
	var ang := atan2(v.dot(derecha), v.dot(morro))
	var sectores := ["delante", "delante a la derecha", "a la derecha", "detrás a la derecha",
		"detrás", "detrás a la izquierda", "a la izquierda", "delante a la izquierda"]
	var i := int(round(fposmod(ang, TAU) / (TAU / 8.0))) % 8
	return tr("🐟 Cardumen de %s %s, a unos %d km") % [especie, tr(sectores[i]), int(maxf(1.0, round(md / 1000.0)))]
