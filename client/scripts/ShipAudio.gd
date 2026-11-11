extends Node

# ============================================================
#  SONIDO DE LA NAVE
#
#  Los propulsores y el ambiente son BUCLES GRABADOS (25/9/2026, antes
#  todo se sintetizaba): assets/musica trae los originales y
#  assets/sonido las versiones en bucle, con los 0,6 s del final
#  fundidos sobre el principio para que la vuelta no se oiga.
#
#  PROPULSORES, tres grabaciones segun donde este la nave. Suenan las
#  tres a la vez y lo que cambia es cuanto de cada una, para que pasar
#  de una a otra sea un fundido y no un corte:
#    espacio     fuera de la atmosfera. Los mp3 de espacio y atmosfera
#                eran el mismo archivo: este bucle sale del de atmosfera,
#                0,8 mas grave y con un paso-bajo a 650 Hz (en el vacio
#                el motor solo llega por el casco).
#    atmosfera   dentro, sobre tierra
#    oceano      dentro, a poca altura sobre el agua
#  Volumen y tono siguen al empuje (IFCS) o a la velocidad.
#
#  AMBIENTE, dos grabaciones:
#    atmosfera   el aire. Siempre algo dentro de la atmosfera, y mas
#                cuanto mas rapido se va (presion dinamica).
#    oceano      el mar, cuanto mas cerca del agua se vuela.
#
#  El sonido es cosa SOLO del cliente: no hay nada que replicar en el
#  servidor ni paridad que vigilar, igual que con las nubes.
#
#  Buses: los propulsores van por "Motor" (llegan por la estructura y
#  dentro de la cabina se oyen igual o mas) y el ambiente por "Viento"
#  (aire POR FUERA: en la cabina se apaga y se enturbia con un paso-bajo).
# ============================================================

const THRUSTER_ESPACIO := "res://assets/sonido/thruster_espacio_bucle.ogg"
const THRUSTER_ATMOSFERA := "res://assets/sonido/thruster_atmosfera_bucle.ogg"
const THRUSTER_OCEANO := "res://assets/sonido/thruster_oceano_bucle.ogg"
const AMBIENTE_ATMOSFERA := "res://assets/sonido/ambiente_atmosfera_bucle.ogg"
const AMBIENTE_OCEANO := "res://assets/sonido/ambiente_oceano_bucle.ogg"

const MUESTREO := 44100.0

# --- Propulsores ---
# Al ralenti se oyen poco, pero se oyen: la nave esta encendida.
const THRUSTER_VOL_RALENTI := 0.14
const THRUSTER_VOL_MAXIMO := 0.75
# El tono sube con el empuje, como el motor sintetizado de antes.
const THRUSTER_TONO_RALENTI := 0.85
const THRUSTER_TONO_MAXIMO := 1.2

# --- Ambiente ---
# Presion dinamica: va con el CUADRADO de la velocidad y con la densidad
# del aire, que aqui se aproxima por la altura dentro de la capa.
const VIENTO_VOL_MAXIMO := 0.8
# El aire se oye aunque se vaya despacio o se este posado.
const VIENTO_VOL_BASE := 0.22
const ATMOSFERA_ESPESOR := 600.0
const OCEANO_VOL_MAXIMO := 0.8

# Suavizado de los parametros. Sin esto, cada paquete del servidor mete
# un escalon audible: el sonido cambia 10 veces por segundo a saltos.
const SEGUIMIENTO := 4.0

# --- Aviso de maniobra ---
#
# El pitido de precaucion mientras el aterrizaje automatico esta en
# marcha, como el de un camion dando marcha atras. Es una SEÑAL, no un
# efecto ambiental: tiene que oirse sobre el motor y el viento sin tapar
# nada, asi que va bajo de nivel y en una frecuencia que no comparte con
# ellos -el motor no pasa de 600 Hz y el viento es siseo ancho-.
const AVISO_HZ := 1050.0
const AVISO_PERIODO := 0.62
const AVISO_PULSO := 0.26
const AVISO_VOL := 0.085
# Rampa de cada pulso. Cortar una onda a mitad de ciclo es un escalon, y
# un escalon se oye como un chasquido: hay que entrar y salir con rampa.
const AVISO_RAMPA := 0.008

