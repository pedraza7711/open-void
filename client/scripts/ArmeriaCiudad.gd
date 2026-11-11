extends PanelContainer

# ARMERIA DE CIUDAD
#
# Se abre desde el mercado de la ciudad (CityMarket, boton "Armería") con la
# nave posada. Vende armas de mano y cargadores de celulas; lo comprado va a
# la mochila. Precios y lo que hay los decide server/armeria.js.

var _lista: VBoxContainer
var _creditos: Label
var _aviso: Label
var _aviso_t := 0.0


func _ready() -> void:
	name = "ArmeriaCiudad"
	visible = false
	anchor_left = 0.5
	anchor_right = 0.5
	anchor_top = 0.5
	anchor_bottom = 0.5
	offset_left = -330
	offset_right = 330
	offset_top = -280
	offset_bottom = 280
	var margen := MarginContainer.new()
	for lado in ["left", "right", "top", "bottom"]:
		margen.add_theme_constant_override("margin_" + lado, 14)
	add_child(margen)
	var caja := VBoxContainer.new()
	caja.add_theme_constant_override("separation", 8)
	margen.add_child(caja)
	var cab := HBoxContainer.new()
	caja.add_child(cab)
	var titulo := Label.new()
	titulo.text = "Armería"
	titulo.add_theme_font_size_override("font_size", 20)
	titulo.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cab.add_child(titulo)
	_creditos = Label.new()
	_creditos.add_theme_font_size_override("font_size", 15)
	cab.add_child(_creditos)
	var cerrar := Button.new()
	cerrar.text = "Cerrar"
	cerrar.pressed.connect(func(): visible = false)
	cab.add_child(cerrar)
	var nota := Label.new()
	nota.text = "Lo que compres va a la mochila. Las armas se equipan desde ella."
	nota.add_theme_font_size_override("font_size", 13)
	nota.modulate = Color(1, 1, 1, 0.7)
	caja.add_child(nota)
	var sc := ScrollContainer.new()
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	caja.add_child(sc)
	_lista = VBoxContainer.new()
	_lista.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_lista.add_theme_constant_override("separation", 6)
	sc.add_child(_lista)
	_aviso = Label.new()
	_aviso.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_aviso.add_theme_font_size_override("font_size", 14)
	_aviso.visible = false
	caja.add_child(_aviso)
	NetworkManager.armeria.connect(_al_armeria)


func abre() -> void:
	visible = true
	NetworkManager.pide_armeria()


func alterna() -> void:
	if visible:
		visible = false
	else:
		abre()


func _process(delta: float) -> void:
	if _aviso_t > 0.0:
		_aviso_t -= delta
		if _aviso_t <= 0.0:
			_aviso.visible = false


func _al_armeria(data: Dictionary) -> void:
	_creditos.text = tr("%d cr") % int(data.get("credits", 0))
	var res = data.get("resultado")
	if res is Dictionary:
		if bool(res.get("ok", false)):
			_avisa(tr("Comprado: %s (%d cr).") % [str(res.get("nombre", "")), int(res.get("coste", 0))], Color(0.6, 1.0, 0.6))
		else:
			_avisa(str(res.get("motivo", "No se pudo comprar.")), Color(1.0, 0.6, 0.5))
	_pinta(data.get("ofertas", []), int(data.get("credits", 0)))


func _pinta(ofertas: Array, creditos: int) -> void:
	for h in _lista.get_children():
		h.queue_free()
	var armas := ofertas.filter(func(o): return o.get("arma") != null)
	var resto := ofertas.filter(func(o): return o.get("arma") == null)
	_seccion("Armas")
	for o in armas:
		_fila(o, creditos)
	_seccion("Cargadores")
	for o in resto:
		_fila(o, creditos)


func _seccion(texto: String) -> void:
	var l := Label.new()
	l.text = texto
	l.add_theme_font_size_override("font_size", 16)
	l.modulate = Color(1.0, 0.85, 0.5)
	_lista.add_child(l)


func _fila(o: Dictionary, creditos: int) -> void:
	var fila := HBoxContainer.new()
	fila.add_theme_constant_override("separation", 10)
	_lista.add_child(fila)
	var textos := VBoxContainer.new()
	textos.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	fila.add_child(textos)
	var nombre := Label.new()
	nombre.text = str(o.get("nombre", ""))
	nombre.add_theme_font_size_override("font_size", 15)
	textos.add_child(nombre)
	var a = o.get("arma")
	if a is Dictionary:
		var ficha := Label.new()
		ficha.text = tr("Daño %d · %.2f s entre disparos · cargador %d · alcance %d m") % [
			int(a.get("dano", 0)), float(a.get("cadencia", 0)), int(a.get("cargador", 0)), int(a.get("alcance", 0))]
		ficha.add_theme_font_size_override("font_size", 12)
		ficha.modulate = Color(1, 1, 1, 0.65)
		textos.add_child(ficha)
	var precio := int(o.get("precio", 0))
	var etiqueta := Label.new()
	etiqueta.text = tr("%d cr") % precio
	etiqueta.custom_minimum_size = Vector2(80, 0)
	etiqueta.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	fila.add_child(etiqueta)
	var b := Button.new()
	b.text = "Comprar"
	b.disabled = creditos < precio
	var id := str(o.get("id", ""))
	b.pressed.connect(func(): NetworkManager.send_armeria_compra(id, 1))
	fila.add_child(b)


func _avisa(texto: String, color: Color) -> void:
	_aviso.text = texto
	_aviso.modulate = color
	_aviso.visible = true
	_aviso_t = 4.0
