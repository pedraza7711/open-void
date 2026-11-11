extends PanelContainer

# GREMIO Y MERCADO DE CIUDAD
#
# Se abre desde el mercado de la ciudad (CityMarket, boton "Gremio y
# mercado") con la nave posada. Cuatro pestañas:
#
#   Gremio      los encargos del Gremio de Forjadores de esta ciudad:
#               entregar lo fabricado y cobrar segun la calidad.
#   Mercado     lo que otros pilotos venden en el sistema; se compra en
#               la ciudad donde esta.
#   Tus piezas  lo fabricado: venderlo al NPC (40 %) o ponerlo a la venta.
#   Lotes       de que lote es el mineral de la bodega.
#
# Todo lo decide server/industria.js; esto es un mando a distancia.

const CORTOS := {"pur": "P", "dur": "D", "con": "C", "ene": "E", "est": "S"}

var _tabs: TabContainer
var _gremio: VBoxContainer
var _mercado: VBoxContainer
var _mias: VBoxContainer
var _lotes: VBoxContainer
var _titulo: Label
var _aviso: Label
var _aviso_t := 0.0

var _tablon: Array = []
var _ofertas: Array = []
var _mis_ofertas: Array = []
var _npc: Dictionary = {}
var _inv: Array = []
var _bodega: Dictionary = {}
var _ciudad: Dictionary = {}
var _precios: Dictionary = {}      # item id -> precio que se va a pedir
var esperando := false


func _ready() -> void:
	name = "IndustriaCiudad"
	visible = false
	anchor_left = 0.5
	anchor_right = 0.5
	anchor_top = 0.5
	anchor_bottom = 0.5
	offset_left = -440
	offset_right = 440
	offset_top = -300
	offset_bottom = 300
	var margen := MarginContainer.new()
	for lado in ["left", "right", "top", "bottom"]:
		margen.add_theme_constant_override("margin_" + lado, 14)
	add_child(margen)
	var caja := VBoxContainer.new()
	caja.add_theme_constant_override("separation", 8)
	margen.add_child(caja)
	var cab := HBoxContainer.new()
	caja.add_child(cab)
	_titulo = Label.new()
	_titulo.text = "⚒ Gremio y mercado"
	_titulo.add_theme_font_size_override("font_size", 20)
	_titulo.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cab.add_child(_titulo)
	var cerrar := Button.new()
	cerrar.text = "Cerrar"
	cerrar.pressed.connect(func(): visible = false)
	cab.add_child(cerrar)
	_tabs = TabContainer.new()
	_tabs.size_flags_vertical = Control.SIZE_EXPAND_FILL
	caja.add_child(_tabs)
	_gremio = _pestana("Gremio")
	_mercado = _pestana("Mercado")
	_mias = _pestana("Tus piezas")
	_lotes = _pestana("Lotes de la bodega")
	_aviso = Label.new()
	_aviso.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_aviso.add_theme_font_size_override("font_size", 14)
	_aviso.visible = false
	caja.add_child(_aviso)
	NetworkManager.industria.connect(_al_industria)


func _pestana(nombre: String) -> VBoxContainer:
	var sc := ScrollContainer.new()
	sc.name = nombre
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_tabs.add_child(sc)
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_theme_constant_override("separation", 6)
	sc.add_child(v)
	return v


func abre() -> void:
	visible = true
	refresca()


func alterna() -> void:
	if visible:
		visible = false
	else:
		abre()


func refresca() -> void:
	NetworkManager.send_industria("c_gremio")
	NetworkManager.send_industria("c_mercado")
	NetworkManager.send_industria("c_lotes")


func _pide(tipo: String, datos: Dictionary = {}) -> void:
	esperando = true
	NetworkManager.send_industria(tipo, datos)


func _process(delta: float) -> void:
	if _aviso_t > 0.0:
		_aviso_t -= delta
		if _aviso_t <= 0.0:
			_aviso.visible = false


func _dice(t: String, bien: bool) -> void:
	_aviso.text = t
	_aviso.add_theme_color_override("font_color", Color(0.55, 0.95, 0.6) if bien else Color(1.0, 0.6, 0.55))
	_aviso.visible = true
	_aviso_t = 4.0


