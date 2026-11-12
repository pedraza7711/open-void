extends CanvasLayer

# ============================================================
#  AYUDA PARA NUEVOS JUGADORES  [F12]
#
#  Una guia de todo lo que se puede hacer en el juego: para que sirve
#  cada cosa y con que teclas se hace. Se abre con F12, con el boton
#  "❓ Ayuda" de la esquina (sale con el cursor suelto, como el de
#  Salir) o desde la pantalla de inicio de sesion.
#
#  Mientras esta abierta se come el teclado: leyendo no se debe acelerar
#  la nave ni andar. Al cerrarla el raton vuelve a como estaba.
#
#  EL TEXTO VIVE AQUI ABAJO, en SECCIONES. Si cambia una tecla o sale una
#  mecanica nueva, es aqui donde hay que contarlo.
# ============================================================

const UIStyle = preload("res://scripts/UIStyle.gd")
# La wiki de materiales (tema «📚 Wiki de materiales»): sus fichas y el buscador.
const Wiki = preload("res://scripts/AyudaMateriales.gd")
# El texto de ese tema en SECCIONES: en vez de texto fijo, la wiki con buscador.
const WIKI := "@WIKI"
# Y el de los hitos y la guia del piloto nuevo (server/novato.js).
const HITOS := "@HITOS"
# El tema que se abre con F12 segun donde este el piloto (MainManager.contexto_ayuda).
# Solo cuando cambia de sitio: si vuelve a abrir en el mismo, sigue donde lo dejo.
const TEMA_DE_SITIO := {
	"estacion": "Estaciones abandonadas", "base": "Bases del desierto", "speeder": "Speeder S-03",
	"ciudad_pie": "Ciudad a pie: subte y tiendas", "nave": "Refinería y cajas", "ciudad": "Ciudades y aterrizaje",
	"a_pie": "A pie", "cueva": "Fauna y cuevas", "cantina": "Carreras y cantina", "gaseoso": "Gigantes gaseosos", "mar": "Mar: pesca, nado y salvamento", "planeta": "Planetas y combustible",
}

const CIAN := "#6ee6ff"
const AMBAR := "#ffc240"
const VERDE := "#6bf28c"
const GRIS := "#94adc7"

var _boton: Button
var _fondo: Control
var _marco: PanelContainer
var _texto: RichTextLabel
var _indice: VBoxContainer
var _botones_indice: Array[Button] = []
var _actual := 0
var _sitio_previo := ""
var _pista: Label
# Buscador de la wiki: solo se ve en ese tema.
var _barra: HBoxContainer
var _buscador: LineEdit
var _cuenta: Label
var _raton_antes := Input.MOUSE_MODE_VISIBLE


func _ready() -> void:
	layer = 96
	# El taller la busca asi para abrir la wiki («¿Dónde lo consigo?»).
	add_to_group("ayuda_juego")
	process_mode = Node.PROCESS_MODE_ALWAYS
	_monta_boton()
	_monta_ventana()
	_fondo.visible = false
	# Los hitos cambian mientras se juega: si estan a la vista, se repintan.
	Idioma.cambiado.connect(_idioma_cambiado)
	NetworkManager.novato.connect(func(_d):
		if abierta() and _en(HITOS):
			_pinta_hitos())


func abierta() -> bool:
	return _fondo != null and _fondo.visible


func abre(seccion: int = -1) -> void:
	if not abierta():
		_raton_antes = Input.mouse_mode
	if not _fondo.visible:
		_fondo.visible = true
		UIStyle.aparece(_marco)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if seccion < 0:
		seccion = _tema_del_sitio()
	_muestra(seccion if seccion >= 0 else _actual)


## La wiki abierta en la ficha de ese material (el taller la usa: «¿Dónde lo consigo?»).
func abre_wiki(nombre: String) -> void:
	abre(_idx(WIKI))
	_buscador.text = nombre
	_buscador.caret_column = nombre.length()
	_pinta_wiki()


## El tema de donde esta el piloto, si acaba de cambiar de sitio; si no, -1.
## El piloto nuevo con la guia en marcha, en el espacio: «Primeros pasos».
func _tema_del_sitio() -> int:
	var main := get_parent()
	if main == null or not main.has_method("contexto_ayuda"):
		return -1
	var sitio: String = main.contexto_ayuda()
	if sitio == _sitio_previo:
		return -1
	_sitio_previo = sitio
	if sitio == "espacio":
		return 0 if str(NetworkManager.novato_estado.get("guia", "")) == "activa" else -1
	var tema := str(TEMA_DE_SITIO.get(sitio, ""))
	for i in SECCIONES.size():
		if _sin_icono(str(SECCIONES[i][0])) == tema:
			return i
	return -1


## La posicion en SECCIONES de un tema especial (WIKI, HITOS).
func _idx(marca: String) -> int:
	for i in SECCIONES.size():
		if str(SECCIONES[i][1]) == marca:
			return i
	return 0


func cierra() -> void:
	if not abierta():
		return
	_fondo.visible = false
	# Con el buscador enfocado el juego cree que se esta escribiendo y no mueve la nave.
	_buscador.release_focus()
	Input.mouse_mode = _raton_antes


func alterna() -> void:
	if abierta():
		cierra()
	else:
		abre()


func _input(ev: InputEvent) -> void:
	if not (ev is InputEventKey and ev.pressed):
		return
	if ev.keycode == KEY_F12 and not ev.echo:
		alterna()
		get_viewport().set_input_as_handled()
	elif abierta():
		# Escribiendo en el buscador, las teclas son suyas (salvo Esc y F12).
		if _buscador.has_focus() and ev.keycode != KEY_ESCAPE:
			return
		# En la wiki, empezar a escribir ya busca, sin tener que pulsar el campo.
		if _en_wiki() and not ev.echo and ev.unicode >= 32 and not ev.ctrl_pressed and not ev.alt_pressed:
			_buscador.grab_focus()
			_buscador.insert_text_at_caret(char(ev.unicode))
			get_viewport().set_input_as_handled()
			return
		if ev.keycode == KEY_ESCAPE and not ev.echo:
			cierra()
		elif ev.keycode == KEY_DOWN or ev.keycode == KEY_PAGEDOWN:
			_muestra(mini(_actual + 1, SECCIONES.size() - 1))
		elif ev.keycode == KEY_UP or ev.keycode == KEY_PAGEUP:
			_muestra(maxi(_actual - 1, 0))
		# Leyendo no se vuela ni se anda: ninguna tecla sigue hacia el juego.
		get_viewport().set_input_as_handled()


func _process(_delta: float) -> void:
	_boton.visible = Input.mouse_mode != Input.MOUSE_MODE_CAPTURED and not abierta() and not UIStyle.login_delante(get_tree())
	# Algunos modos recapturan el raton por su cuenta (al bajarse, al montar...).
	if abierta() and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


# ------------------------------------------------------------
#  INTERFAZ
# ------------------------------------------------------------

func _monta_boton() -> void:
	# Junto al de Salir (BotonSalir.gd), a su izquierda.
	_boton = Button.new()
	_boton.text = "❓ Ayuda [F12]"
	_boton.tooltip_text = "Todo lo que se puede hacer en el juego y cómo hacerlo"
	_boton.focus_mode = Control.FOCUS_NONE
	_boton.anchor_left = 1.0
	_boton.anchor_right = 1.0
	_boton.anchor_top = 1.0
	_boton.anchor_bottom = 1.0
	_boton.offset_left = -232
	_boton.offset_right = -104
	_boton.offset_top = -44
	_boton.offset_bottom = -12
	_boton.add_theme_stylebox_override("normal", UIStyle.panel(Color(0.04, 0.20, 0.30, 0.88), Color(0.35, 0.85, 1.0, 0.9), 6))
	var sb_h := UIStyle.panel(Color(0.07, 0.32, 0.45, 0.95), Color(0.55, 0.95, 1.0), 6)
	_boton.add_theme_stylebox_override("hover", sb_h)
	_boton.add_theme_stylebox_override("pressed", sb_h)
	_boton.add_theme_color_override("font_color", Color.WHITE)
	_boton.add_theme_font_size_override("font_size", 14)
	_boton.pressed.connect(func(): abre())
	add_child(_boton)


func _monta_ventana() -> void:
	_fondo = ColorRect.new()
	UIStyle.modal(_fondo)
	(_fondo as ColorRect).color = Color(0, 0.01, 0.03, 0.72)
	_fondo.set_anchors_preset(Control.PRESET_FULL_RECT)
	_fondo.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_fondo)

	var marco := PanelContainer.new()
	_marco = marco
	# Mas estrecho: a todo el ancho las lineas median 1270 px y no se leian.
	marco.anchor_left = 0.14
	marco.anchor_right = 0.86
	marco.anchor_top = 0.06
	marco.anchor_bottom = 0.94
	marco.add_theme_stylebox_override("panel", UIStyle.panel(UIStyle.COL_PANEL_BG_SOLID, UIStyle.COL_BORDER_BRIGHT, 10))
	_fondo.add_child(marco)

	var margen := MarginContainer.new()
	for lado in ["left", "right", "top", "bottom"]:
		margen.add_theme_constant_override("margin_" + lado, 16)
	marco.add_child(margen)

	var columna := VBoxContainer.new()
	columna.add_theme_constant_override("separation", 10)
	margen.add_child(columna)

	# Cabecera: titulo y cerrar.
	var banda := PanelContainer.new()
	banda.add_theme_stylebox_override("panel", UIStyle.estilo_cabecera())
	columna.add_child(banda)
	var cabecera := HBoxContainer.new()
	cabecera.add_theme_constant_override("separation", 10)
	banda.add_child(cabecera)
	cabecera.add_child(UIStyle.icono("ayuda"))
	var titulo := Label.new()
	titulo.text = "Guía del piloto"
	UIStyle.pon_titulo(titulo)
	titulo.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cabecera.add_child(titulo)
	_pista = Label.new()
	_pista.text = "↑/↓ cambiar de tema   "
	_pista.add_theme_color_override("font_color", UIStyle.COL_TEXT_DIM)
	_pista.add_theme_font_size_override("font_size", 14)
	cabecera.add_child(_pista)
	var b_wiki := Button.new()
	b_wiki.text = "📚 Materiales"
	b_wiki.tooltip_text = "Wiki de materiales: qué es cada uno, dónde se busca y cómo se saca"
	b_wiki.focus_mode = Control.FOCUS_NONE
	b_wiki.pressed.connect(func(): _muestra(_idx(WIKI)))
	cabecera.add_child(b_wiki)
	var b_hitos := Button.new()
	b_hitos.text = "🏅 Hitos"
	b_hitos.tooltip_text = "Tus hitos con premio, la guía del primer día y tu protección de piloto nuevo"
	b_hitos.focus_mode = Control.FOCUS_NONE
	b_hitos.pressed.connect(func(): _muestra(_idx(HITOS)))
	cabecera.add_child(b_hitos)
	var cerrar := Button.new()
	cerrar.text = "✕  Cerrar [Esc]"
	cerrar.focus_mode = Control.FOCUS_NONE
	cerrar.pressed.connect(cierra)
	cabecera.add_child(cerrar)

	var cuerpo := HBoxContainer.new()
	cuerpo.size_flags_vertical = Control.SIZE_EXPAND_FILL
	cuerpo.add_theme_constant_override("separation", 14)
	columna.add_child(cuerpo)

	# Indice de temas, a la izquierda.
	var scroll_indice := ScrollContainer.new()
	scroll_indice.custom_minimum_size = Vector2(250, 0)
	scroll_indice.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	cuerpo.add_child(scroll_indice)
	_indice = VBoxContainer.new()
	_indice.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_indice.add_theme_constant_override("separation", 2)
	scroll_indice.add_child(_indice)
	for i in SECCIONES.size():
		var b := Button.new()
		b.text = str(SECCIONES[i][0])
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.toggle_mode = true
		b.focus_mode = Control.FOCUS_NONE
		b.add_theme_font_size_override("font_size", 14)
		b.pressed.connect(_muestra.bind(i))
		_indice.add_child(b)
		_botones_indice.append(b)

	# El texto del tema elegido.
	var hoja := PanelContainer.new()
	hoja.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hoja.add_theme_stylebox_override("panel", UIStyle.panel(Color(0.01, 0.03, 0.05, 0.9), UIStyle.COL_BORDER, 8))
	cuerpo.add_child(hoja)
	var margen_hoja := MarginContainer.new()
	for lado in ["left", "right", "top", "bottom"]:
		margen_hoja.add_theme_constant_override("margin_" + lado, 14)
	hoja.add_child(margen_hoja)
	var col_hoja := VBoxContainer.new()
	col_hoja.add_theme_constant_override("separation", 10)
	margen_hoja.add_child(col_hoja)

	# Buscador de la wiki (oculto en los demas temas).
	_barra = HBoxContainer.new()
	_barra.add_theme_constant_override("separation", 10)
	col_hoja.add_child(_barra)
	_buscador = LineEdit.new()
	_buscador.placeholder_text = "🔎 Busca un material, un sitio o para qué lo quieres (ej.: helio, polos, motor, pesca)…"
	_buscador.clear_button_enabled = true
	_buscador.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_buscador.add_theme_font_size_override("font_size", 16)
	_buscador.text_changed.connect(func(_t): _pinta_wiki())
	_barra.add_child(_buscador)
	_cuenta = Label.new()
	_cuenta.add_theme_color_override("font_color", UIStyle.COL_TEXT_DIM)
	_cuenta.add_theme_font_size_override("font_size", 13)
	_barra.add_child(_cuenta)

	_texto = RichTextLabel.new()
	_texto.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_texto.bbcode_enabled = true
	_texto.scroll_active = true
	_texto.selection_enabled = true
	_texto.focus_mode = Control.FOCUS_NONE
	_texto.add_theme_font_size_override("normal_font_size", 16)
	_texto.add_theme_font_size_override("bold_font_size", 16)
	_texto.add_theme_color_override("default_color", UIStyle.COL_TEXT)
	_texto.add_theme_constant_override("line_separation", 4)
	_texto.add_theme_constant_override("table_h_separation", 18)
	_texto.add_theme_constant_override("table_v_separation", 4)
	_texto.meta_clicked.connect(_al_pulsar_enlace)
	col_hoja.add_child(_texto)


