extends Node

# ============================================================
#  RADIO DEL MUNDO
#
#  Una sola emision para todos, que programa el servidor (server/radio/):
#  cada mensaje dice QUE suena y DESDE CUANDO en hora del servidor. Este
#  nodo baja el archivo (una vez: queda en user://radio/), lo carga y lo
#  reproduce desde el punto que toque. Si se entra a mitad de un tema, se
#  oye desde la mitad; si el archivo tarda en llegar, se engancha donde
#  vaya la emision cuando llegue, no desde el principio. Asi dos pilotos
#  oyen lo mismo en el mismo instante.
#
#  DONDE SE OYE. Dentro de la nave, por su radio: 2D, con [T] para
#  encender o apagar. A pie, en los altavoces de ciudades y estaciones
#  (AltavozRadio.gd), que se enganchan a la misma emision con la señal
#  `cambio` y `posicion()`.
#
#  Mientras suena la radio de la nave, la musica de fondo del juego se
#  aparta: dos musicas a la vez son ruido.
#
#  SUENA A RADIO. En la nave, el bus "Radio" lleva un paso banda y algo de
#  distorsion, y encima va la estatica: sube lejos de una estacion o una
#  puerta, en seguridad baja, en combate y, sobre todo, en curvatura, y con
#  ella la señal se desvanece a ratos. A pie, los altavoces de las ciudades
#  suenan con un filtro mas suave y sin estatica: estan al lado. Se puede
#  quitar todo en ajustes (F10), y la emision sigue siendo la misma.
#
#  DE FONDO, A PIE. Caminando por dentro de la nave, por el hangar, en el
#  ascensor o en el subte, la radio sigue sonando, pero mas baja y con algo
#  de estatica: la de a bordo oida desde el pasillo, la megafonia bajo
#  tierra. Cuanto mas hondo, peor llega (AMBIENTES). Si hay un altavoz del
#  mundo cerca, se calla y suena el altavoz: dos copias serian un eco.
#
#  DEDICATORIAS. [Mayus+T] abre un campo para mandar una frase que el
#  locutor lee en antena. El servidor la filtra y limita (una cada diez
#  minutos); aqui solo se escribe y se enseña la respuesta.
#
#  EL TEXTO EN PANTALLA. Las noticias las cuenta el locutor, asi que el
#  cartel grande de Noticias.gd se sustituye por un subtitulo mientras
#  habla. Si el locutor no puede hablar (F5 apagado), la noticia sale en
#  el cartel de siempre a los pocos segundos: nadie se queda sin enterarse.
# ============================================================

signal cambio(seg: Dictionary, stream: AudioStream)
signal parada()

const AJUSTES := "user://radio.cfg"
const CACHE := "user://radio/"
const VOLUMEN_POR_DEFECTO := -8.0
const VOLUMEN_MINIMO := -40.0
const VOLUMEN_MAXIMO := 0.0
# Fundido al cortar un tema por una noticia: un corte seco suena a fallo.
const FUNDIDO_CORTE := 0.6
# Cuanto se espera a que el locutor cuente una noticia antes de sacarla en
# el cartel de siempre.
const ESPERA_LOCUTOR := 15.0
# El filtro: en la nave, radio de cabina; a pie, un altavoz de verdad.
const PASO_ALTO_NAVE := 300.0
const PASO_BAJO_NAVE := 4200.0
const PASO_BAJO_INTERFERENCIA := 2400.0
const PASO_ALTO_PIE := 120.0
const PASO_BAJO_PIE := 9000.0
# La estatica se genera aqui mismo, muestra a muestra: con poca frecuencia
# de muestreo basta (es ruido) y cuesta la mitad.
const ESTATICA_HZ := 16000.0
const DEDICATORIA_MAX := 140
# La radio de fondo a pie: cuanto mas baja que la de la nave y cuanta
# interferencia lleva, segun donde se camine (lo dice MainManager).
# Encima va el ajuste "radio_fondo_pie_db" del mando.
#
# La estatica, la interferencia, los cortes de señal y lo que se aparta la
# radio cuando hablan la IA o la torre se afinan desde el mando de eventos
# (Ajustes.gd, server/ajustes.js).
const AMBIENTES := {
	"nave": {"db": -4.0, "interferencia": 0.25},
	"hangar": {"db": -5.0, "interferencia": 0.3},
	"ascensor": {"db": -6.0, "interferencia": 0.45},
	"subte": {"db": -6.0, "interferencia": 0.5},
}

