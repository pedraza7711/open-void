extends CanvasLayer

# ============================================================
#  BOTON DE SALIR
#
#  Un boton pequeño en la esquina para cerrar el juego, con confirmacion.
#  Solo se ve con el cursor suelto (Tab en vuelo, o cualquier panel
#  abierto): volando con el raton capturado no molesta ni se puede pulsar.
#  No va en Esc porque Esc ya lo usan varios paneles para cerrarse.
# ============================================================

const UIStyle = preload("res://scripts/UIStyle.gd")

var _boton: Button
var _dialogo: ConfirmationDialog


func _ready() -> void:
	layer = 95
	_boton = Button.new()
	_boton.text = "⏻ Salir"
	_boton.tooltip_text = "Cerrar el juego"
	_boton.focus_mode = Control.FOCUS_NONE
	_boton.anchor_left = 1.0
	_boton.anchor_right = 1.0
	_boton.anchor_top = 1.0
	_boton.anchor_bottom = 1.0
	_boton.offset_left = -96
	_boton.offset_right = -12
	_boton.offset_top = -44
	_boton.offset_bottom = -12
	var sb := UIStyle.panel(Color(0.35, 0.08, 0.08, 0.85), Color(0.9, 0.3, 0.3, 0.9), 6)
	_boton.add_theme_stylebox_override("normal", sb)
	var sb_h := UIStyle.panel(Color(0.55, 0.12, 0.12, 0.95), Color(1.0, 0.45, 0.45), 6)
	_boton.add_theme_stylebox_override("hover", sb_h)
	_boton.add_theme_stylebox_override("pressed", sb_h)
	_boton.add_theme_color_override("font_color", Color.WHITE)
	_boton.add_theme_font_size_override("font_size", 14)
	_boton.pressed.connect(_pregunta)
	add_child(_boton)

	_dialogo = ConfirmationDialog.new()
	_dialogo.title = "Salir"
	_dialogo.dialog_text = "¿Seguro que quieres salir del juego?"
	_dialogo.ok_button_text = "Salir"
	_dialogo.cancel_button_text = "Seguir jugando"
	_dialogo.confirmed.connect(func(): preload("res://scripts/Salida.gd").cierra(get_tree()))
	add_child(_dialogo)


func _pregunta() -> void:
	_dialogo.popup_centered()


func _process(_delta: float) -> void:
	_boton.visible = (Input.mouse_mode != Input.MOUSE_MODE_CAPTURED and not UIStyle.login_delante(get_tree())) or _dialogo.visible
