extends Node3D

# ============================================================
#  VUELO RASANTE SOBRE EL AGUA
#
#  Lo que se ve en las fotos de pasadas bajas de reactores (el F-16 del
#  Gran Lago Salado, los Blue Angels) y de helicopteros sobre el mar:
#
#    - COLA DE AGUA: el chorro arranca agua detras y debajo de la nave y
#      levanta una cortina de rocio que se queda en el sitio mientras la
#      nave se aleja, crece en alto y en ancho y se disipa. Mas velocidad,
#      cola mas alta y mas larga; mas bajo, mas agua.
#    - VELO: la bruma fina que queda colgando detras, mas lenta y mas
#      duradera que el rocio.
#    - REBUFO: bajo la nave, un anillo de agua oscurecida y rizada con
#      rachas blancas hacia fuera (rebufo_agua.gdshader).
#    - ESTELA: una cinta de espuma sobre la lamina por donde se paso, que
#      se abre en V con la edad, como la de una lancha vista desde arriba
#      (estela_agua.gdshader). Dura unos veinte segundos.
#
#    - CONO DE VAPOR: el anillo de niebla que envuelve a una nave muy
#      rapida a baja altura, sobre todo sobre el agua (aire humedo). Este
#      va con la nave, no se queda atras (cono_vapor.gdshader).
#
#  Todo en el MUNDO, no colgado de la camara: lo que se levanta se queda
#  atras, y se ve igual desde la cabina que desde fuera. Solo visual y
#  derivado de la posicion de la nave: nada viaja por la red.
#  Se cuelga de la nave del jugador local.
# ============================================================

const PatchTerrain = preload("res://scripts/PlanetTerrain.gd")
const Reacciones = preload("res://scripts/ReaccionesSuelo.gd")

# Alturas (sobre la lamina) por debajo de las que pasa cada cosa.
const TECHO_COLA := 30.0
const TECHO_REBUFO := 40.0
const TECHO_ESTELA := 25.0
# Velocidades (u/s) a partir de las que empieza cada cosa, y a la que
# llega a pleno.
const V_COLA := 20.0
const V_COLA_PLENA := 140.0
const V_ESTELA := 8.0
const V_ESTELA_PLENA := 80.0
# Distancia del punto donde el chorro toca el agua, detras del centro.
const COLA_ATRAS := 12.0

const ESTELA_VIDA := 22.0
const ESTELA_PASO := 2.5
const ESTELA_MAX := 260
# Semiangulo de la V de una estela (Kelvin): ~19,5 grados, tan = 0,35.
const ESTELA_APERTURA := 0.35
# Cono de vapor: velocidad a la que asoma y a la que esta pleno, y techo.
const V_CONO := 170.0
const V_CONO_PLENO := 260.0
const TECHO_CONO := 150.0

var _nave: Node3D = null

var _cola: GPUParticles3D
var _mat_cola: ParticleProcessMaterial
var _velo: GPUParticles3D
var _mat_velo: ParticleProcessMaterial
var _rebufo: MeshInstance3D
var _mat_rebufo: ShaderMaterial
var _cinta: MeshInstance3D
var _malla: ImmediateMesh
var _cono: MeshInstance3D
var _mat_cono: ShaderMaterial
var _cono_parpadeo := 0.0

var _pos_ant: Vector3 = Vector3.ZERO
var _vel: Vector3 = Vector3.ZERO
var _reloj: float = 0.0
# Puntos de la estela: [pos, lado, nacimiento, intensidad, velocidad, tramo]
var _puntos: Array = []
var _tramo: int = 0
var _hubo_estela := false

# Ultimos valores, para los bancos.
var intensidad_cola: float = 0.0
var intensidad_estela: float = 0.0
var intensidad_rebufo: float = 0.0
var intensidad_cono: float = 0.0


