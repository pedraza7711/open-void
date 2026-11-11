class_name OpcionesControles
extends Node
# ============================================================
#  CONTROLES Y SONIDO (Mayús+F9, o desde el menú de pausa) — 06/11/2026
#
#  Lo que cada jugador ajusta a su gusto, en tres pestañas:
#   - Teclado: cada tecla del juego se puede poner en otra (Teclas.gd hace la traduccion; si la
#     nueva ya era de otra tecla del juego, se intercambian).
#   - Ratón y gamepad: sensibilidad e inversion del raton (OpcionesControles.raton(), en cada
#     sitio que lee el raton) y los numeros del gamepad (pasan por Ajustes.jugador, encima de los
#     del servidor).
#   - Sonido: volumen general (bus Master), musica, radio y voz de la IA (cada uno con su propio
#     ajuste guardado, el mismo que ya tenian).
#  Se guarda en user://controles.cfg (las teclas, en su seccion: Teclas.gd).
# ============================================================

const ARCHIVO := "user://controles.cfg"

# ---- lo del jugador (estatico: lo leen los controladores) ----
static var sens_raton := 1.0
static var invertir_raton := false
static var volumen_general := 1.0           # 0..1 (lineal)
# Los del gamepad que se dejan tocar, con su valor de serie (server/ajustes/gamepad.js).
const GAMEPAD := {
	"gamepad_mirar_vel": 3.0, "gamepad_zona_muerta": 0.15,
	"gamepad_mirar_invertir": 0, "gamepad_cabeceo_avion": 1,
}
static var _cargado := false


## El movimiento del raton con la sensibilidad y la inversion del jugador.
static func raton(rel: Vector2) -> Vector2:
	_carga()
	var r := rel * sens_raton
	if invertir_raton:
		r.y = -r.y
	return r


static func _carga() -> void:
	if _cargado:
		return
	_cargado = true
	if Teclas.bancos():
		return
	var cfg := ConfigFile.new()
	if cfg.load(ARCHIVO) != OK:
		return
	sens_raton = clampf(float(cfg.get_value("raton", "sensibilidad", 1.0)), 0.2, 4.0)
	invertir_raton = bool(cfg.get_value("raton", "invertir", false))
	volumen_general = clampf(float(cfg.get_value("sonido", "general", 1.0)), 0.0, 1.0)
	for id in GAMEPAD:
		if cfg.has_section_key("gamepad", id):
			Ajustes.jugador[id] = cfg.get_value("gamepad", id)
	_aplica_general()


static func _guarda() -> void:
	if Teclas.bancos():
		return
	var cfg := ConfigFile.new()
	cfg.load(ARCHIVO)   # (las teclas van en el mismo archivo: no se pisan)
	cfg.set_value("raton", "sensibilidad", sens_raton)
	cfg.set_value("raton", "invertir", invertir_raton)
	cfg.set_value("sonido", "general", volumen_general)
	for id in GAMEPAD:
		if Ajustes.jugador.has(id):
			cfg.set_value("gamepad", id, Ajustes.jugador[id])
	cfg.save(ARCHIVO)


static func _aplica_general() -> void:
	AudioServer.set_bus_volume_db(0, linear_to_db(maxf(volumen_general, 0.0001)))
	AudioServer.set_bus_mute(0, volumen_general <= 0.001)


# ------------------------------------------------------------ el panel

var _main: Node
var _panel: CanvasLayer
var _caja: PanelContainer
var _raton_antes := Input.MOUSE_MODE_VISIBLE
var _botones_tecla := {}         # tecla del juego -> Button
var _esperando: Key = KEY_NONE    # la tecla del juego a la que se le esta buscando otra
var _aviso: Label
var _mandos := {}                # id -> [control, valor Label, texto Callable]


func setup(main: Node) -> void:
	_main = main
	_carga()
	_monta()


func _monta() -> void:
	_panel = CanvasLayer.new()
	UIStyle.modal(_panel)
	_panel.layer = 91
	add_child(_panel)
	_caja = PanelContainer.new()
	_caja.theme = UIStyle.build_theme()
	_caja.position = Vector2(330, 60)
	_panel.add_child(_caja)
	var margen := MarginContainer.new()
	for lado in ["left", "right", "top", "bottom"]:
		margen.add_theme_constant_override("margin_" + lado, 12)
	_caja.add_child(margen)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 6)
	margen.add_child(col)
	var titulo := Label.new()
	titulo.text = "Controles y sonido"
	col.add_child(UIStyle.cabecera(titulo, "menu"))

	var pestanas := TabContainer.new()
	pestanas.custom_minimum_size = Vector2(640, 540)
	col.add_child(pestanas)
	pestanas.add_child(_pestana_teclado())
	pestanas.add_child(_pestana_raton())
	pestanas.add_child(_pestana_sonido())

	_aviso = Label.new()
	_aviso.add_theme_color_override("font_color", Color(1.0, 0.82, 0.4))
	col.add_child(_aviso)
	var pie := Label.new()
	pie.text = "Se guarda solo.   Mayús+F9 o Esc para cerrar"
	pie.add_theme_color_override("font_color", Color(0.58, 0.68, 0.78))
	col.add_child(pie)
	_panel.visible = false


