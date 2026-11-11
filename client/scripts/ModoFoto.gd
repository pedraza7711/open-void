class_name ModoFoto
extends CanvasLayer

# ============================================================
#  MODO FOTO (Ctrl+P)
#
#  Una camara libre para sacar fotos: se separa de la nave o del piloto,
#  se esconde todo el HUD y aparece un panel con lo tipico de un modo
#  foto -campo de vision, exposicion, contraste, saturacion, brillo,
#  desenfoque de fondo y de primer plano, inclinacion y rejilla de
#  tercios-. La foto sale a Imagenes/Open Void (o a user://fotos si el
#  sistema no da esa carpeta) en PNG y a la resolucion de la ventana.
#
#  El mundo NO se para: es un multijugador y el servidor sigue. Mientras
#  dura, los mandos de la nave, del piloto y del speeder se quedan a cero
#  (miran `ModoFoto.activo`, igual que miran si se esta escribiendo en un
#  campo), asi que la nave se queda como la deja el IFCS.
#
#  La camara no puede alejarse mas de RADIO metros de la camara de
#  juego: es para encuadrar, no para espiar bases ni cruzar paredes
#  hasta el otro lado del mapa.
#
#  Mandos (con el raton capturado):
#    Raton ............ mirar
#    W A S D .......... moverse          E / Q (o Espacio / Ctrl) . subir / bajar
#    Mayus / Alt ...... rapido / lento   Rueda .......... velocidad
#    Clic dcho + rueda  zoom             Z / C .......... inclinar   R .. nivelar
#    Clic izq / Intro . foto             H .............. panel      Tab . raton libre
#    Esc / Ctrl+P ..... salir
#  Los filtros de F10 (grano, lente, aberracion) salen tambien en la foto.
# ============================================================

## Lo leen los mandos para no mover nada mientras se hacen fotos.
static var activo := false
## Sin mandos (el proceso de render del modo director y los bancos del trailer): un clic o una
## tecla en esa ventana sacaba una foto (y su aviso salia en el video).
static var sin_mandos := false

## El modo director de los admins (DirectorModo.gd): planos de camara para animaticas.
## Mientras reproduce, lleva el la camara; ademas, a un admin no le ata RADIO.
var director: Node = null

const RADIO := 300.0
const VEL_BASE := 6.0
const VEL_MIN := 0.5
const VEL_MAX := 80.0
const SENSIBILIDAD := 0.0022
const FOV_MIN := 12.0
const FOV_MAX := 110.0
const GIRO_ALABEO := 0.9            # rad/s con Z / C
const SUAVIZADO := 12.0             # cuanto tarda la camara en alcanzar al mando
const CARPETA := "Open Void"
# Mas cerca del centro de un planeta que esto, "arriba" es su vertical (los
# planetas miden 35-100 km de radio).
const CERCA_PLANETA := 400000.0

var _main: Node = null
var _env: Environment = null

var _cam: Camera3D = null
var _attr: CameraAttributesPractical = null
var _cam_antes: Camera3D = null
var _raton_antes := Input.MOUSE_MODE_CAPTURED

# Lo que se oculta al entrar, para devolverlo tal cual al salir.
var _ocultas: Array = []
var _t_ocultar := 0.0
var _mi_nave: Node3D = null
var _ajuste_antes := {}

# Estado de la camara: posicion y angulos "deseados"; la camara los
# persigue suavizado para que los movimientos queden de cine.
var _pos := Vector3.ZERO
var _guinada := 0.0
var _cabeceo := 0.0
var _alabeo := 0.0
var _vel := VEL_BASE
var _fov := 70.0
var _base := Basis.IDENTITY          # "arriba" del sitio: la vertical local en un planeta

var _panel: PanelContainer = null
var _rejilla: Control = null
var _aviso: Label = null
var _destello: ColorRect = null
var _ayuda: Label = null
var _mandos := {}
var _sacando := false
var _t_aviso := 0.0


