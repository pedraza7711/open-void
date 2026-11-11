extends Node

# TALLER DE FABRICACION
#
# [N], a pie y cerca de tu casa (o el boton "Taller" del almacen). Con el
# mineral del almacen y las cajas refinadas guardadas en casa se fabrican
# componentes; con componentes, piezas de nave y consumibles.
#
# No decide nada: todo lo calcula server/taller.js y llega en s_taller.
# Lo unico que se calcula aqui es la CALIDAD PREVISTA antes de empezar,
# con los mismos pesos que manda el servidor, para que se vea que lote
# conviene sin gastar nada.
#
# Pestañas: Fabricar (planos, ingredientes y el prototipo con sus
# tiradas), En serie (planos fijados y la cola), Piezas (lo fabricado:
# montar, desmontar, reparar) y Lotes (de que lote es cada unidad).
#
# Vive mientras dura el desembarco, como el almacen: lo crea HangarInterior.

const ALCANCE := 34.0
const NOMBRES := {
	"pur": "Pureza", "dur": "Dureza", "con": "Conductividad", "ene": "Energía", "est": "Estabilidad",
	"principal": "Rendimiento", "aguante": "Aguante", "rendimiento": "Rendimiento",
}
const CORTOS := {"pur": "P", "dur": "D", "con": "C", "ene": "E", "est": "S"}
const CAPAS := {"comp": "⚙", "pieza": "🛠", "cons": "💊", "deco": "🛋"}
const ORDEN_CAPAS := ["comp", "pieza", "cons", "deco"]
const RESULTADOS := {
	"critico": "¡Éxito crítico! +0,04",
	"exito": "Éxito: +0,02",
	"nada": "Sin cambios",
	"fallo": "Fallo: −0,01",
	"roto": "¡Fallo crítico! El prototipo se ha roto y los ingredientes se han perdido.",
}

var fps_pilot: Node3D = null
var planet_node: Node3D = null
var main_manager: Node = null

var visible_panel := false
var esperando := false
var _espera_t := 0.0

var _estado: Dictionary = {}
var _lotes: Dictionary = {}
var _plano_sel := ""
var _elegidas: Dictionary = {}     # plano -> Array de ids de opcion
var _modelo_sel: Dictionary = {}   # plano de muebles -> id del modelo elegido
var _fijado_sel := ""
var _serie_n := 1
var _nombre_fijado := ""
var _refresco := 0.0

var _capa: CanvasLayer
var _panel: PanelContainer
var _tabs: TabContainer
var _lista_planos: ItemList
var _detalle: VBoxContainer
var _serie: VBoxContainer
var _inv: VBoxContainer
var _lotes_box: VBoxContainer
var _mejoras_box: VBoxContainer
var _pie: Label
var _btn_mejora: Button
var _aviso: Label
var _aviso_t := 0.0


func setup(p_pilot: Node3D, p_planet: Node3D, p_main: Node) -> void:
	fps_pilot = p_pilot
	planet_node = p_planet
	main_manager = p_main


func _ready() -> void:
	name = "TallerPanel"
	_construye_ui()
	var red := _red()
	if red:
		red.industria.connect(_al_industria)


func _red() -> Node:
	return get_node_or_null("/root/NetworkManager")


# ------------------------------------------------------------
#  Apertura (las mismas reglas que el almacen)
# ------------------------------------------------------------

func _planet_id() -> String:
	if planet_node != null and is_instance_valid(planet_node) and "player_id" in planet_node:
		return str(planet_node.get("player_id"))
	return ""


func _casa() -> Dictionary:
	var red := _red()
	return red.mi_casa_en(_planet_id()) if red else {}


func _holder() -> Node3D:
	if planet_node == null or not is_instance_valid(planet_node) or not ("planet_housing" in planet_node):
		return null
	var v = planet_node.get("planet_housing")
	var c := _casa()
	if v == null or not is_instance_valid(v) or c.is_empty():
		return null
	return v.nodo_de_casa(str(c["id"]))


func por_que_no() -> String:
	if fps_pilot == null or not is_instance_valid(fps_pilot):
		return "Tienes que estar a pie"
	if _casa().is_empty():
		return "No tienes vivienda: el taller está en casa. Reclama una parcela con [V]"
	var h := _holder()
	if h == null or fps_pilot.global_position.distance_to(h.global_position) > ALCANCE:
		return "Acércate a tu casa: el banco de taller está allí"
	return ""


func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey and event.pressed and not event.echo):
		return
	if event.keycode == KEY_N and not event.ctrl_pressed and not event.alt_pressed:
		var deco := get_parent().get_node_or_null("DecoModo") if get_parent() else null
		if deco != null and str(deco.get("estado")) != "":
			return
		alterna()
		get_viewport().set_input_as_handled()
	elif event.keycode == KEY_ESCAPE and visible_panel:
		cierra()
		get_viewport().set_input_as_handled()


