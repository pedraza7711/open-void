extends Node3D

# ============================================================
#  FILTROS DE IMAGEN
#
#  Monta el quad de pantalla completa que pasa la imagen por
#  shaders/postproceso.gdshader, y el panel para encender y apagar cada
#  efecto (F10).
#
#  Los tres tipos de distorsion -barril, ojo de pez y gran angular- son
#  el MISMO modelo de lente con distintos coeficientes, asi que se
#  excluyen entre si: no tiene sentido tener dos lentes a la vez. Los
#  demas se combinan libremente.
#
#  Lo que se elige se guarda en user://filtros.cfg: son ajustes de gusto,
#  y tener que volver a marcarlos en cada arranque acaba con que nadie
#  los usa.
#
#  El filtro se pinta en una CanvasLayer POR DEBAJO del HUD (que va en la
#  capa 1) y no en un quad delante de la camara. La razon esta en el
#  shader: en 3D la textura de pantalla no incluye el pase transparente,
#  y encender un filtro apagaba el cielo del planeta.
# ============================================================

const RUTA_SHADER := "res://shaders/postproceso.gdshader"
const AJUSTES := "user://filtros.cfg"

# Capa del filtro. El HUD de Main.tscn va en la 1 -la de por defecto-,
# asi que cualquier numero menor lo deja por encima del filtro y sin
# distorsionar. Las gotas de la cabina van en la -2, por debajo, para
# que la lente las deforme tambien: estan en el cristal, no en el HUD.
const CAPA := -1

# Distancia de referencia para convertir el movimiento de la camara en
# desplazamiento de pantalla. No hay profundidad en un shader de canvas,
# asi que se supone que lo que se mira esta a esta distancia. Solo afecta
# al desplazamiento lateral y al avance: el giro es exacto.
const DISTANCIA_ESCENA := 90.0

# Coeficientes de cada lente. k1 negativo mete los bordes hacia dentro
# (barril); el zoom vuelve a llenar el cuadro.
const LENTES := {
	"barril": {"k1": -0.22, "k2": -0.05, "zoom": 1.0, "nombre": "Distorsión de barril"},
	"ojo_pez": {"k1": -0.55, "k2": -0.18, "zoom": 1.0, "nombre": "Ojo de pez"},
	"gran_angular": {"k1": -0.12, "k2": 0.04, "zoom": 1.0, "nombre": "Gran angular"},
}

var _mat: ShaderMaterial
var _capa: CanvasLayer
var _rect: ColorRect
var _panel: CanvasLayer
var _casillas: Dictionary = {}

# Lente activa: "" ninguna, o una clave de LENTES.
var lente: String = ""
var aberracion: bool = false
var grano: bool = false
var desenfoque: bool = false
# No es un filtro de imagen sino un ajuste de calidad: las sombras de los muebles DENTRO
# de las casas (una luz con sombra por casa cercana). Encendido por defecto.
var sombras_casa: bool = true
# Las formaciones de naves que pasan cerca en los planetas (TraficoAmbiental.gd).
var trafico_ambiental: bool = true
# Los grupos de gente que pasean cerca en los planetas (PeatonesAmbiente.gd).
var peatones_ambiente: bool = true
# Ajuste de la ventana, no de la imagen: vive aqui porque este es el panel de
# ajustes (F10) y su archivo. Tambien con F11.
var pantalla_completa: bool = false
# Cuanto pesa el desenfoque. Aparte para poder subirlo o bajarlo sin
# tocar los topes.
const desenfoque_fuerza := 1.0

# Bandera para los bancos: evita reencender el filtro en cada fotograma.
var _encendido_banco := false

var _base_ant := Basis()
var _pos_ant := Vector3.ZERO
var _hay_anterior := false


func _ready() -> void:
	_monta_capa()
	_monta_panel()
	_carga()
	_casillas["sombras_casa"].set_pressed_no_signal(sombras_casa)
	_casillas["trafico_ambiental"].set_pressed_no_signal(trafico_ambiental)
	_casillas["peatones_ambiente"].set_pressed_no_signal(peatones_ambiente)
	_aplica()
	_aplica_ventana()


func _monta_capa() -> void:
	_mat = ShaderMaterial.new()
	_mat.shader = load(RUTA_SHADER)

	_capa = CanvasLayer.new()
	_capa.name = "Filtros"
	_capa.layer = CAPA
	add_child(_capa)

	_rect = ColorRect.new()
	_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	# Sin esto el rectangulo se come los clics de todo el juego.
	_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rect.material = _mat
	_capa.add_child(_rect)
	_rect.visible = false


