extends Node

# ============================================================
#  PARTE DE VUELO (viajeros)
#
#  Al liquidar un encargo de viajeros (server/viajeros.js) el recibo trae el
#  parte: las G de más cada 2 s, las franjas de curvatura y las marcas de lo
#  que pasó (quejas, anuncios, aplausos, desvío, embarque y bajada). Aquí se
#  dibuja la curva con sus marcas, debajo las reseñas de cada viajero y el
#  recibo línea a línea. Se abre solo al llegar (ViajerosHUD.gd) y desde los
#  recibos de la terminal (ViajerosPestana.gd). [Esc] cierra.
#
#  Solo pinta lo que manda el servidor: no calcula nada.
# ============================================================

const UIStyle := preload("res://scripts/UIStyle.gd")
const PANEL := preload("res://scripts/ContratosPanel.gd")

const TIPO_ICONO := {"apurado": "⏱", "miedoso": "😰", "turista": "📷", "tolerante": "🙂"}
const MARCA := {
	"queja": {"col": Color(1.0, 0.38, 0.32), "txt": "queja"},
	"anuncio": {"col": Color(0.42, 0.90, 1.0), "txt": "anuncio"},
	"aplauso": {"col": Color(0.42, 0.95, 0.55), "txt": "aplausos"},
	"curvatura": {"col": Color(0.75, 0.55, 1.0), "txt": "curvatura"},
	"desvio": {"col": Color(1.0, 0.76, 0.25), "txt": "pide desvío"},
	"desvio_si": {"col": Color(1.0, 0.76, 0.25), "txt": "desvío aceptado"},
	"desvio_no": {"col": Color(1.0, 0.55, 0.25), "txt": "desvío rechazado"},
	"aterrizaje_duro": {"col": Color(1.0, 0.2, 0.2), "txt": "aterrizaje duro"},
	"lento": {"col": Color(1.0, 0.65, 0.4), "txt": "«¿falta mucho?»"},
	"maravilla": {"col": Color(0.95, 0.85, 0.4), "txt": "maravilla"},
	"embarque": {"col": Color(0.6, 0.7, 0.8), "txt": "embarque"},
	"bajada": {"col": Color(0.6, 0.7, 0.8), "txt": "bajada"},
}

var abierto := false
var _capa: CanvasLayer
var _panel: PanelContainer
var _titulo: Label
var _grafico: Control
var _cuerpo: VBoxContainer
var _raton_antes := Input.MOUSE_MODE_VISIBLE


class Grafico extends Control:
	var parte: Dictionary = {}

	func _draw() -> void:
		var puntos: Array = parte.get("puntos", [])
		var marcas: Array = parte.get("marcas", [])
		var r := Rect2(Vector2(44, 10), size - Vector2(56, 34))
		draw_rect(r, Color(0.02, 0.05, 0.09, 0.9))
		draw_rect(r, Color(0.14, 0.46, 0.62, 0.55), false, 1.0)
		var fuente := ThemeDB.fallback_font
		if puntos.is_empty():
			draw_string(fuente, r.position + Vector2(12, 24), tr("Sin datos de vuelo."), HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(0.58, 0.68, 0.78))
			return
		var t_max := 1.0
		var g_max := 1.0
		for p in puntos:
			t_max = maxf(t_max, float(p.get("t", 0)))
			g_max = maxf(g_max, float(p.get("g", 0)))
		for m in marcas:
			t_max = maxf(t_max, float(m.get("t", 0)))
		g_max = ceilf(g_max * 2.0) / 2.0
		var x_de := func(t: float) -> float: return r.position.x + r.size.x * t / t_max
		var y_de := func(g: float) -> float: return r.end.y - r.size.y * clampf(g / g_max, 0.0, 1.0)
		# Franjas de curvatura.
		var desde := -1.0
		for p in puntos:
			var w := int(p.get("w", 0)) == 1
			if w and desde < 0.0:
				desde = float(p.get("t", 0))
			elif not w and desde >= 0.0:
				var x0: float = x_de.call(desde)
				draw_rect(Rect2(x0, r.position.y, x_de.call(float(p.get("t", 0))) - x0, r.size.y), Color(0.75, 0.55, 1.0, 0.16))
				desde = -1.0
		if desde >= 0.0:
			var x0: float = x_de.call(desde)
			draw_rect(Rect2(x0, r.position.y, r.end.x - x0, r.size.y), Color(0.75, 0.55, 1.0, 0.16))
		# Rejilla de G.
		var g := 0.5
		while g <= g_max + 0.001:
			var y: float = y_de.call(g)
			draw_line(Vector2(r.position.x, y), Vector2(r.end.x, y), Color(1, 1, 1, 0.07))
			draw_string(fuente, Vector2(4, y + 5), tr("%.1fg" % g), HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(0.58, 0.68, 0.78))
			g += 0.5
		# La curva.
		var linea := PackedVector2Array()
		for p in puntos:
			linea.append(Vector2(x_de.call(float(p.get("t", 0))), y_de.call(float(p.get("g", 0)))))
		if linea.size() >= 2:
			draw_polyline(linea, Color(0.42, 0.90, 1.0), 2.0, true)
		# Las marcas.
		for m in marcas:
			var info: Dictionary = MARCA.get(str(m.get("tipo", "")), {"col": Color.WHITE})
			var x: float = x_de.call(float(m.get("t", 0)))
			draw_line(Vector2(x, r.position.y), Vector2(x, r.end.y), Color(info["col"], 0.55), 1.0)
			draw_colored_polygon(PackedVector2Array([Vector2(x - 5, r.position.y), Vector2(x + 5, r.position.y), Vector2(x, r.position.y + 8)]), info["col"])
		# Eje del tiempo.
		var paso := 60.0 if t_max > 240.0 else 30.0
		var t := 0.0
		while t <= t_max:
			draw_string(fuente, Vector2(x_de.call(t) - 10, r.end.y + 16), tr("%d:%02d" % [int(t / 60.0), int(fmod(t, 60.0))]), HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(0.58, 0.68, 0.78))
			t += paso


