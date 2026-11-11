extends AudioStreamPlayer

# ============================================================
#  LA REFINERIA, OIDA DESDE LEJOS
#
#  Mientras la refineria de a bordo trabaja, se oye en toda la nave, pero
#  amortiguada: un rumor grave con los golpes de la prensa, por un bus con
#  paso bajo. Sentado a los mandos se oye asi siempre; a pie dentro de la
#  nave, solo lejos de la maquina (cerca ya suena ella, en 3D:
#  RefineriaNave.gd). Fuera de la nave, nada.
#
#  Lo monta MainManager; lee lo mismo que la maquina,
#  NetworkManager.refineria_estado().
# ============================================================

const BUS := "RefineriaLejos"
const MEZCLA := 11025.0
const PERIODO_GOLPE := 0.8
# A pie, por debajo de esta distancia a la maquina suena la de verdad.
const CERCA := 9.0
const VOLUMEN_DB := -17.0

var main: Node = null
var _gen: AudioStreamGeneratorPlayback = null
var _fase := 0.0
var _golpe := 9.0
var _lp := 0.0
var _vol := 0.0
var _t_golpe := 0.0


func _ready() -> void:
	name = "RefineriaRumor"
	if AudioServer.get_bus_index(BUS) < 0:
		AudioServer.add_bus()
		var i := AudioServer.bus_count - 1
		AudioServer.set_bus_name(i, BUS)
		AudioServer.set_bus_send(i, "Master")
		var lp := AudioEffectLowPassFilter.new()
		lp.cutoff_hz = 380.0
		lp.resonance = 0.6
		AudioServer.add_bus_effect(i, lp)
	bus = BUS
	var g := AudioStreamGenerator.new()
	g.mix_rate = MEZCLA
	g.buffer_length = 0.15
	stream = g
	volume_db = -80.0


# Cuanto se oye: 0 nada, 1 lo de dentro de la nave lejos de la maquina.
func _cuanto() -> float:
	if main == null or not is_instance_valid(main):
		return 0.0
	var st := NetworkManager.refineria_estado()
	var cola := int(st.get("cola", 0))
	var activa := (cola > 0 and not bool(st.get("esperando", false))) or bool(st.get("recalentada", false))
	if not activa:
		return 0.0
	var hangar = main.get("current_hangar_node")
	var estacion = main.get("estacion_sesion")
	var pie = main.get("modo_a_pie")
	if hangar == null:
		# Sin hangar: o a los mandos, o a pie fuera, o en una estacion.
		if estacion != null or (pie != null and pie.a_pie()):
			return 0.0
		return 1.0
	if not bool(hangar.get("_dentro_de_nave")):
		return 0.0
	var bod = hangar.get("_bodega")
	var maquina = bod.get("refineria") if bod != null and is_instance_valid(bod) else null
	var cam := get_viewport().get_camera_3d()
	if maquina == null or cam == null:
		return 1.0
	var raiz = (maquina as Node).get("_raiz")
	if raiz == null or not is_instance_valid(raiz):
		return 1.0
	var d := cam.global_position.distance_to((raiz as Node3D).global_position + (raiz as Node3D).global_basis * Vector3(1.7, 1.0, 2.2))
	return clampf((d - CERCA) / 6.0, 0.0, 1.0)


func _process(delta: float) -> void:
	var quiere := _cuanto()
	_vol = move_toward(_vol, quiere, delta * 1.5)
	if _vol <= 0.001:
		if playing:
			stop()
			_gen = null
		return
	volume_db = Ajustes.f("refineria_rumor_db", VOLUMEN_DB) + linear_to_db(maxf(_vol, 0.001))
	if not playing:
		play()
		_gen = get_stream_playback() as AudioStreamGeneratorPlayback
	var st := NetworkManager.refineria_estado()
	var total := maxf(0.1, float(st.get("total", 12.0)))
	var p := 1.0 - float(st.get("restante", 0.0)) / total
	var tritura := p < 0.45 and int(st.get("cola", 0)) > 0 and not bool(st.get("recalentada", false))
	if tritura:
		_t_golpe += delta
		if _t_golpe >= PERIODO_GOLPE:
			_t_golpe -= PERIODO_GOLPE
			_golpe = 0.0
	if _gen == null:
		return
	var paso := 1.0 / MEZCLA
	for i in _gen.get_frames_available():
		_fase += paso
		_golpe += paso
		var r := randf() * 2.0 - 1.0
		_lp += (r - _lp) * 0.05
		var v := 0.3 * sin(TAU * 48.0 * _fase) + 0.15 * sin(TAU * 96.0 * _fase) + 0.8 * _lp
		if _golpe < 0.5:
			v += exp(-_golpe * 8.0) * 0.9 * sin(TAU * 34.0 * _golpe)
		_gen.push_frame(Vector2(v, v) * 0.5)


# Para los bancos.
func se_oye() -> bool:
	return playing and _vol > 0.05
