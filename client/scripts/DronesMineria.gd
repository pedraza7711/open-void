extends Node3D

# ============================================================
#  DRONES DE MINERIA
#
#  La mineria se ve asi: de cada nave que mina salen unos drones pequeños,
#  van serpenteando hasta la roca -el asteroide, o el suelo alrededor de la
#  nave posada-, perforan un rato con un laser corto y chispas, y vuelven
#  con una bola del color del mineral. Es SOLO lo que se ve: cuanto se saca
#  y cada cuanto lo sigue decidiendo el servidor.
#
#  Van al compas del servidor: el ciclo de cada dron dura lo mismo que un
#  pulso de mineria (miningPulsoS) y, cuando llega un pulso, el enjambre se
#  recoloca para que ese sea el instante en que se acoplan de vuelta. Asi la
#  bola que traen y el mineral que entra en la bodega coinciden.
#
#  Los ven todos: el estado de mineria de cada nave viene en world_state
#  (isMining + miningTargetId, isMiningPlanet). Cada nave usa un azar fijo
#  sacado de su id, para que todos vean mas o menos lo mismo.
#
#  MainManager llama a actualiza(ships_data) con cada world_state y a
#  pulso(minero, mineral) con cada pulso de mineria.
# ============================================================

const PlanetTerrain = preload("res://scripts/PlanetTerrain.gd")

const DRONES := 3
const FASE_IDA := 0.34         # fraccion del ciclo yendo
const FASE_VUELTA := 0.70      # a partir de aqui, volviendo
const DESFASE := 0.07          # cada dron sale un poco despues del anterior
const TAMANO := 2.4            # escala del dron: ~3 m de anillo, se ve junto a la nave
const SERPENTEO_W1 := 5.3
const SERPENTEO_W2 := 3.7
const VISIBLE_HASTA := 3500.0  # m desde la camara; mas lejos no se dibujan
const PLANETA_MIN := 22.0      # m de la nave al punto de perforacion en tierra
const PLANETA_MAX := 55.0
const FLOTA_SOBRE := 2.2       # m por encima de la roca al perforar

const COLOR_MINERAL := {
	"Feldespato": Color(1.0, 0.72, 0.25),
	"Corindón": Color(0.35, 0.85, 1.0),
	"Piroxeno": Color(0.85, 0.4, 1.0),
	"Agua Pesada": Color(0.4, 0.75, 1.0),
	"Salmuera": Color(1.0, 0.72, 0.86),
	"Cristal Abisal": Color(0.3, 1.0, 0.72),
	"Clatrato de Gas": Color(1.0, 0.52, 0.28),
}
const COLOR_ANILLO := Color(0.6, 2.6, 3.4)
const COLOR_LASER := Color(3.5, 2.2, 0.6)

var main: Node = null

# id de nave -> enjambre:
#   {asteroide, planeta, periodo, t, drones: [..], activo, rng, color}
var _enjambres: Dictionary = {}
var _malla_cuerpo: Mesh
var _malla_anillo: Mesh
var _malla_bola: Mesh
var _malla_laser: Mesh
var _mat_cuerpo: StandardMaterial3D
var _mat_anillo: StandardMaterial3D
var _mat_laser: StandardMaterial3D
var _radio_de: Dictionary = {}   # id de asteroide -> radio visual (cache)


func _ready() -> void:
	name = "DronesMineria"
	var cuerpo := SphereMesh.new()
	cuerpo.radius = 0.42 * TAMANO
	cuerpo.height = 0.5 * TAMANO
	cuerpo.radial_segments = 12
	cuerpo.rings = 6
	_malla_cuerpo = cuerpo
	var anillo := TorusMesh.new()
	anillo.inner_radius = 0.5 * TAMANO
	anillo.outer_radius = 0.62 * TAMANO
	anillo.rings = 16
	anillo.ring_segments = 6
	_malla_anillo = anillo
	var bola := SphereMesh.new()
	bola.radius = 0.22 * TAMANO
	bola.height = 0.44 * TAMANO
	bola.radial_segments = 8
	bola.rings = 4
	_malla_bola = bola
	var laser := CylinderMesh.new()
	laser.top_radius = 0.08 * TAMANO
	laser.bottom_radius = 0.14 * TAMANO
	laser.height = 1.0
	laser.radial_segments = 6
	_malla_laser = laser

	_mat_cuerpo = StandardMaterial3D.new()
	_mat_cuerpo.albedo_color = Color(0.2, 0.22, 0.26)
	_mat_cuerpo.metallic = 0.7
	_mat_cuerpo.roughness = 0.35
	_mat_anillo = StandardMaterial3D.new()
	_mat_anillo.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_mat_anillo.albedo_color = COLOR_ANILLO
	_mat_laser = StandardMaterial3D.new()
	_mat_laser.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_mat_laser.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_mat_laser.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_mat_laser.albedo_color = COLOR_LASER


