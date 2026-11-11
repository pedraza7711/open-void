extends Node3D
class_name Estelero
## UN ESTELERO (blender/estelero*.py -> assets/fauna/estelero/estelero.glb).
##
## Ave de 4,6 m de envergadura que se arrima a las naves para ir en el rebufo de su estela. Solo sabe
## verse y animarse: por dónde vuela lo decide EsteleroBandada.gd. Las animaciones van en el sitio
## (la raíz no se mueve) y traen ya simulados los muelles de las cintas, las raquetas y las puntas de
## las alas.
##
## El modelo mira a -Z (en Blender, +Y). LOD: las plumas del cuerpo en dos versiones más ninguna de
## lejos (la piel ya va pintada); ojos, párpados, pico y patas solo de cerca.

const ESCENA := preload("res://assets/fauna/estelero/estelero.glb")
const PLUMAS := preload("res://assets/fauna/estelero/estelero_plumas.png")
const ALA := preload("res://assets/fauna/estelero/estelero_ala.png")
const CICLOS := ["batir", "aletazo", "planear", "a_la_par_der", "a_la_par_izq", "viraje_der",
	"viraje_izq", "picado"]
const LOD_PLUMAS := [30.0, 90.0]
const CERCA := 70.0
const VER := 1500.0
const OJO := Color(0.12, 0.045, 0.006)

static var _mats := {}      # tinte -> materiales

var ap: AnimationPlayer
var anim := ""
var _modelo: Node3D


func _ready() -> void:
	_modelo = ESCENA.instantiate()
	add_child(_modelo)
	ap = _modelo.find_children("*", "AnimationPlayer", true, false)[0]
	for n in CICLOS:
		if ap.has_animation(n):
			ap.get_animation(n).loop_mode = Animation.LOOP_LINEAR
	ap.playback_default_blend_time = 0.4
	for mi in _modelo.find_children("*", "MeshInstance3D", true, false):
		var m: MeshInstance3D = mi
		var nombre := String(m.name)
		m.visibility_range_end = VER
		if nombre.begins_with("estelero_plumas_lod"):
			var k := int(nombre.right(1))
			m.visibility_range_begin = 0.0 if k == 0 else LOD_PLUMAS[0]
			m.visibility_range_end = LOD_PLUMAS[k]
			m.visibility_range_begin_margin = 3.0 if k > 0 else 0.0
			m.visibility_range_end_margin = 3.0
			m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			m.lod_bias = 128.0       # decimar las tarjetas las rompe
		elif nombre.contains("ojo") or nombre.contains("parpado") or nombre.contains("pico") \
				or nombre.contains("mandibula") or nombre.contains("patas"):
			m.visibility_range_end = CERCA
			m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		elif nombre.contains("remeras") or nombre.contains("cola"):
			m.lod_bias = 128.0
	pon_plumaje(Color(1, 1, 1))
	anima("planear")


## Tiñe el plumaje: blanco = el pardo y crema de serie. La bandada lo elige por la comarca.
func pon_plumaje(tinte: Color) -> void:
	var clave := tinte.to_html(false)
	if not _mats.has(clave):
		_mats[clave] = _crea_mats(tinte)
	var M: Dictionary = _mats[clave]
	for mi in _modelo.find_children("*", "MeshInstance3D", true, false):
		var m: MeshInstance3D = mi
		var nombre := String(m.name)
		if nombre.begins_with("estelero_plumas") or nombre.contains("remeras") or nombre.contains("cola"):
			m.material_override = M["plumas"]
		elif nombre.contains("alas"):
			m.material_override = M["ala"]
		elif nombre == "estelero_cuerpo" or nombre.contains("parpado"):
			m.material_override = M["piel"]
		elif nombre.contains("pico") or nombre.contains("mandibula") or nombre.contains("patas"):
			m.material_override = M["pico"]
		elif nombre.contains("ojo"):
			m.material_override = M["ojo"]


func _crea_mats(tinte: Color) -> Dictionary:
	# los colores vienen en el color de vértice, en lineal, como en Blender
	var plumas := StandardMaterial3D.new()
	plumas.albedo_texture = PLUMAS
	plumas.albedo_color = tinte
	plumas.vertex_color_use_as_albedo = true
	plumas.vertex_color_is_srgb = false
	plumas.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	plumas.alpha_scissor_threshold = 0.45
	plumas.alpha_antialiasing_mode = BaseMaterial3D.ALPHA_ANTIALIASING_ALPHA_TO_COVERAGE
	plumas.cull_mode = BaseMaterial3D.CULL_DISABLED
	plumas.roughness = 0.75
	plumas.rim_enabled = true
	plumas.rim = 0.25
	plumas.rim_tint = 0.5
	var ala := StandardMaterial3D.new()
	ala.albedo_texture = ALA
	ala.albedo_color = tinte
	ala.vertex_color_use_as_albedo = true
	ala.vertex_color_is_srgb = false
	ala.roughness = 0.7
	ala.cull_mode = BaseMaterial3D.CULL_DISABLED
	var piel := StandardMaterial3D.new()
	piel.vertex_color_use_as_albedo = true
	piel.vertex_color_is_srgb = false
	piel.albedo_color = Color(lerpf(1.0, tinte.r, 0.7), lerpf(1.0, tinte.g, 0.7), lerpf(1.0, tinte.b, 0.7))
	piel.roughness = 0.8
	var pico := StandardMaterial3D.new()
	pico.vertex_color_use_as_albedo = true
	pico.vertex_color_is_srgb = false
	pico.roughness = 0.35
	pico.clearcoat_enabled = true
	pico.clearcoat = 0.3
	var ojo := StandardMaterial3D.new()
	ojo.albedo_color = OJO.linear_to_srgb()
	ojo.roughness = 0.05
	return {"plumas": plumas, "ala": ala, "piel": piel, "pico": pico, "ojo": ojo}


## Pone una animación si no es la que ya va.
func anima(nombre: String, mezcla := -1.0, ritmo := 1.0) -> void:
	if nombre != anim:
		anim = nombre
		ap.play(nombre, mezcla, ritmo)
	else:
		ap.speed_scale = ritmo


## Tiempo que le queda a la toma suelta que suena (0 si es un ciclo o ya acabó).
func queda() -> float:
	if anim == "" or anim in CICLOS or not ap.is_playing():
		return 0.0
	return ap.get_animation(anim).length - ap.current_animation_position
