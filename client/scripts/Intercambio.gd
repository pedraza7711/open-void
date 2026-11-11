extends Node

# ============================================================
#  INTERCAMBIO ENTRE PILOTOS
#
#  El servidor (server/comercio.js) lleva la mesa: que hay en cada lado,
#  quien esta listo, la version de la oferta y si se cierra. Aqui solo se
#  pinta y se pide:
#
#   - la tarjeta de una propuesta ("Kira te propone un intercambio"), con
#     Aceptar y Rechazar, y la de una caja que alguien te tiende en mano;
#   - la ventana de dos columnas: a la izquierda lo que tienes (creditos,
#     objetos de la mochila, mineral y cajas libres de tu bodega) y lo que
#     has puesto en la mesa; a la derecha lo que pone el otro, con el detalle
#     de cada caja. Abajo, [Listo] y, con los dos listos, [Confirmar]: la
#     confirmacion lleva la version que estas viendo, asi que si el otro
#     cambia algo en el ultimo segundo no vale y hay que volver a mirar;
#   - los avisos del comercio y el resultado, arriba en el centro.
#
#  Se abre al proponer (ficha, objetivo fijado, /comerciar Nombre) o al
#  aceptar una propuesta. [Esc] o [Cancelar] cierran la mesa sin mover nada.
# ============================================================

const UIStyle := preload("res://scripts/UIStyle.gd")
const ICONO := {"normal": "📦", "fragil": "🍷", "refrigerada": "❄️", "peligrosa": "☢️", "valiosa": "💎", "mineral": "⛏"}

## Lo pone MainManager.
var main = null

var trato: Dictionary = {}            # el ultimo s_trade
var cartera: Dictionary = {}          # el ultimo s_trade_cartera
var abierto := false
var _mi_oferta := {"creditos": 0, "objetos": [], "mineral": {}, "cajas": []}
var _envio_pendiente := 0.0
var _propuesta: Dictionary = {}
var _propuesta_hasta := 0.0
var _caja_ofrecida: Dictionary = {}
var _caja_hasta := 0.0
var _aviso_hasta := 0.0
var _modo_raton_antes := Input.MOUSE_MODE_VISIBLE
var _pintando := false

var _capa: CanvasLayer
var _ventana: PanelContainer
var _titulo: Label
var _col_tengo: VBoxContainer
var _col_mesa: VBoxContainer
var _col_el: VBoxContainer
var _creditos: SpinBox
var _estado: Label
var _btn_listo: Button
var _btn_confirma: Button
var _tarjeta: PanelContainer
var _tarjeta_txt: Label
var _tarjeta_si: Button
var _tarjeta_no: Button
var _aviso: Label


func _ready() -> void:
	name = "Intercambio"
	_construye()
	NetworkManager.comercio.connect(_al_mensaje)


# ---------------------------------------------------------------- pedir

## Proponer un intercambio a un piloto, por nombre o por id de su nave.
func propone(nombre: String = "", id: String = "") -> void:
	var d := {"type": "c_trade_propone"}
	if id != "":
		d["id"] = id
	else:
		d["nombre"] = nombre
	NetworkManager.send_json(d)


func cancela() -> void:
	NetworkManager.send_json({"type": "c_trade_cancela"})


func responde(si: bool) -> void:
	if not _propuesta.is_empty():
		NetworkManager.send_json({"type": "c_trade_responde", "si": si})
		_propuesta = {}
	elif not _caja_ofrecida.is_empty():
		NetworkManager.send_json({"type": "c_caja_da_responde", "si": si})
		_caja_ofrecida = {}
	_tarjeta.visible = false


func _manda_oferta() -> void:
	_mi_oferta["creditos"] = int(_creditos.value)
	NetworkManager.send_json({"type": "c_trade_oferta", "oferta": _mi_oferta.duplicate(true)})


# ---------------------------------------------------------------- recibir

