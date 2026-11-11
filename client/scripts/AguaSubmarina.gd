extends Node

# ============================================================
#  BAJO EL AGUA: el fondo del mar y la vista sumergida
#
#  Lo monta el piloto a pie (PilotFPSController) y lo alimenta cada
#  fotograma con su camara y su planeta (actualiza()). Dos piezas:
#
#    - El FONDO (fondo_marino.gdshader): el planeta no tiene fondo marino,
#      su malla se queda en el nivel del mar. Una rejilla de 128x128 celdas
#      de 1,25 m que sigue a la camara, anclada a una reticula como las del
#      oceano (OceanoGerstner.gd) para que no resbale, con la altura real
#      del terreno. Solo cerca del agua.
#
#    - La VISTA (bajo_agua.gdshader): un rectangulo pegado a la camara que
#      tiñe lo que queda bajo la ola y dibuja la linea de flotacion. La ola
#      en la camara sale de OlasMar, la misma con la que flota el piloto y
#      la que dibuja el shader del mar (reloj compartido, RelojOlas.gd).
# ============================================================

const OLAS := preload("res://scripts/OlasMar.gd")
const TERRENO := preload("res://scripts/PlanetTerrain.gd")
const SH_FONDO := preload("res://shaders/fondo_marino.gdshader")
const SH_VISTA := preload("res://shaders/bajo_agua.gdshader")

const LADO := 128
const CELDA := 1.25
const BANQUISA := 0.85          # como server/mar.js y PilotFPSController._es_agua
const CERCA_DEL_MAR := 60.0     # m: mas lejos de la lamina no se monta nada
const PASO_PENDIENTE := 0.6     # m entre muestras para la pendiente de la ola

## Cuanto esta la superficie por encima de la camara (m; + = camara sumergida).
var prof_cam: float = -INF

var _fondo: MeshInstance3D = null
var _mat_fondo: ShaderMaterial = null
var _vista: MeshInstance3D = null
var _mat_vista: ShaderMaterial = null
var _planeta: Node3D = null


func _ready() -> void:
	_mat_fondo = ShaderMaterial.new()
	_mat_fondo.shader = SH_FONDO
	_fondo = MeshInstance3D.new()
	_fondo.name = "FondoMarino"
	_fondo.mesh = _malla(CELDA * LADO * 0.5)
	_fondo.material_override = _mat_fondo
	_fondo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_fondo.visible = false

	_mat_vista = ShaderMaterial.new()
	_mat_vista.shader = SH_VISTA
	_mat_vista.render_priority = 120
	_vista = MeshInstance3D.new()
	_vista.name = "VistaBajoAgua"
	var q := QuadMesh.new()
	q.size = Vector2.ONE
	_vista.mesh = q
	_vista.material_override = _mat_vista
	_vista.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_vista.extra_cull_margin = 16384.0
	_vista.visible = false


func _exit_tree() -> void:
	RenderingServer.global_shader_parameter_set("olas_sin_recorte", 0.0)
	for n in [_fondo, _vista]:
		if is_instance_valid(n):
			n.queue_free()


func apaga() -> void:
	if prof_cam != -INF:
		RenderingServer.global_shader_parameter_set("olas_sin_recorte", 0.0)
	prof_cam = -INF
	if is_instance_valid(_fondo):
		_fondo.visible = false
	if is_instance_valid(_vista):
		_vista.visible = false


