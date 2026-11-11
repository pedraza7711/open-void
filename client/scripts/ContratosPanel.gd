extends Node

# ============================================================
#  TERMINAL DE CONTRATOS
#
#  Se abre con [E] en la terminal de un puesto de carga (CargaAPie.gd).
#  Cuatro pestañas, todas dibujadas desde lo que manda el servidor
#  (server/contratos.js): el panel no decide nada.
#
#   Viajeros      encargos de viajeros del pueblo (ViajerosPestana.gd).
#   Ofertas       el tablon del puesto: mercancia, origen -> destino,
#                 carga, pago, plazo, reputacion minima y requisitos. En
#                 rojo lo que tu nave no puede llevar o tu reputacion no
#                 alcanza; [Aceptar] crea las cajas en el muelle.
#   Mis contratos lo que tienes en curso: bahia de entrega, cajas
#                 entregadas, tiempo que queda; [Abandonar] (dos veces).
#   Reputacion    general, rango, por empresa y la deuda (con [Pagar]).
#   Recibos       las liquidaciones, linea a linea.
#   Encargar      publicar un encargo propio (server/comercio.js): las cajas
#                 sin contrato de tu bodega -con la nave posada en este
#                 puesto- van al muelle, eliges destino y pago, y el pago
#                 queda en garantia hasta que otro piloto las entregue (si
#                 caduca, lo retiras o lo abandonan, vuelve). Debajo, tus
#                 encargos y [Retirar] los que nadie ha aceptado aun.
# ============================================================

const UIStyle := preload("res://scripts/UIStyle.gd")

const MOTIVOS := {
	"ya_no_esta": "Esa oferta ya no está",
	"tienes_deuda": "Tienes una deuda pendiente con una empresa",
	"demasiados_contratos": "Ya llevas 3 contratos",
	"reputacion": "Tu reputación no alcanza",
	"nave_pequena": "Tu nave no aguanta ese peso",
	"sin_fianza": "No te alcanza para la fianza",
	"muelle_lleno": "El muelle está lleno ahora mismo",
	"lejos_de_la_terminal": "Acércate a la terminal",
	"no_es_tuyo": "Ese contrato no es tuyo",
	"nada_que_pagar": "No hay nada que pagar",
	"sin_sesion": "Inicia sesión primero",
	"sin_frio": "Tu nave no tiene cámara frigorífica",
	"sin_contencion": "Tu nave no tiene contención para mercancías peligrosas",
	"sin_licencia": "Necesitas la licencia de mercancías peligrosas",
	"ya_la_tienes": "Ya tienes esa licencia",
	"sin_creditos": "No te alcanzan los créditos",
	"licencia_desconocida": "Licencia desconocida",
	"ya_tienes_empresa": "Ya tienes una empresa",
	"nombre_corto": "El nombre es demasiado corto",
	"sin_empresa": "Primero funda tu empresa",
	"plantilla_llena": "No caben más pilotos",
	"ruta_invalida": "Esa ruta no tiene sentido",
	"es_tuyo": "Es tu propio encargo",
	"solo_escuadron": "Un convoy solo lo acepta un escuadrón",
	"faltan_pilotos": "Hacen falta al menos 2 pilotos del escuadrón aquí, con la nave en el puesto",
	"escuadron_pequeno": "Entre todas las naves del escuadrón no cabe tanta carga",
	"sin_grupo": "No estás en ningún escuadrón",
	"encargo_solo": "Los encargos de pilotos se aceptan de uno en uno",
	"no_lider": "Solo el líder (o quien lo aceptó) cambia el reparto",
	"reparto_invalido": "Reparto no válido",
}
const ICONO := {"normal": "📦", "fragil": "🍷", "refrigerada": "❄️", "peligrosa": "☢️", "valiosa": "💎"}
const ALCANCE := {"local": "local", "interplanetario": "otro planeta", "intersistema": "otro sistema"}

var hangar: Node = null
var puesto: Dictionary = {}
var abierto := false

var _capa: CanvasLayer
var _panel: PanelContainer
var _titulo: Label
var _sub: Label
var _tabs: TabContainer
var _ofertas: VBoxContainer
var _viajeros: VBoxContainer
var _pestana_viajeros: Node = null
var _mios: VBoxContainer
var _rep: VBoxContainer
var _recibos: VBoxContainer
var _empresa: VBoxContainer
var _rutas: Array = []
var _nombre_empresa: LineEdit
var _aviso: Label
var _aviso_t := 0.0
var _datos: Dictionary = {}
var _confirma_abandono := ""
var _refresco := 0.0
var _encargar: VBoxContainer
var _encargos: Dictionary = {}
var _elegidas: Dictionary = {}
var _destino_sel := ""
var _pago_sel := 0
# Fase 4: aceptar para el escuadron, y como se reparte la paga.
var _grupo = null
var para_escuadron := false
var reparto := "iguales"


func _ready() -> void:
	name = "ContratosPanel"
	_construye()
	NetworkManager.contratos_recibidos.connect(_al_tablon)
	NetworkManager.mis_contratos_cambiaron.connect(_pinta_mios)
	NetworkManager.contrato_result.connect(_al_resultado)
	NetworkManager.contrato_evento.connect(func(_d): _pinta_recibos())
	NetworkManager.grupo.connect(func(g): _grupo = g if g is Dictionary else null)
	NetworkManager.comercio.connect(_al_comercio)


