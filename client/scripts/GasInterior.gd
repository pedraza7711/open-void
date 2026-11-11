extends Node3D

# ============================================================
#  DENTRO DE UN GIGANTE GASEOSO
#
#  Desde el servidor se puede bajar por las nubes de un gaseoso hasta su
#  fondo de presion (server/gas.js, 1600 m). La esfera que se ve desde fuera
#  (planet_gas.gdshader) no se ve desde dentro, asi que bajo la capa no habia
#  nada: espacio negro alrededor de la nave. Esto pone la niebla: una concha
#  vista por dentro (gas_interior.gdshader) que se enciende con la camara bajo
#  las nubes y se espesa y oscurece con la profundidad.
#
#  Es solo visual y se deriva de la posicion de la camara: nada de red.
#
#  Ademas apaga poco a poco la estrella: a mil metros de gas encima no llega
#  la luz de mediodia. Se guarda la energia original y se devuelve al salir
#  (o al liberarse el nodo).
# ============================================================

const PROF_FONDO := 1600.0
# Lo que se ve a cada profundidad: en la capa, kilometro y medio; en el
# fondo, menos que el largo de una nave grande.
const VISTA_ARRIBA := 1500.0
const VISTA_FONDO := 90.0
# Hasta donde baja la luz del sol en el fondo (fraccion).
const LUZ_FONDO := 0.22

var radio_nubes := 14000.0
var bandas: Array = []
var _mi: MeshInstance3D
var _mat: ShaderMaterial
var _estrella: DirectionalLight3D
var _energia_estrella := -1.0
# Lo que se lee desde fuera (el HUD de cabina, los bancos): metros bajo la
# capa de nubes de la camara, 0 fuera.
var profundidad_camara := 0.0


func setup(p_radio_nubes: float, p_bandas: Array) -> void:
	radio_nubes = p_radio_nubes
	bandas = p_bandas
	_mat = ShaderMaterial.new()
	_mat.shader = load("res://shaders/gas_interior.gdshader")
	# Despues de todo lo transparente: atmosfera y nubes incluidas.
	_mat.render_priority = 120
	var esfera := SphereMesh.new()
	esfera.radius = radio_nubes - 1.0
	esfera.height = (radio_nubes - 1.0) * 2.0
	esfera.radial_segments = 96
	esfera.rings = 48
	_mi = MeshInstance3D.new()
	_mi.name = "NieblaInterior"
	_mi.mesh = esfera
	_mi.material_override = _mat
	_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Se dibuja siempre que la camara este dentro: la caja de la esfera la
	# contiene, asi que el recorte por frustum no la quita nunca.
	_mi.visible = false
	add_child(_mi)


func _color(i: int, defecto: Color) -> Color:
	if i < bandas.size() and bandas[i] is Array and (bandas[i] as Array).size() >= 3:
		var b: Array = bandas[i]
		return Color(float(b[0]), float(b[1]), float(b[2]))
	return defecto


func _process(_delta: float) -> void:
	var cam := get_viewport().get_camera_3d()
	if cam == null or _mat == null:
		return
	var centro := global_position
	var rel := cam.global_position - centro
	var r := rel.length()
	if r < 1.0:
		return
	var arriba := rel / r
	var prof := radio_nubes - r
	profundidad_camara = maxf(0.0, prof)
	var dentro := smoothstep(-25.0, 25.0, prof)
	_mi.visible = dentro > 0.001
	_luz_estrella(clampf(prof / PROF_FONDO, 0.0, 1.0) if prof > 0.0 else 0.0)
	if not _mi.visible:
		return
	var f := clampf(prof / PROF_FONDO, 0.0, 1.0)
	var vista := lerpf(VISTA_ARRIBA, VISTA_FONDO, pow(f, 0.7))
	# Dia o noche en este lado del planeta.
	var al_sol := Vector3(-0.302, 0.822, -0.483)
	if _estrella == null:
		_estrella = get_node_or_null("/root/Main/StarLight") as DirectionalLight3D
	if _estrella != null:
		al_sol = _estrella.global_transform.basis.z.normalized()
	var dia := smoothstep(-0.25, 0.35, arriba.dot(al_sol))
	var luz := lerpf(1.0, LUZ_FONDO, f) * lerpf(0.10, 1.0, dia)
	var alto := _color(0, Color(0.93, 0.88, 0.76)).lerp(_color(1, Color(0.84, 0.70, 0.52)), 0.5)
	var bajo := _color(3, Color(0.48, 0.32, 0.24))
	_mat.set_shader_parameter("color_arriba", alto * luz * 1.05)
	_mat.set_shader_parameter("color_abajo", bajo * luz * 0.35)
	_mat.set_shader_parameter("arriba_vista", cam.global_transform.basis.inverse() * arriba)
	_mat.set_shader_parameter("densidad", 3.0 / vista)
	_mat.set_shader_parameter("dentro", dentro)


# La estrella se apaga con la profundidad y vuelve a su energia al salir.
func _luz_estrella(f: float) -> void:
	if _estrella == null:
		_estrella = get_node_or_null("/root/Main/StarLight") as DirectionalLight3D
	if _estrella == null:
		return
	if f <= 0.0:
		if _energia_estrella >= 0.0:
			_estrella.light_energy = _energia_estrella
			_energia_estrella = -1.0
		return
	if _energia_estrella < 0.0:
		_energia_estrella = _estrella.light_energy
	_estrella.light_energy = _energia_estrella * lerpf(1.0, LUZ_FONDO, f)


func _exit_tree() -> void:
	if _estrella != null and is_instance_valid(_estrella) and _energia_estrella >= 0.0:
		_estrella.light_energy = _energia_estrella
		_energia_estrella = -1.0
