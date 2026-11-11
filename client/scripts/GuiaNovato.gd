extends Node

# ============================================================
#  GUIA DEL PILOTO NUEVO
#
#  Lo que se ve de server/novato.js:
#
#  - EL PRIMER DIA: un recuadro a la derecha con el paso en el que va
#    (siete: mandos, despegar, escanear, minar, refinar, vender, casa), que
#    se da por hecho en cuanto pasa. Se puede plegar, ocultar o saltar; la
#    IA de a bordo va diciendo cada paso con su voz (eso lo manda el
#    servidor por s_ia).
#  - AVISOS de la primera vez (bodega llena, el mar, un plano...), HITOS
#    ganados y GRACIAS recibidas: un recuadro arriba, en cola, que se va
#    solo o con ✕.
#  - El RUMBO de «Buscar el más cercano» (wiki de la ayuda): pone la ruta
#    del casco en el sitio que dice el servidor.
#
#  Los dos pasos que solo sabe el cliente (sentarse y escanear) los manda
#  MainManager con `paso_cliente`.
# ============================================================

const UIStyle = preload("res://scripts/UIStyle.gd")

const AMBAR := "#ffc240"
const DURACION_AVISO := 16.0
const DURACION_HITO := 7.0
const CONFIRMA_S := 4.0

## Lo pone MainManager.
var main = null

var estado: Dictionary = {}
var _plegada := false
var _armado_saltar := 0.0

var _capa: CanvasLayer
var _guia: PanelContainer
var _cabecera: Label
var _titulo: Label
var _texto: RichTextLabel
var _pie: Label
var _puntos: Label
var _btn_plegar: Button
var _btn_saltar: Button
var _cuerpo: VBoxContainer
var _chip: Button

var _aviso: PanelContainer
var _aviso_titulo: Label
var _aviso_texto: RichTextLabel
var _cola: Array = []          # {titulo, texto, color, s}
var _aviso_queda := 0.0
var _en_pantalla: Dictionary = {}  # el aviso que se ve ahora (para devolverlo a la cola si otro pasa delante)


func _ready() -> void:
	name = "GuiaNovato"
	add_to_group("guia_novato")
	process_mode = Node.PROCESS_MODE_ALWAYS
	_monta()
	NetworkManager.novato.connect(_al_recibir)


# ------------------------------------------------------------ interfaz

