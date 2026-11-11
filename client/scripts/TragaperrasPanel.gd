extends CanvasLayer

# ============================================================
#  EL PANEL DE LAS TRAGAPERRAS (se abre con [E] delante de una)
#
#  Uno para todas las maquinas de la cantina (TragaperrasMaquina.gd). Lleva:
#    - los rodillos de la maquina, en grande (los mismos que su pantalla);
#    - la apuesta por linea y las lineas (1, 5, 10, 15 o 20), lo que cuesta
#      la tirada, y TIRAR (o [Espacio]);
#    - la tabla de premios (ya con el RTP del servidor), las lineas y como
#      van el comodin, la nebulosa, las gratis y el bote;
#    - arriba, el saldo, el bote de la cantina y como va tu sesion.
#  Tras cada tirada, cuando se paran los rodillos, un cartel arriba en el
#  centro dice cuanto has ganado o perdido y como va la sesion (como la
#  ruleta, RuletaPanel.gd). Con tiradas gratis pendientes, se tiran solas.
#
#  Tambien recibe los mensajes del servidor (s_tragaperras_*) y se los pasa
#  a la maquina que toca, aunque este cerrado (los demas tambien juegan).
#  Mientras esta abierto el piloto no anda (usar_mando) y el raton se suelta.
# ============================================================

const SIM := preload("res://scripts/TragaperrasSimbolos.gd")
const APUESTAS := [1, 2, 5, 10, 25, 50, 100]
const LINEAS := [1, 5, 10, 15, 20]
const MOTIVOS := {
	"fuera": "Hay que estar en la cantina.",
	"no_vale": "Esa apuesta no vale.",
	"poco": "La apuesta mínima por línea es más alta.",
	"tope": "Por encima del máximo por línea.",
	"sin_creditos": "No te llega para esa tirada.",
	"deprisa": "Más despacio: la máquina aún gira.",
	"ocupada": "Esa máquina la está usando otro piloto.",
}

var maquinas: Array = []
var red: Node = null
var maquina: Node3D = null          # la que tienes delante
var abierto := false
var apuesta := 1
var lineas := 20
var info: Dictionary = {}
var creditos := -1
var _mio: Dictionary = {}            # el ultimo resultado tuyo, hasta que paran los rodillos
var _gratis: Dictionary = {}         # {quedan, total, apuesta, lineas, ganado} si tienes gratis pendientes
var _auto_t := -1.0

var _panel: PanelContainer
var _cab: Label
var _vista: Control
var _tabla: Control
var _btn_ap: Array = []
var _btn_li: Array = []
var _coste: Label
var _btn_tirar: Button
var _btn_tabla: Button
var _msg: Label
var _msg_t := 0.0
var _resultado: PanelContainer
var _resultado_grande: Label
var _resultado_txt: Label
var _resultado_t := 0.0
var sesion_neto := 0
var sesion_apostado := 0
var sesion_tiradas := 0


class Vista extends Control:
	var p = null

	func _draw() -> void:
		draw_rect(Rect2(Vector2.ZERO, size), Color(0.05, 0.02, 0.1))
		if p == null or p.maquina == null:
			return
		SIM.dibuja_rodillos(self, p.maquina, Rect2(Vector2(10, 10), size - Vector2(20, 20)), p.maquina._t)

	func _process(_d: float) -> void:
		if is_visible_in_tree():
			queue_redraw()