func _process(delta: float) -> void:
	if not desenfoque:
		_hay_anterior = false
		return
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		_hay_anterior = false
		return

	var base := cam.global_basis
	var pos := cam.global_position
	if not _hay_anterior:
		_base_ant = base
		_pos_ant = pos
		_hay_anterior = true
		_mat.set_shader_parameter("mov", Vector2.ZERO)
		_mat.set_shader_parameter("giro", 0.0)
		_mat.set_shader_parameter("radial", 0.0)
		return

	# Cuanto ha girado la camara, medido EN SU PROPIO espacio: la
	# rotacion relativa entre la base anterior y la de ahora.
	var rel := _base_ant.transposed() * base
	var guinada := atan2(rel.z.x, rel.z.z)
	var cabeceo := asin(clampf(-rel.z.y, -1.0, 1.0))
	var alabeo := atan2(rel.x.y, rel.y.y)

	# Un giro de angulo a mueve un punto del centro de la pantalla
	# a / tan(fov/2) * 0.5 en UV. El campo de vision de Godot es
	# VERTICAL: el horizontal sale de multiplicar por la relacion de
	# aspecto.
	var ventana := get_viewport().get_visible_rect().size
	var aspecto := ventana.x / maxf(ventana.y, 1.0)
	var th_v := tan(deg_to_rad(cam.fov) * 0.5)
	var th_h := th_v * aspecto

	var desp := pos - _pos_ant
	var mov := Vector2(
		(guinada + desp.dot(base.x) / DISTANCIA_ESCENA) * 0.5 / th_h,
		-(cabeceo + desp.dot(base.y) / DISTANCIA_ESCENA) * 0.5 / th_v)
	# El avance hacia delante estira la imagen desde el centro.
	var radial := desp.dot(-base.z) / DISTANCIA_ESCENA

	# Topes: en un giro brusco el vector se dispara y la pantalla se
	# convierte en un barrido ilegible.
	if mov.length() > 0.06:
		mov = mov.normalized() * 0.06
	_mat.set_shader_parameter("mov", mov * desenfoque_fuerza)
	_mat.set_shader_parameter("giro", clampf(alabeo, -0.25, 0.25) * desenfoque_fuerza)
	_mat.set_shader_parameter("radial", clampf(radial, -0.08, 0.08) * desenfoque_fuerza)

	_base_ant = base
	_pos_ant = pos


# ------------------------------------------------------------
#  Panel
# ------------------------------------------------------------

func _monta_panel() -> void:
	_panel = CanvasLayer.new()
	_panel.layer = 90
	add_child(_panel)

	var caja := PanelContainer.new()
	caja.position = Vector2(24, 120)
	caja.custom_minimum_size = Vector2(280, 0)
	_panel.add_child(caja)

	var margen := MarginContainer.new()
	for lado in ["left", "right", "top", "bottom"]:
		margen.add_theme_constant_override("margin_" + lado, 12)
	caja.add_child(margen)

	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 6)
	margen.add_child(col)

	var titulo := Label.new()
	titulo.text = "FILTROS DE IMAGEN"
	titulo.add_theme_color_override("font_color", Color(0.42, 0.90, 1.00))
	col.add_child(titulo)

	var sep := HSeparator.new()
	col.add_child(sep)

	for clave in LENTES:
		_casilla(col, clave, str(LENTES[clave]["nombre"]))

	col.add_child(HSeparator.new())
	_casilla(col, "aberracion", "Aberración cromática")
	_casilla(col, "grano", "Grano de película")
	_casilla(col, "desenfoque", "Desenfoque de movimiento")

	col.add_child(HSeparator.new())
	_casilla(col, "sombras_casa", "Sombras dentro de las casas")
	_casilla(col, "trafico_ambiental", "Tráfico de naves en los planetas")
	_casilla(col, "peatones_ambiente", "Gente a pie y en speeder en los planetas")

	col.add_child(HSeparator.new())
	_casilla(col, "pantalla_completa", "Pantalla completa [F11]")
	var video := Button.new()
	video.text = "Opciones de vídeo... [F9]"
	video.pressed.connect(func():
		var ov := get_tree().root.find_child("OpcionesVideo", true, false)
		if ov and not ov.abierto():
			ov.alterna())
	col.add_child(video)

	# SONIDO: la radio del mundo (Radio.gd) y la musica de fondo
	# (MusicaFondo.gd). Cada uno guarda su ajuste; aqui solo se mueven.
	col.add_child(HSeparator.new())
	var sonido := Label.new()
	sonido.text = "SONIDO"
	sonido.add_theme_color_override("font_color", Color(0.42, 0.90, 1.00))
	col.add_child(sonido)
	_radio_casilla = CheckBox.new()
	_radio_casilla.text = "Radio de la nave encendida [T]"
	_radio_casilla.toggled.connect(func(si: bool):
		var r := _radio()
		if r and r.encendida != si:
			r.alterna())
	col.add_child(_radio_casilla)
	_radio_efecto = CheckBox.new()
	_radio_efecto.text = "Sonido de radio antigua (filtro e interferencias)"
	_radio_efecto.toggled.connect(func(si: bool):
		var r := _radio()
		if r:
			r.pon_efecto(si))
	col.add_child(_radio_efecto)
	var ded := Label.new()
	ded.text = "Dedicatoria para la radio: [Mayús+T]"
	ded.add_theme_color_override("font_color", Color(0.58, 0.68, 0.78))
	col.add_child(ded)
	_radio_volumen = _deslizador(col, "Volumen de la radio", func(v: float):
		var r := _radio()
		if r:
			r.pon_volumen(v))
	# La IA de a bordo: cuanto habla y a que volumen.
	var ia_l := Label.new()
	ia_l.text = "IA de la nave"
	ia_l.add_theme_font_size_override("font_size", 13)
	col.add_child(ia_l)
	_ia_nivel = OptionButton.new()
	for n in ["Habla normal", "Callada (solo lo importante, casi siempre)", "Silenciada"]:
		_ia_nivel.add_item(n)
	_ia_nivel.item_selected.connect(func(i: int):
		var ia := _ia()
		if ia:
			ia.pon_nivel(["normal", "callada", "silenciada"][i]))
	col.add_child(_ia_nivel)
	_ia_volumen = _deslizador(col, "Volumen de la IA de la nave", func(v: float):
		var ia := _ia()
		if ia:
			ia.pon_volumen(v))
	_musica_volumen = _deslizador(col, "Volumen de la música de fondo", func(v: float):
		var m := _musica()
		if m:
			m.volumen = v
			m.silencia(v <= -39.9))

	var pie := Label.new()
	pie.text = "F10 para cerrar"
	pie.add_theme_color_override("font_color", Color(0.58, 0.68, 0.78))
	col.add_child(pie)

	_panel.visible = false


