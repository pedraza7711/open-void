extends CanvasLayer

# ============================================================
#  DE DONDE VIENE EL DAÑO
#
#  Un arco rojo en el borde de un circulo alrededor del centro de la
#  pantalla, hacia donde esta quien te ha dado (respecto de hacia donde se
#  mira), que se apaga en un segundo y medio. Varios a la vez si te dan
#  desde varios sitios. Lo usan la sesion de las estaciones y ArmaSuperficie:
#  marca(camara, origen_global) cuando un disparo da al piloto.
# ============================================================

const DURA := 1.6

var _marcas: Array = []   # [{angulo, t}]
var _lienzo: Control


func _ready() -> void:
	layer = 6
	_lienzo = Control.new()
	_lienzo.set_anchors_preset(Control.PRESET_FULL_RECT)
	_lienzo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_lienzo.draw.connect(_pinta)
	add_child(_lienzo)


## Un disparo desde `origen` (global) ha dado al que mira por `camara`.
func marca(camara: Camera3D, origen: Vector3) -> void:
	if camara == null:
		return
	var local := camara.global_transform.affine_inverse() * origen
	# En el plano de la pantalla: x derecha, -z delante (arriba en el dibujo).
	var ang := atan2(local.x, -local.z)
	for m in _marcas:
		if absf(angle_difference(float(m["angulo"]), ang)) < 0.3:
			m["angulo"] = ang
			m["t"] = DURA
			return
	_marcas.append({"angulo": ang, "t": DURA})


func _process(delta: float) -> void:
	for m in _marcas:
		m["t"] = float(m["t"]) - delta
	_marcas = _marcas.filter(func(m): return float(m["t"]) > 0.0)
	_lienzo.queue_redraw()


func _pinta() -> void:
	var tam := _lienzo.size
	var c := tam * 0.5
	var r := minf(tam.x, tam.y) * 0.22
	for m in _marcas:
		var a := float(m["angulo"]) - PI * 0.5
		var alfa := clampf(float(m["t"]) / DURA, 0.0, 1.0)
		_lienzo.draw_arc(c, r, a - 0.32, a + 0.32, 24, Color(1.0, 0.12, 0.08, 0.85 * alfa), 7.0, true)
		_lienzo.draw_arc(c, r + 9.0, a - 0.18, a + 0.18, 16, Color(1.0, 0.3, 0.2, 0.5 * alfa), 3.0, true)
