extends CanvasLayer

# ============================================================
#  EL PANEL DE LA RULETA (se abre con [E] junto a la mesa)
#
#  El paño entero (RuletaPano.dibuja) para apostar con el raton, como en una
#  mesa de verdad:
#    - en el centro de un numero: pleno; en la raya entre dos: caballo; en
#      la esquina de cuatro: cuadro; en el borde de abajo de una calle:
#      transversal, y entre dos calles: seisena; junto al cero, sus caballos,
#      los trios 0-1-2 / 0-2-3 y los cuatro primeros;
#    - docenas, columnas («2 a 1») y suertes (falta, par, rojo, negro,
#      impar, pasa);
#    - las anunciadas: vecinos del cero, tercio, huerfanos, juego del cero
#      y vecinos de un numero (el ultimo pleno que hayas tocado).
#  Encima, la ficha que se pone (10 … 500), y abajo retirar lo tuyo, repetir
#  lo de la ronda anterior, el historial de numeros, el saldo y el tiempo.
#  Al pasar el raton se dice que apuesta es y cuanto paga.
#
#  Mientras esta abierto el piloto no anda (usar_mando) y el raton se suelta.
#  La mitad de arriba de la pantalla queda libre: se ve girar el cilindro.
# ============================================================

const PANO := preload("res://scripts/RuletaPano.gd")
const FICHAS := [10, 25, 50, 100, 500]
const ANUNCIADAS := [["vecinos", "Vecinos del 0", 9], ["tercio", "Tercio", 6], ["huerfanos", "Huérfanos", 5],
	["juego_cero", "Juego del 0", 4]]
const MOTIVOS := {
	"cerrada": "No va más: espera a la próxima ronda.",
	"poco": "La ficha mínima es más alta.",
	"tope_casilla": "Has llegado al máximo de esa casilla.",
	"tope_ronda": "Has llegado al máximo por ronda.",
	"sin_creditos": "No te llega.",
	"no_vale": "Esa apuesta no existe.",
	"fuera": "Hay que estar en la cantina.",
	"nada": "No tienes nada que retirar o repetir.",
}

var mesa: Node3D = null
var abierto := false
var ficha := 10
var _ultimo_pleno := 17
var _foco: Dictionary = {}

var _panel: PanelContainer
var _pano: Control
var _cab: Label
var _info: Label
var _hist: HBoxContainer
var _msg: Label
var _msg_t := 0.0
var _botones_ficha: Array = []
var _btn_vecinos_de: Button
# El cartel del resultado de cada giro y la cuenta de la sesion (desde que entraste en la cantina).
var _resultado: PanelContainer
var _resultado_grande: Label
var _resultado_txt: Label
var _resultado_t := 0.0
var sesion_neto := 0
var sesion_apostado := 0
var sesion_tiradas := 0


