extends CanvasLayer

# ============================================================
#  LA MIRA DEL RIFLE DE PRECISION
#
#  Con el rifle de precision apuntado del todo, el FPS se oculta y la pantalla
#  entera es el visor: un circulo de vision con vineta negra alrededor, la
#  reticula de cruz fina con marcas de distancia y el punto central. La pone
#  y la quita ArmaMano.gd; la respiracion la mueve tambien ArmaMano (desvia la
#  vista de verdad, no la reticula), y aqui solo se pinta:
#    - `aumento`: 4 u 8 (el que se ve escrito abajo),
#    - `aliento`: 0..1, lo que queda de aguantar la respiracion (Shift),
#    - `cansado`: si se agoto y ahora tiembla mas.
# ============================================================

var aumento := 4.0
var aliento := 1.0
var aguantando := false
var cansado := false

var _vineta: ColorRect
var _reticula: Control
var _texto: Label


func _ready() -> void:
	layer = 5
	_vineta = ColorRect.new()
	_vineta.set_anchors_preset(Control.PRESET_FULL_RECT)
	_vineta.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sh := Shader.new()
	sh.code = """
shader_type canvas_item;
uniform vec2 tam = vec2(1920.0, 1080.0);
void fragment() {
	vec2 p = (UV - 0.5) * tam;
	float r = length(p) / (min(tam.x, tam.y) * 0.47);
	// Negro fuera del circulo; un borde oscuro y algo de aberracion dentro.
	float fuera = smoothstep(0.985, 1.0, r);
	float borde = smoothstep(0.82, 1.0, r) * 0.55;
	COLOR = vec4(0.0, 0.0, 0.0, clamp(fuera + borde, 0.0, 1.0));
}
"""
	var mat := ShaderMaterial.new()
	mat.shader = sh
	_vineta.material = mat
	add_child(_vineta)
	_reticula = Control.new()
	_reticula.set_anchors_preset(Control.PRESET_FULL_RECT)
	_reticula.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_reticula.draw.connect(_pinta)
	add_child(_reticula)
	_texto = Label.new()
	_texto.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_texto.position.y -= 70
	_texto.add_theme_font_size_override("font_size", 15)
	_texto.add_theme_color_override("font_color", Color(0.85, 0.9, 0.8, 0.85))
	_texto.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(_texto)


func _process(_delta: float) -> void:
	var tam := get_viewport().get_visible_rect().size
	(_vineta.material as ShaderMaterial).set_shader_parameter("tam", tam)
	_texto.text = tr("×%d   ·   [Shift] contener la respiración   ·   rueda: aumento") % int(aumento)
	_texto.position = Vector2(tam.x * 0.5 - _texto.size.x * 0.5, tam.y - 64.0)
	_reticula.queue_redraw()


func _pinta() -> void:
	var tam := _reticula.size
	var c := tam * 0.5
	var r := minf(tam.x, tam.y) * 0.47
	var tinta := Color(0.02, 0.02, 0.02, 0.92)
	# La cruz: gruesa desde el borde, fina en el centro.
	for s in [-1.0, 1.0]:
		_reticula.draw_line(c + Vector2(s * r, 0), c + Vector2(s * r * 0.32, 0), tinta, 4.0)
		_reticula.draw_line(c + Vector2(0, s * r), c + Vector2(0, s * r * 0.32), tinta, 4.0)
		_reticula.draw_line(c + Vector2(s * r * 0.32, 0), c + Vector2(s * 3.0, 0), tinta, 1.2)
		_reticula.draw_line(c + Vector2(0, s * r * 0.32), c + Vector2(0, s * 3.0), tinta, 1.2)
	# Marcas de distancia en el brazo de abajo (caida del tiro) y a los lados.
	for k in range(1, 6):
		var y := c.y + k * r * 0.055
		var ancho := 9.0 if k % 2 == 1 else 5.0
		_reticula.draw_line(Vector2(c.x - ancho, y), Vector2(c.x + ancho, y), tinta, 1.2)
		var x := k * r * 0.055
		for s in [-1.0, 1.0]:
			_reticula.draw_line(Vector2(c.x + s * x, c.y - 4), Vector2(c.x + s * x, c.y + 4), tinta, 1.0)
	# El punto: rojo tenue.
	_reticula.draw_circle(c, 1.8, Color(0.9, 0.15, 0.1, 0.9))
	# El aliento: un arco fino arriba a la derecha del circulo.
	if aguantando or aliento < 0.999:
		var col := Color(0.95, 0.35, 0.25, 0.85) if cansado else Color(0.85, 0.9, 0.8, 0.8)
		_reticula.draw_arc(c, r * 0.93, -PI * 0.75, -PI * 0.75 + PI * 0.5 * aliento, 32, col, 3.0)