func _ready() -> void:
	name = "ParteVuelo"
	add_to_group("parte_vuelo")
	_capa = CanvasLayer.new()
	UIStyle.modal(_capa)
	_capa.layer = 17
	_capa.visible = false
	add_child(_capa)
	_panel = PanelContainer.new()
	_panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_panel.custom_minimum_size = Vector2(900, 600)
	_panel.offset_left = -450
	_panel.offset_right = 450
	_panel.offset_top = -300
	_panel.offset_bottom = 300
	_panel.add_theme_stylebox_override("panel", UIStyle.panel(UIStyle.COL_PANEL_BG_SOLID, UIStyle.COL_BORDER_BRIGHT, 10))
	_panel.theme = UIStyle.build_theme()
	_capa.add_child(_panel)
	var m := MarginContainer.new()
	for k in ["margin_left", "margin_right", "margin_top", "margin_bottom"]:
		m.add_theme_constant_override(k, 14)
	_panel.add_child(m)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	m.add_child(v)
	var cab := HBoxContainer.new()
	v.add_child(cab)
	_titulo = _etiqueta("PARTE DE VUELO", UIStyle.COL_CYAN, 20)
	var c := UIStyle.cabecera(_titulo, "contratos")
	c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cab.add_child(c)
	var cerrar := Button.new()
	cerrar.text = "✕  Cerrar [Esc]"
	cerrar.pressed.connect(cierra)
	cab.add_child(cerrar)
	_grafico = Grafico.new()
	_grafico.custom_minimum_size = Vector2(0, 200)
	v.add_child(_grafico)
	var ley := _etiqueta("", UIStyle.COL_TEXT_DIM, 12)
	ley.text = "Curva: G de más que sintieron los viajeros · franja violeta: curvatura · ▼ rojo: queja · azul: anuncio · verde: aplausos · ámbar: desvío"
	v.add_child(ley)
	var sc := ScrollContainer.new()
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	v.add_child(sc)
	_cuerpo = VBoxContainer.new()
	_cuerpo.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_cuerpo.add_theme_constant_override("separation", 6)
	sc.add_child(_cuerpo)


func _etiqueta(t: String, c: Color, tam: int = 15) -> Label:
	var l := Label.new()
	l.text = t
	l.add_theme_color_override("font_color", c)
	l.add_theme_font_size_override("font_size", tam)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return l


func abre(recibo: Dictionary) -> void:
	if not abierto:
		_raton_antes = Input.mouse_mode
	abierto = true
	_capa.visible = true
	UIStyle.aparece(_panel)
	var est := float(recibo.get("estrellas", 0))
	_titulo.text = tr("PARTE DE VUELO — %s → %s · %s km · %s") % [str(recibo.get("origen", "")), str(recibo.get("destino", "")),
		str(recibo.get("km", "")), (tr("%.1f ★") % est) if est > 0.0 else str(recibo.get("motivo", ""))]
	(_grafico as Grafico).parte = recibo.get("parte", {}) if recibo.get("parte") is Dictionary else {}
	_grafico.queue_redraw()
	for h in _cuerpo.get_children():
		h.queue_free()
	for r in recibo.get("resenas", []):
		var e := int(r.get("estrellas", 0))
		var col := UIStyle.COL_GREEN if e >= 4 else (UIStyle.COL_AMBER if e == 3 else UIStyle.COL_RED)
		_cuerpo.add_child(_etiqueta(tr("%s %s  %s  · confort %d · %s") % [TIPO_ICONO.get(str(r.get("tipo", "")), "🙂"), str(r.get("nombre", "")),
			"★".repeat(e) + "☆".repeat(5 - e), int(r.get("confort", 0)), PANEL.creditos(float(r.get("pago", 0)))], col, 15))
		_cuerpo.add_child(_etiqueta(tr("      «%s»") % str(r.get("texto", "")), UIStyle.COL_TEXT_DIM, 13))
	_cuerpo.add_child(HSeparator.new())
	for l in recibo.get("lineas", []):
		var imp := float(l.get("importe", 0))
		var txt := str(l.get("concepto", ""))
		if l.has("fianza"):
			txt += tr("  (%s)") % PANEL.creditos(float(l["fianza"]))
		_cuerpo.add_child(_etiqueta("%s   %s" % [txt, PANEL.creditos(imp) if imp != 0.0 else ""], UIStyle.COL_TEXT, 13))
	_cuerpo.add_child(_etiqueta(tr("Total: %s  ·  reputación %+.1f  ·  tasa de andén pagada al aceptar: %s") % [PANEL.creditos(float(recibo.get("total", 0))),
		float(recibo.get("reputacion", 0)), PANEL.creditos(float(recibo.get("tasa", 0)))], UIStyle.COL_GREEN, 16))
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func cierra() -> void:
	abierto = false
	_capa.visible = false
	Input.mouse_mode = _raton_antes


func _unhandled_input(ev: InputEvent) -> void:
	if abierto and ev is InputEventKey and ev.pressed and not ev.echo and ev.keycode == KEY_ESCAPE:
		cierra()
		get_viewport().set_input_as_handled()