class Pano extends Control:
	var panel = null

	func _draw() -> void:
		if panel == null or panel.mesa == null:
			return
		var e: Dictionary = panel.mesa.estado
		var gana := int(e["numero"]) if e.get("numero") != null and str(e.get("fase", "")) == "resultado" else -1
		PANO.dibuja(self, Rect2(Vector2.ZERO, size), e.get("apuestas", []), gana, panel._foco)

	func _gui_input(ev: InputEvent) -> void:
		if panel == null:
			return
		if ev is InputEventMouseMotion:
			var a := PANO.apuesta_en(PANO.a_unidades(Rect2(Vector2.ZERO, size), (ev as InputEventMouseMotion).position))
			if a != panel._foco:
				panel._foco = a
				panel._describe_foco()
				queue_redraw()
		elif ev is InputEventMouseButton and (ev as InputEventMouseButton).pressed and (ev as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
			var a := PANO.apuesta_en(PANO.a_unidades(Rect2(Vector2.ZERO, size), (ev as InputEventMouseButton).position))
			if not a.is_empty():
				panel.apuesta(a)


func _ready() -> void:
	layer = 32
	_panel = PanelContainer.new()
	# Modal (UIStyle): con el panel abierto las letras y el gamepad son suyos (Gamepad.gd, fase 3).
	UIStyle.modal(_panel)
	var e := StyleBoxFlat.new()
	e.bg_color = Color(0.03, 0.06, 0.04, 0.95)
	e.border_color = Color(0.9, 0.75, 0.3)
	e.set_border_width_all(2)
	e.set_corner_radius_all(6)
	e.set_content_margin_all(12)
	_panel.add_theme_stylebox_override("panel", e)
	_panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	_panel.custom_minimum_size = Vector2(1120, 0)
	_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_panel.offset_bottom = -12.0
	_panel.visible = false
	add_child(_panel)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	_panel.add_child(v)
	var fila := HBoxContainer.new()
	fila.add_theme_constant_override("separation", 10)
	v.add_child(fila)
	_cab = Label.new()
	_cab.add_theme_font_size_override("font_size", 22)
	_cab.add_theme_color_override("font_color", Color(1.0, 0.85, 0.4))
	_cab.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	fila.add_child(_cab)
	var lf := Label.new()
	lf.text = "Ficha:"
	fila.add_child(lf)
	for f in FICHAS:
		var b := Button.new()
		b.text = str(f)
		b.toggle_mode = true
		b.custom_minimum_size = Vector2(54, 0)
		b.pressed.connect(_elige_ficha.bind(f))
		fila.add_child(b)
		_botones_ficha.append(b)
	_pano = Pano.new()
	_pano.panel = self
	_pano.custom_minimum_size = Vector2(1096, 360)
	_pano.mouse_filter = Control.MOUSE_FILTER_STOP
	v.add_child(_pano)
	_info = Label.new()
	_info.add_theme_color_override("font_color", Color(0.85, 0.95, 0.85))
	v.add_child(_info)
	var an := HBoxContainer.new()
	an.add_theme_constant_override("separation", 6)
	v.add_child(an)
	var la := Label.new()
	la.text = "Anunciadas:"
	an.add_child(la)
	for x in ANUNCIADAS:
		var b2 := Button.new()
		b2.text = tr("%s (%d)") % [x[1], x[2]]
		b2.tooltip_text = tr("Pone %d fichas de la ficha elegida repartidas por ese sector del cilindro.") % int(x[2])
		b2.pressed.connect(_anunciada.bind(str(x[0])))
		an.add_child(b2)
	_btn_vecinos_de = Button.new()
	_btn_vecinos_de.pressed.connect(func(): _anunciada("vecinos_de", _ultimo_pleno))
	_btn_vecinos_de.tooltip_text = "El número y sus dos vecinos a cada lado en el cilindro: 5 plenos."
	an.add_child(_btn_vecinos_de)
	var abajo := HBoxContainer.new()
	abajo.add_theme_constant_override("separation", 8)
	v.add_child(abajo)
	var br := Button.new()
	br.text = "Retirar lo mío"
	br.pressed.connect(func(): _manda({"type": "c_ruleta_retira"}))
	abajo.add_child(br)
	var bp := Button.new()
	bp.text = "Repetir"
	bp.tooltip_text = "Vuelve a poner lo de tu última ronda."
	bp.pressed.connect(func(): _manda({"type": "c_ruleta_repite"}))
	abajo.add_child(bp)
	var lh := Label.new()
	lh.text = "   Últimos:"
	abajo.add_child(lh)
	_hist = HBoxContainer.new()
	_hist.add_theme_constant_override("separation", 3)
	_hist.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	abajo.add_child(_hist)
	_msg = Label.new()
	_msg.add_theme_font_size_override("font_size", 18)
	abajo.add_child(_msg)
	var bc := Button.new()
	bc.text = "[Esc] Cerrar"
	bc.pressed.connect(cierra)
	abajo.add_child(bc)
	_elige_ficha(10)
	# El cartel del resultado: arriba en el centro, encima del cilindro y fuera del panel.
	_resultado = PanelContainer.new()
	var er := StyleBoxFlat.new()
	er.bg_color = Color(0.02, 0.04, 0.03, 0.92)
	er.border_color = Color(0.9, 0.75, 0.3)
	er.set_border_width_all(2)
	er.set_corner_radius_all(8)
	er.set_content_margin_all(14)
	_resultado.add_theme_stylebox_override("panel", er)
	_resultado.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_resultado.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_resultado.offset_top = 70.0
	_resultado.custom_minimum_size = Vector2(620, 0)
	_resultado.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_resultado.visible = false
	add_child(_resultado)
	var rv := VBoxContainer.new()
	_resultado.add_child(rv)
	_resultado_grande = Label.new()
	_resultado_grande.add_theme_font_size_override("font_size", 40)
	_resultado_grande.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_resultado_grande.add_theme_color_override("font_outline_color", Color(0, 0, 0))
	_resultado_grande.add_theme_constant_override("outline_size", 6)
	rv.add_child(_resultado_grande)
	_resultado_txt = Label.new()
	_resultado_txt.add_theme_font_size_override("font_size", 19)
	_resultado_txt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_resultado_txt.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_resultado_txt.custom_minimum_size = Vector2(590, 0)
	rv.add_child(_resultado_txt)
	_pinta()


func abre() -> void:
	if mesa == null:
		return
	abierto = true
	_panel.visible = true
	_pinta()
	var p = _piloto()
	if p != null:
		p.usar_mando = true
		p.mando = Vector2.ZERO
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func cierra() -> void:
	if not abierto:
		return
	abierto = false
	_panel.visible = false
	var p = _piloto()
	if p != null:
		p.usar_mando = false
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _piloto():
	var modo := get_node_or_null("/root/Main/ModoAPie")
	return modo.get("piloto") if modo != null else null


func _unhandled_input(ev: InputEvent) -> void:
	if not abierto or not (ev is InputEventKey and ev.pressed and not ev.echo):
		return
	if ev.keycode == KEY_ESCAPE or ev.keycode == KEY_E:
		cierra()
		get_viewport().set_input_as_handled()


func _elige_ficha(f: int) -> void:
	ficha = f
	for i in _botones_ficha.size():
		(_botones_ficha[i] as Button).button_pressed = FICHAS[i] == f


func _manda(d: Dictionary) -> void:
	var red = mesa.red if mesa != null else null
	if red != null and red.has_method("send_json"):
		red.send_json(d)


func apuesta(a: Dictionary) -> void:
	if str(a["tipo"]) == "pleno":
		_ultimo_pleno = int(a["numeros"][0])
	_manda({"type": "c_ruleta_apuesta", "tipo": a["tipo"], "numeros": a["numeros"], "cantidad": ficha})


func _anunciada(nombre: String, n: int = -1) -> void:
	var d := {"type": "c_ruleta_apuesta", "anunciada": nombre, "cantidad": ficha}
	if n >= 0:
		d["n"] = n
	_manda(d)


func _describe_foco() -> void:
	if not _foco.is_empty():
		_info.text = PANO.describe(str(_foco["tipo"]), _foco.get("numeros", [])) + tr("   ·   clic: poner %d CR") % ficha
	else:
		_info.text = _texto_fase()


func _texto_fase() -> String:
	if mesa == null:
		return ""
	var e: Dictionary = mesa.estado
	match str(e.get("fase", "")):
		"apuestas":
			return tr("Hagan juego: %d s.  Elige la ficha y haz clic en el paño.") % int(ceil(mesa.quedan()))
		"girando":
			return "No va más: la bola está girando."
		"resultado":
			return tr("Ha salido el %d.") % int(e.get("numero", 0))
	return "La mesa espera jugadores."


## Lo que manda el servidor: el estado de la mesa (lo pide RuletaMesa).
func al_estado(_d: Dictionary) -> void:
	if abierto:
		_pinta()


func al_respuesta(d: Dictionary) -> void:
	if not bool(d.get("ok", false)):
		_avisa(str(MOTIVOS.get(str(d.get("motivo", "")), "No se pudo.")), Color(1.0, 0.55, 0.45))
	elif bool(d.get("retirado", false)):
		_avisa("Fichas retiradas.", Color(0.8, 0.9, 1.0))


## Lo tuyo de cada giro: cuanto has ganado o perdido, que apuestas han acertado y como vas en la sesion.
## Se ve siempre (con el panel abierto o cerrado), arriba en el centro.
func al_resultado(d: Dictionary) -> void:
	var n := int(d.get("numero", 0))
	var apostado := int(d.get("apostado", 0))
	var neto := int(d.get("neto", 0))
	sesion_neto += neto
	sesion_apostado += apostado
	sesion_tiradas += 1
	var col := "verde" if n == 0 else ("rojo" if PANO.es_rojo(n) else "negro")
	var linea := ""
	if neto > 0:
		linea = tr("GANAS  +%s CR") % _miles(neto)
	elif neto == 0:
		linea = "Ni ganas ni pierdes"
	else:
		linea = tr("PIERDES  −%s CR") % _miles(-neto)
	# Lo que ha acertado (y la mitad que devuelve la partage).
	var detalle: Array = []
	for a in d.get("apuestas", []):
		var vuelve := int(a.get("vuelve", 0))
		var cant := int(a.get("cantidad", 0))
		if vuelve <= 0:
			continue
		var nombre := PANO.describe(str(a.get("tipo", "")), a.get("numeros", [])).get_slice("  ·", 0)
		if vuelve < cant:
			detalle.append(tr("%s: te devuelven %s (la partage)") % [nombre, _miles(vuelve)])
		else:
			detalle.append(tr("%s: +%s") % [nombre, _miles(vuelve - cant)])
	var t := tr("Sale el %d %s  ·  apostaste %s CR") % [n, col, _miles(apostado)]
	if not detalle.is_empty():
		t += tr("\nCobras — ") + "   ·   ".join(detalle)
	t += tr("\nEn esta sesión: %s CR en %d %s") % [("+" if sesion_neto > 0 else ("−" if sesion_neto < 0 else "")) + _miles(absi(sesion_neto)),
		sesion_tiradas, "tirada" if sesion_tiradas == 1 else "tiradas"]
	_resultado_grande.text = linea
	_resultado_grande.add_theme_color_override("font_color", Color(0.45, 1.0, 0.5) if neto > 0 else (Color(1.0, 0.45, 0.4) if neto < 0 else Color(1, 1, 1)))
	_resultado_txt.text = t
	_resultado.visible = true
	_resultado_t = 9.0
	_avisa(linea, Color(0.5, 1.0, 0.55) if neto > 0 else Color(1.0, 0.8, 0.5))
	var main := get_tree().root.get_node_or_null("Main")
	if main and main.has_method("anota"):
		main.anota(tr("🎰 Ruleta: sale el %d %s · %s · sesión %+d CR") % [n, col, linea.to_lower(), sesion_neto])


## Empieza otra sesion (al entrar en la cantina).
func nueva_sesion() -> void:
	sesion_neto = 0
	sesion_apostado = 0
	sesion_tiradas = 0


static func _miles(v: int) -> String:
	var s := str(absi(v))
	var out := ""
	while s.length() > 3:
		out = "." + s.substr(s.length() - 3) + out
		s = s.substr(0, s.length() - 3)
	return ("-" if v < 0 else "") + s + out


func _avisa(t: String, c: Color) -> void:
	_msg.text = t
	_msg.add_theme_color_override("font_color", c)
	_msg_t = 5.0


func _process(delta: float) -> void:
	if _resultado_t > 0.0:
		_resultado_t -= delta
		if _resultado_t <= 0.0:
			_resultado.visible = false
	if _msg_t > 0.0:
		_msg_t -= delta
		if _msg_t <= 0.0:
			_msg.text = ""
	if abierto:
		_cab.text = tr("🎰  RULETA  ·  %s") % _cabecera()
		if _foco.is_empty():
			_info.text = _texto_fase()


func _cabecera() -> String:
	var e: Dictionary = mesa.estado if mesa != null else {}
	var t := tr("Saldo %d CR") % int(e.get("credits", 0))
	if int(e.get("puesto", 0)) > 0:
		t += tr("  ·  en la mesa %d CR") % int(e.get("puesto", 0))
	if sesion_tiradas > 0:
		t += tr("  ·  sesión %s%s CR") % ["+" if sesion_neto > 0 else ("−" if sesion_neto < 0 else ""), _miles(absi(sesion_neto))]
	var topes: Dictionary = e.get("topes", {}) if e.get("topes") is Dictionary else {}
	if not topes.is_empty():
		t += tr("  ·  ficha mín. %d") % int(topes.get("min", 10))
	return t


func _pinta() -> void:
	if mesa == null or _pano == null:
		return
	_pano.queue_redraw()
	_btn_vecinos_de.text = tr("Vecinos del %d (5)") % _ultimo_pleno
	for h in _hist.get_children():
		h.queue_free()
	for n in (mesa.estado.get("historial", []) as Array).slice(0, 12):
		var l := Label.new()
		l.text = " %d " % int(n)
		var sb := StyleBoxFlat.new()
		sb.bg_color = PANO.color_de(int(n))
		sb.set_corner_radius_all(3)
		l.add_theme_stylebox_override("normal", sb)
		_hist.add_child(l)