func setup(main: Node, env: Environment) -> void:
	_main = main
	_env = env


func _ready() -> void:
	layer = 50
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = false
	set_process(false)
	_construye_ui()


# ------------------------------------------------------------
#  Entrar y salir
# ------------------------------------------------------------

func _entra() -> void:
	_cam_antes = get_viewport().get_camera_3d()
	if _cam_antes == null:
		return
	activo = true
	_raton_antes = Input.mouse_mode

	_cam = Camera3D.new()
	_cam.name = "CamaraFoto"
	_cam.near = _cam_antes.near
	_cam.far = _cam_antes.far
	_cam.cull_mask = _cam_antes.cull_mask
	_cam.environment = _cam_antes.environment
	_fov = _cam_antes.fov
	_cam.fov = _fov
	_attr = CameraAttributesPractical.new()
	_attr.dof_blur_far_enabled = false
	_attr.dof_blur_near_enabled = false
	_cam.attributes = _attr
	(_main if _main else get_tree().current_scene).add_child(_cam)
	_cam.global_transform = _cam_antes.global_transform

	# La vertical del sitio: en un planeta es la que va del centro a la
	# camara; en el espacio, la de la propia camara. Con ella la guinada
	# gira alrededor del "arriba" de verdad y el horizonte queda recto.
	_base = _vertical_del_sitio(_cam_antes)
	var local := _base.inverse() * _cam_antes.global_basis
	var e := local.get_euler(EULER_ORDER_YXZ)
	_cabeceo = e.x
	_guinada = e.y
	_alabeo = 0.0
	_pos = _cam.global_position
	_vel = VEL_BASE
	_cam.make_current()
	if director:
		director.al_entrar()

	if _env:
		for k in ["adjustment_enabled", "adjustment_brightness", "adjustment_contrast", "adjustment_saturation"]:
			_ajuste_antes[k] = _env.get(k)
	_lee_mandos_de_entorno()

	_oculta_hud()
	visible = true
	_panel.visible = true
	_rejilla.visible = bool(_mandos["rejilla"].button_pressed)
	_captura(true)
	_avisa("Modo foto · Clic izq. o Intro para disparar · H oculta el panel · Esc para salir", 5.0)
	set_process(true)


func _sale() -> void:
	if director:
		director.al_salir()
	activo = false
	set_process(false)
	if is_instance_valid(_cam_antes):
		_cam_antes.make_current()
	if is_instance_valid(_cam):
		_cam.queue_free()
	_cam = null
	if _env:
		for k in _ajuste_antes:
			_env.set(k, _ajuste_antes[k])
	_ajuste_antes.clear()
	_muestra_hud()
	if is_instance_valid(_mi_nave):
		_mi_nave.visible = true
	_mi_nave = null
	_mandos["ocultar_nave"].button_pressed = false
	visible = false
	if DisplayServer.get_name() != "headless":
		Input.mouse_mode = _raton_antes


# Igual que LuzSitio._planeta_cercano.
func _planeta_cercano(desde: Vector3) -> Node3D:
	if _main == null or not ("active_ships" in _main):
		return null
	var mejor: Node3D = null
	var mejor_d := INF
	for n in _main.active_ships.values():
		if not is_instance_valid(n) or str(n.get("entity_type")) != "planet":
			continue
		var d: float = (n as Node3D).global_position.distance_to(desde)
		if d < mejor_d:
			mejor_d = d
			mejor = n
	return mejor


func _vertical_del_sitio(cam: Camera3D) -> Basis:
	var arriba := Vector3.ZERO
	var planeta := _planeta_cercano(cam.global_position)
	if planeta:
		arriba = cam.global_position - planeta.global_position
	if arriba.length() < 1.0 or arriba.length() > CERCA_PLANETA:
		return cam.global_basis.orthonormalized()
	arriba = arriba.normalized()
	var delante := -cam.global_basis.z
	delante = (delante - arriba * delante.dot(arriba))
	if delante.length() < 0.01:
		delante = cam.global_basis.y
	delante = delante.normalized()
	return Basis(delante.cross(arriba).normalized(), arriba, -delante).orthonormalized()