func _ready() -> void:
	top_level = true
	_cola = _crea_rocio(2400, 3.2, false)
	_mat_cola = _cola.process_material
	_velo = _crea_rocio(500, 6.5, true)
	_mat_velo = _velo.process_material

	_mat_rebufo = ShaderMaterial.new()
	_mat_rebufo.shader = load("res://shaders/rebufo_agua.gdshader")
	_rebufo = MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(2.0, 2.0)
	q.orientation = PlaneMesh.FACE_Y
	_rebufo.mesh = q
	_rebufo.material_override = _mat_rebufo
	_rebufo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_rebufo.top_level = true
	_rebufo.visible = false
	add_child(_rebufo)

	_malla = ImmediateMesh.new()
	_cinta = MeshInstance3D.new()
	_cinta.mesh = _malla
	var mc := ShaderMaterial.new()
	mc.shader = load("res://shaders/estela_agua.gdshader")
	_cinta.material_override = mc
	_cinta.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_cinta.top_level = true
	# La cinta se reconstruye cada fotograma con vertices en el mundo: su caja
	# hay que darla a mano o el motor la descarta al moverse.
	_cinta.extra_cull_margin = 16384.0
	add_child(_cinta)

	# Cono abierto (sin tapas), estrecho delante. Mide 1: la escala pone el
	# tamaño de la nave.
	var cm := CylinderMesh.new()
	cm.top_radius = 0.35
	cm.bottom_radius = 1.0
	cm.height = 1.0
	cm.radial_segments = 40
	cm.rings = 6
	cm.cap_top = false
	cm.cap_bottom = false
	_mat_cono = ShaderMaterial.new()
	_mat_cono.shader = load("res://shaders/cono_vapor.gdshader")
	_cono = MeshInstance3D.new()
	_cono.mesh = cm
	_cono.material_override = _mat_cono
	_cono.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_cono.top_level = true
	_cono.visible = false
	add_child(_cono)


func configura(nave: Node3D) -> void:
	_nave = nave
	# La posicion se toma en el primer fotograma: aqui la nave puede no estar
	# aun en el arbol.
	_pos_ant = Vector3.ZERO


# Rocio de la cola (velo = falso) o velo de bruma (velo = cierto).
func _crea_rocio(cantidad: int, vida: float, velo: bool) -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.amount = cantidad
	p.lifetime = vida
	p.emitting = false
	# En el MUNDO: el agua levantada se queda donde se levanto y la nave
	# sigue. Eso es lo que dibuja la cola.
	p.local_coords = false
	p.top_level = true
	p.visibility_aabb = AABB(Vector3(-300, -60, -300), Vector3(600, 200, 600))
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.draw_order = GPUParticles3D.DRAW_ORDER_VIEW_DEPTH
	var m := ParticleProcessMaterial.new()
	m.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	m.emission_box_extents = Vector3(6.0, 0.4, 3.0) if not velo else Vector3(8.0, 2.0, 5.0)
	# Espacio del EMISOR: Y es la vertical del sitio y +Z apunta hacia atras.
	m.direction = Vector3(0.0, 1.0, 0.6)
	m.spread = 14.0 if not velo else 35.0
	m.gravity = Vector3(0.0, -9.8, 0.0) if not velo else Vector3(0.0, -0.6, 0.0)
	m.damping_min = 0.3 if not velo else 1.5
	m.damping_max = 0.8 if not velo else 2.5
	# Grande y creciendo: el rocio se abre en bruma. Con 1-4 m la cola era una
	# hilera de motas; en las fotos es una pared blanca.
	m.scale_min = 3.0 if not velo else 10.0
	m.scale_max = 8.0 if not velo else 24.0
	var curva := Curve.new()
	curva.add_point(Vector2(0.0, 0.30))
	curva.add_point(Vector2(1.0, 1.0))
	curva.max_value = 3.0
	curva.set_point_value(1, 3.0)
	var ct := CurveTexture.new()
	ct.curve = curva
	m.scale_curve = ct
	var rampa := Gradient.new()
	rampa.offsets = PackedFloat32Array([0.0, 0.08, 0.5, 1.0])
	rampa.colors = PackedColorArray([Color(1, 1, 1, 0), Color(1, 1, 1, 1), Color(1, 1, 1, 0.6), Color(1, 1, 1, 0)])
	var gt := GradientTexture1D.new()
	gt.gradient = rampa
	m.color_ramp = gt
	m.color = Color(0.95, 0.98, 1.0, 0.75 if not velo else 0.30)
	p.process_material = m
	var quad := QuadMesh.new()
	quad.size = Vector2(1.0, 1.0)
	var qm := StandardMaterial3D.new()
	qm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	qm.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	# Sin esto la escala de cada particula se descarta (ver ReaccionesSuelo).
	qm.billboard_keep_scale = true
	qm.vertex_color_use_as_albedo = true
	qm.albedo_texture = Reacciones._textura_bocanada()
	qm.cull_mode = BaseMaterial3D.CULL_DISABLED
	qm.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	qm.roughness = 1.0
	quad.material = qm
	p.draw_pass_1 = quad
	add_child(p)
	return p


