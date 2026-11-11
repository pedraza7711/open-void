extends Node3D

# ============================================================
#  ALTAVOZ DE LA RADIO
#
#  Un altavoz colgado en el mundo -la bahia de un hangar de ciudad, la
#  galeria del subte- que emite la radio del mundo (Radio.gd) con sonido
#  posicional: se oye al acercarse, se pierde al alejarse, y suena lo mismo
#  y en el mismo punto que la radio de la nave de cualquier otro piloto.
#
#  Solo con el piloto A PIE. Con la nave posada en el hangar, dentro ya
#  suena la radio de a bordo, y dos copias de la misma emision con medio
#  segundo de diferencia se oyen como un eco.
#
#  No se reproduce nada mientras nadie esta cerca: fuera de ALCANCE el
#  reproductor esta parado, no a volumen cero.
# ============================================================

## A que distancia deja de oirse, en unidades LOCALES: el hangar y la
## galeria estan escalados, pero dentro una persona mide 1,8, y el altavoz
## se mide con la misma vara que ella.
@export var alcance := 25.0
## Tamaño de la caja, tambien en unidades locales.
@export var tam := 0.7
## Si lleva un pie hasta el suelo (y = 0 local) en vez de ir colgado.
@export var con_pie := false

const REVISA := 0.4
# Si el altavoz se desvia de la emision mas que esto, se recoloca.
const DESFASE_MAX := 0.8

var _jugador: AudioStreamPlayer3D
var _radio: Node = null
var _t := 0.0
var _seg_id := ""
var _alcance_mundo := 25.0


func _ready() -> void:
	# absf: el hangar cuelga de una base espejada (zurda) y la escala sale negativa.
	_alcance_mundo = alcance * absf(global_transform.basis.get_scale().x)
	_jugador = AudioStreamPlayer3D.new()
	_jugador.bus = "Radio"
	_jugador.max_distance = _alcance_mundo
	_jugador.unit_size = _alcance_mundo * 0.22
	_jugador.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
	_jugador.panning_strength = 0.8
	add_child(_jugador)
	_caja()


## Una caja oscura con rejilla: que se vea de donde sale el sonido.
func _caja() -> void:
	var k := 1.0
	var cuerpo := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(tam, tam * 1.4, tam * 0.6) * k
	cuerpo.mesh = bm
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.09, 0.1, 0.12)
	mat.roughness = 0.7
	cuerpo.material_override = mat
	add_child(cuerpo)
	var rejilla := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = tam * 0.34 * k
	cm.bottom_radius = tam * 0.34 * k
	cm.height = tam * 0.05 * k
	rejilla.mesh = cm
	rejilla.rotation.x = PI * 0.5
	rejilla.position = Vector3(0, -tam * 0.15 * k, tam * 0.31 * k)
	var mr := StandardMaterial3D.new()
	mr.albedo_color = Color(0.2, 0.22, 0.25)
	mr.metallic = 0.6
	rejilla.material_override = mr
	add_child(rejilla)
	var luz := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = tam * 0.04 * k
	sm.height = tam * 0.08 * k
	luz.mesh = sm
	luz.position = Vector3(0, tam * 0.5 * k, tam * 0.31 * k)
	var ml := StandardMaterial3D.new()
	ml.albedo_color = Color(0.4, 1.0, 0.5)
	ml.emission_enabled = true
	ml.emission = Color(0.4, 1.0, 0.5)
	ml.emission_energy_multiplier = 2.5
	luz.material_override = ml
	add_child(luz)
	if con_pie and position.y > tam:
		var pie := MeshInstance3D.new()
		var pm := CylinderMesh.new()
		pm.top_radius = tam * 0.06
		pm.bottom_radius = tam * 0.1
		pm.height = position.y - tam * 0.7
		pie.mesh = pm
		pie.position = Vector3(0, -tam * 0.7 - pm.height * 0.5, 0)
		pie.material_override = mat
		add_child(pie)


func _process(delta: float) -> void:
	_t += delta
	if _t < REVISA:
		return
	_t = 0.0
	if _radio == null or not is_instance_valid(_radio):
		_radio = get_tree().get_first_node_in_group("radio")
		if _radio == null:
			return
	var cam := get_viewport().get_camera_3d()
	var cerca: bool = cam != null and cam.global_position.distance_to(global_position) < _alcance_mundo \
		and not _radio.en_nave
	_radio.marca_altavoz(self, cerca)
	var stream: AudioStream = _radio.stream_actual()
	var seg: Dictionary = _radio.segmento()
	if not cerca or stream == null or seg.is_empty():
		if _jugador.playing:
			_jugador.stop()
		_seg_id = ""
		return
	var pos: float = _radio.posicion()
	if pos >= float(seg.get("duracion", 0)) / 1000.0 - 0.1:
		return
	var id := str(seg.get("id", ""))
	if id != _seg_id or not _jugador.playing:
		_jugador.stream = stream
		_jugador.play(pos)
		_seg_id = id
	elif absf(_jugador.get_playback_position() - pos) > DESFASE_MAX:
		_jugador.seek(pos)


func _exit_tree() -> void:
	if _radio != null and is_instance_valid(_radio):
		_radio.marca_altavoz(self, false)
