extends PanelContainer

# ============================================================
#  LA BOLSA DE UN CAIDO, ABIERTA AL LADO DE LA MOCHILA
#
#  [E] sobre una bolsa del suelo ya no lo mete todo de golpe: la abre aqui,
#  junto a tu mochila (MochilaGlobal), y se pasa lo que se quiera:
#    - clic en algo de la bolsa, o arrastrarlo a tu mochila: te lo llevas
#      (lo que quepa);
#    - arrastrar algo de tu mochila a la bolsa (o clic derecho → «Dejar en
#      la bolsa»): lo dejas, para hacer sitio;
#    - «Cogerlo todo»: lo de antes.
#  Como la mochila, no cambia nada por su cuenta: pide y espera s_bolsa.
# ============================================================

const COLUMNAS := 5
const TAM := 76

signal cerrar_pedido

var bolsa_id := ""
var _titulo: Label
var _rejilla: GridContainer
var _info: Label
var _cosas: Array = []


class HuecoBolsa extends Button:
	var i := 0
	var panel: Node = null

	func _get_drag_data(_pos: Vector2) -> Variant:
		if text == "":
			return null
		var vista := Label.new()
		vista.text = text
		set_drag_preview(vista)
		return {"bolsa_idx": i}

	func _can_drop_data(_pos: Vector2, d: Variant) -> bool:
		return d is Dictionary and d.has("hueco")

	func _drop_data(_pos: Vector2, d: Variant) -> void:
		panel.deja(int(d["hueco"]))


func _ready() -> void:
	# Modal (UIStyle): con el panel abierto las letras y el gamepad son suyos (Gamepad.gd, fase 3).
	UIStyle.modal(self)
	set_anchors_preset(Control.PRESET_CENTER)
	custom_minimum_size = Vector2(COLUMNAS * (TAM + 6) + 40, 0)
	offset_top = -230
	var estilo := StyleBoxFlat.new()
	estilo.bg_color = Color(0.08, 0.05, 0.03, 0.94)
	estilo.border_color = Color(1.0, 0.7, 0.3, 0.7)
	estilo.set_border_width_all(2)
	estilo.set_corner_radius_all(6)
	estilo.set_content_margin_all(16)
	add_theme_stylebox_override("panel", estilo)

	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 10)
	add_child(col)
	_titulo = Label.new()
	_titulo.add_theme_font_size_override("font_size", 20)
	_titulo.add_theme_color_override("font_color", Color(1.0, 0.75, 0.4))
	col.add_child(_titulo)
	var sub := Label.new()
	sub.text = "Clic: coger · arrastra desde tu mochila: dejar"
	sub.add_theme_font_size_override("font_size", 12)
	sub.add_theme_color_override("font_color", Color(0.85, 0.75, 0.6, 0.85))
	col.add_child(sub)
	_rejilla = GridContainer.new()
	_rejilla.columns = COLUMNAS
	_rejilla.add_theme_constant_override("h_separation", 6)
	_rejilla.add_theme_constant_override("v_separation", 6)
	col.add_child(_rejilla)
	for i in 20:
		var h := HuecoBolsa.new()
		h.i = i
		h.panel = self
		h.custom_minimum_size = Vector2(TAM, TAM)
		h.clip_text = true
		h.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		h.add_theme_font_size_override("font_size", 11)
		h.pressed.connect(_toma.bind(i))
		h.mouse_entered.connect(_describe.bind(i))
		_rejilla.add_child(h)
	_info = Label.new()
	_info.custom_minimum_size = Vector2(0, 40)
	_info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_info.add_theme_color_override("font_color", Color(0.9, 0.82, 0.72))
	col.add_child(_info)
	var fila := HBoxContainer.new()
	fila.add_theme_constant_override("separation", 8)
	col.add_child(fila)
	var todo := Button.new()
	todo.text = "Cogerlo todo"
	todo.pressed.connect(func(): NetworkManager.send_estacion_bolsa(bolsa_id))
	fila.add_child(todo)
	var cerrar := Button.new()
	cerrar.text = "Cerrar [E]"
	cerrar.pressed.connect(func(): cerrar_pedido.emit())
	fila.add_child(cerrar)
	NetworkManager.bolsa_abierta.connect(_al_llegar)


func abre(id: String) -> void:
	bolsa_id = id
	_cosas = []
	_titulo.text = "🎒 BOLSA"
	_info.text = "Abriendo…"
	_pinta()
	NetworkManager.send_bolsa_mira(id)


func deja(hueco: int) -> void:
	if bolsa_id != "":
		NetworkManager.send_bolsa_deja(bolsa_id, hueco)


func _toma(i: int) -> void:
	if bolsa_id != "" and i < _cosas.size():
		NetworkManager.send_bolsa_toma(bolsa_id, i)


func _al_llegar(d: Dictionary) -> void:
	if str(d.get("bolsaId", "")) != bolsa_id:
		return
	_cosas = d.get("cosas", [])
	var dueno := str(d.get("dueno", ""))
	if dueno == "Caja":
		_titulo.text = "📦 CAJA"
	else:
		_titulo.text = tr("🎒 BOLSA") + ((tr(" DE ") + dueno.to_upper()) if dueno != "" else "")
	_info.text = str(d.get("razon", ""))
	if _info.text == "" and _cosas.is_empty():
		_info.text = "Vacía. Puedes dejar aquí lo que no te sirva."
	_pinta()


func _pinta() -> void:
	for i in _rejilla.get_child_count():
		var b := _rejilla.get_child(i) as Button
		if i >= _cosas.size():
			b.text = ""
			b.modulate = Color(1, 1, 1, 0.55)
			b.disabled = true
			continue
		var c: Dictionary = _cosas[i]
		var f: Dictionary = NetworkManager.catalogo_objetos.get(str(c["id"]), {})
		b.text = tr("%s\n×%d") % [str(f.get("nombre", c["id"])), int(c["n"])]
		b.modulate = load("res://scripts/InventarioPanel.gd").COLORES.get(str(f.get("tipo", "")), Color.WHITE)
		b.disabled = false


func _describe(i: int) -> void:
	if i >= _cosas.size():
		return
	var c: Dictionary = _cosas[i]
	var f: Dictionary = NetworkManager.catalogo_objetos.get(str(c["id"]), {})
	var valor := int(f.get("valor", 0))
	_info.text = tr("%s · %s%s") % [str(f.get("nombre", c["id"])), str(f.get("tipo", "")),
		(tr("  ·  vale %d cr/u") % valor) if valor > 0 else ""]


## Soltar algo de la mochila en cualquier parte de la bolsa (no solo en un hueco).
func _can_drop_data(_pos: Vector2, d: Variant) -> bool:
	return d is Dictionary and d.has("hueco")


func _drop_data(_pos: Vector2, d: Variant) -> void:
	deja(int(d["hueco"]))