var _radio_casilla: CheckBox
var _radio_efecto: CheckBox
var _radio_volumen: HSlider
var _musica_volumen: HSlider
var _ia_nivel: OptionButton
var _ia_volumen: HSlider


func _radio() -> Node:
	return get_tree().get_first_node_in_group("radio")


func _ia() -> Node:
	return get_tree().get_first_node_in_group("ia_nave")


func _musica() -> Node:
	return get_tree().root.find_child("MusicaFondo", true, false)


## Un deslizador de volumen en decibelios, de -40 (nada) a 0.
func _deslizador(padre: VBoxContainer, texto: String, al_mover: Callable) -> HSlider:
	var l := Label.new()
	l.text = texto
	l.add_theme_font_size_override("font_size", 13)
	padre.add_child(l)
	var d := HSlider.new()
	d.min_value = -40.0
	d.max_value = 0.0
	d.step = 1.0
	d.custom_minimum_size = Vector2(240, 18)
	d.value_changed.connect(al_mover)
	padre.add_child(d)
	return d


## Al abrir el panel, los mandos de sonido enseñan lo que hay ahora (la T o
## las teclas de la musica pueden haberlo cambiado con el panel cerrado).
func _sincroniza_sonido() -> void:
	var r := _radio()
	if r and _radio_casilla:
		_radio_casilla.set_pressed_no_signal(r.encendida)
		_radio_efecto.set_pressed_no_signal(r.efecto)
		_radio_volumen.set_value_no_signal(r.volumen)
	var ia := _ia()
	if ia and _ia_nivel:
		_ia_nivel.select(["normal", "callada", "silenciada"].find(ia.nivel))
		_ia_volumen.set_value_no_signal(ia.volumen)
	var m := _musica()
	if m and _musica_volumen:
		_musica_volumen.set_value_no_signal(-40.0 if m.silenciada else m.volumen)


func _casilla(padre: VBoxContainer, clave: String, texto: String) -> void:
	var c := CheckBox.new()
	c.text = texto
	c.toggled.connect(_marcado.bind(clave))
	padre.add_child(c)
	_casillas[clave] = c


func _marcado(pulsado: bool, clave: String) -> void:
	if LENTES.has(clave):
		# Una lente cada vez: dos modelos de distorsion encadenados no
		# son ninguna lente real, y ademas el reencuadre de cada uno pelea
		# con el del otro.
		lente = clave if pulsado else ""
		for otra in LENTES:
			if otra != lente:
				_casillas[otra].set_pressed_no_signal(false)
	elif clave == "aberracion":
		aberracion = pulsado
	elif clave == "grano":
		grano = pulsado
	elif clave == "desenfoque":
		desenfoque = pulsado
	elif clave == "sombras_casa":
		sombras_casa = pulsado
	elif clave == "trafico_ambiental":
		trafico_ambiental = pulsado
	elif clave == "peatones_ambiente":
		peatones_ambiente = pulsado
	elif clave == "pantalla_completa":
		pantalla_completa = pulsado
		_aplica_ventana()
	_aplica()
	_guarda()


