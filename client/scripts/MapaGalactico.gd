extends Node

# ============================================================
#  MAPA GALACTICO  [F4]
#
#  Las estrellas alrededor del sistema actual, tal como las manda el
#  servidor (server/galaxia.js, s_mapa_galaxia): el cliente no genera la
#  galaxia, solo la pinta. Clic en una estrella para elegirla, rueda para
#  acercar, arrastrar con el boton derecho o central para moverse.
#
#  [Fijar rumbo] pide el salto (c_salto): el servidor carga el motor unos
#  segundos y lo aborta si la nave baja a la atmosfera, se posa o recibe
#  daño. El mapa se cierra solo para volar: el salto se hace a los mandos,
#  con el morro hacia la estrella y tirando de la palanca (MotorSalto.gd,
#  que tambien pinta abajo lo que falta). Al llegar, el cambio de sistema
#  es el de siempre (s_system_changed).
#
#  EL HELIO-3 (server/juego/salto.js): con Helio-3 en la bodega el motor
#  llega mas lejos, hasta `rangoHelio`, a `helioPorAl` unidades por año luz
#  de mas. Se pinta un segundo anillo, ambar, y las estrellas con gigante
#  gaseoso (las "gasolineras", donde se saca) llevan un aro de nubes.
#
#  COMPAÑEROS Y AMIGOS (server/grupos.js): el servidor añade `companeros`
#  ({nombre, sistema, tipo: grupo|amigo}) y sus estrellas aunque queden
#  lejos. Se pintan con un rombo azul (escuadron) o dorado (amigo) y salen
#  en la lista de la derecha: pulsar uno elige su sistema para saltar.
#  abre_en(sistema) abre el mapa ya con ese sistema elegido (el "Ir" del
#  panel de amigos, Escuadron.gd).
# ============================================================

const UIStyle := preload("res://scripts/UIStyle.gd")

const MOTIVOS := {
	"lejos": "Fuera del alcance del motor de salto",
	"destino": "No hay nada a donde saltar ahí",
	"posada": "Despega primero: la nave está posada",
	# Aparcada = el piloto se levanto a caminar por la nave (o esta acoplada a
	# una estacion): nadie a los mandos, y puede haber visitantes dentro.
	"aparcada": "Siéntate a los mandos para saltar",
	"atmosfera": "Sal de la atmósfera para saltar",
	"destruida": "La nave está destruida",
	"dano": "Salto abortado: la nave ha recibido daño",
	"piloto": "Salto cancelado",
	"sin_combustible": "Sin combustible: un salto gasta 20 u. Amariza en un mar o reposta en una ciudad",
	"sin_helio": "No llevas bastante Helio-3 para llegar tan lejos. Se saca de las nubes de un gigante gaseoso",
}
const AMBAR_HELIO := Color(1.0, 0.72, 0.25)
const COLOR_ESTRELLA := {
	"amarilla": Color(1.0, 0.92, 0.55), "naranja": Color(1.0, 0.70, 0.38),
	"roja": Color(1.0, 0.45, 0.35), "blanca": Color(0.95, 0.97, 1.0), "azul": Color(0.55, 0.75, 1.0),
}

var abierto := false
var _datos: Dictionary = {}
var _elegida := ""
var _carga: Dictionary = {}       # {destino, hasta (ms del reloj local)}
var _modo_raton_antes := Input.MOUSE_MODE_VISIBLE

var _capa: CanvasLayer
var _panel: PanelContainer
var _dibujo: Dibujo
var _titulo: Label
var _ficha: Label
var _boton: Button
var _aviso: Label
var _aviso_t := 0.0

var _companeros: VBoxContainer
var _ir_a := ""
# Lo que falta para cerrar el mapa tras fijar el rumbo (s), o 0.
var _cierra_t := 0.0
const CIERRA_TRAS_RUMBO := 1.2


