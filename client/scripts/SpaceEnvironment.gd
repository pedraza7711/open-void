extends Node3D

# ============================================================
#  ENTORNO ESPACIAL - CAPAS DE PROFUNDIDAD ESTILO EVE ONLINE
#
#  La nebulosa de fondo ya no se construye con esferas: vive en el
#  shader de cielo (nebula_sky.gdshader), que es lo que le da al
#  horizonte la estructura de filamentos y los carriles de polvo.
#
#  Este nodo aporta las capas intermedias y cercanas, que son las
#  que realmente generan sensacion de escala:
#    1. El gran cinturon del sistema (CampoAsteroides "anillo"), a
#       decenas de km: un rio de rocas y polvo azul cruzando el cielo.
#    2. Un campo denso alrededor de cada yacimiento minable
#       (CampoAsteroides "nube"): las rocas que se pican quedan DENTRO
#       de un enjambre de miles, no solas en el vacio.
#    3. Polvo en suspension pegado a la camara (2 densidades)
# ============================================================

const CampoAsteroides = preload("res://scripts/CampoAsteroides.gd")
const PaletaSector = preload("res://scripts/PaletaSector.gd")
const DestelloSol = preload("res://scripts/DestelloSol.gd")

# Gran cinturon del sistema: un anillo alrededor del origen, lejos de la
# estacion, que se ve cruzar el cielo. Los planetas le abren hueco.
@export var debris_enabled: bool = true
@export var dust_enabled: bool = true
@export var belt_inner_radius: float = 15000.0
@export var belt_outer_radius: float = 30000.0
@export var belt_thickness: float = 2200.0

# Campos alrededor de los yacimientos minables.
const CAMPO_RADIO := 2200.0
const CAMPO_AGRUPA := 1200.0     # rocas minables a menos de esto: mismo campo
const CAMPO_HUECO_ROCA := 35.0   # nada de decorado pegado a una roca minable
const CAMPO_OLVIDO_S := 20.0     # sin rocas minables dentro: se desmonta
const REVISA_S := 1.0

var _dust_layers: Array[GPUParticles3D] = []
var _camera: Camera3D = null

var _cinturon: CampoAsteroides = null
var _firma_cinturon := ""
# Paleta del sector en curso (PaletaSector.gd): color de la nebulosa, de la
# niebla y de la bruma de los campos. Cambia al saltar de sistema.
var _paleta: Dictionary = {}
var _firma_paleta := "-"
var _rehacer_cinturon := false
# Cada campo: {nodo, centro, ids (Dictionary), vacio_s}
var _campos: Array = []
var _reloj := 0.0
# Lo que tardo el ultimo montaje de campos (ms). Lo leen los bancos.
var ultimo_montaje_ms := 0


func _ready() -> void:
	var destello := DestelloSol.new()
	destello.name = "DestelloSol"
	add_child(destello)
	if dust_enabled:
		_create_dust_layers()


# ------------------------------------------------------------
#  CAMPOS DE ASTEROIDES
# ------------------------------------------------------------

# Lo que hay en el sistema y que el decorado tiene que respetar.
func _entidades() -> Dictionary:
	var out := {"rocas": [], "huecos": [], "planetas": [], "nodos_planeta": []}
	var cont := get_parent().get_node_or_null("ShipsContainer") if get_parent() else null
	if cont == null:
		return out
	for n in cont.get_children():
		if not (n is Node3D) or not ("entity_type" in n):
			continue
		var t: String = n.entity_type
		var p: Vector3 = (n as Node3D).global_position
		if t == "asteroid":
			# Los restos de nave tambien son "asteroid" para minar; no son roca.
			if str(n.get("modelo_nave")) != "restos":
				out["rocas"].append([str(n.get("player_id")), p])
		elif t == "planet":
			out["nodos_planeta"].append(n)
			var r := float(n.get("planet_radius"))
			# Atmosfera visible (1,14 R) y un margen: ni una piedra en el cielo.
			out["huecos"].append([p, r * 1.14 + 600.0])
			out["planetas"].append([p, r])
		elif t == "station":
			out["huecos"].append([p, 450.0])
		elif t == "stargate":
			out["huecos"].append([p, 350.0])
	return out


func _sol() -> Vector3:
	var star := get_parent().get_node_or_null("StarLight") as DirectionalLight3D if get_parent() else null
	if star == null:
		return Vector3(0.0, 0.5, -1.0).normalized()
	return star.global_transform.basis.z.normalized()


