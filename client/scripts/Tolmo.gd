extends Node3D
class_name Tolmo
## EL TOLMO (blender/tolmo*.py -> assets/fauna/tolmo/tolmo.glb + tolmo_datos.json).
##
## Solo sabe verse: qué hace y dónde está lo decide el servidor (server/tolmo_ia.js) y llega en
## s_cueva_estado a 10 Hz. Aquí se suaviza la posición y el giro, se pone la animación que toca
## desde el segundo que dice el servidor (así todos lo ven igual) y se enciende la forma correctora
## del pecho (corr_lanzar) con la curva de tolmo_datos.json: el glTF no lleva su animación.
##
## El nodo va en el suelo de la guarida, en el marco del interior de la cueva (CuevasPlaneta.gd).
## En glTF el tolmo mira a -Z: el yaw del servidor es el de su frente en +Z del marco de Blender,
## así que el nodo gira yaw + PI.

const ESCENA := preload("res://assets/fauna/tolmo/tolmo.glb")
const DATOS := "res://assets/fauna/tolmo/tolmo_datos.json"
const CICLOS := ["andar", "carga", "girar_izq", "girar_der", "reposo", "dormido"]
const VER := 400.0
const CERCA := 70.0
## Ritmo al que el nodo alcanza la posición y el giro del servidor.
const SUAVE := 8.0
## El cuerpo es sólido: cápsulas entre huesos [desde, hasta, radio, también vivo] que siguen la pose
## en cada fotograma de física. Vivo, sin los brazos: los mueve al atacar y el daño lo cuenta el
## servidor (para a `tolmo_zarpazo_m` del piloto, así que no se le echa encima). Capa 16, la que pisa
## el piloto y no la del rayo del arma (1): apuntar no cambia.
const CUERPO := [["cadera", "columna_2", 1.9, true], ["columna_2", "cuello", 2.0, true], ["cuello", "cabeza", 1.3, true],
	["cabeza", "saco", 1.2, true],
	["humero.L", "antebrazo.L", 0.85, false], ["antebrazo.L", "mano.L", 0.75, false], ["mano.L", "dedos_del.L", 0.55, false],
	["humero.R", "antebrazo.R", 0.85, false], ["antebrazo.R", "mano.R", 0.75, false], ["mano.R", "dedos_del.R", 0.55, false],
	["muslo.L", "tibia.L", 0.85, true], ["tibia.L", "pie.L", 0.65, true], ["muslo.R", "tibia.R", 0.85, true], ["tibia.R", "pie.R", 0.65, true]]
const CAPA_CUERPO := 16
## Ninguna cápsula a menos de esto del cofre: si cae encima, que se pueda abrir igual.
const LIBRE_M := 2.5

## LOS SONIDOS (tools/sonidos_tolmo.py -> assets/fauna/tolmo/sonido/*.ogg): qué suena en cada animación
## y en qué segundo [segundo, sonido, dB]; "golpe" y "suelta" son los fotogramas de tolmo_datos.json.
## Los pasos van aparte (PASOS: apoyos por ciclo) y el ronquido en bucle mientras duerme.
const SON_DIR := "res://assets/fauna/tolmo/sonido/"
const CUES := {
	"despertar": [[0.5, "despierta", 0.0]],
	"bramido": [[0.45, "bramido", 4.0], ["golpe", "golpe_suelo", 2.0]],
	"lanzar": [["suelta", "esfuerzo", 0.0, -0.15]],
	"zarpazo": [["golpe", "zarpazo", 0.0, -0.45]],
	"golpe": [[0.0, "dolor", 2.0]],
	"muerte": [[0.2, "muerte", 3.0], [6.2, "bufido", -4.0]],
}
const PASOS := {"andar": 4, "carga": 4, "girar_izq": 4, "girar_der": 4}
const SON_LEJOS := 160.0     # m: más lejos no se oye
## Bus con eco de cueva para todo lo del tolmo (y las piedras): sin eco, dentro sonaba a campo abierto.
const BUS := "Cueva"

## La muerte da contra el suelo (fotograma «golpe» de tolmo_datos.json): CuevasPlaneta levanta el polvo.
signal cae(donde: Vector3)