func abre(p_hangar: Node, p_puesto: Dictionary) -> void:
	hangar = p_hangar
	puesto = p_puesto
	abierto = true
	_capa.visible = true
	UIStyle.aparece(_panel)
	_titulo.text = tr("TERMINAL DE CONTRATOS — ") + str(puesto.get("nombre", ""))
	_sub.text = str(puesto.get("empresa", ""))
	_tabs.current_tab = 0
	_rutas = []
	_limpia(_ofertas)
	_ofertas.add_child(_etiqueta("Consultando el tablón...", UIStyle.COL_TEXT_DIM))
	NetworkManager.send_contratos_pide(str(puesto.get("id", "")))
	_pestana_viajeros.abre(str(puesto.get("id", "")))
	_raton(true)


func cierra() -> void:
	abierto = false
	_capa.visible = false
	_raton(false)


func _raton(libre: bool) -> void:
	var p = hangar.get("fps_pilot") if hangar != null and is_instance_valid(hangar) else null
	if p != null and is_instance_valid(p) and p.has_method("_capture_mouse"):
		p._capture_mouse(not libre)
	else:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if libre else Input.MOUSE_MODE_CAPTURED


func _unhandled_input(ev: InputEvent) -> void:
	if abierto and ev is InputEventKey and ev.pressed and not ev.echo and ev.keycode == KEY_ESCAPE:
		cierra()
		get_viewport().set_input_as_handled()


func _process(delta: float) -> void:
	if _aviso_t > 0.0:
		_aviso_t -= delta
		if _aviso_t <= 0.0:
			_aviso.text = ""
	if abierto:
		_refresco -= delta
		if _refresco <= 0.0:
			_refresco = 1.0
			_actualiza_tiempos()


# ------------------------------------------------------------ construccion

func _construye() -> void:
	_capa = CanvasLayer.new()
	UIStyle.modal(_capa)
	_capa.layer = 16
	_capa.visible = false
	add_child(_capa)
	_panel = PanelContainer.new()
	_panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_panel.custom_minimum_size = Vector2(920, 580)
	_panel.offset_left = -460
	_panel.offset_right = 460
	_panel.offset_top = -290
	_panel.offset_bottom = 290
	_panel.add_theme_stylebox_override("panel", UIStyle.panel(UIStyle.COL_PANEL_BG_SOLID, UIStyle.COL_BORDER_BRIGHT, 10))
	_panel.theme = UIStyle.build_theme()
	_capa.add_child(_panel)
	var m := MarginContainer.new()
	for k in ["margin_left", "margin_right", "margin_top", "margin_bottom"]:
		m.add_theme_constant_override(k, 14)
	_panel.add_child(m)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	m.add_child(v)
	var cab := HBoxContainer.new()
	v.add_child(cab)
	var tv := VBoxContainer.new()
	tv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cab.add_child(tv)
	_titulo = _etiqueta("TERMINAL DE CONTRATOS", UIStyle.COL_CYAN, 20)
	tv.add_child(UIStyle.cabecera(_titulo, "contratos"))
	_sub = _etiqueta("", UIStyle.COL_TEXT_DIM, 14)
	tv.add_child(_sub)
	var cerrar := Button.new()
	cerrar.text = "✕  Cerrar [Esc]"
	cerrar.pressed.connect(cierra)
	cab.add_child(cerrar)
	_tabs = TabContainer.new()
	_tabs.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(_tabs)
	_ofertas = _pestaña("Ofertas")
	_viajeros = _pestaña("Viajeros")
	_pestana_viajeros = load("res://scripts/ViajerosPestana.gd").new()
	add_child(_pestana_viajeros)
	_pestana_viajeros.monta(_viajeros, self)
	_mios = _pestaña("Mis contratos")
	_rep = _pestaña("Reputación")
	_recibos = _pestaña("Recibos")
	_empresa = _pestaña("Empresa")
	_encargar = _pestaña("Encargar")
	NetworkManager.rutas_recibidas.connect(_al_rutas)
	_tabs.tab_changed.connect(func(_i):
		_pinta_mios(); _pinta_rep(); _pinta_recibos(); _pinta_empresa()
		if _tabs.get_current_tab_control() != null and _tabs.get_current_tab_control().name == "Encargar":
			NetworkManager.send_json({"type": "c_encargo_prepara", "puestoId": str(puesto.get("id", ""))}))
	NetworkManager.mis_contratos_cambiaron.connect(_pinta_empresa)
	_aviso = _etiqueta("", UIStyle.COL_AMBER, 15)
	v.add_child(_aviso)


func _pestaña(nombre: String) -> VBoxContainer:
	var sc := ScrollContainer.new()
	sc.name = nombre
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_tabs.add_child(sc)
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_theme_constant_override("separation", 6)
	sc.add_child(v)
	return v


func _etiqueta(t: String, c: Color, tam: int = 15) -> Label:
	var l := Label.new()
	l.text = t
	l.add_theme_color_override("font_color", c)
	l.add_theme_font_size_override("font_size", tam)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return l


func _limpia(c: Node) -> void:
	for h in c.get_children():
		h.queue_free()


