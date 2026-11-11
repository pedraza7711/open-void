extends CanvasLayer

# ============================================================
#  EL CHATARRERO DE LOS PUEBLOS DEL DESIERTO
#
#  Lo abre LocalPueblo.gd con [E] junto al chatarrero de la tienda (dentro,
#  o desde la calle por el mostrador). Dos listas: lo que TE COMPRA de la
#  mochila (el botin, mejor pagado que en el mercado de una ciudad; lo
#  demas, a la mitad) y lo que VENDE (botiquines, parches, celulas de
#  combustible y cargadores). Precios y lo que hay los decide el servidor
#  (server/chatarrero.js); aqui solo se pide.
#  [E] o [Esc] lo cierran.
# ============================================================

const FRASES := [
	"«Todo lo que el desierto escupe, yo lo compro. A mi precio, claro».",
	"«¿Chatarra? Aquí la llamamos patrimonio».",
	"«No pregunto de dónde sale. Tú tampoco preguntes adónde va».",
	"«Si brilla, lo compro. Si no brilla, también, pero menos».",
]

var abierto := false
var _panel: PanelContainer
var _titulo: Label
var _creditos: Label
var _frase: Label
var _compra: VBoxContainer
var _vende: VBoxContainer
var _aviso: Label
var _aviso_t := 0.0
var _red: Node


func _ready() -> void:
	layer = 12
	_panel = PanelContainer.new()
	# Modal (UIStyle): con el panel abierto las letras y el gamepad son suyos (Gamepad.gd, fase 3).
	UIStyle.modal(_panel)
	_panel.visible = false
	_panel.anchor_left = 0.5
	_panel.anchor_right = 0.5
	_panel.anchor_top = 0.5
	_panel.anchor_bottom = 0.5
	_panel.offset_left = -380
	_panel.offset_right = 380
	_panel.offset_top = -300
	_panel.offset_bottom = 300
	var fondo := StyleBoxFlat.new()
	fondo.bg_color = Color(0.13, 0.09, 0.06, 0.95)
	fondo.border_color = Color(0.85, 0.55, 0.25)
	fondo.set_border_width_all(2)
	fondo.set_corner_radius_all(6)
	_panel.add_theme_stylebox_override("panel", fondo)
	add_child(_panel)
	var margen := MarginContainer.new()
	for lado in ["left", "right", "top", "bottom"]:
		margen.add_theme_constant_override("margin_" + lado, 14)
	_panel.add_child(margen)
	var caja := VBoxContainer.new()
	caja.add_theme_constant_override("separation", 8)
	margen.add_child(caja)
	var cab := HBoxContainer.new()
	caja.add_child(cab)
	_titulo = Label.new()
	_titulo.text = "Chatarrería"
	_titulo.add_theme_font_size_override("font_size", 21)
	_titulo.add_theme_color_override("font_color", Color(1.0, 0.82, 0.55))
	_titulo.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cab.add_child(_titulo)
	_creditos = Label.new()
	_creditos.add_theme_font_size_override("font_size", 16)
	cab.add_child(_creditos)
	var cerrar := Button.new()
	cerrar.text = "Cerrar [E]"
	cerrar.pressed.connect(cierra)
	cab.add_child(cerrar)
	_frase = Label.new()
	_frase.add_theme_font_size_override("font_size", 13)
	_frase.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_frase.modulate = Color(1, 1, 1, 0.7)
	caja.add_child(_frase)
	var cols := HBoxContainer.new()
	cols.size_flags_vertical = Control.SIZE_EXPAND_FILL
	cols.add_theme_constant_override("separation", 16)
	caja.add_child(cols)
	_compra = _columna(cols, "Te lo compro")
	_vende = _columna(cols, "Lo que vendo")
	_aviso = Label.new()
	_aviso.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_aviso.add_theme_font_size_override("font_size", 14)
	_aviso.visible = false
	caja.add_child(_aviso)
	_red = get_node_or_null("/root/NetworkManager")
	if _red and _red.has_signal("chatarrero"):
		_red.chatarrero.connect(_al_chatarrero)


func _columna(padre: Control, texto: String) -> VBoxContainer:
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	padre.add_child(v)
	var l := Label.new()
	l.text = texto
	l.add_theme_font_size_override("font_size", 16)
	l.modulate = Color(1.0, 0.85, 0.5)
	v.add_child(l)
	var sc := ScrollContainer.new()
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	v.add_child(sc)
	var lista := VBoxContainer.new()
	lista.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lista.add_theme_constant_override("separation", 6)
	sc.add_child(lista)
	return lista