var encendida: bool = true
# El nombre que le ha puesto el admin (llega con cada mensaje).
var emisora: String = "Radio Red Estelar"
var volumen: float = VOLUMEN_POR_DEFECTO
# Lo pone MainManager: si el piloto va en su nave (se oye la radio de a
# bordo) o a pie (solo los altavoces del mundo).
var en_nave: bool = true
# Lo ponen los altavoces del mundo: si hay alguno lo bastante cerca como
# para oirse. Decide si se enseña el subtitulo a pie.
var altavoz_cerca: bool = false
# Lo pone MainManager: donde camina el piloto a pie ("nave", "hangar",
# "ascensor", "subte"), para la radio de fondo; vacio si no aplica.
var ambiente: String = ""
var _ambiente_db := 0.0
var _altavoces_cerca: Dictionary = {}   # altavoz -> true
var musica: Node = null
var noticias: Node = null

var _bus := -1
var _jugadores: Array[AudioStreamPlayer] = []
var _activo := 0
var _seg: Dictionary = {}
var _stream: AudioStream = null
var _sonando_id := ""
var _descargando: Dictionary = {}   # ruta local -> [Callable]
var _peticiones: Array[HTTPRequest] = []
# Noticias que llegaron por texto y esperan a ver si el locutor las cuenta.
var _pendientes: Array = []          # [{id, texto, t}]
var _locutadas: Dictionary = {}      # evId -> true

var _capa: CanvasLayer
var _panel: PanelContainer
var _etiqueta: Label
var _aviso_hasta := 0.0

# Sonido de radio: filtro, distorsion y estatica. `efecto` lo guarda el
# jugador (F10); `interferencia` (0..1) sale de pon_senal().
var efecto: bool = true
var interferencia := 0.0
var _interferencia_objetivo := 0.0
var _seguridad := 1.0
var _nombre_sistema := ""
var _fx_alto: AudioEffectHighPassFilter
var _fx_bajo: AudioEffectLowPassFilter
var _fx_dist: AudioEffectDistortion
var _bus_estatica := -1
var _estatica: AudioStreamPlayer
var _gen: AudioStreamGeneratorPlayback
var _rosa := 0.0
var _chasquido := 0.0
# Desvanecimiento de la señal, en dB: baja a ratos cuando hay interferencia.
var _desvanece := 0.0
var _desvanece_objetivo := 0.0
var _desvanece_t := 0.0
# Lo pone la IA de la nave (IANave.gd) mientras habla: la radio se aparta.
var agachada := false
## La pone el locutor de las carreras de la cantina (LocutorCarreras.gd) mientras habla.
var agachada_locutor := false
var _agacha := 0.0

var _ded_panel: PanelContainer
var _ded_campo: LineEdit
var _ded_estado: Label
var _ded_cierra_en := 0.0


# Al salir del juego: callar todo y quitar los efectos que se pusieron por
# codigo en los buses ANTES de que el motor lo libere. Con la emisora sonando,
# el hilo de audio llegaba a mezclar con efectos ya liberados y Godot se
# caia al cerrar (0xC0000005, visto en el banco radio_en_juego).
func _exit_tree() -> void:
	for j in _jugadores:
		if is_instance_valid(j):
			j.stop()
	if is_instance_valid(_estatica):
		_estatica.stop()
	_gen = null
	for http in _peticiones:
		if is_instance_valid(http):
			http.cancel_request()
	for bus in [_bus, _bus_estatica]:
		if bus >= 0 and bus < AudioServer.bus_count:
			for i in range(AudioServer.get_bus_effect_count(bus) - 1, -1, -1):
				AudioServer.remove_bus_effect(bus, i)


func _ready() -> void:
	name = "Radio"
	add_to_group("radio")
	process_mode = Node.PROCESS_MODE_ALWAYS
	_bus = _crea_bus()
	_carga_ajustes()
	for i in 2:
		var j := AudioStreamPlayer.new()
		j.bus = AudioServer.get_bus_name(_bus)
		j.process_mode = Node.PROCESS_MODE_ALWAYS
		add_child(j)
		_jugadores.append(j)
	DirAccess.make_dir_recursive_absolute(CACHE)
	_monta_efectos()
	_monta_estatica()
	_monta_subtitulo()
	_monta_dedicatoria()
	NetworkManager.radio_cambio.connect(_al_cambiar)
	NetworkManager.radio_dedicatoria.connect(_al_responder_dedicatoria)


