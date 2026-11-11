extends CanvasLayer

# ============================================================
#  MENU (Esc)
#
#  Esc sin ningun panel delante: Continuar, Opciones de video, Como se
#  juega y Salir. Antes Esc no hacia nada en vuelo, las opciones solo se
#  abrian con F9 y para salir habia que soltar el raton y buscar el boton
#  de la esquina.
#
#  El mundo no se para (es un MMO): solo se suelta el raton y, como es un
#  panel modal, las teclas dejan de llegar a la nave.
#  Lo abre MainManager, que recibe Esc el ultimo: si un panel o un modo
#  (decorar, modo foto, el editor) ya la ha usado, el menu no sale.
# ============================================================

const UIStyle = preload("res://scripts/UIStyle.gd")

var main: Node
var _fondo: ColorRect
var _caja: PanelContainer
var _dialogo: ConfirmationDialog
var _raton_antes := Input.MOUSE_MODE_VISIBLE


func _ready() -> void:
	layer = 90
	_fondo = ColorRect.new()
	_fondo.color = Color(0.0, 0.01, 0.03, 0.55)
	_fondo.set_anchors_preset(Control.PRESET_FULL_RECT)
	_fondo.mouse_filter = Control.MOUSE_FILTER_STOP
	_fondo.theme = UIStyle.build_theme()
	_fondo.visible = false
	UIStyle.modal(_fondo)
	add_child(_fondo)

	var centro := CenterContainer.new()
	centro.set_anchors_preset(Control.PRESET_FULL_RECT)
	_fondo.add_child(centro)
	var panel := PanelContainer.new()
	_caja = panel
	panel.add_theme_stylebox_override("panel",
		UIStyle.panel(UIStyle.COL_PANEL_BG_SOLID, UIStyle.COL_BORDER_BRIGHT, 8))
	panel.custom_minimum_size = Vector2(340, 0)
	centro.add_child(panel)
	var margen := MarginContainer.new()
	for lado in ["left", "right", "top", "bottom"]:
		margen.add_theme_constant_override("margin_" + lado, 22)
	panel.add_child(margen)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 10)
	margen.add_child(col)

	var titulo := Label.new()
	titulo.text = "Menú"
	col.add_child(UIStyle.cabecera(titulo, "menu"))
	col.add_child(_hueco(4))

	_boton(col, "Continuar", cierra)
	_boton(col, "Opciones de vídeo   [F9]", _opciones)
	_boton(col, "Controles y sonido   [Mayús+F9]", _controles)
	_boton(col, "Cómo se juega   [F12]", _ayuda)
	col.add_child(_hueco(6))
	var salir := _boton(col, "Salir del juego", func(): _dialogo.popup_centered())
	salir.add_theme_stylebox_override("normal",
		UIStyle.button_box(Color(0.30, 0.07, 0.07, 0.88), Color(0.85, 0.30, 0.30, 0.80)))
	salir.add_theme_stylebox_override("hover",
		UIStyle.button_box(Color(0.50, 0.11, 0.11, 0.95), Color(1.0, 0.45, 0.45)))

	var pie := Label.new()
	pie.text = "Esc para volver · el mundo sigue en marcha"
	pie.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	pie.add_theme_font_size_override("font_size", 12)
	pie.add_theme_color_override("font_color", UIStyle.COL_TEXT_DIM)
	col.add_child(pie)

	_dialogo = ConfirmationDialog.new()
	_dialogo.title = "Salir"
	_dialogo.dialog_text = "¿Seguro que quieres salir del juego?"
	_dialogo.ok_button_text = "Salir"
	_dialogo.cancel_button_text = "Seguir jugando"
	_dialogo.confirmed.connect(func(): preload("res://scripts/Salida.gd").cierra(get_tree()))
	add_child(_dialogo)


func _hueco(alto: float) -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(0, alto)
	return c


func _boton(col: VBoxContainer, texto: String, accion: Callable) -> Button:
	var b := Button.new()
	b.text = texto
	b.custom_minimum_size = Vector2(0, 40)
	b.add_theme_font_size_override("font_size", 16)
	b.pressed.connect(accion)
	col.add_child(b)
	return b


func abierto() -> bool:
	return _fondo.visible


func abre() -> void:
	if abierto():
		return
	_raton_antes = Input.mouse_mode
	_fondo.visible = true
	UIStyle.aparece(_caja)
	_raton(Input.MOUSE_MODE_VISIBLE)


func cierra() -> void:
	if not abierto():
		return
	_fondo.visible = false
	_raton(_raton_antes)


# Cierra el menu sin devolver el raton: el panel que se abre lo necesita.
func _deja_paso() -> void:
	_fondo.visible = false


func _opciones() -> void:
	var video := main.get_node_or_null("OpcionesVideo") if main else null
	if video:
		_deja_paso()
		video.alterna()


func _controles() -> void:
	var c := main.get_node_or_null("OpcionesControles") if main else null
	if c:
		_deja_paso()
		c.alterna()


func _ayuda() -> void:
	var ayuda := main.get_node_or_null("AyudaJuego") if main else null
	if ayuda:
		_deja_paso()
		ayuda.abre()


func _raton(modo: Input.MouseMode) -> void:
	# Sin ventana (bancos) no se toca el raton: colgaria Godot.
	if DisplayServer.get_name() != "headless":
		Input.mouse_mode = modo


func _unhandled_input(ev: InputEvent) -> void:
	if abierto() and ev is InputEventKey and ev.pressed and not ev.echo and ev.keycode == KEY_ESCAPE:
		cierra()
		get_viewport().set_input_as_handled()