func _al_mensaje(d: Dictionary) -> void:
	match str(d.get("type", "")):
		"s_trade":
			trato = d
			var yo: Dictionary = d.get("yo", {})
			_mi_oferta = _oferta_de_cliente(yo.get("oferta", {}))
			if str(d.get("estado", "")) == "abierto" and not abierto:
				_abre()
			_pinta()
		"s_trade_cartera":
			cartera = d
			_pinta()
		"s_trade_propuesta":
			_propuesta = d
			_caja_ofrecida = {}
			_propuesta_hasta = _ahora() + float(d.get("segundos", 60))
			_tarjeta_txt.text = tr("⇄ %s te propone un intercambio") % str(d.get("de", ""))
			_tarjeta_si.text = "Aceptar"
			_tarjeta_no.text = "Rechazar"
			_tarjeta.visible = true
		"s_caja_ofrecida":
			_caja_ofrecida = d
			_propuesta = {}
			_caja_hasta = _ahora() + float(d.get("segundos", 30))
			var c: Dictionary = d.get("caja", {})
			_tarjeta_txt.text = tr("📦 %s te tiende una caja: %s (%s, %d kg)") % [str(d.get("de", "")), str(c.get("nombre", "")),
				str(c.get("talla", "")), int(c.get("kg", 0))]
			_tarjeta_si.text = "Cogerla"
			_tarjeta_no.text = "No"
			_tarjeta.visible = true
		"s_trade_fin":
			var ok := bool(d.get("ok", false))
			if ok:
				_avisa("✔ " + str(d.get("texto", "")) + tr("  Recibes: ") + resumen(d.get("recibido", {})), UIStyle.COL_GREEN)
			else:
				_avisa("✕ " + str(d.get("texto", "")), UIStyle.COL_AMBER)
			trato = {}
			_propuesta = {}
			if _tarjeta.visible and _caja_ofrecida.is_empty():
				_tarjeta.visible = false
			_cierra()
		"s_trade_aviso":
			_avisa(str(d.get("texto", "")), UIStyle.COL_AMBER)
		"s_caja_traspaso":
			var t := str(d.get("texto", ""))
			if t != "":
				_avisa(("✔ " if bool(d.get("ok", false)) else "⚠ ") + t,
					UIStyle.COL_GREEN if bool(d.get("ok", false)) else UIStyle.COL_AMBER)


## Una oferta tal como la manda el servidor, en la forma en que se le pide.
func _oferta_de_cliente(o: Dictionary) -> Dictionary:
	var out := {"creditos": int(o.get("creditos", 0)), "objetos": [], "mineral": {}, "cajas": []}
	for x in o.get("objetos", []):
		out["objetos"].append({"id": str(x.get("id", "")), "n": int(x.get("n", 0))})
	var mi: Dictionary = o.get("mineral", {})
	for k in mi:
		out["mineral"][str(k)] = int(mi[k])
	for c in o.get("cajas", []):
		out["cajas"].append(str(c.get("id", "")))
	return out


## Una linea con lo que lleva una oferta (para avisos y para la ficha).
static func resumen(o: Dictionary) -> String:
	var partes := []
	if int(o.get("creditos", 0)) > 0:
		partes.append(_cr(int(o.get("creditos", 0))))
	for x in o.get("objetos", []):
		partes.append(Idioma.t("%d× %s") % [int(x.get("n", 0)), str(x.get("nombre", x.get("id", "")))])
	var mi: Dictionary = o.get("mineral", {})
	for k in mi:
		partes.append(Idioma.t("%d u de %s") % [int(mi[k]), str(k)])
	for c in o.get("cajas", []):
		partes.append(Idioma.t("caja %s (%s)") % [str(c.get("id", "")), str(c.get("nombre", ""))])
	return ", ".join(partes) if not partes.is_empty() else "nada"


static func _cr(n: int) -> String:
	var t := str(n)
	var out := ""
	while t.length() > 3:
		out = "." + t.substr(t.length() - 3) + out
		t = t.substr(0, t.length() - 3)
	return t + out + Idioma.t(" cr")


