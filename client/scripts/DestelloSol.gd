extends Node

# ============================================================
#  DESTELLO DE LENTE DEL SOL (destello_sol.gdshader)
#
#  Raya horizontal, estrella de puntas, halo y fantasmas cuando el sol
#  esta en pantalla. El color de la raya y de los fantasmas es el del
#  sector (el realce de la nebulosa que pone PaletaSector.gd), asi que
#  cambia al saltar de sistema. Que algo tape el sol lo decide el shader
#  mirando la imagen.
#
#  Lo monta SpaceEnvironment.gd. Dentro de una atmosfera se queda en un
#  resto: ahi mandan los rayos entre nubes (RayosSol.gd).
# ============================================================

const CAPA := -4
const EN_ATMOSFERA := 0.35

var estrella: DirectionalLight3D = null
var fuerza := 0.0
var _capa: CanvasLayer
var _rect: ColorRect
var _mat: ShaderMaterial


func _ready() -> void:
	_mat = ShaderMaterial.new()
	_mat.shader = load("res://shaders/destello_sol.gdshader")
	_capa = CanvasLayer.new()
	_capa.layer = CAPA
	add_child(_capa)
	_rect = ColorRect.new()
	_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rect.material = _mat
	_rect.visible = false
	_capa.add_child(_rect)


func _process(delta: float) -> void:
	var cam := get_viewport().get_camera_3d()
	if estrella == null:
		estrella = get_node_or_null("/root/Main/StarLight") as DirectionalLight3D
	var obj := 0.0
	if cam != null and estrella != null and estrella.visible:
		var al_sol := estrella.global_transform.basis.z.normalized()
		var punto := cam.global_position + al_sol * cam.far * 0.5
		if not cam.is_position_behind(punto):
			var tam := get_viewport().get_visible_rect().size
			var uv := cam.unproject_position(punto) / tam
			_mat.set_shader_parameter("sol_uv", uv)
			# Solo con el sol dentro del encuadre; se apaga al acercarse al borde.
			var borde := minf(minf(uv.x, 1.0 - uv.x), minf(uv.y, 1.0 - uv.y))
			obj = smoothstep(0.0, 0.06, borde)
			var nave = get_node_or_null("/root/Main").get("local_ship_node") if get_node_or_null("/root/Main") else null
			if nave != null and is_instance_valid(nave) and bool(nave.get("is_in_atmosphere")):
				obj *= EN_ATMOSFERA
	fuerza = move_toward(fuerza, obj, delta * 4.0)
	_rect.visible = fuerza > 0.01
	if not _rect.visible:
		return
	_mat.set_shader_parameter("fuerza", fuerza)
	_mat.set_shader_parameter("color_sol", estrella.light_color)
	var env := cam.get_world_3d().environment if cam else null
	if env and env.sky and env.sky.sky_material is ShaderMaterial:
		var t = (env.sky.sky_material as ShaderMaterial).get_shader_parameter("nebula_cyan")
		if t is Color:
			_mat.set_shader_parameter("tinte", (t as Color).lerp(Color.WHITE, 0.25))