func _crea_bus() -> int:
	var idx := AudioServer.get_bus_index("Radio")
	if idx != -1:
		return idx
	idx = AudioServer.bus_count
	AudioServer.add_bus(idx)
	AudioServer.set_bus_name(idx, "Radio")
	AudioServer.set_bus_send(idx, "Master")
	return idx


# ---------------------------------------------------------------- hora y posicion

func ahora_servidor_ms() -> float:
	return Time.get_unix_time_from_system() * 1000.0 + NetworkManager.reloj_servidor_ms


## Segundos que lleva sonando el segmento actual en la emision.
func posicion() -> float:
	if _seg.is_empty():
		return 0.0
	return maxf(0.0, (ahora_servidor_ms() - float(_seg.get("inicio", 0))) / 1000.0)


func segmento() -> Dictionary:
	return _seg


func stream_actual() -> AudioStream:
	return _stream


# ---------------------------------------------------------------- emision

func _al_cambiar(info: Dictionary) -> void:
	# Si todavia no hay reloj del servidor (primer mensaje, antes del
	# primer estado del mundo), sirve el que trae la propia radio.
	if NetworkManager.reloj_servidor_ms == 0.0 and info.has("ahora"):
		NetworkManager.reloj_servidor_ms = float(info["ahora"]) - Time.get_unix_time_from_system() * 1000.0
	if str(info.get("emisora", "")) != "":
		emisora = str(info["emisora"])
	var seg = info.get("actual")
	if not (seg is Dictionary) or seg.is_empty():
		_seg = {}
		_stream = null
		_para_todo()
		return
	# La misma locucion grabada en el idioma del jugador, si la hay
	# (server/radio/idiomas.js): su audio y su texto en lugar de los españoles.
	var versiones = seg.get("idiomas")
	if versiones is Dictionary and versiones.get(Idioma.actual) is Dictionary:
		var v: Dictionary = versiones[Idioma.actual]
		seg["archivo"] = str(v.get("archivo", seg.get("archivo", "")))
		seg["texto"] = str(v.get("texto", seg.get("texto", "")))
	_seg = seg
	_stream = null
	if str(seg.get("clase", "")) == "noticia" and str(seg.get("evId", "")) != "":
		_locutadas[str(seg["evId"])] = true
	var tipo := str(seg.get("tipo", ""))
	if tipo == "silencio" or str(seg.get("archivo", "")) == "":
		_para_todo()
		return
	var id := str(seg.get("id", ""))
	_descarga(str(seg["archivo"]), int(seg.get("duracion", 0)), func(ruta: String):
		if str(_seg.get("id", "")) != id:
			return   # mientras bajaba, la emision ya paso a otra cosa
		var s := _carga_stream(ruta)
		if s == null:
			return
		_stream = s
		cambio.emit(_seg, s)
		_reproduce())


func _para_todo() -> void:
	for j in _jugadores:
		_funde_y_para(j)
	_sonando_id = ""
	parada.emit()


func _funde_y_para(j: AudioStreamPlayer) -> void:
	if not j.playing:
		return
	_mata_meta(j, "entrada")   # si aun estaba subiendo, que no le lleve la contraria
	var t := create_tween()
	t.tween_property(j, "volume_db", -60.0, Ajustes.f("radio_fundido_corte", FUNDIDO_CORTE))
	t.tween_callback(j.stop)
	j.set_meta("fundido", t)


## Si el reproductor se reutiliza mientras aun se esta apagando, el fundido
## viejo no puede callarlo a mitad del tema nuevo.
func _cancela_fundido(j: AudioStreamPlayer) -> void:
	_mata_meta(j, "fundido")
	_mata_meta(j, "entrada")


func _mata_meta(j: AudioStreamPlayer, clave: String) -> void:
	if j.has_meta(clave):
		var t: Tween = j.get_meta(clave)
		if t and t.is_valid():
			t.kill()
		j.remove_meta(clave)


