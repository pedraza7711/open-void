extends Node

# ============================================================
#  PESTAÑA "VIAJEROS" DE LA TERMINAL (ContratosPanel.gd)
#
#  El tablón de viajeros del pueblo (server/viajeros.js): destino, km,
#  plazo, pago, la fianza y la tasa, y quién viaja con lo que quiere cada
#  uno (⏱ apurado, 😰 miedoso, 📷 turista, 🙂 tranquilo). Debajo, mis
#  encargos en curso con su [Abandonar] (dos veces) y los recibos, cada uno
#  con su parte de vuelo (ParteVuelo.gd).
#
#  Solo pinta lo que manda el servidor: no decide nada.
# ============================================================

const UIStyle := preload("res://scripts/UIStyle.gd")
const PANEL := preload("res://scripts/ContratosPanel.gd")

const TIPO_ICONO := {"apurado": "⏱", "miedoso": "😰", "turista": "📷", "tolerante": "🙂"}
const MOTIVOS := {
	"ya_no_esta": "Ese encargo ya no está",
	"sin_sesion": "Inicia sesión primero",
	"tienes_deuda": "Tienes una deuda pendiente con una empresa",
	"sin_plazas": "No te quedan plazas libres en la nave",
	"sin_creditos": "No te alcanza para la fianza y la tasa",
	"lejos_de_la_terminal": "Acércate a la terminal",
	"no_es_tuyo": "Ese encargo no es tuyo",
	"sin_viajeros": "No llevas viajeros a bordo",
	"sin_asientos": "Tu nave no tiene asientos de pasaje: colócalos con [B] dentro de la nave",
	"sin_reputacion": "Te falta reputación con esa empresa para un viaje tan largo",
	"sin_licencia": "Necesitas la licencia de transporte interestelar de pasajeros (pestaña Reputación)",
}

var _caja: VBoxContainer
var _panel: Node
var _puesto_id := ""
var _tablon: Dictionary = {}
var _confirma := ""


func monta(caja: VBoxContainer, panel: Node) -> void:
	_caja = caja
	_panel = panel
	NetworkManager.viajeros_tablon.connect(_al_tablon)
	NetworkManager.viajeros_cambiaron.connect(_pinta)
	NetworkManager.viajeros_result.connect(_al_resultado)
	NetworkManager.viajeros_evento.connect(func(e):
		if str(e.get("tipo", "")) == "regalo_asientos" and _panel != null and _panel.has_method("_avisa"):
			_panel._avisa(str(e.get("texto", ""))))


func abre(puesto_id: String) -> void:
	_puesto_id = puesto_id
	_tablon = {}
	_confirma = ""
	_pinta()
	NetworkManager.send_viajeros_pide(puesto_id)


func _al_tablon(d: Dictionary) -> void:
	if str(d.get("puestoId", "")) != _puesto_id:
		return
	_tablon = d
	_pinta()


func _al_resultado(d: Dictionary) -> void:
	if not bool(d.get("ok", false)) and str(d.get("accion", "")) != "anuncio" and _panel != null and _panel.has_method("_avisa"):
		_panel._avisa(MOTIVOS.get(str(d.get("motivo", "")), str(d.get("motivo", ""))))
	elif bool(d.get("ok", false)) and str(d.get("accion", "")) == "acepta" and _panel != null and _panel.has_method("_avisa"):
		_panel._avisa("Encargo aceptado. Sube a tu nave: los viajeros embarcan contigo.")


func _etiqueta(t: String, c: Color, tam: int = 15) -> Label:
	var l := Label.new()
	l.text = t
	l.add_theme_color_override("font_color", c)
	l.add_theme_font_size_override("font_size", tam)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return l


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
	_caja.add_child(pc)
	return [pc, h]


func _quien(viajeros: Array) -> String:
	var partes := []
	for v in viajeros:
		var t := "%s %s" % [TIPO_ICONO.get(str(v.get("tipo", "")), "🙂"), str(v.get("nombre", ""))]
		var deseo := str(v.get("deseo", ""))
		if deseo != "":
			t += tr(" (%s)") % deseo.to_lower()
		partes.append(t)
	return " · ".join(partes)


