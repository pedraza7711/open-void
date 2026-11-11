extends Control

# ============================================================
#  VIAJEROS A BORDO (HUD)
#
#  Mientras haya encargos de viajeros (server/viajeros.js), a la derecha de
#  la pantalla:
#   - una fila por viajero: lo que quiere (⏱ apurado, 😰 miedoso, 📷 turista,
#     🙂 tranquilo), su nombre y su confort en una barra verde/ámbar/roja;
#   - lo que dicen ("¡Más despacio!"), unos segundos;
#   - el anuncio: [5] "abróchense", que amortigua los golpes un rato si se
#     avisa ANTES; usado en balde, el siguiente sirve menos (credibilidad);
#   - el desvío: un viajero pide cambiar de destino; [6] sí, [7] no (20 s, si
#     no se contesta es que no).
#  Lo que pasa en ruta (fase 4, docs/pasajeros_fase4.md): la misma caja de [6]/[7] sirve para
#  "me bajo antes" y para la URGENCIA (al dispensario más cercano, con cuenta atrás); el
#  PRONÓSTICO de rachas ("RACHAS EN ~40 s: [5] anunciar"); la VENTANILLA (la nave se ladea:
#  [5] pasa a ser "vuelvan a sus asientos"); y el RUMOR, que va al Cuaderno (Mayús+R).
#  Teclas de número y no Ctrl+letra: Ctrl baja la nave y A/S/X la mueven
#  (FlightControls.gd); del 5 al 7 no hacen nada en vuelo.
#  Al liquidar se abre el parte de vuelo (ParteVuelo.gd).
#
#  Solo lee NetworkManager: viajeros_activos y los eventos.
# ============================================================

const UIStyle := preload("res://scripts/UIStyle.gd")
const TIPO_ICONO := {"apurado": "⏱", "miedoso": "😰", "turista": "📷", "tolerante": "🙂"}
const DICE_S := 4.5

var _panel: PanelContainer
var _titulo: Label
var _filas: VBoxContainer
var _anuncio: Label
var _dice: Label
var _dice_t := 0.0
var _desvio: PanelContainer
var _desvio_txt: Label
var _desvio_id := ""
var _desvio_hasta := 0.0
var _anuncio_hasta := 0.0
var _t := 0.0
# Lo que pasa en ruta: una linea fija encima del anuncio (urgencia, ventanilla, pronostico)
var _alerta: Label
var _pron_hasta := 0.0
var _pron_fuerza := 0.0


func _ready() -> void:
	add_to_group("viajeros_hud")
	name = "ViajerosHUD"
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel = PanelContainer.new()
	_panel.add_theme_stylebox_override("panel", UIStyle.panel(UIStyle.COL_PANEL_BG, UIStyle.COL_BORDER, 8))
	_panel.anchor_left = 1.0
	_panel.anchor_right = 1.0
	_panel.anchor_top = 0.34
	_panel.anchor_bottom = 0.34
	_panel.offset_left = -300
	_panel.offset_right = -16
	_panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_panel)
	var m := MarginContainer.new()
	for k in ["margin_left", "margin_right", "margin_top", "margin_bottom"]:
		m.add_theme_constant_override(k, 8)
	_panel.add_child(m)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 4)
	m.add_child(v)
	_titulo = _etiqueta("A BORDO", UIStyle.COL_CYAN, 14)
	v.add_child(_titulo)
	_filas = VBoxContainer.new()
	_filas.add_theme_constant_override("separation", 3)
	v.add_child(_filas)
	_alerta = _etiqueta("", UIStyle.COL_AMBER, 13)
	v.add_child(_alerta)
	_anuncio = _etiqueta("", UIStyle.COL_TEXT_DIM, 12)
	v.add_child(_anuncio)
	_dice = _etiqueta("", UIStyle.COL_AMBER, 13)
	_dice.custom_minimum_size = Vector2(268, 0)
	v.add_child(_dice)
	_desvio = PanelContainer.new()
	_desvio.add_theme_stylebox_override("panel", UIStyle.panel(Color(0.12, 0.08, 0.0, 0.85), UIStyle.COL_AMBER, 6))
	_desvio.visible = false
	v.add_child(_desvio)
	var dm := MarginContainer.new()
	for k in ["margin_left", "margin_right", "margin_top", "margin_bottom"]:
		dm.add_theme_constant_override(k, 6)
	_desvio.add_child(dm)
	_desvio_txt = _etiqueta("", UIStyle.COL_TEXT, 13)
	dm.add_child(_desvio_txt)
	_panel.visible = false
	NetworkManager.viajeros_cambiaron.connect(_pinta)
	NetworkManager.viajeros_evento.connect(_al_evento)
	NetworkManager.viajeros_result.connect(_al_resultado)