func alterna() -> void:
	if visible_panel:
		cierra()
		return
	var motivo := por_que_no()
	if motivo != "":
		_dice(motivo, false)
		return
	abre()


func abre() -> void:
	visible_panel = true
	_panel.visible = true
	UIStyle.aparece(_panel)
	_libera_raton(true)
	_pide("c_taller")
	_pide("c_lotes")


func cierra() -> void:
	visible_panel = false
	_panel.visible = false
	_libera_raton(false)


func _libera_raton(libre: bool) -> void:
	if DisplayServer.get_name() == "headless":
		return
	if fps_pilot != null and is_instance_valid(fps_pilot) and fps_pilot.has_method("_capture_mouse"):
		fps_pilot._capture_mouse(not libre)


func _process(delta: float) -> void:
	if esperando:
		_espera_t -= delta
		if _espera_t <= 0.0:
			esperando = false
			_dice("El servidor no ha contestado", false)
	if _aviso_t > 0.0:
		_aviso_t -= delta
		if _aviso_t <= 0.0:
			_aviso.visible = false
	if not visible_panel:
		return
	if por_que_no() != "":
		_dice(por_que_no(), false)
		cierra()
		return
	# Con algo en cola, se pregunta de vez en cuando para ver el reloj.
	_refresco -= delta
	if _refresco <= 0.0:
		_refresco = 5.0
		if (_estado.get("cola", []) as Array).size() > 0 and not esperando:
			_pide("c_taller")


# ------------------------------------------------------------
#  Ordenes
# ------------------------------------------------------------

func _pide(tipo: String, datos: Dictionary = {}) -> void:
	var red := _red()
	if red == null or not bool(red.get("is_connected_to_host")):
		_dice("Sin conexión con el servidor", false)
		return
	if tipo != "c_lotes":
		esperando = true
		_espera_t = 4.0
	red.send_industria(tipo, datos)


func _elegidas_de(plano: String) -> Array:
	if not _elegidas.has(plano):
		_elegidas[plano] = []
	return _elegidas[plano]


func empieza() -> void:
	_pide("c_taller_empieza", {"plano": _plano_sel, "elegidas": _elegidas_de(_plano_sel),
		"modelo": str(_modelo_sel.get(_plano_sel, ""))})


func experimenta(stat: String) -> void:
	_pide("c_taller_experimenta", {"stat": stat})


func termina(fijar: bool) -> void:
	_pide("c_taller_termina", {"fijar": fijar, "nombre": _nombre_fijado})


func abandona() -> void:
	_pide("c_taller_abandona")


func en_serie() -> void:
	var f := _fijado(_fijado_sel)
	if f.is_empty():
		return
	_pide("c_taller_serie", {"fijado": _fijado_sel, "n": _serie_n, "elegidas": _elegidas_de(str(f.get("plano", "")))})


# ------------------------------------------------------------
#  Respuestas
# ------------------------------------------------------------

func _al_industria(d: Dictionary) -> void:
	var tipo := str(d.get("type", ""))
	if tipo == "s_lotes":
		_lotes = d
		if visible_panel:
			_dibuja_lotes()
		return
	if tipo != "s_taller" and tipo != "s_gremio" and tipo != "s_mercado":
		return
	if d.get("estado") is Dictionary:
		_estado = d["estado"]
	if tipo == "s_taller":
		esperando = false
		_espera_t = 0.0
		if not bool(d.get("ok", false)) and str(d.get("motivo", "")) != "":
			_dice(str(d["motivo"]), false)
		elif str(d.get("resultado", "")) != "":
			var r := str(d["resultado"])
			_dice(tr("%s — %s") % [str(NOMBRES.get(str(d.get("stat", "")), "")), str(RESULTADOS.get(r, r))], r != "roto" and r != "fallo")
		elif d.get("item") is Dictionary:
			var it: Dictionary = d["item"]
			if str(it.get("tipo", "")) == "cons":
				_dice(tr("Fabricado: %d × %s (a la mochila)") % [int(it.get("n", 1)), str(it.get("objeto", ""))], true)
			elif str(it.get("tipo", "")) == "deco":
				_dice(tr("Fabricado: %s, calidad %s (al inventario de decoración: colócalo para que dé su mejora)") % [
					str(it.get("nombre", "")), _c(float(it.get("calidad", 0)))], true)
			else:
				_dice(tr("Fabricado: %s, calidad %s") % [str(it.get("nombre", "")), _c(float(it.get("calidad", 0)))], true)
		elif int(d.get("serie", 0)) > 0:
			_dice(tr("En cola: %d") % int(d["serie"]), true)
		_pide("c_lotes")
	if visible_panel:
		_dibuja()


func _dice(texto: String, bien: bool) -> void:
	if _aviso == null:
		return
	_aviso.text = texto
	_aviso.add_theme_color_override("font_color", Color(0.55, 0.95, 0.6) if bien else Color(1.0, 0.6, 0.55))
	_aviso.visible = true
	_aviso_t = 3.5


