extends Node

# ============================================================
#  IA DE LA NAVE
#
#  La voz de a bordo: comenta lo que le pasa al piloto (despegar, un misil,
#  la carga) con el caracter y las frases que decide el servidor
#  (server/ia_nave/). Aqui no se decide nada: llega `s_ia` con las piezas
#  -el dato y, a veces, el remate-, cada una con su audio de F5, y se
#  dicen una detras de otra.
#
#  - Cada pieza se baja una vez por HTTP (/ia/voz/...) y queda en
#    user://ia_nave/. Casi todas son fijas y se repiten, asi que tras un
#    rato de juego suenan sin esperar a nada.
#  - Si una pieza llega sin audio (F5 apagado), sale solo el subtitulo.
#  - Un aviso urgente corta lo que estuviera diciendo.
#  - Mientras habla, la radio baja: la IA manda en la cabina.
#  - El piloto elige cuanto habla (normal, callada, silenciada) y su volumen
#    en ajustes (F10). El nivel se le dice al servidor, que es quien lo
#    aplica y lo recuerda.
# ============================================================

const AJUSTES := "user://ia_nave.cfg"
const CACHE := "user://ia_nave/"
const VOLUMEN_POR_DEFECTO := -4.0
const NIVELES := ["normal", "callada", "silenciada"]
const PAUSA_ENTRE_PIEZAS := 0.25
# En combate habla mas alto (+8 dB de fabrica, x2.5 de amplitud) y, mientras
# habla, el ruido del combate (bus "Combate" de CombateFX.gd) baja: si no,
# los disparos, misiles y explosiones se la comen. Las dos cosas, y el
# volumen general de la voz, se afinan desde el mando de eventos
# (Ajustes.gd: ia_refuerzo_combate_db, ia_agache_combate_db, ia_realce_db).
# Por si el servidor aun no manda `combate`: los momentos del grupo Combate.
const MOMENTOS_COMBATE := ["ataque", "abatido", "recompensa", "escudo", "casco", "casco_critico",
	"misil_entrante", "misiles_salva", "misil_esquivado", "misil_impacto", "misil_propio",
	"misil_propio_acierto", "misil_propio_fallo", "sin_misiles", "criminal", "muerte", "reaparicion",
	"combate_entra", "torreta_abatido", "torreta_recompensa"]

var _agache_combate := 0.0

# Avisos de vuelo ya grabados en el cliente (AvisosVuelo.gd): terreno,
# suba, descenso... No pasan por el servidor: no pueden esperar a F5.
const AVISOS_DIR := "res://assets/sonidos/ia_avisos/"
var _avisos: Dictionary = {}

var nivel: String = "normal"
var volumen: float = VOLUMEN_POR_DEFECTO
# Lo ultimo que ha dicho, para los bancos.
var ultimo: Dictionary = {}

var _bus := -1
var _jugador: AudioStreamPlayer
var _cola: Array = []            # piezas por decir: {texto, archivo, duracion}
var _pieza: Dictionary = {}      # la que suena (o se enseña) ahora
var _fin_pieza := 0.0            # cuando acaba, en segundos de reloj
var _espera_hasta := 0.0         # pausa entre dato y remate
var _descargando: Dictionary = {}
var _gen := 0                    # sube al cortar: descargas viejas no suenan

var _capa: CanvasLayer
var _panel: PanelContainer
var _etiqueta: Label


func _ready() -> void:
	name = "IANave"
	add_to_group("ia_nave")
	process_mode = Node.PROCESS_MODE_ALWAYS
	_carga_ajustes()
	_bus = _crea_bus()
	_jugador = AudioStreamPlayer.new()
	_jugador.bus = "IANave"
	_jugador.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(_jugador)
	DirAccess.make_dir_recursive_absolute(CACHE)
	_monta_subtitulo()
	NetworkManager.ia_nave.connect(_al_recibir)
	NetworkManager.auth_success.connect(func(_n, _t): _manda_nivel())


## Un bus propio con un filtro muy suave de intercomunicador: que se oiga
## "dentro de la nave", pero limpio -es un aviso, no una emisora-.
func _crea_bus() -> int:
	var idx := AudioServer.get_bus_index("IANave")
	if idx == -1:
		idx = AudioServer.bus_count
		AudioServer.add_bus(idx)
		AudioServer.set_bus_name(idx, "IANave")
		AudioServer.set_bus_send(idx, "Master")
	for i in range(AudioServer.get_bus_effect_count(idx) - 1, -1, -1):
		AudioServer.remove_bus_effect(idx, i)
	var alto := AudioEffectHighPassFilter.new()
	alto.cutoff_hz = 160.0
	var bajo := AudioEffectLowPassFilter.new()
	bajo.cutoff_hz = 9000.0
	AudioServer.add_bus_effect(idx, alto)
	AudioServer.add_bus_effect(idx, bajo)
	# Con el refuerzo de combate la voz pasa de 0 dB: que no rasque.
	var techo := AudioEffectHardLimiter.new()
	techo.ceiling_db = -0.5
	AudioServer.add_bus_effect(idx, techo)
	return idx