var _thr_espacio: AudioStreamPlayer
var _thr_atmosfera: AudioStreamPlayer
var _thr_oceano: AudioStreamPlayer
var _amb_atmosfera: AudioStreamPlayer
var _amb_oceano: AudioStreamPlayer
var _aviso: AudioStreamPlayer
var _pb_aviso: AudioStreamGeneratorPlayback

# Estado objetivo (lo que dice el servidor) y estado seguido (lo que suena).
var _obj_gas := 0.0
var _obj_viento := 0.0
var _obj_atmosfera := 0.0
var _obj_agua := 0.0
var _gas := 0.0
var _vol_viento := 0.0
var _atmosfera := 0.0
var _agua := 0.0

# Aviso: objetivo (0 o 1), nivel seguido, fase del tono y reloj del
# patron de pitidos.
var _obj_aviso := 0.0
var _vol_aviso := 0.0
var _fase_aviso := 0.0
var _reloj_aviso := 0.0

const ESTRUCTURA := preload("res://scripts/EstructuraSonora.gd")
var estructura: Node = null

var _bus_motor := -1
# Motores encendidos (0 apagados, 1 en marcha), con su arranque y parada.
const ARRANQUE_MOTOR := 4.5
const PARADA_MOTOR := 2.5
var _obj_motor := 1.0
var _motor := 1.0
var _bus_viento := -1
var _bus_aviso := -1
var _en_cabina := false


func _ready() -> void:
	name = "ShipAudio"
	_crea_buses()

	_thr_espacio = _crea_bucle(THRUSTER_ESPACIO, _bus_motor)
	_thr_atmosfera = _crea_bucle(THRUSTER_ATMOSFERA, _bus_motor)
	_thr_oceano = _crea_bucle(THRUSTER_OCEANO, _bus_motor)
	_amb_atmosfera = _crea_bucle(AMBIENTE_ATMOSFERA, _bus_viento)
	_amb_oceano = _crea_bucle(AMBIENTE_OCEANO, _bus_viento)
	_aplica_volumenes()

	_aviso = _crea_voz(_bus_aviso)
	# La reproduccion no se puede coger hasta que el reproductor ha
	# arrancado: antes de play() get_stream_playback() devuelve null.
	_aviso.play()
	_pb_aviso = _aviso.get_stream_playback()
	_tarea_zumbido = WorkerThreadPool.add_task(func(): _zumbido_wav = _genera_zumbido())
	# La estructura (20/10/2026): crujidos con la G, bataneo antes de la
	# perdida, la caja suelta en la bodega y el tren. Lee la nave por su
	# cuenta y suena por el bus "Motor" (ver EstructuraSonora.gd).
	estructura = ESTRUCTURA.new()
	add_child(estructura)


# Un bucle grabado, sonando desde ya en silencio. Arranca en un punto al
# azar para que las cinco grabaciones no empiecen alineadas.
func _crea_bucle(ruta: String, bus_idx: int) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.bus = AudioServer.get_bus_name(bus_idx)
	p.volume_db = -80.0
	add_child(p)
	var flujo = load(ruta)
	if flujo == null:
		push_warning("[ShipAudio] no se pudo cargar " + ruta)
		return p
	if "loop" in flujo:
		flujo.loop = true
	p.stream = flujo
	p.play(randf() * maxf(flujo.get_length() - 0.1, 0.0))
	return p


func _crea_voz(bus_idx: int) -> AudioStreamPlayer:
	var gen := AudioStreamGenerator.new()
	gen.mix_rate = MUESTREO
	# Medio segundo de reserva. Mas corto y un fotograma lento deja el
	# buffer seco, que se oye como un chasquido.
	gen.buffer_length = 0.5
	var p := AudioStreamPlayer.new()
	p.stream = gen
	p.bus = AudioServer.get_bus_name(bus_idx)
	add_child(p)
	return p


func _crea_buses() -> void:
	# Los buses se montan en tiempo de ejecucion y no en un recurso de
	# disposicion: asi el sonido entero vive en este archivo y no hay un
	# .tres que se pueda perder o quedar desincronizado.
	_bus_motor = _bus("Motor")
	_bus_viento = _bus("Viento")
	# El aviso va en su propio bus para que el filtro de cabina no lo
	# toque: es un piloto acustico del panel, no aire rozando el casco.
	_bus_aviso = _bus("Aviso")

	# Filtro de cabina, apagado de salida. 20000 Hz es "no filtra nada":
	# se deja siempre puesto y solo se mueve el corte, porque añadir y
	# quitar el efecto en caliente da un chasquido.
	var filtro := AudioEffectLowPassFilter.new()
	filtro.cutoff_hz = 20000.0
	AudioServer.add_bus_effect(_bus_viento, filtro)


