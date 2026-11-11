extends Node

# ============================================================
#  CONTENEDOR DE BOTIN Y ESCOLTAS (fase 4 del multijugador)
#
#  El servidor decide todo (server/contenedores.js y server/escoltas.js);
#  aqui solo se pinta y se pide:
#
#   - [F7] el panel de MISIONES con dos pestañas:
#       · Contenedores: los tuyos (la clave, donde flotan -el GPS- o "en
#         manos de alguien" si te lo han robado, y cuanto les queda) y los
#         ajenos que llevas a bordo, con [Soltar] y la clave para abrirlos;
#       · Escoltas: el tablon de "busco escolta" de todos los sistemas, con
#         [Aceptar]; pedir escolta tu (destino y pago en garantia); y las
#         tuyas, con [Cancelar] o [Abandonar].
#   - La ventana de un contenedor (BOTIN en la vista general): si es tuyo o
#     sabes la clave, eliges que mineral y que cajas pasan a la bodega; si es
#     de otro, te lo llevas cerrado (en alta seguridad es delito) o pruebas
#     la clave.
#   - En el HUD: el marcador de tus contenedores que flotan en el sistema
#     (📦 naranja) y el de tu mercante o tu escolta (🛡️ verde), y una linea
#     con como va la escolta.
# ============================================================

const UIStyle := preload("res://scripts/UIStyle.gd")
const NARANJA := Color(1.0, 0.68, 0.22)
const VERDE := Color(0.45, 1.0, 0.6)
const PREFIJO := "cont_"

## Los pone MainManager.
var main = null
var noticias = null

var conts: Dictionary = {"mios": [], "llevo": [], "refugio": false}
var viendo: Dictionary = {}           # el contenedor abierto en la ventana (s_contenedor), o {}
var viendo_id := ""                    # id (sin prefijo) del que se mira, aunque aun no haya llegado
var escoltas: Dictionary = {"publicadas": [], "mias": [], "destinos": [], "pagoMin": 200, "valorCarga": 0}
var escolta_activa = null              # Dictionary o null (s_escolta)
var panel_abierto := false
var _modo_raton_antes := Input.MOUSE_MODE_VISIBLE

var _capa: CanvasLayer
var _marcas: Marcas
var _estado: Label
var _panel: PanelContainer
var _tabs: TabContainer
var _col_conts: VBoxContainer
var _col_escoltas: VBoxContainer
var _ventana: PanelContainer
var _ventana_titulo: Label
var _ventana_cuerpo: VBoxContainer
var _aviso: Label
var _aviso_t := 0.0
var _cantidades: Dictionary = {}       # mineral -> SpinBox
var _cajas_sel: Dictionary = {}        # id de caja -> true
var _destino := ""
var _pago := 1000