static var _mats := {}
static var _datos := {}

var ap: AnimationPlayer
var esqueleto: Skeleton3D
var anim := ""
var estado := "dormido"
var salud := 1.0
var _cuerpo: MeshInstance3D
var _meta_pos := Vector3.ZERO
var _meta_yaw := 0.0
var _yaw := 0.0
var _primera := true
var _mano_hueso := -1
var _t_antes := -1.0         # segundo de la animación en el fotograma anterior (para el golpe de la muerte)
var _t_son := -1.0           # lo mismo, para los sonidos de CUES
var _paso_k := -1
var _voz: AudioStreamPlayer3D
var _golpes: AudioStreamPlayer3D
var _ronca: AudioStreamPlayer3D
var _proximo_gruñido := 0.0
static var _sonidos := {}
## Lo que ha sonado (nombre, dB, dónde), para los bancos: client/tests/cueva_real.gd monta con ello la
## pista de audio del vídeo (las capturas no graban sonido). Solo se llena si alguien lo vacía.
static var registro: Array = []
static var registrar := false
var _solido: AnimatableBody3D
var _capsulas: Array = []      # [CollisionShape3D, hueso a, hueso b, radio, también vivo]
## Un punto (en el marco del padre, el interior) que el cadáver deja libre: el cofre.
var libre_l := Vector3.INF


func _ready() -> void:
	var modelo: Node3D = ESCENA.instantiate()
	add_child(modelo)
	ap = modelo.find_children("*", "AnimationPlayer", true, false)[0]
	esqueleto = modelo.find_children("*", "Skeleton3D", true, false)[0]
	for n in CICLOS:
		if ap.has_animation(n):
			ap.get_animation(n).loop_mode = Animation.LOOP_LINEAR
	# el avance de las marchas no mueve la malla: al nodo lo mueve el servidor
	ap.root_motion_track = NodePath("%s:raiz" % ap.get_node(ap.root_node).get_path_to(esqueleto))
	ap.playback_default_blend_time = 0.25
	if _mats.is_empty():
		_mats = _crea_mats()
	if _datos.is_empty():
		var j = JSON.parse_string(FileAccess.get_file_as_string(DATOS))
		_datos = j if j is Dictionary else {"acciones": {}}
	for mi in modelo.find_children("*", "MeshInstance3D", true, false):
		var m: MeshInstance3D = mi
		var nombre := String(m.name)
		m.visibility_range_end = VER
		if nombre.contains("costra"):
			m.material_override = _mats["costra"]
		elif nombre.contains("dientes"):
			m.material_override = _mats["hueso"]
			m.visibility_range_end = CERCA * 2.0
		elif nombre.contains("fosas"):
			m.material_override = _mats["fosa"]
			m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		elif nombre.contains("ojos"):
			m.material_override = _mats["ojo"]
			m.visibility_range_end = CERCA
			m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		elif nombre.contains("boca"):
			m.material_override = _mats["boca"]
			m.visibility_range_end = CERCA
			m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		else:
			# cuerpo, mandíbula y párpados: la piel con su color de vértice
			m.material_override = _mats["piel"]
			if nombre.contains("parpados"):
				m.visibility_range_end = CERCA
				m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if nombre.contains("cuerpo"):
			_cuerpo = m
	_mano_hueso = esqueleto.find_bone("mano.R")
	_monta_solido()
	_monta_sonido()
	anima("dormido")


