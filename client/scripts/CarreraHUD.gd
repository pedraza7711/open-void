extends CanvasLayer

# ============================================================
#  CARRERAS DE SPEEDERS: LO QUE VE EL PILOTO
#
#  Uno para todo el juego (lo crea el primer CircuitoCarreras que se monta).
#  Cerca de un circuito (montado en el speeder o a pie), una franja dice cual
#  es y su record; [B] abre el panel:
#
#    - el circuito: categoria, largo, vueltas, records y tu mejor vuelta;
#    - lo que hay en marcha: inscripcion abierta (y cuanto falta), la bolsa,
#      la cuota de cada piloto, o la carrera corriendo;
#    - inscribirse (montado y junto a la linea; cuesta la cuota), vuelta
#      cronometrada (gratis) o retirarse;
#    - apostar a un piloto (100, 500 o 1000 CR) mientras la inscripcion esta
#      abierta; quien corre no apuesta.
#
#  Inscrito, el marcador: semaforo y cuenta atras, posicion, vuelta, tiempo,
#  ultima y mejor vuelta, la siguiente puerta (con flecha y distancia; en el
#  circuito se pone verde), la clasificacion en vivo y, al final, la tabla de
#  resultados. Y pone el speeder en modo carrera (sin esquiva automatica).
#
#  No decide nada: lo que vale (tiempos, puertas, premios) lo dice el
#  servidor (server/carreras_juego.js).
# ============================================================

const TECLA := KEY_B
const INFO_CADA := 1.5

var _red: Node = null
var _franja: Label = null
var _panel: PanelContainer = null
var _panel_txt: RichTextLabel = null
var _botones: VBoxContainer = null
var _apuestas_box: VBoxContainer = null
var _marcador: PanelContainer = null
var _marcador_txt: RichTextLabel = null
var _grande: Label = null
var _flecha: Control = null
var _resultados: PanelContainer = null
var _resultados_txt: RichTextLabel = null

## El circuito junto al que se esta (entrada de CircuitoCarreras) y su nodo.
var circuito: Dictionary = {}
var _cc: Node = null
var _info: Dictionary = {}
var _info_t := 0.0
var _abierto := false
var _raton_antes := Input.MOUSE_MODE_VISIBLE
var _grande_t := 0.0
var _resultados_t := 0.0
## Mis datos en la carrera en marcha (fila de s_carrera_estado), o [].
var yo: Array = []
var _sesion: Dictionary = {}
var _reloj_base := 0.0
var _reloj_t := 0.0
var _vuelta_vista := -1
var _inicio_vuelta := 0.0
var ultima_vuelta := 0.0
var mejor_vuelta := 0.0
var _puerta := -1
var _hueco := -1


func _ready() -> void:
	name = "CarreraHUD"
	layer = 5
	_red = get_node_or_null("/root/NetworkManager")
	if _red:
		_red.carrera.connect(_al_mensaje)
		_red.carrera_evento.connect(_al_evento)
		_red.carrera_fin.connect(_al_fin)
	_monta_ui()


func _estilo(borde: Color) -> StyleBoxFlat:
	var e := StyleBoxFlat.new()
	e.bg_color = Color(0.04, 0.04, 0.06, 0.86)
	e.border_color = borde
	e.set_border_width_all(1)
	e.set_corner_radius_all(4)
	e.set_content_margin_all(10)
	return e


