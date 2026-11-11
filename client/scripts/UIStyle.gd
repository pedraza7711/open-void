class_name UIStyle

# ============================================================
#  TEMA VISUAL DEL HUD
#
#  Un unico lugar para el look del interfaz: paneles oscuros
#  translucidos con borde cian, botones con acento, colores de
#  texto y barras de estado. Antes cada panel usaba el gris por
#  defecto de Godot y el HUD parecia un formulario de manager,
#  no la consola de una nave.
#
#  Se aplica como Theme en la raiz del HUD (MainManager), y por
#  herencia de arbol llegan tambien el radar, el mercado de
#  ciudad y la pantalla de muerte, que hasta entonces iban cada
#  uno por libre.
# ============================================================

const COL_PANEL_BG := Color(0.020, 0.055, 0.095, 0.84)
const COL_PANEL_BG_SOLID := Color(0.030, 0.075, 0.125, 0.95)
const COL_BORDER := Color(0.14, 0.46, 0.62, 0.55)
const COL_BORDER_BRIGHT := Color(0.28, 0.78, 0.92, 0.90)

const COL_CYAN := Color(0.42, 0.90, 1.00)
const COL_AMBER := Color(1.00, 0.76, 0.25)
const COL_GREEN := Color(0.42, 0.95, 0.55)
const COL_RED := Color(1.00, 0.38, 0.32)

const COL_TEXT := Color(0.90, 0.96, 1.00)
const COL_TEXT_DIM := Color(0.58, 0.68, 0.78)
const COL_OUTLINE := Color(0.0, 0.0, 0.0, 0.85)

# Los paneles que se quedan el teclado (mochila, mapa, probador...) se
# apuntan a este grupo con modal(): mientras alguno se vea, las letras no
# llegan a los mandos de vuelo ni el HUD de combate se pinta encima.
const GRUPO_MODAL := "panel_modal"


static func modal(nodo: Node) -> void:
	nodo.add_to_group(GRUPO_MODAL)


# Con el login delante, los botones de la esquina (Ayuda, Salir) sobran:
# el propio panel tiene los suyos.
static func login_delante(arbol: SceneTree) -> bool:
	var l := arbol.get_first_node_in_group("login") if arbol else null
	return l != null and (l as CanvasItem).is_visible_in_tree()


static func hay_modal(arbol: SceneTree) -> bool:
	if arbol == null:
		return false
	for n in arbol.get_nodes_in_group(GRUPO_MODAL):
		if n is CanvasLayer:
			if (n as CanvasLayer).visible:
				return true
		elif n is CanvasItem and (n as CanvasItem).is_visible_in_tree():
			return true
	return false


static func panel(bg: Color, border: Color, radius: int = 8) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(radius)
	# Esquinas en chaflan, no redondeadas: consola de nave, no formulario.
	sb.corner_detail = 1
	sb.shadow_color = Color(0.0, 0.0, 0.0, 0.45)
	sb.shadow_size = 8
	return sb


static func button_box(bg: Color, border: Color, radius: int = 6) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(mini(radius, 5))
	sb.corner_detail = 1
	sb.content_margin_left = 10.0
	sb.content_margin_right = 10.0
	sb.content_margin_top = 5.0
	sb.content_margin_bottom = 5.0
	return sb


static func bar_track() -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.015, 0.045, 0.075, 0.92)
	sb.border_color = Color(0.16, 0.22, 0.28, 0.70)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(4)
	return sb


static func bar_fill(color: Color) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = color
	sb.set_corner_radius_all(4)
	return sb


# Una raya de 1 px. Antes era una caja con margenes de 4 px que se pintaba
# entera: una barra de 8 px que parecia una barra de progreso vacia.
static func separator_line(vertical := false) -> StyleBoxLine:
	var sb := StyleBoxLine.new()
	sb.color = Color(0.20, 0.52, 0.66, 0.45)
	sb.thickness = 1
	sb.vertical = vertical
	return sb