## Arranca en la radio de la nave el segmento actual, en su punto.
func _reproduce() -> void:
	if _stream == null or not _audible():
		return
	var pos := posicion()
	var dur := float(_seg.get("duracion", 0)) / 1000.0
	if pos >= dur - 0.15:
		return
	var viejo := _jugadores[_activo]
	_activo = 1 - _activo
	var nuevo := _jugadores[_activo]
	_funde_y_para(viejo)
	_cancela_fundido(nuevo)
	nuevo.stop()
	nuevo.stream = _stream
	nuevo.play(pos)
	# Fundido cruzado entre temas: el que acaba se apaga (arriba) mientras
	# este sube. A la voz no: se comeria la primera silaba.
	if str(_seg.get("tipo", "")) == "musica":
		nuevo.volume_db = -30.0
		var t := create_tween()
		t.tween_property(nuevo, "volume_db", 0.0, 0.8)
		nuevo.set_meta("entrada", t)
	else:
		nuevo.volume_db = 0.0
	_sonando_id = str(_seg.get("id", ""))


func _audible() -> bool:
	return encendida and (en_nave or _de_fondo())


## A pie, en un sitio con radio de fondo y sin altavoz del mundo al lado.
func _de_fondo() -> bool:
	return not en_nave and AMBIENTES.has(ambiente) and not altavoz_cerca


# ---------------------------------------------------------------- archivos

func _url_base() -> String:
	var u := NetworkManager.server_url
	if u.begins_with("wss://"):
		return "https://" + u.substr(6)
	if u.begins_with("ws://"):
		return "http://" + u.substr(5)
	return u


## Baja (si no esta ya) `archivo` ("musica/x.mp3", "voz/h.mp3") y llama a
## `listo(ruta_local)`. Los temas llevan la duracion en el nombre local: si
## el admin cambia un tema por otro con el mismo nombre, no se oye el viejo.
func _descarga(archivo: String, duracion_ms: int, listo: Callable) -> void:
	var partes := archivo.split("/")
	if partes.size() != 2:
		return
	var local := CACHE + partes[0] + "_" + str(duracion_ms) + "_" + partes[1].validate_filename()
	if FileAccess.file_exists(local):
		listo.call(local)
		return
	if _descargando.has(local):
		_descargando[local].append(listo)
		return
	_descargando[local] = [listo]
	var http := HTTPRequest.new()
	http.download_file = local + ".part"
	http.timeout = 120.0
	add_child(http)
	_peticiones.append(http)
	http.request_completed.connect(func(resultado: int, codigo: int, _cab: PackedStringArray, _cuerpo: PackedByteArray):
		var esperan: Array = _descargando.get(local, [])
		_descargando.erase(local)
		_peticiones.erase(http)
		http.queue_free()
		if resultado != HTTPRequest.RESULT_SUCCESS or codigo != 200:
			DirAccess.remove_absolute(local + ".part")
			push_warning("Radio: no se pudo bajar " + archivo + " (" + str(resultado) + "/" + str(codigo) + ")")
			return
		DirAccess.rename_absolute(local + ".part", local)
		for c in esperan:
			c.call(local))
	var url := _url_base() + "/radio/" + partes[0] + "/" + partes[1].uri_encode()
	if http.request(url) != OK:
		_descargando.erase(local)
		http.queue_free()


func _carga_stream(ruta: String) -> AudioStream:
	var bytes := FileAccess.get_file_as_bytes(ruta)
	if bytes.is_empty():
		return null
	if ruta.to_lower().ends_with(".wav"):
		return AudioStreamWAV.load_from_buffer(bytes)
	var s := AudioStreamMP3.new()
	s.data = bytes
	return s


## Cada altavoz del mundo dice si el piloto lo tiene cerca (AltavozRadio.gd).
func marca_altavoz(altavoz: Node, cerca: bool) -> void:
	if cerca:
		_altavoces_cerca[altavoz] = true
	else:
		_altavoces_cerca.erase(altavoz)
	altavoz_cerca = not _altavoces_cerca.is_empty()


# ---------------------------------------------------------------- noticias en texto

## Lo llama MainManager con cada noticia de texto. Si la radio la va a
## contar, no se tapa la pantalla con el cartel: se espera al locutor y, si
## no llega, se enseña como siempre.
func noticia_de_texto(texto: String, info: Dictionary) -> void:
	if noticias == null:
		return
	# Lo que ya pasaba al entrar no se va a locutar ahora: cartel directo.
	if info.get("al_entrar", false) or not encendida:
		noticias.anuncia(texto)
		return
	var id := str(info.get("id", ""))
	if id != "" and _locutadas.has(id):
		return
	_pendientes.append({"id": id, "texto": texto, "t": Time.get_ticks_msec() / 1000.0})


