class_name LoginPanel
extends PanelContainer

const UIStyle = preload("res://scripts/UIStyle.gd")
# Fondo a pantalla completa mientras se entra: una foto del propio juego
# sacada con el modo foto (Ctrl+P).
const FONDO := "res://assets/ui/fondo_login.webp"

var title_label: Label
var name_input: LineEdit
var pass_input: LineEdit
var status_label: Label
var login_button: Button

func _ready() -> void:
	name = "LoginPanel"
	UIStyle.modal(self)
	add_to_group("login")
	mouse_filter = MOUSE_FILTER_STOP
	custom_minimum_size = Vector2(440, 410)
	
	# A la derecha, sobre el cielo del fondo: la nave de la foto queda a la
	# izquierda, a la vista.
	anchors_preset = Control.PRESET_CENTER
	anchor_left = 0.73
	anchor_top = 0.5
	anchor_right = 0.73
	anchor_bottom = 0.5
	offset_left = -220
	offset_top = -205
	offset_right = 220
	offset_bottom = 205

	_pon_fondo.call_deferred()
	_build_ui()
	_connect_signals()
	_autofill_credentials()
	# Los mandos de vuelo capturan el raton al arrancar, y con el login
	# delante habia que pulsar Tab para poder escribir. Se suelta aqui y se
	# vuelve a capturar al entrar.
	_captura_vuelo(false)


func _captura_vuelo(on: bool) -> void:
	var fc := get_tree().current_scene.get_node_or_null("FlightControls") if get_tree().current_scene else null
	if fc and fc.has_method("_set_capture"):
		fc._set_capture(on)
	elif DisplayServer.get_name() != "headless":
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if on else Input.MOUSE_MODE_VISIBLE

# El fondo va justo detras del panel, como hermano suyo en el HUD (el panel
# sigue en CanvasLayer/HUD/LoginPanel, donde lo buscan los bancos), y se va
# con el.
func _pon_fondo() -> void:
	var padre := get_parent()
	if padre == null or not is_inside_tree():
		return
	var tex := load(FONDO) as Texture2D
	if tex == null:
		return
	var fondo := TextureRect.new()
	fondo.name = "Fondo"
	fondo.texture = tex
	fondo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	fondo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	fondo.mouse_filter = Control.MOUSE_FILTER_STOP
	padre.add_child(fondo)
	padre.move_child(fondo, get_index())
	fondo.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	tree_exiting.connect(fondo.queue_free)
	# Un velo suave para que el panel no compita con las nubes.
	var velo := ColorRect.new()
	velo.color = Color(0.0, 0.03, 0.06, 0.28)
	velo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fondo.add_child(velo)
	velo.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