func _unhandled_input(evento: InputEvent) -> void:
	if evento is InputEventKey and evento.pressed and evento.keycode == KEY_F10:
		_panel.visible = not _panel.visible
		if _panel.visible:
			_sincroniza_sonido()
		get_viewport().set_input_as_handled()
	elif evento is InputEventKey and evento.pressed and not evento.echo and evento.keycode == KEY_F11:
		activa("pantalla_completa", not pantalla_completa)
		get_viewport().set_input_as_handled()


func _aplica_ventana() -> void:
	if DisplayServer.get_name() == "headless":
		return
	var quiero := DisplayServer.WINDOW_MODE_FULLSCREEN if pantalla_completa else DisplayServer.WINDOW_MODE_WINDOWED
	if DisplayServer.window_get_mode() != quiero:
		DisplayServer.window_set_mode(quiero)


# ------------------------------------------------------------
#  Estado
# ------------------------------------------------------------

func _aplica() -> void:
	var hay_lente := lente != "" and LENTES.has(lente)
	_mat.set_shader_parameter("distorsion_activa", hay_lente)
	if hay_lente:
		var l: Dictionary = LENTES[lente]
		_mat.set_shader_parameter("k1", float(l["k1"]))
		_mat.set_shader_parameter("k2", float(l["k2"]))
		_mat.set_shader_parameter("zoom", float(l["zoom"]))

	_mat.set_shader_parameter("aberracion_activa", aberracion)
	_mat.set_shader_parameter("grano_activo", grano)
	_mat.set_shader_parameter("desenfoque_activo", desenfoque)

	# Sin un solo filtro encendido el quad se apaga entero. Dejarlo
	# dibujando una copia identica de la pantalla cuesta un pase completo
	# a cambio de nada.
	_rect.visible = hay_lente or aberracion or grano or desenfoque

	# Las casas leen esto al construirse y se avisa a las que ya estan en pie.
	Engine.set_meta("sombras_casa", sombras_casa)
	Engine.set_meta("trafico_ambiental", trafico_ambiental)
	Engine.set_meta("peatones_ambiente", peatones_ambiente)
	if is_inside_tree():
		get_tree().call_group("viviendas", "aplica_sombras", sombras_casa)


func activa(clave: String, encendido: bool) -> void:
	if _casillas.has(clave):
		_casillas[clave].set_pressed_no_signal(encendido)
	_marcado(encendido, clave)


func _guarda() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("filtros", "lente", lente)
	cfg.set_value("filtros", "aberracion", aberracion)
	cfg.set_value("filtros", "grano", grano)
	cfg.set_value("filtros", "desenfoque", desenfoque)
	cfg.set_value("filtros", "sombras_casa", sombras_casa)
	cfg.set_value("filtros", "trafico_ambiental", trafico_ambiental)
	cfg.set_value("filtros", "peatones_ambiente", peatones_ambiente)
	cfg.set_value("ventana", "pantalla_completa", pantalla_completa)
	cfg.save(AJUSTES)


func _carga() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(AJUSTES) != OK:
		return
	lente = str(cfg.get_value("filtros", "lente", ""))
	aberracion = bool(cfg.get_value("filtros", "aberracion", false))
	grano = bool(cfg.get_value("filtros", "grano", false))
	desenfoque = bool(cfg.get_value("filtros", "desenfoque", false))
	sombras_casa = bool(cfg.get_value("filtros", "sombras_casa", true))
	trafico_ambiental = bool(cfg.get_value("filtros", "trafico_ambiental", true))
	peatones_ambiente = bool(cfg.get_value("filtros", "peatones_ambiente", true))
	pantalla_completa = bool(cfg.get_value("ventana", "pantalla_completa", false))
	for clave in _casillas:
		var puesto := false
		if LENTES.has(clave):
			puesto = (clave == lente)
		elif clave == "aberracion":
			puesto = aberracion
		elif clave == "grano":
			puesto = grano
		elif clave == "desenfoque":
			puesto = desenfoque
		elif clave == "sombras_casa":
			puesto = sombras_casa
		elif clave == "trafico_ambiental":
			puesto = trafico_ambiental
		elif clave == "peatones_ambiente":
			puesto = peatones_ambiente
		elif clave == "pantalla_completa":
			puesto = pantalla_completa
		_casillas[clave].set_pressed_no_signal(puesto)