func _monta_ui() -> void:
	_franja = Label.new()
	_franja.anchor_left = 0.5
	_franja.anchor_right = 0.5
	_franja.offset_left = -420.0
	_franja.offset_right = 420.0
	_franja.offset_top = 34.0
	_franja.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_franja.add_theme_color_override("font_color", Color(1.0, 0.86, 0.45))
	_franja.add_theme_color_override("font_outline_color", Color(0, 0, 0))
	_franja.add_theme_constant_override("outline_size", 5)
	_franja.add_theme_font_size_override("font_size", 15)
	_franja.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_franja.visible = false
	add_child(_franja)

	_panel = PanelContainer.new()
	_panel.add_theme_stylebox_override("panel", _estilo(Color(1.0, 0.7, 0.2, 0.9)))
	_panel.anchor_left = 0.5
	_panel.anchor_right = 0.5
	_panel.anchor_top = 0.5
	_panel.anchor_bottom = 0.5
	_panel.offset_left = -330.0
	_panel.offset_right = 330.0
	_panel.offset_top = -270.0
	_panel.offset_bottom = 270.0
	_panel.visible = false
	add_child(_panel)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 8)
	_panel.add_child(col)
	_panel_txt = RichTextLabel.new()
	_panel_txt.bbcode_enabled = true
	_panel_txt.fit_content = true
	_panel_txt.scroll_active = false
	_panel_txt.custom_minimum_size = Vector2(620, 120)
	_panel_txt.add_theme_font_size_override("normal_font_size", 14)
	_panel_txt.add_theme_font_size_override("bold_font_size", 15)
	col.add_child(_panel_txt)
	_apuestas_box = VBoxContainer.new()
	_apuestas_box.add_theme_constant_override("separation", 3)
	col.add_child(_apuestas_box)
	_botones = VBoxContainer.new()
	col.add_child(_botones)

	_marcador = PanelContainer.new()
	_marcador.add_theme_stylebox_override("panel", _estilo(Color(0.3, 0.9, 1.0, 0.8)))
	_marcador.anchor_left = 1.0
	_marcador.anchor_right = 1.0
	_marcador.offset_left = -300.0
	_marcador.offset_right = -14.0
	_marcador.offset_top = 90.0
	_marcador.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_marcador.visible = false
	add_child(_marcador)
	_marcador_txt = RichTextLabel.new()
	_marcador_txt.bbcode_enabled = true
	_marcador_txt.fit_content = true
	_marcador_txt.scroll_active = false
	_marcador_txt.custom_minimum_size = Vector2(270, 60)
	_marcador_txt.add_theme_font_size_override("normal_font_size", 14)
	_marcador_txt.add_theme_font_size_override("bold_font_size", 22)
	_marcador_txt.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_marcador.add_child(_marcador_txt)

	_grande = Label.new()
	_grande.anchor_left = 0.5
	_grande.anchor_right = 0.5
	_grande.anchor_top = 0.3
	_grande.offset_left = -400.0
	_grande.offset_right = 400.0
	_grande.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_grande.add_theme_font_size_override("font_size", 56)
	_grande.add_theme_color_override("font_outline_color", Color(0, 0, 0))
	_grande.add_theme_constant_override("outline_size", 10)
	_grande.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_grande.visible = false
	add_child(_grande)

	_flecha = Control.new()
	_flecha.anchor_left = 0.5
	_flecha.anchor_right = 0.5
	_flecha.offset_left = -40.0
	_flecha.offset_right = 40.0
	_flecha.offset_top = 70.0
	_flecha.offset_bottom = 150.0
	_flecha.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_flecha.visible = false
	_flecha.draw.connect(_dibuja_flecha)
	add_child(_flecha)

	_resultados = PanelContainer.new()
	_resultados.add_theme_stylebox_override("panel", _estilo(Color(1.0, 0.85, 0.3, 0.95)))
	_resultados.anchor_left = 0.5
	_resultados.anchor_right = 0.5
	_resultados.anchor_top = 0.5
	_resultados.anchor_bottom = 0.5
	_resultados.offset_left = -300.0
	_resultados.offset_right = 300.0
	_resultados.offset_top = -200.0
	_resultados.offset_bottom = 200.0
	_resultados.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_resultados.visible = false
	add_child(_resultados)
	_resultados_txt = RichTextLabel.new()
	_resultados_txt.bbcode_enabled = true
	_resultados_txt.fit_content = true
	_resultados_txt.scroll_active = false
	_resultados_txt.custom_minimum_size = Vector2(560, 100)
	_resultados_txt.add_theme_font_size_override("normal_font_size", 14)
	_resultados_txt.add_theme_font_size_override("bold_font_size", 18)
	_resultados_txt.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_resultados.add_child(_resultados_txt)


# ------------------------------------------------------------
#  Donde esta uno
# ------------------------------------------------------------

