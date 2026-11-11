extends Node

# ============================================================
#  INSTRUMENTOS QUE SE OYEN
#
#  La aproximacion se puede volar de oido, como en un avion:
#
#    - RADIOALTIMETRO: al bajar para posarse, la voz de a bordo canta la
#      altura: «cien», «cincuenta», «cuarenta»... «cinco». «Mínimos» al
#      entrar en la columna del pasillo. Grabado en el cliente
#      (assets/sonidos/instrumentos, voz CAMPO_SPA, verificado con Whisper):
#      no puede esperar a F5.
#    - BALIZA: un pitido que se acelera al acercarse al destino (la puerta
#      del pasillo o el puesto del contrato), como las radiobalizas.
#    - SENDA: un ding-dong ascendente al entrar en la senda del pasillo,
#      descendente al salirse, y un tono grave repetido si se esta muy
#      fuera. En la columna, un ding al centrarse sobre el pozo.
#
#  Solo sentado a los mandos: es la cabina la que suena.
# ============================================================

const DIR := "res://assets/sonidos/instrumentos/"
const CANTOS := [100, 50, 40, 30, 20, 10, 5]
# Se rearma el radioaltimetro al volver a subir por encima de esto.
const REARME := 140.0
const BALIZA_DESDE := 6000.0
const SENDA_DENTRO := 25.0
const SENDA_FUERA := 55.0
const SENDA_LEJOS := 90.0

var _voz: AudioStreamPlayer
var _tono: AudioStreamPlayer
var _cantos: Dictionary = {}
var _tonos: Dictionary = {}
var _ultimo_alt := INF
var _dichos: Dictionary = {}
var _minimos_dicho := false
var _t_baliza := 0.0
var _en_senda := false
var _t_lejos := 0.0
var _centrado := false


func _ready() -> void:
	name = "InstrumentosSonoros"
	add_to_group("instrumentos")
	var idx := AudioServer.get_bus_index("Instrumentos")
	if idx == -1:
		idx = AudioServer.bus_count
		AudioServer.add_bus(idx)
		AudioServer.set_bus_name(idx, "Instrumentos")
		AudioServer.set_bus_send(idx, "Master")
		var bajo := AudioEffectLowPassFilter.new()
		bajo.cutoff_hz = 7000.0
		AudioServer.add_bus_effect(idx, bajo)
	_voz = AudioStreamPlayer.new()
	_voz.bus = "Instrumentos"
	_voz.volume_db = -1.0
	add_child(_voz)
	_tono = AudioStreamPlayer.new()
	_tono.bus = "Instrumentos"
	_tono.volume_db = -14.0
	add_child(_tono)
	for a in CANTOS:
		_cantos[a] = _carga(DIR + "radioalt_%d.wav" % a)
	_cantos["minimos"] = _carga(DIR + "minimos.wav")
	_tonos["baliza"] = _pitido([1320.0], 0.06)
	_tonos["entra"] = _pitido([880.0, 1175.0], 0.12)
	_tonos["sale"] = _pitido([1175.0, 740.0], 0.12)
	_tonos["lejos"] = _pitido([330.0], 0.18)
	_tonos["centro"] = _pitido([1568.0], 0.10)


func _carga(ruta: String) -> AudioStream:
	if ResourceLoader.exists(ruta):
		var s := load(ruta) as AudioStream
		if s:
			return s
	var bytes := FileAccess.get_file_as_bytes(ProjectSettings.globalize_path(ruta))
	return AudioStreamWAV.load_from_buffer(bytes) if not bytes.is_empty() else null


## Notas seguidas de `dur` segundos cada una, con su ataque y caida.
func _pitido(notas: Array, dur: float) -> AudioStreamWAV:
	var hz := 22050
	var n := int(dur * hz)
	var datos := PackedByteArray()
	datos.resize(n * notas.size() * 2)
	var i := 0
	for f in notas:
		for k in n:
			var t := float(k) / float(hz)
			var env := minf(1.0, t / 0.006) * exp(-t * 9.0)
			var v := sin(TAU * float(f) * t) * 0.8 + sin(TAU * float(f) * 2.0 * t) * 0.15
			datos.encode_s16(i * 2, int(clampf(v * env, -1.0, 1.0) * 30000.0))
			i += 1
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = hz
	w.data = datos
	return w