func _build_ui() -> void:
	# Aplicar tema sci-fi
	var panel_sb = UIStyle.panel(UIStyle.COL_PANEL_BG_SOLID, UIStyle.COL_BORDER_BRIGHT, 8)
	add_theme_stylebox_override("panel", panel_sb)

	var margin = MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 24)
	margin.add_theme_constant_override("margin_right", 24)
	margin.add_theme_constant_override("margin_top", 20)
	margin.add_theme_constant_override("margin_bottom", 20)
	add_child(margin)

	var vbox = VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 14)
	margin.add_child(vbox)

	# Encabezado
	title_label = Label.new()
	title_label.text = "RED DE AUTENTICACIÓN ESTELAR"
	title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title_label.add_theme_color_override("font_color", UIStyle.COL_CYAN)
	title_label.add_theme_font_size_override("font_size", 19)
	vbox.add_child(title_label)

	var subtitle = Label.new()
	subtitle.text = "Escribe tu nombre de comandante y tu contraseña:"
	subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	subtitle.add_theme_color_override("font_color", Color(0.7, 0.8, 0.9))
	subtitle.add_theme_font_size_override("font_size", 13)
	vbox.add_child(subtitle)

	vbox.add_child(_fila_idioma())

	vbox.add_child(HSeparator.new())

	# Campo 1: Nombre de Piloto
	var lbl_name = Label.new()
	lbl_name.text = "Nombre de Piloto / Comandante:"
	lbl_name.add_theme_color_override("font_color", Color(0.8, 0.9, 1.0))
	lbl_name.add_theme_font_size_override("font_size", 13)
	vbox.add_child(lbl_name)

	name_input = LineEdit.new()
	name_input.placeholder_text = "Ej: Comandante_Nova"
	name_input.custom_minimum_size = Vector2(0, 36)
	name_input.max_length = 24
	_style_input(name_input)
	vbox.add_child(name_input)

	# Campo 2: Contraseña
	var lbl_pass = Label.new()
	lbl_pass.text = "Contraseña de Acceso:"
	lbl_pass.add_theme_color_override("font_color", Color(0.8, 0.9, 1.0))
	lbl_pass.add_theme_font_size_override("font_size", 13)
	vbox.add_child(lbl_pass)

	pass_input = LineEdit.new()
	pass_input.placeholder_text = "••••••••"
	pass_input.secret = true
	pass_input.custom_minimum_size = Vector2(0, 36)
	pass_input.max_length = 32
	_style_input(pass_input)
	vbox.add_child(pass_input)

	# Mensajes de Estado
	status_label = Label.new()
	var red = get_node_or_null("/root/NetworkManager")
	status_label.text = tr("Servidor: ") + (str(red.server_url) if red else "ws://127.0.0.1:8080")
	status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	status_label.add_theme_color_override("font_color", Color(0.4, 0.8, 1.0))
	status_label.add_theme_font_size_override("font_size", 12)
	status_label.autowrap_mode = TextServer.AUTOWRAP_WORD
	vbox.add_child(status_label)

	# Botón de Login
	login_button = Button.new()
	login_button.text = "🚀 INGRESAR / REGISTRARSE"
	login_button.custom_minimum_size = Vector2(0, 42)
	_style_button(login_button)
	vbox.add_child(login_button)

	# La guia para nuevos jugadores (AyudaJuego.gd, la monta MainManager).
	var ayuda_button = Button.new()
	ayuda_button.text = "❓ CÓMO SE JUEGA (AYUDA)"
	ayuda_button.custom_minimum_size = Vector2(0, 34)
	_style_button(ayuda_button)
	ayuda_button.pressed.connect(func():
		var ayuda = get_node_or_null("/root/Main/AyudaJuego")
		if ayuda:
			ayuda.abre(0))
	vbox.add_child(ayuda_button)

	var salir_button = Button.new()
	salir_button.text = "⏻ SALIR DEL JUEGO"
	salir_button.custom_minimum_size = Vector2(0, 34)
	_style_button(salir_button)
	salir_button.pressed.connect(func(): preload("res://scripts/Salida.gd").cierra(get_tree()))
	vbox.add_child(salir_button)

	# La version publicada, para que un tester sepa con cual juega al avisar
	# de un fallo (ver scripts/Paquetes.gd).
	var paquetes = get_node_or_null("/root/Paquetes")
	if paquetes:
		var lbl_version = Label.new()
		lbl_version.text = tr("versión ") + str(paquetes.version)
		lbl_version.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		lbl_version.add_theme_color_override("font_color", Color(0.5, 0.6, 0.7))
		lbl_version.add_theme_font_size_override("font_size", 11)
		vbox.add_child(lbl_version)

# Español / English: los nombres van sin traducir, cada uno en su idioma.
func _fila_idioma() -> Control:
	var fila := HBoxContainer.new()
	fila.alignment = BoxContainer.ALIGNMENT_CENTER
	fila.add_theme_constant_override("separation", 8)
	var grupo := ButtonGroup.new()
	for codigo in Idioma.IDIOMAS:
		var b := Button.new()
		b.text = Idioma.IDIOMAS[codigo]
		b.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		b.toggle_mode = true
		b.button_group = grupo
		b.button_pressed = codigo == Idioma.actual
		b.custom_minimum_size = Vector2(110, 28)
		b.add_theme_font_size_override("font_size", 13)
		b.pressed.connect(func(): Idioma.pon(codigo))
		fila.add_child(b)
	return fila

func _style_input(input: LineEdit) -> void:
	var sb = StyleBoxFlat.new()
	sb.bg_color = Color(0.06, 0.08, 0.12, 0.9)
	sb.border_width_left = 1
	sb.border_width_top = 1
	sb.border_width_right = 1
	sb.border_width_bottom = 1
	sb.border_color = Color(0.1, 0.6, 0.9, 0.6)
	sb.corner_radius_top_left = 4
	sb.corner_radius_top_right = 4
	sb.corner_radius_bottom_right = 4
	sb.corner_radius_bottom_left = 4
	input.add_theme_stylebox_override("normal", sb)
	input.add_theme_color_override("font_color", Color(0.9, 0.95, 1.0))