# ------------------------------------------------------------
#  Para el director (DirectorModo.gd)
# ------------------------------------------------------------

func camara() -> Camera3D:
	return _cam


func raiz_ui() -> Control:
	return get_child(0) as Control


# El desenfoque que hay ahora en los mandos: {foco, prof, intensidad, dof}.
func dof_actual() -> Dictionary:
	return {"foco": _v("foco"), "prof": _v("transicion"), "intensidad": _v("intensidad"),
		"dof": bool(_mandos["dof_fondo"].button_pressed)}


# Pone la camara (y sus mandos) donde diga el director, sin suavizado: es un fotograma
# de la animatica, o "ir a este punto".
func pon_camara(xf: Transform3D, fov: float, dof: Dictionary) -> void:
	if not is_instance_valid(_cam):
		return
	_cam.global_transform = xf
	_cam.fov = fov
	_fov = fov
	_attr.dof_blur_amount = float(dof.get("intensidad", 0.12))
	var foco := float(dof.get("foco", 20.0))
	var prof := float(dof.get("prof", 15.0))
	_attr.dof_blur_far_enabled = bool(dof.get("dof", false))
	_attr.dof_blur_far_distance = foco + prof * 0.5
	_attr.dof_blur_far_transition = maxf(prof, 0.5)


# Al acabar de reproducir, el mando libre sigue desde donde quedo la camara.
func toma_mando_desde_camara() -> void:
	if not is_instance_valid(_cam):
		return
	_base = _vertical_del_sitio(_cam)
	var e := (_base.inverse() * _cam.global_basis).get_euler(EULER_ORDER_YXZ)
	_cabeceo = e.x
	_guinada = e.y
	_alabeo = e.z
	_pos = _cam.global_position
	_pon("fov", _fov)
	_pon("alabeo", rad_to_deg(_alabeo))
	_aplica_dof()


# Esconde o devuelve lo propio del modo foto (panel, ayuda, rejilla) para rodar limpio.
func interfaz_visible(si: bool) -> void:
	_panel.visible = si
	_ayuda.visible = si
	_rejilla.visible = si and bool(_mandos["rejilla"].button_pressed)


func avisa(texto: String, dura: float = 2.5) -> void:
	_avisa(texto, dura)


func mi_nave_o_piloto() -> Node3D:
	return _mi_nave_o_piloto()


func planeta_cercano(desde: Vector3) -> Node3D:
	return _planeta_cercano(desde)


func vertical_en(pos: Vector3) -> Vector3:
	var planeta := _planeta_cercano(pos)
	if planeta:
		var arriba := pos - planeta.global_position
		if arriba.length() > 1.0 and arriba.length() < CERCA_PLANETA:
			return arriba.normalized()
	return Vector3.UP


# ------------------------------------------------------------
#  HUD fuera
# ------------------------------------------------------------

# Todas las CanvasLayer de capa >= 0 son interfaz. Las negativas son parte
# de la imagen (los filtros de F10, las gotas del cristal) y se quedan.
func _oculta_hud() -> void:
	for n in get_tree().root.find_children("*", "CanvasLayer", true, false):
		var c := n as CanvasLayer
		if c == self or c.layer < 0 or not c.visible:
			continue
		c.visible = false
		_ocultas.append(c)


func _muestra_hud() -> void:
	for c in _ocultas:
		if is_instance_valid(c):
			c.visible = true
	_ocultas.clear()


func _mi_nave_o_piloto() -> Node3D:
	var a_pie := get_tree().get_first_node_in_group("piloto_a_pie") as Node3D
	if a_pie and a_pie.is_processing_unhandled_input():
		return a_pie
	var n = _main.get("local_ship_node") if _main else null
	return n as Node3D if is_instance_valid(n) else null


