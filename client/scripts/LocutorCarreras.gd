extends Node3D

# ============================================================
#  EL LOCUTOR DE LAS CARRERAS (la tele de la cantina «La Última Vuelta»)
#
#  Un comentarista con voz que narra en directo lo que pasa en la carrera que
#  pone la tele (RetransmisionCarrera.gd le avisa): apuestas abiertas con el
#  favorito y la cuota mas alta, la salida, el verde, los adelantamientos
#  entre los primeros, la ultima vuelta, el ganador y quien cobra. Si lleva
#  rato callado en plena carrera, mete algun comentario de relleno.
#
#  LAS FRASES ESTAN GRABADAS DE ANTEMANO con F5-TTS
#  (server/locutor_carreras/genera.js) en assets/sonido/locutor_carreras/,
#  con indice.json: [{evento, piloto, texto, archivo, ms}]. Los pilotos de la
#  casa tienen sus frases con nombre; los jugadores no (su nombre puede ser
#  cualquiera): para ellos hay variantes sin nombre («gana_jugador»...).
#
#  UNA FRASE CADA VEZ. Nunca se pisan: lo que llega mientras habla espera en
#  una cola corta, y cada cosa caduca (un adelantamiento de hace diez
#  segundos ya no es noticia). Lo importante -la meta, el premio, el verde-
#  pasa delante y tira lo que sobra.
#
#  SONIDO POSICIONAL, colgado sobre la pantalla grande. Solo suena con el
#  piloto dentro de la sala (la cantina lo enciende y lo apaga con
#  `set_activo`), y mientras habla la radio baja (Radio.agachada_locutor).
# ============================================================

const DIR := "res://assets/sonido/locutor_carreras/"
## Hasta donde se oye, en unidades locales de la cantina (la sala mide 28 x 24).
@export var alcance := 34.0

# Prioridad (mas alta = mas importante) y cuanto vale cada cosa antes de caducar (s).
const PRIORIDAD := {"gana": 5, "gana_jugador": 5, "premio_nadie": 4, "premio_uno": 4, "premio_varios": 4,
	"verde": 4, "salida": 3, "ultima": 3, "ultima_generico": 3, "apertura": 2, "favorito": 2,
	"favorito_jugador": 2, "cuota_alta": 2, "cuota_alta_jugador": 2, "lider": 2, "lider_generico": 2,
	"adelanta": 1, "adelanta_generico": 1, "relleno": 0}
const CADUCA := {"verde": 4.0, "salida": 6.0, "adelanta": 3.0, "adelanta_generico": 3.0, "lider": 4.0,
	"lider_generico": 4.0, "ultima": 8.0, "ultima_generico": 8.0, "relleno": 1.0}
const CADUCA_DEFECTO := 25.0
const COLA_MAX := 4
const PAUSA := 0.5
## Entre dos adelantamientos, como poco (si no, en un pelotón apretado no calla).
const ADELANTA_CADA := 9.0
## Silencio en plena carrera antes de un comentario de relleno.
const RELLENO_TRAS := 22.0

var activo := false
## La fase de la carrera que se ve (la pone la tele): para el relleno.
var fase := ""
## Lo que ha dicho, por orden: [{evento, piloto, texto, t0, t1}] (para los bancos).
var dicho: Array = []
## Sin audio (bancos headless): cuenta el tiempo como si sonara.
var mudo := false

var _jugador: AudioStreamPlayer3D
var _por := {}            # evento -> piloto ("" las genericas) -> [frase]
var _ultimas := {}        # evento|piloto -> [archivos recientes], para no repetir
var _cola: Array = []     # [{evento, piloto, frase, t, p}]
var _actual := {}
var _fin_actual := 0.0
var _libre_desde := 0.0
var _ultimo_adelanta := -100.0
var _ultima_voz := 0.0
var _streams := {}
var _dir := DIR      # la carpeta del idioma elegido (en/ si se grabo: genera.js con IDIOMA=en)


func _ready() -> void:
	_carga_indice()
	Idioma.cambiado.connect(_carga_indice)
	var escala := absf(global_transform.basis.get_scale().x) if is_inside_tree() else 1.0
	_jugador = AudioStreamPlayer3D.new()
	_jugador.max_distance = alcance * escala
	_jugador.unit_size = alcance * escala * 0.3
	_jugador.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
	_jugador.panning_strength = 0.5
	_jugador.volume_db = 2.0
	add_child(_jugador)
	_ultima_voz = _ahora()


func _carga_indice(_codigo := "") -> void:
	_dir = DIR
	if Idioma.actual != Idioma.BASE and FileAccess.file_exists(DIR + Idioma.actual + "/indice.json"):
		_dir = DIR + Idioma.actual + "/"
	_por.clear()
	_streams.clear()
	var txt := FileAccess.get_file_as_string(_dir + "indice.json")
	var d = JSON.parse_string(txt) if txt != "" else null
	if not (d is Dictionary):
		push_warning("LocutorCarreras: sin indice.json (node server/locutor_carreras/genera.js)")
		return
	for f in d.get("frases", []):
		if not (f is Dictionary):
			continue
		var ev := str(f.get("evento", ""))
		var pi := str(f.get("piloto", ""))
		if not _por.has(ev):
			_por[ev] = {}
		if not _por[ev].has(pi):
			_por[ev][pi] = []
		_por[ev][pi].append(f)


func _ahora() -> float:
	return Time.get_ticks_msec() / 1000.0