func _crea_mats() -> Dictionary:
	# grano de la piel: ruido en triplanar (las mallas no traen UV)
	var ruido := NoiseTexture2D.new()
	ruido.width = 256
	ruido.height = 256
	ruido.seamless = true
	var fn := FastNoiseLite.new()
	fn.frequency = 0.04
	fn.fractal_octaves = 5
	ruido.noise = fn
	var rampa := Gradient.new()
	rampa.set_color(0, Color(0.62, 0.62, 0.66))
	rampa.set_color(1, Color(1.08, 1.08, 1.08))
	ruido.color_ramp = rampa
	var piel := StandardMaterial3D.new()
	piel.vertex_color_use_as_albedo = true
	piel.vertex_color_is_srgb = false
	piel.albedo_texture = ruido
	piel.uv1_triplanar = true
	piel.uv1_scale = Vector3(0.9, 0.9, 0.9)
	piel.roughness = 0.74
	piel.rim_enabled = true
	piel.rim = 0.25
	piel.rim_tint = 0.4
	# la costra: roca parda oscura; cada laja trae su tono en el color de vértice (Roca)
	var grano := NoiseTexture2D.new()
	grano.width = 256
	grano.height = 256
	grano.seamless = true
	var fn2 := FastNoiseLite.new()
	fn2.frequency = 0.09
	fn2.fractal_octaves = 4
	grano.noise = fn2
	var rampa2 := Gradient.new()
	rampa2.set_color(0, Color(0.05, 0.046, 0.042).linear_to_srgb())
	rampa2.set_color(1, Color(0.18, 0.165, 0.14).linear_to_srgb())
	grano.color_ramp = rampa2
	var costra := StandardMaterial3D.new()
	costra.vertex_color_use_as_albedo = true
	costra.vertex_color_is_srgb = false
	costra.albedo_texture = grano
	costra.uv1_triplanar = true
	costra.uv1_scale = Vector3(1.4, 1.4, 1.4)
	costra.roughness = 0.93
	var hueso := StandardMaterial3D.new()
	hueso.albedo_color = Color(0.42, 0.37, 0.28).linear_to_srgb()
	hueso.roughness = 0.45
	var fosa := StandardMaterial3D.new()
	fosa.albedo_color = Color(0.05, 0.12, 0.1).linear_to_srgb()
	fosa.emission_enabled = true
	fosa.emission = Color(0.3, 0.9, 0.7)
	fosa.emission_energy_multiplier = 2.2
	var ojo := StandardMaterial3D.new()
	ojo.albedo_color = Color(0.01, 0.01, 0.012)
	ojo.roughness = 0.05
	var boca := StandardMaterial3D.new()
	boca.albedo_color = Color(0.05, 0.01, 0.012).linear_to_srgb()
	boca.roughness = 0.4
	boca.cull_mode = BaseMaterial3D.CULL_DISABLED
	return {"piel": piel, "costra": costra, "hueso": hueso, "fosa": fosa, "ojo": ojo, "boca": boca}


## Pone una animación desde el segundo `desde` (el que dice el servidor), si no es la que ya va.
func anima(nombre: String, desde := 0.0) -> void:
	if not ap.has_animation(nombre):
		return
	if nombre != anim:
		anim = nombre
		_t_antes = -1.0
		_t_son = desde - 0.001 if desde > 0.05 else -0.001
		_paso_k = -1
		ap.play(nombre)
		var largo := ap.get_animation(nombre).length
		var t := fmod(desde, largo) if nombre in CICLOS else minf(desde, largo)
		if t > 0.05:
			ap.seek(t, true)


## El estado que manda el servidor (s_cueva_estado.tolmo), en el marco del interior.
func pon_estado(d: Dictionary) -> void:
	_meta_pos = Vector3(float(d.get("x", 0)), float(d.get("y", 0)), float(d.get("z", 0)))
	_meta_yaw = float(d.get("yaw", 0.0))
	estado = str(d.get("estado", "dormido"))
	salud = float(d.get("salud", 1)) / maxf(1.0, float(d.get("max", 1)))
	# "salta": en el sitio de golpe, sin suavizar (un corte del trailer: DirectorModo, guion)
	if _primera or bool(d.get("salta", false)):
		_primera = false
		position = _meta_pos
		_yaw = _meta_yaw
	anima(str(d.get("anim", "dormido")), float(d.get("t", 0.0)))


## Dónde está la mano de la piedra (mundo).
func mano_global() -> Vector3:
	if _mano_hueso < 0:
		return global_position + global_basis.y * 7.0
	return esqueleto.global_transform * esqueleto.get_bone_global_pose(_mano_hueso).origin


## El centro del cuerpo (mundo), para la vida flotante y los avisos.
func pecho_global() -> Vector3:
	return to_global(Vector3(0, 5.0, 0))