class Tabla extends Control:
	var p = null

	func _draw() -> void:
		draw_rect(Rect2(Vector2.ZERO, size), Color(0.05, 0.02, 0.1))
		if p == null:
			return
		var f := ThemeDB.fallback_font
		var tabla: Dictionary = p.info.get("tabla", {}) if p.info.get("tabla") is Dictionary else {}
		var orden := ["estrella", "nave", "cometa", "planeta", "asteroide", "cristal", "chatarra", "agujero", "nebulosa"]
		for k in orden.size():
			var s: String = orden[k]
			var c := Vector2(14 + (k % 3) * 186, 8 + (k / 3) * 62)
			SIM.dibuja(self, s, c + Vector2(26, 27), 26.0)
			var linea1 := str(SIM.NOMBRES[s])
			var linea2 := ""
			if s == "nebulosa":
				var sp: Array = p.info.get("scatterPaga", [2, 10, 50])
				linea2 = tr("3·4·5: ×%s ×%s ×%s") % [_n(sp[0]), _n(sp[1]), _n(sp[2])]
			else:
				var v: Array = tabla.get(s, [])
				if v.size() == 3:
					linea2 = tr("3·4·5: %s · %s · %s") % [_n(v[0]), _n(v[1]), _n(v[2])]
			draw_string(f, c + Vector2(58, 22), tr(linea1), HORIZONTAL_ALIGNMENT_LEFT, 128, 15 if linea1.length() < 12 else 12, Color(1.0, 0.85, 0.5))
			draw_string(f, c + Vector2(58, 42), tr(linea2), HORIZONTAL_ALIGNMENT_LEFT, 128, 13, Color(0.9, 0.9, 1.0))
		var g: Array = p.info.get("scatterGratis", [10, 15, 25])
		var notas := [
			"Premios: veces la apuesta por línea, de izquierda a derecha.",
			"El comodín vale por cualquiera menos la nebulosa.",
			tr("Nebulosas donde sea: ×apuesta total, y %d, %d o %d gratis con premios ×%d.") % [int(g[0]), int(g[1]), int(g[2]),
				int(p.info.get("gratisMult", 2))],
			tr("Bote: cualquier tirada se lo puede llevar (más apuesta, más fácil) · RTP %s %%.") % _n(p.info.get("rtp", 95)),
		]
		for k in notas.size():
			draw_string(f, Vector2(14, 200 + k * 17), tr(notas[k]), HORIZONTAL_ALIGNMENT_LEFT, size.x - 28, 13, Color(0.85, 0.85, 0.95))
		# Las 20 lineas, en pequeño.
		for l in SIM.LINEAS.size():
			var o := Vector2(14 + (l % 10) * 54, 276 + (l / 10) * 50)
			var activa: bool = l < p.lineas
			for r in 5:
				for fi in 3:
					var on := int(SIM.LINEAS[l][r]) == fi
					draw_rect(Rect2(o + Vector2(r * 9, fi * 9), Vector2(8, 8)),
						(SIM.COLOR_LINEA[l % SIM.COLOR_LINEA.size()] if on else Color(0.2, 0.2, 0.3)) * (1.0 if activa else 0.45))
			draw_string(f, o + Vector2(0, 40), str(l + 1), HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(0.7, 0.7, 0.8))

	static func _n(x) -> String:
		var v := float(x)
		return str(int(v)) if absf(v - round(v)) < 0.05 else ("%.1f" % v).replace(".", ",")