# ------------------------------------------------------------
#  Interfaz
# ------------------------------------------------------------

func _construye_ui() -> void:
	_capa = CanvasLayer.new()
	_capa.name = "CapaTaller"
	_capa.layer = 27
	add_child(_capa)

	_panel = PanelContainer.new()

	UIStyle.modal(_panel)
	_panel.name = "PanelTaller"
	_panel.visible = false
	_panel.anchor_left = 0.5
	_panel.anchor_right = 0.5
	_panel.anchor_top = 0.5
	_panel.anchor_bottom = 0.5
	_panel.offset_left = -480
	_panel.offset_right = 480
	_panel.offset_top = -330
	_panel.offset_bottom = 330
	_capa.add_child(_panel)

	var margen := MarginContainer.new()
	for lado in ["left", "right", "top", "bottom"]:
		margen.add_theme_constant_override("margin_" + lado, 14)
	_panel.add_child(margen)
	var caja := VBoxContainer.new()
	caja.add_theme_constant_override("separation", 8)
	margen.add_child(caja)

	var titulo := Label.new()
	titulo.text = "Taller de fabricación"
	caja.add_child(UIStyle.cabecera(titulo, "taller"))

	_tabs = TabContainer.new()
	_tabs.size_flags_vertical = Control.SIZE_EXPAND_FILL
	caja.add_child(_tabs)

	# --- Fabricar ---
	var fab := HBoxContainer.new()
	fab.name = "Fabricar"
	fab.add_theme_constant_override("separation", 10)
	_tabs.add_child(fab)
	_lista_planos = ItemList.new()
	_lista_planos.custom_minimum_size = Vector2(250, 0)
	_lista_planos.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_lista_planos.item_selected.connect(func(i):
		_plano_sel = str(_lista_planos.get_item_metadata(i))
		_dibuja_detalle())
	fab.add_child(_lista_planos)
	_detalle = _scroll_vbox(fab)

	# --- En serie ---
	var serie := HBoxContainer.new()
	serie.name = "En serie"
	_tabs.add_child(serie)
	_serie = _scroll_vbox(serie)

	# --- Piezas ---
	var inv := HBoxContainer.new()
	inv.name = "Piezas y componentes"
	_tabs.add_child(inv)
	_inv = _scroll_vbox(inv)

	# --- Lotes ---
	var lot := HBoxContainer.new()
	lot.name = "Lotes"
	_tabs.add_child(lot)
	_lotes_box = _scroll_vbox(lot)

	# --- Mejoras de los muebles fabricados ---
	var mej := HBoxContainer.new()
	mej.name = "Mejoras de los muebles"
	_tabs.add_child(mej)
	_mejoras_box = _scroll_vbox(mej)

	var pie := HBoxContainer.new()
	pie.add_theme_constant_override("separation", 10)
	caja.add_child(pie)
	_pie = Label.new()
	_pie.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_pie.add_theme_font_size_override("font_size", 13)
	_pie.add_theme_color_override("font_color", Color(0.72, 0.78, 0.88))
	pie.add_child(_pie)
	_btn_mejora = Button.new()
	_btn_mejora.pressed.connect(func(): _pide("c_taller_mejora"))
	pie.add_child(_btn_mejora)
	var cerrar := Button.new()
	cerrar.text = "Cerrar [N]"
	cerrar.pressed.connect(func(): cierra())
	pie.add_child(cerrar)

	_aviso = Label.new()
	_aviso.name = "AvisoTaller"
	_aviso.visible = false
	_aviso.anchor_left = 0.5
	_aviso.anchor_right = 0.5
	_aviso.anchor_top = 0.93
	_aviso.anchor_bottom = 0.93
	_aviso.offset_left = -440
	_aviso.offset_right = 440
	_aviso.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_aviso.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_aviso.add_theme_font_size_override("font_size", 17)
	_aviso.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	_aviso.add_theme_constant_override("outline_size", 6)
	_capa.add_child(_aviso)


func _scroll_vbox(padre: Control) -> VBoxContainer:
	var sc := ScrollContainer.new()
	sc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	padre.add_child(sc)
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_theme_constant_override("separation", 6)
	sc.add_child(v)
	return v


func _vacia(c: Node) -> void:
	for h in c.get_children():
		c.remove_child(h)
		h.queue_free()


func _texto(t: String, tam: int = 14, color: Color = Color(0.9, 0.93, 0.97)) -> Label:
	var l := Label.new()
	l.text = t
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.add_theme_font_size_override("font_size", tam)
	l.add_theme_color_override("font_color", color)
	return l


# Una etiqueta de una linea y ancho fijo, para las filas.
func _etiqueta(t: String, ancho: int, tam: int = 14, color: Color = Color(0.9, 0.93, 0.97)) -> Label:
	var l := Label.new()
	l.text = t
	l.custom_minimum_size = Vector2(ancho, 0)
	l.clip_text = true
	l.add_theme_font_size_override("font_size", tam)
	l.add_theme_color_override("font_color", color)
	return l