func _fila() -> Array:
	var pc := PanelContainer.new()
	pc.add_theme_stylebox_override("panel", UIStyle.panel(UIStyle.COL_PANEL_BG, UIStyle.COL_BORDER, 6))
	var m := MarginContainer.new()
	for k in ["margin_left", "margin_right", "margin_top", "margin_bottom"]:
		m.add_theme_constant_override(k, 8)
	pc.add_child(m)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 12)
	m.add_child(h)
	return [pc, h]


static func tiempo(s: float) -> String:
	s = maxf(0.0, s)
	if s >= 3600.0:
		return Idioma.t("%d h %02d min") % [int(s / 3600.0), int(fmod(s, 3600.0) / 60.0)]
	return Idioma.t("%d min") % int(ceil(s / 60.0))


static func creditos(n: float) -> String:
	if n < 0.0:
		return "-" + creditos(-n)
	var t := str(int(round(n)))
	var out := ""
	while t.length() > 3:
		out = "." + t.substr(t.length() - 3) + out
		t = t.substr(0, t.length() - 3)
	return t + out + Idioma.t(" cr")


# ------------------------------------------------------------ ofertas

func _al_tablon(d: Dictionary) -> void:
	if str(d.get("puestoId", "")) != str(puesto.get("id", "")):
		return
	_datos = d
	_limpia(_ofertas)
	var cap: Dictionary = d.get("capacidad", {})
	var lista: Array = d.get("ofertas", [])
	if lista.is_empty():
		_ofertas.add_child(_etiqueta("No hay contratos ahora mismo. Vuelve en unos minutos.", UIStyle.COL_TEXT_DIM))
		return
	_ofertas.add_child(_etiqueta(tr("Tu nave carga hasta %d kg. Reputación %s.") % [int(cap.get("pesoMax", 0)),
		str(NetworkManager.reputacion.get("general", 10))], UIStyle.COL_TEXT_DIM, 13))
	_fila_escuadron()
	# Primero lo que se puede aceptar; lo bloqueado (con su motivo en el botón) detrás.
	lista = lista.duplicate()
	lista.sort_custom(func(a, b): return _falta(a, cap) == "" and _falta(b, cap) != "")
	# En escuadron, los convoyes delante: son lo que solo se puede hacer en grupo.
	if _grupo is Dictionary:
		var convoyes := lista.filter(func(o): return bool(o.get("convoy", false)) and _falta(o, cap) == "")
		lista = convoyes + lista.filter(func(o): return not convoyes.has(o))
	_datos["ofertas"] = lista
	if lista.all(func(o): return _falta(o, cap) != ""):
		_ofertas.add_child(_etiqueta("⚠ Ninguna oferta de aquí es para tu nave: cada botón dice qué te falta "
			+ tr("(frío, contención, licencia, reputación o bodega). Los encargos menores 🟢 se reponen en unos minutos."),
			UIStyle.COL_AMBER, 14))
	for o in lista:
		var f := _fila()
		var h: HBoxContainer = f[1]
		var cat := str(o.get("categoria", "normal"))
		var izq := VBoxContainer.new()
		izq.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		h.add_child(izq)
		var urg := "  🚨 URGENTE" if bool(o.get("urgente", false)) else ""
		# Urgido por un temporal en la comarca del destino (server/clima.js).
		if urg != "" and str(o.get("clima", "")) != "":
			urg += tr(" (%s)") % str(o["clima"])
		if bool(o.get("menor", false)):
			urg += "  🟢 Encargo menor"
		if bool(o.get("deJugador", false)):
			urg += tr("  👤 de ") + str(o.get("clienteNombre", "un piloto")) + tr(" · pago en garantía")
		if bool(o.get("convoy", false)):
			urg += tr("  🚚 CONVOY · escuadrón de %d o más") % int(o.get("minPilotos", 2))
		izq.add_child(_etiqueta(tr("%s %s  ·  %s%s") % [ICONO.get(cat, "📦"), str(o.get("nombreProducto", "")),
			str(o.get("id", "")), urg], UIStyle.COL_TEXT, 16))
		izq.add_child(_etiqueta(tr("%s  →  %s (Almacén %d)  ·  %s, %s km") % [str(o.get("origenNombre", "")),
			str(o.get("destinoNombre", "")), int(o.get("bahia", 1)), tr(ALCANCE.get(str(o.get("alcance", "")), "")),
			str(o.get("km", 0))], UIStyle.COL_TEXT_DIM, 13))
		var req := []
		var r: Dictionary = o.get("requisitos", {})
		if r.get("compartimento") != null:
			req.append(tr("requiere ") + tr("cámara frigorífica" if str(r["compartimento"]) == "refrigerado" else "contención"))
		if r.get("licencia") != null:
			req.append(tr("licencia de mercancías peligrosas"))
		if bool(r.get("transpaleta", false)):
			req.append(tr("cajas grandes: transpaleta [G]"))
		if int(o.get("fianza", 0)) > 0:
			req.append(tr("fianza ") + creditos(float(o["fianza"])))
		var linea3 := tr("%d cajas %s · %d kg · plazo %s · %s") % [int(o.get("nCajas", 0)),
			tr({"S": "pequeñas", "M": "medianas", "L": "GRANDES"}.get(str(o.get("talla", "")), "")), int(o.get("kg", 0)),
			tiempo(float(o.get("plazoS", 0))), str(o.get("empresa", ""))]
		if not req.is_empty():
			linea3 += " · " + ", ".join(req)
		izq.add_child(_etiqueta(linea3, UIStyle.COL_TEXT_DIM, 13))
		var der := VBoxContainer.new()
		h.add_child(der)
		der.add_child(_etiqueta(creditos(float(o.get("pagoBase", 0))), UIStyle.COL_GREEN, 18))
		var falta := _falta(o, cap)
		var b := Button.new()
		var en_grupo := _en_escuadron(o)
		b.text = ("Aceptar (escuadrón)" if en_grupo else "Aceptar") if falta == "" else falta
		b.disabled = falta != ""
		var oid := str(o.get("id", ""))
		b.pressed.connect(func(): NetworkManager.send_contrato_acepta(oid, en_grupo, reparto))
		der.add_child(b)
		if falta != "":
			(f[0] as PanelContainer).modulate = Color(1, 0.75, 0.75, 0.85)
		_ofertas.add_child(f[0])