func _muestra(i: int) -> void:
	_actual = clampi(i, 0, SECCIONES.size() - 1)
	for j in _botones_indice.size():
		_botones_indice[j].button_pressed = j == _actual
	var wiki := _en_wiki()
	_barra.visible = wiki
	_pista.text = "Escribe para buscar   ↑/↓ cambiar de tema   " if wiki else "↑/↓ cambiar de tema   "
	if wiki:
		_pinta_wiki()
		return
	_buscador.release_focus()
	if _en(HITOS):
		_pinta_hitos()
		return
	_texto.clear()
	_texto.parse_bbcode(_formatea(str(SECCIONES[_actual][1])))
	_texto.scroll_to_line(0)
	if _salto != "":
		_baja_a.call_deferred(_salto)
		_salto = ""


func _en_wiki() -> bool:
	return _en(WIKI)


func _en(marca: String) -> bool:
	return str(SECCIONES[_actual][1]) == marca


# Enlaces dentro del texto (se escriben [[Nombre]], ver ENLACES DE WIKI):
# [url=N] salta al tema N; [url=a:N:Apartado], a ese apartado del tema N;
# [url=w:Nombre] abre esa ficha de la wiki.
func _al_pulsar_enlace(meta) -> void:
	var s := str(meta)
	if s.is_valid_int():
		_muestra(int(s))
	elif s.begins_with("a:"):
		var p := s.substr(2).split(":", true, 1)
		_salto = p[1] if p.size() > 1 else ""
		_muestra(int(p[0]))
	elif s.begins_with("w:"):
		_buscador.text = tr(s.substr(2))
		_buscador.caret_column = _buscador.text.length()
		if _en_wiki():
			_pinta_wiki()
		else:
			_muestra(_idx(WIKI))
	elif s.begins_with("b:"):
		# «Buscar el más cercano»: lo decide el servidor (novato.js) y la guia
		# (GuiaNovato.gd) pone el rumbo. Se cierra para ver el aviso y el casco.
		NetworkManager.send_json({"type": "c_novato_busca", "material": s.substr(2)})
		cierra()
	elif s.begins_with("g:"):
		NetworkManager.send_json({"type": "c_novato_guia", "accion": s.substr(2)})


# ------------------------------------------------------------
#  WIKI DE MATERIALES (las fichas, en AyudaMateriales.gd)
# ------------------------------------------------------------

func _pinta_wiki() -> void:
	var consulta := _buscador.text.strip_edges()
	var partes := PackedStringArray()
	if consulta == "":
		_cuenta.text = tr("%d fichas") % Wiki.FICHAS.size()
		partes.append(tr("[font_size=19][color=%s][b]📚 Wiki de materiales[/b][/color][/font_size]") % CIAN)
		partes.append(tr("Todo lo que se usa para fabricar: qué es, dónde se busca, cómo se saca, quién lo paga mejor y para qué sirve. Escribe arriba o pulsa un nombre.") + "\n")
		for cat in Wiki.CATEGORIAS:
			var nombres := PackedStringArray()
			for f in Wiki.FICHAS:
				if str(f["c"]) == cat:
					nombres.append(_url("w:" + str(f["n"]), tr(str(f["n"]))))
			if not nombres.is_empty():
				partes.append(tr("[color=%s][b]%s[/b][/color]   %s") % [AMBAR, tr(cat), "  ·  ".join(nombres)])
		partes.append("")
		partes.append(_ficha_bbcode(Wiki.ficha("Cómo empezar a fabricar")))
	else:
		var exacta: Dictionary = Wiki.ficha(consulta)
		var lista: Array = Wiki.busca(consulta)
		if not exacta.is_empty():
			# Desde un enlace (o escrito entero): esa ficha, y donde mas se nombra.
			lista.erase(exacta)
			_cuenta.text = ""
			partes.append(_ficha_bbcode(exacta))
			if not lista.is_empty():
				var otros := PackedStringArray()
				for f in lista:
					otros.append(_url("w:" + str(f["n"]), tr(str(f["n"]))))
				partes.append(tr("[color=%s]También sale en:[/color]  %s") % [GRIS, "  ·  ".join(otros)])
		elif lista.is_empty():
			_cuenta.text = tr("sin resultados")
			partes.append(tr("No hay nada con «%s». Prueba con otra palabra: un material (feldespato), un sitio (polos, mar, gaseoso), un uso (motor, botiquín) o una ciudad (astillero).") % _escapa(consulta))
		else:
			_cuenta.text = tr("%d resultado%s") % [lista.size(), "" if lista.size() == 1 else "s"]
			for f in lista:
				partes.append(_ficha_bbcode(f))
	_texto.clear()
	_texto.parse_bbcode("\n".join(partes))
	_texto.scroll_to_line(0)


func _ficha_bbcode(f: Dictionary) -> String:
	if f.is_empty():
		return ""
	# Las materias primas se pueden buscar: rumbo al sitio mas cercano.
	var buscar := ""
	if Wiki.BUSCABLES.has(str(f["n"])):
		buscar = tr("   [bgcolor=#123247][url=b:%s][color=%s] 🧭 Buscar el más cercano [/color][/url][/bgcolor]") % [f["n"], VERDE]
	_propio = str(f["n"])
	var cuerpo := _formatea(str(f["t"]))
	_propio = ""
	var sale := _sale_en(str(f["n"]))
	if sale != "":
		cuerpo += "\n" + sale
	return tr("[font_size=20][color=%s][b]%s[/b][/color][/font_size]   [color=%s]%s[/color]%s\n%s\n[color=%s]────────────────────────────[/color]\n") % [
		CIAN, tr(str(f["n"])), GRIS, tr(str(f["c"])), buscar, cuerpo, GRIS]


# ------------------------------------------------------------
#  TUS HITOS (server/novato.js: la guia, la proteccion y los hitos)
# ------------------------------------------------------------

func _pinta_hitos() -> void:
	var e: Dictionary = NetworkManager.novato_estado
	var partes := PackedStringArray()
	partes.append(tr("[font_size=19][color=%s][b]🏅 Tus hitos[/b][/color][/font_size]") % CIAN)
	if e.is_empty():
		partes.append(tr("Entra con tu piloto para ver tus hitos."))
		_texto.clear()
		_texto.parse_bbcode("\n".join(partes))
		return
	partes.append(tr("Cada primera vez tiene premio. No hay orden ni prisa: son ideas de qué más se puede hacer.") + "\n")
	# La guia del primer dia.
	var g := str(e.get("guia", ""))
	var pasos: Array = e.get("pasos", [])
	var hechos := 0
	for p in pasos:
		if bool(p.get("hecho", false)):
			hechos += 1
	if g == "hecha":
		partes.append(tr("[color=%s]✅ Guía del primer día completada.[/color]") % VERDE)
	elif g == "activa":
		partes.append(tr("🧭 Guía del primer día: %d de %d pasos. Está en el recuadro de la derecha.   [url=g:ocultar][color=%s]Ocultarla[/color][/url]   [url=g:saltar][color=%s]Saltarla[/color][/url]") % [hechos, pasos.size(), GRIS, GRIS])
	elif not pasos.is_empty():
		partes.append(tr("🧭 Guía del primer día: %d de %d pasos.   [url=g:retomar][color=%s][b]Retomar la guía[/b][/color][/url]") % [hechos, pasos.size(), VERDE])
	# La proteccion del novato.
	if bool(e.get("novato", false)):
		var mins := int(e.get("minutosProteccion", 0))
		var queda := (tr("%d h %02d min") % [mins / 60, mins % 60]) if mins >= 60 else tr("%d min") % mins
		partes.append(tr("🌱 Eres piloto nuevo (te queda protección para %s de juego): si te derriban conservas tu carga, y en los sistemas de seguridad %s o más (los del centro del mapa) los piratas no te atacan si tú no les disparas. En el chat, el canal [b]Ayuda[/b] es para preguntar; y /gracias Nombre agradece a quien te eche una mano.") % [
			queda, str(e.get("seguridadPiratas", 0.9)).replace(".", ",")])
	var guias := int(e.get("guiaDe", 0))
	if guias > 0:
		partes.append(tr("🧭 Has ayudado a %d piloto%s nuevo%s: llevas la marca de guía en el chat.") % [guias, "" if guias == 1 else "s", "" if guias == 1 else "s"])
	partes.append("")
	var hitos: Array = e.get("hitos", [])
	var ganados := 0
	var cobrado := 0
	for h in hitos:
		if int(h.get("hecho", 0)) > 0:
			ganados += 1
			cobrado += int(h.get("premio", 0))
	partes.append(tr("[color=%s][b]%d de %d hitos[/b] · %s cr cobrados[/color]") % [AMBAR, ganados, hitos.size(), _miles(cobrado)])
	partes.append("[table=3]")
	for h in hitos:
		var hecho := int(h.get("hecho", 0)) > 0
		partes.append(tr("[cell]%s [b]%s[/b]  [/cell][cell][color=%s]%s[/color]  [/cell][cell][color=%s]+%s cr[/color][/cell]") % [
			"✅" if hecho else "⬜", _escapa(str(h.get("nombre", ""))), GRIS if hecho else "#d8e6f2",
			_teclas(_escapa(str(h.get("como", "")))), VERDE if hecho else AMBAR, _miles(int(h.get("premio", 0)))])
	partes.append("[/table]")
	_texto.clear()
	_texto.parse_bbcode("\n".join(partes))
	_texto.scroll_to_line(0)


static func _miles(n: int) -> String:
	var t := str(absi(n))
	var out := ""
	while t.length() > 3:
		out = "." + t.substr(t.length() - 3) + out
		t = t.substr(0, t.length() - 3)
	return ("-" if n < 0 else "") + t + out


# Atajos de escritura para que el texto de abajo se lea como texto:
#   ##Titulo   -> titulo de apartado
#   {T}        -> una tecla, resaltada
#   * linea    -> viñeta
#   tecla | que hace   (lineas seguidas) -> tabla de teclas
func _formatea(src: String) -> String:
	_enlazados = {}
	var out := PackedStringArray()
	var en_tabla := false
	for linea in src.strip_edges().split("\n"):
		# Cada linea es una clave de traduccion (client/i18n/<idioma>/ayuda*.json).
		var l := tr(linea.strip_edges())
		var es_fila := l.contains(" | ")
		if en_tabla and not es_fila:
			out.append("[/table]")
			en_tabla = false
		if es_fila:
			if not en_tabla:
				out.append("[table=2]")
				en_tabla = true
			var partes := l.split(" | ", true, 1)
			out.append(tr("[cell][color=%s][b]%s[/b][/color][/cell][cell]%s[/cell]") % [AMBAR, _escapa(partes[0]), _teclas(partes[1])])
		elif l.begins_with("##"):
			out.append("[font_size=19][color=%s][b]%s[/b][/color][/font_size]" % [CIAN, l.substr(2).strip_edges()])
		elif l.begins_with("* "):
			out.append(tr("  [color=%s]•[/color] %s") % [CIAN, _teclas(l.substr(2))])
		elif l.begins_with("!"):
			out.append(tr("[color=%s]💡 %s[/color]") % [VERDE, _teclas(l.substr(1).strip_edges())])
		else:
			out.append(_teclas(l))
	if en_tabla:
		out.append("[/table]")
	return "\n".join(out)


# La columna de teclas va tal cual: "[" y "]" son teclas, no BBCode.
func _escapa(s: String) -> String:
	var r := ""
	for ch in s:
		r += "[lb]" if ch == "[" else ("[rb]" if ch == "]" else ch)
	return r


func _teclas(s: String) -> String:
	var r := RegEx.new()
	r.compile("\\{([^}]+)\\}")
	return _wikifica(r.sub(s, "[bgcolor=#123247][color=%s][b] $1 [/b][/color][/bgcolor]" % AMBAR, true))


# ------------------------------------------------------------
#  ENLACES DE WIKI
#  En cualquier texto de la guia o de la wiki de materiales:
#    [[Nombre]]          enlaza la ficha de la wiki que se llame asi; si no
#                        hay, el apartado (##Nombre) de cualquier tema; si
#                        no, el tema (sin su icono).
#    [[Nombre|texto]]    lo mismo, pero se lee «texto».
#  Ademas, la PRIMERA vez que un texto nombra un material, componente o
#  consumible con su nombre exacto (fichas de AUTO_CATEGORIAS), se enlaza
#  solo. Y cada ficha de la wiki dice en que temas de la guia sale.
#  Un [[...]] sin destino se lee como texto normal y se apunta en _rotos
#  (el banco tests/ayuda_juego.gd falla si queda alguno).
# ------------------------------------------------------------

const AUTO_CATEGORIAS := ["Mineral", "Mar", "Gas", "Pesca", "Caja refinada", "Componente", "Consumible"]
const ENLACE := "#8fd8ff"

var _destinos: Dictionary = {}      # nombre normalizado -> meta del enlace
var _auto: Array = []               # [nombre, RegEx], los nombres largos antes
var _menciones: Dictionary = {}     # nombre de ficha -> [[tema, apartado], ...]
var _enlazados: Dictionary = {}     # lo ya enlazado en el texto que se pinta
var _propio := ""                   # la ficha que se pinta: no se enlaza a si misma
var _rotos := PackedStringArray()
var _salto := ""                    # el apartado al que bajar tras mostrar el tema
var _re_doble: RegEx
var _re_protegido: RegEx
var _re_ya: RegEx