func _rejilla(nombre: String, columnas: int) -> Array:
	var scroll := ScrollContainer.new()
	scroll.name = nombre
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var r := GridContainer.new()
	r.columns = columnas
	r.add_theme_constant_override("h_separation", 14)
	r.add_theme_constant_override("v_separation", 5)
	r.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(r)
	return [scroll, r]


func _seccion(r: GridContainer, texto: String) -> void:
	var l := Label.new()
	l.text = texto
	l.add_theme_color_override("font_color", Color(0.42, 0.90, 1.00))
	r.add_child(l)
	for i in range(r.columns - 1):
		r.add_child(Control.new())


# ---- Teclado

func _pestana_teclado() -> Control:
	var sr := _rejilla("Teclado", 2)
	var r: GridContainer = sr[1]
	var grupo := ""
	for a in Teclas.ACCIONES:
		if a[0] != grupo:
			grupo = a[0]
			_seccion(r, tr(grupo).to_upper())
		var l := Label.new()
		l.text = a[2]
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.custom_minimum_size = Vector2(420, 0)
		r.add_child(l)
		var b := Button.new()
		b.custom_minimum_size = Vector2(150, 30)
		b.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		var g: Key = a[1]
		b.pressed.connect(func(): _espera(g))
		r.add_child(b)
		_botones_tecla[g] = b
	var fila := HBoxContainer.new()
	var rest := Button.new()
	rest.text = "Restaurar las teclas de serie"
	rest.pressed.connect(func():
		Teclas.restaura()
		_refresca_teclas()
		_aviso.text = tr("Teclas de serie."))
	fila.add_child(rest)
	r.add_child(fila)
	_refresca_teclas()
	return sr[0]


func _refresca_teclas() -> void:
	for g in _botones_tecla:
		var b: Button = _botones_tecla[g]
		var k: Key = Teclas.de(g)
		b.text = Teclas.nombre(k) + ("" if k == g else "  ✎")
		b.tooltip_text = tr("De serie: %s") % Teclas.nombre(g)


func _espera(g: Key) -> void:
	_esperando = g
	Teclas.escuchando = true
	(_botones_tecla[g] as Button).text = tr("Pulsa una tecla…")
	_aviso.text = tr("Pulsa la tecla nueva (Esc: dejarla como estaba).")


func _input(ev: InputEvent) -> void:
	if _esperando != KEY_NONE and ev is InputEventKey and ev.pressed and not ev.echo:
		get_viewport().set_input_as_handled()
		var k: Key = (ev as InputEventKey).keycode
		var g := _esperando
		_esperando = KEY_NONE
		Teclas.escuchando = false
		if k == KEY_ESCAPE:
			_aviso.text = ""
		elif k in Teclas.FIJAS:
			_aviso.text = tr("%s no se puede usar: es de los menús o del sistema.") % Teclas.nombre(k)
		else:
			var otra := Teclas.pon(g, k)
			_aviso.text = (tr("Intercambiada: lo que hacía %s pasa a %s.") % [Teclas.nombre(k), Teclas.nombre(Teclas.de(otra))]) \
				if otra != KEY_NONE else ""
		_refresca_teclas()
		return
	if not (ev is InputEventKey and ev.pressed and not ev.echo):
		return
	if (ev.keycode == KEY_F9 and ev.shift_pressed) or (ev.keycode == KEY_ESCAPE and abierto()):
		alterna()
		get_viewport().set_input_as_handled()


# ---- Ratón y gamepad

func _pestana_raton() -> Control:
	var sr := _rejilla("Ratón y gamepad", 2)
	var r: GridContainer = sr[1]
	_seccion(r, tr("RATÓN"))
	_desliza(r, "sens", "Sensibilidad del ratón", 0.2, 4.0, 0.05, sens_raton,
		func(x): return "×%.2f" % x, func(x):
			sens_raton = x
			_guarda())
	_casilla(r, "Invertir el ratón (arriba / abajo)", invertir_raton, func(si):
		invertir_raton = si
		_guarda())
	_seccion(r, tr("GAMEPAD"))
	_desliza(r, "gamepad_mirar_vel", "Velocidad de mirar con el stick derecho", 0.5, 8.0, 0.1,
		Ajustes.f("gamepad_mirar_vel", 3.0), func(x): return "%.1f" % x, func(x): _gp("gamepad_mirar_vel", x))
	_desliza(r, "gamepad_zona_muerta", "Zona muerta de los sticks", 0.0, 0.5, 0.01,
		Ajustes.f("gamepad_zona_muerta", 0.15), func(x): return "%d %%" % roundi(x * 100.0), func(x): _gp("gamepad_zona_muerta", x))
	_casilla(r, "Invertir la mirada con el stick (arriba / abajo)", Ajustes.i("gamepad_mirar_invertir", 0) != 0,
		func(si): _gp("gamepad_mirar_invertir", 1 if si else 0))
	_casilla(r, "Nave: empujar el stick baja el morro (como un avión)", Ajustes.i("gamepad_cabeceo_avion", 1) != 0,
		func(si): _gp("gamepad_cabeceo_avion", 1 if si else 0))
	return sr[0]