func _ahora() -> float:
	return Time.get_ticks_msec() / 1000.0


# ---------------------------------------------------------------- abrir y cerrar

func _abre() -> void:
	if not abierto:
		_modo_raton_antes = Input.mouse_mode
	abierto = true
	_ventana.visible = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	NetworkManager.send_json({"type": "c_trade_cartera"})


func _cierra() -> void:
	if not abierto:
		return
	abierto = false
	_ventana.visible = false
	Input.mouse_mode = _modo_raton_antes


func _unhandled_input(ev: InputEvent) -> void:
	if not (ev is InputEventKey and ev.pressed and not ev.echo):
		return
	if ev.keycode == KEY_ESCAPE and abierto:
		cancela()
		get_viewport().set_input_as_handled()


func _process(_delta: float) -> void:
	var t := _ahora()
	if _tarjeta.visible:
		var hasta := _propuesta_hasta if not _propuesta.is_empty() else _caja_hasta
		if t > hasta:
			_tarjeta.visible = false
			_propuesta = {}
			_caja_ofrecida = {}
	if _aviso.visible and t > _aviso_hasta:
		_aviso.visible = false
	if _envio_pendiente > 0.0 and t >= _envio_pendiente:
		_envio_pendiente = 0.0
		_manda_oferta()


func _avisa(texto: String, color: Color) -> void:
	_aviso.text = texto
	_aviso.add_theme_color_override("font_color", color)
	_aviso.visible = true
	_aviso_hasta = _ahora() + 7.0


# ---------------------------------------------------------------- pintar