# ¿Esta oferta se acepta para el escuadron? Un convoy siempre; las demas, si
# esta marcada la casilla (y se esta en un escuadron).
func _en_escuadron(o: Dictionary) -> bool:
	if bool(o.get("deJugador", false)) or not (_grupo is Dictionary):
		return false
	return bool(o.get("convoy", false)) or para_escuadron


func _soy_lider() -> bool:
	return _grupo is Dictionary and str(_grupo.get("lider", "")) == NetworkManager.piloto_nombre


# La casilla "para el escuadron" y, si eres el lider, como se reparte.
func _fila_escuadron() -> void:
	if not (_grupo is Dictionary):
		return
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 10)
	var chk := CheckBox.new()
	chk.text = tr("Aceptar para el escuadrón (%d pilotos): las cajas se reparten entre vuestras bodegas") % (_grupo.get("miembros", []) as Array).size()
	chk.button_pressed = para_escuadron
	chk.focus_mode = Control.FOCUS_NONE
	chk.toggled.connect(func(si: bool):
		para_escuadron = si
		_al_tablon(_datos))
	h.add_child(chk)
	var op := OptionButton.new()
	op.add_item("Paga a partes iguales")
	op.add_item("Paga por cajas entregadas")
	op.selected = 1 if reparto == "cajas" else 0
	op.focus_mode = Control.FOCUS_NONE
	op.item_selected.connect(func(i: int): reparto = "cajas" if i == 1 else "iguales")
	h.add_child(op)
	_ofertas.add_child(h)


# Lo que le falta a tu nave (o a ti) para aceptar la oferta; "" si nada.
func _falta(o: Dictionary, cap: Dictionary) -> String:
	if bool(o.get("propio", false)):
		return "Es tuyo"
	if bool(o.get("convoy", false)):
		if not (_grupo is Dictionary):
			return "Solo escuadrón"
		if (_grupo.get("miembros", []) as Array).size() < int(o.get("minPilotos", 2)):
			return "Faltan pilotos"
	var r: Dictionary = o.get("requisitos", {})
	var eq: Dictionary = NetworkManager.equipo_carga
	var lic: Array = NetworkManager.reputacion.get("licencias", [])
	if float(o.get("repTuya", 0)) < float(o.get("repMin", 0)):
		return tr("Reputación %d") % int(o.get("repMin", 0))
	# En escuadron cuenta lo que cargan todos (lo mira el servidor).
	if float(o.get("kg", 0)) > float(cap.get("pesoMax", 0)) and not _en_escuadron(o):
		return "Nave pequeña"
	if r.get("compartimento") == "refrigerado" and not bool(eq.get("frio", false)):
		return "Sin frío"
	if r.get("compartimento") == "contencion" and not bool(eq.get("contencion", false)):
		return "Sin contención"
	if r.get("licencia") != null and not lic.has(str(r["licencia"])):
		return "Sin licencia"
	return ""


func _al_resultado(d: Dictionary) -> void:
	var ok := bool(d.get("ok", false))
	var acc := str(d.get("accion", ""))
	if ok and acc == "acepta" and bool(d.get("escuadron", false)):
		var ce: Dictionary = d.get("contrato", {})
		_avisa(tr("✔ %s %s aceptado para el escuadrón: las cajas van a las bodegas de todos. Entrega en %s.") % [
			"Convoy" if bool(ce.get("convoy", false)) else "Contrato", str(ce.get("id", "")), str(ce.get("destinoNombre", ""))])
		NetworkManager.send_contratos_pide(str(puesto.get("id", "")))
	elif ok and acc == "acepta":
		var c: Dictionary = d.get("contrato", {})
		_avisa(tr("✔ Contrato %s aceptado: %d cajas esperan en el muelle. Entrega en %s, Almacén %d.") % [
			str(c.get("id", "")), int(c.get("nCajas", 0)), str(c.get("destinoNombre", "")), int(c.get("bahia", 1))])
		NetworkManager.send_contratos_pide(str(puesto.get("id", "")))
	elif ok and acc == "reparto":
		_avisa("✔ " + str(d.get("texto", "Reparto cambiado")))
	elif ok and acc == "licencia":
		_avisa("✔ Licencia comprada")
		_pinta_rep()
	elif ok and acc == "empresa_cobra":
		_avisa(tr("✔ Cobrados ") + creditos(float(d.get("cobrado", 0))) + tr(" de tu empresa"))
	elif ok and acc.begins_with("empresa_"):
		_avisa("✔ Hecho")
	elif ok and (acc == "encarga" or acc == "retira"):
		_avisa("✔ " + str(d.get("texto", "Hecho")))
		_elegidas = {}
		NetworkManager.send_contratos_pide(str(puesto.get("id", "")))
	elif ok and acc == "deuda":
		_avisa(tr("✔ Pagados ") + creditos(float(d.get("pagado", 0))))
	elif ok:
		_avisa("Hecho")
	else:
		var mot := str(d.get("motivo", ""))
		var txt := str(d.get("texto", ""))
		_avisa("⚠ " + str(MOTIVOS.get(mot, txt if txt != "" else mot)))