# La casilla dibujada aqui: el icono de Godot es gris oscuro sobre fondo
# oscuro y, sin estilo propio, la casilla heredaba la caja del boton y
# parecia un campo de texto vacio.
static func icono_casilla(marcada: bool, tam: int = 18) -> ImageTexture:
	var img := Image.create(tam, tam, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var borde := COL_CYAN if marcada else Color(0.40, 0.66, 0.80)
	var fondo := Color(0.02, 0.06, 0.10, 0.95)
	for y in tam:
		for x in tam:
			var en_borde := x < 2 or y < 2 or x >= tam - 2 or y >= tam - 2
			img.set_pixel(x, y, borde if en_borde else fondo)
	if marcada:
		for y in range(5, tam - 5):
			for x in range(5, tam - 5):
				img.set_pixel(x, y, COL_CYAN)
	return ImageTexture.create_from_image(img)


# Las fuentes del juego (assets/fuentes, licencia OFL): Exo 2 en la
# interfaz y Rajdhani, condensada, en las pantallas de cabina y speeder.
# Antes las pantallas pedian Bahnschrift al sistema: fuera de Windows
# cambiaban de letra.
const FUENTE := preload("res://assets/fuentes/Exo2_normal.tres")
const FUENTE_NEGRITA := preload("res://assets/fuentes/Exo2_negrita.tres")
const FUENTE_TITULO := preload("res://assets/fuentes/Exo2_titulo.tres")
# Rajdhani es mas fina que la Bahnschrift: en las pantallas va un peso
# por encima (Bold de normal, Bold reforzada de negrita) para leerse igual.
const FUENTE_PANTALLA := preload("res://assets/fuentes/Rajdhani-Bold.ttf")
const FUENTE_PANTALLA_NEGRITA := preload("res://assets/fuentes/Rajdhani_negrita.tres")


# ------------------------------------------------------------
#  CABECERA DE LOS PANELES
#
#  Una banda con icono y titulo, igual en todos: antes cada panel ponia su
#  titulo a su manera (con emoji, sin margen, de un tamaño u otro). Los
#  iconos son SVG propios de trazo blanco (assets/iconos_ui), tenidos aqui.
# ------------------------------------------------------------

static func icono(nombre: String, tam: float = 22.0, col: Color = COL_CYAN) -> TextureRect:
	var r := TextureRect.new()
	var ruta := "res://assets/iconos_ui/%s.svg" % nombre
	if ResourceLoader.exists(ruta):
		r.texture = load(ruta)
	r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	r.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	r.custom_minimum_size = Vector2(tam, tam)
	r.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	r.modulate = col
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return r


static func estilo_cabecera() -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.050, 0.140, 0.205, 0.95)
	sb.border_color = COL_BORDER_BRIGHT
	sb.border_width_bottom = 2
	sb.border_width_left = 4
	sb.corner_radius_top_left = 8
	sb.corner_detail = 1
	sb.content_margin_left = 12.0
	sb.content_margin_right = 10.0
	sb.content_margin_top = 7.0
	sb.content_margin_bottom = 7.0
	return sb


## Da al rotulo el aspecto de titulo de panel (mayusculas, Exo 2 espaciada).
static func pon_titulo(l: Label, tam: int = 18) -> void:
	l.uppercase = true
	l.add_theme_font_override("font", FUENTE_TITULO)
	l.add_theme_font_size_override("font_size", tam)
	l.add_theme_color_override("font_color", COL_CYAN)
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER


## La cabecera entera: banda, icono y el rotulo que pase el panel (que lo
## sigue guardando para cambiarle el texto).
static func cabecera(l: Label, nombre_icono: String = "") -> PanelContainer:
	var banda := PanelContainer.new()
	banda.add_theme_stylebox_override("panel", estilo_cabecera())
	var fila := HBoxContainer.new()
	fila.add_theme_constant_override("separation", 10)
	banda.add_child(fila)
	if nombre_icono != "":
		fila.add_child(icono(nombre_icono))
	pon_titulo(l)
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	fila.add_child(l)
	return banda


# ------------------------------------------------------------
#  APERTURA
#
#  Al abrirse, el panel entra en 0,14 s (de transparente y un 3 % mas
#  pequeño a su sitio) y suena el aviso de la interfaz (SonidosUI.gd).
#  Antes aparecia de golpe.
# ------------------------------------------------------------

const DURA_APERTURA := 0.14
const SONIDOS := preload("res://scripts/SonidosUI.gd")


static func aparece(nodo: Node) -> void:
	if nodo == null or not nodo.is_inside_tree():
		return
	var c: Control = null
	if nodo is Control:
		c = nodo
	else:
		for h in nodo.get_children():
			if h is Control and (h as Control).visible:
				c = h
				break
	if c == null:
		return
	SONIDOS.abre()
	if c.has_meta("tween_apertura"):
		var viejo = c.get_meta("tween_apertura")
		if viejo is Tween and (viejo as Tween).is_valid():
			(viejo as Tween).kill()
	c.pivot_offset = c.size * 0.5
	c.modulate.a = 0.0
	c.scale = Vector2(0.97, 0.97)
	var tw := c.create_tween().set_parallel(true).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_property(c, "modulate:a", 1.0, DURA_APERTURA)
	tw.tween_property(c, "scale", Vector2.ONE, DURA_APERTURA)
	c.set_meta("tween_apertura", tw)