func _construye() -> void:
	_capa = CanvasLayer.new()
	_capa.layer = 17
	add_child(_capa)

	_aviso = Label.new()
	_aviso.anchor_left = 0.5
	_aviso.anchor_right = 0.5
	_aviso.offset_left = -420
	_aviso.offset_right = 420
	_aviso.offset_top = 56
	_aviso.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_aviso.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_aviso.add_theme_font_size_override("font_size", 17)
	_aviso.add_theme_color_override("font_outline_color", UIStyle.COL_OUTLINE)
	_aviso.add_theme_constant_override("outline_size", 5)
	_aviso.visible = false
	_capa.add_child(_aviso)

	_tarjeta = PanelContainer.new()
	_tarjeta.add_theme_stylebox_override("panel", UIStyle.panel(UIStyle.COL_PANEL_BG_SOLID, UIStyle.COL_BORDER_BRIGHT, 8))
	_tarjeta.theme = UIStyle.build_theme()
	_tarjeta.anchor_left = 0.5
	_tarjeta.anchor_right = 0.5
	_tarjeta.offset_left = -260
	_tarjeta.offset_right = 260
	_tarjeta.offset_top = 200
	_tarjeta.visible = false
	_capa.add_child(_tarjeta)
	var m := _margen(10)
	_tarjeta.add_child(m)
	var v := VBoxContainer.new()
	m.add_child(v)
	_tarjeta_txt = _etiqueta("", UIStyle.COL_CYAN, 16)
	v.add_child(_tarjeta_txt)
	var f := HBoxContainer.new()
	f.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_child(f)
	_tarjeta_si = _boton("Aceptar", func(): responde(true))
	_tarjeta_no = _boton("Rechazar", func(): responde(false))
	f.add_child(_tarjeta_si)
	f.add_child(_tarjeta_no)

	_ventana = PanelContainer.new()

	# Modal (UIStyle): con el panel abierto las letras y el gamepad son suyos (Gamepad.gd, fase 3).

	UIStyle.modal(_ventana)
	_ventana.add_theme_stylebox_override("panel", UIStyle.panel(UIStyle.COL_PANEL_BG_SOLID, UIStyle.COL_BORDER_BRIGHT, 10))
	_ventana.theme = UIStyle.build_theme()
	_ventana.set_anchors_preset(Control.PRESET_CENTER)
	_ventana.custom_minimum_size = Vector2(980, 600)
	_ventana.offset_left = -490
	_ventana.offset_right = 490
	_ventana.offset_top = -300
	_ventana.offset_bottom = 300
	_ventana.visible = false
	_capa.add_child(_ventana)
	var mv := _margen(14)
	_ventana.add_child(mv)
	var cuerpo := VBoxContainer.new()
	cuerpo.add_theme_constant_override("separation", 8)
	mv.add_child(cuerpo)
	_titulo = _etiqueta("INTERCAMBIO", UIStyle.COL_CYAN, 20)
	cuerpo.add_child(_titulo)
	var cols := HBoxContainer.new()
	cols.size_flags_vertical = Control.SIZE_EXPAND_FILL
	cols.add_theme_constant_override("separation", 14)
	cuerpo.add_child(cols)

	# Columna 1: lo que tengo.
	var c1 := _columna(cols, "LO QUE TIENES", 1.0)
	var fc := HBoxContainer.new()
	var lc := _etiqueta("Créditos a poner:", UIStyle.COL_TEXT, 15)
	# Sin partir: dentro de una fila, una etiqueta que se parte se queda de una letra de ancho.
	lc.autowrap_mode = TextServer.AUTOWRAP_OFF
	fc.add_child(lc)
	_creditos = SpinBox.new()
	_creditos.min_value = 0
	_creditos.step = 1
	_creditos.allow_greater = false
	_creditos.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_creditos.value_changed.connect(func(_v):
		if not _pintando:
			_envio_pendiente = _ahora() + 0.6)
	fc.add_child(_creditos)
	c1.get_parent().get_parent().add_child(fc)
	c1.get_parent().get_parent().move_child(fc, 1)
	_col_tengo = c1
	# Columna 2: lo que he puesto.
	_col_mesa = _columna(cols, "TU OFERTA", 1.0)
	# Columna 3: lo que pone el otro.
	_col_el = _columna(cols, "SU OFERTA", 1.1)

	_estado = _etiqueta("", UIStyle.COL_TEXT_DIM, 15)
	cuerpo.add_child(_estado)
	var botones := HBoxContainer.new()
	botones.alignment = BoxContainer.ALIGNMENT_END
	botones.add_theme_constant_override("separation", 10)
	cuerpo.add_child(botones)
	_btn_listo = _boton("Listo", func():
		var yo: Dictionary = trato.get("yo", {})
		NetworkManager.send_json({"type": "c_trade_listo", "si": not bool(yo.get("listo", false))}))
	_btn_confirma = _boton("Confirmar intercambio", func():
		NetworkManager.send_json({"type": "c_trade_confirma", "version": int(trato.get("version", -1))}))
	botones.add_child(_boton("Cancelar [Esc]", cancela))
	botones.add_child(_btn_listo)
	botones.add_child(_btn_confirma)


func _columna(padre: Control, titulo: String, peso: float) -> VBoxContainer:
	var pc := PanelContainer.new()
	pc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pc.size_flags_stretch_ratio = peso
	pc.add_theme_stylebox_override("panel", UIStyle.panel(UIStyle.COL_PANEL_BG, UIStyle.COL_BORDER, 6))
	padre.add_child(pc)
	var m := _margen(8)
	pc.add_child(m)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	m.add_child(v)
	var t := _etiqueta(titulo, UIStyle.COL_AMBER, 15)
	t.name = "Titulo"
	v.add_child(t)
	var sc := ScrollContainer.new()
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	v.add_child(sc)
	var lista := VBoxContainer.new()
	lista.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lista.add_theme_constant_override("separation", 4)
	sc.add_child(lista)
	return lista


func _margen(n: int) -> MarginContainer:
	var m := MarginContainer.new()
	for k in ["margin_left", "margin_right", "margin_top", "margin_bottom"]:
		m.add_theme_constant_override(k, n)
	return m