func _avisa(t: String) -> void:
	_aviso.text = t
	_aviso_t = 5.0


# ------------------------------------------------------------ mis contratos

func _pinta_mios() -> void:
	if _mios == null:
		return
	_limpia(_mios)
	var lista: Array = NetworkManager.mis_contratos
	if lista.is_empty():
		_mios.add_child(_etiqueta("No tienes contratos en curso.", UIStyle.COL_TEXT_DIM))
		return
	for c in lista:
		var f := _fila()
		var h: HBoxContainer = f[1]
		var izq := VBoxContainer.new()
		izq.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		h.add_child(izq)
		izq.add_child(_etiqueta(tr("%s %s · %s") % [ICONO.get(str(c.get("categoria", "")), "📦"),
			str(c.get("nombreProducto", "")), str(c.get("id", ""))], UIStyle.COL_TEXT, 16))
		izq.add_child(_etiqueta(tr("%s  →  %s, Almacén %d") % [str(c.get("origenNombre", "")), str(c.get("destinoNombre", "")),
			int(c.get("bahia", 1))], UIStyle.COL_TEXT_DIM, 13))
		var t := _etiqueta("", UIStyle.COL_AMBER, 13)
		t.set_meta("contrato", c)
		t.name = "Tiempo"
		izq.add_child(t)
		var cid := str(c.get("id", ""))
		var esc = c.get("escuadron")
		if esc is Dictionary:
			# De escuadron: quien va, cuantas ha entregado cada uno y el reparto.
			var quienes := []
			for mm in esc.get("miembros", []):
				quienes.append(tr("%s (%d)") % [str(mm.get("nombre", "")), int(mm.get("cajas", 0))])
			izq.add_child(_etiqueta(tr("%s %s · reparto %s · responsable %s") % ["🚚 Convoy:" if bool(c.get("convoy", false)) else "👥 Escuadrón:",
				", ".join(quienes), "por cajas" if str(esc.get("reparto", "")) == "cajas" else "a partes iguales",
				str(c.get("responsable", ""))], UIStyle.COL_CYAN, 13))
			if _soy_lider() or str(c.get("responsable", "")) == NetworkManager.piloto_nombre:
				var fr := HBoxContainer.new()
				izq.add_child(fr)
				for rp in [["iguales", "A partes iguales"], ["cajas", "Por cajas entregadas"]]:
					var br := Button.new()
					br.text = rp[1]
					br.disabled = str(esc.get("reparto", "")) == rp[0]
					var cual: String = rp[0]
					br.pressed.connect(func(): NetworkManager.send_contrato_reparto(cid, cual))
					fr.add_child(br)
			if str(c.get("responsable", "")) != NetworkManager.piloto_nombre:
				# Solo lo abandona quien lo acepto.
				_mios.add_child(f[0])
				continue
		var b := Button.new()
		b.text = "¿Seguro? Pierdes fianza y reputación" if _confirma_abandono == cid else "Abandonar"
		b.pressed.connect(func():
			if _confirma_abandono == cid:
				NetworkManager.send_contrato_abandona(cid)
				_confirma_abandono = ""
			else:
				_confirma_abandono = cid
				_pinta_mios())
		h.add_child(b)
		_mios.add_child(f[0])
	_actualiza_tiempos()


func _actualiza_tiempos() -> void:
	if _mios == null:
		return
	for f in _mios.get_children():
		for l in f.find_children("Tiempo", "Label", true, false):
			var c: Dictionary = l.get_meta("contrato", {})
			var queda := float(c.get("plazoS", 0)) - float(c.get("usadoS", 0))
			(l as Label).text = tr("Entregadas %d/%d · %s") % [int(c.get("entregadas", 0)), int(c.get("nCajas", 0)),
				(tr("queda ") + tiempo(queda)) if queda > 0 else "FUERA DE PLAZO"]


# ------------------------------------------------------------ reputacion y recibos