func _boton(t: String, apagado: bool, accion: Callable) -> Button:
	var b := Button.new()
	b.text = t
	b.disabled = apagado or esperando
	b.pressed.connect(accion)
	return b


## La ayuda (F12) abierta en la wiki, en esa ficha.
func _abre_wiki(ficha: String) -> void:
	var ayuda := get_tree().get_first_node_in_group("ayuda_juego")
	if ayuda and ayuda.has_method("abre_wiki"):
		ayuda.abre_wiki(ficha)


func _c(v: float) -> String:
	return ("%.2f" % v).replace(".", ",")


func _attr_txt(a: Dictionary) -> String:
	var partes: Array = []
	for k in ["pur", "dur", "con", "ene", "est"]:
		partes.append("%s%d" % [CORTOS[k], int(a.get(k, 0))])
	return " ".join(partes)


func _plano(id: String) -> Dictionary:
	for p in _estado.get("planos", []):
		if str(p.get("id", "")) == id:
			return p
	return {}


func _fijado(id: String) -> Dictionary:
	for f in _estado.get("fijados", []):
		if str(f.get("id", "")) == id:
			return f
	return {}


func _dibuja() -> void:
	if _estado.is_empty():
		return
	_pie.text = tr("Taller nivel %d/%d · Reputación de fabricante %d · %d puntos de experimentación · cola %d/%d · %d/%d guardados") % [
		int(_estado.get("nivel", 0)), int(_estado.get("nivelMax", 3)), int(_estado.get("rep", 0)),
		int(_estado.get("puntos", 3)), (_estado.get("cola", []) as Array).size(), int(_estado.get("colaMax", 3)),
		(_estado.get("inv", []) as Array).size(), int(_estado.get("invMax", 80))]
	var coste = _estado.get("costeMejora")
	_btn_mejora.visible = coste != null
	if coste != null:
		_btn_mejora.text = tr("Mejorar taller (%s cr)") % _miles(int(coste))
		_btn_mejora.disabled = esperando
	_dibuja_planos()
	_dibuja_detalle()
	_dibuja_serie()
	_dibuja_inv()
	_dibuja_lotes()
	_dibuja_mejoras()


func _dibuja_planos() -> void:
	var sel := _plano_sel
	_lista_planos.clear()
	var planos: Array = (_estado.get("planos", []) as Array).duplicate()
	planos.sort_custom(func(a, b):
		if bool(a.get("sabe", false)) != bool(b.get("sabe", false)):
			return bool(a.get("sabe", false))
		return ORDEN_CAPAS.find(str(a.get("capa", ""))) < ORDEN_CAPAS.find(str(b.get("capa", ""))))
	for p in planos:
		var sabe := bool(p.get("sabe", false))
		var i := _lista_planos.add_item(("%s " % CAPAS.get(str(p.get("capa", "")), "")) + str(p.get("nombre", "")) + ("" if sabe else "  🔒"))
		_lista_planos.set_item_metadata(i, str(p.get("id", "")))
		if not sabe:
			_lista_planos.set_item_custom_fg_color(i, Color(0.5, 0.54, 0.6))
		if str(p.get("id", "")) == sel:
			_lista_planos.select(i)
	if _plano_sel == "" and _lista_planos.item_count > 0:
		_plano_sel = str(_lista_planos.get_item_metadata(0))
		_lista_planos.select(0)


# Las ranuras con sus cantidades de verdad: en un plano de muebles salen del
# tamaño del modelo elegido (server/taller.js, ranurasDe).
func _ranuras_de(p: Dictionary, modelo: String) -> Array:
	var ranuras: Array = p.get("ranuras", [])
	if str(p.get("capa", "")) != "deco":
		return ranuras
	var m := _modelo(p, modelo)
	if m.is_empty():
		return ranuras
	var ns: Array = m.get("ranuras", [])
	var out: Array = []
	for i in ranuras.size():
		var r: Dictionary = (ranuras[i] as Dictionary).duplicate()
		if i < ns.size():
			r["n"] = int(ns[i])
		out.append(r)
	return out


func _modelo(p: Dictionary, id: String) -> Dictionary:
	for m in p.get("modelos", []):
		if str(m.get("id", "")) == id:
			return m
	return {}