func _etiqueta(t: String, c: Color, tam: int) -> Label:
	var l := Label.new()
	l.text = t
	l.add_theme_color_override("font_color", c)
	l.add_theme_font_size_override("font_size", tam)
	l.add_theme_color_override("font_outline_color", UIStyle.COL_OUTLINE)
	l.add_theme_constant_override("outline_size", 3)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


func _a_bordo() -> Array:
	var out := []
	for c in NetworkManager.viajeros_activos:
		for v in c.get("viajeros", []):
			if str(v.get("estado", "")) == "a_bordo":
				out.append(v)
	return out


func _esperando() -> int:
	var n := 0
	for c in NetworkManager.viajeros_activos:
		for v in c.get("viajeros", []):
			if str(v.get("estado", "")) == "esperando":
				n += 1
	return n


func _pinta() -> void:
	for h in _filas.get_children():
		h.queue_free()
	var a := _a_bordo()
	var espera := _esperando()
	_titulo.text = tr("A BORDO · %d/%d") % [a.size(), NetworkManager.viajeros_plazas]
	# Subiendo o bajando andando (fase 3)
	var suben := 0
	var bajan := 0
	for c in NetworkManager.viajeros_activos:
		for v in c.get("viajeros", []):
			match str(v.get("estado", "")):
				"embarcando":
					suben += 1
				"desembarcando":
					bajan += 1
	if suben:
		_titulo.text += tr(" · %d subiendo") % suben
	if bajan:
		_titulo.text += tr(" · %d bajando") % bajan
	if a.is_empty() and espera > 0:
		_filas.add_child(_etiqueta(tr("%d esperan en el andén: sube a tu nave posada en su pueblo.") % espera, UIStyle.COL_TEXT_DIM, 12))
	for v in a:
		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", 6)
		h.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var conf := float(v.get("confort", 100))
		var col := UIStyle.COL_GREEN if conf >= 70.0 else (UIStyle.COL_AMBER if conf >= 40.0 else UIStyle.COL_RED)
		var nombre := _etiqueta(tr("%s %s") % [TIPO_ICONO.get(str(v.get("tipo", "")), "🙂"), str(v.get("nombre", "")).get_slice(" ", 0)], UIStyle.COL_TEXT, 13)
		nombre.custom_minimum_size = Vector2(110, 0)
		nombre.autowrap_mode = TextServer.AUTOWRAP_OFF
		h.add_child(nombre)
		var barra := ProgressBar.new()
		barra.min_value = 0
		barra.max_value = 100
		barra.value = conf
		barra.show_percentage = false
		barra.custom_minimum_size = Vector2(110, 12)
		barra.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		barra.add_theme_stylebox_override("background", UIStyle.bar_track())
		barra.add_theme_stylebox_override("fill", UIStyle.bar_fill(col))
		barra.mouse_filter = Control.MOUSE_FILTER_IGNORE
		h.add_child(barra)
		var dest := str(v.get("destinoNombre", ""))
		var marca := "🚑 " if int(v.get("urgencia", -1)) >= 0 else ("🧍 " if bool(v.get("ventanilla", false)) else ("↪ " if bool(v.get("desviado", false)) else ""))
		var d := _etiqueta(marca + tr("%d") % int(conf), col, 12)
		d.autowrap_mode = TextServer.AUTOWRAP_OFF
		d.custom_minimum_size = Vector2(28, 0)
		d.tooltip_text = dest
		h.add_child(d)
		_filas.add_child(h)
	_pinta_anuncio()


