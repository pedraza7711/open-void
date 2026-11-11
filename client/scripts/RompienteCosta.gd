extends Node3D

# ============================================================
#  OLAS ROMPIENDO EN LA ORILLA
#
#  La orilla ya tiene lineas de espuma que entran y una linea que sube y
#  baja por la arena (planet_biomes.gdshader). Le faltaba volumen: el
#  rocion blanco que salta cuando la ola rompe. Aqui se buscan puntos de la
#  linea de costa alrededor de la camara y en cada uno salta un rocion
#  cuando LLEGA la ola, con el MISMO ritmo que el vaiven que dibuja el
#  shader: sin(t_ola * 0,9 + vnoise(wp / 40) * 6), t_ola = TIME * wave_speed.
#  vnoise es el de Bosques.gd, que replica el del shader.
#
#  La costa se busca por rayos desde la camara (donde la elevacion cruza
#  el nivel del mar), repartidos entre fotogramas para no dar tirones.
#  Solo visual. Se cuelga de la nave del jugador local.
# ============================================================

const PatchTerrain = preload("res://scripts/PlanetTerrain.gd")
const Bosques = preload("res://scripts/Bosques.gd")
const Reacciones = preload("res://scripts/ReaccionesSuelo.gd")

# Por encima de esta altura (sobre el mar) no se ven y no se buscan.
const TECHO := 160.0
const RAYOS := 48
# 16/10/2026: 4 -> 1 y relieve con detalle de PASO/2 (antes exacto): costaba
# 1,4 ms por fotograma, lo que mas de todo lo que cuelga de la nave.
const RAYOS_POR_FOTOGRAMA := 1
# Los rociones de mas lejos son puntos sueltos sobre la arena: no se buscan.
const ALCANCE := 140.0
const PASO := 10.0
const PUNTOS_MAX := 48
# El mismo `wave_speed` que el shader del planeta.
const RITMO := 1.1
# El vaiven sube a la arena cuando el seno pasa de este umbral.
const UMBRAL := 0.80

var _nave: Node3D = null

# Puntos de costa: [posicion en el mar, hacia tierra, fase de ruido, seno anterior]
var _puntos: Array = []
var _nuevos: Array = []
var _rayo := 0
var _centro_busqueda := Vector3.ZERO

# Para los bancos.
var rociones := 0


# Rafagas: un pequeño grupo de emisores de un solo disparo que se recolocan
# y relanzan en cada rocion. emit_particle sobre un emisor apagado no dibuja
# nada (medido: 303 rociones lanzados, ni una particula en pantalla).
const RAFAGAS := 12
var _rafagas: Array[GPUParticles3D] = []
var _rafaga_i := 0


func _ready() -> void:
	top_level = true
	for i in range(RAFAGAS):
		_rafagas.append(_crea_rafaga())


func _crea_rafaga() -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.amount = 40
	p.lifetime = 1.8
	p.one_shot = true
	p.explosiveness = 0.85
	p.emitting = false
	p.local_coords = false
	p.visibility_aabb = AABB(Vector3(-40, -20, -40), Vector3(80, 60, 80))
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var m := ParticleProcessMaterial.new()
	# Espacio del emisor: X a lo largo de la orilla, Y arriba, Z hacia tierra.
	m.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	m.emission_box_extents = Vector3(9.0, 0.3, 1.5)
	m.direction = Vector3(0.0, 1.0, 0.5)
	m.spread = 25.0
	# Con 2,5-6,5 m/s el rocio subia dos metros: blanco sobre arena clara, a
	# 50 m no se distinguia.
	m.initial_velocity_min = 4.0
	m.initial_velocity_max = 9.0
	m.gravity = Vector3(0, -9.8, 0)
	m.damping_min = 0.5
	m.damping_max = 1.2
	m.scale_min = 1.5
	m.scale_max = 4.0
	var curva := Curve.new()
	curva.add_point(Vector2(0.0, 0.4))
	curva.add_point(Vector2(1.0, 1.0))
	curva.max_value = 2.0
	curva.set_point_value(1, 2.0)
	var ct := CurveTexture.new()
	ct.curve = curva
	m.scale_curve = ct
	var rampa := Gradient.new()
	rampa.offsets = PackedFloat32Array([0.0, 0.1, 0.6, 1.0])
	rampa.colors = PackedColorArray([Color(1, 1, 1, 0), Color(1, 1, 1, 1), Color(1, 1, 1, 0.5), Color(1, 1, 1, 0)])
	var gt := GradientTexture1D.new()
	gt.gradient = rampa
	m.color_ramp = gt
	m.color = Color(0.97, 0.99, 1.0, 0.9)
	p.process_material = m
	var quad := QuadMesh.new()
	quad.size = Vector2(1, 1)
	var qm := StandardMaterial3D.new()
	qm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	qm.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	qm.billboard_keep_scale = true
	qm.vertex_color_use_as_albedo = true
	qm.albedo_texture = Reacciones._textura_bocanada()
	qm.cull_mode = BaseMaterial3D.CULL_DISABLED
	qm.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	qm.roughness = 1.0
	quad.material = qm
	p.draw_pass_1 = quad
	p.top_level = true
	add_child(p)
	return p