# ------------------------------------------------------------ entrada

## Con cada world_state: quien mina, y contra que.
func actualiza(ships_data: Array) -> void:
	var vistos := {}
	for s in ships_data:
		var id := str(s.get("id", ""))
		var ast := str(s.get("miningTargetId", ""))
		var pla := bool(s.get("isMiningPlanet", false))
		if not bool(s.get("isMining", false)):
			ast = ""
		if ast == "" and not pla:
			continue
		vistos[id] = true
		var e: Dictionary = _enjambres.get(id, {})
		if e.is_empty():
			e = _nuevo_enjambre(id)
			_enjambres[id] = e
		e["asteroide"] = ast
		e["planeta"] = pla
		e["periodo"] = maxf(1.0, float(s.get("miningPulsoS", 4.0)))
		e["activo"] = true
	# Los que ya no minan: sus drones vuelven y el enjambre se deshace al acoplarse.
	for id in _enjambres.keys():
		if not vistos.has(id):
			_enjambres[id]["activo"] = false


## Un pulso de mineria: el enjambre se recoloca para acoplarse AHORA.
func pulso(minero: String, mineral: String) -> void:
	var e: Dictionary = _enjambres.get(minero, {})
	if e.is_empty():
		return
	e["t"] = 0.0
	if COLOR_MINERAL.has(mineral):
		e["color"] = COLOR_MINERAL[mineral]
	for d in e["drones"]:
		d["destino"] = null      # nuevo punto de perforacion en el siguiente ciclo
		_flash(d)


# ------------------------------------------------------------ enjambres

func _nuevo_enjambre(id: String) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(id)
	var drones := []
	for i in DRONES:
		var n := Node3D.new()
		n.name = "Dron_%s_%d" % [id, i]
		n.visible = false
		add_child(n)
		var cuerpo := MeshInstance3D.new()
		cuerpo.mesh = _malla_cuerpo
		cuerpo.material_override = _mat_cuerpo
		n.add_child(cuerpo)
		var anillo := MeshInstance3D.new()
		anillo.mesh = _malla_anillo
		anillo.material_override = _mat_anillo
		n.add_child(anillo)
		var bola := MeshInstance3D.new()
		bola.mesh = _malla_bola
		var mb := StandardMaterial3D.new()
		mb.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		bola.material_override = mb
		bola.position = Vector3(0, -0.45 * TAMANO, 0)
		bola.visible = false
		n.add_child(bola)
		var laser := MeshInstance3D.new()
		laser.mesh = _malla_laser
		laser.material_override = _mat_laser
		laser.visible = false
		laser.top_level = true
		n.add_child(laser)
		var chispas := _chispas()
		chispas.top_level = true
		n.add_child(chispas)
		drones.append({
			"nodo": n, "bola": bola, "laser": laser, "chispas": chispas,
			"i": i, "f1": rng.randf() * TAU, "f2": rng.randf() * TAU,
			"destino": null, "normal": Vector3.UP, "fuera": false,
			"pos": Vector3.ZERO, "vuelta_desde": null,
		})
	return {"t": 0.0, "periodo": 4.0, "drones": drones, "activo": true, "rng": rng,
		"asteroide": "", "planeta": false, "color": Color(1.0, 0.85, 0.4)}


func _chispas() -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.emitting = false
	p.amount = 18
	p.lifetime = 0.45
	p.one_shot = false
	p.explosiveness = 0.0
	p.direction = Vector3.UP
	p.spread = 70.0
	p.initial_velocity_min = 3.0
	p.initial_velocity_max = 7.0
	p.gravity = Vector3(0, -9.0, 0)
	p.amount = 26
	p.scale_amount_min = 0.12 * TAMANO
	p.scale_amount_max = 0.28 * TAMANO
	var m := SphereMesh.new()
	m.radius = 0.5
	m.height = 1.0
	m.radial_segments = 4
	m.rings = 2
	p.mesh = m
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(3.0, 1.8, 0.5)
	p.material_override = mat
	return p


func _process(delta: float) -> void:
	if main == null:
		return
	var naves: Dictionary = main.active_ships
	var cam := get_viewport().get_camera_3d()
	var ahora := Time.get_ticks_msec() / 1000.0
	for id in _enjambres.keys():
		var e: Dictionary = _enjambres[id]
		var nave = naves.get(id)
		if nave == null or not is_instance_valid(nave):
			_borra(id)
			continue
		var lejos: bool = cam != null and cam.global_position.distance_to(nave.global_position) > VISIBLE_HASTA
		e["t"] = float(e["t"]) + delta
		var quedan := 0
		for d in e["drones"]:
			if _mueve(e, d, nave, naves, ahora, lejos):
				quedan += 1
		if not e["activo"] and quedan == 0:
			_borra(id)