func _pinta_anuncio() -> void:
	var cred := 1.0
	var activo := false
	for c in NetworkManager.viajeros_activos:
		if c.get("anuncio") is Dictionary:
			cred = float(c["anuncio"].get("cred", 1.0))
			activo = activo or bool(c["anuncio"].get("activo", false))
	if _a_bordo().is_empty():
		_anuncio.text = ""
	elif _ventanilla() != "":
		_anuncio.text = "[5] «Vuelvan a sus asientos»"
		_anuncio.add_theme_color_override("font_color", UIStyle.COL_AMBER)
	elif activo or _anuncio_hasta > _t:
		_anuncio.text = tr("📢 Cinturones abrochados%s") % (tr(" · %d s") % int(_anuncio_hasta - _t) if _anuncio_hasta > _t else "")
		_anuncio.add_theme_color_override("font_color", UIStyle.COL_CYAN)
	else:
		_anuncio.text = tr("[5] Anunciar turbulencia · credibilidad %d %%") % int(round(cred * 100.0))
		_anuncio.add_theme_color_override("font_color", UIStyle.COL_TEXT_DIM if cred >= 0.8 else UIStyle.COL_AMBER)


## El lado de la ventanilla con gente ("babor"/"estribor"), o "".
func _ventanilla() -> String:
	for c in NetworkManager.viajeros_activos:
		if c.get("ventanilla") is Dictionary:
			return str(c["ventanilla"].get("lado", ""))
	return ""


## La urgencia en curso: [nombre, destino, segundos que quedan], o [].
func _urgencia() -> Array:
	for c in NetworkManager.viajeros_activos:
		for v in c.get("viajeros", []):
			if str(v.get("estado", "")) == "a_bordo" and int(v.get("urgencia", -1)) >= 0:
				return [str(v.get("nombre", "")).get_slice(" ", 0), str(v.get("destinoNombre", "")), int(v.get("urgencia", 0))]
	return []


var _urg_base := -1
var _urg_t := 0.0

## La linea de lo que pasa en ruta (tambien la pinta la pagina PASAJE de la cabina): [texto, color].
func alerta_pasaje() -> Array:
	var u := _urgencia()
	if not u.is_empty():
		# (el servidor manda lo que queda cada 3 s; entre medias se descuenta aqui)
		if int(u[2]) != _urg_base:
			_urg_base = int(u[2])
			_urg_t = _t
		var queda := maxi(0, _urg_base - int(_t - _urg_t))
		return [tr("🚑 URGENCIA: %s al dispensario de %s · %d:%02d") % [u[0], u[1], queda / 60, queda % 60], UIStyle.COL_RED]
	var lado := _ventanilla()
	if lado != "":
		return [tr("🧍 PASAJE EN LA VENTANILLA DE %s · la nave se ladea") % tr(lado).to_upper(), UIStyle.COL_AMBER]
	if _pron_hasta > _t:
		return [tr("🌪 RACHAS FUERTES EN ~%d s · [5] anunciar ahora") % int(ceil(_pron_hasta - _t)), UIStyle.COL_AMBER]
	return ["", UIStyle.COL_TEXT]


func _pinta_alerta() -> void:
	var a := alerta_pasaje()
	_alerta.text = str(a[0])
	_alerta.visible = _alerta.text != ""
	_alerta.add_theme_color_override("font_color", a[1])


func _di(t: String, c: Color = UIStyle.COL_AMBER) -> void:
	_dice.text = t
	_dice.add_theme_color_override("font_color", c)
	_dice_t = DICE_S