class Dibujo extends Control:
	var mapa: Node
	var escala := 34.0            # pixeles por año luz
	var centro := Vector2.ZERO    # año luz en el centro de la vista
	var _arrastre := false

	func _draw() -> void:
		var d: Dictionary = mapa._datos
		draw_rect(Rect2(Vector2.ZERO, size), Color(0.01, 0.015, 0.03, 0.96))
		if d.is_empty():
			return
		var origen := Vector2(float(d["x"]), float(d["y"]))
		var mitad := size * 0.5
		var a_px := func(p: Vector2) -> Vector2: return mitad + (p - centro) * escala * Vector2(1, -1)
		# Rejilla: una linea por año luz.
		var rx := int(ceil(mitad.x / escala)) + 1
		var ry := int(ceil(mitad.y / escala)) + 1
		var c0 := Vector2(floor(centro.x), floor(centro.y))
		for i in range(-rx, rx + 1):
			var x: float = a_px.call(Vector2(c0.x + i, 0)).x
			draw_line(Vector2(x, 0), Vector2(x, size.y), Color(0.2, 0.35, 0.5, 0.10))
		for j in range(-ry, ry + 1):
			var y: float = a_px.call(Vector2(0, c0.y + j)).y
			draw_line(Vector2(0, y), Vector2(size.x, y), Color(0.2, 0.35, 0.5, 0.10))
		# Alcance del motor de salto, alrededor de donde esta la nave.
		var po: Vector2 = a_px.call(origen)
		# Hasta donde llega con el Helio-3 que lleva: el anillo de lo posible,
		# continuo; el de lo que podria con mas helio, punteado.
		var r_helio: float = mapa.alcance_helio()
		if float(d.get("rangoHelio", 0.0)) > float(d["rango"]):
			var r_max := float(d["rangoHelio"]) * escala
			for k in 72:
				if k % 2 == 0:
					draw_arc(po, r_max, TAU * k / 72.0, TAU * (k + 1) / 72.0, 4, Color(AMBAR_HELIO, 0.30), 1.2, true)
			if r_helio > float(d["rango"]) + 1e-6:
				draw_arc(po, r_helio * escala, 0, TAU, 96, Color(AMBAR_HELIO, 0.6), 1.8, true)
				draw_circle(po, r_helio * escala, Color(AMBAR_HELIO, 0.03))
		draw_arc(po, float(d["rango"]) * escala, 0, TAU, 96, Color(0.42, 0.90, 1.0, 0.55), 2.0, true)
		draw_circle(po, float(d["rango"]) * escala, Color(0.42, 0.90, 1.0, 0.05))
		var fuente := ThemeDB.fallback_font
		# Rotulos ya puestos: uno nuevo que pise a otro prueba debajo o a la
		# izquierda, y si no cabe se calla (los importantes van primero).
		var ocupados: Array[Rect2] = []
		var rotulos: Array = []
		# Y los puntos de las estrellas, que tampoco se tapan.
		var puntos: Array[Rect2] = []
		for e in d["estrellas"]:
			var p: Vector2 = a_px.call(Vector2(float(e["x"]), float(e["y"])))
			if p.x < -40 or p.y < -40 or p.x > size.x + 40 or p.y > size.y + 40:
				continue
			var col: Color = COLOR_ESTRELLA.get(str(e["tipo"]), Color.WHITE)
			var seg := float(e["seguridad"])
			var anillo := Color(1.0, 0.38, 0.32).lerp(Color(1.0, 0.76, 0.25), clampf(seg * 2.0, 0.0, 1.0)) \
				.lerp(Color(0.42, 0.95, 0.55), clampf(seg * 2.0 - 1.0, 0.0, 1.0))
			var r := 4.5 if bool(e["nucleo"]) else 3.2
			var radio_ocupado := r + (11.0 if str(e["id"]) == str(d["centro"]) or str(e["id"]) == mapa._elegida else 4.0)
			puntos.append(Rect2(p - Vector2.ONE * radio_ocupado, Vector2.ONE * radio_ocupado * 2.0))
			draw_circle(p, r + 3.0, Color(col, 0.18))
			draw_circle(p, r, col)
			draw_arc(p, r + 3.5, 0, TAU, 24, Color(anillo, 0.85), 1.5, true)
			if bool(e.get("conocido", false)):
				draw_circle(p + Vector2(r + 4, -r - 4), 2.0, Color(0.42, 0.90, 1.0))
			# Un gigante gaseoso: un aro achatado de nubes, como un planeta con anillo.
			if bool(e.get("gas", false)):
				var pts := PackedVector2Array()
				for k in 25:
					var a := TAU * k / 24.0
					pts.append(p + Vector2(cos(a) * (r + 7.0), sin(a) * (r + 7.0) * 0.38))
				draw_polyline(pts, Color(AMBAR_HELIO, 0.85), 1.4, true)
			if str(e["id"]) == str(d["centro"]):
				draw_arc(p, r + 8.0, 0, TAU, 32, Color(0.42, 0.90, 1.0), 2.0, true)
			if str(e["id"]) == mapa._elegida:
				draw_arc(p, r + 11.0, 0, TAU, 32, Color(1.0, 0.76, 0.25), 2.5, true)
			# Rotulos: con todos a la vez se pisaban unos a otros. Siempre el
			# nucleo, lo que esta al alcance y lo elegido; el resto, al acercar.
			var al_alcance := float(e["distancia"]) <= maxf(float(d["rango"]), r_helio) + 1e-6
			var gente: Array = mapa.companeros_en(str(e["id"]))
			if not gente.is_empty():
				var k := 0
				for cp in gente:
					var col_c: Color = Color(1.0, 0.82, 0.35) if str(cp["tipo"]) == "amigo" else Color(0.45, 0.78, 1.0)
					var q := p + Vector2(-r - 10 - k * 11, -r - 8)
					var t := 4.5
					draw_colored_polygon(PackedVector2Array([q + Vector2(0, -t), q + Vector2(t, 0), q + Vector2(0, t), q + Vector2(-t, 0)]), col_c)
					k += 1
				var nombres := ", ".join(gente.map(func(cp): return str(cp["nombre"])))
				draw_string(fuente, p + Vector2(r + 6, 18), tr(nombres), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(0.6, 0.85, 1.0, 0.95))
			if escala >= 60.0 or bool(e["nucleo"]) or al_alcance or str(e["id"]) == mapa._elegida or not gente.is_empty():
				var importante: bool = al_alcance or str(e["id"]) == mapa._elegida or str(e["id"]) == str(d["centro"])
				rotulos.append({"p": p, "r": r, "texto": mapa.nombre_corto(e), "importante": importante,
					"orden": 0 if str(e["id"]) == mapa._elegida else (1 if importante else 2)})
		rotulos.sort_custom(func(a, b): return a["orden"] < b["orden"])
		for ro in rotulos:
			var tam := fuente.get_string_size(tr(ro["texto"]), HORIZONTAL_ALIGNMENT_LEFT, -1, 12)
			var p: Vector2 = ro["p"]
			var r: float = ro["r"]
			var sitios := [p + Vector2(r + 6, 4), p + Vector2(r + 6, 18), p + Vector2(-r - 6 - tam.x, 4),
				p + Vector2(-tam.x * 0.5, r + 18), p + Vector2(-tam.x * 0.5, -r - 8), p + Vector2(r + 6, -10)]
			# Lo que esta al alcance sale siempre: si no hay hueco limpio, al
			# menos sin pisar otro rotulo aunque roce un punto.
			for limpio in ([true, false] if ro["importante"] else [true]):
				var puesto := false
				for base in sitios:
					var caja := Rect2(base - Vector2(0, tam.y * 0.8), tam).grow(2.0)
					if ocupados.any(func(o): return o.intersects(caja)):
						continue
					if limpio and puntos.any(func(o): return o.intersects(caja)):
						continue
					ocupados.append(caja)
					draw_string(fuente, base, tr(ro["texto"]), HORIZONTAL_ALIGNMENT_LEFT, -1, 12,
						Color(0.85, 0.92, 1.0, 0.95 if ro["importante"] else 0.6))
					puesto = true
					break
				if puesto:
					break

	func _gui_input(ev: InputEvent) -> void:
		if ev is InputEventMouseButton and ev.pressed:
			if ev.button_index == MOUSE_BUTTON_WHEEL_UP:
				escala = minf(escala * 1.15, 120.0)
				queue_redraw()
			elif ev.button_index == MOUSE_BUTTON_WHEEL_DOWN:
				escala = maxf(escala / 1.15, 10.0)
				queue_redraw()
			elif ev.button_index == MOUSE_BUTTON_LEFT:
				mapa._elige_cerca(ev.position)
		if ev is InputEventMouseButton and (ev.button_index == MOUSE_BUTTON_RIGHT or ev.button_index == MOUSE_BUTTON_MIDDLE):
			_arrastre = ev.pressed
		if ev is InputEventMouseMotion and _arrastre:
			centro -= ev.relative / escala * Vector2(1, -1)
			queue_redraw()