func _speeder() -> Node3D:
	return get_tree().get_first_node_in_group("speeder_montado") as Node3D


## La posicion del piloto: montado, a pie, o la camara.
func _donde() -> Vector3:
	var sp := _speeder()
	if sp:
		return sp.global_position
	for p in get_tree().get_nodes_in_group("piloto_a_pie"):
		if p is Node3D and (p as Node3D).is_visible_in_tree() and (p as Node).can_process():
			return (p as Node3D).global_position
	var cam := get_viewport().get_camera_3d()
	return cam.global_position if cam else Vector3.INF


func _mi_id() -> String:
	return "j" + str(_red.get("local_player_id")) if _red else ""


func _main() -> Node:
	return get_tree().root.get_node_or_null("Main")


# ------------------------------------------------------------
#  Cada fotograma
# ------------------------------------------------------------

func _process(delta: float) -> void:
	var pos := _donde()
	circuito = {}
	_cc = null
	if pos != Vector3.INF:
		for cc in get_tree().get_nodes_in_group("circuitos_carreras"):
			var e: Dictionary = cc.circuito_en(pos, 500.0)
			if not e.is_empty():
				circuito = e
				_cc = cc
				break
	var cerca := not circuito.is_empty()
	var sp := _speeder()
	var ahora := Time.get_ticks_msec() / 1000.0
	# Mi carrera: la fila con mi id en el estado de este circuito.
	yo = []
	_sesion = {}
	if cerca:
		_sesion = _cc.estado_de(circuito)
		for p in _sesion.get("pilotos", []):
			if str(p[0]) == _mi_id():
				yo = p
	var corriendo := not yo.is_empty() and str(yo[8]) in ["parrilla", "corre", "lanzado"]
	if sp and "modo_carrera" in sp:
		sp.modo_carrera = corriendo
	if not corriendo:
		_hueco = -1
	_franja.visible = cerca and not _abierto and not corriendo
	if _franja.visible:
		_franja.text = _texto_franja(sp != null)
	if _abierto and not cerca:
		_cierra()
	if _abierto and ahora - _info_t > INFO_CADA:
		_pide_info()
	_actualiza_marcador(corriendo, delta, ahora, sp)
	if _grande.visible and ahora > _grande_t:
		_grande.visible = false
	if _resultados.visible and ahora > _resultados_t:
		_resultados.visible = false


func _texto_franja(montado: bool) -> String:
	var c: Dictionary = circuito["datos"]
	var pl: Dictionary = c.get("plano", {})
	var t := tr("🏁 %s · %s") % [str(c.get("nombre", "")), str(pl.get("categoriaNombre", ""))]
	var rec: Dictionary = (c.get("records", {}) as Dictionary).get("vuelta", {})
	if not rec.is_empty():
		t += tr(" · récord %s (%s)") % [_tiempo(float(rec.get("t", 0))), str(rec.get("nombre", ""))]
	var fase := str(_sesion.get("estado", ""))
	if fase == "inscripcion":
		t += tr(" · ¡inscripción abierta! sale en %d s") % int(ceil(float(_sesion.get("quedan", 0)) / 1000.0))
	elif fase in ["salida", "corriendo"]:
		t += " · carrera en marcha"
	t += "   [B] carreras y apuestas"
	if not montado:
		t += " (para correr, en speeder)"
	return t


func _unhandled_input(ev: InputEvent) -> void:
	if not (ev is InputEventKey and ev.pressed and not ev.echo):
		return
	if ev.keycode == TECLA and not circuito.is_empty():
		var foco := get_viewport().gui_get_focus_owner()
		if foco is LineEdit or foco is TextEdit:
			return
		if _abierto:
			_cierra()
		else:
			_abre()
		get_viewport().set_input_as_handled()
	elif ev.keycode == KEY_ESCAPE and _abierto:
		_cierra()
		get_viewport().set_input_as_handled()


# ------------------------------------------------------------
#  El panel
# ------------------------------------------------------------

func abre() -> void:
	_abre()


func _abre() -> void:
	_abierto = true
	_panel.visible = true
	_raton_antes = Input.mouse_mode
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_pide_info()
	_pinta_panel()