func _pinta_rep() -> void:
	if _rep == null:
		return
	_limpia(_rep)
	var r: Dictionary = NetworkManager.reputacion
	_rep.add_child(_etiqueta(tr("Reputación general: %s  —  %s") % [str(r.get("general", 10)), str(r.get("rango", "Novato"))],
		UIStyle.COL_CYAN, 18))
	var emp: Dictionary = r.get("empresas", {})
	if emp.is_empty():
		_rep.add_child(_etiqueta("Aún no has trabajado para ninguna empresa.", UIStyle.COL_TEXT_DIM))
	for k in emp.keys():
		_rep.add_child(_etiqueta(tr("• %s: %s") % [str(k), str(emp[k])], UIStyle.COL_TEXT))
	_rep.add_child(_etiqueta("Rangos: Novato 0 · Transportista 30 · Profesional 60 · Élite 85", UIStyle.COL_TEXT_DIM, 13))
	# Equipo de la nave y licencias
	var eq: Dictionary = NetworkManager.equipo_carga
	_rep.add_child(_etiqueta(tr("Tu nave: %s · %s") % [
		"❄ puede llevar refrigerados" if bool(eq.get("frio", false)) else "sin frío (cámara frigorífica en astilleros y puertos)",
		"☢ puede llevar peligrosas" if bool(eq.get("contencion", false)) else "sin contención (módulo en astilleros y puertos)"],
		UIStyle.COL_TEXT, 14))
	var tengo: Array = r.get("licencias", [])
	for l in NetworkManager.licencias_disponibles:
		var id := str(l.get("id", ""))
		if tengo.has(id):
			_rep.add_child(_etiqueta(tr("✔ Licencia: ") + str(l.get("nombre", "")), UIStyle.COL_GREEN, 14))
		else:
			var h := HBoxContainer.new()
			h.add_child(_etiqueta(tr("Licencia: %s — %s, reputación %d") % [str(l.get("nombre", "")),
				creditos(float(l.get("precio", 0))), int(l.get("repMin", 0))], UIStyle.COL_TEXT, 14))
			var b := Button.new()
			b.text = "Comprar"
			b.disabled = float(r.get("general", 0)) < float(l.get("repMin", 0))
			b.pressed.connect(func(): NetworkManager.send_licencia_compra(id))
			h.add_child(b)
			_rep.add_child(h)
	var deuda := int(r.get("deuda", 0))
	if deuda > 0:
		_rep.add_child(_etiqueta(tr("⚠ Deuda por carga perdida: ") + creditos(deuda) + tr(". Hasta pagarla nadie te dará contratos."),
			UIStyle.COL_RED, 15))
		var b := Button.new()
		b.text = "Pagar lo que pueda"
		b.pressed.connect(func(): NetworkManager.send_deuda_paga())
		_rep.add_child(b)


func _pinta_recibos() -> void:
	if _recibos == null:
		return
	_limpia(_recibos)
	var lista: Array = NetworkManager.mis_recibos
	if lista.is_empty():
		_recibos.add_child(_etiqueta("Todavía no has cobrado ningún contrato.", UIStyle.COL_TEXT_DIM))
		return
	for r in lista:
		var f := _fila()
		var v := VBoxContainer.new()
		v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		(f[1] as HBoxContainer).add_child(v)
		v.add_child(_etiqueta(tr("%s · %s · %s → %s  (%s)") % [str(r.get("contrato", "")), str(r.get("producto", "")),
			str(r.get("origen", "")), str(r.get("destino", "")), str(r.get("motivo", ""))], UIStyle.COL_TEXT, 15))
		v.add_child(texto_recibo(r, false))
		_recibos.add_child(f[0])


# El recibo como una tabla de dos columnas: concepto e importe.
static func texto_recibo(r: Dictionary, grande: bool) -> GridContainer:
	var g := GridContainer.new()
	g.columns = 2
	g.add_theme_constant_override("h_separation", 24)
	var tam := 16 if grande else 13
	for l in r.get("lineas", []):
		var c := Label.new()
		c.text = str(l.get("concepto", ""))
		c.add_theme_font_size_override("font_size", tam)
		c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		g.add_child(c)
		var imp := int(l.get("importe", 0))
		var extra := ""
		if l.has("fianza"):
			extra = Idioma.t("fianza %s%s") % ["+" if int(l["fianza"]) > 0 else "", creditos(float(l["fianza"]))]
		if l.has("deuda"):
			extra = Idioma.t("deuda ") + creditos(float(l["deuda"]))
		var n := Label.new()
		n.text = extra if extra != "" else (Idioma.t("%s%s") % ["+" if imp > 0 else "", creditos(imp)])
		n.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		n.add_theme_font_size_override("font_size", tam)
		n.add_theme_color_override("font_color", UIStyle.COL_GREEN if imp >= 0 and extra == "" else UIStyle.COL_RED if imp < 0 else UIStyle.COL_AMBER)
		g.add_child(n)
	# En escuadron: lo que se lleva cada uno (por cajas o a partes iguales).
	var esc = r.get("escuadron")
	if esc is Dictionary:
		var cab := Label.new()
		cab.text = Idioma.t("Reparto del escuadrón (%s):") % ("por cajas" if str(esc.get("reparto", "")) == "cajas" else "a partes iguales")
		cab.add_theme_font_size_override("font_size", tam)
		cab.add_theme_color_override("font_color", UIStyle.COL_CYAN)
		g.add_child(cab)
		g.add_child(Label.new())
		for p in esc.get("partes", []):
			var pn := Label.new()
			pn.text = Idioma.t("   %s (%d cajas)") % [str(p.get("nombre", "")), int(p.get("cajas", 0))]
			pn.add_theme_font_size_override("font_size", tam)
			g.add_child(pn)
			var pc := Label.new()
			pc.text = creditos(float(p.get("creditos", 0)))
			pc.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
			pc.add_theme_font_size_override("font_size", tam)
			g.add_child(pc)
	var tl := Label.new()
	tl.text = Idioma.t("PAGO FINAL   (reputación %s%s)") % ["+" if float(r.get("reputacion", 0)) >= 0 else "", str(r.get("reputacion", 0))]
	tl.add_theme_font_size_override("font_size", tam + 2)
	g.add_child(tl)
	var tn := Label.new()
	tn.text = creditos(float(r.get("total", 0)))
	tn.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	tn.add_theme_font_size_override("font_size", tam + 2)
	tn.add_theme_color_override("font_color", UIStyle.COL_CYAN)
	g.add_child(tn)
	if r.has("tuParte"):
		var tp := Label.new()
		tp.text = "TU PARTE"
		tp.add_theme_font_size_override("font_size", tam + 2)
		g.add_child(tp)
		var tpn := Label.new()
		tpn.text = creditos(float(r.get("tuParte", 0)))
		tpn.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		tpn.add_theme_font_size_override("font_size", tam + 2)
		tpn.add_theme_color_override("font_color", UIStyle.COL_GREEN)
		g.add_child(tpn)
	return g