func _al_evento(e: Dictionary) -> void:
	var tipo := str(e.get("tipo", ""))
	var quien := str(e.get("nombre", "")).get_slice(" ", 0)
	match tipo:
		"salto":
			_di(tr("✦ %s: «%s»") % [quien, str(e.get("texto", ""))], UIStyle.COL_CYAN)
		"aduana":
			_di("🛂 " + str(e.get("texto", "")), UIStyle.COL_GREEN if bool(e.get("ok", false)) else UIStyle.COL_RED)
		"queja", "lento", "curvatura", "desvio_no":
			_di(tr("%s: «%s»") % [quien, str(e.get("texto", ""))], UIStyle.COL_RED if int(e.get("nivel", 80)) <= 40 else UIStyle.COL_AMBER)
		"aplauso":
			_di(tr("👏 «%s»") % str(e.get("texto", "")), UIStyle.COL_GREEN)
		"charla":
			_di(tr("%s %s: «%s»\n%s") % [TIPO_ICONO.get(str(e.get("viajeroTipo", "")), "🙂"), quien, str(e.get("texto", "")),
				str(e.get("info", ""))], UIStyle.COL_CYAN)
		"aterrizaje_duro":
			_di(tr("«%s»") % str(e.get("texto", "")), UIStyle.COL_RED)
		"maravilla":
			_di(tr("📷 «%s» — %s") % [str(e.get("texto", "")), str(e.get("maravilla", ""))], UIStyle.COL_GREEN)
		"embarque":
			_di(tr("Suben %d viajeros.") % int(e.get("n", 0)), UIStyle.COL_CYAN)
		"bajada":
			_di(tr("Bajan: %s.") % ", ".join(e.get("nombres", [])), UIStyle.COL_CYAN)
		"desvio":
			_desvio_id = str(e.get("contrato", ""))
			_desvio_hasta = _t + float(e.get("segundos", 20))
			var clase := str(e.get("clase", "desvio"))
			var linea := tr("%s · %s km · paga %d cr (antes %d)") % [str(e.get("destinoNombre", "")), str(e.get("km", "")), int(e.get("pago", 0)), int(e.get("antes", 0))]
			if clase == "bajada":
				linea = tr("Se baja en %s (%s km de camino) · paga %d cr (antes %d)") % [str(e.get("destinoNombre", "")), str(e.get("km", "")), int(e.get("pago", 0)), int(e.get("antes", 0))]
			elif clase == "urgencia":
				var pz := int(e.get("plazoS", 0))
				linea = tr("🚑 URGENCIA · dispensario de %s a %s km · %d:%02d para llegar · +%d cr") % [str(e.get("destinoNombre", "")), str(e.get("km", "")),
					pz / 60, pz % 60, int(e.get("pago", 0))]
			_desvio_txt.text = tr("%s: «%s»\n%s\n[6] Aceptar   [7] Rechazar") % [quien, str(e.get("texto", "")), linea]
			_desvio.add_theme_stylebox_override("panel", UIStyle.panel(Color(0.16, 0.02, 0.02, 0.9) if clase == "urgencia" else Color(0.12, 0.08, 0.0, 0.85),
				UIStyle.COL_RED if clase == "urgencia" else UIStyle.COL_AMBER, 6))
			_desvio.visible = true
		"desvio_si":
			_desvio.visible = false
			match str(e.get("clase", "desvio")):
				"bajada":
					_di(tr("⬇ %s se baja en %s.") % [quien, str(e.get("destinoNombre", ""))], UIStyle.COL_CYAN)
				"urgencia":
					var otro = e.get("otro")
					_di(tr("🚑 Rumbo al dispensario de %s.%s") % [str(e.get("destinoNombre", "")),
						(tr("\n%s: «%s»") % [str(otro.get("nombre", "")).get_slice(" ", 0), str(otro.get("texto", ""))]) if otro is Dictionary else ""], UIStyle.COL_RED)
					_ruta_a(str(e.get("contrato", "")))
				_:
					_di(tr("↪ %s: cambiamos a %s.") % [quien, str(e.get("destinoNombre", ""))], UIStyle.COL_CYAN)
		"urgencia_tarde":
			_di(tr("🚑 %s: «%s»") % [quien, str(e.get("texto", ""))], UIStyle.COL_RED)
		"pronostico":
			_pron_hasta = _t + float(e.get("segundos", 30))
			_pron_fuerza = float(e.get("fuerza", 0))
		"ventanilla":
			_di(tr("🧍 %s: «%s»") % [quien, str(e.get("texto", ""))], UIStyle.COL_CYAN)
		"ventanilla_miedo":
			_di(tr("%s: «%s»") % [quien, str(e.get("texto", ""))], UIStyle.COL_AMBER)
		"ventanilla_vuelven", "ventanilla_fin":
			_di(tr("%s: «%s»") % [quien, str(e.get("texto", ""))], UIStyle.COL_AMBER if bool(e.get("corta", false)) else UIStyle.COL_CYAN)
		"rumor":
			_di(tr("💬 %s: «%s»\n📖 Apuntado en el cuaderno (Mayús+R).") % [quien, str(e.get("texto", ""))], UIStyle.COL_CYAN)
			var sn := get_tree().get_first_node_in_group("senales")
			if sn != null and sn.has_method("apunta_rumor"):
				sn.apunta_rumor(e)
		"anuncio_fin":
			_anuncio_hasta = 0.0
			if bool(e.get("util", false)):
				_di("El aviso sirvió: los viajeros confían más en ti.", UIStyle.COL_GREEN)
			else:
				_di("Avisaste en balde: el próximo aviso valdrá menos.", UIStyle.COL_AMBER)
		"liquidado", "fallido":
			_desvio.visible = false
			var pv := get_tree().get_first_node_in_group("parte_vuelo")
			if pv != null and e.get("recibo") is Dictionary:
				pv.abre(e["recibo"])
	if tipo == "desvio_no":
		_desvio.visible = false


