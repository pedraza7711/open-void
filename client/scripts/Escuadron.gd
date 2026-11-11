extends Node

# ============================================================
#  ESCUADRON, FICHA DEL PILOTO Y AMIGOS
#
#  El servidor (server/grupos.js) decide quien esta con quien y manda cada
#  segundo donde anda cada compañero (s_grupo); aqui solo se pinta:
#
#   - la lista del escuadron, arriba a la izquierda: lider, sistema,
#     distancia y casco de cada uno;
#   - un marcador sobre cada compañero en el HUD (rombo azul con nombre y
#     distancia), pegado al borde de la pantalla si queda fuera de la vista;
#     los que estan en otro sistema salen en la lista con el nombre del
#     sistema, y en el mapa F4 (MapaGalactico.gd);
#   - la invitacion pendiente, con Aceptar y Rechazar (o /aceptar, /rechazar);
#   - la ficha de un piloto al fijar su nave (o con /ficha Nombre): nave,
#     reputacion, escuadron y cuando se le vio. Nunca creditos ni bodega:
#     el servidor ni los manda;
#   - [F6] el panel con el escuadron y los amigos: invitar, expulsar, pasar
#     el mando, formacion, solicitudes, y "Ir" para abrir el mapa en el
#     sistema de un amigo.
# ============================================================

const UIStyle := preload("res://scripts/UIStyle.gd")
const AZUL := Color(0.45, 0.78, 1.0)
const ORO := Color(1.0, 0.82, 0.35)
const FICHA_S := 12.0

## Los pone MainManager.
var main = null
var noticias = null

var grupo = null                  # Dictionary o null, tal como llega
var amigos_info: Dictionary = {"lista": [], "solicitudes": []}
var invitacion: Dictionary = {}   # {de, miembros, hasta}
var ficha: Dictionary = {}
var _ficha_hasta := 0.0
var _ultimo_fijado := ""
var panel_abierto := false
var _modo_raton_antes := Input.MOUSE_MODE_VISIBLE

var _capa: CanvasLayer
var _marcas: Marcas
var _lista: PanelContainer
var _lista_txt: RichTextLabel
var _inv: PanelContainer
var _inv_txt: Label
var _ficha_panel: PanelContainer
var _ficha_txt: RichTextLabel
var _ficha_botones: HFlowContainer
var _panel: PanelContainer
var _col_grupo: VBoxContainer
var _col_amigos: VBoxContainer
var _campo: LineEdit
var _btn_ficha: Button = null
var _btn_invitar: Button = null
var _btn_comerciar: Button = null