# ---------------------------------------------------------------- cada fotograma

func _process(delta: float) -> void:
	_actualiza_senal(delta)
	_agacha = move_toward(_agacha, Ajustes.f("radio_agachada_db", -14.0) if agachada or agachada_locutor else 0.0, 40.0 * delta)
	var amb_db: float = float(AMBIENTES[ambiente]["db"]) + Ajustes.f("radio_fondo_pie_db", 0.0) if _de_fondo() else 0.0
	_ambiente_db = move_toward(_ambiente_db, amb_db, 20.0 * delta)
	AudioServer.set_bus_volume_db(_bus, volumen + _desvanece + _agacha + _ambiente_db)
	AudioServer.set_bus_mute(_bus, volumen <= VOLUMEN_MINIMO + 0.01)
	_actualiza_estatica()
	if _ded_cierra_en > 0.0 and Time.get_ticks_msec() / 1000.0 > _ded_cierra_en:
		_cierra_dedicatoria()

	# La radio de la nave: arranca o se calla segun se entre o se salga.
	var suena := _jugadores[_activo].playing
	if _audible():
		# Un segmento que termino solo se queda con su id: no se repite.
		if not suena and _stream != null and _sonando_id != str(_seg.get("id", "")):
			_reproduce()
	elif suena:
		_funde_y_para(_jugadores[_activo])
		_sonando_id = ""
	if musica and musica.has_method("cede"):
		musica.cede(_audible() and not _seg.is_empty() and str(_seg.get("tipo", "")) != "silencio")

	# Noticias en texto que el locutor no llego a contar.
	var t := Time.get_ticks_msec() / 1000.0
	for p in _pendientes.duplicate():
		if p["id"] != "" and _locutadas.has(p["id"]):
			_pendientes.erase(p)
		elif t - float(p["t"]) > Ajustes.f("radio_espera_locutor", ESPERA_LOCUTOR):
			_pendientes.erase(p)
			noticias.anuncia(p["texto"])

	_pinta_subtitulo()


# ---------------------------------------------------------------- subtitulo

func _monta_subtitulo() -> void:
	_capa = CanvasLayer.new()
	_capa.layer = 5
	add_child(_capa)
	_panel = PanelContainer.new()
	_panel.anchor_left = 0.5
	_panel.anchor_right = 0.5
	_panel.anchor_top = 1.0
	_panel.anchor_bottom = 1.0
	_panel.offset_left = -360
	_panel.offset_right = 360
	_panel.offset_top = -150
	_panel.offset_bottom = -96
	_panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	var estilo := StyleBoxFlat.new()
	estilo.bg_color = Color(0.02, 0.05, 0.04, 0.72)
	estilo.border_color = Color(0.55, 0.85, 0.6, 0.5)
	estilo.set_border_width_all(1)
	estilo.set_corner_radius_all(6)
	estilo.content_margin_left = 14
	estilo.content_margin_right = 14
	estilo.content_margin_top = 8
	estilo.content_margin_bottom = 8
	_panel.add_theme_stylebox_override("panel", estilo)
	_etiqueta = Label.new()
	_etiqueta.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_etiqueta.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_etiqueta.add_theme_color_override("font_color", Color(0.85, 1.0, 0.88))
	_etiqueta.add_theme_font_size_override("font_size", 16)
	_panel.add_child(_etiqueta)
	_panel.visible = false
	_capa.add_child(_panel)


func _pinta_subtitulo() -> void:
	var t := Time.get_ticks_msec() / 1000.0
	var texto := ""
	if t < _aviso_hasta:
		texto = tr("📻 Radio ") + ("encendida" if encendida else "apagada") + tr("  ·  [T]")
		if encendida and not _seg.is_empty() and str(_seg.get("tipo", "")) == "musica":
			texto += "\n♪ " + str(_seg.get("titulo", ""))
	elif (_audible() or (not en_nave and altavoz_cerca)) and str(_seg.get("tipo", "")) == "voz" \
			and posicion() < float(_seg.get("duracion", 0)) / 1000.0:
		texto = "📻 " + str(_seg.get("texto", ""))
	_panel.visible = texto != ""
	if texto != "" and _etiqueta.text != texto:
		_etiqueta.text = texto