func _ready() -> void:
	layer = 32
	_panel = PanelContainer.new()
	# Modal (UIStyle): con el panel abierto las letras y el gamepad son suyos (Gamepad.gd, fase 3).
	UIStyle.modal(_panel)
	var e := StyleBoxFlat.new()
	e.bg_color = Color(0.05, 0.02, 0.08, 0.95)
	e.border_color = Color(1.0, 0.45, 0.85)
	e.set_border_width_all(2)
	e.set_corner_radius_all(6)
	e.set_content_margin_all(12)
	_panel.add_theme_stylebox_override("panel", e)
	_panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	_panel.custom_minimum_size = Vector2(980, 0)
	_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_panel.offset_bottom = -12.0
	_panel.visible = false
	add_child(_panel)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	_panel.add_child(v)
	_cab = Label.new()
	_cab.add_theme_font_size_override("font_size", 21)
	_cab.add_theme_color_override("font_color", Color(1.0, 0.7, 0.9))
	v.add_child(_cab)
	var fila := HBoxContainer.new()
	fila.add_theme_constant_override("separation", 14)
	v.add_child(fila)
	var izq := Control.new()
	izq.custom_minimum_size = Vector2(580, 380)
	fila.add_child(izq)
	_vista = Vista.new()
	_vista.p = self
	_vista.clip_contents = true
	_vista.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	izq.add_child(_vista)
	_tabla = Tabla.new()
	_tabla.p = self
	_tabla.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_tabla.visible = false
	izq.add_child(_tabla)
	var der := VBoxContainer.new()
	der.add_theme_constant_override("separation", 8)
	der.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	fila.add_child(der)
	var la := Label.new()
	la.text = "Apuesta por línea (CR):"
	der.add_child(la)
	var fa := HFlowContainer.new()
	der.add_child(fa)
	for a in APUESTAS:
		var b := Button.new()
		b.text = str(a)
		b.toggle_mode = true
		b.custom_minimum_size = Vector2(44, 0)
		b.pressed.connect(_elige_apuesta.bind(a))
		fa.add_child(b)
		_btn_ap.append(b)
	var ll := Label.new()
	ll.text = "Líneas:"
	der.add_child(ll)
	var fl := HBoxContainer.new()
	der.add_child(fl)
	for l in LINEAS:
		var b2 := Button.new()
		b2.text = str(l)
		b2.toggle_mode = true
		b2.custom_minimum_size = Vector2(52, 0)
		b2.pressed.connect(_elige_lineas.bind(l))
		fl.add_child(b2)
		_btn_li.append(b2)
	_coste = Label.new()
	_coste.add_theme_font_size_override("font_size", 18)
	_coste.add_theme_color_override("font_color", Color(1.0, 0.85, 0.4))
	der.add_child(_coste)
	_btn_tirar = Button.new()
	_btn_tirar.text = "TIRAR  [Espacio]"
	_btn_tirar.custom_minimum_size = Vector2(0, 64)
	_btn_tirar.add_theme_font_size_override("font_size", 26)
	_btn_tirar.pressed.connect(tirar)
	der.add_child(_btn_tirar)
	_btn_tabla = Button.new()
	_btn_tabla.text = "Tabla de premios"
	_btn_tabla.toggle_mode = true
	_btn_tabla.toggled.connect(func(si: bool) -> void:
		_tabla.visible = si
		_vista.visible = not si)
	der.add_child(_btn_tabla)
	_msg = Label.new()
	_msg.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_msg.custom_minimum_size = Vector2(340, 48)
	_msg.add_theme_font_size_override("font_size", 16)
	der.add_child(_msg)
	var bc := Button.new()
	bc.text = "[Esc] Cerrar"
	bc.pressed.connect(cierra)
	der.add_child(bc)
	# El cartel del resultado: arriba en el centro, fuera del panel.
	_resultado = PanelContainer.new()
	var er := StyleBoxFlat.new()
	er.bg_color = Color(0.04, 0.02, 0.07, 0.92)
	er.border_color = Color(1.0, 0.45, 0.85)
	er.set_border_width_all(2)
	er.set_corner_radius_all(8)
	er.set_content_margin_all(14)
	_resultado.add_theme_stylebox_override("panel", er)
	_resultado.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_resultado.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_resultado.offset_top = 40.0
	_resultado.custom_minimum_size = Vector2(640, 0)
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
	_resultado_txt.add_theme_font_size_override("font_size", 18)
	_resultado_txt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_resultado_txt.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_resultado_txt.custom_minimum_size = Vector2(610, 0)
	rv.add_child(_resultado_txt)
	_elige_apuesta(1)
	_elige_lineas(20)
	red = get_node_or_null("/root/NetworkManager")
	if red:
		for par in [["tragaperras_info", al_info], ["tragaperras_resultado", al_resultado], ["tragaperras_respuesta", al_respuesta],
				["tragaperras_vista", al_vista]]:
			if red.has_signal(par[0]):
				red.connect(par[0], par[1])


## Las maquinas a las que atiende (las de la cantina).
func pon_maquinas(lista: Array) -> void:
	maquinas = lista
	for m in maquinas:
		(m as Node).connect("termino", _al_parar)


func abre(m: Node3D) -> void:
	maquina = m
	abierto = true
	_panel.visible = true
	_manda({"type": "c_tragaperras_info", "maquina": m.indice})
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
	_auto_t = -1.0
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
	elif ev.keycode == KEY_SPACE or ev.keycode == KEY_ENTER:
		tirar()
		get_viewport().set_input_as_handled()


func _manda(d: Dictionary) -> void:
	if red != null and red.has_method("send_json"):
		red.send_json(d)


func _elige_apuesta(a: int) -> void:
	apuesta = a
	for i in _btn_ap.size():
		(_btn_ap[i] as Button).button_pressed = APUESTAS[i] == a
	_pinta()


func _elige_lineas(l: int) -> void:
	lineas = l
	for i in _btn_li.size():
		(_btn_li[i] as Button).button_pressed = LINEAS[i] == l
	_pinta()
	if _tabla:
		_tabla.queue_redraw()