# La calidad prevista con los ingredientes elegidos, con los pesos del plano.
func _prevista(p: Dictionary, elegidas: Array, modelo: String = "") -> Dictionary:
	var ops: Array = (_estado.get("opciones", {}) as Dictionary).get(str(p.get("id", "")), [])
	var suma := {"pur": 0.0, "dur": 0.0, "con": 0.0, "ene": 0.0, "est": 0.0}
	var total := 0.0
	var ranuras: Array = _ranuras_de(p, modelo)
	for i in ranuras.size():
		var lista: Array = ops[i] if i < ops.size() else []
		var op := _opcion(lista, str(elegidas[i]) if i < elegidas.size() else "", int(ranuras[i].get("n", 1)))
		if op.is_empty():
			return {}
		var w := float(ranuras[i].get("peso", 1))
		var a: Dictionary = op.get("attr", {})
		for k in suma.keys():
			suma[k] += float(a.get(k, 0)) * w
		total += w
	if total <= 0.0:
		return {}
	var out := {}
	for s in (p.get("pesos", {}) as Dictionary).keys():
		var num := 0.0
		var den := 0.0
		for a in (p["pesos"][s] as Dictionary).keys():
			num += suma.get(a, 0.0) / total * float(p["pesos"][s][a])
			den += float(p["pesos"][s][a])
		out[s] = clampf(num / den / 1000.0, 0.0, 1.0) if den > 0.0 else 0.0
	return out


func _opcion(lista: Array, id: String, n: int) -> Dictionary:
	for o in lista:
		if str(o.get("id", "")) == id and int(o.get("disponible", 0)) >= n:
			return o
	for o in lista:
		if int(o.get("disponible", 0)) >= n:
			return o
	return {}


func _dibuja_detalle() -> void:
	_vacia(_detalle)
	var proto = _estado.get("proto")
	if proto is Dictionary:
		_dibuja_proto(proto)
		return
	var p := _plano(_plano_sel)
	if p.is_empty():
		_detalle.add_child(_texto("Elige un plano."))
		return
	_detalle.add_child(_texto("%s %s" % [CAPAS.get(str(p.get("capa", "")), ""), str(p.get("nombre", ""))], 18))
	var es_deco := str(p.get("capa", "")) == "deco"
	if not bool(p.get("sabe", false)):
		var donde := "en los encargos del Gremio de Forjadores (entregando por encima de lo pedido), en los pecios y en las estaciones abandonadas"
		if es_deco:
			donde = ("en las cajas raras de las estaciones abandonadas" if str(p.get("ambito", "")) == "casa"
				else "en las cajas raras de las bases del desierto") + tr(", en los pecios y en los encargos del Gremio de Forjadores")
		_detalle.add_child(_texto(tr("Todavía no sabes este plano. Se consigue ") + donde + ".", 13, Color(0.75, 0.75, 0.6)))
	var modelo := ""
	if es_deco:
		modelo = _elige_modelo(_detalle, p)
	_ranuras(_detalle, p, modelo)
	var prev := _prevista(p, _elegidas_de(str(p.get("id", ""))), modelo)
	if not prev.is_empty():
		var partes: Array = []
		for s in prev.keys():
			partes.append("%s %s" % [NOMBRES.get(s, s), _c(prev[s])])
		_detalle.add_child(_texto(tr("Calidad prevista: ") + " · ".join(partes), 15, Color(0.6, 0.9, 1.0)))
	_detalle.add_child(_boton("Empezar prototipo (gasta los ingredientes)", not bool(p.get("sabe", false)) or prev.is_empty()
		or (es_deco and modelo == ""), func(): empieza()))
	_detalle.add_child(_texto("Con el prototipo en el banco podrás experimentar: cada punto es una tirada que ves antes de pulsar. El fallo crítico rompe el prototipo.", 12, Color(0.65, 0.72, 0.82)))


# Plano de muebles: que da y que modelo se fabrica. Devuelve el elegido.
func _elige_modelo(padre: VBoxContainer, p: Dictionary) -> String:
	var id_plano := str(p.get("id", ""))
	for f in p.get("funciones", []):
		padre.add_child(_texto(tr("Mejora: ") + str(f), 13, Color(0.98, 0.82, 0.42)))
	padre.add_child(_texto("Solo los muebles fabricados dan mejora, según su calidad y el material que llevan: una pieza grande pide más mineral y da más, así que por unidad todas rinden igual. Se colocan desde el inventario de decoración, como los de la tienda.", 12, Color(0.65, 0.72, 0.82)))
	var modelos: Array = (p.get("modelos", []) as Array).duplicate()
	if modelos.is_empty():
		return ""
	modelos.sort_custom(func(a, b): return int(a.get("material", 0)) < int(b.get("material", 0)))
	var ob := OptionButton.new()
	var actual := str(_modelo_sel.get(id_plano, ""))
	var sel := 0
	for j in modelos.size():
		var m: Dictionary = modelos[j]
		ob.add_item(tr("%s · %d u de mineral") % [str(m.get("nombre", "")), int(m.get("material", 0))], j)
		if str(m.get("id", "")) == actual:
			sel = j
	ob.select(sel)
	_modelo_sel[id_plano] = str(modelos[sel].get("id", ""))
	ob.item_selected.connect(func(j):
		_modelo_sel[id_plano] = str(modelos[j].get("id", ""))
		_dibuja_detalle())
	padre.add_child(_texto(tr("Modelo (%d):") % modelos.size(), 13, Color(0.65, 0.72, 0.82)))
	padre.add_child(ob)
	return str(_modelo_sel[id_plano])