# ---------------------------------------------------------------- sonido de radio

func _monta_efectos() -> void:
	# El bus puede venir de antes (recarga en caliente): no se duplican.
	for i in range(AudioServer.get_bus_effect_count(_bus) - 1, -1, -1):
		AudioServer.remove_bus_effect(_bus, i)
	_fx_alto = AudioEffectHighPassFilter.new()
	_fx_alto.cutoff_hz = Ajustes.f("radio_graves", PASO_ALTO_NAVE)
	_fx_bajo = AudioEffectLowPassFilter.new()
	_fx_bajo.cutoff_hz = Ajustes.f("radio_agudos", PASO_BAJO_NAVE)
	_fx_dist = AudioEffectDistortion.new()
	_fx_dist.mode = AudioEffectDistortion.MODE_OVERDRIVE
	_fx_dist.post_gain = -2.0
	_fx_dist.keep_hf_hz = 16000.0
	_fx_dist.drive = 0.1
	AudioServer.add_bus_effect(_bus, _fx_alto)
	AudioServer.add_bus_effect(_bus, _fx_bajo)
	AudioServer.add_bus_effect(_bus, _fx_dist)


## La estatica va en su propio bus: cuando la señal se desvanece baja la
## emision, no el ruido, que es justo lo que pasa en una radio de verdad.
func _monta_estatica() -> void:
	_bus_estatica = AudioServer.get_bus_index("RadioEstatica")
	if _bus_estatica == -1:
		_bus_estatica = AudioServer.bus_count
		AudioServer.add_bus(_bus_estatica)
		AudioServer.set_bus_name(_bus_estatica, "RadioEstatica")
		AudioServer.set_bus_send(_bus_estatica, "Master")
	var gen := AudioStreamGenerator.new()
	gen.mix_rate = ESTATICA_HZ
	gen.buffer_length = 0.2
	_estatica = AudioStreamPlayer.new()
	_estatica.stream = gen
	_estatica.bus = "RadioEstatica"
	_estatica.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(_estatica)


## Lo llama MainManager con cada estado de la nave propia. `datos`:
## curvatura, posada, atmosfera, combate (bool) y repetidor (distancia a la
## estacion o puerta estelar mas cercana; INF si no hay ninguna).
func pon_senal(datos: Dictionary) -> void:
	if NetworkManager.current_system_name != _nombre_sistema:
		_nombre_sistema = NetworkManager.current_system_name
		_seguridad = seguridad_de(_nombre_sistema)
	_interferencia_objetivo = interferencia_de(_seguridad, datos)


## La seguridad sale del nombre del sistema ("Jita (Seguridad 1.0 - ...)").
## Sin ella, un termino medio.
static func seguridad_de(nombre: String) -> float:
	var re := RegEx.new()
	re.compile("Seguridad\\s+(-?[0-9]+(?:[.,][0-9]+)?)")
	var m := re.search(nombre)
	if m == null:
		return 0.5
	return clampf(float(m.get_string(1).replace(",", ".")), -1.0, 1.0)


## Cuanta interferencia (0..0,95) hay con esta señal. Lejos de un
## repetidor -estacion o puerta- se pierde; en seguridad baja nadie cuida
## las antenas; un tiroteo mete ruido, y la curvatura casi se la come. En
## un planeta, las antenas de las ciudades la dejan limpia de distancia.
static func interferencia_de(seguridad: float, d: Dictionary) -> float:
	var i := (1.0 - clampf(seguridad, 0.0, 1.0)) * 0.3
	if not bool(d.get("posada", false)) and not bool(d.get("atmosfera", false)):
		i += smoothstep(2500.0, 12000.0, float(d.get("repetidor", INF))) * 0.4
	if bool(d.get("combate", false)):
		i += 0.2
	if bool(d.get("curvatura", false)):
		i += 0.55
	return clampf(i, 0.0, 0.95)