func tirar() -> void:
	if maquina == null or maquina.girando() or not _mio.is_empty():
		return
	if _gratis.is_empty() and creditos >= 0 and creditos < apuesta * lineas:
		_avisa(MOTIVOS["sin_creditos"], Color(1.0, 0.55, 0.45))
		return
	_auto_t = -1.0
	maquina.jugador = ""
	maquina.empieza()
	_mio = {"esperando": true}
	_manda({"type": "c_tragaperras_tira", "maquina": maquina.indice, "apuesta": apuesta, "lineas": lineas})
	_pinta()


# ------------------------------------------------------------
#  Lo que dice el servidor
# ------------------------------------------------------------

func al_info(d: Dictionary) -> void:
	info = d
	creditos = int(d.get("credits", creditos))
	_gratis = d["gratis"] if d.get("gratis") is Dictionary else {}
	for m in maquinas:
		m.bote = int(d.get("bote", m.bote))
	# Las apuestas fuera de los topes, apagadas.
	var topes: Dictionary = d.get("topes", {}) if d.get("topes") is Dictionary else {}
	for i in _btn_ap.size():
		var a: int = APUESTAS[i]
		(_btn_ap[i] as Button).disabled = a < int(topes.get("min", 1)) or a > int(topes.get("max", 50))
	if apuesta > int(topes.get("max", 50)) or apuesta < int(topes.get("min", 1)):
		_elige_apuesta(clampi(apuesta, int(topes.get("min", 1)), int(topes.get("max", 50))))
	_pinta()
	_tabla.queue_redraw()


func al_resultado(d: Dictionary) -> void:
	var i := int(d.get("maquina", -1))
	if i < 0 or i >= maquinas.size():
		return
	creditos = int(d.get("credits", creditos))
	for m in maquinas:
		m.bote = int(d.get("bote", m.bote))
	_mio = d
	var g = d.get("gratis")
	_gratis = g if g is Dictionary and int(g.get("quedan", 0)) > 0 else {}
	maquinas[i].jugador = ""
	maquinas[i].pon_resultado(d)


func al_respuesta(d: Dictionary) -> void:
	if bool(d.get("ok", true)):
		return
	creditos = int(d.get("credits", creditos))
	if not _mio.is_empty() and _mio.has("esperando"):
		_mio = {}
		if maquina != null:
			maquina.cancela()
	_avisa(str(MOTIVOS.get(str(d.get("motivo", "")), "No se pudo.")), Color(1.0, 0.55, 0.45))
	_pinta()


## Otro piloto tirando en una maquina: se ve girar.
func al_vista(d: Dictionary) -> void:
	var i := int(d.get("maquina", -1))
	if i < 0 or i >= maquinas.size():
		return
	for m in maquinas:
		m.bote = int(d.get("bote", m.bote))
	if maquinas[i] == maquina and not _mio.is_empty():
		return
	maquinas[i].jugador = str(d.get("nombre", ""))
	maquinas[i].pon_resultado(d)