# ------------------------------------------------------------
#  Bucle
# ------------------------------------------------------------

func _process(delta: float) -> void:
	if not is_instance_valid(_cam):
		_sale()
		return
	# Hay modos que vuelven a poner su camara al cambiar de sitio.
	if not _cam.current and not _sacando:
		_cam.make_current()

	# Paneles que se abren despues de entrar (un aviso, el chat...).
	_t_ocultar -= delta
	if _t_ocultar <= 0.0:
		_t_ocultar = 0.5
		_oculta_hud()

	if director and director.pilotando():
		if _t_aviso > 0.0:
			_t_aviso -= delta
			_aviso.modulate.a = clampf(_t_aviso / 0.6, 0.0, 1.0)
		return

	var capturado := Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
	if capturado and not _sacando:
		var mov := Vector3.ZERO
		if Teclas.pulsada(KEY_W): mov.z -= 1.0
		if Teclas.pulsada(KEY_S): mov.z += 1.0
		if Teclas.pulsada(KEY_A): mov.x -= 1.0
		if Teclas.pulsada(KEY_D): mov.x += 1.0
		if Teclas.pulsada(KEY_E) or Teclas.pulsada(KEY_SPACE): mov.y += 1.0
		if Teclas.pulsada(KEY_Q) or Teclas.pulsada(KEY_CTRL): mov.y -= 1.0
		var v := _vel
		if Teclas.pulsada(KEY_SHIFT):
			v *= 4.0
		elif Teclas.pulsada(KEY_ALT):
			v *= 0.25
		if mov != Vector3.ZERO:
			# Adelante y a los lados segun la mirada; arriba y abajo,
			# segun la vertical del sitio (como un dron).
			var b := _base_mirada()
			var desp := b.x * mov.x + b.z * mov.z
			if desp.length() > 1.0:
				desp = desp.normalized()
			desp += _base.y * mov.y
			_pos += desp * v * delta
		if Teclas.pulsada(KEY_Z):
			_alabeo += GIRO_ALABEO * delta
		if Teclas.pulsada(KEY_C):
			_alabeo -= GIRO_ALABEO * delta
		_alabeo = clampf(_alabeo, -PI, PI)
		_pon("alabeo", rad_to_deg(_alabeo))

	# Atado a la camara de juego: no se va lejos de donde esta uno (salvo un admin
	# rodando una animatica).
	if is_instance_valid(_cam_antes) and not (director and director.sin_limite()):
		var centro := _cam_antes.global_position
		var lejos := _pos - centro
		if lejos.length() > RADIO:
			_pos = centro + lejos.normalized() * RADIO

	var k := clampf(SUAVIZADO * delta, 0.0, 1.0)
	_cam.global_position = _cam.global_position.lerp(_pos, k)
	var quiero := _base_mirada() * Basis(Vector3(0, 0, 1), _alabeo)
	_cam.global_basis = Basis(_cam.global_basis.get_rotation_quaternion().slerp(quiero.get_rotation_quaternion(), k))
	_cam.fov = lerpf(_cam.fov, _fov, k)

	if _t_aviso > 0.0:
		_t_aviso -= delta
		_aviso.modulate.a = clampf(_t_aviso / 0.6, 0.0, 1.0)


func _base_mirada() -> Basis:
	return _base * Basis.from_euler(Vector3(_cabeceo, _guinada, 0.0), EULER_ORDER_YXZ)


# ------------------------------------------------------------
#  Entrada
# ------------------------------------------------------------

func _es_tecla_foto(ev: InputEvent) -> bool:
	return ev is InputEventKey and ev.pressed and not ev.echo and ev.keycode == KEY_P and ev.ctrl_pressed