func _actualiza_senal(delta: float) -> void:
	var radio := en_nave or _de_fondo()
	var objetivo := 0.0
	if efecto and en_nave:
		objetivo = _interferencia_objetivo
	elif efecto and radio:
		objetivo = float(AMBIENTES[ambiente]["interferencia"])
	objetivo = clampf(objetivo * Ajustes.f("radio_interferencia", 1.0), 0.0, 0.98)
	# Se estropea deprisa y se arregla despacio: al salir de curvatura la
	# señal vuelve en un par de segundos, no de golpe.
	interferencia = move_toward(interferencia, objetivo, (0.9 if objetivo > interferencia else 0.35) * delta)
	if _fx_alto:
		AudioServer.set_bus_effect_enabled(_bus, 0, efecto)
		AudioServer.set_bus_effect_enabled(_bus, 1, efecto)
		AudioServer.set_bus_effect_enabled(_bus, 2, efecto and radio)
		if radio:
			_fx_alto.cutoff_hz = Ajustes.f("radio_graves", PASO_ALTO_NAVE)
			_fx_bajo.cutoff_hz = lerpf(Ajustes.f("radio_agudos", PASO_BAJO_NAVE), Ajustes.f("radio_agudos_interferencia", PASO_BAJO_INTERFERENCIA), interferencia)
			_fx_dist.drive = 0.1 + 0.35 * interferencia
		else:
			_fx_alto.cutoff_hz = PASO_ALTO_PIE
			_fx_bajo.cutoff_hz = PASO_BAJO_PIE
	# Desvanecimientos: cada poco se decide si la señal cae un poco. Mas a
	# menudo y mas hondo cuanta mas interferencia.
	_desvanece_t -= delta
	if _desvanece_t <= 0.0:
		_desvanece_t = randf_range(0.4, 2.0)
		_desvanece_objetivo = -randf() * 14.0 * interferencia * interferencia * Ajustes.f("radio_desvanecimientos", 1.0) if randf() < interferencia else 0.0
	_desvanece = move_toward(_desvanece, _desvanece_objetivo, 20.0 * delta)


## Rellena el generador de estatica: siseo filtrado y chasquidos sueltos,
## que abundan cuanto peor es la señal. Solo mientras suena la radio.
func _actualiza_estatica() -> void:
	# Tambien se aparta cuando hablan la IA o la torre: si no, el ruido les tapa.
	AudioServer.set_bus_volume_db(_bus_estatica, volumen + _ambiente_db + _agacha)
	AudioServer.set_bus_mute(_bus_estatica, volumen <= VOLUMEN_MINIMO + 0.01)
	var nivel := interferencia if (efecto and _audible() and _jugadores[_activo].playing) else 0.0
	if nivel < 0.02:
		if _estatica.playing:
			_estatica.stop()
		_gen = null
		return
	if not _estatica.playing:
		_estatica.play()
		_gen = _estatica.get_stream_playback() as AudioStreamGeneratorPlayback
	if _gen == null:
		return
	var cuanta := Ajustes.f("radio_estatica", 0.5)
	var siseo := (0.05 + 0.22 * nivel) * cuanta
	var prob := 0.0004 + 0.004 * nivel * nivel
	for i in _gen.get_frames_available():
		var w := randf() * 2.0 - 1.0
		_rosa = _rosa * 0.92 + w * 0.08
		if randf() < prob:
			_chasquido = (randf() * 0.6 + 0.3) * (1.0 if randf() < 0.5 else -1.0) * nivel * cuanta
		var v := (w * 0.35 + _rosa * 1.6) * siseo + _chasquido
		_chasquido *= 0.8
		_gen.push_frame(Vector2(v, v))


# ---------------------------------------------------------------- dedicatorias