func _borra(id: String) -> void:
	var e: Dictionary = _enjambres.get(id, {})
	for d in e.get("drones", []):
		if is_instance_valid(d["nodo"]):
			d["nodo"].queue_free()
	_enjambres.erase(id)


# El hueco del que salen y al que vuelven: bajo la panza de la nave.
func _muelle(nave: Node3D, i: int) -> Vector3:
	var b := nave.global_transform.basis.orthonormalized()
	return nave.global_position - b.y * 1.6 + b.x * (float(i) - 1.0) * 1.2


## Mueve un dron. Devuelve true si sigue fuera de la nave.
func _mueve(e: Dictionary, d: Dictionary, nave: Node3D, naves: Dictionary, ahora: float, lejos: bool) -> bool:
	var n: Node3D = d["nodo"]
	var periodo: float = e["periodo"]
	var u: float = fposmod(float(e["t"]) / periodo - float(d["i"]) * DESFASE, 1.0)
	var casa := _muelle(nave, int(d["i"]))

	# Sin mineria: el que esta fuera vuelve derecho a casa desde donde este.
	if not e["activo"]:
		if not d["fuera"]:
			n.visible = false
			return false
		if d["vuelta_desde"] == null:
			d["vuelta_desde"] = d["pos"]
			d["t_vuelta"] = 0.0
		d["t_vuelta"] = float(d["t_vuelta"]) + get_process_delta_time()
		var k := clampf(float(d["t_vuelta"]) / (periodo * 0.3), 0.0, 1.0)
		_pon(d, _tramo(d["vuelta_desde"], casa, k, d, ahora, nave), casa, lejos)
		_perfora(d, false)
		if k >= 1.0:
			d["fuera"] = false
			n.visible = false
			return false
		return true

	if d["destino"] == null:
		if not _elige_destino(e, d, nave, naves):
			n.visible = false
			d["fuera"] = false
			return false
	var destino: Vector3 = d["destino"]
	var sitio: Vector3 = destino + d["normal"] * FLOTA_SOBRE * TAMANO

	if u < FASE_IDA:
		var k := u / FASE_IDA
		(d["bola"] as MeshInstance3D).visible = false
		_pon(d, _tramo(casa, sitio, k, d, ahora, nave), sitio, lejos)
		_perfora(d, false)
	elif u < FASE_VUELTA:
		# Perforando: flota encima del punto con un leve vaiven.
		var bamboleo: Vector3 = d["normal"] * sin(ahora * 3.1 + float(d["f1"])) * 0.25
		_pon(d, sitio + bamboleo, destino, lejos)
		_perfora(d, not lejos, destino, e)
	else:
		var k := (u - FASE_VUELTA) / (1.0 - FASE_VUELTA)
		var bola: MeshInstance3D = d["bola"]
		bola.visible = true
		(bola.material_override as StandardMaterial3D).albedo_color = e["color"] * 2.2
		_pon(d, _tramo(sitio, casa, k, d, ahora, nave), casa, lejos)
		_perfora(d, false)
	d["fuera"] = true
	d["vuelta_desde"] = null
	return true


## Un tramo serpenteando de `a` a `b` (k 0..1): arco hacia fuera y vaiven
## lateral en dos ejes, que se apaga en los extremos para salir y llegar limpio.
func _tramo(a: Vector3, b: Vector3, k: float, d: Dictionary, ahora: float, nave: Node3D) -> Vector3:
	var e := k * k * (3.0 - 2.0 * k)
	var base := a.lerp(b, e)
	var dir := b - a
	var largo := dir.length()
	if largo < 0.01:
		return base
	dir /= largo
	var ref := nave.global_transform.basis.y.normalized()
	if absf(dir.dot(ref)) > 0.95:
		ref = nave.global_transform.basis.x.normalized()
	var lado := dir.cross(ref).normalized()
	var arriba := lado.cross(dir).normalized()
	var campana := sin(PI * k)
	var amp := clampf(largo * 0.07, 1.2, 6.0) * TAMANO
	return base + arriba * campana * largo * 0.12 \
		+ lado * sin(ahora * SERPENTEO_W1 + float(d["f1"])) * amp * campana \
		+ arriba * sin(ahora * SERPENTEO_W2 + float(d["f2"])) * amp * 0.6 * campana


func _pon(d: Dictionary, p: Vector3, mira: Vector3, lejos: bool) -> void:
	var n: Node3D = d["nodo"]
	var antes: Vector3 = d["pos"]
	d["pos"] = p
	n.visible = not lejos
	if lejos:
		return
	n.global_position = p
	var v := p - antes
	var hacia := v if v.length() > 0.02 else (mira - p)
	if hacia.length() > 0.01:
		var arr := Vector3.UP if absf(hacia.normalized().y) < 0.98 else Vector3.RIGHT
		n.look_at(p + hacia, arr)