func _monta() -> void:
	_capa = CanvasLayer.new()
	_capa.layer = 7
	add_child(_capa)

	# La guia: a la derecha, debajo de la vision general.
	_guia = PanelContainer.new()
	_guia.anchor_left = 1.0
	_guia.anchor_right = 1.0
	_guia.offset_left = -380
	_guia.offset_right = -16
	_guia.offset_top = 360
	_guia.offset_bottom = 360
	_guia.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_guia.add_theme_stylebox_override("panel", UIStyle.panel(Color(0.02, 0.07, 0.11, 0.9), UIStyle.COL_BORDER_BRIGHT, 8))
	_capa.add_child(_guia)
	var m := MarginContainer.new()
	for lado in ["left", "right", "top", "bottom"]:
		m.add_theme_constant_override("margin_" + lado, 10)
	_guia.add_child(m)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 6)
	m.add_child(col)

	var fila := HBoxContainer.new()
	col.add_child(fila)
	_cabecera = Label.new()
	_cabecera.add_theme_color_override("font_color", UIStyle.COL_CYAN)
	_cabecera.add_theme_font_size_override("font_size", 13)
	_cabecera.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	fila.add_child(_cabecera)
	_btn_plegar = _boton_pequeno("–", "Plegar / desplegar la guía")
	_btn_plegar.pressed.connect(func():
		_plegada = not _plegada
		_pinta())
	fila.add_child(_btn_plegar)
	var b_ocultar := _boton_pequeno("✕", "Ocultar la guía (vuelve con el botón 🧭 o desde la ayuda F12)")
	b_ocultar.pressed.connect(func(): NetworkManager.send_json({"type": "c_novato_guia", "accion": "ocultar"}))
	fila.add_child(b_ocultar)

	_cuerpo = VBoxContainer.new()
	_cuerpo.add_theme_constant_override("separation", 6)
	col.add_child(_cuerpo)
	_titulo = Label.new()
	_titulo.add_theme_color_override("font_color", UIStyle.COL_AMBER)
	_titulo.add_theme_font_size_override("font_size", 18)
	_titulo.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	# Ancho fijo: con autowrap y sin minimo, el panel se encoge y se estira hacia abajo.
	_titulo.custom_minimum_size.x = 340
	_cuerpo.add_child(_titulo)
	_texto = RichTextLabel.new()
	_texto.bbcode_enabled = true
	_texto.fit_content = true
	_texto.scroll_active = false
	_texto.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_texto.add_theme_font_size_override("normal_font_size", 14)
	_texto.add_theme_color_override("default_color", UIStyle.COL_TEXT)
	_texto.custom_minimum_size.x = 340
	_cuerpo.add_child(_texto)
	_puntos = Label.new()
	_puntos.add_theme_font_size_override("font_size", 14)
	_puntos.add_theme_color_override("font_color", UIStyle.COL_GREEN)
	_cuerpo.add_child(_puntos)
	var fila2 := HBoxContainer.new()
	_cuerpo.add_child(fila2)
	_pie = Label.new()
	_pie.add_theme_font_size_override("font_size", 12)
	_pie.add_theme_color_override("font_color", UIStyle.COL_TEXT_DIM)
	_pie.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_pie.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	fila2.add_child(_pie)
	_btn_saltar = _boton_pequeno("Saltar guía", "Dejar la guía del primer día (se puede retomar desde la ayuda F12)")
	_btn_saltar.pressed.connect(_al_saltar)
	fila2.add_child(_btn_saltar)

	# Oculta: un boton pequeño para recuperarla.
	_chip = Button.new()
	_chip.text = "🧭 Guía"
	_chip.tooltip_text = "Volver a enseñar la guía del primer día"
	_chip.focus_mode = Control.FOCUS_NONE
	_chip.anchor_left = 1.0
	_chip.anchor_right = 1.0
	_chip.offset_left = -112
	_chip.offset_right = -16
	_chip.offset_top = 360
	_chip.offset_bottom = 392
	_chip.pressed.connect(func(): NetworkManager.send_json({"type": "c_novato_guia", "accion": "mostrar"}))
	_capa.add_child(_chip)

	# Avisos, hitos y gracias: arriba, en el centro, debajo de la linea de estado.
	_aviso = PanelContainer.new()
	_aviso.anchor_left = 0.5
	_aviso.anchor_right = 0.5
	_aviso.offset_left = -300
	_aviso.offset_right = 300
	# Debajo del titular de las noticias (Noticias.gd, hasta y=105).
	_aviso.offset_top = 116
	_aviso.offset_bottom = 116
	_aviso.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_aviso.add_theme_stylebox_override("panel", UIStyle.panel(Color(0.02, 0.08, 0.12, 0.93), UIStyle.COL_AMBER, 8))
	_capa.add_child(_aviso)
	var ma := MarginContainer.new()
	for lado in ["left", "right", "top", "bottom"]:
		ma.add_theme_constant_override("margin_" + lado, 12)
	_aviso.add_child(ma)
	var ca := VBoxContainer.new()
	ca.add_theme_constant_override("separation", 4)
	ma.add_child(ca)
	var fa := HBoxContainer.new()
	ca.add_child(fa)
	_aviso_titulo = Label.new()
	_aviso_titulo.add_theme_font_size_override("font_size", 17)
	_aviso_titulo.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_aviso_titulo.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_aviso_titulo.custom_minimum_size.x = 540
	fa.add_child(_aviso_titulo)
	var cerrar := _boton_pequeno("✕", "Cerrar")
	cerrar.pressed.connect(func(): _aviso_queda = 0.0)
	fa.add_child(cerrar)
	_aviso_texto = RichTextLabel.new()
	_aviso_texto.bbcode_enabled = true
	_aviso_texto.fit_content = true
	_aviso_texto.scroll_active = false
	_aviso_texto.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_aviso_texto.add_theme_font_size_override("normal_font_size", 14)
	_aviso_texto.add_theme_color_override("default_color", UIStyle.COL_TEXT)
	_aviso_texto.custom_minimum_size.x = 576
	ca.add_child(_aviso_texto)
	_aviso.visible = false
	_pinta()


func _boton_pequeno(texto: String, ayuda: String) -> Button:
	var b := Button.new()
	b.text = texto
	b.tooltip_text = ayuda
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_size_override("font_size", 12)
	return b


