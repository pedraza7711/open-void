extends Node3D
class_name Cavador
## UN CAVADOR DE DUNAS (blender/cavador*.py -> assets/fauna/cavador/cavador.glb).
##
## Solo sabe verse y moverse: dónde está y qué hace lo decide CavadoresPlaneta.gd. El nodo va a ras
## de la arena (z=0 de las animaciones es la superficie): enterrado, las animaciones ya lo llevan a
## su hondura y solo asoman los dientes de la quilla y los snorkels.
##
## Root motion: salir, zambullirse y reptar avanzan por un camino quieto (el cuerpo desliza por él y
## el agujero no se mueve). Ese avance se saca del hueso "raiz" y lo aplica quien gobierna con
## `avance()`. Nadar va en el sitio: el nodo lo mueve la manada a la velocidad que diga VEL_NADO.
##
## Polvo: un chorro en cada agujero al salir y al zambullirse, y un reguero sobre el lomo al nadar.

const ESCENA := preload("res://assets/fauna/cavador/cavador.glb")
const CICLOS := ["nadar", "nadar_rapido", "acechar", "reptar", "alzado"]
## Velocidad (m/s) para la que está hecho cada ciclo de nado o reptar.
const VEL_NADO := {"nadar": 3.0, "nadar_rapido": 7.0, "reptar": 2.0}
## Agujeros de la brecha (blender/cavador_anim.agujeros), en el marco del nodo al EMPEZAR la toma.
const HOYO_SALIR := Vector3(0, 0, -5.11)
const HOYO_ZAMBULLIR := Vector3(0, 0, -5.39)
## Dónde golpea la pala en "golpe" (marco del nodo) y en qué segundo.
const PUNTO_GOLPE := Vector3(0, 1.2, -4.6)
const T_GOLPE := 0.62
const VER := 450.0
const CERCA := 60.0

static var _mats := {}

var ap: AnimationPlayer
var esqueleto: Skeleton3D
var anim := ""
## Lo que hace (lo pone CavadoresPlaneta; lo lee el radar del speeder).
var estado := "acecha"
## Guarda los cristales de un yacimiento (nido de yacimiento).
var guarda := false
var _modelo: Node3D
var _polvo_hoyo: CPUParticles3D
var _polvo_lomo: CPUParticles3D
var _hoyo_t := 0.0


func _ready() -> void:
	_modelo = ESCENA.instantiate()
	add_child(_modelo)
	ap = _modelo.find_children("*", "AnimationPlayer", true, false)[0]
	esqueleto = _modelo.find_children("*", "Skeleton3D", true, false)[0]
	for n in CICLOS:
		if ap.has_animation(n):
			ap.get_animation(n).loop_mode = Animation.LOOP_LINEAR
	ap.root_motion_track = NodePath("%s:raiz" % ap.get_node(ap.root_node).get_path_to(esqueleto))
	ap.playback_default_blend_time = 0.3
	if _mats.is_empty():
		_mats = _crea_mats()
	for mi in _modelo.find_children("*", "MeshInstance3D", true, false):
		var m: MeshInstance3D = mi
		var nombre := String(m.name)
		m.visibility_range_end = VER
		if nombre.contains("placa") or nombre.contains("pala") or nombre.contains("snorkel") or nombre.contains("timon"):
			m.material_override = _mats["placa"]
		elif nombre.contains("ojo"):
			m.material_override = _mats["ojo"]
			m.visibility_range_end = CERCA
			m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		elif nombre.contains("boca"):
			m.material_override = _mats["boca"]
			m.visibility_range_end = CERCA
			m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		elif nombre.contains("flecos") or nombre.contains("peines") or nombre.contains("parpado"):
			m.material_override = _mats["flecos"] if nombre.contains("flecos") else _mats["piel"]
			m.visibility_range_end = CERCA
			m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		else:
			m.material_override = _mats["piel"]
	_polvo_hoyo = _crea_polvo(70, 1.6, 2.2)
	_polvo_hoyo.top_level = true     # el agujero no se mueve aunque el nodo avance
	_polvo_lomo = _crea_polvo(40, 1.1, 0.9)
	_polvo_lomo.position = Vector3(0, 0.15, 1.5)
	anima("acechar")