## Paro una maquina: si era tu tirada, el cartel y la cuenta de la sesion.
func _al_parar(m) -> void:
	if _mio.is_empty() or _mio.has("esperando") or m != maquinas[int(_mio.get("maquina", -1))]:
		return
	var d := _mio
	_mio = {}
	var apostado := int(d.get("apostado", 0))
	var premio := int(d.get("premio", 0))
	var neto := int(d.get("neto", premio - apostado))
	sesion_neto += neto
	sesion_apostado += apostado
	sesion_tiradas += 1
	var linea := ""
	var en_gratis := bool(d.get("enGratis", false))
	if int(d.get("boteGanado", 0)) > 0:
		linea = tr("¡¡BOTE!!  +%s CR") % _miles(neto)
	elif en_gratis:
		linea = tr("TIRADA GRATIS  +%s CR") % _miles(premio)
	elif neto > 0:
		linea = tr("GANAS  +%s CR") % _miles(neto)
	elif neto == 0:
		linea = "Ni ganas ni pierdes"
	else:
		linea = tr("PIERDES  −%s CR") % _miles(-neto)
	var detalle: Array = []
	for gg in d.get("ganadoras", []):
		detalle.append(tr("línea %d: %d × %s +%s") % [int(gg.get("linea", 0)), int(gg.get("n", 0)), str(SIM.NOMBRES.get(str(gg.get("simbolo", "")), "")),
			_miles(int(gg.get("premio", 0)))])
	var sc = d.get("scatter")
	if sc is Dictionary:
		detalle.append(tr("%d nebulosas +%s y %d gratis") % [int(sc.get("n", 0)), _miles(int(sc.get("premio", 0))), int(sc.get("gratis", 0))])
	var t := ""
	if en_gratis:
		t = tr("Gratis con %d CR × %d líneas, premios ×%d") % [int(d.get("apuesta", 0)), int(d.get("lineas", 0)), 2]
	else:
		t = tr("Apostaste %s CR (%d × %d líneas)") % [_miles(apostado), int(d.get("apuesta", 0)), int(d.get("lineas", 0))]
	if int(d.get("boteGanado", 0)) > 0:
		detalle.push_front(tr("el bote de la cantina: +%s") % _miles(int(d["boteGanado"])))
	if detalle.size() > 4:
		var resto := detalle.size() - 4
		detalle = detalle.slice(0, 4)
		detalle.append(tr("y %d más") % resto)
	if not detalle.is_empty():
		t += tr("\nCobras — ") + "   ·   ".join(detalle)
	var g = d.get("gratis")
	if g is Dictionary and int(g.get("quedan", 0)) > 0:
		t += tr("\nTiradas gratis: quedan %d de %d (llevas %s CR en ellas)") % [int(g["quedan"]), int(g.get("total", 0)), _miles(int(g.get("ganado", 0)))]
	elif g is Dictionary and en_gratis:
		t += tr("\nFin de las gratis: %s CR en %d tiradas") % [_miles(int(g.get("ganado", 0))), int(g.get("total", 0))]
	t += tr("\nEn esta sesión: %s CR en %d %s") % [("+" if sesion_neto > 0 else ("−" if sesion_neto < 0 else "")) + _miles(absi(sesion_neto)),
		sesion_tiradas, "tirada" if sesion_tiradas == 1 else "tiradas"]
	_resultado_grande.text = linea
	_resultado_grande.add_theme_color_override("font_color", Color(0.45, 1.0, 0.5) if (neto > 0 or (en_gratis and premio > 0))
		else (Color(1.0, 0.45, 0.4) if neto < 0 else Color(1, 1, 1)))
	_resultado_txt.text = t
	_resultado.visible = true
	_resultado_t = 6.0
	_avisa(linea, Color(0.5, 1.0, 0.55) if neto > 0 else Color(1.0, 0.8, 0.5))
	if neto >= 10 * maxi(apostado, 1) or int(d.get("boteGanado", 0)) > 0 or sc is Dictionary:
		var main := get_tree().root.get_node_or_null("Main")
		if main and main.has_method("anota"):
			main.anota(tr("🎰 Tragaperras: %s · sesión %+d CR") % [linea.to_lower(), sesion_neto])
	# Las gratis que quedan se tiran solas.
	if not _gratis.is_empty() and abierto:
		_auto_t = 1.4
	_pinta()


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
	if _auto_t > 0.0:
		_auto_t -= delta
		if _auto_t <= 0.0:
			_auto_t = -1.0
			if abierto and not _gratis.is_empty():
				tirar()
	if abierto:
		_pinta()


func _pinta() -> void:
	if _cab == null:
		return
	var t := tr("🎰  ORBITAL 5 · máquina %d") % ((maquina.indice + 1) if maquina != null else 0)
	if creditos >= 0:
		t += tr("  ·  Saldo %s CR") % _miles(creditos)
	if maquina != null:
		t += tr("  ·  Bote %s CR") % _miles(int(maquina.bote))
	if sesion_tiradas > 0:
		t += tr("  ·  sesión %s%s CR") % ["+" if sesion_neto > 0 else ("−" if sesion_neto < 0 else ""), _miles(absi(sesion_neto))]
	_cab.text = t
	if not _gratis.is_empty():
		_coste.text = tr("TIRADAS GRATIS: %d de %d · %d CR × %d líneas · premios ×2") % [int(_gratis.get("quedan", 0)), int(_gratis.get("total", 0)),
			int(_gratis.get("apuesta", 0)), int(_gratis.get("lineas", 0))]
		_btn_tirar.text = "TIRADA GRATIS  [Espacio]"
	else:
		_coste.text = tr("Tirada: %s CR  (%d × %d líneas)") % [_miles(apuesta * lineas), apuesta, lineas]
		_btn_tirar.text = "TIRAR  [Espacio]"
	_btn_tirar.disabled = maquina == null or maquina.girando() or not _mio.is_empty()