func configura(nave: Node3D) -> void:
	_nave = nave


func _process(_delta: float) -> void:
	if _nave == null or not is_instance_valid(_nave):
		return
	var cam := get_viewport().get_camera_3d()
	var planeta: Node3D = _nave._busca_planeta() if _nave.has_method("_busca_planeta") else null
	if cam == null or planeta == null:
		return
	var mar := float(planeta.get("sea_level") if planeta.get("sea_level") != null else 0.0)
	var radio := float(planeta.get("planet_radius") if planeta.get("planet_radius") != null else 7000.0)
	var semilla := float(planeta.get("terrain_seed") if planeta.get("terrain_seed") != null else 0.0)
	if mar <= 0.0 or str(planeta.get("planet_type")) == "volcanic":
		return
	var r_mar := radio + PatchTerrain.MIN_HEIGHT + mar * PatchTerrain.amplitud(radio)
	var rel := cam.global_position - planeta.global_position
	var arriba := rel.normalized()
	if rel.length() - r_mar > TECHO:
		_puntos.clear()
		return

	_busca_costa(planeta, arriba, radio, semilla, mar, r_mar)
	_lanza_rociones(planeta, r_mar)


# Unos pocos rayos por fotograma; al completar la vuelta, la lista nueva
# sustituye a la anterior.
func _busca_costa(planeta: Node3D, arriba: Vector3, radio: float, semilla: float, mar: float, r_mar: float) -> void:
	if _rayo == 0:
		_centro_busqueda = arriba
		_nuevos = []
	var c := _centro_busqueda
	var t := (Vector3.UP if absf(c.y) < 0.9 else Vector3.RIGHT).cross(c).normalized()
	var b := c.cross(t)
	for _k in range(RAYOS_POR_FOTOGRAMA):
		var ang := TAU * float(_rayo) / float(RAYOS)
		var dir := t * cos(ang) + b * sin(ang)
		var agua_ant := PatchTerrain.elevation_lod(c, semilla, PASO * 0.5, radio) < mar
		var d := PASO
		while d <= ALCANCE:
			var n := (c + dir * (d / radio)).normalized()
			var agua := PatchTerrain.elevation_lod(n, semilla, PASO * 0.5, radio) < mar
			if agua != agua_ant:
				# Cruce: el punto de costa, un poco del lado del mar.
				var d_c := d - PASO * 0.5
				var n_c := (c + dir * ((d_c + (2.0 if agua else -2.0)) / radio)).normalized()
				var hacia_tierra := -dir if agua else dir
				var wp := n_c * radio
				var fase := Bosques.vnoise(wp / 40.0) * 6.0
				_nuevos.append([planeta.global_position + n_c * (r_mar + 0.3), hacia_tierra, fase, -1.0])
				break
			agua_ant = agua
			d += PASO
		_rayo += 1
		if _rayo >= RAYOS:
			_rayo = 0
			_puntos = _nuevos.slice(0, PUNTOS_MAX)
			return


func _lanza_rociones(planeta: Node3D, _r_mar: float) -> void:
	# El mismo reloj que TIME del shader (segundos desde el arranque).
	var t_ola := float(Time.get_ticks_msec()) / 1000.0 * RITMO
	for p in _puntos:
		var s := sin(t_ola * 0.9 + float(p[2]))
		if float(p[3]) < UMBRAL and s >= UMBRAL:
			_rocion(p[0], p[1], planeta)
		p[3] = s


func _rocion(pos: Vector3, hacia_tierra: Vector3, planeta: Node3D) -> void:
	rociones += 1
	var arriba := (pos - planeta.global_position).normalized()
	var lado := arriba.cross(hacia_tierra).normalized()
	var r := _rafagas[_rafaga_i]
	_rafaga_i = (_rafaga_i + 1) % _rafagas.size()
	# Base del emisor: X a lo largo de la orilla, Y arriba, Z hacia tierra
	# (direccion y gravedad del material van en ese espacio).
	r.global_transform = Transform3D(Basis(lado, arriba, hacia_tierra), pos)
	r.restart()
	r.emitting = true