func _suena(clave: String) -> void:
	var s: AudioStream = _tonos.get(clave)
	if s:
		_tono.stream = s
		_tono.play()


func _canta(clave) -> void:
	var s: AudioStream = _cantos.get(clave)
	if s:
		_voz.stream = s
		_voz.play()


func _nave_local() -> Node3D:
	var main := get_node_or_null("/root/Main")
	var red := get_node_or_null("/root/NetworkManager")
	if main == null or red == null:
		return null
	var n = main.active_ships.get(red.local_player_id)
	return n if n != null and is_instance_valid(n) else null


func _process(delta: float) -> void:
	var nave := _nave_local()
	if nave == null or not bool(nave.get("_en_cabina")) or bool(nave.get("is_landed")):
		_ultimo_alt = INF
		_en_senda = false
		_centrado = false
		return
	var cam := get_viewport().get_camera_3d()
	var ojo: Vector3 = cam.global_position if cam else nave.global_position
	var torre := get_tree().get_first_node_in_group("torre")
	var e: Dictionary = torre.estado if torre else {}
	var pasillo := get_tree().get_first_node_in_group("pasillo")
	var guia: Dictionary = pasillo.guia(ojo) if pasillo and pasillo.has_method("guia") else {}

	_radioaltimetro(nave, bool(e.get("enZona", false)) or bool(nave.get("landing_mode")), guia)
	_baliza(delta, nave, ojo, guia)
	_senda(delta, guia)


func _radioaltimetro(nave: Node3D, aproximando: bool, guia: Dictionary) -> void:
	var alt := float(nave.get("altitude"))
	if alt > REARME:
		_dichos.clear()
	if not guia.is_empty() and str(guia["tramo"]) == "columna" and float(guia["distancia"]) < 650.0:
		if not _minimos_dicho:
			_minimos_dicho = true
			_canta("minimos")
	elif guia.is_empty() or str(guia["tramo"]) == "rampa":
		_minimos_dicho = false
	if aproximando and _ultimo_alt != INF and alt < _ultimo_alt:
		for a in CANTOS:
			if _ultimo_alt > float(a) and alt <= float(a) and not _dichos.has(a):
				_dichos[a] = true
				_canta(a)
				break
	_ultimo_alt = alt


func _baliza(delta: float, nave: Node3D, ojo: Vector3, guia: Dictionary) -> void:
	var dest := Vector3.INF
	if not guia.is_empty():
		dest = guia["puerta"]
	else:
		var mapa := get_tree().get_first_node_in_group("mapa_movil")
		var d: Dictionary = mapa.destino(ojo) if mapa else {}
		if d.has("pos"):
			dest = d["pos"]
	if dest == Vector3.INF:
		return
	var dist := ojo.distance_to(dest)
	if dist > BALIZA_DESDE:
		return
	# De un pitido cada dos segundos a cuatro por segundo.
	var k := clampf(dist / BALIZA_DESDE, 0.0, 1.0)
	var periodo := lerpf(0.25, 2.2, sqrt(k))
	_t_baliza -= delta
	if _t_baliza <= 0.0:
		_t_baliza = periodo
		# La senda manda: no pita encima de un ding.
		if not _tono.playing:
			_suena("baliza")


func _senda(delta: float, guia: Dictionary) -> void:
	if guia.is_empty():
		_en_senda = false
		_centrado = false
		return
	if str(guia["tramo"]) == "columna":
		var c := float(guia["lateral"]) < 8.0
		if c and not _centrado:
			_suena("centro")
		_centrado = c
		return
	var desvio := maxf(absf(float(guia["lateral"])), absf(float(guia["vertical"])))
	if not _en_senda and desvio < SENDA_DENTRO:
		_en_senda = true
		_suena("entra")
	elif _en_senda and desvio > SENDA_FUERA:
		_en_senda = false
		_suena("sale")
	if desvio > SENDA_LEJOS and float(guia["distancia"]) < 2500.0:
		_t_lejos -= delta
		if _t_lejos <= 0.0:
			_t_lejos = 1.5
			_suena("lejos")