func _gp(id: String, x) -> void:
	Ajustes.jugador[id] = x
	_guarda()


func _desliza(r: GridContainer, id: String, texto: String, mn: float, mx: float, paso: float, valor: float,
		texto_de: Callable, al_cambiar: Callable) -> HSlider:
	var l := Label.new()
	l.text = texto
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	r.add_child(l)
	var h := HBoxContainer.new()
	var d := HSlider.new()
	d.min_value = mn
	d.max_value = mx
	d.step = paso
	d.value = valor
	d.custom_minimum_size = Vector2(180, 18)
	d.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var v := Label.new()
	v.custom_minimum_size = Vector2(64, 0)
	v.text = texto_de.call(valor)
	d.value_changed.connect(func(x: float):
		v.text = texto_de.call(x)
		al_cambiar.call(x))
	h.add_child(d)
	h.add_child(v)
	r.add_child(h)
	_mandos[id] = [d, v, texto_de]
	return d


func _casilla(r: GridContainer, texto: String, si: bool, al_cambiar: Callable) -> void:
	var l := Label.new()
	l.text = texto
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	r.add_child(l)
	var c := CheckBox.new()
	c.button_pressed = si
	c.text = "Sí" if si else "No"
	c.toggled.connect(func(x: bool):
		c.text = "Sí" if x else "No"
		al_cambiar.call(x))
	r.add_child(c)


# ---- Sonido

func _pestana_sonido() -> Control:
	var sr := _rejilla("Sonido", 2)
	var r: GridContainer = sr[1]
	_seccion(r, tr("VOLUMEN"))
	var pct := func(x): return "%d %%" % roundi(x * 100.0)
	_desliza(r, "general", "General", 0.0, 1.0, 0.01, volumen_general, pct, func(x):
		volumen_general = x
		_aplica_general()
		_guarda())
	_desliza(r, "musica", "Música  (M: silenciar)", 0.0, 1.0, 0.01, _lineal(_nodo("musica"), -14.0), pct, func(x):
		var m := _nodo("musica")
		if m:
			m.sube(_db(x) - float(m.volumen)))
	_desliza(r, "radio", "Radio de la nave  (T)", 0.0, 1.0, 0.01, _lineal(_nodo("radio"), -8.0), pct, func(x):
		var n := _nodo("radio")
		if n:
			n.pon_volumen(_db(x)))
	_desliza(r, "ia", "Voz de la IA de a bordo", 0.0, 1.0, 0.01, _lineal(_nodo("ia_nave"), -4.0), pct, func(x):
		var n := _nodo("ia_nave")
		if n:
			n.pon_volumen(_db(x)))
	return sr[0]


func _nodo(que: String) -> Node:
	if _main == null:
		return null
	var n = _main.get(que)
	return n if n is Node and is_instance_valid(n) else null


# Los volumenes de musica, radio e IA van en dB de -40 (nada) a 0; el deslizador, de 0 a 1.
static func _db(x: float) -> float:
	return -40.0 if x <= 0.005 else clampf(linear_to_db(x), -40.0, 0.0)


func _lineal(n: Node, defecto_db: float) -> float:
	var db := defecto_db
	if n != null and n.get("volumen") != null:
		db = float(n.volumen)
	return 0.0 if db <= -39.9 else clampf(db_to_linear(db), 0.0, 1.0)


func _refresca_sonido() -> void:
	for par in [["musica", "musica", -14.0], ["radio", "radio", -8.0], ["ia", "ia_nave", -4.0]]:
		if _mandos.has(par[0]):
			var d: HSlider = _mandos[par[0]][0]
			var x := _lineal(_nodo(par[1]), par[2])
			d.set_value_no_signal(x)
			(_mandos[par[0]][1] as Label).text = (_mandos[par[0]][2] as Callable).call(x)


# ------------------------------------------------------------ abrir y cerrar

func abierto() -> bool:
	return _panel != null and _panel.visible


func alterna() -> void:
	if abierto():
		_esperando = KEY_NONE
		Teclas.escuchando = false
		_aviso.text = ""
		_panel.visible = false
		Input.mouse_mode = _raton_antes
	else:
		_raton_antes = Input.mouse_mode
		_refresca_teclas()
		_refresca_sonido()
		_panel.visible = true
		UIStyle.aparece(_caja)
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
