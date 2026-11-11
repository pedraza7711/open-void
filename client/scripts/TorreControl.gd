extends Node

# ============================================================
#  TORRE DE CONTROL
#
#  La voz de la torre de cada ciudad (Cintia, F5 voz "cintia"). Aqui no se
#  decide nada: lo decide server/torre/. Llega `s_torre` con las piezas
#  -el indicativo, la ciudad, la frase, el viento-, cada una con su audio,
#  y se dicen seguidas por RADIO: banda estrecha, algo de saturacion y el
#  chasquido del squelch al abrir y cerrar el microfono.
#
#  - Ctrl+T llama a la torre: pide pista o, posado, despegar. (T sola es la
#    radio de musica; Shift+T, la dedicatoria.)
#  - `estado` es lo ultimo que dijo el servidor (s_torre_estado): en que
#    ciudad se esta, si hay autorizacion o espera. Lo leen el pasillo de
#    aproximacion, el HUD del cristal y las pantallas.
#  - La torre manda: mientras habla, la IA de a bordo espera y la radio
#    baja.
# ============================================================

signal estado_cambio(estado: Dictionary)

const CACHE := "user://torre/"
const PAUSA_ENTRE_PIEZAS := 0.06
const VOLUMEN_DB := -2.0
# El volumen de la voz (torre_realce_db) y el del clic (torre_squelch_db)
# se afinan desde el mando de eventos (Ajustes.gd). El realce es la
# ganancia de salida del compresor: si se subiera la entrada, el compresor
# se lo comeria casi todo.

var estado: Dictionary = {}
# Lo ultimo que ha dicho, para los bancos.
var ultimo: Dictionary = {}

var _bus := -1
var _jugador: AudioStreamPlayer
var _squelch: AudioStreamPlayer
var _clic_abre: AudioStreamWAV
var _clic_cierra: AudioStreamWAV
var _cola: Array = []
var _pieza: Dictionary = {}
var _fin_pieza := 0.0
var _espera_hasta := 0.0
var _abierta := false          # el microfono de la torre esta abierto
var _ciudad := ""
var _frase_actual := ""
var _descargando: Dictionary = {}
var _ajustes_version := -1

var _capa: CanvasLayer
var _panel: PanelContainer
var _etiqueta: Label


func _ready() -> void:
	name = "TorreControl"
	add_to_group("torre")
	process_mode = Node.PROCESS_MODE_ALWAYS
	_bus = _crea_bus()
	_jugador = AudioStreamPlayer.new()
	_jugador.bus = "Torre"
	_jugador.volume_db = VOLUMEN_DB
	add_child(_jugador)
	_squelch = AudioStreamPlayer.new()
	_squelch.bus = "Torre"
	add_child(_squelch)
	_aplica_ajustes()
	_clic_abre = _ruido(0.09, 0.55, 2600.0)
	_clic_cierra = _ruido(0.16, 0.75, 1900.0)
	DirAccess.make_dir_recursive_absolute(CACHE)
	_monta_subtitulo()
	var red := get_node_or_null("/root/NetworkManager")
	if red and red.has_signal("torre"):
		red.torre.connect(_al_recibir)
		red.torre_estado.connect(_pon_estado)


## Volumen de la voz y del clic, del mando de eventos. El compresor es el
## cuarto efecto del bus (ver _crea_bus).
func _aplica_ajustes() -> void:
	_ajustes_version = Ajustes.version
	_squelch.volume_db = VOLUMEN_DB + Ajustes.f("torre_squelch_db", -9.5)
	var comp := AudioServer.get_bus_effect(_bus, 3) as AudioEffectCompressor
	if comp:
		comp.gain = Ajustes.f("torre_realce_db", 3.5)


## Banda de radio: sin graves ni agudos, un poco saturada y comprimida.
func _crea_bus() -> int:
	var idx := AudioServer.get_bus_index("Torre")
	if idx == -1:
		idx = AudioServer.bus_count
		AudioServer.add_bus(idx)
		AudioServer.set_bus_name(idx, "Torre")
		AudioServer.set_bus_send(idx, "Master")
	for i in range(AudioServer.get_bus_effect_count(idx) - 1, -1, -1):
		AudioServer.remove_bus_effect(idx, i)
	var alto := AudioEffectHighPassFilter.new()
	alto.cutoff_hz = 380.0
	var bajo := AudioEffectLowPassFilter.new()
	bajo.cutoff_hz = 3400.0
	var sat := AudioEffectDistortion.new()
	sat.mode = AudioEffectDistortion.MODE_CLIP
	sat.pre_gain = 6.0
	sat.drive = 0.18
	sat.post_gain = -5.0
	var comp := AudioEffectCompressor.new()
	comp.threshold = -18.0
	comp.ratio = 4.0
	var techo := AudioEffectHardLimiter.new()
	techo.ceiling_db = -0.8
	for e in [alto, bajo, sat, comp, techo]:
		AudioServer.add_bus_effect(idx, e)
	return idx