func _cierra() -> void:
	_abierto = false
	_panel.visible = false
	if _raton_antes == Input.MOUSE_MODE_CAPTURED:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _pide_info() -> void:
	_info_t = Time.get_ticks_msec() / 1000.0
	if _red and not circuito.is_empty():
		_red.send_json({"type": "c_carrera_info", "circuitoId": str((circuito["datos"] as Dictionary).get("id", ""))})


func inscribe(modo: String = "carrera") -> void:
	if _red and not circuito.is_empty():
		_red.send_json({"type": "c_carrera_inscribe", "circuitoId": str((circuito["datos"] as Dictionary).get("id", "")), "modo": modo})


func apuesta(piloto: String, cantidad: int) -> void:
	if _red and not circuito.is_empty():
		_red.send_json({"type": "c_carrera_apuesta", "circuitoId": str((circuito["datos"] as Dictionary).get("id", "")),
			"piloto": piloto, "cantidad": cantidad})


func retira() -> void:
	if _red:
		_red.send_json({"type": "c_carrera_retira"})


func _pinta_panel() -> void:
	if circuito.is_empty():
		return
	var c: Dictionary = circuito["datos"]
	var pl: Dictionary = c.get("plano", {})
	var t := tr("[b]🏁 %s[/b]\n") % str(c.get("nombre", ""))
	t += tr("Categoría %d · %s · pista de %.1f km · %d vueltas · %d m de ancho\n") % [int(pl.get("categoria", 1)),
		str(pl.get("categoriaNombre", "")), float(pl.get("largo", 0)) / 1000.0, int(pl.get("vueltas", 1)), int(pl.get("ancho", 0))]
	var recs: Dictionary = _info.get("records", c.get("records", {}))
	var rv: Dictionary = recs.get("vuelta", {})
	t += tr("Récord de vuelta: %s\n") % ((tr("%s — %s") % [_tiempo(float(rv.get("t", 0))), str(rv.get("nombre", ""))]) if not rv.is_empty() else "sin récord")
	if float(_info.get("mejorMia", 0)) > 0.0:
		t += tr("Tu mejor vuelta: %s\n") % _tiempo(float(_info["mejorMia"]))
	t += tr("Carreras corridas aquí: %d · cuota %d CR · patrocinio %d CR\n") % [int(_info.get("carreras", c.get("carreras", 0))),
		int(_info.get("cuota", pl.get("cuota", 0))), int(_info.get("patrocinio", 0))]
	var ses: Dictionary = _info.get("sesion", {}) if _info.get("sesion") is Dictionary else {}
	var fase := str(ses.get("estado", ""))
	if fase == "inscripcion":
		t += tr("\n[color=#ffd36a]Inscripción abierta: sale en %d s · bolsa %d CR[/color]\n") % [int(ceil(float(ses.get("quedan", 0)) / 1000.0)), int(ses.get("bolsa", 0))]
	elif fase == "salida" or fase == "corriendo":
		t += "\n[color=#7fe0ff]Carrera en marcha[/color]\n"
	elif fase == "crono":
		t += "\n[color=#7fe0ff]Alguien está haciendo una vuelta cronometrada[/color]\n"
	else:
		t += "\nNo hay carrera abierta. Inscríbete y se abre una (la casa pone a sus pilotos).\n"
	_panel_txt.text = t
	# Pilotos y apuestas.
	for h in _apuestas_box.get_children():
		h.queue_free()
	var cuotas: Dictionary = _info.get("cuotas", {})
	var corro := not yo.is_empty()
	if fase == "inscripcion" and not cuotas.is_empty():
		var tit := Label.new()
		tit.text = "Pilotos y cuotas (gana el que paga):" if not corro else "Pilotos y cuotas (tú corres: no puedes apostar)"
		_apuestas_box.add_child(tit)
		for p in ses.get("pilotos", []):
			var fila := HBoxContainer.new()
			var nom := Label.new()
			nom.custom_minimum_size = Vector2(300, 0)
			nom.text = tr("%s   x%.1f") % [str(p[1]) + ("  (jugador)" if int(p[2]) == 1 else ""), float(cuotas.get(str(p[0]), 0.0))]
			fila.add_child(nom)
			if not corro:
				for cant: int in [100, 500, 1000]:
					var b := Button.new()
					b.text = tr("%d CR") % cant
					b.pressed.connect(apuesta.bind(str(p[0]), cant))
					fila.add_child(b)
			_apuestas_box.add_child(fila)
	for a in _info.get("misApuestas", []):
		var l := Label.new()
		l.text = tr("Tu apuesta: %d CR a %s (x%.1f)") % [int(a.get("cantidad", 0)), str(a.get("pilotoNombre", "")), float(a.get("cuota", 0))]
		l.add_theme_color_override("font_color", Color(0.6, 1.0, 0.6))
		_apuestas_box.add_child(l)
	# Botones.
	for h in _botones.get_children():
		h.queue_free()
	var fila_b := HBoxContainer.new()
	fila_b.add_theme_constant_override("separation", 8)
	_botones.add_child(fila_b)
	var montado := _speeder() != null
	if not corro:
		var b1 := Button.new()
		b1.text = tr("Inscribirme (%d CR)") % int(_info.get("cuota", pl.get("cuota", 0)))
		b1.disabled = not montado or not (fase == "" or fase == "inscripcion")
		b1.tooltip_text = "Montado en el speeder y junto a la línea de salida."
		b1.pressed.connect(inscribe.bind("carrera"))
		fila_b.add_child(b1)
		var b2 := Button.new()
		b2.text = "Vuelta cronometrada"
		b2.disabled = not montado or fase != ""
		b2.pressed.connect(inscribe.bind("crono"))
		fila_b.add_child(b2)
	else:
		var b3 := Button.new()
		b3.text = tr("Retirarme") + (" (devuelve la cuota)" if fase == "inscripcion" else "")
		b3.pressed.connect(retira)
		fila_b.add_child(b3)
	var bc := Button.new()
	bc.text = "Cerrar [B]"
	bc.pressed.connect(_cierra)
	fila_b.add_child(bc)
	if not montado:
		var l2 := Label.new()
		l2.text = "Para correr hay que estar montado en el speeder (sácalo de la bodega con [J])."
		l2.add_theme_color_override("font_color", Color(0.75, 0.75, 0.75))
		_botones.add_child(l2)


