extends PanelContainer

# ============================================================
#  LA MOCHILA DEL PILOTO
#
#  Muestra la mochila tal como la dijo el servidor (NetworkManager.
#  inventario, que llega en s_inventario) y le pide cambios: mover o juntar
#  pilas arrastrando, equipar un arma, tirar o vender. Nunca cambia nada por
#  su cuenta; espera a la mochila nueva.
# ============================================================

const COLUMNAS := 5
const TAM := 76
const COLORES := {
	"arma": Color(1.0, 0.55, 0.3),
	"municion": Color(0.95, 0.85, 0.35),
	"consumible": Color(0.4, 1.0, 0.55),
	"botin": Color(0.45, 0.8, 1.0),
	"llave": Color(0.85, 0.5, 1.0),
	"plano": Color(0.55, 0.75, 1.0),
}

const UIStyle = preload("res://scripts/UIStyle.gd")

var _rejilla: GridContainer
var _arma: Label
var _info: Label
var _menu: PopupMenu
var _hueco_menu := -1
var puede_vender := false
var tecla_cerrar := "[TAB]"
# La bolsa del suelo abierta al lado (BolsaPanel), o "".
var bolsa_id := ""


class Hueco extends Button:
	var i := 0
	var panel: Node = null

	func _get_drag_data(_pos: Vector2) -> Variant:
		if text == "":
			return null
		var vista := Label.new()
		vista.text = text
		set_drag_preview(vista)
		return {"hueco": i}

	func _can_drop_data(_pos: Vector2, d: Variant) -> bool:
		return d is Dictionary and (d.has("hueco") or (d.has("bolsa_idx") and panel.bolsa_id != ""))

	func _drop_data(_pos: Vector2, d: Variant) -> void:
		if d.has("bolsa_idx"):
			# De la bolsa abierta a la mochila (el servidor busca sitio).
			NetworkManager.send_bolsa_toma(panel.bolsa_id, int(d["bolsa_idx"]))
		else:
			NetworkManager.send_inv_mueve(int(d["hueco"]), i)


func _ready() -> void:
	set_anchors_preset(Control.PRESET_CENTER)
	custom_minimum_size = Vector2(COLUMNAS * (TAM + 6) + 40, 0)
	offset_left = -custom_minimum_size.x / 2
	offset_top = -230
	# El tema comun: antes los huecos eran botones grises de Godot.
	theme = UIStyle.build_theme()
	var estilo := UIStyle.panel(Color(0.020, 0.050, 0.085, 0.97), UIStyle.COL_BORDER_BRIGHT, 8)
	estilo.set_content_margin_all(16)
	add_theme_stylebox_override("panel", estilo)

	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 10)
	add_child(col)
	var titulo := Label.new()
	titulo.text = "Mochila"
	col.add_child(UIStyle.cabecera(titulo, "mochila"))
	_arma = Label.new()
	col.add_child(_arma)
	_rejilla = GridContainer.new()
	_rejilla.columns = COLUMNAS
	_rejilla.add_theme_constant_override("h_separation", 6)
	_rejilla.add_theme_constant_override("v_separation", 6)
	col.add_child(_rejilla)
	for i in 20:
		var h := Hueco.new()
		h.i = i
		h.panel = self
		h.custom_minimum_size = Vector2(TAM, TAM)
		h.clip_text = true
		h.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		h.add_theme_font_size_override("font_size", 12)
		h.focus_mode = Control.FOCUS_NONE
		h.mouse_entered.connect(_describe.bind(i))
		h.gui_input.connect(_clic_hueco.bind(i))
		_rejilla.add_child(h)
	_info = Label.new()
	_info.custom_minimum_size = Vector2(0, 40)
	_info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_info.add_theme_color_override("font_color", Color(0.75, 0.82, 0.9))
	col.add_child(_info)
	var ayuda := Label.new()
	ayuda.text = tr("Arrastra para mover · clic derecho: opciones · %s cerrar") % tecla_cerrar
	ayuda.add_theme_font_size_override("font_size", 12)
	ayuda.add_theme_color_override("font_color", Color(0.6, 0.7, 0.8, 0.8))
	col.add_child(ayuda)
	_menu = PopupMenu.new()
	_menu.id_pressed.connect(_opcion)
	add_child(_menu)
	NetworkManager.inventario_cambio.connect(refresca)
	NetworkManager.inventario_venta.connect(_al_vender)
	# Lo que el servidor niega al usar algo (un plano que ya sabes, un
	# botiquin sin heridas...) se lee aqui, este donde este la mochila.
	NetworkManager.estacion_denegada.connect(_al_negar)
	refresca()


func _ficha(id: String) -> Dictionary:
	return NetworkManager.catalogo_objetos.get(id, {})