func _al_industria(d: Dictionary) -> void:
	var tipo := str(d.get("type", ""))
	if tipo == "s_lotes":
		_bodega = d.get("bodega", {})
		if visible:
			_dibuja_lotes()
		return
	if tipo != "s_gremio" and tipo != "s_mercado" and tipo != "s_taller":
		return
	if d.get("estado") is Dictionary:
		_inv = (d["estado"] as Dictionary).get("inv", [])
	if tipo == "s_gremio":
		esperando = false
		_tablon = d.get("tablon", [])
		if d.get("ciudad") is Dictionary:
			_ciudad = d["ciudad"]
		if not bool(d.get("ok", false)) and str(d.get("motivo", "")) != "":
			_dice(str(d["motivo"]), false)
		elif d.get("entrega") is Dictionary:
			var e: Dictionary = d["entrega"]
			var t := tr("Encargo entregado: +%s cr (calidad media %s).") % [_miles(int(e.get("pago", 0))), _c(float(e.get("calidad", 0)))]
			if str(e.get("planoNombre", "")) != "":
				t += tr(" ¡El gremio te regala un plano: %s!") % str(e["planoNombre"])
			_dice(t, true)
	elif tipo == "s_mercado":
		esperando = false
		_ofertas = d.get("ofertas", [])
		_mis_ofertas = d.get("mias", [])
		_npc = {}
		for x in d.get("npc", []):
			_npc[str(x.get("id", ""))] = int(x.get("precio", 0))
		if d.get("ciudad") is Dictionary:
			_ciudad = d["ciudad"]
		if not bool(d.get("ok", false)) and str(d.get("motivo", "")) != "":
			_dice(str(d["motivo"]), false)
		elif d.get("venta") is Dictionary:
			_dice(tr("Vendido al NPC: %s por %s cr.") % [str(d["venta"].get("nombre", "")), _miles(int(d["venta"].get("pago", 0)))], true)
	if visible:
		_dibuja()


func _dibuja() -> void:
	_titulo.text = tr("⚒ Gremio y mercado") + ((" · " + str(_ciudad.get("nombre", ""))) if not _ciudad.is_empty() else "")
	_dibuja_gremio()
	_dibuja_mercado()
	_dibuja_mias()
	_dibuja_lotes()


func _vacia(c: Node) -> void:
	for h in c.get_children():
		c.remove_child(h)
		h.queue_free()


func _texto(t: String, tam: int = 14, color: Color = Color(0.9, 0.93, 0.97)) -> Label:
	var l := Label.new()
	l.text = t
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.add_theme_font_size_override("font_size", tam)
	l.add_theme_color_override("font_color", color)
	return l


func _boton(t: String, apagado: bool, accion: Callable) -> Button:
	var b := Button.new()
	b.text = t
	b.disabled = apagado
	b.pressed.connect(accion)
	return b


func _c(v: float) -> String:
	return ("%.2f" % v).replace(".", ",")


func _miles(n: int) -> String:
	var s := str(absi(n))
	var out := ""
	while s.length() > 3:
		out = "." + s.substr(s.length() - 3) + out
		s = s.substr(0, s.length() - 3)
	return ("-" if n < 0 else "") + s + out


func _cuantos_valen(plano: String, minimo: float) -> int:
	var n := 0
	for x in _inv:
		if str(x.get("plano", "")) == plano and float(x.get("calidad", 0)) >= minimo - 0.000001 and not bool(x.get("averiada", false)):
			n += 1
	return n


func _dibuja_gremio() -> void:
	_vacia(_gremio)
	if _tablon.is_empty():
		_gremio.add_child(_texto("El gremio no tiene encargos ahora mismo (o no estás posado en la ciudad)."))
		return
	_gremio.add_child(_texto(str(_tablon[0].get("gremio", "Gremio de Forjadores")), 16))
	_gremio.add_child(_texto("Entrega lo que piden con la calidad mínima o más. Paga más cuanta más calidad. Si superas lo pedido en 0,20 (o es tu primer encargo), el gremio te regala un plano que no se vende en ninguna tienda.", 12, Color(0.65, 0.72, 0.82)))
	for c in _tablon:
		var fila := HBoxContainer.new()
		fila.add_theme_constant_override("separation", 8)
		var tengo := _cuantos_valen(str(c.get("plano", "")), float(c.get("calidadMin", 0)))
		var n := int(c.get("n", 1))
		var txt := tr("%s%d × %s, calidad ≥ %s · %s–%s cr · quedan %d h · tienes %d") % [
			"⚡ URGENTE · " if bool(c.get("urgente", false)) else "", n, str(c.get("nombre", "")), _c(float(c.get("calidadMin", 0))),
			_miles(int(c.get("pagoMin", 0))), _miles(int(c.get("pagoBueno", 0))), int(c.get("quedaH", 0)), tengo]
		fila.add_child(_texto(txt, 13, Color(0.55, 0.95, 0.6) if tengo >= n else Color(0.9, 0.93, 0.97)))
		var id := str(c.get("id", ""))
		fila.add_child(_boton("Entregar", tengo < n or esperando, func(): _pide("c_gremio_entrega", {"id": id})))
		_gremio.add_child(fila)


