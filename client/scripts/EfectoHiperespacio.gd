extends Node3D

# ============================================================
#  EL HIPERESPACIO (lo que se ve al tirar de la palanca de salto)
#
#  Tres piezas que van con la camara y miran hacia el morro (`adelante`,
#  lo pone MotorSalto cada fotograma):
#
#    - ESTELAS: un millar de estrellas en un tubo por delante de la nave.
#      Cada una es un quad cuyos cuatro vertices estan en la estrella; el
#      shader (hiperespacio_estelas.gdshader) las alarga hacia atras, hacia
#      la camara: vistas desde dentro son lineas que salen del punto de
#      fuga. Son 3D y con prueba de profundidad: los montantes y el tablero
#      de la cabina las tapan, se ven solo por el cristal.
#    - TUNEL: una esfera alrededor de la camara, vista por dentro, con vetas
#      azules que corren (hiperespacio_tunel.gdshader). Tapa el cielo y los
#      planetas mientras se cambia de sistema.
#    - LUZ: un omni azul en la camara, para que la cabina se tiña.
#
#  Fases: entrada (las estrellas se estiran, cada vez mas rapido, el campo
#  de vision se cierra un poco y luego se abre de golpe), tunel (las estelas
#  pasan sin parar) y salida (se encogen a puntos y se apagan).
# ============================================================

const N_ESTRELLAS := 1100
# El tubo de estrellas (m): radio y profundidad.
const RADIO_MIN := 35.0
const RADIO_MAX := 1100.0
const FONDO := 2600.0
const LARGO_MAX := 3200.0
const LARGO_TUNEL := 1100.0
const VELOCIDAD_TUNEL := 2600.0
const RADIO_TUNEL := 450.0

var adelante := Vector3.FORWARD
var fase := ""
var _t := 0.0
var _dur := 1.0
var _avance := 0.0
var _estira := 0.0
var _brillo := 0.0
var _tunel := 0.0
var _fov := 0.0

var _estelas: MeshInstance3D
var _mat_estelas: ShaderMaterial
var _esfera: MeshInstance3D
var _mat_tunel: ShaderMaterial
var _luz: OmniLight3D


func _ready() -> void:
	name = "EfectoHiperespacio"
	top_level = true
	_estelas = MeshInstance3D.new()
	_estelas.name = "Estelas"
	_estelas.mesh = _malla_estelas()
	_mat_estelas = ShaderMaterial.new()
	_mat_estelas.shader = load("res://shaders/hiperespacio_estelas.gdshader")
	_mat_estelas.render_priority = -2
	_estelas.material_override = _mat_estelas
	_estelas.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Los vertices se mueven en el shader: la caja tiene que cubrirlo todo.
	_estelas.custom_aabb = AABB(Vector3(-RADIO_MAX, -RADIO_MAX, -FONDO - 400.0), Vector3(RADIO_MAX * 2.0, RADIO_MAX * 2.0, FONDO + 800.0))
	_estelas.extra_cull_margin = 4000.0
	add_child(_estelas)

	_esfera = MeshInstance3D.new()
	_esfera.name = "Tunel"
	var sm := SphereMesh.new()
	sm.radius = RADIO_TUNEL
	sm.height = RADIO_TUNEL * 2.0
	sm.radial_segments = 48
	sm.rings = 24
	_esfera.mesh = sm
	_mat_tunel = ShaderMaterial.new()
	_mat_tunel.shader = load("res://shaders/hiperespacio_tunel.gdshader")
	_mat_tunel.render_priority = -3
	_esfera.material_override = _mat_tunel
	_esfera.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_esfera)

	_luz = OmniLight3D.new()
	_luz.name = "LuzSalto"
	_luz.light_color = Color(0.45, 0.65, 1.0)
	_luz.omni_range = 9.0
	_luz.shadow_enabled = false
	add_child(_luz)
	para()