# ---------------------------------------------------------------- avisos locales

## Dice uno de los avisos grabados (una variante al azar). `urgente` corta
## lo que estuviera diciendo. Respeta el nivel: silenciada no dice nada.
func aviso_local(clave: String, urgente: bool = false) -> void:
	if nivel == "silenciada":
		return
	if _avisos.is_empty():
		var txt := FileAccess.get_file_as_string(AVISOS_DIR + "avisos.json")
		var datos = JSON.parse_string(txt) if txt != "" else null
		if datos is Dictionary:
			_avisos = datos
	var lista = _avisos.get(clave, [])
	if not (lista is Array) or lista.is_empty():
		return
	var e: Dictionary = lista[randi() % lista.size()]
	var s: AudioStream = null
	var archivo = e.get("archivo")
	if archivo is String and archivo != "":
		var ruta: String = AVISOS_DIR + str(archivo)
		# Importado por el editor si lo esta; si no, leido tal cual.
		if ResourceLoader.exists(ruta):
			s = load(ruta) as AudioStream
		else:
			s = _carga(ProjectSettings.globalize_path(ruta))
	if urgente:
		_corta()
	ultimo = {"momento": clave, "partes": [{"texto": e.get("texto", "")}]}
	_cola.append({"texto": str(e.get("texto", "")), "archivo": "", "duracion": 0.0,
		"stream": s, "listo": true, "combate": urgente})


# ---------------------------------------------------------------- lo que llega

func _al_recibir(info: Dictionary) -> void:
	if nivel == "silenciada":
		return
	var partes = info.get("partes", [])
	if not (partes is Array) or partes.is_empty():
		return
	ultimo = info
	if bool(info.get("urgente", false)):
		_corta()
	var combate := bool(info.get("combate", false)) or str(info.get("momento", "")) in MOMENTOS_COMBATE
	for p in partes:
		if p is Dictionary:
			_cola.append({"texto": str(p.get("texto", "")), "archivo": str(p.get("archivo", "")),
				"duracion": float(p.get("duracion", 0)) / 1000.0, "stream": null, "listo": false,
				"combate": combate})
	# Se bajan ya todas: cuando le toque a la segunda, ya estara.
	for p in _cola:
		_prepara(p)


func _corta() -> void:
	_gen += 1
	_cola.clear()
	_pieza = {}
	_fin_pieza = 0.0
	_espera_hasta = 0.0
	if _jugador.playing:
		_jugador.stop()


## Deja la pieza lista para sonar: sin audio, lista ya (solo subtitulo).
func _prepara(p: Dictionary) -> void:
	if p["listo"]:
		return
	var archivo: String = p["archivo"]
	if archivo == "":
		p["listo"] = true
		return
	var local := CACHE + archivo.get_file().validate_filename()
	if FileAccess.file_exists(local):
		p["stream"] = _carga(local)
		p["listo"] = true
		return
	if _descargando.has(local):
		_descargando[local].append(p)
		return
	_descargando[local] = [p]
	var http := HTTPRequest.new()
	http.download_file = local + ".part"
	# Corto: si no llega, mejor el subtitulo a tiempo que la voz tarde.
	http.timeout = 8.0
	add_child(http)
	http.request_completed.connect(func(resultado: int, codigo: int, _c: PackedStringArray, _b: PackedByteArray):
		var esperan: Array = _descargando.get(local, [])
		_descargando.erase(local)
		http.queue_free()
		var ok := resultado == HTTPRequest.RESULT_SUCCESS and codigo == 200
		if ok:
			DirAccess.rename_absolute(local + ".part", local)
		else:
			DirAccess.remove_absolute(local + ".part")
		var s: AudioStream = _carga(local) if ok else null
		for q in esperan:
			q["stream"] = s
			q["listo"] = true)
	if http.request(_url_base() + "/ia/" + archivo) != OK:
		_descargando.erase(local)
		http.queue_free()
		p["listo"] = true


func _carga(ruta: String) -> AudioStream:
	var bytes := FileAccess.get_file_as_bytes(ruta)
	if bytes.is_empty():
		return null
	if ruta.to_lower().ends_with(".wav"):
		return AudioStreamWAV.load_from_buffer(bytes)
	var s := AudioStreamMP3.new()
	s.data = bytes
	return s


func _url_base() -> String:
	var u := NetworkManager.server_url
	if u.begins_with("wss://"):
		return "https://" + u.substr(6)
	if u.begins_with("ws://"):
		return "http://" + u.substr(5)
	return u


