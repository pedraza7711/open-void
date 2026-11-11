extends Node3D
class_name Yermon
## UN YERMÓN (blender/yermon*.py -> assets/fauna/yermon/yermon.glb).
##
## Solo sabe verse y moverse: dónde está y qué hace lo decide ManadasPlaneta.gd. Las animaciones
## traen el avance en el hueso "raiz" (root motion); aquí se extrae para que no mueva la malla, y el
## nodo lo coloca la manada. Las marchas se aceleran o frenan con la velocidad real, así el pie no
## patina aunque la manada vaya un poco más lenta o más rápida que la animación.
##
## LOD: el pelo viene en tres versiones (todas las tarjetas, menos y más anchas, pocas) que se
## alternan con visibility_range; ojos, párpados y boca solo de cerca.

const ESCENA := preload("res://assets/fauna/yermon/yermon.glb")
const MECHONES := preload("res://assets/fauna/yermon/yermon_mechones.png")
const CICLOS := ["caminar", "trotar", "galope", "girar_izq", "girar_der", "reposo", "reposo_mirar",
	"pastar", "tumbado"]
## Velocidad (m/s) a la que cada marcha tiene el pie exacto.
const VEL_MARCHA := {"caminar": 1.4, "trotar": 3.0, "galope": 6.5}
## Grados por segundo de los giros en el sitio (30° por ciclo de 1,6 s).
const GIRO_SITIO := 18.75
## Distancias de LOD (m).
const LOD_PELO := [35.0, 150.0]
const VER := 2600.0
const CERCA := 90.0

# Color base del pelo en sRGB: multiplicado por la textura de mechones y el tono de cada tarjeta da
# el mismo marrón que en Blender (yermon.py: COLOR_PELO=(0.16, 0.10, 0.055) en lineal)
const PELO_BASE := Color(0.70, 0.52, 0.34)
const CUERNO := Color(0.17, 0.13, 0.085)

static var _mats := {}      # tinte -> {pelo, piel, cuerno}

var ap: AnimationPlayer
var esqueleto: Skeleton3D
var anim := ""
var _modelo: Node3D
var _paso := 0             # para animar cada pocos fotogramas de lejos
var _acumulado := 0.0


func _ready() -> void:
	_modelo = ESCENA.instantiate()
	add_child(_modelo)
	ap = _modelo.find_children("*", "AnimationPlayer", true, false)[0]
	esqueleto = _modelo.find_children("*", "Skeleton3D", true, false)[0]
	for n in CICLOS:
		if ap.has_animation(n):
			ap.get_animation(n).loop_mode = Animation.LOOP_LINEAR
	ap.root_motion_track = NodePath("%s:raiz" % ap.get_node(ap.root_node).get_path_to(esqueleto))
	ap.playback_default_blend_time = 0.35
	for mi in _modelo.find_children("*", "MeshInstance3D", true, false):
		var m: MeshInstance3D = mi
		var nombre := String(m.name)
		if nombre.begins_with("yermon_pelo_lod"):
			var k := int(nombre.right(1))
			m.visibility_range_begin = 0.0 if k == 0 else LOD_PELO[k - 1]
			m.visibility_range_end = LOD_PELO[k] if k < 2 else VER
			m.visibility_range_begin_margin = 4.0 if k > 0 else 0.0
			m.visibility_range_end_margin = 4.0 if k < 2 else 0.0
			m.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
			# el pelo no proyecta sombra: cada tarjeta sombreaba a la de debajo y el lomo se veía
			# lleno de escamas oscuras (y la del pelo medio era casi la mitad del coste de la
			# manada). La sombra en el suelo la da el cuerpo, que tiene casi la misma silueta.
			m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			# sin LOD automático: decimar las tarjetas las rompe (para eso están lod1 y lod2)
			m.lod_bias = 128.0
		elif nombre.contains("ojo") or nombre.contains("parpado") or nombre.contains("boca"):
			m.visibility_range_end = CERCA
			m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		else:
			m.visibility_range_end = VER
	pon_pelaje(Color(1, 1, 1))
	anima("reposo")