func _process(delta: float) -> void:
	if _nave == null or not is_instance_valid(_nave) or delta <= 0.0:
		return
	_reloj += delta
	var pos := _nave.global_position
	if _pos_ant == Vector3.ZERO:
		_pos_ant = pos
	var v_inst := (pos - _pos_ant) / delta
	_pos_ant = pos
	# Un salto (teletransporte, cambio de sistema) no es velocidad.
	if v_inst.length() > 3000.0:
		v_inst = _vel
	_vel = _vel.lerp(v_inst, clampf(delta * 6.0, 0.0, 1.0))

	var planeta: Node3D = _nave._busca_planeta() if _nave.has_method("_busca_planeta") else null
	var hay := planeta != null and bool(_nave.get("is_in_atmosphere"))
	var arriba := Vector3.UP
	var r_mar := 0.0
	var sobre_agua := false
	var h := 1e9
	if hay:
		var mar := float(planeta.get("sea_level") if planeta.get("sea_level") != null else 0.0)
		var radio := float(planeta.get("planet_radius") if planeta.get("planet_radius") != null else 7000.0)
		var semilla := float(planeta.get("terrain_seed") if planeta.get("terrain_seed") != null else 0.0)
		# Un mar de lava no salpica espuma.
		var lava := str(planeta.get("planet_type")) == "volcanic"
		var rel := pos - planeta.global_position
		arriba = rel.normalized()
		r_mar = radio + PatchTerrain.MIN_HEIGHT + mar * PatchTerrain.amplitud(radio)
		h = rel.length() - r_mar
		sobre_agua = mar > 0.0 and not lava and PatchTerrain.elevation(arriba, semilla, radio) < mar - 0.002
	_actualiza_cono(planeta, hay, sobre_agua, arriba, delta)
	if not hay or not sobre_agua or bool(_nave.get("is_landed")):
		_apaga()
		_actualiza_cinta(planeta, arriba)
		return

	var v_h := _vel - arriba * _vel.dot(arriba)
	var vel := v_h.length()
	var adelante := v_h / vel if vel > 1.0 else _adelante_nave(arriba)
	var atras := -adelante
	var centro_mar := planeta.global_position + arriba * (r_mar + 0.3)
	# La estela va por ENCIMA de las crestas: el oleaje sube unos 2 m sobre
	# el nivel medio y a 0,3 la cinta quedaba tapada a trozos.
	var lamina := planeta.global_position + arriba * (r_mar + 2.4)

	# --- Cola de agua ---
	var k_alt := pow(clampf((TECHO_COLA - h) / (TECHO_COLA - 3.0), 0.0, 1.0), 1.2)
	var k_vel := clampf((vel - V_COLA) / (V_COLA_PLENA - V_COLA), 0.0, 1.0)
	intensidad_cola = k_alt * k_vel
	var x := arriba.cross(atras).normalized()
	var base_cola := Basis(x, arriba, atras)
	var punto_cola := centro_mar + atras * COLA_ATRAS
	_cola.global_transform = Transform3D(base_cola, punto_cola)
	_velo.global_transform = Transform3D(base_cola, punto_cola + arriba * 2.0)
	# Mas velocidad, mas alta: el chorro arranca el agua con mas fuerza.
	# En las fotos de pasadas bajas la cola sube decenas de metros.
	var sube := 7.0 + vel * 0.2 * (0.5 + 0.5 * k_alt)
	_mat_cola.initial_velocity_min = sube * 0.6
	_mat_cola.initial_velocity_max = minf(sube, 40.0)
	_mat_cola.direction = Vector3(0.0, 1.0, 0.35 + vel / 400.0).normalized()
	_cola.amount_ratio = intensidad_cola
	_cola.emitting = intensidad_cola > 0.02
	_mat_velo.initial_velocity_min = sube * 0.15
	_mat_velo.initial_velocity_max = sube * 0.35
	_velo.amount_ratio = intensidad_cola
	_velo.emitting = intensidad_cola > 0.05

	# --- Rebufo ---
	intensidad_rebufo = pow(clampf((TECHO_REBUFO - h) / (TECHO_REBUFO - 4.0), 0.0, 1.0), 1.1)
	_rebufo.visible = intensidad_rebufo > 0.01
	if _rebufo.visible:
		var radio_r := 10.0 + maxf(h, 0.0) * 0.7
		# Con velocidad el anillo se estira y queda algo atras.
		var estira := 1.0 + vel / 80.0
		var b := Basis(x * radio_r, arriba, atras * radio_r * estira)
		_rebufo.global_transform = Transform3D(b, centro_mar + atras * minf(vel * 0.06, 15.0))
		_mat_rebufo.set_shader_parameter("fuerza", intensidad_rebufo * (1.0 - 0.4 * k_vel))
		_mat_rebufo.set_shader_parameter("tiempo", _reloj)

	# --- Estela ---
	intensidad_estela = clampf((TECHO_ESTELA - h) / (TECHO_ESTELA - 4.0), 0.0, 1.0) \
		* clampf((vel - V_ESTELA) / (V_ESTELA_PLENA - V_ESTELA), 0.0, 1.0)
	if intensidad_estela > 0.02:
		var pegar := lamina + atras * COLA_ATRAS * 0.5
		if not _hubo_estela:
			_tramo += 1
		if _puntos.is_empty() or not _hubo_estela \
				or (_puntos[_puntos.size() - 1][0] as Vector3).distance_to(pegar) > ESTELA_PASO:
			_puntos.append([pegar, x, _reloj, intensidad_estela, vel, _tramo])
			if _puntos.size() > ESTELA_MAX:
				_puntos.pop_front()
		_hubo_estela = true
	else:
		_hubo_estela = false
	_actualiza_cinta(planeta, arriba)