# Una fila por ranura: que pide y un desplegable con lo que hay.
func _ranuras(padre: VBoxContainer, p: Dictionary, modelo: String = "") -> void:
	var ops: Array = (_estado.get("opciones", {}) as Dictionary).get(str(p.get("id", "")), [])
	var elegidas := _elegidas_de(str(p.get("id", "")))
	var ranuras: Array = _ranuras_de(p, modelo)
	while elegidas.size() < ranuras.size():
		elegidas.append("")
	for i in ranuras.size():
		var r: Dictionary = ranuras[i]
		var pide := ""
		if str(r.get("comp", "")) != "":
			pide = tr("%d × %s") % [int(r.get("n", 1)), str(r.get("compNombre", ""))]
		else:
			pide = tr("%d u de %s") % [int(r.get("n", 1)), " / ".join(r.get("clases", []))]
		var lista: Array = ops[i] if i < ops.size() else []
		# Lo que pide y, al lado, de donde sale: la ficha de la wiki de la ayuda
		# (el componente, o el grupo de material con todo lo que vale).
		var fila := HBoxContainer.new()
		var et := _texto("%s: %s" % [str(r.get("nombre", "")), pide], 13, Color(0.65, 0.72, 0.82))
		et.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		fila.add_child(et)
		var ficha := str(r.get("compNombre", "")) if str(r.get("comp", "")) != "" else "Grupos de material"
		var donde := _boton("❓ ¿Dónde lo consigo?", false, func(): _abre_wiki(ficha))
		donde.disabled = false
		donde.focus_mode = Control.FOCUS_NONE
		donde.add_theme_font_size_override("font_size", 12)
		donde.tooltip_text = "Abre la wiki de materiales de la ayuda: qué vale, dónde se busca y cómo se saca"
		if lista.is_empty():
			donde.add_theme_color_override("font_color", Color(1.0, 0.78, 0.4))
		fila.add_child(donde)
		padre.add_child(fila)
		if lista.is_empty():
			padre.add_child(_texto("   — no tienes nada que valga (almacén, cajas refinadas en casa o componentes) —", 13, Color(1.0, 0.6, 0.55)))
			continue
		var ob := OptionButton.new()
		var sel := -1
		for j in lista.size():
			var o: Dictionary = lista[j]
			var basta := int(o.get("disponible", 0)) >= int(r.get("n", 1))
			var txt := tr("%s · %d disp. · %s") % [str(o.get("nombre", "")), int(o.get("disponible", 0)), _attr_txt(o.get("attr", {}))]
			if o.has("calidad"):
				txt += tr(" · calidad %s") % _c(float(o["calidad"]))
			if not basta:
				txt += " (no basta)"
			ob.add_item(txt, j)
			ob.set_item_disabled(j, not basta)
			if str(o.get("id", "")) == str(elegidas[i]) and basta:
				sel = j
		if sel < 0:
			for j in lista.size():
				if int(lista[j].get("disponible", 0)) >= int(r.get("n", 1)):
					sel = j
					break
		if sel >= 0:
			ob.select(sel)
			elegidas[i] = str(lista[sel].get("id", ""))
		var idx := i
		ob.item_selected.connect(func(j):
			elegidas[idx] = str(lista[j].get("id", ""))
			_dibuja_detalle()
			_dibuja_serie())
		padre.add_child(ob)


