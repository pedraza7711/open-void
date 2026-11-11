extends CanvasLayer

# ============================================================
#  LA CRUZ DEL ARMA DE MANO
#
#  Cuatro trazos alrededor del centro que se abren y cierran con el cono de
#  verdad del disparo (fps/Balistica.gd, el mismo que usa el servidor):
#  apuntando y quieto casi se cierra; corriendo, saltando o a rafagas se
#  abre. Asi la cruz dice cuanto se puede fiar uno del siguiente tiro.
#  Apuntando con la mira del arma se esconde (manda la mira).
#
#  Y lo que dice el servidor de los tiros propios (marca()):
#    acierto   una X blanca y fina, un instante
#    cabeza    la X en amarillo, mas gruesa
#    baja      la X en rojo, grande, que se queda un poco mas
#
#  La monta ArmaMano y la alimenta cada fotograma (`radio_px`, `visible_cruz`).
# ============================================================

var radio_px := 8.0          # lo que se abren los trazos (del centro al trazo)
var visible_cruz := true
var _marca := ""
var _t_marca := 0.0
var _dura_marca := 0.0
var _empuje := 0.0           # el golpe de abrirse al disparar
var _lienzo: Control


func _ready() -> void:
	layer = 5
	_lienzo = Control.new()
	_lienzo.set_anchors_preset(Control.PRESET_FULL_RECT)
	_lienzo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_lienzo.draw.connect(_pinta)
	add_child(_lienzo)


## Al disparar: los trazos dan un golpe hacia fuera.
func dispara() -> void:
	_empuje = 1.0


## Lo que paso con un tiro propio: "acierto", "cabeza" o "baja".
func marca(que: String) -> void:
	# Una baja no la tapa un acierto que llegue justo despues.
	if _marca == "baja" and _t_marca > 0.0 and que != "baja":
		return
	_marca = que
	_dura_marca = 0.55 if que == "baja" else 0.28
	_t_marca = _dura_marca


func _process(delta: float) -> void:
	# El arma guardada (en el speeder, dentro de la nave) o escondida: sin cruz.
	var arma := get_parent() as Node3D
	if arma and (not arma.is_visible_in_tree() or not arma.is_processing()):
		visible_cruz = false
	_t_marca = maxf(0.0, _t_marca - delta)
	_empuje = move_toward(_empuje, 0.0, delta * 9.0)
	_lienzo.queue_redraw()


func _pinta() -> void:
	var c := _lienzo.size * 0.5
	if visible_cruz:
		var hueco := radio_px + 3.0 + _empuje * 5.0
		var largo := 7.0
		var sombra := Color(0, 0, 0, 0.55)
		var col := Color(1, 1, 1, 0.85)
		for dir in [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]:
			var a: Vector2 = c + dir * hueco
			var b: Vector2 = c + dir * (hueco + largo)
			_lienzo.draw_line(a, b, sombra, 3.5)
			_lienzo.draw_line(a, b, col, 1.6)
		_lienzo.draw_circle(c, 1.6, sombra)
		_lienzo.draw_circle(c, 1.0, col)
	if _t_marca > 0.0:
		var f := _t_marca / maxf(_dura_marca, 0.01)
		var col := Color(1, 1, 1, f)
		var tam := 9.0
		var grueso := 2.0
		match _marca:
			"cabeza":
				col = Color(1.0, 0.85, 0.2, f)
				tam = 11.0
				grueso = 2.6
			"baja":
				col = Color(1.0, 0.22, 0.15, f)
				tam = 14.0 + (1.0 - f) * 4.0
				grueso = 3.0
		var dentro := 4.0
		for d in [Vector2(1, 1), Vector2(-1, 1), Vector2(1, -1), Vector2(-1, -1)]:
			var u: Vector2 = d.normalized()
			_lienzo.draw_line(c + u * dentro, c + u * (dentro + tam), Color(0, 0, 0, 0.5 * f), grueso + 1.5)
			_lienzo.draw_line(c + u * dentro, c + u * (dentro + tam), col, grueso)