func _process_campos(delta: float) -> void:
	_reloj += delta
	if _reloj < REVISA_S:
		return
	var paso := _reloj
	_reloj = 0.0

	var e := _entidades()
	var sol := _sol()

	_revisa_paleta(e)

	var t0 := Time.get_ticks_msec()
	var antes := get_child_count()
	if debris_enabled:
		_revisa_cinturon(e)
	_revisa_yacimientos(e, paso)
	if get_child_count() != antes:
		ultimo_montaje_ms = Time.get_ticks_msec() - t0

	if _cinturon:
		_cinturon.set_sol(sol)
	for c in _campos:
		(c["nodo"] as CampoAsteroides).set_sol(sol)


# El cielo del sector sale de sus planetas: se recalcula al cambiar de
# sistema (cambian los planetas) y se vuelca en el Environment del mundo.
func _revisa_paleta(e: Dictionary) -> void:
	var firma := ""
	for n in e["nodos_planeta"]:
		var p: Vector3 = (n as Node3D).global_position
		var perfil = n.get("perfil")
		firma += "%s%s%d,%d,%d;" % [str(n.get("planet_type")),
			str(perfil.get("familia", "")) + str(perfil.get("variante", "")) if perfil is Dictionary else "",
			roundi(p.x / 100.0), roundi(p.y / 100.0), roundi(p.z / 100.0)]
	if firma == _firma_paleta:
		return
	_firma_paleta = firma
	_paleta = PaletaSector.de_nodos(e["nodos_planeta"])
	var env := get_world_3d().environment if get_world_3d() else null
	if env and env.sky and env.sky.sky_material is ShaderMaterial:
		PaletaSector.aplica(env.sky.sky_material, _paleta, env)
	# Los campos de asteroides llevan la bruma del sector: se rehacen.
	_rehacer_cinturon = true
	for c in _campos:
		c["ids"] = {}


func _bruma() -> Color:
	return _paleta.get("bruma", Color(0.30, 0.44, 0.66))


func _revisa_cinturon(e: Dictionary) -> void:
	# Se rehace solo si cambian los planetas (al saltar de sistema).
	var firma := ""
	for pl in e["planetas"]:
		var p: Vector3 = pl[0]
		firma += "%d,%d,%d,%d;" % [roundi(p.x / 100.0), roundi(p.y / 100.0), roundi(p.z / 100.0), roundi(float(pl[1]))]
	if _cinturon and firma == _firma_cinturon and not _rehacer_cinturon:
		return
	_rehacer_cinturon = false
	_firma_cinturon = firma
	if _cinturon:
		_cinturon.queue_free()
	_cinturon = CampoAsteroides.new()
	_cinturon.name = "Cinturon"
	add_child(_cinturon)
	_cinturon.global_transform = Transform3D(Basis(Vector3.RIGHT, deg_to_rad(4.0)), Vector3.ZERO)
	var huecos: Array = []
	for h in e["huecos"]:
		huecos.append([_cinturon.to_local(h[0]), h[1]])
	_cinturon.construir({
		"forma": "anillo",
		"radio_in": belt_inner_radius,
		"radio_out": belt_outer_radius,
		"grosor": belt_thickness,
		"semilla": absi(hash(firma)) % 100000 + 1,
		"huecos": huecos,
		"tinte": Color(0.13, 0.13, 0.135),
		"bruma": _bruma(),
		"calima": 0.00005,
		"lienzos": 420,
		"brillo_bruma": 0.035,
	})


func _revisa_yacimientos(e: Dictionary, paso: float) -> void:
	var rocas: Array = e["rocas"]

	# Rocas que ya caen dentro de un campo existente.
	var sueltas: Array = []
	for c in _campos:
		c["dentro"] = []
	for r in rocas:
		var p: Vector3 = r[1]
		var suyo = null
		for c in _campos:
			if p.distance_to(c["centro"]) < CAMPO_RADIO * 0.7:
				suyo = c
				break
		if suyo == null:
			sueltas.append(r)
		else:
			suyo["dentro"].append(r)

	# Campos con una roca NUEVA dentro: se rehacen para abrirle hueco.
	for c in _campos:
		var nueva := false
		for r in c["dentro"]:
			if not c["ids"].has(r[0]):
				nueva = true
				break
		if nueva:
			(c["nodo"] as Node).queue_free()
			c["nodo"] = _monta_campo(c["centro"], c["dentro"], e["huecos"])
			c["ids"] = {}
			for r in c["dentro"]:
				c["ids"][r[0]] = true
		if c["dentro"].is_empty():
			c["vacio_s"] += paso
		else:
			c["vacio_s"] = 0.0

	# Campos que llevan rato sin yacimiento: fuera.
	for i in range(_campos.size() - 1, -1, -1):
		if _campos[i]["vacio_s"] > CAMPO_OLVIDO_S:
			(_campos[i]["nodo"] as Node).queue_free()
			_campos.remove_at(i)

	# Grupos nuevos con las rocas sueltas.
	while not sueltas.is_empty():
		var semilla: Array = sueltas.pop_back()
		var grupo: Array = [semilla]
		for i in range(sueltas.size() - 1, -1, -1):
			if (sueltas[i][1] as Vector3).distance_to(semilla[1]) < CAMPO_AGRUPA:
				grupo.append(sueltas[i])
				sueltas.remove_at(i)
		var centro := Vector3.ZERO
		for r in grupo:
			centro += r[1]
		centro /= float(grupo.size())
		var ids := {}
		for r in grupo:
			ids[r[0]] = true
		_campos.append({
			"nodo": _monta_campo(centro, grupo, e["huecos"]),
			"centro": centro, "ids": ids, "vacio_s": 0.0, "dentro": grupo,
		})