# ------------------------------------------------------------
#  Mensajes del servidor
# ------------------------------------------------------------

const MOTIVOS := {
	"lejos": "Tienes que estar en la pista, junto a la línea de salida.",
	"sin_speeder": "Hay que estar montado en el speeder.",
	"sin_creditos": "No te llega para la cuota.",
	"en_curso": "Hay una carrera en marcha: espera a la siguiente.",
	"ocupado": "El circuito está ocupado ahora mismo.",
	"llena": "La parrilla está llena.",
	"ya_inscrito": "Ya estás inscrito.",
	"cerrada": "Las apuestas están cerradas.",
	"corres": "Quien corre no apuesta.",
	"apostaste": "Has apostado en esta carrera: no puedes correrla.",
	"tope": "Has llegado al tope de apuestas de esta carrera.",
	"poco": "La apuesta mínima son 10 CR.",
	"no_corre": "Ese piloto no corre.",
	"no_existe": "Ese circuito no existe.",
}


func _al_mensaje(d: Dictionary) -> void:
	var accion := str(d.get("accion", ""))
	var main := _main()
	if accion == "info":
		if bool(d.get("ok", false)):
			_info = d
			if _abierto:
				_pinta_panel()
		return
	if accion == "aviso":
		_avisa(str(d.get("texto", "")))
		return
	if accion == "inscribe":
		if bool(d.get("ok", false)):
			_hueco = int(d.get("hueco", -1))
			if str(d.get("modo", "")) == "crono":
				_avisa("⏱ Vuelta cronometrada: el reloj arranca al cruzar la línea de salida lanzado.")
			else:
				_avisa(tr("🏁 Inscrito: %d CR. Ve a tu hueco de la parrilla (fila %d, %s) y espera el verde.") % [int(d.get("cuota", 0)),
					_hueco / 2 + 1, "derecha" if _hueco % 2 == 1 else "izquierda"])
			_vuelta_vista = -1
			ultima_vuelta = 0.0
			mejor_vuelta = 0.0
			if _abierto:
				_cierra()
		else:
			_avisa("🏁 " + str(MOTIVOS.get(str(d.get("motivo", "")), tr("No se pudo: ") + str(d.get("motivo", "")))))
		_pide_info()
		return
	if accion == "apuesta":
		if bool(d.get("ok", false)):
			_avisa(tr("💰 Apuesta: %d CR a %s, a x%.1f") % [int(d.get("cantidad", 0)), str(d.get("nombrePiloto", "")), float(d.get("cuota", 0))])
		else:
			_avisa("💰 " + str(MOTIVOS.get(str(d.get("motivo", "")), "No se pudo apostar")))
		_pide_info()
		return
	if accion == "retira":
		_avisa("🏁 Te retiras." if bool(d.get("ok", false)) else "🏁 No estabas inscrito.")
		return
	if accion == "resultado":
		var mio = d.get("mio")
		var t := ""
		if mio is Dictionary:
			var m: Dictionary = mio
			if str(m.get("estado", "")) == "fin":
				t = tr("🏁 Terminas %dº en %s") % [int(m.get("pos", 0)), _tiempo(float(m.get("tiempo", 0)))]
				if float(m.get("penal", 0)) > 0.0:
					t += tr(" (con %d s de penalización)") % int(m.get("penal", 0))
			else:
				t = "🏁 No terminas la carrera"
		for a in d.get("apuestas", []):
			t += ("  ·  " if t != "" else "") + (tr("💰 Apuesta ganada: +%d CR") % int(a.get("cobra", 0)) if int(a.get("cobra", 0)) > 0 else tr("💸 Apuesta perdida (%d CR)") % int(a.get("cantidad", 0)))
		if int(d.get("ganado", 0)) > 0:
			t += tr("  ·  Total: +%d CR") % int(d.get("ganado", 0))
		if t != "":
			_avisa(t)
			if main and main.get("noticias"):
				main.noticias.anuncia(t)