func _pinta() -> void:
	if _caja == null:
		return
	for h in _caja.get_children():
		h.queue_free()
	var libres := NetworkManager.viajeros_plazas - NetworkManager.viajeros_ocupadas
	if NetworkManager.viajeros_plazas <= 0:
		_caja.add_child(_etiqueta("🪑 Tu nave no tiene asientos de pasaje. Compra butacas o bancos en la tienda de decoración (los de «Pasaje») y colócalos dentro de la nave con [B]: cada plaza es un viajero. En la bodega quitan sitio a las cajas.", UIStyle.COL_AMBER, 14))
	_caja.add_child(_etiqueta(tr("Plazas libres en tu nave: %d de %d. Los viajeros pesan unos 95 kg y sienten cada G: el miedoso quiere suavidad, el apurado prisa, el turista ver la maravilla del camino. La curvatura aterra al miedoso y deja sin vistas al turista.") % [libres, NetworkManager.viajeros_plazas], UIStyle.COL_TEXT_DIM, 13))
	# El tablon
	var lista: Array = _tablon.get("ofertas", []) if _tablon.has("ofertas") else []
	if not _tablon.has("ofertas"):
		_caja.add_child(_etiqueta("Consultando el tablón de viajeros...", UIStyle.COL_TEXT_DIM))
	elif lista.is_empty():
		_caja.add_child(_etiqueta("Nadie espera viaje ahora mismo. Vuelve en unos minutos.", UIStyle.COL_TEXT_DIM))
	for o in lista:
		var f := _fila()
		var h: HBoxContainer = f[1]
		var izq := VBoxContainer.new()
		izq.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		h.add_child(izq)
		var vs: Array = o.get("viajeros", [])
		var marca := "  🟢 Viaje tranquilo" if bool(o.get("tranquila", false)) else ""
		# Los viajes largos (fase 5): a otro planeta o a otro sistema
		var alcance := str(o.get("alcance", "local"))
		var donde := str(o.get("destinoNombre", ""))
		if alcance == "interplanetario":
			donde += tr(" (%s)") % str(o.get("destinoPlanetaNombre", "")).replace("planet_", "")
			marca += "  🪐 OTRO PLANETA"
		elif alcance == "intersistema":
			donde += tr(" (%s)") % str(o.get("destinoSistemaNombre", o.get("destinoSistema", "")))
			marca += tr("  ✦ OTRO SISTEMA · %d salto%s") % [int(o.get("saltos", 1)), "" if int(o.get("saltos", 1)) == 1 else "s"]
		izq.add_child(_etiqueta(tr("🧳 %d viajero%s a %s  ·  %s%s") % [vs.size(), "" if vs.size() == 1 else "s", donde,
			str(o.get("id", "")), marca], UIStyle.COL_TEXT, 16))
		var lin := tr("%s km · plazo %s · fianza %s y tasa %s por plaza") % [str(o.get("km", 0)), PANEL.tiempo(float(o.get("plazoS", 0))),
			PANEL.creditos(float(o.get("fianzaPorPlaza", 0))), PANEL.creditos(float(o.get("tasaAnden", 0)))]
		if o.get("maravilla") is Dictionary:
			lin += tr(" · 📷 el turista quiere ver «%s»") % str(o["maravilla"].get("nombre", ""))
		if int(o.get("repMin", 0)) > 0:
			lin += tr(" · reputación %d") % int(o.get("repMin", 0))
		if str(o.get("licencia", "")) == "pasaje":
			lin += " · licencia de pasaje"
		if alcance == "intersistema":
			lin += " · aduana de pasaje en las puertas de alta seguridad"
		izq.add_child(_etiqueta(lin, UIStyle.COL_TEXT_DIM, 13))
		izq.add_child(_etiqueta(_quien(vs), UIStyle.COL_TEXT_DIM, 13))
		var der := VBoxContainer.new()
		h.add_child(der)
		der.add_child(_etiqueta(PANEL.creditos(float(o.get("pagoBase", 0))), UIStyle.COL_GREEN, 18))
		var b := Button.new()
		var cabe := vs.size() <= libres
		var lic: Array = NetworkManager.reputacion.get("licencias", []) if NetworkManager.reputacion is Dictionary else []
		var sin_lic := str(o.get("licencia", "")) == "pasaje" and not lic.has("pasaje")
		b.text = "Sin licencia" if sin_lic else ("Aceptar" if cabe else "Sin plazas")
		b.disabled = not cabe or sin_lic
		var oid := str(o.get("id", ""))
		b.pressed.connect(func(): NetworkManager.send_viajeros_acepta(oid))
		der.add_child(b)
		if not cabe:
			(f[0] as PanelContainer).modulate = Color(1, 0.75, 0.75, 0.85)
	# En curso
	if not NetworkManager.viajeros_activos.is_empty():
		_caja.add_child(_etiqueta("EN CURSO", UIStyle.COL_CYAN, 15))
	for c in NetworkManager.viajeros_activos:
		var f := _fila()
		var h: HBoxContainer = f[1]
		var izq := VBoxContainer.new()
		izq.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		h.add_child(izq)
		var a_bordo := 0
		for v in c.get("viajeros", []):
			if str(v.get("estado", "")) == "a_bordo":
				a_bordo += 1
		var estado := tr("esperan en el andén de %s") % str(c.get("origenNombre", "")) if a_bordo == 0 else tr("%d a bordo") % a_bordo
		izq.add_child(_etiqueta(tr("%s → %s  ·  %s") % [str(c.get("id", "")), str(c.get("destinoNombre", "")), estado], UIStyle.COL_TEXT, 15))
		izq.add_child(_etiqueta(tr("Quedan %s del plazo") % PANEL.tiempo(float(c.get("plazoS", 0)) - float(c.get("usadoS", 0))), UIStyle.COL_TEXT_DIM, 13))
		var b := Button.new()
		var cid := str(c.get("id", ""))
		b.text = "¿Seguro? Pierdes la fianza" if _confirma == cid else "Abandonar"
		b.pressed.connect(func():
			if _confirma == cid:
				_confirma = ""
				NetworkManager.send_viajeros_abandona(cid)
			else:
				_confirma = cid
				_pinta())
		h.add_child(b)
	# Recibos
	if not NetworkManager.viajeros_recibos.is_empty():
		_caja.add_child(_etiqueta("RECIBOS DE VIAJEROS", UIStyle.COL_CYAN, 15))
	for r in NetworkManager.viajeros_recibos:
		var f := _fila()
		var h: HBoxContainer = f[1]
		var est := float(r.get("estrellas", 0))
		var txt := tr("%s → %s · %s · %s") % [str(r.get("origen", "")), str(r.get("destino", "")),
			(tr("%.1f ★") % est) if est > 0.0 else str(r.get("motivo", "")), PANEL.creditos(float(r.get("total", 0)))]
		var l := _etiqueta(txt, UIStyle.COL_TEXT, 14)
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		h.add_child(l)
		if r.get("parte") is Dictionary:
			var b := Button.new()
			b.text = "Parte de vuelo"
			var rec: Dictionary = r
			b.pressed.connect(func():
				var pv := get_tree().get_first_node_in_group("parte_vuelo")
				if pv != null:
					pv.abre(rec))
			h.add_child(b)