## Un golpe de estatica: ruido que cae, como el squelch al cortar.
func _ruido(seg: float, fuerza: float, tono: float) -> AudioStreamWAV:
	var hz := 22050
	var n := int(seg * hz)
	var datos := PackedByteArray()
	datos.resize(n * 2)
	var fase := 0.0
	for i in n:
		var t := float(i) / float(n)
		var env := (1.0 - t) * (1.0 - t)
		fase += tono / float(hz)
		var v := (randf() * 2.0 - 1.0) * 0.8 + sin(fase * TAU) * 0.35
		var s := int(clampf(v * env * fuerza, -1.0, 1.0) * 32000.0)
		datos.encode_s16(i * 2, s)
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = hz
	w.data = datos
	return w


# ---------------------------------------------------------------- lo que llega

func _pon_estado(e: Dictionary) -> void:
	if e == null:
		return
	estado = e
	estado_cambio.emit(estado)


func _al_recibir(info: Dictionary) -> void:
	var partes = info.get("partes", [])
	if info.get("estado") is Dictionary:
		_pon_estado(info["estado"])
	if not (partes is Array) or partes.is_empty():
		return
	ultimo = info
	_ciudad = str(info.get("ciudad", ""))
	# Lo nuevo de la torre sustituye a lo que quedaba por decir.
	_cola.clear()
	var textos: Array = []
	for p in partes:
		if p is Dictionary:
			textos.append(str(p.get("texto", "")))
	_frase_actual = " ".join(textos)
	for p in partes:
		if p is Dictionary:
			_cola.append({"texto": str(p.get("texto", "")), "archivo": str(p.get("archivo", "")),
				"duracion": float(p.get("duracion", 0)) / 1000.0, "stream": null, "listo": false})
	for p in _cola:
		_prepara(p)


## Llama a la torre (Ctrl+T, o el boton de la pantalla).
func llama() -> void:
	var red := get_node_or_null("/root/NetworkManager")
	if red:
		red.send_json({"type": "c_torre"})
	_squelch.stream = _clic_abre
	_squelch.play()


func _unhandled_input(evento: InputEvent) -> void:
	if not (evento is InputEventKey and evento.pressed and not evento.echo):
		return
	if evento.keycode == KEY_T and evento.ctrl_pressed and not evento.alt_pressed:
		llama()
		get_viewport().set_input_as_handled()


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
	http.timeout = 6.0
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
	if http.request(_url_base() + "/torre/" + archivo) != OK:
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
	var red := get_node_or_null("/root/NetworkManager")
	var u: String = str(red.server_url) if red else ""
	if u.begins_with("wss://"):
		return "https://" + u.substr(6)
	if u.begins_with("ws://"):
		return "http://" + u.substr(5)
	return u


# ---------------------------------------------------------------- cada fotograma

func _process(_delta: float) -> void:
	if _ajustes_version != Ajustes.version:
		_aplica_ajustes()
	var t := Time.get_ticks_msec() / 1000.0
	if not _pieza.is_empty() and t >= _fin_pieza:
		_pieza = {}
		_espera_hasta = t + PAUSA_ENTRE_PIEZAS
	if _pieza.is_empty() and not _cola.is_empty() and t >= _espera_hasta and _cola[0]["listo"]:
		if not _abierta:
			# Se abre el microfono: chasquido y un respiro antes de hablar.
			_abierta = true
			_squelch.stream = _clic_abre
			_squelch.play()
			_espera_hasta = t + 0.12
		else:
			_empieza(_cola.pop_front(), t)
	if _abierta and _pieza.is_empty() and _cola.is_empty() and t >= _espera_hasta:
		_abierta = false
		_squelch.stream = _clic_cierra
		_squelch.play()
	_pinta()


func _empieza(p: Dictionary, t: float) -> void:
	_pieza = p
	var s: AudioStream = p["stream"]
	var dur: float = p["duracion"]
	if s != null:
		_jugador.stream = s
		_jugador.play()
		dur = maxf(dur, s.get_length())
	else:
		dur = maxf(dur, 1.2)
	_fin_pieza = t + dur


## Esta hablando (o va a hablar ya): la IA espera y la radio baja.
func habla() -> bool:
	return _abierta or not _pieza.is_empty() or not _cola.is_empty()


## Lo que se esta diciendo ahora ("" si nada). Para los bancos.
func diciendo() -> String:
	return str(_pieza.get("texto", "")) if not _pieza.is_empty() else ""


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
	_panel.offset_left = -380
	_panel.offset_right = 380
	_panel.offset_top = -284
	_panel.offset_bottom = -228
	_panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	var estilo := StyleBoxFlat.new()
	estilo.bg_color = Color(0.02, 0.05, 0.07, 0.80)
	estilo.border_color = Color(0.45, 0.85, 1.0, 0.6)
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
	_etiqueta.add_theme_color_override("font_color", Color(0.72, 0.93, 1.0))
	_etiqueta.add_theme_font_size_override("font_size", 16)
	_panel.add_child(_etiqueta)
	_panel.visible = false
	_capa.add_child(_panel)


## Mientras el microfono esta abierto se ve la transmision entera, no solo
## la pieza: las piezas son trozos de una misma frase.
func _pinta() -> void:
	var texto := ""
	if _abierta or not _pieza.is_empty() or not _cola.is_empty():
		texto = tr("TORRE ") + (_ciudad.to_upper() + "  ▸  " if _ciudad != "" else "▸  ") + _frase_actual
	_panel.visible = texto != "" and _frase_actual != ""
	if _panel.visible and _etiqueta.text != texto:
		_etiqueta.text = texto