func _input(ev: InputEvent) -> void:
	if sin_mandos:
		return
	if not activo:
		# Fuera del modo foto, el director solo atiende la tecla de grabar tomas.
		if director and director.atiende_fuera(ev):
			get_viewport().set_input_as_handled()
			return
		if _es_tecla_foto(ev):
			_entra()
			get_viewport().set_input_as_handled()
		return

	if director and director.atiende(ev):
		get_viewport().set_input_as_handled()
		return
	var capturado := Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
	if ev is InputEventKey:
		if ev.pressed and not ev.echo:
			match ev.keycode:
				KEY_ESCAPE:
					_sale()
					get_viewport().set_input_as_handled()
				KEY_P:
					if ev.ctrl_pressed:
						_sale()
				KEY_ENTER, KEY_KP_ENTER:
					_dispara()
				KEY_H:
					_panel.visible = not _panel.visible
					_ayuda.visible = _panel.visible
				KEY_TAB:
					_captura(not capturado)
				KEY_R:
					_alabeo = 0.0
					_pon("alabeo", 0.0)
		# Ninguna tecla sale del modo foto: los demas no deben enterarse.
		get_viewport().set_input_as_handled()
		return

	# Con el raton libre, los clics son del panel (la GUI va DESPUES de
	# _input): se dejan pasar y se recogen en _unhandled_input.
	if not capturado:
		return
	if ev is InputEventMouseMotion:
		var m := (ev as InputEventMouseMotion).relative * SENSIBILIDAD * (_fov / 70.0)
		_guinada -= m.x
		_cabeceo = clampf(_cabeceo - m.y, -1.55, 1.55)
	elif ev is InputEventMouseButton and ev.pressed:
		match ev.button_index:
			MOUSE_BUTTON_LEFT:
				_dispara()
			MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN:
				var arriba: bool = ev.button_index == MOUSE_BUTTON_WHEEL_UP
				if Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT):
					_fov = clampf(_fov * (0.92 if arriba else 1.08), FOV_MIN, FOV_MAX)
					_pon("fov", _fov)
				else:
					_vel = clampf(_vel * (1.25 if arriba else 0.8), VEL_MIN, VEL_MAX)
					_avisa(tr("Velocidad de cámara: %.1f m/s") % _vel, 1.2)
	get_viewport().set_input_as_handled()


func _unhandled_input(ev: InputEvent) -> void:
	if sin_mandos:
		return
	if activo:
		get_viewport().set_input_as_handled()


func _captura(si: bool) -> void:
	if DisplayServer.get_name() == "headless":
		return
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if si else Input.MOUSE_MODE_VISIBLE


# ------------------------------------------------------------
#  Disparar
# ------------------------------------------------------------

func _dispara() -> void:
	if _sacando:
		return
	_sacando = true
	var panel_antes := _panel.visible
	_panel.visible = false
	_ayuda.visible = false
	_rejilla.visible = false
	_aviso.visible = false
	# Dos fotogramas: uno para que se vaya el panel y otro para tenerlo ya
	# dibujado sin el.
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	var ruta := _ruta_nueva()
	var err := img.save_png(ruta)
	_panel.visible = panel_antes
	_ayuda.visible = panel_antes
	_rejilla.visible = bool(_mandos["rejilla"].button_pressed)
	_aviso.visible = true
	_sacando = false
	if err == OK:
		_destello.color.a = 0.85
		create_tween().tween_property(_destello, "color:a", 0.0, 0.35)
		_avisa(tr("Foto guardada: ") + ProjectSettings.globalize_path(ruta), 4.0)
		print("[ModoFoto] ", ProjectSettings.globalize_path(ruta))
	else:
		_avisa(tr("No se pudo guardar la foto (error %d)") % err, 4.0)


func carpeta() -> String:
	var img := OS.get_system_dir(OS.SYSTEM_DIR_PICTURES)
	var dir := (img + "/" + CARPETA) if img != "" else "user://fotos"
	if DirAccess.make_dir_recursive_absolute(dir) != OK and not DirAccess.dir_exists_absolute(dir):
		dir = "user://fotos"
		DirAccess.make_dir_recursive_absolute(dir)
	return dir