func _ready() -> void:
	name = "MapaGalactico"
	_construye()
	NetworkManager.mapa_galaxia.connect(_al_mapa)
	NetworkManager.salto.connect(_al_salto)
	NetworkManager.system_changed.connect(func(_id, _n):
		_carga = {}
		if abierto:
			NetworkManager.send_mapa_galaxia())


func _construye() -> void:
	_capa = CanvasLayer.new()
	UIStyle.modal(_capa)
	_capa.layer = 60
	_capa.visible = false
	add_child(_capa)
	var raiz := Control.new()
	raiz.set_anchors_preset(Control.PRESET_FULL_RECT)
	raiz.mouse_filter = Control.MOUSE_FILTER_IGNORE
	raiz.theme = UIStyle.build_theme()
	_capa.add_child(raiz)
	# Un velo sobre la cabina: por los bordes asomaban la escalera del HUD
	# y las pantallas.
	var velo := ColorRect.new()
	velo.color = Color(0.0, 0.01, 0.025, 0.82)
	velo.set_anchors_preset(Control.PRESET_FULL_RECT)
	velo.mouse_filter = Control.MOUSE_FILTER_STOP
	raiz.add_child(velo)

	_panel = PanelContainer.new()
	_panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	_panel.offset_left = 60
	_panel.offset_top = 50
	_panel.offset_right = -60
	_panel.offset_bottom = -50
	var fondo := UIStyle.panel(Color(0.015, 0.035, 0.065, 0.98), UIStyle.COL_BORDER_BRIGHT, 8)
	fondo.set_content_margin_all(16)
	_panel.add_theme_stylebox_override("panel", fondo)
	raiz.add_child(_panel)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 8)
	_panel.add_child(col)
	_titulo = Label.new()
	col.add_child(UIStyle.cabecera(_titulo, "mapa"))
	var fila := HBoxContainer.new()
	fila.size_flags_vertical = Control.SIZE_EXPAND_FILL
	fila.add_theme_constant_override("separation", 12)
	col.add_child(fila)

	_dibujo = Dibujo.new()
	_dibujo.mapa = self
	_dibujo.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_dibujo.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_dibujo.clip_contents = true
	fila.add_child(_dibujo)

	var lado := VBoxContainer.new()
	lado.custom_minimum_size = Vector2(280, 0)
	lado.add_theme_constant_override("separation", 10)
	fila.add_child(lado)
	_ficha = Label.new()
	_ficha.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_ficha.add_theme_font_size_override("font_size", 15)
	lado.add_child(_ficha)
	_boton = Button.new()
	_boton.custom_minimum_size = Vector2(0, 40)
	_boton.pressed.connect(_al_boton)
	lado.add_child(_boton)
	_aviso = Label.new()
	_aviso.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_aviso.add_theme_color_override("font_color", UIStyle.COL_AMBER)
	lado.add_child(_aviso)
	_companeros = VBoxContainer.new()
	_companeros.add_theme_constant_override("separation", 4)
	lado.add_child(_companeros)
	var leyenda := Label.new()
	leyenda.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	leyenda.add_theme_color_override("font_color", UIStyle.COL_TEXT_DIM)
	leyenda.add_theme_font_size_override("font_size", 12)
	leyenda.text = "Anillo: seguridad (verde alta, rojo baja).\nPunto azul: sistema ya visitado.\nRombo azul: tu escuadrón · dorado: un amigo.\nCírculo: alcance del motor de salto.\n\nCómo se salta: fija el rumbo, apunta el morro a la estrella marcada en el cielo, acelera hacia ella y tira de la palanca [K].\n\nClic: elegir · Rueda: zoom · Botón derecho: mover · [F4] o [Esc]: cerrar"
	lado.add_child(leyenda)
	_pinta_ficha()