func _prepara_enlaces() -> void:
	if not _destinos.is_empty():
		return
	_re_doble = RegEx.create_from_string("\\[\\[([^\\]|]+)(?:\\|([^\\]]+))?\\]\\]")
	# Lo que no se toca al enlazar solo: enlaces enteros y etiquetas BBCode.
	_re_protegido = RegEx.create_from_string("\\[url=[^\\]]*\\][\\s\\S]*?\\[/url\\]|\\[[^\\]]*\\]")
	_re_ya = RegEx.create_from_string("\\[url=w:([^\\]]+)\\]")
	# Temas, luego apartados y luego fichas: si se llaman igual, gana la ficha.
	for i in SECCIONES.size():
		_destinos[Wiki.normaliza(_sin_icono(str(SECCIONES[i][0])))] = str(i)
		# En otro idioma el texto enlaza con los nombres traducidos: valen los dos.
		_destinos[Wiki.normaliza(_sin_icono(tr(str(SECCIONES[i][0]))))] = str(i)
	for i in SECCIONES.size():
		var txt := str(SECCIONES[i][1])
		if txt.begins_with("@"):
			continue
		var apartado := ""
		for l in txt.split("\n"):
			l = l.strip_edges()
			if l.begins_with("##"):
				apartado = l.substr(2).strip_edges()
				_destinos[Wiki.normaliza(apartado)] = "a:%d:%s" % [i, apartado]
				_destinos[Wiki.normaliza(_apartado_tr(apartado))] = "a:%d:%s" % [i, apartado]
				continue
			for f in Wiki.FICHAS:
				var n := str(f["n"])
				if l.contains(n):
					var sale: Array = _menciones.get(n, [])
					var donde := [i, apartado]
					if not sale.has(donde):
						sale.append(donde)
					_menciones[n] = sale
	var autos := []
	for f in Wiki.FICHAS:
		_destinos[Wiki.normaliza(str(f["n"]))] = "w:" + str(f["n"])
		_destinos[Wiki.normaliza(tr(str(f["n"])))] = "w:" + str(f["n"])
		if AUTO_CATEGORIAS.has(str(f["c"])):
			autos.append([str(f["n"]), str(f["n"])])
			if tr(str(f["n"])) != str(f["n"]):
				autos.append([str(f["n"]), tr(str(f["n"]))])
	autos.sort_custom(func(a, b): return a[1].length() > b[1].length())
	for par in autos:
		_auto.append([par[0], RegEx.create_from_string("(?<![\\p{L}\\p{N}])" + _re_escapa(par[1]) + "(?![\\p{L}\\p{N}])")])


## El titulo de un apartado en el idioma elegido (la linea «##...» es la clave).
func _apartado_tr(apartado: String) -> String:
	var t := tr("##" + apartado)
	return t.substr(2).strip_edges() if t.begins_with("##") else apartado


## Al cambiar de idioma los enlaces se rehacen (los nombres traducidos cambian).
func _idioma_cambiado(_codigo: String) -> void:
	_destinos.clear()
	_auto.clear()
	_menciones.clear()
	if abierta():
		_muestra(_actual)


static func _sin_icono(t: String) -> String:
	for i in t.length():
		var c := t[i]
		if c.to_lower() != c.to_upper() or c.is_valid_int():
			return t.substr(i).strip_edges()
	return t.strip_edges()


static func _re_escapa(t: String) -> String:
	var r := ""
	for c in t:
		r += ("\\" + c) if "\\^$.|?*+()[]{}-".contains(c) else c
	return r


func _url(meta: String, texto: String) -> String:
	return tr("[url=%s][color=%s]%s[/color][/url]") % [meta, ENLACE, texto]


func _wikifica(s: String) -> String:
	_prepara_enlaces()
	# 1) Los [[...]] escritos a mano.
	if s.contains("[["):
		var out := ""
		var pos := 0
		for m in _re_doble.search_all(s):
			out += s.substr(pos, m.get_start() - pos)
			var dest := m.get_string(1).strip_edges()
			var texto := m.get_string(2).strip_edges()
			if texto == "":
				texto = dest
			var meta := str(_destinos.get(Wiki.normaliza(dest), ""))
			if meta == "":
				if not _rotos.has(dest):
					_rotos.append(dest)
					push_warning("[AYUDA] enlace sin destino: [[%s]]" % dest)
				out += texto
			else:
				out += _url(meta, texto)
			pos = m.get_end()
		s = out + s.substr(pos)
	# Lo que ya va enlazado a la wiki no se vuelve a enlazar en este texto.
	for m in _re_ya.search_all(s):
		_enlazados[m.get_string(1)] = true
	# 2) La primera mencion de cada material, sola. Solo fuera de enlaces y etiquetas.
	var res := ""
	var pos2 := 0
	for m in _re_protegido.search_all(s):
		res += _auto_enlaza(s.substr(pos2, m.get_start() - pos2)) + m.get_string()
		pos2 = m.get_end()
	return res + _auto_enlaza(s.substr(pos2))


func _auto_enlaza(t: String) -> String:
	if t.strip_edges() == "":
		return t
	var trozos := {}
	for par in _auto:
		var nombre: String = par[0]
		if _enlazados.has(nombre) or nombre == _propio:
			continue
		var m: RegExMatch = (par[1] as RegEx).search(t)
		if m == null:
			continue
		var marca := tr("\u0001%d\u0002") % trozos.size()
		trozos[marca] = _url("w:" + nombre, m.get_string())
		t = t.substr(0, m.get_start()) + marca + t.substr(m.get_end())
		_enlazados[nombre] = true
	for k in trozos:
		t = t.replace(k, trozos[k])
	return t


## «📎 En la guía»: los temas (y apartados) que nombran esta ficha.
func _sale_en(nombre: String) -> String:
	_prepara_enlaces()
	var sale: Array = _menciones.get(nombre, [])
	if sale.is_empty():
		return ""
	var enlaces := PackedStringArray()
	for d in sale.slice(0, 10):
		var tema := _sin_icono(tr(str(SECCIONES[int(d[0])][0])))
		var ap := str(d[1])
		enlaces.append(_url(("a:%d:%s" % [d[0], ap]) if ap != "" else str(d[0]), tema + ((" › " + _apartado_tr(ap)) if ap != "" else "")))
	return tr("[color=%s]📎 En la guía:[/color]  %s") % [GRIS, "  ·  ".join(enlaces)]


## Tras mostrar un tema por un enlace a un apartado: baja hasta su titulo.
func _baja_a(apartado: String) -> void:
	apartado = _apartado_tr(apartado)
	var txt := _texto.get_parsed_text()
	var i := txt.find("\n" + apartado)
	i = (i + 1) if i >= 0 else txt.find(apartado)
	if i >= 0:
		_texto.scroll_to_line(_texto.get_character_line(i))


# ------------------------------------------------------------
#  EL CONTENIDO
#  [titulo del indice, texto]. Los numeros de [url=N] son la posicion
#  en esta lista.
# ------------------------------------------------------------