## ¿Tiene frases grabadas con el nombre de ese piloto?
func conoce(piloto: String) -> bool:
	return piloto != "" and _por.get("gana", {}).has(piloto)


func frases_de(evento: String) -> int:
	var n := 0
	for pi in _por.get(evento, {}):
		n += (_por[evento][pi] as Array).size()
	return n


func habla() -> bool:
	return not _actual.is_empty()


func set_activo(si: bool) -> void:
	activo = si
	if not si:
		_cola.clear()
		_actual = {}
		if _jugador != null and _jugador.playing:
			_jugador.stop()
		_suelta_radio()


# ------------------------------------------------------------
#  Lo que pide la tele
# ------------------------------------------------------------

## Dice algo de `evento`. `piloto`: el nombre, si es de la casa y tiene frases;
## si no, se usa `alternativa` (la variante sin nombre). Devuelve si lo encola.
func di(evento: String, piloto: String = "", alternativa: String = "") -> bool:
	if not activo:
		return false
	var ev := evento
	var pi := piloto
	if pi != "" and not (_por.get(ev, {}) as Dictionary).has(pi):
		pi = ""
	if pi == "" and (_por.get(ev, {}) as Dictionary).get("", []).is_empty():
		ev = alternativa
	if ev == "" or (_por.get(ev, {}) as Dictionary).get(pi, []).is_empty():
		return false
	var ahora := _ahora()
	if ev in ["adelanta", "adelanta_generico"]:
		# Un adelantamiento solo se cuenta si esta libre y hace rato del anterior.
		if habla() or not _cola.is_empty() or ahora - _ultimo_adelanta < ADELANTA_CADA:
			return false
		_ultimo_adelanta = ahora
	var p := int(PRIORIDAD.get(ev, 1))
	var item := {"evento": ev, "piloto": pi, "t": ahora, "p": p}
	# Lo importante tira lo de menos que espera.
	if p >= 4:
		_cola = _cola.filter(func(c): return int(c["p"]) >= 3)
	_cola.append(item)
	# Orden: prioridad, y a igualdad, por llegada (estable).
	var ordenada: Array = []
	for q in range(5, -1, -1):
		for c in _cola:
			if int(c["p"]) == q:
				ordenada.append(c)
	_cola = ordenada.slice(0, COLA_MAX)
	return _cola.has(item)


func _elige(ev: String, pi: String) -> Dictionary:
	var lista: Array = _por[ev][pi]
	var clave := ev + "|" + pi
	var recientes: Array = _ultimas.get(clave, [])
	var libres := lista.filter(func(f): return not recientes.has(f["archivo"]))
	if libres.is_empty():
		libres = lista
	var f: Dictionary = libres[randi() % libres.size()]
	recientes.append(f["archivo"])
	while recientes.size() > maxi(1, lista.size() / 2):
		recientes.pop_front()
	_ultimas[clave] = recientes
	return f


func _stream(archivo: String) -> AudioStream:
	if _streams.has(archivo):
		return _streams[archivo]
	var ruta := _dir + archivo
	var s: AudioStream = null
	if ResourceLoader.exists(ruta):
		s = load(ruta)
	else:
		# Recien grabado y sin importar todavia: se lee el mp3 tal cual.
		var bytes := FileAccess.get_file_as_bytes(ruta)
		if not bytes.is_empty():
			var m := AudioStreamMP3.new()
			m.data = bytes
			s = m
	_streams[archivo] = s
	return s


# ------------------------------------------------------------
#  Cada fotograma
# ------------------------------------------------------------

func _process(_delta: float) -> void:
	if not activo:
		return
	var ahora := _ahora()
	if not _actual.is_empty():
		if ahora < _fin_actual:
			return
		_actual = {}
		_libre_desde = ahora
		_ultima_voz = ahora
	# Relleno: callado demasiado rato en plena carrera.
	if _cola.is_empty() and fase == "corriendo" and ahora - _ultima_voz > RELLENO_TRAS:
		_ultima_voz = ahora
		di("relleno")
	_cola = _cola.filter(func(c): return ahora - float(c["t"]) <= float(CADUCA.get(c["evento"], CADUCA_DEFECTO)))
	if _cola.is_empty():
		_suelta_radio()
		return
	_agacha_radio()
	if ahora - _libre_desde < PAUSA:
		return
	var c: Dictionary = _cola.pop_front()
	var f := _elige(str(c["evento"]), str(c["piloto"]))
	var dur := float(f.get("ms", 3000)) / 1000.0
	if not mudo:
		var s := _stream(str(f["archivo"]))
		if s == null:
			return
		dur = s.get_length() if s.get_length() > 0.0 else dur
		_jugador.stream = s
		_jugador.play()
	_actual = f
	_fin_actual = ahora + dur
	dicho.append({"evento": c["evento"], "piloto": c["piloto"], "texto": f.get("texto", ""), "t0": ahora, "t1": ahora + dur})


func _agacha_radio() -> void:
	var radio := get_tree().get_first_node_in_group("radio")
	if radio != null and "agachada_locutor" in radio:
		radio.agachada_locutor = true


func _suelta_radio() -> void:
	if not is_inside_tree():
		return
	var radio := get_tree().get_first_node_in_group("radio")
	if radio != null and "agachada_locutor" in radio:
		radio.agachada_locutor = false


func _exit_tree() -> void:
	_suelta_radio()