static func build_theme() -> Theme:
	var t := Theme.new()
	t.default_font = FUENTE
	t.default_font_size = 14
	t.set_font("bold_font", "RichTextLabel", FUENTE_NEGRITA)

	# --- Paneles ---
	var panel_sb := panel(COL_PANEL_BG, COL_BORDER)
	t.set_stylebox("panel", "PanelContainer", panel_sb)
	t.set_stylebox("panel", "Panel", panel(COL_PANEL_BG_SOLID, COL_BORDER))

	# --- Etiquetas ---
	t.set_color("font_color", "Label", COL_TEXT)

	# --- Botones ---
	t.set_stylebox("normal", "Button",
		button_box(Color(0.055, 0.135, 0.195, 0.88), Color(0.16, 0.50, 0.65, 0.72)))
	t.set_stylebox("hover", "Button",
		button_box(Color(0.095, 0.215, 0.300, 0.95), COL_BORDER_BRIGHT))
	t.set_stylebox("pressed", "Button",
		button_box(Color(0.035, 0.155, 0.235, 1.00), COL_CYAN))
	t.set_stylebox("disabled", "Button",
		button_box(Color(0.030, 0.040, 0.050, 0.55), Color(0.20, 0.22, 0.25, 0.35)))
	t.set_stylebox("focus", "Button", StyleBoxEmpty.new())
	t.set_color("font_color", "Button", COL_TEXT)
	t.set_color("font_hover_color", "Button", Color.WHITE)
	t.set_color("font_pressed_color", "Button", COL_CYAN)
	t.set_color("font_focus_color", "Button", COL_TEXT)
	# Apagado de verdad: antes casi no se distinguia de uno que se puede pulsar.
	t.set_color("font_disabled_color", "Button", Color(0.42, 0.46, 0.50, 0.70))

	# --- Casillas e interruptores: sin la caja del boton ---
	for tipo in ["CheckBox", "CheckButton"]:
		for estado in ["normal", "hover", "pressed", "hover_pressed", "disabled", "focus"]:
			var vacio := StyleBoxEmpty.new()
			vacio.content_margin_left = 2.0
			vacio.content_margin_top = 2.0
			vacio.content_margin_bottom = 2.0
			t.set_stylebox(estado, tipo, vacio)
		t.set_color("font_color", tipo, COL_TEXT)
		t.set_color("font_hover_color", tipo, Color.WHITE)
		t.set_color("font_pressed_color", tipo, COL_TEXT)
		t.set_color("font_hover_pressed_color", tipo, Color.WHITE)
		t.set_color("font_focus_color", tipo, COL_TEXT)
	var si := icono_casilla(true)
	var no := icono_casilla(false)
	t.set_icon("checked", "CheckBox", si)
	t.set_icon("unchecked", "CheckBox", no)
	t.set_icon("checked_disabled", "CheckBox", si)
	t.set_icon("unchecked_disabled", "CheckBox", no)

	# --- Campos de texto: con aire a la izquierda y el foco en cian ---
	var campo := button_box(Color(0.010, 0.030, 0.050, 0.95), Color(0.16, 0.42, 0.55, 0.70), 5)
	campo.content_margin_left = 10.0
	campo.content_margin_top = 6.0
	campo.content_margin_bottom = 6.0
	t.set_stylebox("normal", "LineEdit", campo)
	var campo_foco := campo.duplicate() as StyleBoxFlat
	campo_foco.border_color = COL_CYAN
	t.set_stylebox("focus", "LineEdit", campo_foco)
	t.set_stylebox("read_only", "LineEdit", campo)
	t.set_color("font_color", "LineEdit", COL_TEXT)
	t.set_color("font_placeholder_color", "LineEdit", Color(COL_TEXT_DIM, 0.75))
	t.set_color("caret_color", "LineEdit", COL_CYAN)

	# --- Barras de progreso ---
	t.set_stylebox("background", "ProgressBar", bar_track())
	t.set_stylebox("fill", "ProgressBar", bar_fill(COL_CYAN))
	t.set_color("font_color", "ProgressBar", COL_TEXT)

	# --- Separadores ---
	t.set_stylebox("separator", "HSeparator", separator_line())
	t.set_stylebox("separator", "VSeparator", separator_line(true))
	t.set_constant("separation", "HSeparator", 10)
	t.set_constant("separation", "VSeparator", 10)

	# --- Scroll: sin marco propio, el del panel basta ---
	t.set_stylebox("panel", "ScrollContainer", StyleBoxEmpty.new())

	return t