func _bus(nombre: String) -> int:
	var idx := AudioServer.get_bus_index(nombre)
	if idx != -1:
		return idx
	idx = AudioServer.bus_count
	AudioServer.add_bus(idx)
	AudioServer.set_bus_name(idx, nombre)
	AudioServer.set_bus_send(idx, "Master")
	return idx


# Lo llama MainManager con el estado de la nave del jugador.
func actualiza(estado: Dictionary) -> void:
	var velocidad := float(estado.get("speed", 0.0))
	var posado := bool(estado.get("isLanded", false))
	var en_atmosfera := bool(estado.get("isInAtmosphere", false))
	var altitud := float(estado.get("altitude", 0.0))
	_obj_motor = 1.0 if estado.get("enginesOn", true) != false else 0.0
	# El pitido de precaucion suena mientras el automatico esta bajando,
	# y solo entonces: es lo que avisa de que la nave se mueve sola.
	_obj_aviso = 1.0 if (bool(estado.get("landingMode", false)) and not posado) else 0.0

	# El motor sigue a la velocidad, no al mando de gas: es lo que se ve
	# moverse en la pantalla, y si el sonido subiese antes que la nave
	# sonaria desacoplado.
	var tope: float = 88.0 if en_atmosfera else 220.0
	_obj_gas = clampf(velocidad / tope, 0.0, 1.0)
	# Con el IFCS lo que suena es lo que EMPUJAN los propulsores (ver
	# server/ifcs.js): a velocidad de crucero trabajan poco, y al acelerar,
	# frenar, derrapar o sostener la nave contra la gravedad, mucho. La
	# velocidad queda de fondo, un tercio.
	var i = estado.get("ifcs", null)
	if i is Dictionary and i.has("empAde"):
		var emp := maxf(absf(float(i["empAde"])), maxf(absf(float(i["empLat"])), absf(float(i["empVer"]))) * 0.8)
		if bool(i.get("boosting", false)):
			emp = minf(1.0, emp * 1.25)
		var tope_ifcs := maxf(float(i.get("tope", tope)), 1.0)
		_obj_gas = clampf(maxf(emp, 0.35 * velocidad / tope_ifcs), 0.0, 1.0)
	if posado:
		_obj_gas = 0.0

	# Viento: presion dinamica. Va con el cuadrado de la velocidad y con
	# la densidad del aire, que aqui se aproxima por la altura dentro de
	# la capa atmosferica.
	if en_atmosfera and not posado:
		var densidad := clampf(1.0 - altitud / ATMOSFERA_ESPESOR, 0.0, 1.0)
		# Con el IFCS en el aire (20/10/2026) suena la velocidad respecto al
		# AIRE -parada en un temporal tambien silba- y el casco ruge mas de
		# lado (derrape), en perdida y con rachas.
		var v_aire := velocidad
		var extra := 1.0
		if i is Dictionary and i.has("vAire"):
			v_aire = float(i["vAire"])
			extra += clampf((absf(float(i.get("beta", 0.0))) - 3.0) / 15.0, 0.0, 1.0) * 0.7
			extra += clampf(float(i.get("perdida", 0.0)), 0.0, 1.0) * 1.0
			extra += clampf(float(i.get("rafaga", 0.0)) / 4.0, 0.0, 1.0) * 0.3
		var v := clampf(v_aire / 88.0, 0.0, 1.2)
		_obj_viento = minf(v * v * densidad * extra, 1.6)
	elif en_atmosfera:
		_obj_viento = 0.0
	else:
		# En el vacio no hay aire que roce. El silencio de fuera es lo que
		# hace que entrar en atmosfera se note.
		_obj_viento = 0.0
	_obj_atmosfera = 1.0 if en_atmosfera else 0.0