func _dibuja_proto(proto: Dictionary) -> void:
	var usados := int(proto.get("usados", 0))
	var puntos := int(proto.get("puntos", 0))
	_detalle.add_child(_texto(tr("Prototipo en el banco: %s") % str(proto.get("nombre", "")), 18))
	_detalle.add_child(_texto(tr("Puntos de experimentación: %d de %d") % [puntos - usados, puntos], 14, Color(0.98, 0.82, 0.42)))
	var probs: Dictionary = proto.get("probabilidades", {})
	var stats: Dictionary = proto.get("stats", {})
	for s in stats.keys():
		var st: Dictionary = stats[s]
		var base := float(st.get("base", 0))
		var mejora := float(st.get("mejora", 0))
		var fila := HBoxContainer.new()
		fila.add_theme_constant_override("separation", 10)
		fila.add_child(_etiqueta(str(NOMBRES.get(s, s)), 120, 15))
		var barra := ProgressBar.new()
		barra.custom_minimum_size = Vector2(170, 18)
		barra.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		barra.max_value = 1.0
		barra.step = 0.001
		barra.value = clampf(base + mejora, 0.0, 1.0)
		barra.show_percentage = false
		fila.add_child(barra)
		var signo := "+" if mejora >= 0.0 else "−"
		fila.add_child(_etiqueta(tr("%s (%s%s)") % [_c(clampf(base + mejora, 0.0, 1.0)), signo, _c(absf(mejora))], 100, 14))
		var pr: Dictionary = probs.get(s, {})
		var tope := bool(pr.get("tope", false))
		fila.add_child(_etiqueta(tr("éxito %d %% · rotura %d %%") % [int(round(float(pr.get("exito", 0)) * 100.0)), int(round(float(pr.get("critico", 0)) * 100.0))], 150, 13,
			Color(0.65, 0.72, 0.82)))
		var stat := str(s)
		fila.add_child(_boton("Al tope" if tope else "+1 punto", usados >= puntos or tope, func(): experimenta(stat)))
		_detalle.add_child(fila)
	_detalle.add_child(HSeparator.new())
	var nombre_f := LineEdit.new()
	nombre_f.placeholder_text = "Nombre del plano fijado (opcional)"
	nombre_f.text = _nombre_fijado
	nombre_f.text_changed.connect(func(t): _nombre_fijado = t)
	_detalle.add_child(nombre_f)
	var botones := HBoxContainer.new()
	botones.add_theme_constant_override("separation", 8)
	botones.add_child(_boton("Terminar", false, func(): termina(false)))
	botones.add_child(_boton("Terminar y fijar el plano", false, func(): termina(true)))
	botones.add_child(_boton("Abandonar", false, func(): abandona()))
	_detalle.add_child(botones)
	_detalle.add_child(_texto("Fijar el plano guarda tus mejoras: luego se fabrican copias en serie sin experimentar, con 0,05 menos en cada estadística.", 12, Color(0.65, 0.72, 0.82)))


func _dibuja_serie() -> void:
	_vacia(_serie)
	var fijados: Array = _estado.get("fijados", [])
	if fijados.is_empty():
		_serie.add_child(_texto("No tienes planos fijados. Termina un prototipo con «Terminar y fijar el plano» para fabricar copias en serie."))
	else:
		_serie.add_child(_texto("Planos fijados", 16))
		var ob := OptionButton.new()
		var sel := 0
		for j in fijados.size():
			var f: Dictionary = fijados[j]
			var mej: Array = []
			for s in (f.get("mejoras", {}) as Dictionary).keys():
				mej.append("%s %s%s" % [NOMBRES.get(s, s), "+" if float(f["mejoras"][s]) >= 0.0 else "", _c(float(f["mejoras"][s]))])
			ob.add_item(tr("%s (%s) · %s") % [str(f.get("nombre", "")), str(f.get("planoNombre", "")), ", ".join(mej)], j)
			if str(f.get("id", "")) == _fijado_sel:
				sel = j
		ob.select(sel)
		_fijado_sel = str(fijados[sel].get("id", ""))
		ob.item_selected.connect(func(j):
			_fijado_sel = str(fijados[j].get("id", ""))
			_dibuja_serie())
		_serie.add_child(ob)
		var p := _plano(str(fijados[sel].get("plano", "")))
		if not p.is_empty():
			_ranuras(_serie, p, str(fijados[sel].get("modelo", "")))
		var fila := HBoxContainer.new()
		fila.add_theme_constant_override("separation", 8)
		fila.add_child(_etiqueta("Cuántas:", 70))
		var sp := SpinBox.new()
		sp.min_value = 1
		sp.max_value = maxi(1, int(_estado.get("colaMax", 3)))
		sp.value = clampi(_serie_n, 1, int(sp.max_value))
		sp.value_changed.connect(func(v): _serie_n = int(v))
		fila.add_child(sp)
		fila.add_child(_boton("Fabricar en serie", false, func(): en_serie()))
		_serie.add_child(fila)
	_serie.add_child(HSeparator.new())
	var cola: Array = _estado.get("cola", [])
	_serie.add_child(_texto(tr("Cola: %d de %d") % [cola.size(), int(_estado.get("colaMax", 3))], 16))
	for c in cola:
		_serie.add_child(_texto(tr("   %s — listo en %d s") % [str(c.get("nombre", "")), int(c.get("quedaS", 0))], 13))