func _dibuja_mercado() -> void:
	_vacia(_mercado)
	_mercado.add_child(_texto("A la venta en este sistema", 16))
	if _ofertas.is_empty():
		_mercado.add_child(_texto("Nadie vende nada todavía. Pon tus piezas a la venta desde «Tus piezas».", 13, Color(0.65, 0.72, 0.82)))
	var aqui := str(_ciudad.get("id", ""))
	for o in _ofertas:
		var it: Dictionary = o.get("item", {})
		var fila := HBoxContainer.new()
		var txt := tr("%s · calidad %s · %s cr · de %s en %s") % [str(it.get("nombre", "")), _c(float(it.get("calidad", 0))),
			_miles(int(o.get("precio", 0))), str(o.get("vendedor", "")), str(o.get("ciudadNombre", ""))]
		if str(it.get("tipo", "")) == "pieza":
			txt += tr(" · +%s %s · aguante %s h") % [_c(float(it.get("mejoraModulo", 0))), str(it.get("unidad", "")), _c(float(it.get("aguanteH", 0)))]
		fila.add_child(_texto(txt, 13))
		var id := str(o.get("id", ""))
		var en_otra := str(o.get("ciudadId", "")) != aqui
		fila.add_child(_boton("En otra ciudad" if en_otra else "Comprar", en_otra or esperando, func(): _pide("c_mercado_compra", {"id": id})))
		_mercado.add_child(fila)
	_mercado.add_child(HSeparator.new())
	_mercado.add_child(_texto("Lo que tienes a la venta", 16))
	if _mis_ofertas.is_empty():
		_mercado.add_child(_texto("Nada.", 13, Color(0.65, 0.72, 0.82)))
	for o in _mis_ofertas:
		var it: Dictionary = o.get("item", {})
		var fila := HBoxContainer.new()
		fila.add_child(_texto(tr("%s · %s cr · en %s%s") % [str(it.get("nombre", "")), _miles(int(o.get("precio", 0))), str(o.get("ciudadNombre", "")),
			" · CADUCADA (recógela)" if bool(o.get("caducado", false)) else ""], 13))
		var id := str(o.get("id", ""))
		fila.add_child(_boton("Retirar", esperando, func(): _pide("c_mercado_retira", {"id": id})))
		_mercado.add_child(fila)


func _dibuja_mias() -> void:
	_vacia(_mias)
	if _inv.is_empty():
		_mias.add_child(_texto("No tienes nada fabricado. El taller está en tu casa: tecla [N] a pie junto a ella."))
		return
	_mias.add_child(_texto("El NPC paga el 40 % de su valor. En el mercado pones tú el precio; se cobra aunque estés desconectado. Lo que no se venda en 7 días vuelve a tu taller.", 12, Color(0.65, 0.72, 0.82)))
	for x in _inv:
		var id := str(x.get("id", ""))
		var fila := HBoxContainer.new()
		fila.add_theme_constant_override("separation", 6)
		var txt := tr("%s · calidad %s") % [str(x.get("nombre", "")), _c(float(x.get("calidad", 0)))]
		if str(x.get("tipo", "")) == "pieza":
			txt += tr(" · aguante %s/%s h%s") % [_c(float(x.get("aguanteH", 0))), _c(float(x.get("aguanteMaxH", 0))), " · MONTADA" if bool(x.get("montada", false)) else ""]
		fila.add_child(_texto(txt, 13))
		var npc := int(_npc.get(id, 0))
		fila.add_child(_boton(tr("NPC: %s cr") % _miles(npc), npc <= 0 or esperando, func(): _pide("c_npc_vende", {"item": id})))
		var sp := SpinBox.new()
		sp.min_value = 1
		sp.max_value = 10000000
		sp.step = 10
		sp.value = int(_precios.get(id, int(x.get("valor", 100))))
		sp.custom_minimum_size = Vector2(110, 0)
		sp.value_changed.connect(func(v): _precios[id] = int(v))
		fila.add_child(sp)
		fila.add_child(_boton("A la venta", esperando, func(): _pide("c_mercado_vende", {"item": id, "precio": int(_precios.get(id, int(sp.value)))})))
		_mias.add_child(fila)


func _dibuja_lotes() -> void:
	_vacia(_lotes)
	if _bodega.is_empty():
		_lotes.add_child(_texto("La bodega está vacía."))
		return
	_lotes.add_child(_texto("La ciudad compra por clase, pero paga de 0,7 a 1,3 veces según la pureza media (P) de lo que vendes.", 12, Color(0.65, 0.72, 0.82)))
	for clase in _bodega.keys():
		for l in _bodega[clase]:
			var a: Dictionary = l.get("attr", {})
			var partes: Array = []
			for k in ["pur", "dur", "con", "ene", "est"]:
				partes.append("%s%d" % [CORTOS[k], int(a.get(k, 0))])
			var txt := tr("%s «%s» × %d — %s · precio ×%s") % [clase, str(l.get("nombre", "")), int(l.get("n", 0)), " ".join(partes),
				_c(0.7 + 0.6 * float(a.get("pur", 0)) / 1000.0)]
			if str(l.get("excepcional", "")) != "":
				txt += " · ★"
			_lotes.add_child(_texto(txt, 13))