## {T} -> la tecla resaltada, como en la ayuda.
static func teclas(s: String) -> String:
	var r := RegEx.new()
	r.compile("\\{([^}]+)\\}")
	return r.sub(s.replace("[", "[lb]"), Idioma.t("[bgcolor=#123247][color=%s][b] $1 [/b][/color][/bgcolor]") % AMBAR, true)


func _pinta() -> void:
	var g := str(estado.get("guia", ""))
	var pasos: Array = estado.get("pasos", [])
	_guia.visible = g == "activa" and not pasos.is_empty()
	_chip.visible = g == "oculta"
	if not _guia.visible:
		return
	var actual := str(estado.get("paso", ""))
	var n := 0
	var hechos := 0
	var paso: Dictionary = {}
	for i in pasos.size():
		if bool(pasos[i].get("hecho", false)):
			hechos += 1
		if str(pasos[i].get("id", "")) == actual:
			paso = pasos[i]
			n = i + 1
	_cabecera.text = tr("🧭 PRIMER DÍA · paso %d de %d") % [maxi(n, hechos), pasos.size()]
	_btn_plegar.text = "+" if _plegada else "–"
	_cuerpo.visible = not _plegada
	_titulo.text = str(paso.get("titulo", ""))
	_texto.text = teclas(str(paso.get("texto", "")))
	var puntos := ""
	for p in pasos:
		puntos += "● " if bool(p.get("hecho", false)) else ("◉ " if str(p.get("id", "")) == actual else "○ ")
	_puntos.text = puntos.strip_edges()
	_pie.text = tr("Al terminar: %s cr · Hitos y premios en la ayuda (F12)") % _miles(int(estado.get("premioFinal", 0)))
	_btn_saltar.text = "¿Seguro? Pulsa otra vez" if _armado_saltar > 0.0 else "Saltar guía"
	# Que el panel se ajuste al texto (al plegar, o con un paso mas corto). El
	# RichTextLabel mide su alto un fotograma despues: se repite entonces.
	_guia.reset_size()
	_guia.reset_size.call_deferred()


func _al_saltar() -> void:
	if _armado_saltar > 0.0:
		_armado_saltar = 0.0
		NetworkManager.send_json({"type": "c_novato_guia", "accion": "saltar"})
	else:
		_armado_saltar = CONFIRMA_S
	_pinta()


static func _miles(n: int) -> String:
	var s := str(absi(n))
	var out := ""
	while s.length() > 3:
		out = "." + s.substr(s.length() - 3) + out
		s = s.substr(0, s.length() - 3)
	return ("-" if n < 0 else "") + s + out


# ------------------------------------------------------------ lo que llega

func _al_recibir(d: Dictionary) -> void:
	var tipo := str(d.get("type", ""))
	if d.get("estado") is Dictionary:
		estado = d["estado"]
		_pinta()
		# Si ya estaba sentado cuando llego la guia, el primer paso esta hecho.
		if str(estado.get("paso", "")) == "mandos" and main and main.has_method("a_los_mandos") and main.a_los_mandos():
			paso_cliente("mandos")
	if tipo == "s_novato":
		if d.get("aviso") is Dictionary:
			var a: Dictionary = d["aviso"]
			encola("💡 " + str(a.get("titulo", "")), str(a.get("texto", "")), UIStyle.COL_AMBER, DURACION_AVISO)
		if d.get("hito") is Dictionary:
			var h: Dictionary = d["hito"]
			var t := tr("🏅 Hito: %s · +%s cr") % [str(h.get("nombre", "")), _miles(int(h.get("premio", 0)))]
			encola(t, "Mira todos tus hitos en la ayuda ({F12} → 🏅 Tus hitos).", UIStyle.COL_GREEN, DURACION_HITO)
			if main and main.has_method("anota"):
				main.anota(t, UIStyle.COL_GREEN)
		if d.get("guiaHecha") is Dictionary:
			encola(tr("🎉 ¡Primer día completado! +%s cr") % _miles(int(d["guiaHecha"].get("premio", 0))),
				"Ya sabes lo básico. En la ayuda ({F12}) tienes la wiki de materiales y una lista de hitos con premio para seguir.",
				UIStyle.COL_GREEN, DURACION_AVISO)
		if d.get("agradecido") is Dictionary:
			var g: Dictionary = d["agradecido"]
			encola(tr("🧭 %s te da las gracias · +%s cr") % [str(g.get("de", "")), _miles(int(g.get("premio", 0)))],
				tr("Por ayudar a pilotos nuevos llevas la marca 🧭 en el chat. Gracias recibidas: %d.") % int(g.get("ayudas", 1)),
				UIStyle.COL_CYAN, DURACION_AVISO)
	elif tipo == "s_novato_busca":
		_al_buscar(d)
	elif tipo == "s_novato_gracias":
		if bool(d.get("ok", false)):
			encola(tr("🧭 Gracias enviadas a ") + str(d.get("nombre", "")),
				tr("Le llegan %s cr de tu parte (los pone el juego, no tú).") % _miles(int(d.get("premio", 0))), UIStyle.COL_CYAN, DURACION_HITO, true)
		else:
			encola("No se pudo dar las gracias", str(d.get("motivo", "")), UIStyle.COL_RED, DURACION_HITO, true)