func _ruta_nueva() -> String:
	var t := Time.get_datetime_dict_from_system()
	var base := "%s/foto_%04d-%02d-%02d_%02d-%02d-%02d" % [carpeta(), t.year, t.month, t.day, t.hour, t.minute, t.second]
	var ruta := base + ".png"
	var n := 2
	while FileAccess.file_exists(ruta):
		ruta = "%s_%d.png" % [base, n]
		n += 1
	return ruta


func _avisa(texto: String, dura: float) -> void:
	_aviso.text = texto
	_aviso.modulate.a = 1.0
	_t_aviso = dura


# ------------------------------------------------------------
#  Panel
# ------------------------------------------------------------

func _construye_ui() -> void:
	var raiz := Control.new()
	raiz.set_anchors_preset(Control.PRESET_FULL_RECT)
	raiz.mouse_filter = Control.MOUSE_FILTER_IGNORE
	raiz.theme = UIStyle.build_theme()
	add_child(raiz)

	_rejilla = Control.new()
	_rejilla.set_anchors_preset(Control.PRESET_FULL_RECT)
	_rejilla.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rejilla.draw.connect(_dibuja_rejilla)
	_rejilla.resized.connect(_rejilla.queue_redraw)
	raiz.add_child(_rejilla)

	_destello = ColorRect.new()
	_destello.set_anchors_preset(Control.PRESET_FULL_RECT)
	_destello.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_destello.color = Color(1, 1, 1, 0)
	raiz.add_child(_destello)

	_aviso = Label.new()
	_aviso.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_aviso.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_aviso.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_aviso.offset_bottom = -28
	_aviso.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_aviso.add_theme_color_override("font_outline_color", UIStyle.COL_OUTLINE)
	_aviso.add_theme_constant_override("outline_size", 6)
	_aviso.add_theme_font_size_override("font_size", 16)
	raiz.add_child(_aviso)

	_ayuda = Label.new()
	_ayuda.position = Vector2(16, 14)
	_ayuda.text = "MODO FOTO\nRatón mirar · WASD mover · E/Q subir/bajar\nMayús/Alt rápido/lento · Rueda velocidad\nClic dcho + rueda zoom · Z/C inclinar · R nivelar\nClic izq / Intro FOTO · Tab ratón · H panel · Esc salir"
	_ayuda.add_theme_color_override("font_color", UIStyle.COL_TEXT_DIM)
	_ayuda.add_theme_color_override("font_outline_color", UIStyle.COL_OUTLINE)
	_ayuda.add_theme_constant_override("outline_size", 5)
	_ayuda.add_theme_font_size_override("font_size", 13)
	raiz.add_child(_ayuda)

	_panel = PanelContainer.new()
	_panel.set_anchors_preset(Control.PRESET_RIGHT_WIDE)
	_panel.offset_left = -290
	_panel.offset_right = -14
	_panel.offset_top = 14
	_panel.offset_bottom = -14
	raiz.add_child(_panel)
	var marco := MarginContainer.new()
	for lado in ["left", "right", "top", "bottom"]:
		marco.add_theme_constant_override("margin_" + lado, 12)
	_panel.add_child(marco)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	marco.add_child(scroll)
	var caja := VBoxContainer.new()
	caja.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	caja.add_theme_constant_override("separation", 6)
	scroll.add_child(caja)

	var titulo := Label.new()
	titulo.text = "📷  MODO FOTO"
	titulo.add_theme_color_override("font_color", UIStyle.COL_CYAN)
	titulo.add_theme_font_size_override("font_size", 17)
	caja.add_child(titulo)
	var pista := Label.new()
	pista.text = "[Tab] suelta el ratón para tocar esto"
	pista.add_theme_color_override("font_color", UIStyle.COL_TEXT_DIM)
	pista.add_theme_font_size_override("font_size", 12)
	caja.add_child(pista)

	_seccion(caja, "Cámara")
	_deslizador(caja, "fov", "Campo de visión", FOV_MIN, FOV_MAX, 1.0, 70.0, "%d°",
		func(x): _fov = x)
	_deslizador(caja, "alabeo", "Inclinación", -45.0, 45.0, 0.5, 0.0, "%.1f°",
		func(x): _alabeo = deg_to_rad(x))
	_deslizador(caja, "exposicion", "Exposición", 0.25, 4.0, 0.05, 1.0, "×%.2f",
		func(x): _attr.exposure_multiplier = x)

	_seccion(caja, "Color")
	_deslizador(caja, "brillo", "Brillo", 0.5, 1.6, 0.01, 1.0, "%.2f", func(_x): _aplica_color())
	_deslizador(caja, "contraste", "Contraste", 0.5, 1.8, 0.01, 1.0, "%.2f", func(_x): _aplica_color())
	_deslizador(caja, "saturacion", "Saturación", 0.0, 2.0, 0.01, 1.0, "%.2f", func(_x): _aplica_color())

	_seccion(caja, "Desenfoque")
	_casilla(caja, "dof_fondo", "Desenfocar el fondo", func(_s): _aplica_dof())
	_deslizador(caja, "foco", "Distancia de enfoque", 1.0, 400.0, 0.5, 20.0, "%.1f m",
		func(_x): _aplica_dof())
	_deslizador(caja, "transicion", "Profundidad de campo", 0.5, 200.0, 0.5, 15.0, "%.1f m",
		func(_x): _aplica_dof())
	_deslizador(caja, "intensidad", "Intensidad", 0.0, 1.0, 0.01, 0.12, "%.2f",
		func(_x): _aplica_dof())
	_casilla(caja, "dof_cerca", "Desenfocar el primer plano", func(_s): _aplica_dof())

	_seccion(caja, "Encuadre")
	_casilla(caja, "rejilla", "Rejilla de tercios", func(s): _rejilla.visible = s)
	_casilla(caja, "ocultar_nave", "Ocultar mi nave / piloto", _ocultar_nave)

	caja.add_child(HSeparator.new())
	var foto := Button.new()
	foto.text = "📸  Sacar foto"
	foto.custom_minimum_size.y = 38
	foto.pressed.connect(_dispara)
	caja.add_child(foto)
	var carpeta_b := Button.new()
	carpeta_b.text = "Abrir la carpeta de fotos"
	carpeta_b.pressed.connect(func(): OS.shell_open(ProjectSettings.globalize_path(carpeta())))
	caja.add_child(carpeta_b)
	var reinicia := Button.new()
	reinicia.text = "Valores de serie"
	reinicia.pressed.connect(_valores_de_serie)
	caja.add_child(reinicia)
	var salir := Button.new()
	salir.text = "Salir del modo foto"
	salir.pressed.connect(_sale)
	caja.add_child(salir)


