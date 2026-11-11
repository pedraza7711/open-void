extends PanelContainer

# ============================================================
#  TIENDA DE DECORACION
#
#  Se abre en los locales de la galeria comercial del subte (GaleriaTiendas.gd),
#  con E sobre una pieza expuesta o sobre el vendedor: enseña lo de ese local
#  (abre_local) con su precio y cuantas unidades tienes ya; "Comprar" manda la orden y el
#  servidor decide -si estas en una ciudad, si te alcanza, si no pasas del tope-
#  y devuelve el inventario y los creditos que valen. Aqui no se resta nada.
#
#  Las piezas compradas quedan sin colocar en el inventario; se colocan en la casa
#  con [B], y quitarlas de la casa las devuelve.
# ============================================================

const ANCHO := 480.0
const ALTO := 660.0
const Iconos := preload("res://scripts/DecoIconos.gd")
const VistaPrevia := preload("res://scripts/DecoVistaPrevia.gd")

var _creditos: int = 0
var _en_ciudad: bool = false
var _ciudad: String = ""

var _titulo: Label
var _saldo: Label
var _categoria: OptionButton
var _busca: LineEdit
var _lista: ItemList
var _detalle: Label
var _vista: Control
var _aviso: Label
var _aviso_t: float = 0.0
var _btn1: Button
var _btn5: Button
var _esperando := false
# Solo para los bancos: abre y se queda abierta aunque la nave no este en una ciudad.
var forzar_abierta := false
var _espera_t := 0.0
# Lo que vende el local desde el que se abrio ([] = todo el catalogo) y lo que hay que dejar elegido.
var _filtro: Array = []
var _elegir: String = ""
var _raton_antes: int = -1


func _ready() -> void:
	# Modal (UIStyle): con el panel abierto las letras y el gamepad son suyos (Gamepad.gd, fase 3).
	UIStyle.modal(self)
	name = "DecoTienda"
	visible = false
	anchor_left = 0.5
	anchor_right = 0.5
	anchor_top = 0.5
	anchor_bottom = 0.5
	offset_left = -ANCHO / 2.0
	offset_right = ANCHO / 2.0
	offset_top = -ALTO / 2.0
	offset_bottom = ALTO / 2.0

	var margen := MarginContainer.new()
	for lado in ["left", "right", "top", "bottom"]:
		margen.add_theme_constant_override("margin_" + lado, 14)
	add_child(margen)
	var caja := VBoxContainer.new()
	caja.add_theme_constant_override("separation", 6)
	margen.add_child(caja)

	_titulo = Label.new()
	_titulo.text = "🛒 Tienda de decoración"
	_titulo.add_theme_font_size_override("font_size", 20)
	caja.add_child(_titulo)

	_saldo = Label.new()
	_saldo.add_theme_font_size_override("font_size", 13)
	_saldo.add_theme_color_override("font_color", Color(0.72, 0.80, 0.90))
	caja.add_child(_saldo)

	_categoria = OptionButton.new()
	_categoria.item_selected.connect(func(_i): _rellena())
	caja.add_child(_categoria)

	_busca = LineEdit.new()
	_busca.placeholder_text = "Buscar…"
	_busca.clear_button_enabled = true
	_busca.text_changed.connect(func(_t): _rellena())
	caja.add_child(_busca)

	_lista = ItemList.new()
	_lista.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_lista.custom_minimum_size = Vector2(0, 250)
	_lista.icon_mode = ItemList.ICON_MODE_LEFT
	_lista.fixed_icon_size = Vector2i(44, 44)
	_lista.item_selected.connect(func(i): _muestra_detalle(i))
	_lista.item_activated.connect(func(_i): _compra(1))
	caja.add_child(_lista)

	_vista = VistaPrevia.new()
	_vista.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	caja.add_child(_vista)

	_detalle = Label.new()
	_detalle.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_detalle.add_theme_font_size_override("font_size", 12)
	_detalle.add_theme_color_override("font_color", Color(0.75, 0.80, 0.90))
	_detalle.custom_minimum_size = Vector2(0, 36)
	caja.add_child(_detalle)

	var fila := HBoxContainer.new()
	fila.add_theme_constant_override("separation", 8)
	caja.add_child(fila)
	_btn1 = Button.new()
	_btn1.text = "Comprar 1"
	_btn1.pressed.connect(func(): _compra(1))
	fila.add_child(_btn1)
	_btn5 = Button.new()
	_btn5.text = "Comprar 5"
	_btn5.pressed.connect(func(): _compra(5))
	fila.add_child(_btn5)
	var cerrar := Button.new()
	cerrar.text = "Cerrar [Esc]"
	cerrar.pressed.connect(func(): cierra())
	fila.add_child(cerrar)

	_aviso = Label.new()
	_aviso.add_theme_font_size_override("font_size", 13)
	_aviso.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_aviso.visible = false
	caja.add_child(_aviso)

	var ayuda := Label.new()
	ayuda.text = "Doble clic para comprar una. Las piezas se colocan en tu casa con [B]."
	ayuda.add_theme_font_size_override("font_size", 11)
	ayuda.add_theme_color_override("font_color", Color(0.55, 0.62, 0.72))
	ayuda.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	caja.add_child(ayuda)

	NetworkManager.deco_catalogo_recibido.connect(_rellena)
	NetworkManager.deco_inventario_cambio.connect(_rellena)
	NetworkManager.deco_buy_result.connect(_al_resultado)