## Respuesta de «Buscar el más cercano»: rumbo en el casco, o por qué no.
func _al_buscar(d: Dictionary) -> void:
	var mat := str(d.get("material", ""))
	if bool(d.get("ok", false)):
		var pos := Vector3(float(d.get("x", 0)), float(d.get("y", 0)), float(d.get("z", 0)))
		var nombre := str(d.get("nombre", mat))
		if main and main.has_method("fija_ruta"):
			main.fija_ruta("material:" + mat, nombre, pos)
		var km := float(d.get("dist", 0)) / 1000.0
		var lejos := (tr("a %.1f km") % km).replace(".", ",") if km >= 1.0 else tr("a %d m") % int(d.get("dist", 0))
		encola(tr("🧭 Rumbo a %s · %s") % [nombre, lejos],
			tr("El casco te señala el sitio (como un destino). ") + str(d.get("como", "")), UIStyle.COL_CYAN, DURACION_AVISO, true)
	else:
		encola("🔎 " + mat + tr(": nada cerca"), str(d.get("motivo", "")), UIStyle.COL_AMBER, DURACION_AVISO, true)


## Un recuadro arriba, detras de los que ya esperan. `ya`: es la respuesta a
## algo que acaba de pedir el piloto (buscar, dar las gracias): sale al momento
## y lo que se estaba viendo vuelve a la cola, justo detras.
func encola(titulo: String, texto: String, color: Color, segundos: float, ya: bool = false) -> void:
	var a := {"titulo": titulo, "texto": texto, "color": color, "s": segundos}
	if not ya:
		_cola.append(a)
		return
	if _aviso.visible and _aviso_queda > 0.6 and not _en_pantalla.is_empty():
		var resto := _en_pantalla.duplicate()
		resto["s"] = maxf(_aviso_queda, 4.0)
		_cola.push_front(resto)
	_cola.push_front(a)
	_aviso_queda = 0.0
	_aviso.visible = false


## Lo que hace el cliente y el servidor no ve: sentarse a los mandos y escanear.
func paso_cliente(id: String) -> void:
	if str(estado.get("guia", "")) == "":
		return
	for p in estado.get("pasos", []):
		if str(p.get("id", "")) == id and not bool(p.get("hecho", false)):
			NetworkManager.send_json({"type": "c_novato_paso", "id": id})
			return


func _process(delta: float) -> void:
	if _armado_saltar > 0.0:
		_armado_saltar -= delta
		if _armado_saltar <= 0.0:
			_pinta()
	if _aviso_queda > 0.0:
		_aviso_queda -= delta
		_aviso.modulate.a = clampf(_aviso_queda / 0.6, 0.0, 1.0)
		if _aviso_queda <= 0.0:
			_aviso.visible = false
		return
	if _cola.is_empty():
		return
	var a: Dictionary = _cola.pop_front()
	_en_pantalla = a
	_aviso_titulo.text = str(a["titulo"])
	_aviso_titulo.add_theme_color_override("font_color", a["color"])
	_aviso.add_theme_stylebox_override("panel", UIStyle.panel(Color(0.02, 0.08, 0.12, 0.93), a["color"], 8))
	_aviso_texto.text = teclas(str(a["texto"]))
	_aviso_texto.visible = str(a["texto"]) != ""
	_aviso.modulate.a = 1.0
	_aviso.visible = true
	_aviso.reset_size()
	_aviso.reset_size.call_deferred()
	_aviso_queda = float(a["s"])