func _seccion(caja: VBoxContainer, texto: String) -> void:
	var l := Label.new()
	l.text = texto.to_upper()
	l.add_theme_color_override("font_color", UIStyle.COL_AMBER)
	l.add_theme_font_size_override("font_size", 12)
	caja.add_child(HSeparator.new())
	caja.add_child(l)


func _deslizador(caja: VBoxContainer, clave: String, texto: String, mn: float, mx: float,
		paso: float, serie: float, formato: String, al_cambiar: Callable) -> void:
	var fila := HBoxContainer.new()
	var l := Label.new()
	l.text = texto
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.add_theme_font_size_override("font_size", 13)
	var valor := Label.new()
	valor.add_theme_color_override("font_color", UIStyle.COL_CYAN)
	valor.add_theme_font_size_override("font_size", 13)
	fila.add_child(l)
	fila.add_child(valor)
	caja.add_child(fila)
	var s := HSlider.new()
	s.min_value = mn
	s.max_value = mx
	s.step = paso
	s.value = serie
	s.set_meta("serie", serie)
	s.focus_mode = Control.FOCUS_NONE
	var pinta := func(x: float): valor.text = formato % x
	pinta.call(serie)
	s.value_changed.connect(func(x: float):
		pinta.call(x)
		al_cambiar.call(x))
	s.set_meta("pinta", pinta)
	caja.add_child(s)
	_mandos[clave] = s