## Tiñe el pelaje: blanco = el marrón de serie. La manada lo elige por el clima donde vive.
func pon_pelaje(tinte: Color) -> void:
	var clave := tinte.to_html(false)
	if not _mats.has(clave):
		_mats[clave] = _crea_mats(tinte)
	var M: Dictionary = _mats[clave]
	for mi in _modelo.find_children("*", "MeshInstance3D", true, false):
		var m: MeshInstance3D = mi
		var nombre := String(m.name)
		if nombre.begins_with("yermon_pelo"):
			m.material_override = M["pelo"]
		elif nombre == "yermon_cuerpo" or nombre == "yermon_mandibula" or nombre.contains("parpado"):
			m.material_override = M["piel"]
		elif nombre.contains("cuerno") or nombre.contains("casco"):
			m.material_override = M["cuerno"]


func _crea_mats(tinte: Color) -> Dictionary:
	var pelo := StandardMaterial3D.new()
	# el atlas va suelto (no el que lleva dentro el glb) para importarlo con mipmaps
	pelo.albedo_texture = MECHONES
	pelo.albedo_color = Color(minf(PELO_BASE.r * tinte.r, 1.0), minf(PELO_BASE.g * tinte.g, 1.0), minf(PELO_BASE.b * tinte.b, 1.0))
	pelo.vertex_color_use_as_albedo = true
	pelo.vertex_color_is_srgb = false
	# recorte de alfa: el atlas es denso (opaco hasta ~80 % del largo), así que de lejos los mipmaps
	# conservan la cobertura y de cerca se ven las puntas deshilachadas
	pelo.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	pelo.alpha_scissor_threshold = 0.45
	pelo.alpha_antialiasing_mode = BaseMaterial3D.ALPHA_ANTIALIASING_ALPHA_TO_COVERAGE
	pelo.cull_mode = BaseMaterial3D.CULL_DISABLED
	pelo.roughness = 0.85
	# contorno que se aclara a contraluz: la pelusa del borde de un animal lanudo
	pelo.rim_enabled = true
	pelo.rim = 0.35
	pelo.rim_tint = 0.6
	var piel := StandardMaterial3D.new()
	piel.vertex_color_use_as_albedo = true
	piel.vertex_color_is_srgb = false
	# bajo el pelo, la piel lleva el mismo tinte (si no, asoma oscura en los claros)
	piel.albedo_color = Color(lerpf(1.0, tinte.r, 0.7), lerpf(1.0, tinte.g, 0.7), lerpf(1.0, tinte.b, 0.7))
	piel.roughness = 0.8
	var cuerno := StandardMaterial3D.new()
	cuerno.albedo_color = CUERNO.linear_to_srgb()
	cuerno.roughness = 0.55
	return {"pelo": pelo, "piel": piel, "cuerno": cuerno}


## Pone una animación (si no es la que ya va). En las marchas, `velocidad` son los m/s reales y
## ajusta el ritmo; en el resto es la velocidad de reproducción. `en` salta a ese segundo (para
## que dos clientes vean la misma parte de una toma larga).
func anima(nombre: String, velocidad := 1.0, mezcla := -1.0, en := -1.0) -> void:
	var ritmo := velocidad
	if VEL_MARCHA.has(nombre):
		ritmo = clampf(velocidad / float(VEL_MARCHA[nombre]), 0.55, 1.6)
	if nombre != anim:
		anim = nombre
		ap.play(nombre, mezcla, ritmo)
		if en >= 0.0:
			ap.seek(fmod(en, ap.get_animation(nombre).length), true)
	else:
		ap.speed_scale = ritmo


## Tiempo restante de la toma suelta que suena (0 si es un ciclo o ya acabó).
func queda() -> float:
	if anim == "" or anim in CICLOS or not ap.is_playing():
		return 0.0
	return ap.get_animation(anim).length - ap.current_animation_position


## De lejos se anima a saltos: cada `cada` fotogramas avanza lo acumulado.
func ritmo_lejos(cada: int) -> void:
	if cada <= 1:
		if ap.callback_mode_process != AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_IDLE:
			ap.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_IDLE
		return
	ap.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	_acumulado += get_process_delta_time()
	_paso += 1
	if _paso % cada == 0:
		ap.advance(_acumulado)
		_acumulado = 0.0