# Cuanto hay de mar bajo la nave, de 0 a 1, ya con la altura descontada:
# 1 es rozando el agua. Lo calcula ShipController, que es quien sabe
# del terreno (ver `agua_bajo_nave`).
func pon_agua(cerca: float) -> void:
	_obj_agua = clampf(cerca, 0.0, 1.0)


# Salta el suavizado y deja el estado donde lo pide el objetivo. Solo para
# los bancos: medir un regimen permanente sin esperar a que converja.
func asienta() -> void:
	_gas = _obj_gas
	_vol_viento = _obj_viento
	_atmosfera = _obj_atmosfera
	_agua = _obj_agua
	_vol_aviso = _obj_aviso
	_motor = _obj_motor
	_aplica_volumenes()


func pon_cabina(dentro: bool) -> void:
	if dentro == _en_cabina:
		return
	_en_cabina = dentro
	if estructura:
		estructura.en_cabina = dentro
	var filtro := AudioServer.get_bus_effect(_bus_viento, 0) as AudioEffectLowPassFilter
	if filtro:
		filtro.cutoff_hz = 620.0 if dentro else 20000.0
	# Y ademas mas bajo: un filtro solo quita agudos, pero desde dentro el
	# viento tambien llega mas flojo.
	AudioServer.set_bus_volume_db(_bus_viento, -9.0 if dentro else 0.0)
	# El motor al reves: dentro se oye un poco MAS, que es lo que pasa
	# sentado sobre la maquina.
	AudioServer.set_bus_volume_db(_bus_motor, 2.5 if dentro else 0.0)


func _process(delta: float) -> void:
	var k := clampf(Ajustes.f("sonido_suavizado", SEGUIMIENTO) * delta, 0.0, 1.0)
	_gas = lerpf(_gas, _obj_gas, k)
	_vol_viento = lerpf(_vol_viento, _obj_viento, k)
	# Entrar y salir de la atmosfera, o del mar, es un fundido de un par
	# de segundos: el cambio de grabacion no debe notarse como un corte.
	var k_lento := clampf(1.5 * delta, 0.0, 1.0)
	_atmosfera = lerpf(_atmosfera, _obj_atmosfera, k_lento)
	_agua = lerpf(_agua, _obj_agua, k_lento)
	# Los motores arrancan y se paran como una turbina: subiendo de tono en
	# unos segundos (a juego con el calentamiento de la pantalla) y bajando
	# algo mas deprisa al apagarlos.
	_motor = move_toward(_motor, _obj_motor, delta / (Ajustes.f("motor_arranque_s", ARRANQUE_MOTOR) if _obj_motor > _motor else Ajustes.f("motor_parada_s", PARADA_MOTOR)))
	_aplica_volumenes()

	# El aviso entra y sale con rampa propia, mas rapida: es una señal y
	# tiene que aparecer cuando la maniobra empieza, no medio segundo
	# despues.
	_vol_aviso = lerpf(_vol_aviso, _obj_aviso, clampf(8.0 * delta, 0.0, 1.0))

	if _pb_aviso:
		_llena_aviso()
	_zumbido_process(delta)


# Cuanto suena cada grabacion (0 a 1, lineal) con el estado seguido. Se
# devuelve aparte para que el banco pueda MEDIR la mezcla en vez de
# tener que escucharla.
func mezcla() -> Dictionary:
	# Suave al principio y al final: el giro de una turbina no arranca de golpe.
	var m := _motor * _motor * (3.0 - 2.0 * _motor)
	var empuje := lerpf(Ajustes.f("motor_vol_ralenti", THRUSTER_VOL_RALENTI), Ajustes.f("motor_vol_maximo", THRUSTER_VOL_MAXIMO), _gas) * m
	var atm := _atmosfera
	var agua := _agua * atm
	return {
		"thruster_espacio": empuje * (1.0 - atm),
		"thruster_atmosfera": empuje * (atm - agua),
		"thruster_oceano": empuje * agua,
		"ambiente_atmosfera": atm * minf(Ajustes.f("viento_vol_base", VIENTO_VOL_BASE) + _vol_viento * Ajustes.f("viento_vol_maximo", VIENTO_VOL_MAXIMO), 1.0),
		"ambiente_oceano": agua * Ajustes.f("oceano_vol_maximo", OCEANO_VOL_MAXIMO),
		"tono": lerpf(Ajustes.f("motor_tono_ralenti", THRUSTER_TONO_RALENTI), Ajustes.f("motor_tono_maximo", THRUSTER_TONO_MAXIMO), _gas) * lerpf(0.45, 1.0, m),
	}