func abre() -> void:
	abierto = true
	_capa.visible = true
	UIStyle.aparece(_panel)
	_modo_raton_antes = Input.mouse_mode
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_titulo.text = "MAPA GALÁCTICO — consultando..."
	NetworkManager.send_mapa_galaxia()


## Abre el mapa con `sistema` elegido en cuanto llegue (el "Ir" de Escuadron.gd).
func abre_en(sistema: String) -> void:
	_ir_a = sistema
	if abierto:
		NetworkManager.send_mapa_galaxia()
	else:
		abre()


func companeros_en(sistema: String) -> Array:
	var out := []
	for cp in _datos.get("companeros", []):
		if str(cp.get("sistema", "")) == sistema:
			out.append(cp)
	return out


func cierra() -> void:
	abierto = false
	_capa.visible = false
	Input.mouse_mode = _modo_raton_antes


func _unhandled_input(ev: InputEvent) -> void:
	if not (ev is InputEventKey and ev.pressed and not ev.echo):
		return
	if ev.keycode == KEY_F4:
		if abierto:
			cierra()
		else:
			abre()
		get_viewport().set_input_as_handled()
	elif ev.keycode == KEY_ESCAPE and abierto:
		cierra()
		get_viewport().set_input_as_handled()


func _process(delta: float) -> void:
	if _aviso_t > 0.0:
		_aviso_t -= delta
		if _aviso_t <= 0.0:
			_aviso.text = ""
	# Rumbo fijado: el mapa se cierra solo al poco (hay que ir a los mandos).
	if _cierra_t > 0.0:
		_cierra_t -= delta
		if _cierra_t <= 0.0 and abierto and not _carga.is_empty():
			cierra()
	if not _carga.is_empty() and abierto:
		_pinta_ficha()