func _monta_campo(centro: Vector3, rocas: Array, huecos_mundo: Array) -> CampoAsteroides:
	var campo := CampoAsteroides.new()
	campo.name = "CampoYacimiento"
	add_child(campo)
	campo.global_position = centro
	var huecos: Array = []
	for r in rocas:
		huecos.append([campo.to_local(r[1]), CAMPO_HUECO_ROCA])
	for h in huecos_mundo:
		huecos.append([campo.to_local(h[0]), h[1]])
	campo.construir({
		"forma": "nube",
		"radio": CAMPO_RADIO,
		"grosor": CAMPO_RADIO * 0.4,
		"densidad": 1.4,
		"semilla": absi(hash(Vector3i(centro / 50.0))) % 100000 + 1,
		"huecos": huecos,
		"tinte": Color(0.14, 0.135, 0.13),
		"bruma": _bruma().lightened(0.08),
		"calima": 0.0004,
		"lienzos": 110,
		"brillo_bruma": 0.045,
	})
	return campo


# ------------------------------------------------------------
#  POLVO EN SUSPENSION
# ------------------------------------------------------------
func _create_dust_layers() -> void:
	# Capa fina y lejana: da textura al vacio sin robar atencion.
	_dust_layers.append(_make_dust_layer(
		900, 90.0, Vector2(0.10, 0.10),
		Color(0.55, 0.75, 1.0, 0.10), 0.30, 0.7
	))
	# Capa gruesa y cercana: las motas brillantes que cruzan el encuadre.
	_dust_layers.append(_make_dust_layer(
		260, 26.0, Vector2(0.05, 0.05),
		Color(0.80, 0.90, 1.0, 0.30), 0.6, 1.3
	))

	for layer in _dust_layers:
		add_child(layer)


func _make_dust_layer(amount: int, extent: float, quad_size: Vector2,
		color: Color, vel: float, scale_max: float) -> GPUParticles3D:
	var particles := GPUParticles3D.new()
	particles.amount = amount
	particles.lifetime = 30.0
	particles.preprocess = 30.0
	particles.local_coords = true
	particles.visibility_aabb = AABB(
		Vector3(-extent, -extent, -extent) * 1.5,
		Vector3(extent, extent, extent) * 3.0
	)

	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(extent, extent, extent)
	pm.direction = Vector3(0.2, 0.05, 0.1)
	pm.spread = 45.0
	pm.initial_velocity_min = vel * 0.3
	pm.initial_velocity_max = vel
	pm.gravity = Vector3.ZERO
	pm.scale_min = 0.25
	pm.scale_max = scale_max
	particles.process_material = pm

	var quad := QuadMesh.new()
	quad.size = quad_size

	# Con StandardMaterial3D las motas se dibujaban como cuadrados grises
	# solidos; el shader les da caida radial y las convierte en puntos.
	var mat := ShaderMaterial.new()
	mat.shader = load("res://shaders/dust_mote.gdshader")
	mat.set_shader_parameter("mote_color", color)
	mat.set_shader_parameter("softness", 2.8)
	mat.set_shader_parameter("core", 0.05)
	quad.material = mat

	particles.draw_pass_1 = quad
	return particles


func _process(delta: float) -> void:
	_process_campos(delta)

	if _dust_layers.is_empty():
		return

	# Siempre la camara ACTIVA, no la primera que se vio: al caminar por el
	# interior de una nave la que dibuja es la camara espejo de
	# HangarInterior, en la posicion real de la nave, no la del piloto.
	_camera = get_viewport().get_camera_3d()
	if not is_instance_valid(_camera):
		return

	# El polvo viaja con la camara para que nunca se agote el volumen emisor.
	# Se contrarresta la rotacion del nodo padre para que las motas no orbiten.
	var local_cam_pos: Vector3 = to_local(_camera.global_position)
	for layer in _dust_layers:
		layer.position = local_cam_pos