func abre(nombre_pueblo: String = "") -> void:
	abierto = true
	_panel.visible = true
	_titulo.text = tr("Chatarrería") + ((tr(" de ") + nombre_pueblo) if nombre_pueblo != "" else "")
	_frase.text = FRASES[randi() % FRASES.size()]
	if _red:
		_red.pide_chatarrero()


func cierra() -> void:
	abierto = false
	_panel.visible = false


func _unhandled_input(ev: InputEvent) -> void:
	if not abierto or not (ev is InputEventKey and ev.pressed and not ev.echo):
		return
	if ev.keycode == KEY_ESCAPE or ev.keycode == KEY_E:
		cierra()
		get_viewport().set_input_as_handled()


func _process(delta: float) -> void:
	if _aviso_t > 0.0:
		_aviso_t -= delta
		if _aviso_t <= 0.0:
			_aviso.visible = false


func _al_chatarrero(d: Dictionary) -> void:
	_creditos.text = tr("%d cr") % int(d.get("credits", 0))
	var res = d.get("resultado")
	if res is Dictionary:
		if bool(res.get("ok", false)):
			if str(res.get("accion", "")) == "vende":
				_avisa(tr("Vendido: %s ×%d (+%d cr).") % [res.get("nombre", ""), int(res.get("unidades", 0)), int(res.get("pago", 0))], Color(0.6, 1.0, 0.6))
			else:
				_avisa(tr("Comprado: %s (−%d cr).") % [res.get("nombre", ""), int(res.get("coste", 0))], Color(0.6, 1.0, 0.6))
		else:
			_avisa(str(res.get("motivo", "No se pudo.")), Color(1.0, 0.6, 0.5))
	if not bool(d.get("aqui", false)) and abierto:
		_avisa("Aquí no hay a quién venderle nada.", Color(1.0, 0.6, 0.5))
	_pinta(d.get("compra", []), d.get("ofertas", []), int(d.get("credits", 0)))


func _pinta(compra: Array, ofertas: Array, creditos: int) -> void:
	for h in _compra.get_children():
		h.queue_free()
	for h in _vende.get_children():
		h.queue_free()
	if compra.is_empty():
		var l := Label.new()
		l.text = "No llevas nada que le interese."
		l.modulate = Color(1, 1, 1, 0.6)
		_compra.add_child(l)
	for c in compra:
		var n := int(c.get("n", 1))
		var unidad := int(c.get("unidad", 0))
		var fila := _fila(_compra, tr("%s ×%d") % [c.get("nombre", ""), n],
			tr("%d cr c/u%s") % [unidad, "  · botín" if str(c.get("tipo", "")) == "botin" else ""])
		var hueco := int(c.get("hueco", -1))
		var b1 := Button.new()
		b1.text = "Vender 1"
		b1.pressed.connect(func(): _red.send_chatarrero_vende(hueco, 1))
		fila.add_child(b1)
		if n > 1:
			var b2 := Button.new()
			b2.text = tr("Todo (%d)") % (unidad * n)
			b2.pressed.connect(func(): _red.send_chatarrero_vende(hueco, n))
			fila.add_child(b2)
	for o in ofertas:
		var precio := int(o.get("precio", 0))
		var fila := _fila(_vende, str(o.get("nombre", "")), tr("%d cr") % precio)
		var b := Button.new()
		b.text = "Comprar"
		b.disabled = creditos < precio
		var id := str(o.get("id", ""))
		b.pressed.connect(func(): _red.send_chatarrero_compra(id, 1))
		fila.add_child(b)


func _fila(lista: VBoxContainer, nombre: String, detalle: String) -> HBoxContainer:
	var fila := HBoxContainer.new()
	fila.add_theme_constant_override("separation", 8)
	lista.add_child(fila)
	var textos := VBoxContainer.new()
	textos.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	fila.add_child(textos)
	var l := Label.new()
	l.text = nombre
	l.add_theme_font_size_override("font_size", 15)
	textos.add_child(l)
	var d := Label.new()
	d.text = detalle
	d.add_theme_font_size_override("font_size", 12)
	d.modulate = Color(1, 1, 1, 0.65)
	textos.add_child(d)
	return fila


func _avisa(texto: String, color: Color) -> void:
	_aviso.text = texto
	_aviso.modulate = color
	_aviso.visible = true
	_aviso_t = 4.0