## La ruta de la cabina al dispensario de la urgencia (el destino nuevo del viajero).
func _ruta_a(contrato: String) -> void:
	var m := get_tree().get_first_node_in_group("main_manager")
	if m == null or not m.has_method("pon_ruta"):
		return
	for c in NetworkManager.viajeros_activos:
		if str(c.get("id", "")) != contrato:
			continue
		var d = c.get("desvio")
		# (los destinos de la cabina son "p:<puesto>": MainManager._todos_destinos)
		if d is Dictionary and str(m.get("ruta_id")) != "p:" + str(d.get("destino", "")):
			m.pon_ruta("p:" + str(d.get("destino", "")))


func _al_resultado(d: Dictionary) -> void:
	if str(d.get("accion", "")) == "vuelvan":
		_di("📢 «Por favor, vuelvan a sus asientos.»", UIStyle.COL_CYAN)
		_pinta_anuncio()
		return
	if str(d.get("accion", "")) != "anuncio":
		return
	if bool(d.get("ok", false)):
		_anuncio_hasta = _t + float(d.get("segundos", 0))
		_pron_hasta = 0.0
		_di("📢 «Atención, pasajeros: abróchense los cinturones.»", UIStyle.COL_CYAN)
	else:
		_di("No llevas viajeros a bordo.", UIStyle.COL_TEXT_DIM)
	_pinta_anuncio()


func _process(delta: float) -> void:
	_t += delta
	var hay := not NetworkManager.viajeros_activos.is_empty()
	_panel.visible = hay and not ModoFoto.activo
	if not _panel.visible:
		return
	if _dice_t > 0.0:
		_dice_t -= delta
		if _dice_t <= 0.0:
			_dice.text = ""
	if _desvio.visible:
		if _t >= _desvio_hasta:
			_desvio.visible = false
		else:
			var l := _desvio_txt.text.split("\n")
			if l.size() >= 3:
				l[2] = tr("[6] Aceptar   [7] Rechazar   · %d s") % int(ceil(_desvio_hasta - _t))
				_desvio_txt.text = "\n".join(l)
	if fmod(_t, 1.0) < delta:
		_pinta_anuncio()
	if fmod(_t, 0.5) < delta:
		_pinta_alerta()


func _unhandled_input(ev: InputEvent) -> void:
	if not (ev is InputEventKey and ev.pressed and not ev.echo and not ev.ctrl_pressed and not ev.alt_pressed):
		return
	if ModoFoto.activo or UIStyle.hay_modal(get_tree()):
		return
	if NetworkManager.viajeros_activos.is_empty():
		return
	var foco := get_viewport().gui_get_focus_owner()
	if foco is LineEdit or foco is TextEdit:
		return
	if ev.keycode == KEY_5:
		NetworkManager.send_viajeros_anuncio()
		get_viewport().set_input_as_handled()
	elif _desvio.visible and (ev.keycode == KEY_6 or ev.keycode == KEY_7):
		NetworkManager.send_viajeros_desvio(_desvio_id, ev.keycode == KEY_6)
		_desvio.visible = false
		get_viewport().set_input_as_handled()