func _etiqueta(t: String, c: Color, tam: int = 14) -> Label:
	var l := Label.new()
	l.text = t
	l.add_theme_color_override("font_color", c)
	l.add_theme_font_size_override("font_size", tam)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return l


func _boton(t: String, f: Callable) -> Button:
	var b := Button.new()
	b.text = t
	b.focus_mode = Control.FOCUS_NONE
	b.pressed.connect(f)
	return b


func _limpia(c: Node) -> void:
	for h in c.get_children():
		h.queue_free()


func _fila(padre: Control, texto: String, color: Color, boton: String = "", f: Callable = Callable()) -> void:
	var h := HBoxContainer.new()
	var l := _etiqueta(texto, color, 14)
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(l)
	if boton != "":
		h.add_child(_boton(boton, f))
	padre.add_child(h)


func _texto_caja(c: Dictionary) -> String:
	var t := tr("%s %s · %s · %d kg · %d %%") % [ICONO.get(str(c.get("categoria", "")), "📦"), str(c.get("nombre", "")),
		str(c.get("talla", "")), int(c.get("kg", 0)), int(c.get("estado", 100))]
	if int(c.get("unidades", 0)) > 0:
		t += tr(" · %d u") % int(c.get("unidades", 0))
	return t + "  [" + str(c.get("id", "")) + "]"


func _pinta() -> void:
	if not abierto:
		return
	_pintando = true
	var otro := str(trato.get("otro", ""))
	_titulo.text = tr("INTERCAMBIO CON ") + otro.to_upper()
	var yo: Dictionary = trato.get("yo", {})
	var el: Dictionary = trato.get("el", {})

	# Lo que tengo: sin lo que ya esta en la mesa.
	_limpia(_col_tengo)
	_creditos.max_value = float(cartera.get("creditos", 0))
	_creditos.set_value_no_signal(float(_mi_oferta.get("creditos", 0)))
	_col_tengo.add_child(_etiqueta(tr("Tienes %s") % _cr(int(cartera.get("creditos", 0))), UIStyle.COL_TEXT_DIM, 13))
	for o in cartera.get("objetos", []):
		var id := str(o.get("id", ""))
		var queda := int(o.get("n", 0)) - _puestos_objeto(id)
		if queda > 0:
			_fila(_col_tengo, tr("%d× %s") % [queda, str(o.get("nombre", id))], UIStyle.COL_TEXT, "+1", func(): _pon_objeto(id, 1))
	var mi: Dictionary = cartera.get("mineral", {})
	for k in mi:
		var queda := int(mi[k]) - int(_mi_oferta["mineral"].get(k, 0))
		if queda > 0:
			var paso := maxi(1, mini(queda, 10))
			_fila(_col_tengo, tr("⛏ %d u de %s") % [queda, str(k)], UIStyle.COL_TEXT, tr("+%d") % paso, func(): _pon_mineral(str(k), paso))
	for c in cartera.get("cajas", []):
		var cid := str(c.get("id", ""))
		if not _mi_oferta["cajas"].has(cid):
			_fila(_col_tengo, _texto_caja(c), UIStyle.COL_TEXT, "+", func(): _pon_caja(cid))
	if _col_tengo.get_child_count() <= 1:
		_col_tengo.add_child(_etiqueta("Nada más que ofrecer: objetos de la mochila, mineral y cajas sin contrato de tu bodega.",
			UIStyle.COL_TEXT_DIM, 13))

	# Mi oferta.
	_limpia(_col_mesa)
	_pinta_oferta(_col_mesa, yo.get("oferta", {}), true)
	_pon_titulo(_col_mesa, tr("TU OFERTA") + ("  ✔ LISTO" if bool(yo.get("listo", false)) else ""))

	# La suya.
	_limpia(_col_el)
	_pinta_oferta(_col_el, el.get("oferta", {}), false)
	_pon_titulo(_col_el, tr("OFERTA DE ") + otro.to_upper() + ("  ✔ LISTO" if bool(el.get("listo", false)) else ""))

	var listos := bool(yo.get("listo", false)) and bool(el.get("listo", false))
	_btn_listo.text = "Ya no estoy listo" if bool(yo.get("listo", false)) else "Listo"
	_btn_confirma.disabled = not listos or bool(yo.get("confirma", false))
	if bool(yo.get("confirma", false)):
		_estado.text = tr("Has confirmado. Esperando a que %s confirme...") % otro
	elif listos:
		_estado.text = "Los dos estáis listos: revisa su oferta y confirma. Si algo cambia, vuelve a empezar."
	elif bool(el.get("listo", false)):
		_estado.text = tr("%s está listo. Pulsa Listo cuando estés conforme.") % otro
	else:
		_estado.text = "Pon lo que quieras ofrecer. Cualquier cambio quita los Listo de los dos."
	_pintando = false


