extends PanelContainer
class_name DraggablePanel

# ============================================================
#  PANEL ARRASTRABLE PARA LA UI DEL MMO (DRAGGABLE WINDOWS)
#
#  Permite al jugador mover libremente cualquier panel de la interfaz
#  (Visión General, Estado del Piloto, Fijado de Target, Bodega de Carga
#  y Mercado) haciendo clic y arrastrando con el botón izquierdo del ratón.
# ============================================================

var is_dragging: bool = false
var drag_offset: Vector2 = Vector2.ZERO

func _ready() -> void:
	mouse_default_cursor_shape = Control.CURSOR_MOVE
	_setup_mouse_pass(self)

func _setup_mouse_pass(node: Node) -> void:
	for child in node.get_children():
		if child is Control:
			if not (child is Button or child is ScrollContainer or child is LineEdit):
				child.mouse_filter = Control.MOUSE_FILTER_PASS
			_setup_mouse_pass(child)

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_LEFT:
			if event.pressed:
				is_dragging = true
				drag_offset = get_global_mouse_position() - global_position
				# Llevar el panel al frente al hacer clic sobre él
				var parent_control = get_parent()
				if parent_control:
					parent_control.move_child(self, parent_control.get_child_count() - 1)
			else:
				is_dragging = false
	elif event is InputEventMouseMotion and is_dragging:
		var viewport_size = get_viewport_rect().size
		var new_pos = get_global_mouse_position() - drag_offset
		new_pos.x = clamp(new_pos.x, 0, viewport_size.x - size.x)
		new_pos.y = clamp(new_pos.y, 0, viewport_size.y - size.y)
		global_position = new_pos