# El estado de la nave local, tal como llega del servidor.
func actualiza(estado: Dictionary) -> void:
	_creditos = int(estado.get("credits", 0))
	_en_ciudad = bool(estado.get("isLanded", false)) and str(estado.get("landedCityId", "")) != ""
	_ciudad = str(estado.get("landedCity", ""))
	if visible:
		if not _en_ciudad and not forzar_abierta:
			cierra()
			return
		_pinta_saldo()


func alterna() -> void:
	if visible:
		cierra()
		return
	if not _en_ciudad:
		var main := get_node_or_null("/root/Main")
		if main and main.get("hud_label"):
			main.hud_label.text = "🛒 La tienda de decoración solo abre con la nave posada en una ciudad"
		return
	abre()


func abre() -> void:
	_filtro = []
	_titulo.text = "🛒 Tienda de decoración"
	visible = true
	_libera_raton(true)
	_pinta_saldo()
	_rellena()


# Desde un local de la galeria: solo lo suyo (`ids`), con `elegido` ya
# seleccionado si viene. El piloto esta a pie: el raton se suelta aqui y lo
# recupera la galeria al cerrar.
func abre_local(ids: Array, elegido: String = "", titulo: String = "") -> void:
	_filtro = ids.duplicate()
	_elegir = elegido
	_titulo.text = "🛒 " + (titulo if titulo != "" else "Tienda de decoración")
	if _categoria != null:
		_categoria.clear()
	if _busca != null:
		_busca.text = ""
	visible = true
	if DisplayServer.get_name() != "headless":
		_raton_antes = Input.mouse_mode
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_pinta_saldo()
	_rellena()


func cierra() -> void:
	visible = false
	_vista.limpia()
	_libera_raton(false)
	_filtro = []


# Si se abre caminando por la ciudad, el raton hay que soltarlo; al cerrar se recupera.
func _libera_raton(libre: bool) -> void:
	if DisplayServer.get_name() == "headless":
		return
	var main := get_node_or_null("/root/Main")
	if main == null:
		return
	var hangar = main.get("current_hangar_node")
	if hangar != null and is_instance_valid(hangar):
		var piloto = hangar.get("fps_pilot")
		if piloto != null and is_instance_valid(piloto) and piloto.has_method("_capture_mouse"):
			piloto._capture_mouse(not libre)


func _unhandled_input(event: InputEvent) -> void:
	if visible and event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_ESCAPE:
		cierra()


func _process(delta: float) -> void:
	if _esperando:
		_espera_t -= delta
		if _espera_t <= 0.0:
			_esperando = false
			_dice("El servidor no ha contestado", false)
	if _aviso_t > 0.0:
		_aviso_t -= delta
		if _aviso_t <= 0.0:
			_aviso.visible = false


func _pinta_saldo() -> void:
	_saldo.text = tr("%s  ·  Tienes %s créditos") % [_ciudad if _ciudad != "" else "Ciudad", _miles(_creditos)]