# ------------------------------------------------------------ empresa

func _pinta_empresa() -> void:
	if _empresa == null:
		return
	_limpia(_empresa)
	var e = NetworkManager.empresa
	var k: Dictionary = NetworkManager.empresa_costes
	if not (e is Dictionary):
		_empresa.add_child(_etiqueta("De transportista independiente a empresa de logística: funda la tuya y contrata pilotos que hagan rutas por ti, aunque no estés conectado.", UIStyle.COL_TEXT, 15))
		_empresa.add_child(_etiqueta(tr("Cuesta %s y reputación %d.") % [creditos(float(k.get("fundar", 15000))), int(k.get("repFundar", 30))], UIStyle.COL_TEXT_DIM, 14))
		var h := HBoxContainer.new()
		_nombre_empresa = LineEdit.new()
		_nombre_empresa.placeholder_text = "Nombre de la empresa"
		_nombre_empresa.custom_minimum_size = Vector2(320, 0)
		h.add_child(_nombre_empresa)
		var b := Button.new()
		b.text = "Fundar"
		b.pressed.connect(func(): NetworkManager.send_empresa("funda", {"nombre": _nombre_empresa.text}))
		h.add_child(b)
		_empresa.add_child(h)
		return
	_empresa.add_child(_etiqueta(tr("🏢 %s") % str(e.get("nombre", "")), UIStyle.COL_CYAN, 20))
	_empresa.add_child(_etiqueta(tr("%d pilotos · %d viajes · %s ganados en total") % [(e.get("pilotos", []) as Array).size(),
		int(e.get("viajes", 0)), creditos(float(e.get("ganadoTotal", 0)))], UIStyle.COL_TEXT_DIM, 14))
	var hc := HBoxContainer.new()
	hc.add_child(_etiqueta(tr("Caja de la empresa: ") + creditos(float(e.get("caja", 0))), UIStyle.COL_GREEN, 16))
	var bc := Button.new()
	bc.text = "Cobrar"
	bc.pressed.connect(func(): NetworkManager.send_empresa("cobra"))
	hc.add_child(bc)
	_empresa.add_child(hc)
	for p in e.get("pilotos", []):
		var f := _fila()
		var izq := VBoxContainer.new()
		izq.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		(f[1] as HBoxContainer).add_child(izq)
		var pct := int(100.0 * float(p.get("progresoS", 0)) / maxf(1.0, float(p.get("duracionS", 1))))
		izq.add_child(_etiqueta(tr("👤 %s · %s → %s (%s)") % [str(p.get("nombre", "")), str(p.get("origenNombre", "")),
			str(p.get("destinoNombre", "")), str(p.get("producto", ""))], UIStyle.COL_TEXT, 15))
		izq.add_child(_etiqueta(tr("viaje %d%% · %d viajes · %s ganados · %d asaltados · %s por viaje") % [pct, int(p.get("viajes", 0)),
			creditos(float(p.get("ganado", 0))), int(p.get("perdidos", 0)), creditos(float(p.get("pagoViaje", 0)))], UIStyle.COL_TEXT_DIM, 13))
		var bd := Button.new()
		bd.text = "Despedir"
		var pid := str(p.get("id", ""))
		bd.pressed.connect(func(): NetworkManager.send_empresa("despide", {"piloto": pid}))
		(f[1] as HBoxContainer).add_child(bd)
		_empresa.add_child(f[0])
	_empresa.add_child(_etiqueta(tr("Contratar un piloto desde %s (%s, más %s/h de sueldo):") % [str(puesto.get("nombre", "")),
		creditos(float(k.get("piloto", 6000))), creditos(float(k.get("sueldoH", 300)))], UIStyle.COL_AMBER, 15))
	if _rutas.is_empty():
		NetworkManager.send_rutas_pide(str(puesto.get("id", "")))
		_empresa.add_child(_etiqueta("(consultando rutas...)", UIStyle.COL_TEXT_DIM, 13))
	for r in _rutas:
		var h2 := HBoxContainer.new()
		h2.add_child(_etiqueta(tr("%s → %s · %s, %s km") % [str(r.get("nombreProducto", "")), str(r.get("destinoNombre", "")),
			tr(ALCANCE.get(str(r.get("alcance", "")), "")), str(r.get("km", 0))], UIStyle.COL_TEXT, 13))
		var b2 := Button.new()
		b2.text = "Contratar"
		var datos := {"origen": str(puesto.get("id", "")), "destino": str(r.get("destino", "")), "producto": str(r.get("producto", ""))}
		b2.pressed.connect(func(): NetworkManager.send_empresa("contrata", datos))
		h2.add_child(b2)
		_empresa.add_child(h2)