func _monta_dedicatoria() -> void:
	_ded_panel = PanelContainer.new()
	_ded_panel.anchor_left = 0.5
	_ded_panel.anchor_right = 0.5
	_ded_panel.anchor_top = 0.14
	_ded_panel.anchor_bottom = 0.14
	_ded_panel.offset_left = -320
	_ded_panel.offset_right = 320
	var estilo := StyleBoxFlat.new()
	estilo.bg_color = Color(0.02, 0.05, 0.04, 0.9)
	estilo.border_color = Color(0.55, 0.85, 0.6, 0.7)
	estilo.set_border_width_all(1)
	estilo.set_corner_radius_all(6)
	estilo.set_content_margin_all(14)
	_ded_panel.add_theme_stylebox_override("panel", estilo)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 8)
	_ded_panel.add_child(col)
	var titulo := Label.new()
	titulo.text = "💌 Dedicatoria para la radio"
	titulo.add_theme_color_override("font_color", Color(0.85, 1.0, 0.88))
	titulo.add_theme_font_size_override("font_size", 18)
	col.add_child(titulo)
	var ayuda := Label.new()
	ayuda.text = "El locutor la leerá en antena, para todos. Una cada diez minutos.\n[Intro] enviar  ·  [Esc] cancelar"
	ayuda.add_theme_color_override("font_color", Color(0.6, 0.75, 0.66))
	ayuda.add_theme_font_size_override("font_size", 13)
	col.add_child(ayuda)
	_ded_campo = LineEdit.new()
	_ded_campo.max_length = Ajustes.i("radio_dedicatoria_largo", DEDICATORIA_MAX)
	_ded_campo.placeholder_text = "Para mi hermano, que vuelva pronto de Rens…"
	_ded_campo.text_submitted.connect(_envia_dedicatoria)
	_ded_campo.gui_input.connect(func(e: InputEvent):
		if e is InputEventKey and e.pressed and e.keycode == KEY_ESCAPE:
			_ded_campo.accept_event()
			_cierra_dedicatoria())
	col.add_child(_ded_campo)
	_ded_estado = Label.new()
	_ded_estado.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_ded_estado.add_theme_color_override("font_color", Color(1.0, 0.85, 0.5))
	col.add_child(_ded_estado)
	_ded_panel.visible = false
	_capa.add_child(_ded_panel)


func abre_dedicatoria() -> void:
	if _ded_panel.visible:
		return
	_ded_panel.visible = true
	_ded_estado.text = ""
	_ded_campo.text = ""
	_ded_campo.editable = true
	_ded_cierra_en = 0.0
	_ded_campo.grab_focus()


func _cierra_dedicatoria() -> void:
	_ded_cierra_en = 0.0
	_ded_campo.release_focus()
	_ded_panel.visible = false


func _envia_dedicatoria(texto: String) -> void:
	var t := texto.strip_edges()
	if t.length() < 4:
		_ded_estado.text = "Escribe algo un poco más largo."
		return
	NetworkManager.send_json({"type": "c_radio_dedicatoria", "texto": t})
	_ded_campo.editable = false
	_ded_estado.text = "Enviando a la emisora…"


func _al_responder_dedicatoria(info: Dictionary) -> void:
	if not _ded_panel.visible:
		return
	if bool(info.get("ok", false)):
		_ded_estado.text = "Recibida. El locutor la leerá entre dos temas."
		_ded_campo.release_focus()
		_ded_cierra_en = Time.get_ticks_msec() / 1000.0 + 3.0
	else:
		_ded_estado.text = str(info.get("motivo", "No se ha podido enviar."))
		_ded_campo.editable = true
		_ded_campo.grab_focus()


# ---------------------------------------------------------------- mandos

func alterna() -> void:
	encendida = not encendida
	_aviso_hasta = Time.get_ticks_msec() / 1000.0 + 2.5
	_guarda_ajustes()


func sube(db: float) -> void:
	volumen = clampf(volumen + db, VOLUMEN_MINIMO, VOLUMEN_MAXIMO)
	_guarda_ajustes()


func pon_volumen(db: float) -> void:
	volumen = clampf(db, VOLUMEN_MINIMO, VOLUMEN_MAXIMO)
	_guarda_ajustes()


func pon_efecto(si: bool) -> void:
	efecto = si
	_guarda_ajustes()


func _unhandled_input(evento: InputEvent) -> void:
	if not (evento is InputEventKey and evento.pressed and not evento.echo):
		return
	if evento.keycode == KEY_T and not evento.ctrl_pressed and not evento.alt_pressed:
		if evento.shift_pressed:
			abre_dedicatoria()
		else:
			alterna()
		get_viewport().set_input_as_handled()


func _guarda_ajustes() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("radio", "encendida", encendida)
	cfg.set_value("radio", "volumen", volumen)
	cfg.set_value("radio", "efecto", efecto)
	cfg.save(AJUSTES)


func _carga_ajustes() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(AJUSTES) != OK:
		return
	encendida = bool(cfg.get_value("radio", "encendida", true))
	volumen = clampf(float(cfg.get_value("radio", "volumen", VOLUMEN_POR_DEFECTO)), VOLUMEN_MINIMO, VOLUMEN_MAXIMO)
	efecto = bool(cfg.get_value("radio", "efecto", true))