func _crea_mats() -> Dictionary:
	# grano de la piel y de la quitina: ruido en triplanar (las mallas no traen UV)
	var ruido := NoiseTexture2D.new()
	ruido.width = 256
	ruido.height = 256
	ruido.seamless = true
	var fn := FastNoiseLite.new()
	fn.frequency = 0.05
	fn.fractal_octaves = 4
	ruido.noise = fn
	var rampa := Gradient.new()
	rampa.set_color(0, Color(0.68, 0.68, 0.68))
	rampa.set_color(1, Color(1, 1, 1))
	ruido.color_ramp = rampa
	var piel := StandardMaterial3D.new()
	piel.vertex_color_use_as_albedo = true
	piel.vertex_color_is_srgb = false
	piel.albedo_texture = ruido
	piel.uv1_triplanar = true
	piel.uv1_scale = Vector3(3, 3, 3)
	piel.roughness = 0.82
	var placa := piel.duplicate() as StandardMaterial3D
	placa.uv1_scale = Vector3(1.6, 1.6, 1.6)
	placa.roughness = 0.55
	placa.clearcoat_enabled = true
	placa.clearcoat = 0.15
	placa.clearcoat_roughness = 0.5
	var ojo := StandardMaterial3D.new()
	ojo.albedo_color = Color(0.05, 0.022, 0.004).linear_to_srgb()
	ojo.roughness = 0.06
	var boca := StandardMaterial3D.new()
	boca.albedo_color = Color(0.03, 0.008, 0.006).linear_to_srgb()
	boca.roughness = 0.4
	boca.cull_mode = BaseMaterial3D.CULL_DISABLED
	var flecos := StandardMaterial3D.new()
	flecos.albedo_color = Color(0.33, 0.25, 0.17).linear_to_srgb()
	flecos.roughness = 0.7
	return {"piel": piel, "placa": placa, "ojo": ojo, "boca": boca, "flecos": flecos}


func _crea_polvo(cuantas: int, vida: float, tam: float) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.amount = cuantas
	p.lifetime = vida
	p.emitting = false
	p.local_coords = false      # el polvo se queda donde salió, no va con el bicho
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = 0.7
	p.direction = Vector3(0, 1, 0)
	p.spread = 55.0
	p.initial_velocity_min = 1.0
	p.initial_velocity_max = 3.2
	p.gravity = Vector3(0, -2.5, 0)
	p.damping_min = 1.0
	p.damping_max = 2.0
	p.scale_amount_min = tam * 0.5
	p.scale_amount_max = tam
	var curva := Curve.new()
	curva.add_point(Vector2(0, 0.35))
	curva.add_point(Vector2(0.4, 1.0))
	curva.add_point(Vector2(1, 1.25))
	p.scale_amount_curve = curva
	var color := Gradient.new()
	color.set_color(0, Color(0.72, 0.56, 0.38, 0.55))
	color.set_color(1, Color(0.72, 0.56, 0.38, 0.0))
	p.color_ramp = color
	var q := QuadMesh.new()
	q.size = Vector2(1, 1)
	var m := StandardMaterial3D.new()
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.vertex_color_use_as_albedo = true
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.albedo_texture = _mancha()
	q.material = m
	p.mesh = q
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(p)
	return p


static var _tex_mancha: Texture2D = null


static func _mancha() -> Texture2D:
	if _tex_mancha == null:
		var g := GradientTexture2D.new()
		g.fill = GradientTexture2D.FILL_RADIAL
		g.fill_from = Vector2(0.5, 0.5)
		g.fill_to = Vector2(1.0, 0.5)
		var gr := Gradient.new()
		gr.set_color(0, Color(1, 1, 1, 1))
		gr.set_color(1, Color(1, 1, 1, 0))
		g.gradient = gr
		_tex_mancha = g
	return _tex_mancha


## Pone una animación (si no es la que ya va). En los nados, `velocidad` son los m/s reales y
## ajusta el ritmo; en el resto es la velocidad de reproducción.
func anima(nombre: String, velocidad := 1.0, mezcla := -1.0) -> void:
	var ritmo := velocidad
	if VEL_NADO.has(nombre):
		ritmo = clampf(velocidad / float(VEL_NADO[nombre]), 0.5, 1.8)
	if nombre != anim:
		anim = nombre
		ap.play(nombre, mezcla, ritmo)
		match nombre:
			"salir":
				_polvo_en(HOYO_SALIR, 2.4)
			"zambullirse":
				_polvo_en(HOYO_ZAMBULLIR, 3.0)
	else:
		ap.speed_scale = ritmo
	_polvo_lomo.emitting = nombre in ["nadar", "nadar_rapido"] and visible
	# a toda prisa el reguero salta más alto
	_polvo_lomo.initial_velocity_max = 3.2 if nombre == "nadar_rapido" else 1.6


func _polvo_en(local: Vector3, dura: float) -> void:
	if not visible:
		return
	_polvo_hoyo.global_position = to_global(local)
	_polvo_hoyo.emitting = true
	_hoyo_t = dura


## Tiempo restante de la toma suelta que suena (0 si es un ciclo o ya acabó).
func queda() -> float:
	if anim == "" or anim in CICLOS or not ap.is_playing():
		return 0.0
	return ap.get_animation(anim).length - ap.current_animation_position


## Segundo de la toma que suena.
func en() -> float:
	return ap.current_animation_position if ap.is_playing() else 0.0


## Lo que la animación ha avanzado el nodo desde el último fotograma (mundo).
func avance() -> Vector3:
	return global_basis * ap.get_root_motion_position()


## Dónde golpea la pala, en el mundo.
func punto_golpe() -> Vector3:
	return to_global(PUNTO_GOLPE)


func _process(delta: float) -> void:
	if _hoyo_t > 0.0:
		_hoyo_t -= delta
		if _hoyo_t <= 0.0:
			_polvo_hoyo.emitting = false