# Cono de vapor: con la nave, orientado con su velocidad. Mas humedo sobre
# el agua; sobre tierra, mas tenue. Parpadea: en las fotos aparece y
# desaparece en fracciones de segundo.
func _actualiza_cono(planeta: Node3D, hay: bool, sobre_agua: bool, arriba: Vector3, delta: float) -> void:
	var vel := _vel.length()
	var k := 0.0
	if hay and planeta != null and not bool(_nave.get("is_landed")):
		var alt := float(_nave.get("altitude")) if _nave.get("altitude") != null else 9999.0
		k = clampf((vel - V_CONO) / (V_CONO_PLENO - V_CONO), 0.0, 1.0) \
			* clampf((TECHO_CONO - alt) / (TECHO_CONO * 0.6), 0.0, 1.0) \
			* (1.0 if sobre_agua else 0.45)
	# Parpadeo: un ruido lento por encima de un umbral.
	_cono_parpadeo += delta * (2.5 + vel / 80.0)
	# Parpadeo suave: hundiendolo a 0,1 el cono no se veia la mitad del tiempo.
	var pulso := 0.75 + 0.25 * sin(_cono_parpadeo * 1.7) * sin(_cono_parpadeo * 2.9 + 1.3)
	intensidad_cono = k * clampf(pulso, 0.0, 1.0)
	_cono.visible = intensidad_cono > 0.02
	if not _cono.visible:
		return
	var f := _vel / maxf(vel, 0.001)
	var ref := arriba if absf(f.dot(arriba)) < 0.95 else Vector3.RIGHT
	var x := ref.cross(f).normalized()
	var z := x.cross(f).normalized()
	# Eje Y del cilindro = hacia delante: la boca estrecha (arriba) va al
	# frente y la ancha detras.
	# Mas ancho que largo: un collar alrededor de la nave, no un embudo.
	var radio := 12.0
	var largo := 14.0
	_cono.global_transform = Transform3D(Basis(x * radio, f * largo, z * radio),
		_nave.global_position - f * 3.0)
	_mat_cono.set_shader_parameter("fuerza", intensidad_cono)
	_mat_cono.set_shader_parameter("tiempo", _reloj)