## Los marcadores del HUD: tus contenedores flotando y tu compañero de escolta.
class Marcas extends Control:
	var mis: Node

	func _draw() -> void:
		var m = mis.main
		var cam := get_viewport().get_camera_3d()
		if m == null or cam == null:
			return
		var yo: Vector3 = m.local_ship_node.global_position if is_instance_valid(m.get("local_ship_node")) else cam.global_position
		for c in mis.conts.get("mios", []):
			if str(c.get("estado", "")) != "flotando" or str(c.get("sistema", "")) != NetworkManager.current_system_id:
				continue
			var p := Vector3(float(c.get("x", 0)), float(c.get("y", 0)), float(c.get("z", 0)))
			_marca(cam, yo, p, "📦 tu carga", NARANJA)
		var e = mis.escolta_activa
		if e is Dictionary and e.get("otro") is Dictionary:
			var o: Dictionary = e["otro"]
			if str(o.get("sistema", "")) == NetworkManager.current_system_id:
				var nodo = m.active_ships.get(str(o.get("id", ""))) if m.get("active_ships") != null else null
				var p2: Vector3 = nodo.global_position if nodo != null and is_instance_valid(nodo) \
					else Vector3(float(o.get("x", 0)), float(o.get("y", 0)), float(o.get("z", 0)))
				_marca(cam, yo, p2 + Vector3(0, 6, 0), "🛡️ " + str(o.get("nombre", "")), VERDE)

	func _marca(cam: Camera3D, yo: Vector3, p: Vector3, nombre: String, col: Color) -> void:
		var r := get_viewport_rect().size
		var margen := 28.0
		var detras := cam.is_position_behind(p)
		var s := cam.unproject_position(p)
		var fuera := detras or s.x < margen or s.y < margen or s.x > r.x - margen or s.y > r.y - margen
		if fuera:
			var centro := r * 0.5
			var d := s - centro
			if detras:
				d = -d
			if d.length() < 1.0:
				d = Vector2(0, -1)
			var k := minf((centro.x - margen) / maxf(absf(d.x), 0.001), (centro.y - margen) / maxf(absf(d.y), 0.001))
			s = centro + d * k
		var t := 8.0
		var cuadro := PackedVector2Array([s + Vector2(-t, -t), s + Vector2(t, -t), s + Vector2(t, t), s + Vector2(-t, t), s + Vector2(-t, -t)])
		draw_polyline(cuadro, Color(0, 0, 0, 0.7), 4.0, true)
		draw_polyline(cuadro, col, 2.0, true)
		var dist := yo.distance_to(p)
		var txt := "%s  %s" % [nombre, (tr("%.1f km") % (dist / 1000.0)) if dist >= 1000.0 else (tr("%d m") % int(dist))]
		var fuente := ThemeDB.fallback_font
		var pos := s + Vector2(12, -10)
		if pos.x > r.x - 170:
			pos.x = s.x - 12 - fuente.get_string_size(tr(txt), HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x
		draw_string_outline(fuente, pos, txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, 4, Color(0, 0, 0, 0.85))
		draw_string(fuente, pos, tr(txt), HORIZONTAL_ALIGNMENT_LEFT, -1, 13, col)


func _ready() -> void:
	name = "Misiones"
	_monta()
	NetworkManager.misiones.connect(_al_mensaje)


# ---------------------------------------------------------------- interfaz

func _monta() -> void:
	_capa = CanvasLayer.new()
	_capa.layer = 6
	add_child(_capa)
	var raiz := Control.new()
	raiz.set_anchors_preset(Control.PRESET_FULL_RECT)
	raiz.mouse_filter = Control.MOUSE_FILTER_IGNORE
	raiz.theme = UIStyle.build_theme()
	_capa.add_child(raiz)

	_marcas = Marcas.new()
	_marcas.mis = self
	_marcas.set_anchors_preset(Control.PRESET_FULL_RECT)
	_marcas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	raiz.add_child(_marcas)

	# La linea de estado: arriba a la derecha, bajo el radar.
	_estado = Label.new()
	_estado.anchor_left = 1.0
	_estado.anchor_right = 1.0
	_estado.offset_left = -520
	_estado.offset_right = -16
	_estado.offset_top = 64
	_estado.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_estado.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_estado.add_theme_font_size_override("font_size", 14)
	_estado.add_theme_constant_override("outline_size", 4)
	_estado.add_theme_color_override("font_outline_color", UIStyle.COL_OUTLINE)
	_estado.mouse_filter = Control.MOUSE_FILTER_IGNORE
	raiz.add_child(_estado)

	# [F7] El panel.
	_panel = _panelito(UIStyle.COL_PANEL_BG_SOLID)
	UIStyle.modal(_panel)
	_panel.anchor_left = 0.5
	_panel.anchor_right = 0.5
	_panel.anchor_top = 0.5
	_panel.anchor_bottom = 0.5
	_panel.offset_left = -420
	_panel.offset_right = 420
	_panel.offset_top = -270
	_panel.offset_bottom = 270
	var cp := VBoxContainer.new()
	cp.add_theme_constant_override("separation", 8)
	_panel.add_child(cp)
	var titulo := Label.new()
	titulo.text = "Misiones de grupo — contenedores y escoltas"
	cp.add_child(UIStyle.cabecera(titulo, "misiones"))
	_tabs = TabContainer.new()
	_tabs.size_flags_vertical = Control.SIZE_EXPAND_FILL
	cp.add_child(_tabs)
	_col_conts = _pestaña("📦 Contenedores")
	_col_escoltas = _pestaña("🛡️ Escoltas")
	_tabs.tab_changed.connect(func(i: int):
		if i == 1:
			NetworkManager.send_json({"type": "c_escoltas_pide"}))
	var pie := Label.new()
	pie.text = "[F7] o [Esc]: cerrar · Los contratos de escuadrón y los convoyes, en la terminal de un puesto · /contenedores /escoltas"
	pie.add_theme_color_override("font_color", UIStyle.COL_TEXT_DIM)
	pie.add_theme_font_size_override("font_size", 12)
	cp.add_child(pie)
	_panel.visible = false
	raiz.add_child(_panel)

	# La ventana de un contenedor.
	_ventana = _panelito(UIStyle.COL_PANEL_BG_SOLID)
	_ventana.anchor_left = 0.5
	_ventana.anchor_right = 0.5
	_ventana.anchor_top = 0.5
	_ventana.anchor_bottom = 0.5
	_ventana.offset_left = -260
	_ventana.offset_right = 260
	_ventana.offset_top = -200
	_ventana.offset_bottom = 200
	var cv := VBoxContainer.new()
	cv.add_theme_constant_override("separation", 8)
	_ventana.add_child(cv)
	_ventana_titulo = Label.new()
	_ventana_titulo.add_theme_font_size_override("font_size", 18)
	_ventana_titulo.add_theme_color_override("font_color", NARANJA)
	cv.add_child(_ventana_titulo)
	var sc := ScrollContainer.new()
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	cv.add_child(sc)
	_ventana_cuerpo = VBoxContainer.new()
	_ventana_cuerpo.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_ventana_cuerpo.add_theme_constant_override("separation", 6)
	sc.add_child(_ventana_cuerpo)
	var cerrar := _boton("Cerrar", cierra_ventana)
	cv.add_child(cerrar)
	_ventana.visible = false
	raiz.add_child(_ventana)

	_aviso = Label.new()
	_aviso.anchor_left = 0.5
	_aviso.anchor_right = 0.5
	_aviso.offset_left = -360
	_aviso.offset_right = 360
	# Abajo, en el centro: arriba estan las noticias y el panel F7 ocupa el medio.
	_aviso.anchor_top = 1.0
	_aviso.anchor_bottom = 1.0
	_aviso.offset_top = -84
	_aviso.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_aviso.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_aviso.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_aviso.add_theme_font_size_override("font_size", 16)
	_aviso.add_theme_constant_override("outline_size", 5)
	_aviso.add_theme_color_override("font_outline_color", UIStyle.COL_OUTLINE)
	_aviso.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_aviso.visible = false
	raiz.add_child(_aviso)


func _panelito(fondo: Color) -> PanelContainer:
	var p := PanelContainer.new()
	var e := UIStyle.panel(fondo, UIStyle.COL_BORDER_BRIGHT)
	e.set_content_margin_all(10)
	p.add_theme_stylebox_override("panel", e)
	return p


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


func _boton(texto: String, f: Callable) -> Button:
	var b := Button.new()
	b.text = texto
	b.focus_mode = Control.FOCUS_NONE
	b.pressed.connect(f)
	return b


func _etiqueta(t: String, c: Color, tam: int = 14) -> Label:
	var l := Label.new()
	l.text = t
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.add_theme_font_size_override("font_size", tam)
	l.add_theme_color_override("font_color", c)
	return l


func _limpia(n: Node) -> void:
	for h in n.get_children():
		n.remove_child(h)
		h.queue_free()


static func tiempo(ms: float) -> String:
	var s := int(ms / 1000.0)
	if s >= 3600:
		return Idioma.t("%d h %02d min") % [s / 3600, (s % 3600) / 60]
	return Idioma.t("%d min") % [s / 60]


static func creditos(n: float) -> String:
	var s := str(int(round(absf(n))))
	var out := ""
	while s.length() > 3:
		out = "." + s.substr(s.length() - 3) + out
		s = s.substr(0, s.length() - 3)
	return ("-" if n < 0 else "") + s + out + Idioma.t(" cr")


static func mineral_txt(m: Dictionary) -> String:
	var partes := []
	for k in m.keys():
		if int(m[k]) > 0:
			partes.append(Idioma.t("%d u de %s") % [int(m[k]), str(k)])
	return ", ".join(partes) if not partes.is_empty() else "sin mineral"


# ---------------------------------------------------------------- entrada

# Abiertos, F7 y Esc se miran antes que la interfaz: si un campo de texto
# tiene el foco se quedaria el Esc, y con el foco tambien TAB (ver Escuadron.gd).
func _input(ev: InputEvent) -> void:
	if not (ev is InputEventKey and ev.pressed and not ev.echo):
		return
	if ev.keycode == KEY_F7 and panel_abierto:
		cierra_panel()
		get_viewport().set_input_as_handled()
	elif ev.keycode == KEY_ESCAPE and (panel_abierto or _ventana.visible):
		cierra_panel()
		cierra_ventana()
		get_viewport().set_input_as_handled()


func _unhandled_input(ev: InputEvent) -> void:
	if not (ev is InputEventKey and ev.pressed and not ev.echo):
		return
	if ev.keycode == KEY_F7 and not panel_abierto:
		abre_panel()
		get_viewport().set_input_as_handled()


## Que nada de la ventana o del panel se quede con el teclado al cerrarlos.
func _suelta_foco(de: Control) -> void:
	var foco := get_viewport().gui_get_focus_owner()
	if foco and (foco == de or de.is_ancestor_of(foco)):
		foco.release_focus()


func abre_panel(pestaña: int = -1) -> void:
	if not panel_abierto:
		_modo_raton_antes = Input.mouse_mode
	panel_abierto = true
	_panel.visible = true
	UIStyle.aparece(_panel)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if pestaña >= 0:
		_tabs.current_tab = pestaña
	NetworkManager.send_json({"type": "c_contenedores_pide"})
	NetworkManager.send_json({"type": "c_escoltas_pide"})
	_pinta_conts()
	_pinta_escoltas()


func cierra_panel() -> void:
	if not panel_abierto:
		return
	panel_abierto = false
	_panel.visible = false
	_suelta_foco(_panel)
	if not _ventana.visible:
		Input.mouse_mode = _modo_raton_antes


func cierra_ventana() -> void:
	if not _ventana.visible:
		return
	_ventana.visible = false
	_suelta_foco(_ventana)
	viendo = {}
	viendo_id = ""
	if not panel_abierto:
		Input.mouse_mode = _modo_raton_antes


func _abre_ventana() -> void:
	if not _ventana.visible and not panel_abierto:
		_modo_raton_antes = Input.mouse_mode
	_ventana.visible = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _avisa(t: String, c: Color = Color.WHITE, s: float = 5.0) -> void:
	_aviso.text = t
	_aviso.add_theme_color_override("font_color", c)
	_aviso.visible = true
	_aviso_t = s


## BOTIN en la vista general, sobre un contenedor (id de la entidad).
func botin(entidad: String) -> void:
	var id := entidad.trim_prefix(PREFIJO)
	viendo_id = id
	viendo = {}
	if _es_mio(id) or _lo_abro(id):
		# El servidor manda lo que hay dentro (s_contenedor).
		NetworkManager.send_json({"type": "c_loot_container", "id": id})
		_ventana_titulo.text = tr("📦 Contenedor ") + id
		_limpia(_ventana_cuerpo)
		_ventana_cuerpo.add_child(_etiqueta("Abriendo...", UIStyle.COL_TEXT_DIM))
	else:
		_pinta_ajeno(id, _dueño_de(entidad))
	_abre_ventana()


func _es_mio(id: String) -> bool:
	for c in conts.get("mios", []):
		if str(c.get("id", "")) == id:
			return true
	return false


func _lo_abro(id: String) -> bool:
	for c in conts.get("llevo", []):
		if str(c.get("id", "")) == id and bool(c.get("abierto", false)):
			return true
	return false


func _dueño_de(entidad: String) -> String:
	var nodo = main.active_ships.get(entidad) if main != null and main.get("active_ships") != null else null
	if nodo != null and is_instance_valid(nodo):
		return str(nodo.get("ship_name")).trim_prefix("📦 Contenedor de ")
	return "otro piloto"


# ---------------------------------------------------------------- recibir

func _al_mensaje(d: Dictionary) -> void:
	match str(d.get("type", "")):
		"s_contenedores":
			conts = d
			if panel_abierto:
				_pinta_conts()
		"s_contenedor":
			viendo = d.get("contenedor", {})
			viendo_id = str(viendo.get("id", ""))
			_pinta_viendo(int(d.get("libre", 0)))
			_abre_ventana()
		"s_contenedor_result":
			var ok := bool(d.get("ok", false))
			_avisa(("📦 " if ok else "⚠ ") + str(d.get("texto", "")), NARANJA if ok else UIStyle.COL_RED)
			if ok and str(d.get("accion", "")) in ["recoge", "suelta"]:
				cierra_ventana()
			if ok and bool(d.get("vacio", false)):
				cierra_ventana()
		"s_contenedor_aviso", "s_escolta_aviso":
			# Al cartel de noticias (si no lo hay, al aviso propio): uno solo.
			var t := str(d.get("texto", ""))
			if noticias != null and noticias.has_method("anuncia"):
				noticias.anuncia(t)
			else:
				_avisa(t, NARANJA if d["type"] == "s_contenedor_aviso" else VERDE, 7.0)
		"s_escoltas":
			escoltas = d
			if _destino == "" and not (d.get("destinos", []) as Array).is_empty():
				_destino = str(d["destinos"][0].get("id", ""))
			if panel_abierto:
				_pinta_escoltas()
		"s_escolta":
			escolta_activa = d.get("activa") if d.get("activa") is Dictionary else null
		"s_escolta_result":
			var ok2 := bool(d.get("ok", false))
			_avisa(("🛡️ " if ok2 else "⚠ ") + str(d.get("texto", "")), VERDE if ok2 else UIStyle.COL_RED)
			NetworkManager.send_json({"type": "c_escoltas_pide"})


# ---------------------------------------------------------------- pintar

func _process(delta: float) -> void:
	_marcas.queue_redraw()
	if _aviso_t > 0.0:
		_aviso_t -= delta
		if _aviso_t <= 0.0:
			_aviso.visible = false
	if Engine.get_process_frames() % 20 == 0:
		_pinta_estado()


## La linea del HUD: la escolta en marcha y tus contenedores.
func _pinta_estado() -> void:
	var lineas := []
	var e = escolta_activa
	if e is Dictionary:
		var o = e.get("otro")
		var quien: String = str(o.get("nombre", "")) if o is Dictionary else "?"
		if str(e.get("papel", "")) == "escolta":
			lineas.append(tr("🛡️ Escoltas a %s hasta %s · %s si llega con toda la carga (lleva el %d %%)") % [quien,
				str(e.get("destinoNombre", "")), creditos(float(e.get("pago", 0))), int(round(float(e.get("fraccion", 1)) * 100))])
		else:
			lineas.append(tr("🛡️ %s te escolta hasta %s%s") % [quien if o is Dictionary else "Tu escolta", str(e.get("destinoNombre", "")),
				"" if o is Dictionary else " (desconectado)"])
	var flotan := 0
	var robados := 0
	for c in conts.get("mios", []):
		if str(c.get("estado", "")) == "flotando":
			flotan += 1
		elif str(c.get("estado", "")) == "robado":
			robados += 1
	if flotan > 0:
		lineas.append(tr("📦 %d contenedor%s tuyo%s flotando [F7]") % [flotan, "" if flotan == 1 else "es", "" if flotan == 1 else "s"])
	if robados > 0:
		lineas.append(tr("📦 %d contenedor%s en manos de otro") % [robados, "" if robados == 1 else "es"])
	var ajenos := (conts.get("llevo", []) as Array).size()
	if ajenos > 0:
		lineas.append(tr("⚠ Llevas %d contenedor%s ajeno%s%s") % [ajenos, "" if ajenos == 1 else "es", "" if ajenos == 1 else "s",
			"" if bool(conts.get("refugio", false)) else ": la aduana de las ciudades no te atiende"])
	_estado.text = "\n".join(lineas)
	_estado.add_theme_color_override("font_color", VERDE if e is Dictionary else NARANJA)


func _pinta_conts() -> void:
	_limpia(_col_conts)
	var mios: Array = conts.get("mios", [])
	_col_conts.add_child(_etiqueta("TUS CONTENEDORES", UIStyle.COL_CYAN, 15))
	if mios.is_empty():
		_col_conts.add_child(_etiqueta("Ninguno. Si te derriban con carga, cae en un contenedor cerrado con clave donde caíste: "
			+ tr("aquí verás dónde flota (2 h de vida) y su clave."), UIStyle.COL_TEXT_DIM, 13))
	for c in mios:
		var f := HBoxContainer.new()
		f.add_theme_constant_override("separation", 8)
		var izq := VBoxContainer.new()
		izq.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		f.add_child(izq)
		var est := str(c.get("estado", ""))
		var donde := ""
		if est == "flotando":
			donde = tr("flotando en ") + str(c.get("sistema", "")) + _distancia_a(c)
		elif est == "robado":
			donde = "EN MANOS DE ALGUIEN: el GPS no emite"
		else:
			donde = "a bordo"
		izq.add_child(_etiqueta(tr("📦 %s · %s") % [str(c.get("id", "")), donde], NARANJA if est == "flotando" else UIStyle.COL_RED, 15))
		izq.add_child(_etiqueta(tr("%s · %d caja%s · clave %s · le quedan %s") % [mineral_txt(c.get("mineral", {})), int(c.get("cajas", 0)),
			"" if int(c.get("cajas", 0)) == 1 else "s", str(c.get("clave", "")), tiempo(float(c.get("restanteMs", 0)))],
			UIStyle.COL_TEXT_DIM, 13))
		if est == "flotando" and str(c.get("sistema", "")) == NetworkManager.current_system_id:
			var cid := PREFIJO + str(c.get("id", ""))
			f.add_child(_boton("Ir (warp)", func(): NetworkManager.send_warp_to(cid)))
			f.add_child(_boton("Abrir", func(): botin(cid)))
		_col_conts.add_child(f)
	var llevo: Array = conts.get("llevo", [])
	_col_conts.add_child(HSeparator.new())
	_col_conts.add_child(_etiqueta("AJENOS QUE LLEVAS A BORDO", UIStyle.COL_CYAN, 15))
	if llevo.is_empty():
		_col_conts.add_child(_etiqueta("Ninguno. Un contenedor ajeno se lleva entero y cerrado; soltarlo le devuelve el GPS a su dueño "
			+ tr("(así se cobra un rescate)."), UIStyle.COL_TEXT_DIM, 13))
	for c in llevo:
		var f2 := HBoxContainer.new()
		f2.add_theme_constant_override("separation", 8)
		var izq2 := VBoxContainer.new()
		izq2.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		f2.add_child(izq2)
		var id2 := str(c.get("id", ""))
		izq2.add_child(_etiqueta(tr("📦 %s de %s · %s") % [id2, str(c.get("dueño", "")),
			"abierto" if bool(c.get("abierto", false)) else "cerrado con clave"], NARANJA, 15))
		if bool(c.get("abierto", false)):
			izq2.add_child(_etiqueta(mineral_txt(c.get("mineral", {})) + tr(" · %d caja(s)") % (c.get("cajas", []) as Array).size(),
				UIStyle.COL_TEXT_DIM, 13))
			f2.add_child(_boton("Sacar", func(): botin(PREFIJO + id2)))
		else:
			var clave := LineEdit.new()
			clave.placeholder_text = "Clave"
			clave.custom_minimum_size = Vector2(110, 0)
			f2.add_child(clave)
			f2.add_child(_boton("Abrir", func(): NetworkManager.send_json({"type": "c_container_clave", "id": id2, "clave": clave.text})))
		f2.add_child(_boton("Soltar", func(): NetworkManager.send_json({"type": "c_drop_container", "id": id2})))
		_col_conts.add_child(f2)


func _distancia_a(c: Dictionary) -> String:
	if main == null or str(c.get("sistema", "")) != NetworkManager.current_system_id or not is_instance_valid(main.get("local_ship_node")):
		return ""
	var p := Vector3(float(c.get("x", 0)), float(c.get("y", 0)), float(c.get("z", 0)))
	var d: float = (main.local_ship_node as Node3D).global_position.distance_to(p)
	return tr(" · a %s") % ((tr("%.1f km") % (d / 1000.0)) if d >= 1000.0 else (tr("%d m") % int(d)))


## Un contenedor ajeno y cerrado, visto de cerca.
func _pinta_ajeno(id: String, dueño: String) -> void:
	_ventana_titulo.text = tr("📦 Contenedor de ") + dueño
	_limpia(_ventana_cuerpo)
	_ventana_cuerpo.add_child(_etiqueta(tr("Cerrado con una clave que solo conoce ") + dueño + tr(". Te lo puedes llevar entero, ")
		+ tr("sin abrirlo: no cuenta para tu bodega, pero su dueño no sabrá dónde está hasta que lo sueltes."), UIStyle.COL_TEXT, 14))
	_ventana_cuerpo.add_child(_etiqueta("⚠ En alta seguridad (0,8 o más) llevarse carga ajena es delito: la guardia te marca. "
		+ tr("Y con carga ajena a bordo la aduana de las ciudades no te atiende (salvo en los sistemas sin ley)."), UIStyle.COL_AMBER, 13))
	_ventana_cuerpo.add_child(_boton("Llevármelo (cerrado)", func(): NetworkManager.send_json({"type": "c_loot_container", "id": id})))
	var f := HBoxContainer.new()
	var clave := LineEdit.new()
	clave.placeholder_text = "Si sabes la clave: 1234-AB"
	clave.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	f.add_child(clave)
	f.add_child(_boton("Abrir con la clave", func(): NetworkManager.send_json({"type": "c_container_clave", "id": id, "clave": clave.text})))
	_ventana_cuerpo.add_child(f)


## Lo que hay dentro de uno que puedes abrir: eliges que pasa a la bodega.
func _pinta_viendo(libre: int) -> void:
	var c := viendo
	var id := str(c.get("id", ""))
	_ventana_titulo.text = "📦 " + (tr("Tu contenedor ") + id if bool(c.get("mio", false)) else tr("Contenedor de ") + str(c.get("dueño", "")))
	_limpia(_ventana_cuerpo)
	_cantidades = {}
	_cajas_sel = {}
	if not bool(c.get("abierto", false)):
		_pinta_ajeno(id, str(c.get("dueño", "")))
		return
	_ventana_cuerpo.add_child(_etiqueta("Te caben %d u de mineral más en la bodega. Elige qué te llevas: lo que dejes sigue flotando "
		% libre + tr("(le quedan %s).") % tiempo(float(c.get("restanteMs", 0))), UIStyle.COL_TEXT_DIM, 13))
	var mineral: Dictionary = c.get("mineral", {})
	for k in mineral.keys():
		var f := HBoxContainer.new()
		f.add_child(_etiqueta(tr("%s (%d u)") % [str(k), int(mineral[k])], UIStyle.COL_TEXT, 14))
		var sb := SpinBox.new()
		sb.min_value = 0
		sb.max_value = int(mineral[k])
		sb.value = mini(int(mineral[k]), libre)
		sb.custom_minimum_size = Vector2(110, 0)
		f.add_child(sb)
		_cantidades[str(k)] = sb
		_ventana_cuerpo.add_child(f)
	for k2 in c.get("cajas", []):
		var chk := CheckBox.new()
		var cid := str(k2.get("id", ""))
		chk.text = tr("%s [%s] · %s · %d kg") % [str(k2.get("nombre", "")), cid, str(k2.get("talla", "")), int(k2.get("kg", 0))]
		chk.focus_mode = Control.FOCUS_NONE
		chk.toggled.connect(func(si: bool):
			if si:
				_cajas_sel[cid] = true
			else:
				_cajas_sel.erase(cid))
		_ventana_cuerpo.add_child(chk)
	if mineral.is_empty() and (c.get("cajas", []) as Array).is_empty():
		_ventana_cuerpo.add_child(_etiqueta("Vacío.", UIStyle.COL_TEXT_DIM))
		return
	_ventana_cuerpo.add_child(_boton("Pasar a la bodega", saca))


func saca() -> void:
	var pedido := {}
	for k in _cantidades.keys():
		var n := int((_cantidades[k] as SpinBox).value)
		if n > 0:
			pedido[k] = n
	NetworkManager.send_json({"type": "c_loot_container", "id": viendo_id, "mineral": pedido, "cajas": _cajas_sel.keys()})


func _pinta_escoltas() -> void:
	_limpia(_col_escoltas)
	var valor := int(escoltas.get("valorCarga", 0))
	_col_escoltas.add_child(_etiqueta("PEDIR ESCOLTA", UIStyle.COL_CYAN, 15))
	_col_escoltas.add_child(_etiqueta("Tu carga vale ahora %s. El pago queda en garantía: tu escolta cobra la parte de la carga que llegue "
		% creditos(valor) + tr("(toda, todo; la mitad, la mitad) si está a tu lado al llegar. Si te derriban, no cobra."), UIStyle.COL_TEXT_DIM, 13))
	var f := HBoxContainer.new()
	f.add_theme_constant_override("separation", 8)
	var op := OptionButton.new()
	op.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	op.focus_mode = Control.FOCUS_NONE
	var destinos: Array = escoltas.get("destinos", [])
	for i in destinos.size():
		var dd: Dictionary = destinos[i]
		op.add_item(tr("%s · %s") % [str(dd.get("sistemaNombre", "")), str(dd.get("nombre", ""))])
		if str(dd.get("id", "")) == _destino:
			op.selected = i
	op.item_selected.connect(func(i: int): _destino = str(destinos[i].get("id", "")))
	f.add_child(op)
	var sb := SpinBox.new()
	sb.min_value = int(escoltas.get("pagoMin", 200))
	sb.max_value = 1000000
	sb.step = 50
	sb.value = maxi(_pago, int(sb.min_value))
	sb.suffix = "cr"
	sb.custom_minimum_size = Vector2(130, 0)
	sb.value_changed.connect(func(v: float): _pago = int(v))
	f.add_child(sb)
	f.add_child(_boton("Publicar", func(): NetworkManager.send_json({"type": "c_escolta_publica", "destino": _destino, "pago": _pago})))
	_col_escoltas.add_child(f)

	_col_escoltas.add_child(HSeparator.new())
	_col_escoltas.add_child(_etiqueta("BUSCAN ESCOLTA", UIStyle.COL_CYAN, 15))
	var pubs: Array = escoltas.get("publicadas", [])
	if pubs.is_empty():
		_col_escoltas.add_child(_etiqueta("Nadie busca escolta ahora mismo.", UIStyle.COL_TEXT_DIM, 13))
	for e in pubs:
		var h := HBoxContainer.new()
		var t := _etiqueta(tr("🛡️ %s · %s → %s · carga %s") % [str(e.get("mercante", "")), str(e.get("sistemaNombre", e.get("sistema", ""))),
			str(e.get("destinoNombre", "")), creditos(float(e.get("valorCarga", 0)))], UIStyle.COL_TEXT, 14)
		h.add_child(t)
		h.add_child(_etiqueta(creditos(float(e.get("pago", 0))), UIStyle.COL_GREEN, 16))
		var eid := str(e.get("id", ""))
		var b := _boton("Es tuya" if bool(e.get("mio", false)) else "Aceptar",
			func(): NetworkManager.send_json({"type": "c_escolta_acepta", "id": eid}))
		b.disabled = bool(e.get("mio", false))
		b.tooltip_text = "Tienes que estar cerca del mercante (mismo sistema, a menos de 5 km)."
		h.add_child(b)
		_col_escoltas.add_child(h)

	_col_escoltas.add_child(HSeparator.new())
	_col_escoltas.add_child(_etiqueta("LAS TUYAS", UIStyle.COL_CYAN, 15))
	var mias: Array = escoltas.get("mias", [])
	if mias.is_empty():
		_col_escoltas.add_child(_etiqueta("Ninguna.", UIStyle.COL_TEXT_DIM, 13))
	for e in mias:
		var h2 := HBoxContainer.new()
		var est := str(e.get("estado", ""))
		var papel := tr("Escoltas a ") + str(e.get("mercante", "")) if bool(e.get("escolto", false)) else \
			(tr("Te escolta ") + str(e.get("escolta", "")) if str(e.get("escolta", "")) != "" else "Buscas escolta")
		var txt := tr("%s → %s · %s · %s") % [papel, str(e.get("destinoNombre", "")), creditos(float(e.get("pago", 0))),
			{"publicada": "publicada", "en_curso": "en marcha", "cumplida": tr("cumplida (%s)") % creditos(float(e.get("pagado", 0))),
				"fallida": "fallida", "retirada": "retirada", "caducada": "caducada"}.get(est, est)]
		h2.add_child(_etiqueta(txt, VERDE if est == "en_curso" else UIStyle.COL_TEXT_DIM, 14))
		if est == "publicada" or est == "en_curso":
			var eid2 := str(e.get("id", ""))
			var nombre_b := "Retirar"
			if est == "en_curso":
				nombre_b = "Abandonar" if bool(e.get("escolto", false)) else "Cancelar (cobra el 30 %)"
			h2.add_child(_boton(nombre_b, func(): NetworkManager.send_json({"type": "c_escolta_retira", "id": eid2})))
		_col_escoltas.add_child(h2)