func _al_mapa(d: Dictionary) -> void:
	_datos = d
	_dibujo.centro = Vector2(float(d["x"]), float(d["y"]))
	var aqui := _estrella(str(d["centro"]))
	_titulo.text = tr("MAPA GALÁCTICO — ") + (str(aqui.get("nombre", d["centro"])) if not aqui.is_empty() else str(d["centro"]))
	if d.get("carga") is Dictionary:
		_carga = {"destino": d["carga"]["destino"], "hasta": Time.get_ticks_msec() + float(d["carga"]["quedaMs"])}
	if _ir_a != "" and not _estrella(_ir_a).is_empty():
		_elegida = _ir_a
		var e := _estrella(_ir_a)
		_dibujo.centro = Vector2(float(e["x"]), float(e["y"])).lerp(_dibujo.centro, 0.5)
	_ir_a = ""
	if _estrella(_elegida).is_empty():
		_elegida = ""
	_pinta_companeros()
	_pinta_ficha()
	_dibujo.queue_redraw()


## La lista de compañeros y amigos conectados: pulsar uno elige su sistema.
func _pinta_companeros() -> void:
	for h in _companeros.get_children():
		h.queue_free()
	var lista: Array = _datos.get("companeros", [])
	if lista.is_empty():
		return
	var t := Label.new()
	t.text = "ESCUADRÓN Y AMIGOS"
	t.add_theme_color_override("font_color", UIStyle.COL_AMBER)
	t.add_theme_font_size_override("font_size", 13)
	_companeros.add_child(t)
	for cp in lista:
		var sis := str(cp.get("sistema", ""))
		var b := Button.new()
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.focus_mode = Control.FOCUS_NONE
		b.text = tr("%s %s · %s") % ["★" if str(cp.get("tipo", "")) == "amigo" else "◆", str(cp.get("nombre", "")),
			"aquí" if sis == str(_datos.get("centro", "")) else _nombre_corto_id(sis)]
		b.add_theme_color_override("font_color", Color(1.0, 0.82, 0.35) if str(cp.get("tipo", "")) == "amigo" else Color(0.45, 0.78, 1.0))
		b.pressed.connect(func():
			if _estrella(sis).is_empty():
				return
			_elegida = sis
			var e := _estrella(sis)
			_dibujo.centro = Vector2(float(e["x"]), float(e["y"])).lerp(Vector2(float(_datos["x"]), float(_datos["y"])), 0.5)
			_pinta_ficha()
			_dibujo.queue_redraw())
		_companeros.add_child(b)


func _nombre_corto_id(id: String) -> String:
	var e := _estrella(id)
	return nombre_corto(e) if not e.is_empty() else id


func _al_salto(d: Dictionary) -> void:
	var estado := str(d.get("estado", ""))
	match estado:
		"cargando":
			_carga = {"destino": str(d["destino"]), "hasta": Time.get_ticks_msec() + float(d["segundos"]) * 1000.0}
			if abierto:
				_cierra_t = CIERRA_TRAS_RUMBO
		"cancelado", "rechazado":
			_carga = {}
			var txt: String = MOTIVOS.get(str(d.get("motivo", "")), "No se puede saltar")
			if str(d.get("motivo", "")) == "sin_combustible" and d.has("combustible"):
				txt += tr(" (llevas %d u)") % int(d["combustible"])
			if str(d.get("motivo", "")) == "sin_helio" and d.has("necesita"):
				txt += tr(" (hacen falta %d y llevas %d)") % [int(d["necesita"]), int(d.get("helio", 0))]
			_avisa(txt)
		"hecho":
			_carga = {}
			if abierto:
				cierra()
	_pinta_ficha()