func _adelante_nave(arriba: Vector3) -> Vector3:
	var f: Vector3 = _nave.morro_mundo() if _nave.has_method("morro_mundo") else _nave.global_basis.z
	f = f - arriba * f.dot(arriba)
	return f.normalized() if f.length_squared() > 0.001 else arriba.cross(Vector3.RIGHT).normalized()


func _apaga() -> void:
	_cola.emitting = false
	_velo.emitting = false
	_rebufo.visible = false
	_hubo_estela = false
	intensidad_cola = 0.0
	intensidad_rebufo = 0.0
	intensidad_estela = 0.0


# Reconstruye la cinta de la estela con las edades de ahora. Cada punto es
# mas ancho cuanto mas viejo: la V sale sola.
func _actualiza_cinta(_planeta: Node3D, _arriba: Vector3) -> void:
	while not _puntos.is_empty() and _reloj - float(_puntos[0][2]) > ESTELA_VIDA:
		_puntos.pop_front()
	_malla.clear_surfaces()
	if _puntos.size() < 2:
		return
	# Primero los vertices; la superficie solo se abre si hay alguno
	# (surface_end sin vertices da error).
	var verts: Array = []
	for i in range(_puntos.size() - 1):
		var a: Array = _puntos[i]
		var b: Array = _puntos[i + 1]
		if int(a[5]) != int(b[5]):
			continue
		var ea := _reloj - float(a[2])
		var eb := _reloj - float(b[2])
		var wa := minf(4.0 + ea * ESTELA_APERTURA * float(a[4]) * 0.5, 140.0)
		var wb := minf(4.0 + eb * ESTELA_APERTURA * float(b[4]) * 0.5, 140.0)
		var pa: Vector3 = a[0]
		var pb: Vector3 = b[0]
		var la: Vector3 = a[1]
		var lb: Vector3 = b[1]
		var v := [
			[pa - la * wa, -1.0, ea, float(a[3])], [pa + la * wa, 1.0, ea, float(a[3])],
			[pb - lb * wb, -1.0, eb, float(b[3])], [pb + lb * wb, 1.0, eb, float(b[3])],
		]
		for idx in [0, 1, 2, 1, 3, 2]:
			verts.append(v[idx])
	if verts.is_empty():
		return
	_malla.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	for e in verts:
		_malla.surface_set_color(Color(1, 1, 1, e[3]))
		_malla.surface_set_uv(Vector2(e[1], 0.0))
		_malla.surface_set_uv2(Vector2(e[2], 0.0))
		_malla.surface_set_normal(_arriba)
		_malla.surface_add_vertex(e[0])
	_malla.surface_end()