func _al_evento(d: Dictionary) -> void:
	var tipo := str(d.get("tipo", ""))
	var texto := str(d.get("texto", ""))
	var main := _main()
	var mio := not circuito.is_empty() and str((circuito["datos"] as Dictionary).get("id", "")) == str(d.get("circuitoId", ""))
	if tipo == "abre" or tipo == "noticia":
		# Las que la casa abre para la cantina (cada pocos minutos) solo se pregonan junto al circuito: en
		# la cantina ya salen por la tele (RetransmisionCarrera.gd).
		if bool(d.get("cantina", false)) and not mio:
			return
		if main and main.get("noticias"):
			main.noticias.anuncia("🏁 " + texto if not texto.begins_with("🏁") else texto)
	elif mio and tipo == "verde":
		_grita("¡YA!", Color(0.3, 1.0, 0.4), 1.5)
	elif mio and tipo == "meta":
		_avisa("🏁 " + texto)
	elif mio and tipo == "crono":
		_grita("⏱ ¡EN MARCHA!", Color(0.4, 0.9, 1.0), 1.5)


func _al_fin(d: Dictionary) -> void:
	if circuito.is_empty() or str((circuito["datos"] as Dictionary).get("id", "")) != str(d.get("circuitoId", "")):
		return
	var t := tr("[b]🏁 %s — %s[/b]\n\n") % [str(d.get("nombre", "")), "resultados" if str(d.get("modo", "")) == "carrera" else "vuelta cronometrada"]
	for r in d.get("resultados", []):
		var est := str(r.get("estado", ""))
		var tiempo := _tiempo(float(r.get("tiempo", 0))) if est == "fin" else ("abandona" if est == "fuera" else ("descalificado" if est == "descalificado" else "--"))
		var linea := "%2d. %-22s %10s" % [int(r.get("pos", 0)), str(r.get("nombre", "")), tiempo]
		if float(r.get("mejorVuelta", 0)) > 0.0:
			linea += tr("   vuelta %s") % _tiempo(float(r.get("mejorVuelta", 0)))
		if float(r.get("penal", 0)) > 0.0:
			linea += tr("   +%ds") % int(r.get("penal", 0))
		if int(r.get("premio", 0)) > 0:
			linea += tr("   [color=#ffd36a]%d CR[/color]") % int(r.get("premio", 0))
		if str(r.get("id", "")) == _mi_id():
			linea = "[color=#7fffa0]" + linea + "[/color]"
		t += linea + "\n"
	if int(d.get("bolsa", 0)) > 0:
		t += tr("\nBolsa: %d CR") % int(d.get("bolsa", 0))
	_resultados_txt.text = t
	_resultados.visible = true
	_resultados_t = Time.get_ticks_msec() / 1000.0 + 14.0