# ---------------------------------------------------------------- cada fotograma

func _process(_delta: float) -> void:
	AudioServer.set_bus_volume_db(_bus, volumen + Ajustes.f("ia_realce_db", 0.0))
	AudioServer.set_bus_mute(_bus, volumen <= -39.9)
	var t := Time.get_ticks_msec() / 1000.0
	# Acaba una pieza: un respiro antes de la siguiente (el remate).
	if not _pieza.is_empty() and t >= _fin_pieza:
		_pieza = {}
		_espera_hasta = t + PAUSA_ENTRE_PIEZAS
	var habla := not _pieza.is_empty()
	# La torre manda en la frecuencia: mientras habla, la IA espera.
	var torre := get_tree().get_first_node_in_group("torre")
	var torre_habla: bool = torre != null and torre.habla()
	if not habla and not torre_habla and not _cola.is_empty() and t >= _espera_hasta and _cola[0]["listo"]:
		_empieza(_cola.pop_front(), t)
		habla = true
	# La radio baja mientras hay algo que decir.
	var radio := get_tree().get_first_node_in_group("radio")
	if radio and "agachada" in radio:
		radio.agachada = habla or not _cola.is_empty() or torre_habla
	# Y el combate baja mientras dice algo de combate.
	var bus_combate := AudioServer.get_bus_index("Combate")
	if bus_combate != -1:
		var objetivo := Ajustes.f("ia_agache_combate_db", -10.0) if habla and _pieza.get("combate", false) else 0.0
		_agache_combate = move_toward(_agache_combate, objetivo, 40.0 * _delta)
		AudioServer.set_bus_volume_db(bus_combate, _agache_combate)
	_pinta(habla)


func _empieza(p: Dictionary, t: float) -> void:
	_pieza = p
	var s: AudioStream = p["stream"]
	var dur: float = p["duracion"]
	if s != null:
		_jugador.stream = s
		_jugador.volume_db = Ajustes.f("ia_refuerzo_combate_db", 8.0) if p.get("combate", false) else 0.0
		_jugador.play()
		dur = maxf(dur, s.get_length())
	else:
		dur = maxf(dur, 1.5)
	_fin_pieza = t + dur


# ---------------------------------------------------------------- subtitulo

func _monta_subtitulo() -> void:
	_capa = CanvasLayer.new()
	_capa.layer = 6
	add_child(_capa)
	_panel = PanelContainer.new()
	_panel.anchor_left = 0.5
	_panel.anchor_right = 0.5
	_panel.anchor_top = 1.0
	_panel.anchor_bottom = 1.0
	_panel.offset_left = -360
	_panel.offset_right = 360
	_panel.offset_top = -214
	_panel.offset_bottom = -160
	_panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	var estilo := StyleBoxFlat.new()
	estilo.bg_color = Color(0.06, 0.04, 0.02, 0.78)
	estilo.border_color = Color(1.0, 0.72, 0.35, 0.6)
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
	_etiqueta.add_theme_color_override("font_color", Color(1.0, 0.86, 0.62))
	_etiqueta.add_theme_font_size_override("font_size", 16)
	_panel.add_child(_etiqueta)
	_panel.visible = false
	_capa.add_child(_panel)


func _pinta(habla: bool) -> void:
	var texto := (tr("IA  ▸  ") + str(_pieza.get("texto", ""))) if habla else ""
	_panel.visible = texto != ""
	if texto != "" and _etiqueta.text != texto:
		_etiqueta.text = texto


## Lo que se esta diciendo ahora ("" si nada). Para los bancos.
func diciendo() -> String:
	return str(_pieza.get("texto", "")) if not _pieza.is_empty() else ""


# ---------------------------------------------------------------- ajustes

func pon_nivel(n: String) -> void:
	if not n in NIVELES:
		return
	nivel = n
	if n == "silenciada":
		_corta()
	_guarda_ajustes()
	_manda_nivel()


func pon_volumen(db: float) -> void:
	volumen = clampf(db, -40.0, 0.0)
	_guarda_ajustes()


func _manda_nivel() -> void:
	NetworkManager.send_json({"type": "c_ia_nivel", "nivel": nivel})


func _guarda_ajustes() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("ia", "nivel", nivel)
	cfg.set_value("ia", "volumen", volumen)
	cfg.save(AJUSTES)


func _carga_ajustes() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(AJUSTES) != OK:
		return
	var n := str(cfg.get_value("ia", "nivel", "normal"))
	nivel = n if n in NIVELES else "normal"
	volumen = clampf(float(cfg.get_value("ia", "volumen", VOLUMEN_POR_DEFECTO)), -40.0, 0.0)