func _aplica_volumenes() -> void:
	if _thr_espacio == null:
		return
	var m := mezcla()
	_pon(_thr_espacio, m["thruster_espacio"], m["tono"])
	_pon(_thr_atmosfera, m["thruster_atmosfera"], m["tono"])
	_pon(_thr_oceano, m["thruster_oceano"], m["tono"])
	_pon(_amb_atmosfera, m["ambiente_atmosfera"], 1.0)
	_pon(_amb_oceano, m["ambiente_oceano"], 1.0)


func _pon(p: AudioStreamPlayer, lineal: float, tono: float) -> void:
	p.volume_db = linear_to_db(maxf(lineal, 0.0001))
	p.pitch_scale = tono


func _llena_aviso() -> void:
	var n := _pb_aviso.get_frames_available()
	if n <= 0:
		return
	for m in genera_aviso(n):
		_pb_aviso.push_frame(m)


# El pitido de marcha atras. Un tono con su tercer armonico -un seno solo
# suena a monitor de hospital, no a maquina- recortado en pulsos, con
# rampa en los dos extremos de cada pulso.
func genera_aviso(n: int) -> PackedVector2Array:
	var salida := PackedVector2Array()
	salida.resize(n)
	if _vol_aviso < 0.001:
		# Silencio, pero con fotogramas: un buffer seco es un chasquido.
		return salida

	var av := AVISO_HZ / MUESTREO
	var dt := 1.0 / MUESTREO

	for i in range(n):
		_reloj_aviso = fmod(_reloj_aviso + dt, AVISO_PERIODO)
		# Sobre del pulso: rampa de subida, meseta y rampa de bajada.
		var t := _reloj_aviso
		var sobre := 0.0
		if t < AVISO_PULSO:
			sobre = 1.0
			if t < AVISO_RAMPA:
				sobre = t / AVISO_RAMPA
			elif t > AVISO_PULSO - AVISO_RAMPA:
				sobre = (AVISO_PULSO - t) / AVISO_RAMPA
		if sobre <= 0.0:
			# La fase se reinicia entre pitidos: asi todos empiezan igual
			# y el pitido suena siempre el mismo.
			_fase_aviso = 0.0
			salida[i] = Vector2.ZERO
			continue

		_fase_aviso = fmod(_fase_aviso + av, 1.0)
		var p := TAU * _fase_aviso
		var v: float = (sin(p) + 0.25 * sin(3.0 * p)) * 0.8
		v *= sobre * AVISO_VOL * _vol_aviso
		salida[i] = Vector2(v, v)
	return salida


# ------------------------------------------------------------
#  CLIC DE UN BOTON DE LA CABINA
#
#  Un golpe seco de interruptor, fabricado aqui (40 ms: un chasquido
#  metalico que se apaga enseguida y un poco de ruido). Sin el, pulsar un
#  boton de la nave no se siente: se ve el piloto cambiar y ya.
# ------------------------------------------------------------

var _clic: AudioStreamPlayer = null


func clic() -> void:
	if _clic == null:
		_clic = AudioStreamPlayer.new()
		_clic.volume_db = -8.0
		_clic.stream = _genera_clic()
		add_child(_clic)
	_clic.pitch_scale = randf_range(0.93, 1.07)
	_clic.play()


# ------------------------------------------------------------
#  ENCENDER / APAGAR UN INTERRUPTOR DE LA CABINA
#
#  Los interruptores que de verdad encienden o apagan algo (motores,
#  avionica, luces) llevan su propia grabacion en vez del chasquido
#  generico de `clic()`. La rampa y la puerta de la cabina son puertas de
#  verdad y usan `abre_puerta()`/`cierra_puerta()` en su lugar.
# ------------------------------------------------------------

const SONIDO_ON := "res://assets/sonido/on.mp3"
const SONIDO_OFF := "res://assets/sonido/off.mp3"

var _switch_on: AudioStreamPlayer = null
var _switch_off: AudioStreamPlayer = null


func enciende() -> void:
	_switch_on = _reproduce_switch(_switch_on, SONIDO_ON)


