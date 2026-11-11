extends Control

# ============================================================
#  MONTAJE DEL DIRECTOR: LO QUE VA ENCIMA DE LA IMAGEN, Y LA VOZ
#
#  Fase 3 del modo director. Una capa sobre la imagen del modo foto (no se
#  esconde al rodar: es parte del plano) con:
#    - bandas de cine (2,39:1, 2:1, 1,85:1), que se ven tambien al encuadrar;
#    - el negro de los fundidos de entrada y salida de cada plano;
#    - rotulos (titulos, nombres, frases) con su aparicion y desaparicion;
#    - el subtitulo de la voz en off.
#  Lo que se ve en cada instante lo dice AnimaticaCurva.montaje_de_plano: la
#  vista previa y el render a fotogramas fijos dan lo mismo.
#
#  VOZ EN OFF: el texto de cada plano se convierte en audio con el F5-TTS
#  local (D:\FASE8 VOICE, puerto 8000, el de la radio) y se guarda en
#  user://animaticas/voz/; la animatica apunta al archivo y a lo que dura.
#  Al reproducir, suena desde su segundo del plano.
# ============================================================

const C := preload("res://scripts/AnimaticaCurva.gd")

const F5 := "http://127.0.0.1:8000/v1/audio/speech"
const F5_SALUD := "http://127.0.0.1:8000/health"
const CARPETA_VOZ := "user://animaticas/voz"
const VOZ_DE_SERIE := "radio_locutor"

var _banda_arriba: ColorRect = null
var _banda_abajo: ColorRect = null
var _negro: ColorRect = null
var _rotulos: Array = []         # Labels reutilizados
var _sub: Label = null
var _audio: AudioStreamPlayer = null
var _audio_clave := ""
var bandas := 0.0
# El fotograma magenta del render (RodajeRender.gd): encima de todo lo del montaje.
var _claqueta: ColorRect = null


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_negro = _rect()
	_banda_arriba = _rect()
	_banda_abajo = _rect()
	_negro.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_negro.visible = false
	_sub = _etiqueta(30)
	_sub.anchor_left = 0.1
	_sub.anchor_right = 0.9
	_sub.anchor_top = 0.80
	_sub.anchor_bottom = 0.93
	_sub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_sub.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	_sub.add_theme_color_override("font_color", Color(1.0, 0.95, 0.80))
	_audio = AudioStreamPlayer.new()
	add_child(_audio)
	_claqueta = ColorRect.new()
	_claqueta.color = Color(1.0, 0.0, 1.0)
	_claqueta.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_claqueta.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_claqueta.visible = false
	add_child(_claqueta)
	resized.connect(_coloca_bandas)
	limpia()


func _rect() -> ColorRect:
	var r := ColorRect.new()
	r.color = Color.BLACK
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(r)
	return r


func _etiqueta(tam: int) -> Label:
	var l := Label.new()
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", tam)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
	l.add_theme_constant_override("outline_size", maxi(4, tam / 6))
	l.visible = false
	add_child(l)
	return l


func pon_bandas(ratio: float) -> void:
	bandas = ratio
	_coloca_bandas()


func _coloca_bandas() -> void:
	var tam := get_viewport_rect().size
	var h := C.banda(bandas, tam.x / maxf(tam.y, 1.0))
	_banda_arriba.visible = h > 0.0
	_banda_abajo.visible = h > 0.0
	_banda_arriba.anchor_left = 0.0
	_banda_arriba.anchor_right = 1.0
	_banda_arriba.anchor_top = 0.0
	_banda_arriba.anchor_bottom = h
	_banda_abajo.anchor_left = 0.0
	_banda_abajo.anchor_right = 1.0
	_banda_abajo.anchor_top = 1.0 - h
	_banda_abajo.anchor_bottom = 1.0
	for r in [_banda_arriba, _banda_abajo]:
		(r as ColorRect).offset_left = 0
		(r as ColorRect).offset_right = 0
		(r as ColorRect).offset_top = 0
		(r as ColorRect).offset_bottom = 0


# Pinta el montaje de un plano en su instante tl.
func pinta(plano: Dictionary, tl: float) -> void:
	var m := C.montaje_de_plano(plano, tl)
	var negro := float(m["negro"])
	_negro.visible = negro > 0.001
	_negro.color = Color(0, 0, 0, negro)
	var rot: Array = m["rotulos"]
	while _rotulos.size() < rot.size():
		_rotulos.append(_etiqueta(42))
	var h := C.banda(bandas, get_viewport_rect().size.x / maxf(get_viewport_rect().size.y, 1.0))
	for k in range(_rotulos.size()):
		var l: Label = _rotulos[k]
		if k >= rot.size():
			l.visible = false
			continue
		var r: Dictionary = rot[k]
		l.visible = true
		l.text = str(r["texto"])
		l.add_theme_font_size_override("font_size", int(r["tam"]))
		l.add_theme_constant_override("outline_size", maxi(4, int(r["tam"]) / 6))
		l.modulate.a = float(r["alfa"])
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT if str(r["pos"]) == "abajo_izq" else HORIZONTAL_ALIGNMENT_CENTER
		l.anchor_left = 0.06
		l.anchor_right = 0.94
		match str(r["pos"]):
			"centro":
				l.anchor_top = 0.40
				l.anchor_bottom = 0.60
				l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			"arriba":
				l.anchor_top = h + 0.04
				l.anchor_bottom = h + 0.20
				l.vertical_alignment = VERTICAL_ALIGNMENT_TOP
			_:
				l.anchor_top = 0.62 - h
				l.anchor_bottom = 0.96 - h
				l.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
		l.offset_left = 0
		l.offset_right = 0
		l.offset_top = 0
		l.offset_bottom = 0
	var sub := str(m["subtitulo"])
	_sub.visible = sub != ""
	_sub.text = sub
	_sub.anchor_top = 0.78 - h
	_sub.anchor_bottom = 0.95 - h