# Las estrellas, en el marco del efecto (-Z adelante). Azar fijo: siempre
# las mismas, no hace falta mas.
func _malla_estelas() -> ArrayMesh:
	var rnd := RandomNumberGenerator.new()
	rnd.seed = 7177
	var v := PackedVector3Array()
	var uv := PackedVector2Array()
	var col := PackedColorArray()
	var idx := PackedInt32Array()
	for i in N_ESTRELLAS:
		var ang := rnd.randf() * TAU
		# Mas densas cerca del eje (el punto de fuga) sin dejarlo vacio.
		var r := lerpf(RADIO_MIN, RADIO_MAX, pow(rnd.randf(), 1.6))
		var z := -lerpf(60.0, FONDO, rnd.randf())
		var p := Vector3(cos(ang) * r, sin(ang) * r, z)
		var brillo := pow(rnd.randf(), 2.2)
		var c := Color(brillo, rnd.randf(), rnd.randf() * rnd.randf(), 1.0)
		var b := v.size()
		for k in 4:
			v.append(p)
			col.append(c)
		uv.append(Vector2(0, -1))
		uv.append(Vector2(0, 1))
		uv.append(Vector2(1, 1))
		uv.append(Vector2(1, -1))
		idx.append_array([b, b + 1, b + 2, b, b + 2, b + 3])
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_TEX_UV] = uv
	arr[Mesh.ARRAY_COLOR] = col
	arr[Mesh.ARRAY_INDEX] = idx
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return m


func entrada(dur: float) -> void:
	fase = "entrada"
	_t = 0.0
	_dur = maxf(dur, 0.3)
	_avance = 0.0
	visible = true


func tunel() -> void:
	fase = "tunel"
	_t = 0.0
	visible = true


func salida(dur: float) -> void:
	fase = "salida"
	_t = 0.0
	_dur = maxf(dur, 0.2)
	visible = true


func para() -> void:
	fase = ""
	_estira = 0.0
	_brillo = 0.0
	_tunel = 0.0
	_fov = 0.0
	visible = false


## Grados que se abre el campo de vision ahora mismo.
func fov_extra() -> float:
	return _fov


func _process(delta: float) -> void:
	if fase == "":
		return
	_t += delta
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	# Con la camara, mirando al morro (-Z del efecto = adelante).
	var z := -adelante.normalized()
	var arriba := cam.global_transform.basis.y
	if absf(arriba.dot(z)) > 0.98:
		arriba = cam.global_transform.basis.x
	var x := arriba.cross(z).normalized()
	global_transform = Transform3D(Basis(x, z.cross(x).normalized(), z), cam.global_position)

	var tunel_op := 0.0
	match fase:
		"entrada":
			var k := clampf(_t / _dur, 0.0, 1.0)
			# Cada vez mas rapido: casi nada al principio, todo al final.
			_estira = LARGO_MAX * pow(k, 3.2)
			_brillo = lerpf(0.55, 1.0, smoothstep(0.0, 0.5, k))
			_tunel = 0.0
			_avance = 0.0
			# El campo se cierra (el tiron hacia atras) y al final se abre.
			_fov = -5.0 * sin(PI * clampf(k / 0.75, 0.0, 1.0)) if k < 0.75 else lerpf(0.0, 16.0, smoothstep(0.75, 1.0, k))
			tunel_op = smoothstep(0.85, 1.0, k) * 0.5
		"tunel":
			var k := clampf(_t / 0.5, 0.0, 1.0)
			_estira = lerpf(LARGO_MAX, LARGO_TUNEL, smoothstep(0.0, 1.0, k))
			_brillo = 1.0
			_tunel = 1.0
			_avance += VELOCIDAD_TUNEL * delta
			_fov = lerpf(16.0, 9.0, k)
			tunel_op = lerpf(0.5, 1.0, k)
		"salida":
			var k := clampf(_t / _dur, 0.0, 1.0)
			# Las lineas se encogen a puntos y se apagan; el tunel se abre.
			_estira = LARGO_TUNEL * pow(1.0 - k, 2.5)
			_avance += VELOCIDAD_TUNEL * delta * (1.0 - k) * (1.0 - k)
			_brillo = 1.0 - smoothstep(0.45, 1.0, k)
			_tunel = 1.0
			_fov = lerpf(9.0, 0.0, smoothstep(0.0, 0.8, k))
			tunel_op = 1.0 - smoothstep(0.0, 0.55, k)
	_mat_estelas.set_shader_parameter("estira", _estira)
	_mat_estelas.set_shader_parameter("avance", _avance)
	_mat_estelas.set_shader_parameter("tunel", _tunel)
	_mat_estelas.set_shader_parameter("brillo", _brillo)
	_mat_estelas.set_shader_parameter("fondo", FONDO)
	_mat_tunel.set_shader_parameter("opacidad", tunel_op)
	_mat_tunel.set_shader_parameter("tiempo", Time.get_ticks_msec() / 1000.0)
	_esfera.visible = tunel_op > 0.002
	_luz.light_energy = 0.4 * _brillo * clampf(_estira / 600.0, 0.0, 1.0) + 1.1 * tunel_op