func refresca() -> void:
	if _rejilla == null:
		return
	var inv: Dictionary = NetworkManager.inventario
	var huecos: Array = inv.get("huecos", [])
	for i in _rejilla.get_child_count():
		var b := _rejilla.get_child(i) as Button
		var h = huecos[i] if i < huecos.size() else null
		if h == null:
			b.text = ""
			_pinta_hueco(b, Color(0, 0, 0, 0), false)
			continue
		var f := _ficha(str(h["id"]))
		b.text = tr("%s\n×%d") % [str(f.get("nombre", h["id"])), int(h["n"])]
		_pinta_hueco(b, COLORES.get(str(f.get("tipo", "")), UIStyle.COL_TEXT), true)
	var arma = inv.get("equipado", {}).get("arma")
	_arma.text = tr("En la mano: ") + (str(_ficha(str(arma)).get("nombre", arma)) if arma else "nada")


# El color del tipo va en el borde y en una franja, no tiñendo el boton
# entero; los vacios son una caja hundida, no un boton apagado.
func _pinta_hueco(b: Button, col: Color, lleno: bool) -> void:
	var normal := StyleBoxFlat.new()
	normal.set_corner_radius_all(5)
	normal.set_content_margin_all(5)
	if lleno:
		normal.bg_color = Color(col.r * 0.16, col.g * 0.16, col.b * 0.16 + 0.04, 0.95)
		normal.border_color = Color(col, 0.75)
		normal.set_border_width_all(1)
		normal.border_width_top = 3
	else:
		normal.bg_color = Color(0.010, 0.025, 0.045, 0.95)
		normal.border_color = Color(0.14, 0.30, 0.40, 0.55)
		normal.set_border_width_all(1)
	var encima := normal.duplicate() as StyleBoxFlat
	encima.border_color = UIStyle.COL_CYAN if not lleno else col.lightened(0.3)
	encima.bg_color = normal.bg_color.lightened(0.06)
	b.add_theme_stylebox_override("normal", normal)
	b.add_theme_stylebox_override("hover", encima)
	b.add_theme_stylebox_override("pressed", encima)
	b.add_theme_color_override("font_color", col.lightened(0.45) if lleno else UIStyle.COL_TEXT_DIM)
	b.add_theme_color_override("font_hover_color", Color.WHITE)
	b.modulate = Color.WHITE


func _describe(i: int) -> void:
	var huecos: Array = NetworkManager.inventario.get("huecos", [])
	var h = huecos[i] if i < huecos.size() else null
	if h == null:
		_info.text = ""
		return
	var f := _ficha(str(h["id"]))
	var valor := int(f.get("valor", 0))
	_info.text = tr("%s · %s%s") % [str(f.get("nombre", h["id"])), str(f.get("tipo", "")),
		(tr("  ·  vale %d cr/u") % valor) if valor > 0 else ""]


func _clic_hueco(ev: InputEvent, i: int) -> void:
	if not (ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_RIGHT):
		return
	var huecos: Array = NetworkManager.inventario.get("huecos", [])
	if i >= huecos.size() or huecos[i] == null:
		return
	_hueco_menu = i
	var f := _ficha(str(huecos[i]["id"]))
	_menu.clear()
	if str(f.get("tipo", "")) == "arma":
		_menu.add_item("Llevar en la mano", 0)
	if str(huecos[i]["id"]) == "botiquin":
		_menu.add_item("Usar", 3)
	elif str(huecos[i]["id"]) == "celula_combustible":
		_menu.add_item("Echar al depósito (+25 u)", 3)
	elif str(f.get("tipo", "")) == "plano":
		# Se aprende para siempre y desaparece (servidor: usaDeInventario).
		_menu.add_item("Aprender", 3)
	if puede_vender and int(f.get("valor", 0)) > 0:
		_menu.add_item(tr("Vender (%d cr)") % (int(f.get("valor", 0)) * int(huecos[i]["n"])), 1)
	if bolsa_id != "":
		_menu.add_item("Dejar en la bolsa", 4)
	_menu.add_item("Tirar", 2)
	_menu.position = Vector2i(get_viewport().get_mouse_position())
	_menu.popup()


func _opcion(id: int) -> void:
	if _hueco_menu < 0:
		return
	match id:
		0:
			NetworkManager.send_inv_equipa(_hueco_menu)
		1:
			NetworkManager.send_inv_vende(_hueco_menu)
		2:
			NetworkManager.send_inv_tira(_hueco_menu)
		3:
			NetworkManager.send_inv_usa(_hueco_menu)
		4:
			if bolsa_id != "":
				NetworkManager.send_bolsa_deja(bolsa_id, _hueco_menu)


func _al_vender(d: Dictionary) -> void:
	if bool(d.get("ok", false)):
		_info.text = tr("Vendido: %d× %s por %d cr") % [int(d.get("n", 0)),
			str(_ficha(str(d.get("id", ""))).get("nombre", d.get("id", ""))), int(d.get("valor", 0))]
	else:
		_info.text = str(d.get("razon", ""))


func _al_negar(d: Dictionary) -> void:
	if visible:
		_info.text = str(d.get("razon", ""))


## Soltar algo de la bolsa abierta en cualquier parte de la mochila.
func _can_drop_data(_pos: Vector2, d: Variant) -> bool:
	return d is Dictionary and d.has("bolsa_idx") and bolsa_id != ""


func _drop_data(_pos: Vector2, d: Variant) -> void:
	NetworkManager.send_bolsa_toma(bolsa_id, int(d["bolsa_idx"]))