const SECCIONES := [
["🚀 Primeros pasos", """
##Bienvenido, piloto
Esto es un universo compartido: vuelas tu propia nave, bajas a planetas, minas, comercias, transportas carga y pasajeros, pescas, sigues señales por los planetas, exploras estaciones abandonadas y cuevas, asaltas bases enemigas, fabricas piezas y te construyes una casa. Lo que ganas son [b]créditos[/b], y con ellos mejoras la nave, te compras una casa y la decoras.

##Para empezar
* Escribe un nombre de piloto y una contraseña y pulsa [b]INGRESAR / REGISTRARSE[/b]. Si el nombre no existe, se crea tu cuenta con esa contraseña: apúntala.
* Apareces [b]sentado a los mandos[/b] de tu nave, en la cabina. {C} cambia a la vista de fuera; para levantarte y andar por dentro, {H}.
* Si estás en el espacio, acelera con {W} y ya estás volando: mira [[Controles de vuelo]].
* Si la nave está posada y apagada (por ejemplo, recién sacada del hangar), enciende [b]MOTORES[/b] en la pantalla ESTADO / CONTROLES, espera unos 10 s a que calienten y despega con {L}. Mira [[Motores, hangar y almacén]].
* Lee siempre los avisos con 👉 que salen abajo en pantalla: te dicen qué tecla usar en cada sitio.

##Tu primer día
* Si tu cuenta es nueva, un recuadro a la derecha te lleva por siete pasos (sentarte, despegar, escanear, minar, refinar, vender y tu casa) y la IA de a bordo te los va contando. Al terminar cobras un premio. Se puede plegar, ocultar o saltar, y retomar desde [[Tus hitos]].
* Tus primeras horas de juego eres [b]piloto nuevo[/b] 🌱: si te derriban [b]conservas tu carga[/b], y en los sistemas de alta seguridad (los del centro del mapa) los piratas no te atacan mientras tú no les dispares.
* La primera vez que pasa algo (bodega llena, el mar, un gigante gaseoso, un plano en la mochila...) sale un aviso arriba explicando qué hacer.
* ¿Dudas? Pregunta en el canal [b]Ayuda[/b] del chat ({Intro}). Y en [[Tus hitos]] tienes ideas de qué más hacer, cada una con su premio.
* {F12} abre esta ayuda en el tema de donde estés (una estación, el mar, la ciudad...).

##El ratón: volar o señalar
El ratón tiene dos modos. [b]Capturado[/b] (no ves el cursor): mueve la nave o la mirada. [b]Libre[/b] (ves el cursor): sirve para pulsar botones, las pantallas de la cabina y estos menús.
Tab | Cambia entre ratón capturado y ratón libre
F12 | Abre y cierra esta ayuda (también el botón ❓ Ayuda de abajo a la derecha, con el ratón libre)
Esc | Cierra casi cualquier panel abierto
⏻ Salir | Botón de abajo a la derecha (con el ratón libre) para cerrar el juego

##Un primer día recomendado
* Despega, pulsa {R} para escanear y busca un yacimiento o un asteroide ([[Minería]]). El gran cinturón que cruza el cielo es solo paisaje: se minan las rocas que salen en CONTACTOS, y en el sistema de inicio no hay ninguna. Lo más fácil es bajar a un planeta y posarte en una montaña, un desierto, junto a la lava o en un polo.
* Mina hasta llenar la bodega.
* Si un día te falta el mineral de una receta, la ficha de la [[Wiki de materiales]] tiene «🧭 Buscar el más cercano».
* Aterriza en una ciudad ([[Ciudades y aterrizaje]]) y vende el mineral en el mercado.
* Con lo ganado, compra mejoras en el TALLER y prueba un contrato de carga ([[Contratos de carga|Contratos]]).
* La parcela de una casa cuesta 1.200 cr: si con el primer viaje no te llega, haz otro ([[Casa y decoración]]).
* ¿Buscas un material para fabricar? La [[Wiki de materiales]] te dice dónde sale cada uno (también con el botón 📚 Materiales de arriba).
"""],

["🕹 Controles de vuelo", """
##Mover la nave
El ratón mueve un [b]puntero[/b] por la pantalla: cuanto más lejos del centro lo llevas, más deprisa gira la nave hacia ese lado (cabeceo arriba/abajo y guiñada a los lados), y sigue girando mientras lo dejes ahí. Para dejar de girar, vuelve con el puntero al centro ({Tab} también lo centra).
Ratón | Cabeceo y guiñada (con el ratón capturado)
W / S | Acelerar hacia delante / hacia atrás
A / D | Alabeo: girar la nave sobre su eje
Q / E | Desplazarse de lado (izquierda / derecha)
Espacio / Ctrl | Subir / bajar
Mayús (mantener) | Postcombustión: mucho más empuje, pero gasta combustible
X (mantener) | Freno espacial
Clic derecho (mantener) | Mirar alrededor sin girar la nave

##El ordenador de vuelo (IFCS)
La nave no se vuela "a pelo": un ordenador de vuelo te ayuda a mantener el rumbo. Estas teclas cambian cómo te ayuda:
B | Modo de vuelo: PRECISIÓN (lento, para maniobrar cerca) → SCM (combate) → NAV (viaje rápido). (A pie o en el speeder, cerca de un circuito, {B} abre el panel de carreras)
V | Acoplado / DESACOPLADO. Desacoplado, la nave sigue derrapando con su inercia como en el espacio real
N | Control de crucero: mantiene la velocidad sin tener que pulsar W
G | G-safe: limita los giros bruscos para no desmayarte
J | Nivelar: pone las alas y el morro a nivel con el suelo (muy útil en un planeta). Volando rápido en el aire, mantiene la altura
Y | Asistencia atmosférica: REALISTA (apagada, de serie) o ASISTIDO. Mira «Volar dentro del aire»
+ / − | Limitador de velocidad (también con Alt + rueda; en la cabina, solo la rueda)

##Volar dentro del aire
La Laborer es una carguera de 38 m: pesa, acelera despacio y gira con inercia. Dentro de la atmósfera, además, vuela como un avión pesado:
* [b]Despacio o parada[/b] (aterrizar, PRECISIÓN) la sostienen los propulsores de sustentación, como un helicóptero. El viento la deriva y las rachas la zarandean: corrige con {Q}/{E} y {Espacio}/{Ctrl}.
* [b]Rápida[/b] (unos 60 m/s o más a ras de suelo; más arriba, con menos aire, más) la sostiene el casco. Para subir, levanta el morro; para bajar, bájalo. Para virar, [b]alabea con A/D y tira del morro[/b]: la guiñada sola apenas tuerce la trayectoria, solo derrapa.
* Si tiras demasiado del morro o vas muy lenta con el morro alto, entra en [b]PÉRDIDA[/b]: deja de sostenerse, vibra y cae. Baja el morro y acelera.
* Con la bodega llena todo cuesta más: más lenta, menos sustentación, más difícil de parar.
* El HUD enseña el ángulo de ataque (α), el derrape y el viento.
* En sitios helados, a mucha altura o con ventisca se forma [b]hielo[/b] en el casco: pesa, sostiene menos y entra antes en pérdida. Se funde al salir del frío.
* Una avería en un motor o en una góndola hace que la nave tire hacia un lado ([[Averías y reparaciones]]).
!Con {Y} en ASISTIDO el ordenador de vuelo anula el viento, las rachas y la deriva con los propulsores, como en el espacio. El precio: dentro del aire la nave no pasa del 80 % de su velocidad máxima.

##Aterrizar y despegar
L | Despegar / posarse. Por debajo de unos 100 m del suelo la nave aterriza sola. Pulsa {L} otra vez para abortar. Para despegar, los motores tienen que estar encendidos y calientes
MOTORES | Interruptor en la pantalla ESTADO / CONTROLES: enciende o apaga los motores (tardan unos 10 s en calentar)
!Sin combustible solo pierdes la postcombustión y el salto galáctico: volar normal es gratis y nunca te quedas tirado.
"""],

["🎮 Gamepad", """
##Jugar con gamepad
Conecta un gamepad y juega con él: no hay que activar nada. Teclado, ratón y gamepad funcionan a la vez, y puedes pasar de uno a otro cuando quieras.
* Los nombres de los botones son los de un gamepad de Xbox. En uno de PlayStation: {A} = ✕, {B} = ○, {X} = □, {Y} = △, {Back} = Share o Create, {Start} = Options.
* Cada botón hace lo que toca según dónde estés: a los mandos, a pie o en el speeder.
* {Back} solo no hace nada: mantenlo pulsado para la segunda función de otro botón. Por ejemplo, {Back}+{↑} abre el mapa.

##En cualquier sitio
Start | Esc: cierra el panel abierto o abre el menú
Back + Start | Esta ayuda (F12)
Back + ↑ | Mapa galáctico (F4)
Back + ↓ | Mochila (I)
Back + R3 | Ratón capturado o libre (Tab)

##A los mandos de la nave
Stick izquierdo | Cabeceo y guiñada. Empujarlo hacia delante baja el morro, como en un avión
Stick derecho | Desplazarse de lado, subir y bajar
RT / LT | Acelerar hacia delante / hacia atrás
LB / RB | Alabeo
A (mantener) | Postcombustión
X (mantener) | Freno espacial
B | Despegar / posarse (L)
Y | Levantarse y andar por la nave (H)
↑ / ↓ | Limitador de velocidad
← | Modo de vuelo (B)
→ | Control de crucero (N)
L3 | Nivelar (J)
R3 | Vista de cabina o exterior (C)
Back + A | Acoplado / desacoplado (V)
Back + X | G-safe (G)
Back + Y | Asistencia atmosférica (Y)
Back + B | Palanca de salto (K)
Back + LB | Seguro de las armas (F5)
Back + RB | Visor del cristal (U)
Back + ← | Fijar al enemigo más cercano (F3)
Back + → | Escáner (R)
!Los cañones de la nave todavía se disparan con el ratón.

##A pie
Stick izquierdo | Andar (con el stick poco empujado, despacio)
Stick derecho | Mirar
A | Saltar (nadando: subir)
B (mantener) | Agacharse
L3 | Correr, hasta que sueltes el stick
RT / LT | Disparar / apuntar
X | Usar lo que tienes delante (E)
Y | Volver a los mandos o embarcar (H)
RB | Recargar (R)
LB | Botiquín (Q)
← / → | Cambiar de arma
↑ | En el hangar de una ciudad: bajarte de la nave o subir a ella (F)
R3 | 1ª o 3ª persona (P)
Back + X | Escáner de circuitos (F8)
Back + Y | Probador de ropa (O)
Back + A | Panel de vivienda (V)
Back + B | Carreras (B)
Back + LB | Sacar o guardar el speeder; en tu parcela, modo obra (J)
Back + → | Linterna (L)

##En el speeder
Stick izquierdo | Girar
Stick derecho | Mirar
RT / LT | Acelerar / frenar y marcha atrás
A (mantener) | Turbo
X (mantener) | Freno
Y | Bajarse (E)
B | Cambiar de cámara (C)
RB | Escáner del speeder (R)
LB | Escala del radar (Z)
↑ | Pantalla de radar y mapa (V)
Back + B | Carreras (B)

##Menús y paneles
Con un panel abierto, el gamepad maneja el panel, no la nave ni al piloto. El botón elegido lleva un marco azul.
Cruceta o stick izquierdo | Elegir botón
A | Pulsar el botón elegido
B | Atrás: cierra el menú de opciones o el panel
LB / RB | Pestaña anterior / siguiente
Stick derecho | Bajar y subir listas y textos largos
X | Opciones del objeto elegido (como el clic derecho), por ejemplo en la mochila
R3 | Cursor: el stick izquierdo mueve el puntero del ratón, {A} hace clic (mantener para arrastrar) y {X} hace clic derecho
!En los paneles sin botones, como el mapa galáctico, el cursor se enciende solo: lleva el puntero hasta una estrella y pulsa {A}.
* Las pantallas de la cabina y el mercado de la ciudad todavía se manejan con el ratón.
"""],

["🧑‍✈️ Cabina, cámara y pantallas", """
##Cámara
C | Cambia entre la vista de cabina (1ª persona) y la vista exterior
Rueda | Fuera: acercar o alejar la cámara. En la cabina: limitador de velocidad
Clic derecho (mantener) | Girar la cámara para mirar alrededor
Rueda pulsada (mantener) | Acerca la cara a los paneles para leerlos
Alt (mantener) | Gira la vista hacia el objetivo fijado
U | Visor del cristal: normal → polarizado → nocturno → térmico (el térmico resalta las vetas de mineral)
I | Abrir la mochila (en cualquier sitio)
Mayús+I | HUD limpio o HUD completo (con todos los paneles)

##Las pantallas de la cabina
En la cabina, toda la información está en las pantallas del tablero. Pulsa {Tab} para soltar el ratón, señala una pantalla y haz clic en sus pestañas y botones (la rueda baja las listas). {Tab} otra vez para volver a volar.
* [b]VUELO / IFCS[/b]: horizonte, velocidad, rumbo y todos los modos del ordenador de vuelo.
* [b]RADAR / CONTACTOS[/b]: lo que hay alrededor. Toca un contacto para fijarlo y elige qué hacer: APROXIMAR, FORMACIÓN, CURVATURA, MINAR, LÁSER o SOLTAR.
* [b]DESTINOS[/b]: ciudades, estaciones y tu casa (en rosa). Elige uno para marcar la ruta.
* [b]MAPA[/b]: el relieve del planeta, con las ciudades, el pasillo de aproximación y la zona de misiles de las bases enemigas (en rojo).
* [b]SONAR[/b]: bancos de peces (se abre sola cerca de uno). [b]GAS[/b]: profundidad, sifón y presión dentro de un gigante gaseoso.
* [b]ESTADO / CONTROLES[/b]: daños, armas, escáner; motores, luces, rampa, puerta y aviónica.
* [b]CUADRO[/b]: el cuadro eléctrico de a bordo. Un disyuntor por ramal (800 V y 28 V) y la prioridad de cada equipo: cuando falta potencia se corta primero el de número más alto.
* [b]AVISOS / REGISTRO / RADIO[/b]: los mensajes del juego y la emisora.
* [b]BODEGA / CAJAS[/b]: lo que llevas, cuánto ocupa y cuánto pesa.
* [b]PASAJE[/b]: una cámara del pasaje, con el confort de cada viajero ([[Pasajeros]]).
* [b]CONTRATOS / EVENTOS[/b]: tus encargos de carga y de viajeros, con su distancia y un botón [b]RUMBO[/b] que marca la ruta, y lo que está pasando en el sistema.
* [b]CÁMARA[/b]: la cámara de la panza, mirando hacia abajo, con una cruz en el centro, la deriva y el punto donde tocarás tierra si sigues así. Sale sola al bajar a posarte con el tren fuera (por debajo de 120 m), y al tocar tierra vuelve la pantalla de antes. De noche enciende un foco.

##Levantarse del asiento
H | Levantarse y caminar por dentro de la nave (y volver a los mandos)
"""],

["🌌 Viajar: curvatura y galaxia", """
##Dentro de un sistema
* [b]Fijar un objetivo[/b]: con el ratón libre ({Tab}), haz clic sobre una nave, asteroide o planeta; o tócalo en la pantalla CONTACTOS.
* [b]Ir a un punto[/b]: con el ratón libre, clic en el espacio vacío y la nave va hacia allí.
* [b]CURVATURA[/b]: con un objetivo fijado, pulsa CURVATURA en CONTACTOS. Viaja muy rápido a planetas y estaciones lejanas.
* [b]APROXIMAR[/b]: se acerca sola al objetivo. [b]FORMACIÓN[/b]: vuela pegado a otra nave.
* Para pasar a [b]otro sistema[/b] no hay puertas: se salta con el motor de salto (abajo).

##El mapa galáctico
F4 | Abre el mapa galáctico. Clic en una estrella para elegirla, rueda para acercar, arrastra con clic derecho para moverte
Fijar rumbo | Botón del mapa: el motor de salto empieza a cargar y el mapa se cierra
K | Tirar de la palanca de salto (con el motor listo, el morro en la estrella y velocidad)
##Cómo se salta
* Con el rumbo fijado, la [b]estrella de destino[/b] brilla en el cielo y el HUD del cristal la marca con un círculo: es el cono en el que tiene que entrar el morro.
* Cuando el motor esté [b]listo[/b] (luz verde junto a la palanca del pedestal), apunta el morro a la estrella y [b]acelera hacia ella[/b] hasta la velocidad mínima (100 m/s; el modo combate llega a 150).
* Tira de la palanca con {K}: tu piloto la agarra con la mano izquierda y la sube. Las estrellas se estiran y entras en el salto.
* Para saltar tienes que estar [b]sentado a los mandos[/b], fuera de la atmósfera. El motor se descarga si bajas a un planeta, te posas o te dañan antes de tirar de la palanca.
* Cada salto gasta 20 de combustible. El alcance normal es de 4 años luz.
* Con [b]Helio-3[/b] en la bodega llegas hasta 8 años luz: en el mapa, el círculo ámbar continuo marca hasta dónde llegas con el Helio-3 que llevas, y el punteado, el máximo de 8 años luz. Cada año luz por encima de 4 quema 2 unidades de Helio-3.
* Las estrellas con un aro de nubes achatado a su lado tienen un gigante gaseoso, donde se saca el Helio-3 ([[Gigantes gaseosos]]).
* La galaxia es infinita: cada sistema nuevo tiene sus planetas, ciudades, mercado y contratos.
"""],

["🌍 Planetas y combustible", """
##Bajar a un planeta
Vuela hacia el planeta y entra en la atmósfera: el radar atmosférico y el HUD del cristal se encienden solos. Usa {J} para nivelar la nave y {L} para posarte en cualquier sitio.
* Mares, desiertos, hielo, cañones, archipiélagos y bosques: cada planeta es distinto.
* Las ciudades se ven desde lejos; la pantalla DESTINOS y la pantalla MAPA te llevan a ellas.

##Combustible
Solo lo gastan la [b]postcombustión[/b] ({Mayús}) y el [b]salto galáctico[/b]. Se rellena:
* [b]Amarizando en el mar[/b]: gratis y rápido (la nave convierte el agua en combustible).
* [b]En rasante sobre el agua[/b] con el módulo Colector de agua: a menos de 8 m del agua y a más de 15 m/s, sin pararte.
* [b]En una ciudad[/b], con el botón Repostar del mercado (pagando).
* Con una [b]célula de combustible[/b] de la mochila.
* La [b]célula de emergencia[/b] recarga sola, despacio, lo justo para un salto.

##El tiempo
* Cada comarca tiene su clima: tormentas de polvo, ventiscas, temporales en el mar. La radio da el parte del tiempo.
* En plena [b]ventisca[/b] el radar del speeder y el escáner ven mucho menos.
* Al acabar una tormenta o una ventisca suelen aparecer [b]restos[/b] y [b]zulos[/b] en esa comarca: buen momento para salir con el speeder.
* Con temporal, los pueblos de la comarca gastan sus existencias más deprisa y salen contratos urgentes.
"""],

["🏙 Ciudades y aterrizaje", """
##La torre de control
Ctrl+T | Llama a la torre de la ciudad: en el aire pide pista; posado, pide permiso para despegar
* La torre te asigna plataforma y en el cristal ves el pasillo de aproximación con sus luces de pendiente (blancas y rojas: si ves más rojas, vas bajo). Si la boca del hangar está ocupada al pulsar {L} sobre la ciudad, la nave queda [b]en cola[/b] en el aire y bajará sola cuando te toque. Tocar los mandos, alejarte más de 4 km o esperar más de 5 minutos te saca de la cola. Si pediste pista con {Ctrl+T}, la torre te avisa cuando quede libre: entonces pulsa {L}.
* El anillo de luces de la boca del hangar te lo dice de lejos: [b]verde[/b] girando, autorizado; [b]ámbar[/b] parpadeando, en espera; [b]rojo[/b] quieto, sin permiso.
* Para entrar al hangar, sitúate sobre el círculo liso del centro de la plataforma (debajo del rótulo con el nombre de la ciudad) y pulsa {L}.

##El mercado (aparece al posarte en la plataforma)
* [b]Vender todo[/b]: vende el mineral, gas y pescado de la bodega.
* [b]Vender cajas[/b]: vende las cajas de mineral refinado (valen más que el mineral suelto).
* [b]Reparar[/b]: arregla los daños del casco. [b]Repostar[/b]: llena el depósito.
* [b]TALLER[/b]: mejoras (módulos) para tu nave, con varios niveles cada uno. Mira [[Mejoras de la nave]].
* [b]ASTILLERO[/b]: amplía la bodega y hace las obras que hacen la nave más robusta. Hoy todos los pilotos vuelan la misma nave, la Cendal Laborer, y la mejoran con módulos. En el astillero también se pinta: botón [b]Pintura[/b], con libreas que se compran una vez y se cambian gratis.
* [b]Gremio y mercado[/b]: encargos del Gremio de Forjadores, piezas y componentes de otros pilotos, y vender lo tuyo.
* [b]Armería[/b]: armas de mano y cargadores, que van a la mochila.
* [b]Mochila[/b]: tus objetos personales.
!No todas las ciudades venden lo mismo ([[Qué vende cada taller]]). Y si muchos pilotos fabrican un módulo en el sistema, el TALLER deja de venderlo (el botón dice «Encárgalo», apagado): búscalo en «Gremio y mercado».
!Cada mineral se paga mejor en una ciudad concreta: compara precios antes de vender.

##Bajar al hangar
H | Con la nave en la plataforma, baja al hangar en 1ª persona
F | En el hangar de una ciudad: bajarse de la nave, y otra vez {F} junto a ella para volver a subir
E | Usar la consola de la bahía (pedir o guardar la nave), el terminal de comercio, puertas…
* Al pedirla, la nave sale del almacén [b]fría[/b]: enciende MOTORES y espera a que calienten antes de despegar ([[Motores, hangar y almacén]]).
"""],

["🔑 Motores, hangar y almacén", """
##Encender la nave
* Los motores se encienden con el botón [b]MOTORES[/b] de la pantalla ESTADO / CONTROLES (o su interruptor en la consola a la izquierda del asiento). Tardan unos [b]10 s[/b] en calentar: la pantalla dice «CALENTANDO MOTORES» y luego «MOTORES LISTOS PARA DESPEGAR».
* Con los motores apagados o fríos, {L} no despega: te sale un aviso abajo diciendo cuál de las dos cosas falta.

##El almacén del hangar
* En el hangar de una ciudad, la consola de la bahía ({E}) [b]guarda[/b] la nave en el almacén o la [b]pide[/b]. Al pedirla sube por el pozo y sale [b]apagada[/b]: enciende MOTORES antes de despegar.
* Si te desconectas con la nave guardada, sigue allí al volver: apareces a pie junto a la consola y la pides desde ella.
* Para bajar al hangar, la nave tiene que estar sobre el círculo liso del centro de la plataforma; más lejos del centro es pista, y desde allí no se baja.
* Si la boca del pozo está ocupada al pulsar {L}, quedas en cola: no toques los mandos y bajarás solo ([[Ciudades y aterrizaje]]).
"""],

["⛏ Minería", """
##Encontrar mineral
Los yacimientos no se ven a simple vista: hay que buscarlos.
R | Escáner de largo alcance: te dice hacia dónde y a cuántos km está el yacimiento más cercano
* Al acercarte empieza un [b]pitido[/b], cada vez más rápido. Un pitido doble te avisa de que ya estás dentro de la zona.
* De cerca, el [b]radar[/b] lo pinta y el visor [b]térmico[/b] ({U}) resalta las vetas.
* En el espacio también hay [b]asteroides[/b] (en muchos sistemas, no en todos): fíjalos con un clic.
* Cada bioma da su mineral: Feldespato en las montañas, Corindón en desiertos y mesetas, Piroxeno junto a la lava y Agua Pesada en los polos. Pulsa un nombre para ver su ficha.
* En el mar hay yacimientos submarinos (Salmuera, Cristal Abisal, Clatrato de Gas).

##Extraer
F1 | Con un asteroide fijado, o posado en un planeta con el planeta fijado (tócalo en CONTACTOS): enciende el láser minero
⛏ Minar | El mismo botón en el panel del objetivo o en CONTACTOS
* En un planeta [b]tienes que estar posado[/b] ({L}). Cualquier montaña, desierto, sitio de lava o polo da su mineral; encima de un yacimiento sale mucho más.
* Si {F1} dice que no hay objetivo, fija el planeta en la pantalla CONTACTOS y vuelve a pulsarlo.
* El láser gasta el [b]condensador[/b]: si baja al mínimo, espera a que se recargue.
* La extracción se para con la bodega llena o si te alejas del asteroide.
!Mejora el Láser de minería y la Bodega en el TALLER para ganar más en menos tiempo.
"""],

["📦 Refinería y cajas", """
##Refinar el mineral (dentro de la nave)
Tu nave lleva una refinería en la bodega. Convierte el mineral suelto en [b]cajas refinadas[/b], que valen más y se pueden guardar en casa.
* Levántate ({H}), ve a la bodega y pulsa {E} en la [b]palanca[/b] de la refinería. Cada caja gasta varias unidades de mineral.
* Verás el mineral triturarse y fundirse; la caja sale al rojo vivo y no se puede coger hasta que se enfríe.
* Si dejas una caja mucho rato en la bandeja, la máquina se recalienta: pulsa {E} en el [b]botón rojo[/b] para purgarla.

##Mover cajas a pie
E | Levantar una caja que miras / dejarla en el suelo / colocarla donde marca la silueta
Q o rueda | Girar la caja en brazos un cuarto de vuelta
Y (mantener) | Estibarla sola en el mejor hueco de la bodega
R (mantener) | Amarrar o soltar la caja que miras (las cajas sueltas se mueven en vuelo)
G | Coger o dejar la transpaleta, para las cajas grandes
* La silueta se pinta verde si cabe y roja si no (y te dice por qué). Puedes apilar cajas.
* Con una caja en brazos andas más despacio y no puedes correr.
"""],

["📋 Contratos de carga", """
##Transportista
Los [b]puestos de carga[/b] tienen una terminal de contratos: pulsa {E} delante de ella. Tiene siete pestañas:
* [b]Ofertas[/b]: mercancía, origen → destino, peso, pago, plazo y requisitos. En rojo, lo que tu nave no puede llevar o tu reputación aún no alcanza.
* [b]Viajeros[/b]: encargos de pasajeros ([[Pasajeros]]).
* [b]Mis contratos[/b]: lo que llevas en curso, dónde entregarlo y cuánto tiempo queda. [b]Abandonar[/b] se pulsa dos veces.
* [b]Reputación[/b]: tu rango general y con cada empresa, y tu deuda (con el botón Pagar).
* [b]Recibos[/b]: lo que has cobrado, línea a línea.
* [b]Empresa[/b]: tu empresa de transporte con pilotos contratados ([[Tu empresa de transporte]]).
* [b]Encargar[/b]: pagar a otro piloto para que lleve tus cajas ([[Encargos de transporte]]).

##Cómo se hace un contrato
* Pulsa [b]Aceptar[/b]: las cajas aparecen en el muelle.
* Súbelas a tu nave con {E} (y {Y} para estibarlas solas); amárralas con {R}.
* Vuela al destino y deja las cajas en la bahía de entrega. Cobras al entregarlas todas a tiempo.
* Algunas cargas necesitan [b]Cámara frigorífica[/b] o [b]Contención de mercancías peligrosas[/b] (TALLER).
!Cumplir sube tu reputación y desbloquea contratos mejor pagados; fallar o abandonar la baja.
"""],

["🧳 Pasajeros", """
##Llevar viajeros
En la pestaña [b]Viajeros[/b] de la terminal de contratos de un pueblo o de una [[Terminales de viajeros|terminal de viajeros]] están los encargos: destino, distancia, plazo, pago y quién viaja. Cada viajero quiere una cosa, y en un mismo encargo suelen chocar:
* ⏱ [b]Apurado[/b]: llegar cuanto antes. A él la curvatura le parece bien.
* 😰 [b]Miedoso[/b]: ir suave. Los acelerones, los giros bruscos y los golpes le sientan fatal.
* 📷 [b]Turista[/b]: pasar cerca de una [[Maravillas|maravilla]], despacio y a poca altura.
* 🙂 [b]Tranquilo[/b]: nada en especial; paga algo menos.
Aceptar cobra una [b]fianza[/b] por plaza (te la devuelven al llegar) y la tasa del andén (esa no). Pósate en el pueblo de origen: los viajeros hacen fila, suben solos por la rampa y se sientan. Al posarte en el destino, bajan.

##Asientos
* Las plazas de tu nave son los [b]asientos de pasaje[/b] que tengas colocados: sin asientos no se acepta ningún encargo. Todos empiezan con una butaca.
* Se colocan con el modo decoración ({B}) dentro de la nave, y se compran en la galería comercial, en la tienda «Nave: Bodega y Servicios». Ocupan sitio de bodega.
* El [b]banco[/b] tiene dos plazas; la [b]butaca[/b] amortigua las sacudidas, y la [b]acolchada[/b] más todavía y además sube la tarifa.

##El confort
* Cada viajero tiene una barra de [b]confort[/b] (a la derecha de la pantalla): la bajan las G, los golpes, los giros bruscos y un aterrizaje duro. Lo que se pierde por un susto no se recupera; lo del meneo normal, solo la mitad.
* La [b]curvatura[/b] asusta mucho a miedosos y turistas: con ellos a bordo, mejor ir a mano.
* Posar la nave [b]a mano y con suavidad[/b] arranca aplausos. El aterrizaje automático ({L}) ni suma ni resta.
* Con la nave posada puedes acercarte a un viajero y hablar con él ({E}): te dice quién es, qué quiere y cómo lo lleva. En vuelo, la página [b]PASAJE[/b] de la cabina te los enseña.
* Al cobrar sale un [b]parte de vuelo[/b] con las G del viaje y la reseña de cada uno.

##Lo que pasa en ruta
5 | Anuncio a los viajeros: «abróchense» (amortigua los golpes un rato si avisas ANTES). Si anuncias y no pasa nada, el siguiente anuncio sirve menos. Con la nave ladeada, «vuelvan a sus asientos»
6 / 7 | Sí / no a lo que te piden (tienes 20 s; si no contestas, es que no)
* [b]Rachas[/b]: a veces sale un aviso «RACHAS EN ~40 s»: es el momento de anunciarlo.
* [b]Desvío[/b] o [b]«me bajo antes»[/b]: un viajero pide cambiar de destino.
* [b]Urgencia[/b]: alguien se pone mal y hay que llevarlo al dispensario más cercano, con cuenta atrás.
* [b]Ventanilla[/b]: los turistas se juntan en un lado para mirar y la nave se ladea hasta que les pides que se sienten.
* Si el viaje va tranquilo, alguien cuenta un [b]rumor[/b] que va al [[Cuaderno de hitos|Cuaderno]].

##Viajes largos
* También hay encargos [b]a otro planeta o luna[/b] (piden reputación 10) y [b]a otro sistema[/b] (reputación 25 y la licencia de [b]transporte interestelar de pasajeros[/b], 8.000 cr, que se compra en la terminal).
* En el espacio flotar no marea, pero la ingravidez al miedoso le sienta mal y al turista le encanta. El [b]salto[/b] asusta a casi todos, sobre todo al miedoso.
* Al saltar por un sistema de alta seguridad pasas la [b]aduana[/b]: 60 cr por viajero. Sin licencia, el encargo falla y la guardia te marca.

##Terminales de viajeros
* Cada planeta tiene dos o tres [b]terminales[/b] de pasajeros (una flotante si hay mar): una plataforma de aterrizaje rodeada de salas de espera, con gente esperando, robots de servicio y paneles de salidas. Su tablón tiene más encargos de viajeros, y los viajes entre terminales pagan más.
"""],

["🏘 Pueblos", """
##Puestos de carga que son pueblos
* Todos los puestos de carga de tierra firme son [b]pueblos[/b]: de adobe en los áridos, cañones y volcánicos, polares en la nieve, de madera en los templados y de setas en los pantanos. Cada uno es distinto, con su gente, sus tenderetes y su terminal de contratos ([[Contratos de carga]]). El mineral y las cajas se venden en las ciudades, no aquí.
* En los planetas con mar hay además uno o dos [b]asentamientos flotantes[/b] (Mercado Flotante, Puerto Flotante): islas flotantes que se pisan, con su cantina y su tienda.
* Las bahías de entrega y las cajas del muelle funcionan igual que en cualquier puesto.
* Además de los pueblos, cada planeta tiene sus [[Terminales de viajeros|terminales de viajeros]], solo para pasajeros.
* Entre pueblo y pueblo hay [[Caminos y caravanas|caminos]] por los que van y vienen caravanas.

##Cantina y tienda
* Se entra andando, sin cortes. La [b]cantina[/b] tiene tele de las carreras y tragaperras ([[Carreras y cantina]]).
* La [b]tienda[/b] es la del [b]chatarrero[/b]: compra y vende. Al botín (lo que sacas de estaciones, bases y pecios) le paga más que en ningún otro sitio; por lo demás, menos.
"""],

["⚔ Combate", """
##Armas
F5 | Seguro de las armas: en SEGURO no sale ningún disparo. Quítalo antes de luchar
Clic izquierdo (mantener) | Cañones: disparan hacia donde apunta el morro (con el ratón capturado)
F1 | Láser de combate contra el objetivo fijado
F2 | Lanzar un misil al objetivo fijado
F3 | Fijar al enemigo más cercano
* El HUD dibuja un [b]punto de adelanto[/b] delante de cada nave: apunta ahí para acertarle en movimiento. Hay una pequeña asistencia de puntería.

##Torretas de la IA de a bordo
La Laborer es una carguera: gira mucho más despacio que un caza pirata. No pelea encarando con el morro: pelea con sus dos [b]torretas[/b], y las maneja la [b]IA de a bordo[/b]. Tú pones la nave.
* La [b]dorsal[/b] (en el lomo) dispara a lo que está por [b]encima[/b] de las alas; la [b]ventral[/b] (en la panza), a lo de [b]debajo[/b]. Las dos a la vez solo cuando el pirata está [b]de costado[/b], a la altura de las alas.
* La IA te dice cómo ponerla: «Levante el ala de estribor», «Baje el ala de babor», «Gire, póngamelo de costado». El panel TORRETAS (a la derecha) lo enseña visto desde popa: la franja verde es donde lo tienen las dos.
* Disparan solas a quien te ataca y a los piratas cercanos, y [b]solo con el seguro quitado[/b] ({F5}). Si das bandazos, aciertan mucho menos.
* Delante del morro, el pirata es tuyo: los cañones del clic izquierdo.
* Posada o aterrizando, la ventral se recoge en la panza.
Mayús+F5 | Modo de las torretas: FUEGO LIBRE (cualquier pirata) → SOLO FIJADOS (quien te ataca o fijas tú) → ALTO EL FUEGO
* [b]Modo combate[/b]: con un hostil encima, la nave pone los propulsores de maniobra a plena potencia sola: arranca y frena los giros antes y aguanta mejor la actitud. Sigue sin girar como un caza.
* Los piratas también vuelan con física: tienen inercia, derrapan en los giros cerrados y se pasan de largo. Aprovecha cuando cruzan.

* Tu nave tiene [b]escudo[/b] (se regenera solo), [b]blindaje[/b] y [b]casco[/b]. Si el casco llega a cero, la nave queda destruida y a los pocos segundos reapareces junto a la estación del sistema (o junto a tu casa, si está en ese mismo sistema y marcaste «Reaparecer en mi casa al morir» en el panel {V}).
* Morir no sale gratis: tu carga se queda flotando donde caíste, reapareces con el casco y el blindaje muy tocados y [b]todas las piezas de la nave al 60 %[/b]. Dejarlas a punto cuesta mucho más que reparar a tiempo: mejor retirarse y arreglar la avería (mira [[Averías y reparaciones a bordo]]). Los pilotos nuevos 🌱 conservan la carga y la nave entera.

##Piratas en el aire: emboscadas y guaridas
* Volando [b]bajo[/b] sobre un planeta (menos de 2,5 km del suelo) y lejos de ciudades y pueblos, te pueden [b]emboscar[/b]: cazas piratas salen de detrás de una cresta o del fondo de un cañón, por detrás y a ras de suelo. La IA de a bordo te dice por dónde vienen.
* Es más probable cuanto menos seguro es el sistema, cuanto más vale tu carga, con [b]mal tiempo[/b] y cerca de una [b]guarida[/b]. En los sistemas más seguros (como el de inicio) no hay.
* Para quitártelos de encima: derríbalos (cobras la recompensa y sus [b]restos[/b] caen al suelo, para rebuscar), [b]escóndete[/b] en el relieve o en una tormenta (si te pierden de vista un rato, se van), sube muy alto, o pósate junto a una ciudad o un pueblo.
* Los piratas vuelan con física: siguen el terreno, con alas giran mejor cuanto más rápido van, a poca velocidad entran en pérdida y el viento y las rachas los zarandean.
* [b]Guaridas[/b]: algunas bases del desierto son guaridas piratas (en el mapa, «☠ Guarida pirata»). Si te acercas, su radar te ve y manda una patrulla a por ti, y más cerca están sus antiaéreos. [b]Limpiarla[/b] acaba con la patrulla y con las emboscadas de la zona.
* La torre de control te avisa al salir de su espacio si hay actividad pirata en la región.

##Piratas, recompensas y ley
* Los piratas (drones y cruceros) patrullan algunas zonas. Derribarlos paga [b]recompensa[/b].
* Atacar a quien no debes te marca como [b]criminal[/b] en ese sistema durante un tiempo.
!Antes de meterte en una batalla, mejora el Escudo y el Blindaje en el TALLER y repara en la ciudad.
"""],

["🌊 Mar: pesca, nado y salvamento", """
##Amarizar y nadar
* Pósate ({L}) sobre el mar: la nave flota y se mece con las olas. Amarizada, recarga combustible gratis.
* El oleaje depende del viento: con mar en calma apenas se mueve, y en un [b]temporal[/b] las olas crecen mucho y se llenan de espuma.
* A pie, en el agua profunda el piloto nada; en la poca profundidad camina por el fondo.
C | Nadando: bucear hacia abajo
Espacio | Nadando: subir (si no tocas nada, vuelves a flote)

##Pesca
Necesitas el módulo [b]Red de arrastre[/b] (TALLER del puerto o de la avanzada).
* Busca un banco de peces: aletas y espuma en la superficie, puntos en el radar y la pantalla SONAR, que se abre sola cerca.
* [b]Al arrastre[/b]: pasa por encima del banco a menos de 25 m del agua y entre 15 y 45 m/s. La red cuelga de un cable.
* [b]Al pairo[/b]: amarizado sobre el banco y casi parado (≤ 4 m/s), pesca más despacio.
* Cada pez vive en su sitio: Sardina Estelar cerca de la costa, Atún de Plata en mar abierto templado, Bacalao Polar en mares fríos y Calamar Abisal en las fosas.
* El pescado se vende en el mercado de la ciudad.

##Salvamento
* [b]Náufragos[/b]: balsas naranjas con bengala. Recógelos nadando hasta ellas o amarizando al lado.
* [b]Pecios[/b]: barcos medio hundidos con boyas amarillas; nada hasta cada boya para registrarla.
* [b]Alijos[/b]: cajas escondidas junto a la costa; solo aparecen al escanear ({R}) de cerca.
* Las recompensas se cobran al posarte en una ciudad.
"""],

["☁ Gigantes gaseosos", """
##Para qué sirven
No tienen suelo, pero sí gas: [b]Hidrógeno[/b] arriba y [b]Helio-3[/b] en lo profundo. El Helio-3 te deja saltar el doble de lejos en el mapa galáctico ({F4}).

##Cómo recoger gas
* Instala el módulo [b]Sifón de gas[/b] (solo en el TALLER de las gaseras, las refinerías flotantes). Cada nivel sorbe más rápido.
* Baja despacio entre las nubes (con el sifón abierto hay que ir lento). La pantalla GAS te dice la profundidad, el estado del sifón y la presión.
* Hasta 700 m bajo las nubes sale Hidrógeno; desde 700 m, Helio-3. El fondo está a 1600 m.
* A partir de 450 m la presión daña el casco: el módulo [b]Casco de presión[/b] te deja bajar 350 m más por nivel.

##Vender
* Las [b]refinerías flotantes[/b] (gaseras) compran el gas allí mismo y te reponen combustible barato.
* El Hidrógeno lo paga mejor la refinería y el Helio-3 el astillero.
"""],

["🏍 Speeder S-03", """
##La moto de tu nave
Tu nave lleva un speeder en la bodega para recorrer el planeta a ras de suelo (hasta 200 km/h). Esquiva solo árboles, rocas y edificios.
J | Al pie de la rampa, con la nave posada en un planeta: sacar el speeder. Cerca de la rampa: guardarlo
E | Montar / bajarse
W / S | Acelerar / frenar y marcha atrás
A / D | Girar
Mayús | Turbo
Espacio | Freno
C | Cambiar de cámara
R | Escáner del speeder
Z | Escala del radar y del mapa (750 m a 6 km de radar)
V | Quitar / poner la pantalla de radar y mapa en la HUD

##Pantalla de radar y mapa
* Sobre el manillar va una pantalla: a la izquierda el [b]radar[/b] (tu nave en verde, otros pilotos, cristales, yacimientos, restos, ciudades y bases con su zona de misiles) y a la derecha el [b]mapa[/b] de relieve. Las dos con el morro hacia arriba.
* Abajo te dice siempre a cuánto queda tu nave y hacia dónde, para volver.
* También salen las [[Señales y hitos|señales]] de los hitos, las caravanas y los [[Cavadores|cavadores]]: si uno viene a por ti, avisa con «⚠ CAVADOR A … m».

##Prospección
* [b]Cristales[/b]: alrededor de los yacimientos asoman racimos de cristal del color del mineral. Pasa al lado montado y se recogen solos en la parrilla (máximo 40).
* [b]Sondeo[/b]: dentro de la zona de un yacimiento, casi parado, la sonda se clava unos segundos. Cobras un informe y queda una [b]baliza[/b] de luz para volver luego con la nave a minar.
* Al guardar el speeder ({J}) lo de la parrilla pasa a la bodega.

##Salvamento en tierra
* [b]Restos[/b] de naves estrelladas (humo y llamas): la carga queda desperdigada alrededor en montones de cajas con una luz ámbar; pasa junto a cada uno para registrarlo.
* [b]Zulos[/b] de contrabando enterrados: solo aparecen al escanear de cerca ({R}).
* [b]Ruinas[/b]: cada planeta tiene algunas (un silo, un carguero estrellado, una estación meteorológica) a un paseo en speeder de las ciudades.
* Después de una tormenta salen más restos y zulos ([[El tiempo]]).
"""],

["🧭 Explorar: señales y maravillas", """
##Señales y hitos
Por todos los planetas hay miles de [b]hitos[/b]: naufragios, antenas, campamentos, minas viejas, ruinas antiguas, rarezas geológicas, restos militares, estaciones científicas... Cada sitio es distinto.
* Desde lejos solo captas su [b]señal[/b]: una mancha imprecisa en el radar (de la nave y del speeder), del color de lo que emite (metal, térmica, energía, socorro, mineral, biológica o desconocida). La IA de a bordo te avisa cuando captas una nueva.
* {R} (el escáner) [b]identifica[/b] la más cercana: su nombre, el rumbo y la distancia, y la mancha pasa a ser un punto.
* Al llegar se [b]registra[/b] sola (a pie, en el speeder o con la nave posada cerca) y cobras. Si eres el primero del servidor, cobras una prima y te llevas la ★.
* A pie, junto a la pieza principal, [b]recoges[/b] lo que haya: cada familia de hitos da su botín.

##Cuaderno de hitos
Mayús+R | Abre el Cuaderno: lo que has descubierto, en un mapa del planeta (o de la zona) y en una lista por familias
* Cada hito tiene su ficha, con su bitácora. Los [b]rumores[/b] que cuentan los viajeros también van aquí ([[Pasajeros]]).

##Caminos y caravanas
* Los pueblos de cada planeta están unidos por [b]pistas[/b] de tierra, con postes, mojones, pasarelas en los vados y carteles con el destino y los kilómetros en los cruces.
* Por ellas van y vienen [b]caravanas[/b]: trenes de carga, tractores de orugas con trineos, rovers y carros de colonos. Todos los pilotos las ven en el mismo sitio, salen en el radar y de noche llevan faros. Si te pones delante, se apartan.
* De la ciudad a cada pueblo vuela además un [b]carguero[/b], bajo.
* En el Cuaderno ({Mayús+R}) el mapa enseña las pistas y los pueblos.

##Maravillas
Cada planeta tiene de una a tres [b]maravillas[/b]: formaciones únicas que se ven desde muy lejos.
* [b]Arcos de roca[/b] gigantes en los desiertos y los cañones.
* [b]Geodas[/b] de cristales enormes en los mundos exóticos, que brillan de noche.
* [b]Árboles colosales[/b] de más de cien metros en los templados.
* [b]Géiseres gigantes[/b] en los helados, que entran en erupción cada pocos minutos (todos los pilotos ven la misma).
* [b]Volcanes activos[/b] en los volcánicos, con lava y humo.
* A los [[Pasajeros|turistas]] les encanta pasar cerca.
"""],

["🦣 Fauna y cuevas", """
##Yermones
* Bestias lanudas del tamaño de un elefante que viven en manadas en casi todos los planetas (no en los volcánicos ni en los gaseosos). Pastan y van de un sitio a otro; todos los pilotos ven la misma manada.
* Si te acercas mucho, se alertan y huyen al galope. Luego vuelven poco a poco.

##Esteleros
* Aves grandes (casi cinco metros de alas) que se ponen a [b]volar a la par de tu nave[/b] un rato, de día y dentro de la atmósfera: a poca altura (menos de 700 m) y a velocidad tranquila (hasta unos 250 km/h). Míralas por el cristal de la cabina.
* Se van si aceleras, subes, te posas o viras fuerte.

##Cavadores
* Gusanos acorazados de unos 7 m que viven [b]bajo la arena[/b] de los desiertos y los cañones, en grupos de 2 a 5. Solo asoman la quilla y los tubos de respirar.
* Acuden a las vibraciones: salen de la arena y [b]embisten al speeder[/b], que se desestabiliza. No matan, pero molestan.
* Si les disparas a pie, huyen y se zambullen.
* Algunos [b]guardan los cristales[/b] de un yacimiento: donde se agrupan, suele haber algo debajo. El radar del speeder los enseña ([[Speeder S-03]]).

##Cuevas y tolmos
* En las laderas empinadas de los planetas de roca hay [b]cuevas[/b]. Delante de la boca suele haber un campamento abandonado.
* Se entra andando. Dentro está oscuro: la linterna se enciende sola.
* Al fondo, en su guarida, duerme un [b]tolmo[/b]: una bestia de unos diez metros que [b]guarda un cofre[/b] con un botín importante. Si entras, se despierta: de lejos te lanza [b]piedras[/b] y de cerca da zarpazos y puñetazos. No sale de la cueva.
* Se pelea como en una base: {Clic} disparar, clic derecho apuntar, {R} recargar, {Q} botiquín. Mejor ir en compañía.
* Muerto el tolmo, {E} junto al cofre lo abre. El tolmo y el cofre son de todos: si alguien lo mata y lo saquea, queda así para todos hasta que se reponga.
"""],

["🏁 Carreras y cantina", """
##Circuitos de speeders
* Los planetas de roca tienen uno o dos [b]circuitos[/b] con gradas, puertas, chicanes y arcos. Cerca de uno, una franja arriba te dice cuál es y su récord.
B | Cerca de un circuito (en el speeder o a pie): panel de carreras y apuestas
* [b]Inscribirte[/b]: montado en el speeder y junto a la línea de salida. Cuesta la cuota del circuito, que va a la bolsa de premios.
* [b]Vuelta cronometrada[/b]: gratis, para mejorar tu tiempo y pelear el récord.
* La carrera empieza con un semáforo: salir antes del verde, saltarte una puerta o atajar fuera de la pista penaliza, y un salto imposible te descalifica.
* En carrera el speeder no esquiva solo y los choques frenan de golpe: hay que pilotar.
* Si el circuito lleva un rato parado y hay alguien cerca, la casa monta una carrera de exhibición con pilotos de la zona.

##Apuestas
* Mientras la inscripción está abierta puedes apostar [b]100, 500 o 1000 cr[/b] a un piloto, con la cuota que ves al lado de su nombre. Quien corre no apuesta.

##La cantina «La Última Vuelta»
* En las ciudades, bajo la galería comercial: busca el ascensor [b]CANTINA ▼[/b] (nivel −3).
* Una tele enseña las carreras del sistema con varias cámaras y un locutor. En las [b]máquinas de apuestas[/b] ({E}) apuestas al ganador sin ir al circuito. Si hay gente en la cantina, la casa abre carreras por turnos.
* En la barra, {E}: el camarero te sirve algo (y opina).
* [b]Ruleta[/b] europea (un solo cero), al fondo de la sala.
* [b]Tragaperras «Orbital 5»[/b], en la pared que dice SLOTS: {E} delante de una máquina. Eliges líneas y apuesta por línea, y tiras con {Espacio}. Tiene comodín, tiradas gratis y un bote misterioso.
* En los pueblos, la cantina también tiene tele y tragaperras ([[Pueblos]]).
!Apostar es entretenimiento: a la larga la casa siempre gana un poco.
"""],

["🛰 Estaciones abandonadas", """
##Entrar
H | Con la nave detenida cerca de una estación abandonada: acoplarte y entrar a pie
Dentro todo está oscuro y peligroso, y el traje sellado tiene un límite. Es cooperativo: otros pilotos pueden estar dentro contigo.

##Controles dentro
WASD | Andar · {Mayús} correr · {Espacio} saltar · {C} agacharse
Clic | Disparar el arma equipada
Clic derecho (mantener) | Apuntar con la mira del arma (dispara más preciso)
Mayús (mantener) | Con la mira telescópica del rifle de precisión: contener la respiración
1 / 2 / 3 / 4 o rueda | Cambiar de arma
R | Recargar
Q | Usar un botiquín
Tab o I | Abrir la mochila (equipar armas, usar botiquines, aprender planos, mover, tirar o vender)
E | Usar / abrir: cajas de botín, puertas con tarjeta de acceso, mochilas de otros pilotos
* Sal por la esclusa ({E}) o evacúa en una cápsula para volver a tu nave.
* En la mochila, arrastra objetos para moverlos o juntarlos; clic derecho para más opciones.
* Aquí salen los [b]planos de muebles para casa[/b] del taller.
"""],

["🏜 Bases del desierto", """
##Qué son
En los planetas desérticos y de cañones hay [b]bases enemigas fortificadas[/b] (una o dos grandes por planeta), con guardias, francotiradores en los tejados, alarma y un interior enorme. Se toman a pie, y se puede ir en compañía.
* En el radar del speeder y en la pantalla MAPA salen con un círculo rojo: es su [b]zona de misiles[/b].

##Antiaéreos: no vayas en nave
* Las baterías antiaéreas [b]nunca se apagan[/b], ni siquiera con la base limpia.
* A unos 4,5 km la IA de a bordo te avisa de que te tienen en el radar de tiro; a unos 3,2 km disparan misiles (como mucho dos a la vez, y tres te tumban). Por encima de unos 2,6 km de altura no te alcanzan.
* Una nave posada a menos de 1,5 km también recibe misiles.
!Posa la nave lejos, saca el speeder ({J}) y acércate a ras de suelo; el radar del speeder te enseña la zona.

##Combate a pie
A menos de 1,5 km de la base, bajado de la nave y del speeder, sacas el arma y aparece el HUD de combate (vida, munición, alarma).
Clic izquierdo | Disparar
Clic derecho (mantener) | Apuntar. Con el [b]rifle de precisión[/b], mira telescópica
Rueda | Con el rifle apuntado: segundo aumento de la mira. Si no, cambiar de arma
Mayús (mantener) | Con la mira telescópica: contener la respiración unos segundos para que no tiemble
1 / 2 / 3 / 4 | Cambiar de arma
R | Recargar
Q | Botiquín
E | Revisar la mochila de un caído (se abre al lado de la tuya: clic para coger, arrastra lo tuyo para dejarlo) · entrar por la compuerta de la base
* Todos llevan un [b]rifle de precisión[/b] desde el principio: un tiro a la cabeza hace el doble de daño. Desde la cadera es muy impreciso: apunta.
* Los guardias patrullan y [b]oyen los disparos[/b]: si te descubren suena la sirena y toda la base se pone en alerta. Un borde rojo en la pantalla te dice de dónde te disparan.
* Si caes, tu mochila queda en el suelo; tú o un compañero la podéis recoger.

##El interior
* Junto a la compuerta principal pulsa {E} para entrar. Dentro se juega como una [[Estaciones abandonadas|estación abandonada]]: pasillos colosales, enemigos, cajas de botín y un comandante.
* Al salir apareces a pie delante de la compuerta.

##Limpiarla y saquearla
* Una base queda [b]limpia[/b] cuando no queda nadie en pie, ni fuera ni dentro. Entonces tienes un rato para saquearla antes de que la desmantelen.
* Después la facción [b]se muda[/b]: al poco aparece otra base en otro punto del planeta, y la radio lo cuenta.
* Aquí salen los [b]planos de muebles para la nave[/b] del taller.
"""],

["🚶 A pie", """
##Moverse
W A S D | Andar (también con las flechas)
Mayús | Correr
Espacio | Saltar
C o Ctrl | Agacharse
P | Cambiar entre 1ª y 3ª persona
E | Usar lo que tienes delante (puertas, consolas, asiento, cajas…)
H | Levantarte del asiento y volver a los mandos (también desde cualquier sitio de la nave)
E | Con la nave posada en un planeta: salir o entrar por la puerta o el portón de carga (si la rampa está cerrada, pulsa RAMPA en el panel de la pared). Desde fuera, {E} o {H} junto a la nave para embarcar
F | En el hangar de una ciudad: bajarte de la nave / subir a ella
L | Encender o apagar la linterna
F9 | Opciones de vídeo
O | Probador: cambiar tu ropa, prenda a prenda (casco, pechera, botas, capa…)

##Dentro de las naves de otros
Puedes entrar de visita en la nave de otro jugador: acércate a su escotilla o portón y pulsa {E}.
* Si el dueño despega, [b]viajas de pasajero[/b]: no te echa. Si salta a otra estrella, vuelves a los mandos de tu nave, que salta a su lado. Si la mete en el almacén de una ciudad, la tuya queda guardada en el mismo almacén.
* Si te bajas lejos de donde dejaste tu nave, ella te espera posada a tu lado.
* Dentro os veis moveros los dos, y puedes reparar su nave con tus componentes si sois del mismo escuadrón ([[Averías y reparaciones]]).
"""],

["🛠 Mejoras de la nave", """
##El TALLER (en el mercado de la ciudad)
Cada módulo tiene varios niveles (los puntos ●○). Verás el efecto antes de pagar.
* [b]Láser de minería[/b]: extrae más rápido.
* [b]Bodega ampliada[/b]: más espacio y más peso de carga.
* [b]Motor de crucero[/b]: llegas antes a los sitios.
* [b]Blindaje reforzado[/b] y [b]Escudo ampliado[/b]: aguantas más en combate.
* [b]Cámara frigorífica[/b] y [b]Contención de mercancías peligrosas[/b]: para contratos especiales.
* [b]Depósito ampliado[/b]: más combustible, más saltos seguidos.
* [b]Colector de agua[/b]: repostar en rasante sobre el mar.
* [b]Red de arrastre[/b]: pescar.
* [b]Sifón de gas[/b] y [b]Casco de presión[/b]: trabajar en los gigantes gaseosos.

##Qué vende cada taller
Refinería | Láser de minería
Astillero | Bodega, motor, blindaje, cámara frigorífica, contención, depósito, colector y las obras de robustez
Puerto | Casi todo: láser, bodega, motor, blindaje, escudo, frigorífica, contención, depósito, colector y red
Avanzada | Blindaje, escudo, depósito y red de arrastre
Gasera | Sifón de gas, casco de presión y depósito
* Lo que una ciudad no vende ni sale en su TALLER: búscalo en otra ciudad o en «Gremio y mercado», donde otros pilotos venden lo que fabrican.

##El ASTILLERO
Amplía la bodega y hace tres obras que vuelven la nave más robusta ([[Averías y reparaciones]]).
* Botón [b]Pintura[/b]: compra libreas para la nave (también pintan el speeder). Cambiar entre las que ya tienes es gratis, pero solo en un astillero.
* No vende naves: todos los pilotos vuelan la misma y la mejoran con módulos y piezas fabricadas.
"""],

["🧰 Averías y reparaciones", """
##Averías y reparaciones a bordo
F8 | A pie, dentro o junto a tu nave: escáner de circuitos (marca lo roto a través de las paredes)
E | Junto al registro de una pieza rota, o al lado de un cable cortado: repararlo
* Un golpe que pasa escudo y blindaje rompe algo concreto: una pieza (con su síntoma: la nave tira hacia un lado, el escudo no recarga…) o un cable o tubería.
* Reparar pide los [b]componentes[/b] de la ficha de la pieza: [[Placa de casco]], [[Bobina conductora]], [[Filtro]], [[Inyector]] o [[Celda de energía]]. Se gastan al terminar. Si te alejas o vuelves a los mandos, se deja sin gastar nada.
* Lo de dentro se repara por sus registros; lo de las góndolas, pilones, lomo y panza, rodeando la nave posada. En vuelo, al bajarte a pie la nave se queda aparcada.
* Con el escáner, [b]azul[/b] es lo que funciona, [b]rojo[/b] lo averiado y [b]ámbar[/b] lo gastado (funciona, pero tocado). Mira una pieza y pulsa {E} para ver su ficha: fabricante, modelo y por dónde se abre.
* A mano la pieza queda al [b]100 %[/b], y solo pagas los componentes: cuesta la cuarta parte que en el taller. También sirve para repasar las piezas gastadas que deja el taller o un derribo.
* Los componentes se fabrican en tu [[Taller de fabricación|taller]] ({N}) o se compran en el [[Taller de fabricación|Gremio y mercado]] de las ciudades, y se guardan en el inventario del taller, que va contigo a todas partes. Ten siempre unos de repuesto: una avería lejos de una ciudad se arregla en el sitio.
* Puedes reparar la nave de un [b]compañero de escuadrón[/b] estando dentro de visita, con tus propios componentes.

##Taller de la ciudad o a mano
* En el [[El TALLER (en el mercado de la ciudad)|taller de cualquier ciudad]], [b]Reparar[/b] arregla también los sistemas, pero cobra [b]4 veces[/b] lo que valen sus componentes y deja cada pieza al [b]80 %[/b] (gastada, en ámbar con el escáner). Al 100 % solo se dejan a mano: no hay nada como hacerlo uno mismo.
* El taller es para quien tiene prisa y créditos; a mano sale por la cuarta parte y la pieza queda mejor.

##Si te derriban
* La nave reaparece funcionando pero [b]gastada entera[/b]: [b]todas[/b] sus piezas al [b]60 %[/b], sin margen para el siguiente golpe. Morir siempre sale más caro que reparar lo que te rompieron (los pilotos nuevos 🌱 se libran).
* Por eso, con una avería grave, [b]retírate y repara[/b]: dejarse matar para tener la nave nueva no funciona.

##Que la nave aguante más
* Si el reactor no arranca (baterías muertas), a los 30 s salta el arranque de emergencia.
* En el [[El ASTILLERO|astillero]] hay tres obras que hacen la nave más robusta: anillo de datos, radiador dorsal y segunda alimentación de góndolas.
* El cuadro de distribución (página CUADRO en las pantallas de la cabina) deja abrir disyuntores y cambiar prioridades: decides qué se apaga primero si falta potencia.
"""],

["🏠 Casa y decoración", """
##Comprar una parcela
V | Caminando por la superficie de un planeta (fuera de la nave): abre el panel de vivienda
* El panel te dice si el sitio vale y cuánto cuesta. Cualquier punto del planeta puede ser una parcela.
* La casa se asienta en el terreno: se allana el suelo bajo ella (con un talud alrededor) y desaparecen los árboles, las rocas y la hierba de la parcela.
* [b]Elegir el sitio desde arriba[/b] abre una vista cenital (hasta 150 m de ti) para colocarla con precisión:
Ratón | Mover la casa sobre el terreno (verde = vale, rojo = no, con el motivo)
Rueda o Q / E | Girarla (con {Mayús}, de grado en grado; R la endereza)
Ctrl + rueda o + / - | Subir o bajar la cámara
WASD | Desplazar la cámara
Clic izquierdo o Intro | Fijar el sitio y volver al panel para reclamarlo (o mudar tu casa allí)
Clic derecho o Esc | Salir sin cambiar nada
* Desde el mismo panel puedes [b]mudarte[/b] o [b]derribar[/b] (se pulsa dos veces; derribar no tiene vuelta atrás).
* Tu casa aparece en rosa en la pantalla DESTINOS para volver fácil.

##Decorar
B | Cerca de tu casa (o dentro de tu nave): modo decoración y catálogo
Clic izquierdo | Colocar la pieza (silueta verde = cabe, roja = no)
Q / Z o rueda | Girarla (con {Mayús}, de grado en grado)
G | Mover la pieza que miras
X | Quitar la pieza que miras
Clic derecho o Esc | Cancelar / salir
* Los muebles y adornos se compran en las tiendas de la galería comercial ([[Ciudad a pie: subte y tiendas|Ciudad a pie]]).
* En una casa de varias plantas, {B} amuebla la planta en la que estás.

##Construir pieza a pieza
En el panel de vivienda ({V}), elige el estilo [b]«Parcela vacía (obra propia)»[/b] y levántate la casa a mano: suelos, paredes (lisas, con puerta o con ventana), escaleras, columnas, tejados, barandillas, vallas, toldos..., sobre una rejilla de 3 m y por plantas.
J | En tu parcela, a pie: modo obra (otra vez {J} abre la paleta de piezas)
Clic izquierdo | Poner la pieza (verde = cabe, roja = no)
Q / Z o rueda | Girarla (con {Mayús}, de grado en grado las piezas sueltas)
RePág / AvPág | Subir o bajar de planta
G · X | Mover · quitar la pieza que miras
Clic derecho o Esc | Cancelar / salir
* Una pared se apoya en un suelo o en la pared de debajo, y la escalera ocupa dos celdas.
* Las piezas se pagan con el material del [[Almacén de casa|almacén de casa]]. Al quitar una te devuelven la mitad.
* Desde el panel de vivienda puedes dar [b]llaves de obra[/b] a otro piloto o a tu escuadrón para que te ayuden: lo que ellos ponen sale de la bodega de su nave.

##Almacén de casa
K | Cerca de tu casa, a pie: pasar mineral entre la bodega de la nave y el almacén
E | En el almacén: guardar una caja refinada que llevas en brazos, o coger la de arriba
* Cada unidad de mineral es de un [b]lote[/b] con nombre propio y cinco atributos: Pureza, Dureza, Conductividad, Energía y Estabilidad. Un lote dura de 6 a 21 días y se agota. El sondeo con el speeder revela el lote de un yacimiento antes de minarlo.

##Taller de fabricación
N | Cerca de tu casa, a pie: abrir el taller (o el botón «Taller» del almacén)
* ¿De dónde sale cada material? Mira la [[Wiki de materiales]], con buscador.
* Con el mineral del [[Almacén de casa|almacén]] y las cajas refinadas de casa se hacen [b]componentes[/b] (mira [[Cómo empezar a fabricar]]); con componentes, [b]piezas de nave[/b] (láser, motor, blindaje, escudo, depósito, casco de presión) y [b]consumibles[/b].
* La calidad sale de los lotes que eliges. Con el prototipo en el banco puedes [b]experimentar[/b]: cada punto es una tirada que ves antes de pulsar, y el fallo crítico lo rompe.
* Fija un buen prototipo como plano para fabricar copias en serie.
* Una pieza montada suma a su módulo, pero se gasta: repárala con un componente.
* En el mercado de cualquier ciudad, el botón [b]Gremio y mercado[/b]: encargos del Gremio de Forjadores, piezas de otros pilotos y vender lo tuyo.

##Muebles fabricados
* Hay un plano por familia de muebles (iluminación, almacenaje, bodega de nave…). Al fabricar eliges el [b]modelo[/b], y el mineral que pide depende de su tamaño. Se empieza sabiendo el de iluminación.
* El mueble va al inventario de decoración con su calidad (★ en la lista). Colocado, da una [b]mejora[/b] según su familia; los de tienda no dan nada.
* En casa: taller (puntos de experimentación), luz y tecnología (éxito al experimentar), almacenaje (capacidad del almacén), descanso (serie más rápida) y prestigio (reputación de fabricante).
* En la nave: bodega (capacidad), enfermería (botiquines), puente (alcance del detector), cocina y camarote (desgaste de las piezas) y ambiente (el humor de la IA de a bordo).
* Cuenta el material × la calidad, con rendimientos decrecientes: un poco de todo rinde más que muchas piezas de lo mismo. La pestaña [b]Mejoras de los muebles[/b] del taller enseña lo que tienes.
* Los planos de casa salen en las estaciones abandonadas; los de nave, en las bases del desierto; en los pecios y en el gremio, de todo.
"""],

["🚇 Ciudad a pie: subte y tiendas", """
##El subte
* En la bahía del hangar hay una puerta de ascensor. Entra y pulsa {E} para bajar a la estación.
* Dentro del tren pulsa {E} para elegir destino (también con las teclas {1}, {2}…): [b]Zona comercial[/b] o [b]Muelles[/b]. El tren viaja de verdad por el túnel.

##La galería comercial
Doce tiendas: ropa, decoración para casa y decoración para la nave.
E | Sobre una pieza expuesta: comprarla
E | Sobre un maniquí: probarte ese conjunto (gratis) y comprarlo por prendas o entero, con descuento
E | Sobre el vendedor: ver todo lo de la tienda
O | En cualquier momento a pie: vestirte con la ropa que ya tienes
"""],

["💬 Chat entre pilotos", """
##Hablar con los demás
* [b]Local[/b]: todo el sistema en el que estás.
* [b]Cerca[/b]: los que tienes a menos de 5 km. Lo que dicen sale también como bocadillo sobre su nave o sobre ellos si van a pie.
* [b]Comercio[/b]: toda la galaxia, para comprar y vender. Un mensaje cada 30 segundos.
* [b]Privado[/b]: a un piloto por su nombre. Si no está conectado, lo verá al entrar.
* [b]Ayuda[/b]: toda la galaxia, para preguntar. Los pilotos nuevos llevan 🌱 delante del nombre y los que ya han ayudado a alguno, 🧭. Si eres nuevo, el chat se abre en este canal.
Lo dicho se conserva: al volver ves lo último del sistema, de comercio, de ayuda y tus privados.

##Teclas
Intro | Abrir el chat · enviar (Intro con el campo vacío lo cierra)
Esc | Cerrar el chat
Tab | Cambiar de canal (con el chat abierto)
Clic en un nombre | Escribirle en privado

##Comandos
/p Nombre texto | Mensaje privado
/r texto | Responder al último que te escribió
/l · /cerca · /com · /a texto | Decirlo en ese canal (/a es Ayuda; sin texto, cambia a ese canal)
/gracias Nombre | Si eres piloto nuevo: agradecer a quien te ha ayudado (le llega un premio y la marca 🧭)
/ignorar Nombre · /designorar Nombre | Dejar de ver (o volver a ver) a alguien
/reportar Nombre | Avisar a los administradores
"""],

["👥 Escuadrón, fichas y amigos", """
##Escuadrón
* Hasta [b]5 pilotos[/b] con un líder. Fija la nave de otro piloto y pulsa [b]Invitar[/b], o escribe /invitar Nombre en el chat.
* Tus compañeros llevan un [b]rombo azul[/b] en el HUD (dorado el líder) con su distancia, aunque estén lejos; los que están en otro sistema salen en la lista con el nombre del sistema y en el mapa.
* [b]Formación[/b]: el líder la pide y los demás se colocan solos en V detrás de él. Tocar los mandos te suelta; /formar te vuelve a meter.
* /g texto habla solo al escuadrón, estéis donde estéis.

##Fichas
* Al fijar la nave de un piloto ves su ficha: nave, reputación, escuadrón y cuándo se le vio por última vez. Nunca su dinero ni su carga.

##Amigos
* /amigo Nombre lo apunta. Cuando él también te añade, veis si el otro está conectado y en qué sistema, y os avisa al conectarse.
* En el panel {F6}, [b]Ir[/b] abre el mapa con su sistema elegido, listo para saltar.

##Teclas y comandos
F6 | Panel de escuadrón y amigos
/invitar Nombre · /aceptar · /rechazar | Invitar a tu escuadrón · responder a una invitación
/salir · /expulsar Nombre · /lider Nombre | Dejar el escuadrón · echar a alguien · pasar el mando
/formar | Pedir la formación (el líder) o volver a ella
/g texto | Hablar al escuadrón
/ficha Nombre | Ver la ficha de un piloto
/amigo Nombre · /desamigo Nombre · /amigos | Añadir · quitar · ver los amigos
"""],

["🤝 Comercio entre pilotos", """
##Intercambio
* Fija la nave de otro piloto y pulsa [b]Comerciar[/b] (o en su ficha, o /comerciar Nombre). Hay que estar a menos de [b]50 m[/b], o posados los dos en la misma ciudad.
* En la ventana pones lo que quieras: [b]créditos[/b], objetos de la mochila, [b]mineral[/b] de la bodega y [b]cajas[/b] sin contrato de tu bodega. A la derecha ves lo que pone el otro, con el detalle de cada caja.
* Cuando estés conforme, [b]Listo[/b]. Cualquier cambio quita los Listo de los dos. Con los dos listos, [b]Confirmar[/b]: si el otro cambia algo en el último segundo, tu confirmación no vale y tienes que volver a mirar.
* O pasa todo o no pasa nada: si alguien se desconecta, salta o muere, la mesa se cierra sin mover nada. Lo que recibes tiene que caberte (mochila, bodega de mineral y bodega de cajas).

##Cajas de mano en mano
* Con una caja en brazos y a pie, /darcaja Nombre (o [b]Dar caja[/b] en su ficha) se la tiende a un piloto que esté a tu lado; él decide si la coge.
* Para que otro te deje cajas en la bodega, dale permiso: /permiso Nombre. Él, con la caja en brazos junto a tu nave, /cargaen TuNombre. La caja pasa a ser tuya.

##Encargos de transporte
* En la terminal de un puesto, pestaña [b]Encargar[/b], con tu nave posada allí: eliges cajas de tu bodega, destino y pago. Las cajas bajan al muelle y el pago queda [b]en garantía[/b].
* Otro piloto lo ve en el tablón (👤) y lo acepta como cualquier contrato. Cobra al dejar cada caja en la bahía del destino, y tu caja te espera en el muelle de allí.
* Si nadie lo acepta en 2 horas, lo retiras, lo abandonan o se pasa de plazo, lo que no se ha ganado vuelve a tu cuenta, aunque estés desconectado.

##Comandos
/comerciar Nombre · /cancelar | Proponer un intercambio · cerrar la mesa
/darcaja Nombre | Darle la caja que llevas en brazos
/permiso Nombre · /quitapermiso Nombre | Dejar (o no) que cargue en tu bodega
/cargaen Nombre | Dejar la caja en brazos en la bodega de su nave
"""],

["🏢 Tu empresa de transporte", """
##De transportista a empresario
* En la terminal de contratos de un puesto, pestaña [b]Empresa[/b]. Fundarla pide [b]reputación 30[/b] y [b]15.000 cr[/b].
* Contratas [b]pilotos[/b] (6.000 cr cada uno, hasta 8) que cobran [b]300 cr por hora[/b] de sueldo, trabajes tú o no.
* A cada piloto le das una [b]ruta[/b] entre un puesto que produce una mercancía y otro que la consume, y la hace solo, viaje tras viaje, aunque estés desconectado. Cada viaje lleva su tiempo de carga y descarga.
* Cada viaje cobra el 35 % de lo que pagaría un contrato de esa ruta, y repone las existencias del puesto de destino.
* Cuanto menos seguro es un sistema de la ruta, más [b]riesgo[/b]: los piratas pueden quedarse la carga y ese viaje no cobra.
* Lo ganado se guarda en la caja de la empresa hasta que lo cobras en una terminal de contratos. Los sueldos salen de esa caja: si se queda en negativo, al cobrar pagas la deuda.
!Echa cuentas antes de contratar: un piloto en una ruta corta y segura tiene que ganar más que su sueldo.
"""],

["🚚 Misiones de grupo y botín", """
##Contratos de escuadrón y convoyes
* En la terminal de un puesto, marca [b]Aceptar para el escuadrón[/b]: cuentan los compañeros que tengan la nave en el puesto. La carga se mide con lo que cargáis todos y las cajas van directamente a vuestras bodegas (las que no caben os esperan en el muelle). [b]Amárralas antes de despegar[/b].
* Cualquiera del escuadrón puede cargar y entregar cualquier caja del contrato. Al terminar, la paga y la reputación se reparten [b]a partes iguales[/b] o [b]por cajas entregadas[/b]: lo elige el líder (botones en «Mis contratos»). Cada uno recibe su recibo, aunque esté desconectado.
* Los [b]convoyes[/b] 🚚 son contratos de muchas cajas pesadas, más de lo que lleva una sola nave, y pagan bastante mejor. Solo los acepta un escuadrón con al menos [b]2 pilotos[/b] en el puesto.

##Desguace a dos
* A veces un [b]carguero pesado[/b] 🏗️ se parte tierra adentro. Cada sección necesita a dos a la vez: uno [b]a pie en la junta[/b] (luz roja) que corta, y otro en el [b]amarre[/b] (anillo azul) que sostiene, con el [b]speeder[/b] o con la [b]nave posada[/b] al lado. Uno solo no puede hacer las dos cosas.
* Cada uno se lleva su botín, y la paga del desguace se reparte entre los dos y sus compañeros de escuadrón que estén en el sistema.

##El contenedor de botín
* Si te derriban, tu mineral y tus cajas propias (no las de un contrato) caen en un [b]contenedor cerrado con clave[/b] donde caíste. Flota [b]2 horas[/b]; en {F7} ves su clave y dónde está (su [b]GPS[/b]), también desde otro sistema.
* Tú lo abres sin clave y [b]eliges[/b] qué pasa a tu bodega (lo que te quepa); lo demás sigue flotando.
* Cualquier otro se lo puede [b]llevar entero y cerrado[/b] (botón [b]BOTÍN[/b] en la vista general). Entonces el GPS se apaga. Si sabe la clave (porque se la dijiste) lo abre como tú. Si lo [b]suelta[/b], vuelve a emitir: así se cobra un rescate.
* En [b]alta seguridad[/b] llevarse carga ajena es delito y la guardia te marca. Con carga ajena a bordo, la aduana de las ciudades no te deja comerciar, salvo en los sistemas sin ley (seguridad menor de 0,5). Si cae quien lo lleva, cada contenedor cae por su cuenta.

##Escoltas
* {F7}, pestaña Escoltas: [b]pide escolta[/b] (destino y pago, que queda en garantía) o [b]acepta[/b] la de un mercante que esté cerca (a menos de 5 km). Si los dos voláis, te pones en formación con él.
* Al llegar el mercante al puesto de destino, la escolta cobra la parte de la carga que llegue (toda, todo; la mitad, la mitad) si está a su lado. Si el mercante cae, no cobra. Si el mercante cancela, cobra el 30 %.
* La radio y las noticias cuentan los convoyes, las escoltas y los desguaces, con los nombres de quien los hizo.

##Comandos
F7 · /contenedores · /escoltas | Panel de misiones
/soltar K123 | Soltar un contenedor ajeno que llevas
/clave K123 1234-AB | Abrir un contenedor con su clave
"""],

["📻 Radio, voces y ajustes", """
##Voces de a bordo
* [b]La radio[/b]: una emisora para todos, con noticias en directo de lo que pasa en el mundo y música. En las ciudades suena por los altavoces.
* [b]La IA de la nave[/b]: comenta lo que haces… con bastante sarcasmo.
* [b]La torre de control[/b]: te da pista y permiso para despegar ({Ctrl+T}).

##Teclas
T | Encender / apagar la radio de la nave
Mayús+T | Mandar una dedicatoria a la radio (una cada diez minutos). {Intro} envía, {Esc} cancela
Ctrl+T | Llamar a la torre de control
M | Silenciar / activar la música de fondo
[ / ] | Bajar / subir el volumen de la música
F9 | Opciones de vídeo: perfiles, sincronía vertical, escalado, antialiasing, sombras y contador de fps
F10 | Filtros de imagen y ajustes de la radio (los administradores abren el editor de mapa)
F11 | Pantalla completa
Ctrl+P | Modo foto: cámara libre sin HUD, con ajustes de color, zoom y desenfoque; clic o Intro dispara y la foto va a Imágenes/Open Void
I | Mochila
Mayús+I | HUD limpio / completo
"""],

["⌨ Todas las teclas", """
##Volando
Ratón | Cabeceo y guiñada
W / S · A / D | Adelante/atrás · alabeo
Q / E · Espacio / Ctrl | Lateral · subir/bajar
Mayús · X | Postcombustión · freno
B · V · N · G · J | Modo de vuelo · desacoplado · crucero · G-safe · nivelar
Y | Asistencia atmosférica (realista / asistido)
+ / − | Limitador de velocidad
L | Despegar / posarse
R · Mayús+R | Escáner (también identifica señales) · Cuaderno de hitos
5 · 6 / 7 | Con viajeros: anuncio · sí / no a lo que piden
U | Visor del cristal
C | Cabina / exterior
Tab | Ratón libre / capturado
H | Levantarse / bajar al hangar / acoplarse a una estación
F1 · F2 · F3 · F5 | Láser o minar · misil · enemigo más cercano · seguro de armas
Clic izquierdo | Cañones (ratón capturado) · fijar objetivo (ratón libre)
F4 · K | Mapa galáctico (fijar rumbo) · palanca de salto
F6 | Escuadrón y amigos
F7 | Misiones: contenedores y escoltas

##A pie
W A S D · Mayús · Espacio · C | Andar · correr · saltar · agacharse/bucear
E · F · H | Usar y salir por la rampa · bajar/subir en el hangar de una ciudad · levantarse/mandos
L | Linterna
P · O | 1ª/3ª persona · probador de ropa
Y · R · G · Q | Estibar caja · amarrar · transpaleta · girar caja
Clic · clic derecho · R · Q | Con arma: disparar · apuntar · recargar · botiquín
1 – 4 · rueda | Cambiar de arma
F8 | Escáner de circuitos de la nave
V · B · K · N | Vivienda · decorar · almacén de casa · taller
J | Sacar / guardar el speeder (junto a la rampa) · modo obra (en tu parcela)
B | Cerca de un circuito: carreras y apuestas
E | Junto a un viajero, con la nave posada: hablar con él

##Siempre
Intro | Chat (Tab cambia de canal)
T · Mayús+T · Ctrl+T | Radio · dedicatoria · torre
M · [ · ] | Música: silencio, volumen − y +
I · Mayús+I | Mochila · HUD limpio o completo
F9 · F10 · F11 | Opciones de vídeo · filtros · pantalla completa
Mayús+F9 | Controles y sonido: cambiar las teclas, el ratón, el gamepad y el volumen
Ctrl+P | Modo foto
F12 | Esta ayuda
Esc | Cerrar paneles
"""],

# La wiki con buscador (AyudaMateriales.gd). Los enlaces van por nombre
# ([[...]]), asi que el orden ya no importa; se deja al final por costumbre.
["📚 Wiki de materiales", WIKI],

# Los hitos, la guia y la proteccion del piloto nuevo (server/novato.js).
["🏅 Tus hitos", HITOS],
]