func _rellena() -> void:
	if _lista == null:
		return
	var seleccionada := _id_elegido()
	if _elegir != "":
		seleccionada = _elegir
		_elegir = ""
	var lista: Array = NetworkManager.deco_lista
	if not _filtro.is_empty():
		lista = lista.filter(func(e): return _filtro.has(str(e.get("id", ""))))
	# Categorias, conservando la elegida.
	var actual := ""
	if _categoria.item_count > 0:
		actual = _categoria.get_item_text(_categoria.selected)
	var cats: Array = []
	for e in lista:
		var c := str(e.get("categoria", ""))
		if c != "" and not cats.has(c):
			cats.append(c)
	cats.sort()
	if _categoria.item_count != cats.size() + 1:
		_categoria.clear()
		_categoria.add_item("Todas")
		for c in cats:
			_categoria.add_item(str(c).replace("_", " ").capitalize())
		if actual != "":
			for i in range(_categoria.item_count):
				if _categoria.get_item_text(i) == actual:
					_categoria.select(i)
	var filtro_cat := ""
	if _categoria.selected > 0:
		filtro_cat = str(cats[_categoria.selected - 1])
	var texto := _busca.text.strip_edges().to_lower()
	_lista.clear()
	var elegir := -1
	for e in lista:
		if filtro_cat != "" and str(e.get("categoria", "")) != filtro_cat:
			continue
		var nombre := str(e.get("nombre", e.get("id", "")))
		if texto != "" and not nombre.to_lower().contains(texto):
			continue
		var tengo := int(NetworkManager.deco_inventario.get(str(e["id"]), 0))
		var linea := tr("%s  —  %s cr") % [nombre, _miles(int(e.get("precio", 0)))]
		if tengo > 0:
			linea += tr("   (tienes %d)") % tengo
		var idx := _lista.add_item(linea, Iconos.textura(str(e["id"])))
		_lista.set_item_metadata(idx, str(e["id"]))
		if str(e["id"]) == seleccionada:
			elegir = idx
	if elegir >= 0:
		_lista.select(elegir)
		_lista.ensure_current_is_visible()
		_muestra_detalle(elegir)
	else:
		_detalle.text = ""
	_pinta_botones()


func _id_elegido() -> String:
	var sel := _lista.get_selected_items() if _lista != null else PackedInt32Array()
	if sel.size() == 0:
		return ""
	return str(_lista.get_item_metadata(sel[0]))


func _muestra_detalle(i: int) -> void:
	var id := str(_lista.get_item_metadata(i))
	var e: Dictionary = NetworkManager.deco_catalogo.get(id, {})
	if e.is_empty():
		return
	_vista.muestra(str(e.get("modelo", "")))
	_detalle.text = tr("%s — %.2f × %.2f × %.2f m. %s") % [
		e.get("nombre", id), float(e["ancho"]), float(e["fondo"]), float(e["alto"]),
		{"interior": "Solo dentro.", "exterior": "Solo fuera.", "ambos": "Dentro o fuera.", "nave": "Para el interior de tu nave ([B] dentro de ella)."}.get(str(e.get("ambito", "interior")), "")]
	_pinta_botones()


func _pinta_botones() -> void:
	var id := _id_elegido()
	var e: Dictionary = NetworkManager.deco_catalogo.get(id, {})
	var precio := int(e.get("precio", 0))
	_btn1.disabled = id == "" or _esperando or _creditos < precio
	_btn5.disabled = id == "" or _esperando or _creditos < precio * 5


func _compra(n: int) -> bool:
	var id := _id_elegido()
	if id == "" or _esperando:
		return false
	if not bool(NetworkManager.get("is_connected_to_host")):
		_dice("Sin conexión con el servidor", false)
		return false
	_esperando = true
	_espera_t = 4.0
	NetworkManager.send_deco_buy(id, n)
	_pinta_botones()
	return true


func _al_resultado(info: Dictionary) -> void:
	_esperando = false
	_espera_t = 0.0
	_creditos = int(info.get("credits", _creditos))
	if bool(info.get("ok", false)):
		var e: Dictionary = NetworkManager.deco_catalogo.get(str(info.get("tipo", "")), {})
		_dice(tr("Comprado: %d × %s (-%s cr)") % [int(info.get("cantidad", 0)), str(e.get("nombre", info.get("tipo", ""))), _miles(int(info.get("coste", 0)))], true)
	else:
		_dice(_motivo(str(info.get("motivo", ""))), false)
	_pinta_saldo()
	_pinta_botones()


func _motivo(m: String) -> String:
	match m:
		"no_estas_en_ciudad":
			return "Hay que estar posado en la plataforma de una ciudad."
		"sin_creditos":
			return "No te alcanzan los créditos."
		"demasiadas":
			return "Ya tienes demasiadas de esas sin colocar."
		"cantidad_invalida":
			return "Cantidad no válida."
		"objeto_desconocido":
			return "Pieza desconocida."
		_:
			return "No se ha podido comprar."


func _dice(texto: String, bien: bool) -> void:
	_aviso.text = texto
	_aviso.add_theme_color_override("font_color", Color(0.55, 0.92, 0.6) if bien else Color(0.95, 0.6, 0.55))
	_aviso.visible = true
	_aviso_t = 3.5


func _miles(n: int) -> String:
	var s := str(absi(n))
	var out := ""
	var c := 0
	for i in range(s.length() - 1, -1, -1):
		out = s[i] + out
		c += 1
		if c % 3 == 0 and i > 0:
			out = "." + out
	return ("-" if n < 0 else "") + out