func _avisa(t: String) -> void:
	var main := _main()
	if main and main.has_method("avisa"):
		main.avisa(t)
	if main and main.has_method("anota"):
		main.anota(t)


func _grita(t: String, c: Color, s: float) -> void:
	_grande.text = t
	_grande.add_theme_color_override("font_color", c)
	_grande.visible = true
	_grande_t = Time.get_ticks_msec() / 1000.0 + s


static func _tiempo(s: float) -> String:
	if s <= 0.0:
		return "--"
	var m := int(s / 60.0)
	var r := s - m * 60.0
	if m > 0:
		return "%d:%05.2f" % [m, r]
	return "%.2f s" % r


# ------------------------------------------------------------
#  El marcador
# ------------------------------------------------------------

func _actualiza_marcador(corriendo: bool, delta: float, ahora: float, sp: Node3D) -> void:
	var fase := str(_sesion.get("estado", ""))
	_marcador.visible = corriendo or (not circuito.is_empty() and fase in ["salida", "corriendo"])
	_flecha.visible = false
	if not _marcador.visible:
		if not circuito.is_empty() and _cc:
			_cc.marca_puerta(circuito, -1)
		return
	var pl: Dictionary = (circuito["datos"] as Dictionary).get("plano", {})
	var L := float(circuito["L"])
	# El reloj de la carrera, seguido entre mensajes.
	var reloj := float(_sesion.get("reloj", 0)) / 1000.0
	if absf(reloj - _reloj_base) > 0.001:
		_reloj_base = reloj
		_reloj_t = ahora
	var ahora_reloj := _reloj_base + (ahora - _reloj_t) if _reloj_base > 0.0 else 0.0
	var t := ""
	if fase == "inscripcion":
		var quedan := int(ceil(float(_sesion.get("quedan", 0)) / 1000.0))
		t += tr("[b]Salida en %d s[/b]\n") % quedan
		if _hueco >= 0:
			t += tr("Tu hueco: fila %d, %s\n") % [_hueco / 2 + 1, "derecha" if _hueco % 2 == 1 else "izquierda"]
	elif fase == "salida":
		var q := float(_sesion.get("quedan", 0)) / 1000.0
		t += "[b][color=#ff5040]● SEMÁFORO ●[/color][/b]\n"
		if corriendo:
			_grita(str(int(ceil(q))), Color(1.0, 0.3, 0.2), 0.3)
	if not yo.is_empty():
		var pos := int(yo[7])
		var total: int = (_sesion.get("pilotos", []) as Array).size()
		var vuelta := int(yo[6])
		var vueltas := int(_sesion.get("vueltas", 1))
		if fase == "corriendo" or fase == "crono":
			if vuelta != _vuelta_vista:
				if _vuelta_vista >= 0 and vuelta > _vuelta_vista:
					ultima_vuelta = ahora_reloj - _inicio_vuelta
					mejor_vuelta = ultima_vuelta if mejor_vuelta <= 0.0 else minf(mejor_vuelta, ultima_vuelta)
					if vuelta < vueltas:
						_grita(tr("Vuelta %d/%d · %s") % [vuelta + 1, vueltas, _tiempo(ultima_vuelta)], Color(0.6, 0.9, 1.0), 2.0)
				_vuelta_vista = vuelta
				_inicio_vuelta = ahora_reloj
			if str(_sesion.get("modo", "")) == "carrera":
				t += tr("[b]P%d[/b] / %d\n") % [pos, total]
			t += tr("Vuelta %d/%d   ·   %s\n") % [mini(vuelta + 1, vueltas), vueltas, _tiempo(ahora_reloj) if ahora_reloj > 0.0 else "--"]
			if ultima_vuelta > 0.0:
				t += tr("Última %s · mejor %s\n") % [_tiempo(ultima_vuelta), _tiempo(mejor_vuelta)]
		if str(yo[8]) == "lanzado":
			t += "Cruza la línea de salida lanzado: ahí arranca el reloj.\n"
		# La siguiente puerta.
		if sp and str(yo[8]) in ["corre", "lanzado", "parrilla"]:
			var pr: Dictionary = _cc.proyecta(circuito, sp.global_position)
			var s_yo: float = float(pr["s"])
			var puertas: Array = pl.get("puertas", [])
			var siguiente := -1
			var falta := INF
			for gi in puertas.size():
				var sg := float(puertas[gi]) * float(circuito["paso"])
				var dd := fposmod(sg - s_yo, L)
				if dd < 2.0:
					dd += L
				if dd < falta:
					falta = dd
					siguiente = gi
			_cc.marca_puerta(circuito, siguiente)
			if siguiente >= 0 and fase != "inscripcion":
				var sg2 := float(puertas[siguiente]) * float(circuito["paso"])
				var objetivo: Vector3 = _cc.en_pista(circuito, sg2, 0.0, 3.0)
				var arriba: Vector3 = sp.get("arriba") if sp.get("arriba") != null else Vector3.UP
				var ade: Vector3 = sp.get("adelante") if sp.get("adelante") != null else -sp.global_transform.basis.z
				var hacia := objetivo - sp.global_position
				hacia -= arriba * hacia.dot(arriba)
				_angulo_flecha = ade.signed_angle_to(hacia.normalized(), arriba)
				_flecha.visible = true
				_flecha.queue_redraw()
				t += tr("%s %d m\n") % ["Meta" if siguiente == 0 else tr("Puerta %d") % siguiente, int(falta)]
			if absf(float(pr["lat"])) > float(circuito["ancho"]) * 0.5 + 8.0 and fase in ["corriendo", "crono"]:
				t += "[color=#ff7050]¡Fuera de la pista![/color]\n"
		if sp and sp.get("choques_carrera") != null and int(sp.get("choques_carrera")) > 0:
			t += tr("Golpes: %d\n") % int(sp.get("choques_carrera"))
	# Clasificacion en vivo (los cinco primeros y yo).
	if fase == "corriendo" and str(_sesion.get("modo", "")) == "carrera":
		var filas: Array = (_sesion.get("pilotos", []) as Array).duplicate()
		filas.sort_custom(func(a, b): return int(a[7]) < int(b[7]))
		t += "\n"
		for k in filas.size():
			var f: Array = filas[k]
			if k >= 5 and str(f[0]) != _mi_id():
				continue
			var nom := str(f[1]).substr(0, 16)
			var fila := "%d. %s" % [int(f[7]), nom]
			if str(f[8]) == "fin":
				fila += "  🏁"
			elif str(f[8]) in ["fuera", "descalificado"]:
				fila += "  ✖"
			if str(f[0]) == _mi_id():
				fila = "[color=#7fffa0]" + fila + "[/color]"
			t += fila + "\n"
	_marcador_txt.text = t


var _angulo_flecha := 0.0


func _dibuja_flecha() -> void:
	var c := Vector2(40, 40)
	var a := -_angulo_flecha
	var puntas := [Vector2(0, -30), Vector2(16, 14), Vector2(0, 6), Vector2(-16, 14)]
	var pts := PackedVector2Array()
	for p in puntas:
		pts.append(c + (p as Vector2).rotated(a))
	var col := Color(0.35, 1.0, 0.45, 0.9) if absf(_angulo_flecha) < 0.35 else Color(1.0, 0.75, 0.25, 0.95)
	_flecha.draw_colored_polygon(pts, col)
	_flecha.draw_polyline(pts + PackedVector2Array([pts[0]]), Color(0, 0, 0, 0.8), 2.0)
