extends Node

# ============================================================
#  SONIDOS DE LA INTERFAZ
#
#  Clic al pulsar cualquier boton de los paneles, un roce muy bajo al
#  pasar el raton por encima y un aviso corto al abrirse un panel
#  (UIStyle.aparece). Antes la interfaz era muda: solo sonaban los botones
#  de la cabina (ShipAudio.clic).
#
#  Se engancha solo: mira cada nodo que entra en el arbol y, si es un
#  boton, le conecta los sonidos. Todo fabricado aqui, como el clic de la
#  cabina, sin archivos.
# ------------------------------------------------------------
#  SIN_SONIDOS_UI=1 lo apaga (para comparar).
# ============================================================

const VOLUMEN_CLIC := -13.0
const VOLUMEN_ROCE := -27.0
const VOLUMEN_ABRE := -15.0

static var _yo: Node = null

var _clic: AudioStreamPlayer
var _roce: AudioStreamPlayer
var _abre: AudioStreamPlayer
var _t_roce := 0.0


static func abre() -> void:
	if _yo != null and is_instance_valid(_yo):
		_yo._suena(_yo._abre)


func _ready() -> void:
	name = "SonidosUI"
	if OS.get_environment("SIN_SONIDOS_UI") == "1":
		return
	_yo = self
	process_mode = Node.PROCESS_MODE_ALWAYS
	_clic = _reproductor(_tono_clic(), VOLUMEN_CLIC)
	_roce = _reproductor(_tono_roce(), VOLUMEN_ROCE)
	_abre = _reproductor(_tono_abre(), VOLUMEN_ABRE)
	get_tree().node_added.connect(_al_entrar)
	for n in get_tree().root.find_children("*", "BaseButton", true, false):
		_engancha(n)


func _exit_tree() -> void:
	if _yo == self:
		_yo = null


func _reproductor(s: AudioStream, db: float) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.stream = s
	p.volume_db = db
	p.max_polyphony = 3
	add_child(p)
	return p


func _al_entrar(n: Node) -> void:
	if n is BaseButton:
		_engancha(n)


func _engancha(b: BaseButton) -> void:
	if b.has_meta("sonidos_ui"):
		return
	b.set_meta("sonidos_ui", true)
	b.pressed.connect(func(): _suena(_clic))
	b.mouse_entered.connect(func():
		if b.disabled:
			return
		# Barrer una lista con el raton no debe sonar a metralleta.
		var ahora := Time.get_ticks_msec() / 1000.0
		if ahora - _t_roce > 0.05:
			_t_roce = ahora
			_suena(_roce))


func _suena(p: AudioStreamPlayer) -> void:
	if p == null:
		return
	p.pitch_scale = randf_range(0.96, 1.04)
	p.play()


# --- Los sonidos ---

static func _wav(muestras: PackedFloat32Array, hz: int) -> AudioStreamWAV:
	var datos := PackedByteArray()
	datos.resize(muestras.size() * 2)
	for i in muestras.size():
		datos.encode_s16(i * 2, int(clampf(muestras[i], -1.0, 1.0) * 26000.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = hz
	w.stereo = false
	w.data = datos
	return w


# Un chasquido corto y agudo, mas limpio que el interruptor de la cabina.
static func _tono_clic() -> AudioStreamWAV:
	var hz := 22050
	var m := PackedFloat32Array()
	m.resize(int(hz * 0.035))
	for i in m.size():
		var t := float(i) / hz
		m[i] = (sin(TAU * 2400.0 * t) * 0.6 + sin(TAU * 4800.0 * t) * 0.15) * exp(-t * 180.0)
	return _wav(m, hz)


# Un tic casi inaudible al pasar por encima.
static func _tono_roce() -> AudioStreamWAV:
	var hz := 22050
	var m := PackedFloat32Array()
	m.resize(int(hz * 0.02))
	for i in m.size():
		var t := float(i) / hz
		m[i] = sin(TAU * 3200.0 * t) * exp(-t * 300.0) * 0.5
	return _wav(m, hz)


# Dos notas que suben (la-mi), muy cortas: "se abre algo".
static func _tono_abre() -> AudioStreamWAV:
	var hz := 22050
	var m := PackedFloat32Array()
	m.resize(int(hz * 0.13))
	for i in m.size():
		var t := float(i) / hz
		var f := 880.0 if t < 0.05 else 1318.5
		var t0 := t if t < 0.05 else t - 0.05
		var env := minf(1.0, t0 * 400.0) * exp(-t0 * 38.0)
		m[i] = (sin(TAU * f * t) * 0.5 + sin(TAU * f * 2.0 * t) * 0.12) * env
	return _wav(m, hz)