func _casilla(caja: VBoxContainer, clave: String, texto: String, al_cambiar: Callable) -> void:
	var c := CheckBox.new()
	c.text = texto
	c.focus_mode = Control.FOCUS_NONE
	c.toggled.connect(al_cambiar)
	caja.add_child(c)
	_mandos[clave] = c


# Mueve un deslizador desde el teclado o la rueda sin disparar su accion.
func _pon(clave: String, x: float) -> void:
	var s := _mandos[clave] as HSlider
	s.set_value_no_signal(x)
	s.get_meta("pinta").call(s.value)


func _v(clave: String) -> float:
	return (_mandos[clave] as HSlider).value


func _aplica_color() -> void:
	if _env == null:
		return
	var b := _v("brillo")
	var c := _v("contraste")
	var s := _v("saturacion")
	var tocado := not (is_equal_approx(b, 1.0) and is_equal_approx(c, 1.0) and is_equal_approx(s, 1.0))
	if not tocado:
		for k in _ajuste_antes:
			_env.set(k, _ajuste_antes[k])
		return
	# Sobre lo que ya tuviera el entorno (la tele de la cantina sube la saturacion).
	var antes := bool(_ajuste_antes.get("adjustment_enabled", false))
	_env.adjustment_enabled = true
	_env.adjustment_brightness = b * (float(_ajuste_antes["adjustment_brightness"]) if antes else 1.0)
	_env.adjustment_contrast = c * (float(_ajuste_antes["adjustment_contrast"]) if antes else 1.0)
	_env.adjustment_saturation = s * (float(_ajuste_antes["adjustment_saturation"]) if antes else 1.0)


func _aplica_dof() -> void:
	if _attr == null:
		return
	var foco := _v("foco")
	var prof := _v("transicion")
	_attr.dof_blur_amount = _v("intensidad")
	_attr.dof_blur_far_enabled = _mandos["dof_fondo"].button_pressed
	_attr.dof_blur_far_distance = foco + prof * 0.5
	_attr.dof_blur_far_transition = maxf(prof, 0.5)
	_attr.dof_blur_near_enabled = _mandos["dof_cerca"].button_pressed
	_attr.dof_blur_near_distance = maxf(foco - prof * 0.5, 0.1)
	_attr.dof_blur_near_transition = maxf(minf(prof * 0.5, foco * 0.8), 0.1)


func _ocultar_nave(si: bool) -> void:
	if si:
		_mi_nave = _mi_nave_o_piloto()
		if _mi_nave:
			_mi_nave.visible = false
	elif is_instance_valid(_mi_nave):
		_mi_nave.visible = true
		_mi_nave = null


# Al entrar se parte de lo que ya tiene el entorno y de la camara de juego.
func _lee_mandos_de_entorno() -> void:
	_pon("fov", _fov)
	_pon("alabeo", 0.0)
	_attr.exposure_multiplier = _v("exposicion")
	_aplica_color()
	_aplica_dof()


func _valores_de_serie() -> void:
	for k in _mandos:
		var m = _mandos[k]
		if m is HSlider and k != "fov":
			m.value = float(m.get_meta("serie"))
		elif m is CheckBox and k != "rejilla":
			m.button_pressed = false
	if is_instance_valid(_cam_antes):
		_mandos["fov"].value = _cam_antes.fov


func _dibuja_rejilla() -> void:
	var t := _rejilla.size
	var col := Color(1, 1, 1, 0.28)
	for i in 2:
		var f := (i + 1) / 3.0
		var x := t.x * f
		var y := t.y * f
		_rejilla.draw_line(Vector2(x, 0), Vector2(x, t.y), col, 1.0)
		_rejilla.draw_line(Vector2(0, y), Vector2(t.x, y), col, 1.0)