func _process(delta: float) -> void:
	var k := 1.0 - exp(-SUAVE * delta)
	position = position.lerp(_meta_pos, k)
	_yaw = lerp_angle(_yaw, _meta_yaw, k)
	basis = Basis(Vector3.UP, _yaw + PI)
	_mira_golpe()
	_suena(delta)
	# la forma correctora del pecho, con su curva (solo la lleva lanzar)
	if _cuerpo and _cuerpo.mesh and _cuerpo.mesh.get_blend_shape_count() > 0:
		var v := 0.0
		var acc: Dictionary = _datos.get("acciones", {}).get(anim, {})
		var curva: Array = acc.get("corr_lanzar", [])
		if not curva.is_empty() and ap.is_playing():
			var f := clampi(int(round(ap.current_animation_position * float(_datos.get("fps", 30)))), 0, curva.size() - 1)
			v = float(curva[f])
		_cuerpo.set_blend_shape_value(0, v)



func _monta_solido() -> void:
	_solido = AnimatableBody3D.new()
	_solido.name = "Cuerpo"
	_solido.sync_to_physics = false
	_solido.collision_layer = CAPA_CUERPO
	_solido.collision_mask = 0
	add_child(_solido)
	for t in CUERPO:
		var a := esqueleto.find_bone(t[0])
		var b := esqueleto.find_bone(t[1])
		if a < 0 or b < 0:
			continue
		var forma := CapsuleShape3D.new()
		forma.radius = float(t[2])
		var cs := CollisionShape3D.new()
		cs.shape = forma
		cs.disabled = true
		_solido.add_child(cs)
		_capsulas.append([cs, a, b, float(t[2]), bool(t[3])])


## Cada fotograma de física, las cápsulas a la pose; sin los brazos si está vivo, y ninguna a menos de
## LIBRE_M del cofre (si cae encima, que se pueda abrir igual).
func _physics_process(_delta: float) -> void:
	if _solido == null:
		return
	var vivo := estado != "muerto"
	var libre: Vector3 = get_parent().to_global(libre_l) if libre_l != Vector3.INF and get_parent() is Node3D else Vector3.INF
	var a_local := _solido.global_transform.affine_inverse()
	for c in _capsulas:
		var cs: CollisionShape3D = c[0]
		var r: float = c[3]
		var pa := esqueleto.global_transform * esqueleto.get_bone_global_pose(c[1]).origin
		var pb := esqueleto.global_transform * esqueleto.get_bone_global_pose(c[2]).origin
		var eje := pb - pa
		var fuera: bool = (vivo and not c[4]) or eje.length() < 0.05
		if not fuera and libre != Vector3.INF:
			fuera = Geometry3D.get_closest_point_to_segment(libre, pa, pb).distance_to(libre) < LIBRE_M + r
		if cs.disabled != fuera:
			cs.disabled = fuera
		if fuera:
			continue
		(cs.shape as CapsuleShape3D).height = eje.length() + 2.0 * r
		var y := eje.normalized()
		var x := y.cross(Vector3.UP if absf(y.y) < 0.95 else Vector3.RIGHT).normalized()
		cs.transform = a_local * Transform3D(Basis(x, y, x.cross(y)), (pa + pb) * 0.5)


## Al pasar por el golpe de la muerte (no si se llega con él ya pasado: el que entra después lo ve tirado).
func _mira_golpe() -> void:
	if anim != "muerte" or not ap.is_playing():
		_t_antes = -1.0
		return
	var t := ap.current_animation_position
	var acc: Dictionary = _datos.get("acciones", {}).get("muerte", {})
	var g := float(acc.get("golpe", -1)) / float(_datos.get("fps", 30))
	if g > 0.0 and _t_antes >= 0.0 and _t_antes < g and t >= g:
		var c := esqueleto.find_bone("columna_2")
		var p := esqueleto.global_transform * esqueleto.get_bone_global_pose(c).origin if c >= 0 else global_position
		cae.emit(p - global_basis.y.normalized() * global_basis.y.normalized().dot(p - global_position))
	_t_antes = t



# ------------------------------------------------------------ sonido