func claqueta(si: bool) -> void:
	_claqueta.visible = si
	move_child(_claqueta, get_child_count() - 1)


func limpia() -> void:
	_negro.visible = false
	for l in _rotulos:
		(l as Label).visible = false
	_sub.visible = false
	para_voz()


# ------------------------------------------------------------
#  Voz en off
# ------------------------------------------------------------

# Hace sonar la voz de un plano en su instante tl (si toca), desde donde vaya.
func voz(plano: Dictionary, tl: float, clave: String) -> void:
	var v: Dictionary = plano.get("montaje", {}).get("voz", {})
	var archivo := str(v.get("archivo", ""))
	if archivo == "" or not FileAccess.file_exists(archivo):
		return
	var desde := float(v.get("desde", 0.0))
	var dura := float(v.get("dura", 0.0))
	var dentro := tl >= desde and tl < desde + dura
	if not dentro:
		if _audio_clave == clave:
			para_voz()
		return
	if _audio_clave == clave and _audio.playing:
		return
	var s := AudioStreamWAV.load_from_file(archivo)
	if s == null:
		return
	_audio.stream = s
	_audio.play(tl - desde)
	_audio_clave = clave


func para_voz() -> void:
	if _audio:
		_audio.stop()
	_audio_clave = ""


static func archivo_de(texto: String, voz_id: String) -> String:
	return "%s/%s.wav" % [CARPETA_VOZ, (voz_id + "|" + texto).sha1_text().substr(0, 16)]


# Pide al F5 el audio de la voz de un plano. Rellena voz.archivo y voz.dura y llama
# a `listo(ok: bool, motivo: String)`. Si ya estaba generado, no lo pide otra vez.
func genera_voz(voz_d: Dictionary, listo: Callable) -> void:
	var texto := str(voz_d.get("texto", "")).strip_edges()
	if texto == "":
		listo.call(false, "Sin texto")
		return
	var voz_id := str(voz_d.get("voz", VOZ_DE_SERIE))
	var archivo := archivo_de(texto, voz_id)
	if FileAccess.file_exists(archivo):
		_rellena(voz_d, archivo)
		listo.call(true, "")
		return
	DirAccess.make_dir_recursive_absolute(CARPETA_VOZ)
	# Primero, si esta encendido: con el F5 apagado una peticion no falla, espera al tiempo
	# limite (y generar una frase puede tardar medio minuto).
	var salud := HTTPRequest.new()
	salud.timeout = 3.0
	add_child(salud)
	salud.request_completed.connect(func(res: int, cod: int, _h: PackedStringArray, _c: PackedByteArray):
		salud.queue_free()
		if res != HTTPRequest.RESULT_SUCCESS or cod != 200:
			listo.call(false, "El F5 no contesta: arráncalo con D:\\FASE8 VOICE\\start_server.bat")
			return
		_pide_voz(texto, voz_id, archivo, voz_d, listo))
	if salud.request(F5_SALUD) != OK:
		salud.queue_free()
		listo.call(false, "No se pudo llamar al F5")


func _pide_voz(texto: String, voz_id: String, archivo: String, voz_d: Dictionary, listo: Callable) -> void:
	var http := HTTPRequest.new()
	http.timeout = 120.0
	add_child(http)
	http.request_completed.connect(func(res: int, cod: int, _h: PackedStringArray, cuerpo: PackedByteArray):
		http.queue_free()
		if res != HTTPRequest.RESULT_SUCCESS or cod != 200 or cuerpo.size() < 100:
			listo.call(false, "El F5 no contesta (¿está arrancado? D:\\FASE8 VOICE\\start_server.bat)" if res != HTTPRequest.RESULT_SUCCESS
				else "El F5 respondió %d" % cod)
			return
		var f := FileAccess.open(archivo, FileAccess.WRITE)
		f.store_buffer(cuerpo)
		f.close()
		_rellena(voz_d, archivo)
		listo.call(true, ""))
	var cuerpo := JSON.stringify({"engine": "f5-spanish", "input": texto, "voice": voz_id, "response_format": "wav"})
	var err := http.request(F5, ["Content-Type: application/json; charset=utf-8"], HTTPClient.METHOD_POST, cuerpo)
	if err != OK:
		http.queue_free()
		listo.call(false, "No se pudo llamar al F5 (%d)" % err)


func _rellena(voz_d: Dictionary, archivo: String) -> void:
	voz_d["archivo"] = archivo
	var s := AudioStreamWAV.load_from_file(archivo)
	voz_d["dura"] = s.get_length() if s != null else maxf(1.5, str(voz_d.get("texto", "")).length() / 14.0)