func _perfora(d: Dictionary, si: bool, punto: Vector3 = Vector3.ZERO, e: Dictionary = {}) -> void:
	var laser: MeshInstance3D = d["laser"]
	var chispas: CPUParticles3D = d["chispas"]
	laser.visible = si
	chispas.emitting = si
	if not si:
		return
	var desde: Vector3 = (d["nodo"] as Node3D).global_position
	var v := punto - desde
	var largo := v.length()
	if largo < 0.05:
		return
	var y := v / largo
	var x := y.cross(Vector3.UP if absf(y.y) < 0.98 else Vector3.RIGHT).normalized()
	var z := x.cross(y)
	# Parpadeo del laser: grosor y brillo.
	var pulso := 0.75 + 0.25 * sin(Time.get_ticks_msec() / 1000.0 * 40.0 + float(d["f2"]))
	laser.global_transform = Transform3D(Basis(x * pulso, y * largo, z * pulso), desde + v * 0.5)
	chispas.global_position = punto
	chispas.direction = Vector3.UP
	chispas.global_transform.basis = Basis(x, d["normal"], x.cross(d["normal"]).normalized())
	var mat := chispas.material_override as StandardMaterial3D
	if e.has("color"):
		mat.albedo_color = (e["color"] as Color).lerp(Color(1, 0.8, 0.4), 0.5) * 3.0


func _flash(d: Dictionary) -> void:
	var bola: MeshInstance3D = d["bola"]
	bola.visible = false


## Donde perfora este dron en este ciclo. False si no hay objetivo visible.
func _elige_destino(e: Dictionary, d: Dictionary, nave: Node3D, naves: Dictionary) -> bool:
	var rng: RandomNumberGenerator = e["rng"]
	if str(e["asteroide"]) != "":
		var roca = naves.get(e["asteroide"])
		if roca == null or not is_instance_valid(roca):
			return false
		var c: Vector3 = roca.global_position
		var r := _radio_roca(roca)
		# Por el lado de la nave, repartidos: la normal apunta hacia fuera.
		var hacia := (nave.global_position - c).normalized()
		var azar := Vector3(rng.randf_range(-1, 1), rng.randf_range(-1, 1), rng.randf_range(-1, 1))
		var n := (hacia + azar * 0.9).normalized()
		d["normal"] = n
		d["destino"] = c + n * r * 0.85
		return true
	if bool(e["planeta"]):
		var planeta := _planeta_cerca(nave, naves)
		if planeta == null:
			return false
		var c: Vector3 = planeta.global_position
		var arriba := (nave.global_position - c).normalized()
		var lado := arriba.cross(Vector3.UP if absf(arriba.y) < 0.95 else Vector3.RIGHT).normalized()
		var fondo := arriba.cross(lado)
		var ang := (float(d["i"]) / DRONES + rng.randf_range(-0.12, 0.12)) * TAU
		var dist := rng.randf_range(PLANETA_MIN, PLANETA_MAX)
		var p := nave.global_position + (lado * cos(ang) + fondo * sin(ang)) * dist
		var nd := (p - c).normalized()
		var suelo := PlanetTerrain.surface_radius(nd, float(planeta.planet_radius),
			float(planeta.terrain_seed), float(planeta.sea_level))
		d["normal"] = nd
		d["destino"] = c + nd * suelo
		return true
	return false


func _planeta_cerca(nave: Node3D, naves: Dictionary) -> Node3D:
	var mejor: Node3D = null
	var md := INF
	for n in naves.values():
		if not is_instance_valid(n) or str(n.get("entity_type")) != "planet":
			continue
		var dd: float = n.global_position.distance_to(nave.global_position) - float(n.planet_radius)
		if dd < md:
			md = dd
			mejor = n
	return mejor


## Radio visual de un asteroide (de la caja de sus mallas), en cache.
func _radio_roca(roca: Node3D) -> float:
	var id := str(roca.get("player_id")) if roca.get("player_id") != null else str(roca.get_instance_id())
	if _radio_de.has(id):
		return _radio_de[id]
	var caja := AABB()
	var hay := false
	for m in roca.find_children("*", "MeshInstance3D", true, false):
		var mi := m as MeshInstance3D
		if mi.mesh == null or not mi.visible:
			continue
		var g := mi.global_transform * mi.get_aabb()
		caja = g if not hay else caja.merge(g)
		hay = true
	var r := 12.0
	if hay:
		r = clampf(minf(caja.size.x, minf(caja.size.y, caja.size.z)) * 0.5, 2.0, 200.0)
	_radio_de[id] = r
	return r