func actualiza(camara: Camera3D, planeta: Node3D) -> void:
	if not is_instance_valid(camara) or not is_instance_valid(planeta):
		apaga()
		return
	var mar := float(planeta.get("sea_level")) if planeta.get("sea_level") != null else 0.0
	if mar <= 0.0 or str(planeta.get("planet_type")) == "volcanic":
		apaga()
		return
	var radio := float(planeta.get("planet_radius")) if planeta.get("planet_radius") != null else 7000.0
	var semilla := float(planeta.get("terrain_seed")) if planeta.get("terrain_seed") != null else 0.0
	var c := planeta.global_position
	var cam := camara.global_position
	var rel := cam - c
	var r_cam := rel.length()
	if r_cam < 1.0:
		apaga()
		return
	var arriba := rel / r_cam
	var inv := planeta.global_basis.inverse()
	var n := (inv * arriba).normalized()
	var rs := radio + TERRENO.MIN_HEIGHT + mar * TERRENO.amplitud(radio)
	if absf(r_cam - rs) > CERCA_DEL_MAR or absf(n.y) > BANQUISA or TERRENO.elevation(n, semilla, radio) >= mar:
		apaga()
		return

	# La ola en la camara: altura y pendiente.
	var t := OLAS.reloj()
	var lava := float(planeta.get("lava_activity")) if planeta.get("lava_activity") != null else 0.0
	var h0 := OLAS.altura(n, radio, mar, semilla, lava, t)
	var eje := Vector3.UP if absf(arriba.y) < 0.9 else Vector3.RIGHT
	var ta := eje.cross(arriba).normalized()
	var tb := arriba.cross(ta)
	var ha := OLAS.altura_en(planeta, cam + ta * PASO_PENDIENTE, t)
	var hb := OLAS.altura_en(planeta, cam + tb * PASO_PENDIENTE, t)
	prof_cam = (rs + h0) - r_cam
	RenderingServer.global_shader_parameter_set("olas_sin_recorte", 2.0 if prof_cam > 0.0 else 1.0)

	# La vista: solo si la lente puede tocar el agua.
	if _vista.get_parent() != camara:
		if _vista.get_parent():
			_vista.get_parent().remove_child(_vista)
		camara.add_child(_vista)
	# El rectangulo se dibuja en el espacio de la pantalla: con otra camara
	# activa (una foto, una cinematica) saldria igual, asi que solo con esta.
	_vista.visible = prof_cam > -0.8 and camara.current
	if _vista.visible:
		_mat_vista.set_shader_parameter("prof_cam", prof_cam)
		_mat_vista.set_shader_parameter("pendiente", ta * ((ha - h0) / PASO_PENDIENTE) + tb * ((hb - h0) / PASO_PENDIENTE))
		_mat_vista.set_shader_parameter("arriba", arriba)

	# El fondo: con la camara cerca de la superficie o por debajo.
	if _planeta != planeta:
		if _fondo.get_parent():
			_fondo.get_parent().remove_child(_fondo)
		planeta.add_child(_fondo)
		_fondo.transform = Transform3D.IDENTITY
		_planeta = planeta
		_mat_fondo.set_shader_parameter("planet_radius", radio)
		_mat_fondo.set_shader_parameter("terrain_seed", semilla)
		_mat_fondo.set_shader_parameter("sea_level", mar)
		_fondo.custom_aabb = AABB(-Vector3.ONE * radio * 1.3, Vector3.ONE * radio * 2.6)
	_fondo.visible = prof_cam > -8.0
	if _fondo.visible:
		var nq := radio / CELDA
		var q := ((n * nq).round() / nq).normalized()
		var e2 := Vector3.UP if absf(q.y) < 0.9 else Vector3.RIGHT
		var t2 := e2.cross(q).normalized()
		_mat_fondo.set_shader_parameter("fm_centro", q)
		_mat_fondo.set_shader_parameter("fm_t", t2)
		_mat_fondo.set_shader_parameter("fm_b", q.cross(t2))


func _malla(medio: float) -> ArrayMesh:
	var k := LADO + 1
	var verts := PackedVector3Array()
	verts.resize(k * k)
	var paso := medio * 2.0 / LADO
	for j in range(k):
		for i in range(k):
			verts[j * k + i] = Vector3(-medio + i * paso, 0.0, -medio + j * paso)
	var idx := PackedInt32Array()
	idx.resize(LADO * LADO * 6)
	var w := 0
	for j in range(LADO):
		for i in range(LADO):
			var a := j * k + i
			idx[w] = a
			idx[w + 1] = a + 1
			idx[w + 2] = a + k
			idx[w + 3] = a + 1
			idx[w + 4] = a + k + 1
			idx[w + 5] = a + k
			w += 6
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_INDEX] = idx
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return m