## Los rombos de los compañeros, sobre la vista 3D.
class Marcas extends Control:
	var esc: Node

	func _draw() -> void:
		var m = esc.main
		if m == null or not (esc.grupo is Dictionary):
			return
		var cam := get_viewport().get_camera_3d()
		if cam == null:
			return
		var yo: Vector3 = m.local_ship_node.global_position if is_instance_valid(m.get("local_ship_node")) else cam.global_position
		var fuente := ThemeDB.fallback_font
		var r := get_viewport_rect().size
		var margen := 28.0
		for c in esc.grupo.get("miembros", []):
			var id := str(c.get("id", ""))
			if id == "" or id == NetworkManager.local_player_id:
				continue
			var nodo = m.active_ships.get(id)
			if nodo == null or not is_instance_valid(nodo):
				continue
			var p: Vector3 = nodo.global_position + Vector3(0, 4, 0)
			var detras := cam.is_position_behind(p)
			var s := cam.unproject_position(p)
			var fuera := detras or s.x < margen or s.y < margen or s.x > r.x - margen or s.y > r.y - margen
			if fuera:
				# Al borde, en la direccion del compañero.
				var centro := r * 0.5
				var d := s - centro
				if detras:
					d = -d
				if d.length() < 1.0:
					d = Vector2(0, -1)
				var k := minf((centro.x - margen) / maxf(absf(d.x), 0.001), (centro.y - margen) / maxf(absf(d.y), 0.001))
				s = centro + d * k
			var col: Color = ORO if bool(c.get("lider", false)) else AZUL
			var t := 9.0
			var rombo := PackedVector2Array([s + Vector2(0, -t), s + Vector2(t, 0), s + Vector2(0, t), s + Vector2(-t, 0), s + Vector2(0, -t)])
			draw_polyline(rombo, Color(0, 0, 0, 0.7), 4.0, true)
			draw_polyline(rombo, col, 2.0, true)
			if fuera:
				draw_line(s, s + (s - r * 0.5).normalized() * 14.0, col, 2.0, true)
			var dist := yo.distance_to(nodo.global_position)
			var txt := tr("%s%s  %s") % ["★ " if bool(c.get("lider", false)) else "", str(c.get("nombre", "")),
				(tr("%.1f km") % (dist / 1000.0)) if dist >= 1000.0 else (tr("%d m") % int(dist))]
			var pos := s + Vector2(12, -10)
			if pos.x > r.x - 160:
				pos.x = s.x - 12 - fuente.get_string_size(tr(txt), HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x
			draw_string_outline(fuente, pos, txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, 4, Color(0, 0, 0, 0.85))
			draw_string(fuente, pos, tr(txt), HORIZONTAL_ALIGNMENT_LEFT, -1, 13, col)


func _ready() -> void:
	name = "Escuadron"
	_monta()
	NetworkManager.grupo.connect(_al_grupo)
	NetworkManager.grupo_invitacion.connect(_al_invitacion)
	NetworkManager.ficha_piloto.connect(_al_ficha)
	NetworkManager.amigos.connect(_al_amigos)


# ---------------------------------------------------------------- interfaz

func _monta() -> void:
	_capa = CanvasLayer.new()
	_capa.layer = 5
	add_child(_capa)
	var raiz := Control.new()
	raiz.set_anchors_preset(Control.PRESET_FULL_RECT)
	raiz.mouse_filter = Control.MOUSE_FILTER_IGNORE
	raiz.theme = UIStyle.build_theme()
	_capa.add_child(raiz)

	_marcas = Marcas.new()
	_marcas.esc = self
	_marcas.set_anchors_preset(Control.PRESET_FULL_RECT)
	_marcas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	raiz.add_child(_marcas)

	# La lista del escuadron: a la izquierda, por encima del chat.
	_lista = _panelito(UIStyle.COL_PANEL_BG)
	_lista.anchor_top = 1.0
	_lista.anchor_bottom = 1.0
	_lista.offset_left = 12
	_lista.offset_right = 300
	# Crece hacia arriba desde el borde del chat, lo justo para su contenido.
	_lista.offset_top = -340
	_lista.offset_bottom = -340
	_lista.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_lista.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_lista_txt = _rico(13)
	_lista_txt.fit_content = true
	_lista.add_child(_lista_txt)
	_lista.visible = false
	raiz.add_child(_lista)

	# La invitacion: arriba en el centro.
	_inv = _panelito(UIStyle.COL_PANEL_BG_SOLID)
	_inv.anchor_left = 0.5
	_inv.anchor_right = 0.5
	_inv.offset_left = -230
	_inv.offset_right = 230
	_inv.offset_top = 90
	_inv.offset_bottom = 190
	var ci := VBoxContainer.new()
	ci.add_theme_constant_override("separation", 8)
	_inv.add_child(ci)
	_inv_txt = Label.new()
	_inv_txt.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_inv_txt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_inv_txt.add_theme_color_override("font_color", AZUL)
	ci.add_child(_inv_txt)
	var fi := HBoxContainer.new()
	fi.alignment = BoxContainer.ALIGNMENT_CENTER
	fi.add_theme_constant_override("separation", 12)
	ci.add_child(fi)
	fi.add_child(_boton("Aceptar", func(): responde(true)))
	fi.add_child(_boton("Rechazar", func(): responde(false)))
	_inv.visible = false
	raiz.add_child(_inv)

	# La ficha: a la derecha, a media altura.
	_ficha_panel = _panelito(UIStyle.COL_PANEL_BG_SOLID)
	_ficha_panel.anchor_left = 1.0
	_ficha_panel.anchor_right = 1.0
	_ficha_panel.anchor_top = 0.5
	_ficha_panel.anchor_bottom = 0.5
	_ficha_panel.offset_left = -330
	_ficha_panel.offset_right = -14
	_ficha_panel.offset_top = -40
	_ficha_panel.offset_bottom = -40
	var cf := VBoxContainer.new()
	cf.add_theme_constant_override("separation", 8)
	_ficha_panel.add_child(cf)
	_ficha_txt = _rico(14)
	_ficha_txt.fit_content = true
	cf.add_child(_ficha_txt)
	# Que salten de linea: con los de comercio ya no caben en una fila.
	_ficha_botones = HFlowContainer.new()
	_ficha_botones.add_theme_constant_override("h_separation", 6)
	_ficha_botones.add_theme_constant_override("v_separation", 6)
	cf.add_child(_ficha_botones)
	_ficha_panel.visible = false
	raiz.add_child(_ficha_panel)

	# [F6] Escuadron y amigos.
	_panel = _panelito(UIStyle.COL_PANEL_BG_SOLID)
	UIStyle.modal(_panel)
	_panel.anchor_left = 0.5
	_panel.anchor_right = 0.5
	_panel.anchor_top = 0.5
	_panel.anchor_bottom = 0.5
	_panel.offset_left = -390
	_panel.offset_right = 390
	_panel.offset_top = -250
	_panel.offset_bottom = 250
	var cp := VBoxContainer.new()
	cp.add_theme_constant_override("separation", 10)
	_panel.add_child(cp)
	var titulo := Label.new()
	titulo.text = "Escuadrón y amigos"
	cp.add_child(UIStyle.cabecera(titulo, "escuadron"))
	var fila := HBoxContainer.new()
	fila.add_theme_constant_override("separation", 8)
	cp.add_child(fila)
	_campo = LineEdit.new()
	_campo.placeholder_text = "Nombre de un piloto"
	_campo.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	fila.add_child(_campo)
	fila.add_child(_boton("Invitar", func(): _con_nombre("c_grupo_invitar")))
	fila.add_child(_boton("Añadir amigo", func(): _con_nombre("c_amigo", {"si": true})))
	fila.add_child(_boton("Ficha", func(): _con_nombre("c_ficha")))
	var columnas := HBoxContainer.new()
	columnas.size_flags_vertical = Control.SIZE_EXPAND_FILL
	columnas.add_theme_constant_override("separation", 16)
	cp.add_child(columnas)
	_col_grupo = _columna(columnas)
	_col_amigos = _columna(columnas)
	var pie := Label.new()
	pie.text = "[F6] o [Esc]: cerrar · En el chat: /invitar /aceptar /salir /formar /ficha /amigo · /g habla al escuadrón · [F7] contenedores y escoltas"
	pie.add_theme_color_override("font_color", UIStyle.COL_TEXT_DIM)
	pie.add_theme_font_size_override("font_size", 12)
	cp.add_child(pie)
	_panel.visible = false
	raiz.add_child(_panel)


func _panelito(fondo: Color) -> PanelContainer:
	var p := PanelContainer.new()
	var e := UIStyle.panel(fondo, UIStyle.COL_BORDER_BRIGHT)
	e.set_content_margin_all(10)
	p.add_theme_stylebox_override("panel", e)
	return p


func _rico(tam: int) -> RichTextLabel:
	var r := RichTextLabel.new()
	r.bbcode_enabled = true
	r.scroll_active = false
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	r.add_theme_font_size_override("normal_font_size", tam)
	r.add_theme_font_size_override("bold_font_size", tam)
	r.add_theme_constant_override("outline_size", 4)
	r.add_theme_color_override("font_outline_color", UIStyle.COL_OUTLINE)
	return r


func _boton(texto: String, f: Callable) -> Button:
	var b := Button.new()
	b.text = texto
	b.focus_mode = Control.FOCUS_NONE
	b.pressed.connect(f)
	return b


func _columna(padre: Control) -> VBoxContainer:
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


# ---------------------------------------------------------------- entrada

# Con el panel abierto, F6 y Esc se miran antes que la interfaz: si no, con
# el cursor en el campo de nombre el LineEdit se queda el Esc, el panel no se
# cierra y el campo conserva el foco (y con el, TAB, que ya no suelta el raton).
func _input(ev: InputEvent) -> void:
	if not panel_abierto or not (ev is InputEventKey and ev.pressed and not ev.echo):
		return
	if ev.keycode == KEY_F6 or ev.keycode == KEY_ESCAPE:
		cierra_panel()
		get_viewport().set_input_as_handled()


func _unhandled_input(ev: InputEvent) -> void:
	if not (ev is InputEventKey and ev.pressed and not ev.echo):
		return
	if ev.keycode == KEY_F6 and not panel_abierto:
		abre_panel()
		get_viewport().set_input_as_handled()


func abre_panel() -> void:
	if not panel_abierto:
		_modo_raton_antes = Input.mouse_mode
	panel_abierto = true
	_panel.visible = true
	UIStyle.aparece(_panel)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	NetworkManager.send_json({"type": "c_amigos"})
	_pinta_panel()


func cierra_panel() -> void:
	panel_abierto = false
	_panel.visible = false
	# Nada del panel puede quedarse con el teclado (TAB es de los mandos).
	var foco := get_viewport().gui_get_focus_owner()
	if foco and _panel.is_ancestor_of(foco):
		foco.release_focus()
	_campo.release_focus()
	Input.mouse_mode = _modo_raton_antes


func _con_nombre(tipo: String, extra: Dictionary = {}) -> void:
	var n := _campo.text.strip_edges()
	if n == "":
		return
	var d := {"type": tipo, "nombre": n}
	d.merge(extra)
	NetworkManager.send_json(d)


func responde(si: bool) -> void:
	NetworkManager.send_json({"type": "c_grupo_responder", "si": si})
	invitacion = {}
	_inv.visible = false


# ---------------------------------------------------------------- recibir

func _al_grupo(g) -> void:
	grupo = g if g is Dictionary else null
	_pinta_lista()
	if panel_abierto:
		_pinta_panel()


func _al_invitacion(d: Dictionary) -> void:
	invitacion = {"de": str(d.get("de", "")), "miembros": int(d.get("miembros", 1)),
		"hasta": Time.get_ticks_msec() / 1000.0 + float(d.get("segundos", 120))}
	var txt := tr("%s te invita a su escuadrón (%d piloto%s).") % [invitacion["de"], invitacion["miembros"],
		"" if invitacion["miembros"] == 1 else "s"]
	_inv_txt.text = "◆ " + txt + tr("\n/aceptar o /rechazar en el chat")
	_inv.visible = true
	# Para pulsar los botones hace falta el raton.
	if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _al_amigos(d: Dictionary) -> void:
	amigos_info = d
	if panel_abierto:
		_pinta_panel()


func _al_ficha(d: Dictionary) -> void:
	ficha = d
	_ficha_hasta = Time.get_ticks_msec() / 1000.0 + FICHA_S
	_pinta_ficha()
	_ficha_panel.visible = true


# ---------------------------------------------------------------- pintar

func _process(_delta: float) -> void:
	var ahora := Time.get_ticks_msec() / 1000.0
	_marcas.queue_redraw()
	if _inv.visible and not invitacion.is_empty() and ahora > float(invitacion["hasta"]):
		invitacion = {}
		_inv.visible = false
	if _ficha_panel.visible and ahora > _ficha_hasta and not panel_abierto:
		_ficha_panel.visible = false
	_mira_objetivo()
	# La distancia de la lista cambia con cada fotograma, pero basta con dos veces por segundo.
	if grupo is Dictionary and Engine.get_process_frames() % 30 == 0:
		_pinta_lista()


## Al fijar la nave de otro piloto: su ficha, y los botones en el panel del objetivo.
func _mira_objetivo() -> void:
	if main == null:
		return
	var id := str(main.get("current_locked_target_id")) if main.get("current_locked_target_id") != null else ""
	var nodo = main.active_ships.get(id) if id != "" else null
	var es_piloto: bool = nodo != null and is_instance_valid(nodo) and str(nodo.get("entity_type")) == "ship" \
		and id != NetworkManager.local_player_id
	if id != _ultimo_fijado:
		_ultimo_fijado = id
		if es_piloto:
			NetworkManager.send_json({"type": "c_ficha", "id": id})
	_pon_botones_objetivo(es_piloto)


func _pon_botones_objetivo(visible_: bool) -> void:
	var bf = main.get("btn_formacion")
	if _btn_ficha == null and bf != null and bf.get_parent():
		_btn_ficha = Button.new()
		_btn_ficha.text = "Ficha"
		_btn_ficha.tooltip_text = "Ver la ficha de este piloto"
		_btn_ficha.pressed.connect(func(): NetworkManager.send_json({"type": "c_ficha", "id": _ultimo_fijado}))
		bf.get_parent().add_child(_btn_ficha)
		_btn_invitar = Button.new()
		_btn_invitar.text = "Invitar"
		_btn_invitar.tooltip_text = "Invitar a este piloto a tu escuadrón"
		_btn_invitar.pressed.connect(func(): NetworkManager.send_json({"type": "c_grupo_invitar", "id": _ultimo_fijado}))
		bf.get_parent().add_child(_btn_invitar)
		_btn_comerciar = Button.new()
		_btn_comerciar.text = "Comerciar"
		_btn_comerciar.tooltip_text = "Proponer un intercambio a este piloto (a menos de 50 m, o en la misma ciudad)"
		_btn_comerciar.pressed.connect(func(): NetworkManager.send_json({"type": "c_trade_propone", "id": _ultimo_fijado}))
		bf.get_parent().add_child(_btn_comerciar)
	if _btn_ficha:
		_btn_comerciar.visible = visible_
		_btn_ficha.visible = visible_
		_btn_invitar.visible = visible_ and not _es_companero_id(_ultimo_fijado)


func _es_companero_id(id: String) -> bool:
	if not (grupo is Dictionary):
		return false
	for c in grupo.get("miembros", []):
		if str(c.get("id", "")) == id:
			return true
	return false


func _soy_lider() -> bool:
	if not (grupo is Dictionary):
		return false
	return str(grupo.get("lider", "")) == NetworkManager.piloto_nombre


func _distancia_a(c: Dictionary) -> String:
	if main == null:
		return ""
	var nodo = main.active_ships.get(str(c.get("id", "")))
	var yo = main.get("local_ship_node")
	if nodo == null or not is_instance_valid(nodo) or yo == null or not is_instance_valid(yo):
		return ""
	var d: float = yo.global_position.distance_to(nodo.global_position)
	return (tr("%.1f km") % (d / 1000.0)) if d >= 1000.0 else (tr("%d m") % int(d))


func _sistema_local() -> String:
	if not (grupo is Dictionary):
		return ""
	for c in grupo.get("miembros", []):
		if str(c.get("nombre", "")) == NetworkManager.piloto_nombre:
			return str(c.get("sistema", ""))
	return ""


func _linea_miembro(c: Dictionary) -> String:
	var aqui := _sistema_local()
	var col := ORO if bool(c.get("lider", false)) else AZUL
	var nombre := ("★ " if bool(c.get("lider", false)) else "◆ ") + _escapa(str(c.get("nombre", "")))
	var donde := ""
	if not bool(c.get("conectado", false)):
		donde = tr("[color=#%s]desconectado[/color]") % UIStyle.COL_TEXT_DIM.to_html(false)
	elif str(c.get("nombre", "")) == NetworkManager.piloto_nombre:
		donde = "tú"
	elif str(c.get("sistema", "")) != aqui:
		donde = tr("[color=#%s]en %s[/color]") % [UIStyle.COL_AMBER.to_html(false), _escapa(str(c.get("sistemaNombre", c.get("sistema", ""))))]
	else:
		donde = _distancia_a(c)
		if bool(c.get("posado", false)):
			donde += " · posado"
		if bool(c.get("enFormacion", false)):
			donde += " · ✈ en V"
	if c.has("casco") and bool(c.get("conectado", false)) and str(c.get("nombre", "")) != NetworkManager.piloto_nombre:
		var casco := int(c["casco"])
		var cc := UIStyle.COL_GREEN if casco > 60 else (UIStyle.COL_AMBER if casco > 25 else UIStyle.COL_RED)
		donde += tr(" [color=#%s]▮%d%%[/color]") % [cc.to_html(false), casco]
	return tr("[color=#%s][b]%s[/b][/color]  %s") % [col.to_html(false), nombre, donde]


func _pinta_lista() -> void:
	if not (grupo is Dictionary):
		_lista.visible = false
		return
	_lista.visible = true
	var b := PackedStringArray()
	b.append(tr("[color=#%s][b]ESCUADRÓN[/b]  %d/%d%s[/color]") % [UIStyle.COL_CYAN.to_html(false),
		grupo.get("miembros", []).size(), int(grupo.get("max", 5)), "  ·  ✈ formación" if bool(grupo.get("formacion", false)) else ""])
	for c in grupo.get("miembros", []):
		b.append(_linea_miembro(c))
	_lista_txt.text = "\n".join(b)


func _pinta_ficha() -> void:
	if ficha.is_empty():
		return
	var b := PackedStringArray()
	b.append(tr("[color=#%s][b]%s[/b][/color]%s") % [UIStyle.COL_CYAN.to_html(false), _escapa(str(ficha.get("nombre", ""))),
		tr("  [color=#%s]★ amigo[/color]") % ORO.to_html(false) if bool(ficha.get("mutuo", false)) else ""])
	b.append(tr("Nave: [b]%s[/b]") % _escapa(str(ficha.get("naveNombre", ficha.get("nave", "")))))
	b.append(tr("Reputación: [b]%s[/b] (%d)") % [_escapa(str(ficha.get("rango", ""))), int(float(ficha.get("reputacion", 0)))])
	var e = ficha.get("escuadron")
	if e is Dictionary:
		b.append(tr("Escuadrón: de [b]%s[/b], %d piloto%s") % [_escapa(str(e.get("lider", ""))), int(e.get("miembros", 0)),
			"" if int(e.get("miembros", 0)) == 1 else "s"])
	else:
		b.append("Escuadrón: vuela solo")
	b.append(tr("Visto: ") + (tr("[color=#%s]conectado ahora[/color]") % UIStyle.COL_GREEN.to_html(false) if bool(ficha.get("conectado", false))
		else hace(float(ficha.get("visto", 0)))))
	_ficha_txt.text = "\n".join(b)
	for h in _ficha_botones.get_children():
		h.queue_free()
	var nombre := str(ficha.get("nombre", ""))
	if nombre == NetworkManager.piloto_nombre:
		return
	if not bool(ficha.get("mismoEscuadron", false)):
		_ficha_botones.add_child(_boton("Invitar", func(): NetworkManager.send_json({"type": "c_grupo_invitar", "nombre": nombre})))
	if not bool(ficha.get("esAmigo", false)):
		_ficha_botones.add_child(_boton("Amigo", func(): NetworkManager.send_json({"type": "c_amigo", "nombre": nombre, "si": true})))
	_ficha_botones.add_child(_boton("Comerciar", func(): NetworkManager.send_json({"type": "c_trade_propone", "nombre": nombre})))
	_ficha_botones.add_child(_boton("Dar caja", func(): NetworkManager.send_json({"type": "c_caja_da", "nombre": nombre})))
	_ficha_botones.add_child(_boton("Cargar en su nave", func(): NetworkManager.send_json({"type": "c_caja_a_bodega_ajena", "nombre": nombre})))
	_ficha_botones.add_child(_boton("Mi bodega: permiso", func():
		NetworkManager.send_json({"type": "c_bodega_permiso", "nombre": nombre, "si": true})))
	_ficha_botones.add_child(_boton("Privado", func():
		var chat = main.get_node_or_null("Chat") if main else null
		if chat:
			chat.abre(tr("/p ") + nombre + " ")))
	_ficha_botones.add_child(_boton("✕", func(): _ficha_panel.visible = false))


## "hace 3 h", a partir de la hora del servidor en ms.
func hace(t_ms: float) -> String:
	if t_ms <= 0.0:
		return "nunca"
	var ahora := Time.get_unix_time_from_system() * 1000.0 + NetworkManager.reloj_servidor_ms
	var s := maxf(0.0, (ahora - t_ms) / 1000.0)
	if s < 90.0:
		return "hace un momento"
	if s < 3600.0:
		return tr("hace %d min") % int(s / 60.0)
	if s < 86400.0 * 2:
		return tr("hace %d h") % int(s / 3600.0)
	return tr("hace %d días") % int(s / 86400.0)


func _pinta_panel() -> void:
	for h in _col_grupo.get_children():
		h.queue_free()
	for h in _col_amigos.get_children():
		h.queue_free()
	_cabecera(_col_grupo, "Escuadrón")
	if not (grupo is Dictionary):
		_texto(_col_grupo, "Vuelas solo. Escribe un nombre arriba y pulsa Invitar, o fija la nave de otro piloto y pulsa Invitar.", UIStyle.COL_TEXT_DIM)
	else:
		var lider := _soy_lider()
		for c in grupo.get("miembros", []):
			var f := HBoxContainer.new()
			f.add_theme_constant_override("separation", 6)
			var l := _rico(14)
			l.fit_content = true
			l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			l.text = _linea_miembro(c)
			f.add_child(l)
			var n := str(c.get("nombre", ""))
			if lider and n != NetworkManager.piloto_nombre:
				f.add_child(_boton("Líder", func(): NetworkManager.send_json({"type": "c_grupo_lider", "nombre": n})))
				f.add_child(_boton("Expulsar", func(): NetworkManager.send_json({"type": "c_grupo_expulsar", "nombre": n})))
			_col_grupo.add_child(f)
		var acciones := HBoxContainer.new()
		acciones.add_theme_constant_override("separation", 8)
		var form := bool(grupo.get("formacion", false))
		if lider:
			acciones.add_child(_boton("Romper formación" if form else "Formación en V",
				func(): NetworkManager.send_json({"type": "c_grupo_formacion", "si": not form})))
		elif form:
			acciones.add_child(_boton("Volver a la V", func(): NetworkManager.send_json({"type": "c_grupo_formacion"})))
		acciones.add_child(_boton("Salir del escuadrón", func(): NetworkManager.send_json({"type": "c_grupo_salir"})))
		_col_grupo.add_child(acciones)

	_cabecera(_col_amigos, "Amigos")
	var lista: Array = amigos_info.get("lista", [])
	if lista.is_empty():
		_texto(_col_amigos, "Aún no tienes amigos apuntados. Cuando los dos os añadís, veis dónde anda el otro y os avisa al conectarse.", UIStyle.COL_TEXT_DIM)
	for a in lista:
		var f := HBoxContainer.new()
		f.add_theme_constant_override("separation", 6)
		var l := _rico(14)
		l.fit_content = true
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var n := str(a.get("nombre", ""))
		var estado := ""
		if not bool(a.get("mutuo", false)):
			estado = tr("[color=#%s]esperando a que te añada[/color]") % UIStyle.COL_TEXT_DIM.to_html(false)
		elif bool(a.get("conectado", false)):
			estado = tr("[color=#%s]● en %s[/color]") % [UIStyle.COL_GREEN.to_html(false), _escapa(str(a.get("sistemaNombre", a.get("sistema", ""))))]
		else:
			estado = tr("[color=#%s]○ %s[/color]") % [UIStyle.COL_TEXT_DIM.to_html(false), hace(float(a.get("visto", 0)))]
		l.text = tr("[color=#%s][b]★ %s[/b][/color]  %s") % [ORO.to_html(false), _escapa(n), estado]
		f.add_child(l)
		# "Ir" solo si esta en otro sistema: al tuyo ya has llegado.
		if bool(a.get("conectado", false)) and str(a.get("sistema", "")) != NetworkManager.current_system_id:
			var sis := str(a.get("sistema", ""))
			f.add_child(_boton("Ir", func(): ir_al_sistema(sis)))
		f.add_child(_boton("Ficha", func(): NetworkManager.send_json({"type": "c_ficha", "nombre": n})))
		f.add_child(_boton("✕", func(): NetworkManager.send_json({"type": "c_amigo", "nombre": n, "si": false})))
		_col_amigos.add_child(f)
	var sol: Array = amigos_info.get("solicitudes", [])
	if not sol.is_empty():
		_cabecera(_col_amigos, "Te quieren añadir")
		for n in sol:
			var nn := str(n)
			var f := HBoxContainer.new()
			var l := Label.new()
			l.text = nn
			l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			f.add_child(l)
			f.add_child(_boton("Aceptar", func(): NetworkManager.send_json({"type": "c_amigo", "nombre": nn, "si": true})))
			_col_amigos.add_child(f)


func _cabecera(padre: Control, t: String) -> void:
	var l := Label.new()
	l.text = t.to_upper()
	l.add_theme_color_override("font_color", UIStyle.COL_AMBER)
	l.add_theme_font_size_override("font_size", 15)
	padre.add_child(l)


func _texto(padre: Control, t: String, col: Color) -> void:
	var l := Label.new()
	l.text = t
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.add_theme_color_override("font_color", col)
	padre.add_child(l)


## "Ir": el mapa F4 abierto en el sistema de un amigo o compañero, listo para saltar.
func ir_al_sistema(sistema: String) -> void:
	var mapa = main.get("mapa_galactico") if main else null
	if mapa == null:
		return
	cierra_panel()
	mapa.abre_en(sistema)


func _escapa(t: String) -> String:
	return t.replace("[", "[lb]")