func _al_rutas(d: Dictionary) -> void:
	if str(d.get("puestoId", "")) != str(puesto.get("id", "")):
		return
	_rutas = d.get("rutas", [])
	_pinta_empresa()


# ------------------------------------------------------------ encargar (server/comercio.js)

func _al_comercio(d: Dictionary) -> void:
	if str(d.get("type", "")) != "s_encargos" or str(d.get("puestoId", "")) != str(puesto.get("id", "")):
		return
	_encargos = d
	var destinos: Array = d.get("destinos", [])
	if _destino_sel == "" or not destinos.any(func(x): return str(x.get("id", "")) == _destino_sel):
		_destino_sel = str(destinos[0].get("id", "")) if not destinos.is_empty() else ""
		_pago_sel = int(destinos[0].get("sugerido", 500)) if not destinos.is_empty() else 500
	_pinta_encargar()


func _pinta_encargar() -> void:
	if _encargar == null:
		return
	_limpia(_encargar)
	var d := _encargos
	if d.is_empty():
		_encargar.add_child(_etiqueta("Consultando tu bodega...", UIStyle.COL_TEXT_DIM))
		return
	_encargar.add_child(_etiqueta("Publica un encargo con tus cajas: otro piloto las lleva y cobra al entregarlas. "
		+ tr("El pago sale ahora de tu cuenta y queda en garantía; si caduca (2 h), lo retiras o lo abandonan, te vuelve. ")
		+ tr("Tu nave tiene que estar posada aquí: las cajas bajan de su bodega al muelle."), UIStyle.COL_TEXT_DIM, 13))
	var cajas: Array = d.get("cajas", [])
	if cajas.is_empty():
		_encargar.add_child(_etiqueta("No tienes cajas sin contrato en la bodega (refinados, rescates, lo que te dieron...).",
			UIStyle.COL_AMBER, 14))
	for c in cajas:
		var cid := str(c.get("id", ""))
		var cb := CheckBox.new()
		cb.text = tr("%s %s · %s · %d kg  [%s]") % [ICONO.get(str(c.get("categoria", "")), "📦"), str(c.get("nombre", "")),
			str(c.get("talla", "")), int(c.get("kg", 0)), cid]
		cb.button_pressed = _elegidas.has(cid)
		cb.toggled.connect(func(on):
			if on:
				_elegidas[cid] = true
			else:
				_elegidas.erase(cid))
		_encargar.add_child(cb)
	var fila := HBoxContainer.new()
	fila.add_theme_constant_override("separation", 10)
	fila.add_child(_etiqueta("Destino:", UIStyle.COL_TEXT, 14))
	var ob := OptionButton.new()
	var destinos: Array = d.get("destinos", [])
	for i in destinos.size():
		var x: Dictionary = destinos[i]
		ob.add_item(tr("%s · %s, %s km") % [str(x.get("nombre", "")), tr(ALCANCE.get(str(x.get("alcance", "")), "")), str(x.get("km", 0))], i)
		if str(x.get("id", "")) == _destino_sel:
			ob.select(i)
	ob.item_selected.connect(func(i):
		_destino_sel = str(destinos[i].get("id", ""))
		_pago_sel = int(destinos[i].get("sugerido", _pago_sel))
		_pinta_encargar())
	fila.add_child(ob)
	fila.add_child(_etiqueta("Pago:", UIStyle.COL_TEXT, 14))
	var sp := SpinBox.new()
	sp.min_value = float(d.get("pagoMin", 100))
	sp.max_value = 1000000
	sp.step = 10
	sp.value = maxf(sp.min_value, float(_pago_sel))
	sp.suffix = "cr"
	sp.value_changed.connect(func(v): _pago_sel = int(v))
	fila.add_child(sp)
	var b := Button.new()
	b.text = "Publicar encargo"
	b.pressed.connect(func():
		NetworkManager.send_json({"type": "c_encargo_publica", "puestoId": str(puesto.get("id", "")), "destino": _destino_sel,
			"cajas": _elegidas.keys(), "pago": int(_pago_sel)}))
	fila.add_child(b)
	_encargar.add_child(fila)
	var mios: Array = d.get("mios", [])
	_encargar.add_child(_etiqueta("Tus encargos", UIStyle.COL_CYAN, 16))
	if mios.is_empty():
		_encargar.add_child(_etiqueta("Ninguno.", UIStyle.COL_TEXT_DIM, 13))
	for c in mios:
		var f := _fila()
		var h: HBoxContainer = f[1]
		var est := str(c.get("estado", ""))
		var donde := "esperando transportista" if est == "ofertado" \
			else tr("en camino con %s (%d/%d)") % [str(c.get("piloto", "")), int(c.get("entregadas", 0)), int(c.get("nCajas", 0))]
		var l := _etiqueta(tr("%s · %d cajas → %s · %s en garantía · %s") % [str(c.get("id", "")), int(c.get("nCajas", 0)),
			str(c.get("destinoNombre", "")), creditos(float(c.get("garantia", 0))), donde], UIStyle.COL_TEXT, 14)
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		h.add_child(l)
		if est == "ofertado":
			var cid := str(c.get("id", ""))
			var br := Button.new()
			br.text = "Retirar"
			br.pressed.connect(func(): NetworkManager.send_json({"type": "c_encargo_retira", "id": cid}))
			h.add_child(br)
		_encargar.add_child(f[0])