func _dibuja_inv() -> void:
	_vacia(_inv)
	var inv: Array = _estado.get("inv", [])
	if inv.is_empty():
		_inv.add_child(_texto("Todavía no has fabricado nada."))
		return
	var orden := inv.duplicate()
	orden.sort_custom(func(a, b):
		if str(a.get("tipo", "")) != str(b.get("tipo", "")):
			return str(a.get("tipo", "")) == "pieza"
		return float(a.get("calidad", 0)) > float(b.get("calidad", 0)))
	for x in orden:
		var fila := HBoxContainer.new()
		fila.add_theme_constant_override("separation", 8)
		var es_pieza := str(x.get("tipo", "")) == "pieza"
		var txt := tr("%s %s · calidad %s") % ["🛠" if es_pieza else "⚙", str(x.get("nombre", "")), _c(float(x.get("calidad", 0)))]
		if str(x.get("loteNombre", "")) != "":
			txt += tr(" · lote «%s»") % str(x["loteNombre"])
		if str(x.get("fabricante", "")) != "":
			txt += tr(" · de %s") % str(x["fabricante"])
		if es_pieza:
			txt += tr("\n     +%s %s al %s · aguante %s / %s h") % [_c(float(x.get("mejoraModulo", 0))), str(x.get("unidad", "")),
				str(x.get("moduloNombre", "")).to_lower(), _c(float(x.get("aguanteH", 0))), _c(float(x.get("aguanteMaxH", 0)))]
			if bool(x.get("averiada", false)):
				txt += " · AVERIADA"
			elif bool(x.get("baja", false)):
				txt += " · gastada"
			if bool(x.get("montada", false)):
				txt += " · MONTADA"
		var l := _texto(txt, 13, Color(0.55, 0.95, 0.6) if bool(x.get("montada", false)) else Color(0.9, 0.93, 0.97))
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		fila.add_child(l)
		if es_pieza:
			var id := str(x.get("id", ""))
			if bool(x.get("montada", false)):
				fila.add_child(_boton("Desmontar", false, func(): _pide("c_taller_desmonta", {"pieza": id})))
			else:
				fila.add_child(_boton("Montar", false, func(): _pide("c_taller_monta", {"pieza": id})))
			fila.add_child(_boton("Reparar", float(x.get("aguanteH", 0)) >= float(x.get("aguanteMaxH", 0)), func(): _pide("c_taller_repara", {"pieza": id})))
		_inv.add_child(fila)
	_inv.add_child(_texto("Las piezas se venden o se ponen a la venta en el mercado de cualquier ciudad (botón «Gremio y mercado»). Reparar gasta un componente y quita un 10 % del aguante máximo.", 12, Color(0.65, 0.72, 0.82)))


func _dibuja_lotes() -> void:
	if _lotes_box == null:
		return
	_vacia(_lotes_box)
	for parte in [["bodega", "Bodega de la nave"], ["almacen", "Almacén de la casa"], ["speeder", "Parrilla del speeder"]]:
		var m: Dictionary = _lotes.get(parte[0], {})
		if m.is_empty():
			continue
		_lotes_box.add_child(_texto(parte[1], 16))
		for clase in m.keys():
			for l in m[clase]:
				var dias := float(l.get("diasRestantes", -1))
				var txt := tr("   %s «%s» × %d — %s") % [clase, str(l.get("nombre", "")), int(l.get("n", 0)), _attr_txt(l.get("attr", {}))]
				if dias >= 0.0:
					txt += tr(" · %s días") % _c(dias) if bool(l.get("vivo", true)) else " · agotado"
				if str(l.get("excepcional", "")) != "":
					txt += " · ★ excepcional"
				if str(l.get("descubridor", "")) != "":
					txt += tr(" · descubierto por %s") % str(l["descubridor"])
				_lotes_box.add_child(_texto(txt, 13))
	if _lotes_box.get_child_count() == 0:
		_lotes_box.add_child(_texto("No llevas mineral. Cada yacimiento, roca, banco de peces o nube da un lote con nombre propio y cinco atributos (P pureza, D dureza, C conductividad, E energía, S estabilidad). El sondeo del speeder revela los del lote antes de minarlo."))


# Lo que dan los muebles fabricados de la casa y de la nave (server/deco_mejoras.js).
func _dibuja_mejoras() -> void:
	if _mejoras_box == null:
		return
	_vacia(_mejoras_box)
	var m: Dictionary = _estado.get("mejoras", {})
	_mejoras_box.add_child(_texto("Los muebles fabricados en el taller dan una mejora según su familia: cuenta el material × la calidad de todos los colocados, con rendimientos decrecientes (la primera pieza da mucho; la quinta, casi nada). Los de tienda no dan nada.", 12, Color(0.65, 0.72, 0.82)))
	for parte in [["casa", "En tu casa"], ["nave", "En tu nave"]]:
		_mejoras_box.add_child(_texto(parte[1], 16))
		for f in m.get(parte[0], []):
			var piezas := int(f.get("piezas", 0))
			var txt := tr("   %s — %s: %s") % [str(f.get("nombre", "")), str(f.get("efecto", "")), str(f.get("texto", ""))]
			if piezas > 0:
				txt += tr("  (%d %s, %s puntos)") % [piezas, "pieza" if piezas == 1 else "piezas", _c(float(f.get("puntos", 0)))]
			_mejoras_box.add_child(_texto(txt, 13, Color(0.55, 0.95, 0.6) if piezas > 0 else Color(0.6, 0.64, 0.7)))


func _miles(n: int) -> String:
	var s := str(absi(n))
	var out := ""
	while s.length() > 3:
		out = "." + s.substr(s.length() - 3) + out
		s = s.substr(0, s.length() - 3)
	return ("-" if n < 0 else "") + s + out


func _exit_tree() -> void:
	visible_panel = false