# Años luz a los que llega el motor con el Helio-3 que lleva la nave: el
# alcance de siempre mas lo que pagan sus unidades, hasta el tope.
func alcance_helio() -> float:
	if _datos.is_empty():
		return 0.0
	var base := float(_datos.get("rango", 0.0))
	var por_al := float(_datos.get("helioPorAl", 0.0))
	if por_al <= 0.0:
		return base
	return minf(float(_datos.get("rangoHelio", base)), base + float(_datos.get("helio", 0)) / por_al)


# Unidades de Helio-3 que pide un salto de `d` años luz (como helioPara en salto.js).
func helio_para(d: float) -> int:
	var base := float(_datos.get("rango", 0.0))
	if d <= base + 1e-9:
		return 0
	return int(ceil((d - base) * float(_datos.get("helioPorAl", 0.0)) - 1e-9))


func _avisa(t: String) -> void:
	_aviso.text = t
	_aviso_t = 6.0


func _estrella(id: String) -> Dictionary:
	if _datos.is_empty() or id == "":
		return {}
	for e in _datos["estrellas"]:
		if str(e["id"]) == id:
			return e
	return {}


# El nombre sin el rotulo de seguridad: los del nucleo vienen como
# "Jita (Seguridad 1.0 - Sector Central)", y en el mapa eso tapaba a los de al lado.
func nombre_corto(e: Dictionary) -> String:
	var n := str(e.get("nombre", e.get("id", "")))
	var i := n.find(" (")
	return n.substr(0, i) if i > 0 else n


func _nombre_de(id: String) -> String:
	var e := _estrella(id)
	return str(e.get("nombre", id)) if not e.is_empty() else id


func _elige_cerca(px: Vector2) -> void:
	if _datos.is_empty():
		return
	var mitad := _dibujo.size * 0.5
	var mejor := ""
	var dmin := 14.0
	for e in _datos["estrellas"]:
		var p: Vector2 = mitad + (Vector2(float(e["x"]), float(e["y"])) - _dibujo.centro) * _dibujo.escala * Vector2(1, -1)
		var dd: float = p.distance_to(px)
		if dd < dmin:
			dmin = dd
			mejor = str(e["id"])
	_elegida = mejor
	_pinta_ficha()
	_dibujo.queue_redraw()


func _pinta_ficha() -> void:
	if _ficha == null:
		return
	var cargando := not _carga.is_empty()
	var e := _estrella(_elegida)
	if e.is_empty():
		_ficha.text = "Elige una estrella en el mapa."
	else:
		var seg := float(e["seguridad"])
		var nivel := "alta" if seg >= 0.5 else ("baja" if seg > 0.0 else "sin ley")
		_ficha.text = tr("%s\n\nSeguridad %.1f (%s)\nDistancia %.2f años luz\nEstrella %s%s%s%s%s") % [
			nombre_corto(e), seg, nivel, float(e["distancia"]), str(e["tipo"]),
			"\nSistema del núcleo" if bool(e["nucleo"]) else "",
			"\nYa visitado" if bool(e.get("conocido", false)) else "\nSin explorar",
			"\nGigante gaseoso: refinerías y Helio-3" if bool(e.get("gas", false)) else "",
			(tr("\nSalto largo: %d de Helio-3 (llevas %d)") % [helio_para(float(e["distancia"])), int(_datos.get("helio", 0))])
				if helio_para(float(e["distancia"])) > 0 else ""]
	if cargando:
		var q := maxf(0.0, (float(_carga["hasta"]) - Time.get_ticks_msec()) / 1000.0)
		var dc := _estrella(str(_carga["destino"]))
		_ficha.text += tr("\n\nRUMBO FIJADO a %s.\n%s\nApunta el morro a la estrella marcada en el cielo, acelera hacia ella y tira de la palanca [K].") % [
			nombre_corto(dc) if not dc.is_empty() else str(_carga["destino"]),
			(tr("Motor cargando: %.1f s") % q) if q > 0.0 else "Motor de salto listo."]
		_boton.text = "Cancelar el salto"
		_boton.disabled = false
	else:
		var en_rango := not e.is_empty() and float(e["distancia"]) <= maxf(float(_datos.get("rango", 0.0)), alcance_helio()) + 1e-6
		var aqui := not e.is_empty() and str(e["id"]) == str(_datos.get("centro", ""))
		_boton.text = "Estás aquí" if aqui else ("Fijar rumbo" if en_rango or e.is_empty() else "Fuera de alcance")
		_boton.disabled = e.is_empty() or aqui or not en_rango


func _al_boton() -> void:
	if not _carga.is_empty():
		NetworkManager.send_salto_cancela()
	elif _elegida != "":
		NetworkManager.send_salto(_elegida)