func apaga() -> void:
	_switch_off = _reproduce_switch(_switch_off, SONIDO_OFF)


# La puerta de la cabina: no es un interruptor, es una puerta que se
# abre o se cierra.
const SONIDO_PUERTA_ABRE := "res://assets/sonido/door open.mp3"
const SONIDO_PUERTA_CIERRA := "res://assets/sonido/close door.mp3"

var _puerta_abre: AudioStreamPlayer = null
var _puerta_cierra: AudioStreamPlayer = null


func abre_puerta() -> void:
	_puerta_abre = _reproduce_switch(_puerta_abre, SONIDO_PUERTA_ABRE)


func cierra_puerta() -> void:
	_puerta_cierra = _reproduce_switch(_puerta_cierra, SONIDO_PUERTA_CIERRA)


# La rampa: la compuerta trasera de verdad, con su propio hidraulico de
# esclusa en vez del sonido de puerta normal.
const SONIDO_COMPUERTA_ABRE := "res://assets/sonido/airlock_gate_open_#2-1790463114828.mp3"
const SONIDO_COMPUERTA_CIERRA := "res://assets/sonido/airlock_gate_close_#4-1790463222288.mp3"

var _compuerta_abre: AudioStreamPlayer = null
var _compuerta_cierra: AudioStreamPlayer = null


func abre_compuerta() -> void:
	_compuerta_abre = _reproduce_switch(_compuerta_abre, SONIDO_COMPUERTA_ABRE)


func cierra_compuerta() -> void:
	_compuerta_cierra = _reproduce_switch(_compuerta_cierra, SONIDO_COMPUERTA_CIERRA)


# La barra de carga de las pantallas al encender la avionica (MFDLienzo,
# ARRANQUE = 1.6 s): un sonido aparte, que acompaña esa barra y no el
# chasquido del interruptor.
const SONIDO_ARRANQUE := "res://assets/sonido/progress_bar.mp3"

var _arranque_mfd: AudioStreamPlayer = null


func arranque_pantallas() -> void:
	_arranque_mfd = _reproduce_switch(_arranque_mfd, SONIDO_ARRANQUE)


func _reproduce_switch(p: AudioStreamPlayer, ruta: String) -> AudioStreamPlayer:
	if p == null:
		p = AudioStreamPlayer.new()
		var flujo = load(ruta)
		if flujo == null:
			push_warning("[ShipAudio] no se pudo cargar " + ruta)
		p.stream = flujo
		add_child(p)
	p.play()
	return p


static func _genera_clic() -> AudioStreamWAV:
	var hz := 22050
	var n := int(hz * 0.045)
	var datos := PackedByteArray()
	datos.resize(n * 2)
	var semilla := 12345
	for i in n:
		var t := float(i) / hz
		var env := exp(-t * 140.0)
		semilla = (semilla * 1103515245 + 12345) & 0x7fffffff
		var ruido := (float(semilla % 2000) / 1000.0 - 1.0) * exp(-t * 400.0)
		var v := (sin(TAU * 1850.0 * t) * 0.55 + sin(TAU * 3700.0 * t) * 0.2) * env + ruido * 0.35
		var m := int(clampf(v, -1.0, 1.0) * 26000.0)
		datos.encode_s16(i * 2, m)
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = hz
	w.stereo = false
	w.data = datos
	return w


# ------------------------------------------------------------
#  ALARMA GENERAL (casco critico, perdida de sustentacion)
#
#  Dos tonos alternos, fabricados aqui como el clic: 0,5 s cada ciclo,
#  en bucle mientras dure la alarma. Mas grave y mas insistente que el
#  pitido de precaucion del aterrizaje, para no confundirlos.
# ------------------------------------------------------------

var _alarma: AudioStreamPlayer = null


func alarma(encendida: bool) -> void:
	if encendida:
		if _alarma == null:
			_alarma = AudioStreamPlayer.new()
			_alarma.volume_db = -14.0
			_alarma.stream = _genera_alarma()
			add_child(_alarma)
		if not _alarma.playing:
			_alarma.play()
	elif _alarma != null and _alarma.playing:
		_alarma.stop()