func _style_button(btn: Button) -> void:
	var sb = StyleBoxFlat.new()
	sb.bg_color = Color(0.10, 0.35, 0.55, 0.9)
	sb.border_width_left = 2
	sb.border_width_top = 2
	sb.border_width_right = 2
	sb.border_width_bottom = 2
	sb.border_color = UIStyle.COL_BORDER_BRIGHT
	sb.corner_radius_top_left = 6
	sb.corner_radius_top_right = 6
	sb.corner_radius_bottom_right = 6
	sb.corner_radius_bottom_left = 6
	btn.add_theme_stylebox_override("normal", sb)
	btn.add_theme_color_override("font_color", Color.WHITE)
	btn.add_theme_font_size_override("font_size", 14)

func _autofill_credentials() -> void:
	var net = get_node_or_null("/root/NetworkManager")
	if net:
		if net.piloto_nombre != "":
			name_input.text = net.piloto_nombre
		if net.piloto_password != "":
			pass_input.text = net.piloto_password

func _connect_signals() -> void:
	login_button.pressed.connect(_on_login_pressed)
	name_input.text_submitted.connect(func(_txt): pass_input.grab_focus())
	pass_input.text_submitted.connect(func(_txt): _on_login_pressed())
	
	var net = get_node_or_null("/root/NetworkManager")
	if net:
		net.auth_success.connect(_on_auth_success)
		net.auth_failed.connect(_on_auth_failed)
		net.connected_to_server.connect(_on_server_connected)
		net.disconnected_from_server.connect(_on_server_disconnected)
		net.reconectando.connect(_on_reconectando)
		# Ya conectado cuando se monta el panel (la reconexion fue muy rapida).
		if net.reconexion_auto and net.is_connected_to_host:
			_on_server_connected.call_deferred()
		elif net.reconexion_auto:
			_set_status("🔴 Se perdió la conexión. Reconectando…", Color(1.0, 0.8, 0.2))

func _on_login_pressed() -> void:
	var p_name = name_input.text.strip_edges()
	var p_pass = pass_input.text.strip_edges()
	
	if p_name.length() < 3:
		_set_status("El nombre debe tener al menos 3 caracteres", Color(1.0, 0.3, 0.3))
		return
		
	if p_pass.length() < 3:
		_set_status("La contraseña debe tener al menos 3 caracteres", Color(1.0, 0.3, 0.3))
		return

	_set_status("Autenticando en el servidor...", UIStyle.COL_CYAN)
	login_button.disabled = true
	
	var net = get_node_or_null("/root/NetworkManager")
	if net:
		if not net.is_connected_to_host:
			_set_status("Conectando al servidor WS...", Color(1.0, 0.8, 0.2))
			net.socket.connect_to_url(net.server_url)
			await get_tree().create_timer(1.0).timeout
			
		net.login_player(p_name, p_pass)

func _on_auth_success(p_name: String, _token: String) -> void:
	_set_status(tr("¡Bienvenido, Comandante %s! Iniciando sistema...") % p_name, Color(0.2, 1.0, 0.4))
	login_button.disabled = true
	await get_tree().create_timer(0.6).timeout
	_captura_vuelo(true)
	queue_free()

func _on_auth_failed(reason: String) -> void:
	_set_status("❌ " + reason, Color(1.0, 0.25, 0.25))
	login_button.disabled = false

func _on_server_connected() -> void:
	status_label.text = "🟢 Conectado al servidor. Pulsa Ingresar para entrar."
	login_button.disabled = false
	# Tras un corte en partida: se entra solo con el mismo piloto.
	var net = get_node_or_null("/root/NetworkManager")
	if net and net.reconexion_auto:
		net.reconexion_auto = false
		if name_input.text.strip_edges() != "" and pass_input.text.strip_edges() != "":
			_on_login_pressed()
			_set_status("Reconectado. Entrando otra vez con tu piloto…", UIStyle.COL_CYAN)

func _on_server_disconnected() -> void:
	status_label.text = "🔴 Sin conexión al servidor."
	login_button.disabled = false

func _on_reconectando(intento: int, espera: float) -> void:
	_set_status(tr("🔴 Se perdió la conexión. Reintentando en %d s (intento %d)…") % [ceili(espera), intento],
		Color(1.0, 0.8, 0.2))

func _set_status(msg: String, color: Color) -> void:
	status_label.text = msg
	status_label.add_theme_color_override("font_color", color)