func _pon_titulo(lista: VBoxContainer, t: String) -> void:
	var l = lista.get_parent().get_parent().get_node_or_null("Titulo")
	if l:
		l.text = t


func _pinta_oferta(padre: VBoxContainer, o: Dictionary, mia: bool) -> void:
	var vacia := true
	if int(o.get("creditos", 0)) > 0:
		vacia = false
		_fila(padre, "💰 " + _cr(int(o.get("creditos", 0))), UIStyle.COL_GREEN)
	for x in o.get("objetos", []):
		vacia = false
		var id := str(x.get("id", ""))
		if mia:
			_fila(padre, tr("%d× %s") % [int(x.get("n", 0)), str(x.get("nombre", id))], UIStyle.COL_TEXT, "−1", func(): _pon_objeto(id, -1))
		else:
			_fila(padre, tr("%d× %s") % [int(x.get("n", 0)), str(x.get("nombre", id))], UIStyle.COL_TEXT)
	var mi: Dictionary = o.get("mineral", {})
	for k in mi:
		vacia = false
		if mia:
			_fila(padre, tr("⛏ %d u de %s") % [int(mi[k]), str(k)], UIStyle.COL_TEXT, "Quitar", func(): _pon_mineral(str(k), -int(mi[k])))
		else:
			_fila(padre, tr("⛏ %d u de %s") % [int(mi[k]), str(k)], UIStyle.COL_TEXT)
	for c in o.get("cajas", []):
		vacia = false
		var cid := str(c.get("id", ""))
		if mia:
			_fila(padre, _texto_caja(c), UIStyle.COL_TEXT, "Quitar", func(): _quita_caja(cid))
		else:
			_fila(padre, _texto_caja(c), UIStyle.COL_TEXT)
	if vacia:
		padre.add_child(_etiqueta("(nada todavía)", UIStyle.COL_TEXT_DIM, 13))


func _puestos_objeto(id: String) -> int:
	for x in _mi_oferta["objetos"]:
		if str(x["id"]) == id:
			return int(x["n"])
	return 0


func _pon_objeto(id: String, n: int) -> void:
	var lista: Array = _mi_oferta["objetos"]
	for x in lista:
		if str(x["id"]) == id:
			x["n"] = int(x["n"]) + n
			if int(x["n"]) <= 0:
				lista.erase(x)
			_manda_oferta()
			return
	if n > 0:
		lista.append({"id": id, "n": n})
	_manda_oferta()


func _pon_mineral(k: String, n: int) -> void:
	var v := int(_mi_oferta["mineral"].get(k, 0)) + n
	if v <= 0:
		_mi_oferta["mineral"].erase(k)
	else:
		_mi_oferta["mineral"][k] = v
	_manda_oferta()


func _pon_caja(id: String) -> void:
	if not _mi_oferta["cajas"].has(id):
		_mi_oferta["cajas"].append(id)
	_manda_oferta()


func _quita_caja(id: String) -> void:
	_mi_oferta["cajas"].erase(id)
	_manda_oferta()