static func _genera_alarma() -> AudioStreamWAV:
	var hz := 22050
	var n := int(hz * 0.5)
	var datos := PackedByteArray()
	datos.resize(n * 2)
	for i in n:
		var t := float(i) / hz
		var f := 880.0 if t < 0.25 else 660.0
		var local := fmod(t, 0.25)
		# Rampa de 5 ms en cada tono: sin ella, chasquido en cada cambio.
		var env := clampf(local / 0.005, 0.0, 1.0) * clampf((0.25 - local) / 0.005, 0.0, 1.0)
		var v := (sin(TAU * f * t) * 0.7 + sin(TAU * f * 2.0 * t) * 0.2) * env
		datos.encode_s16(i * 2, int(clampf(v, -1.0, 1.0) * 22000.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = hz
	w.stereo = false
	w.data = datos
	w.loop_mode = AudioStreamWAV.LOOP_FORWARD
	w.loop_begin = 0
	w.loop_end = n
	return w


# ------------------------------------------------------------
#  ZUMBIDO DE CABINA
#
#  Sentado a los mandos con la avionica encendida se oye la electronica:
#  un zumbido grave de red (60 Hz y armonicos) y el soplido de los
#  ventiladores. Al apagar la avionica se va, y la cabina se queda en
#  silencio: es lo que hace que apagarla se note. Fabricado aqui, en un
#  bucle de 2 s cuyos parciales dan vueltas enteras (sin costura).
# ------------------------------------------------------------

const ZUMBIDO_DB := -24.0
var _zumbido: AudioStreamPlayer = null
var _avionica_on := true
var _vol_zumbido := 0.0
# Se fabrica en segundo plano al arrancar (ver _ready): son un millon de
# senos y en el hilo principal era un tiron al sentarse.
var _zumbido_wav: AudioStreamWAV = null
var _tarea_zumbido := -1


# El hilo escribe en este nodo: si el nodo se libera antes de que acabe
# (cerrar el juego nada mas abrirlo), Godot se cae. Se le espera.
func _exit_tree() -> void:
	if _tarea_zumbido >= 0:
		WorkerThreadPool.wait_for_task_completion(_tarea_zumbido)
		_tarea_zumbido = -1


func pon_avionica(encendida: bool) -> void:
	_avionica_on = encendida


func _zumbido_process(delta: float) -> void:
	var objetivo := 1.0 if (_en_cabina and _avionica_on) else 0.0
	_vol_zumbido = move_toward(_vol_zumbido, objetivo, delta / 0.8)
	if _vol_zumbido <= 0.001:
		if _zumbido != null and _zumbido.playing:
			_zumbido.stop()
		return
	if _zumbido == null:
		if _zumbido_wav == null:
			return
		_zumbido = AudioStreamPlayer.new()
		_zumbido.stream = _zumbido_wav
		add_child(_zumbido)
	if not _zumbido.playing:
		_zumbido.play()
	_zumbido.volume_db = Ajustes.f("zumbido_db", ZUMBIDO_DB) + linear_to_db(_vol_zumbido)


static func _genera_zumbido() -> AudioStreamWAV:
	var hz := 11025
	var seg := 2.0
	var n := int(hz * seg)
	var parciales: Array = []
	# Red: 60 Hz y armonicos.
	for p in [[60.0, 0.30], [120.0, 0.22], [180.0, 0.10], [240.0, 0.06]]:
		parciales.append([p[0], p[1], 0.0])
	# Ventiladores: muchos parciales flojos entre 250 y 1800 Hz, con
	# frecuencias que completan vueltas enteras en el bucle.
	var semilla := RandomNumberGenerator.new()
	semilla.seed = 4242
	for i in 40:
		var f := roundf(semilla.randf_range(250.0, 1800.0) * seg) / seg
		parciales.append([f, 0.028 * (1.0 - (f - 250.0) / 2200.0), semilla.randf() * TAU])
	var datos := PackedByteArray()
	datos.resize(n * 2)
	for i in n:
		var t := float(i) / hz
		var v := 0.0
		for p in parciales:
			v += sin(TAU * float(p[0]) * t + float(p[2])) * float(p[1])
		datos.encode_s16(i * 2, int(clampf(v, -1.0, 1.0) * 26000.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = hz
	w.stereo = false
	w.data = datos
	w.loop_mode = AudioStreamWAV.LOOP_FORWARD
	w.loop_begin = 0
	w.loop_end = n
	return w