static func bus_cueva() -> String:
	if AudioServer.get_bus_index(BUS) < 0:
		var idx := AudioServer.bus_count
		AudioServer.add_bus(idx)
		AudioServer.set_bus_name(idx, BUS)
		var eco := AudioEffectReverb.new()
		eco.room_size = 0.85
		eco.damping = 0.45
		eco.spread = 0.8
		eco.wet = 0.32
		eco.dry = 0.9
		AudioServer.add_bus_effect(idx, eco)
		AudioServer.set_bus_send(idx, "Master")
	return BUS


static func sonido(nombre: String) -> AudioStream:
	if not _sonidos.has(nombre):
		var ruta := SON_DIR + nombre + ".ogg"
		_sonidos[nombre] = load(ruta) if ResourceLoader.exists(ruta) else null
	return _sonidos[nombre]


func _altavoz(alto: float) -> AudioStreamPlayer3D:
	var a := AudioStreamPlayer3D.new()
	a.position = Vector3(0, alto, 0)
	a.bus = bus_cueva()
	a.unit_size = 14.0
	a.max_distance = SON_LEJOS
	a.attenuation_filter_cutoff_hz = 6000.0
	add_child(a)
	return a


func _monta_sonido() -> void:
	_voz = _altavoz(6.0)
	_golpes = _altavoz(0.5)
	_ronca = _altavoz(3.0)
	var r = sonido("ronquido")
	if r is AudioStreamOggVorbis:
		r = r.duplicate()
		r.loop = true
		_ronca.stream = r
	_ronca.volume_db = -4.0


## Lo que suena ahora: las marcas de CUES que el segundo de la animación acaba de pasar, los pasos, el
## ronquido mientras duerme y algún gruñido en alerta.
func _suena(delta: float) -> void:
	if _voz == null:
		return
	var dormido := anim == "dormido"
	if dormido != _ronca.playing and _ronca.stream:
		if dormido:
			_ronca.play(randf() * 4.0)
		else:
			_ronca.stop()
	if not ap.is_playing():
		return
	var t := ap.current_animation_position
	var largo := ap.current_animation_length
	var acc: Dictionary = _datos.get("acciones", {}).get(anim, {})
	var fps := float(_datos.get("fps", 30))
	if _t_son >= 0.0 or t < 0.2:
		for c in CUES.get(anim, []):
			var en: float = float(acc.get(c[0], -1)) / fps if c[0] is String else float(c[0])
			if en < 0.0:
				continue
			en += float(c[3]) if c.size() > 3 else 0.0
			if _t_son < en and t >= en:
				_toca(_voz if c[1] != "golpe_suelo" else _golpes, str(c[1]), float(c[2]))
	_t_son = t
	if PASOS.has(anim):
		var k := int(t / largo * PASOS[anim])
		if k != _paso_k:
			if _paso_k >= 0:
				_toca(_golpes, "paso_%d" % (1 + randi() % 4), 2.0 if anim == "carga" else -3.0, randf_range(0.9, 1.1))
			_paso_k = k
	if anim == "reposo":
		_proximo_gruñido -= delta
		if _proximo_gruñido <= 0.0:
			_proximo_gruñido = randf_range(5.0, 10.0)
			_toca(_voz, "grunido", -4.0, randf_range(0.92, 1.05))


func _toca(a: AudioStreamPlayer3D, nombre: String, db: float, tono := 1.0) -> void:
	var st := sonido(nombre)
	if st == null:
		return
	a.stream = st
	a.volume_db = db
	a.pitch_scale = tono
	a.play()
	if registrar:
		registro.append({"n": nombre, "db": db, "p": a.global_position, "tono": tono})


## Un sonido suelto en un punto del mundo (la piedra que revienta, el cuerpo al caer).
static func suelta_sonido(padre: Node, donde: Vector3, nombre: String, db := 0.0) -> void:
	var st := sonido(nombre)
	if st == null or padre == null:
		return
	var a := AudioStreamPlayer3D.new()
	a.stream = st
	a.bus = bus_cueva()
	a.unit_size = 12.0
	a.max_distance = SON_LEJOS
	a.volume_db = db
	a.pitch_scale = randf_range(0.9, 1.1)
	padre.add_child(a)
	a.global_position = donde
	a.play()
	a.finished.connect(a.queue_free)
	if registrar:
		registro.append({"n": nombre, "db": db, "p": donde, "tono": a.pitch_scale})
