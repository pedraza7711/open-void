extends Node

# EL CALOR DE LA REENTRADA DENTRO DE LA CABINA
#
# ShipController._actualiza_calor da dos numeros:
#   calor   lo caliente que va el casco (0..1): sube en unos segundos de
#           roce y tarda en irse, asi que la cabina sigue caliente despues
#   plasma  el roce de este instante (0..1): parpadea y se va enseguida
#
# Y aqui se pintan, solo en vista de cabina:
#   - calima: el aire caliente del tablero hace temblar la imagen, mas
#     abajo que arriba (el calor sube desde el morro y la consola)
#   - brasa: los bordes de la vista se tinen de naranja, como el metal de
#     los marcos al rojo, y el color entero se calienta
#   - luz del plasma: una luz naranja que parpadea delante del piloto y
#     tine el tablero y los montantes con el fuego de fuera
#
# Va en su propia capa por DEBAJO del HUD (que no tiemble lo que se lee) y
# por encima de las gotas del cristal (capa -2).

const CAPA := -1
const RUTA_SHADER := "res://shaders/calor_cabina.gdshader"
const LUZ_ENERGIA := 3.2
const LUZ_ALCANCE := 4.5
const LUZ_COLOR := Color(1.0, 0.45, 0.14)

var _capa: CanvasLayer
var _rect: ColorRect
var _mat: ShaderMaterial
var _luz: OmniLight3D
var _calor := 0.0
var _plasma := 0.0
var _visible := false
var _t := 0.0


func _ready() -> void:
	_mat = ShaderMaterial.new()
	_mat.shader = load(RUTA_SHADER)
	_capa = CanvasLayer.new()
	_capa.name = "CalorCabina"
	_capa.layer = CAPA
	add_child(_capa)
	_rect = ColorRect.new()
	_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rect.material = _mat
	_rect.visible = false
	_capa.add_child(_rect)

	_luz = OmniLight3D.new()
	_luz.name = "LuzPlasma"
	_luz.top_level = true
	_luz.light_color = LUZ_COLOR
	_luz.omni_range = LUZ_ALCANCE
	_luz.omni_attenuation = 1.4
	_luz.shadow_enabled = false
	_luz.visible = false
	add_child(_luz)


func pon(calor: float, plasma: float, en_cabina: bool) -> void:
	_calor = clampf(calor, 0.0, 1.0)
	_plasma = clampf(plasma, 0.0, 1.0)
	_visible = en_cabina


func _process(delta: float) -> void:
	_t += delta
	var hay := _visible and (_calor > 0.01 or _plasma > 0.01)
	_rect.visible = hay
	var cam := get_viewport().get_camera_3d() if hay else null
	_luz.visible = hay and cam != null
	if not hay:
		return
	# Parpadeo del fuego: tres senos que no se repiten juntos y un golpe de
	# vez en cuando, mas fuerte cuanto mas plasma.
	var parpadeo := 0.72 + 0.14 * sin(_t * 23.0) + 0.09 * sin(_t * 37.7 + 1.3) + 0.05 * sin(_t * 61.1 + 2.2)
	parpadeo += 0.25 * maxf(0.0, sin(_t * 5.3) * sin(_t * 8.9 + 0.7)) * _plasma
	_mat.set_shader_parameter("calor", _calor)
	_mat.set_shader_parameter("plasma", _plasma)
	_mat.set_shader_parameter("parpadeo", parpadeo)
	if cam != null:
		# Delante y algo por encima de los ojos: por ahi entra el fuego,
		# a traves de la cupula, y cae sobre el tablero.
		_luz.global_position = cam.global_position - cam.global_basis.z * 1.3 + cam.global_basis.y * 0.35
		_luz.light_energy = LUZ_ENERGIA * (_plasma * parpadeo + _calor * 0.25)
