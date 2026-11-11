class_name Gamepad
extends Node
## GAMEPAD: sticks, gatillos y botones, ya limpios (zona muerta, curva, sin
## foco = nada). Todo es ESTATICO (Gamepad.stick_izq()...): asi se resuelve al
## compilar aunque un banco precargue el script antes de que existan los
## autoloads. El nodo (autoload «GamepadNodo») solo vigila los botones cada
## fotograma: correr con L3, el salto, y la fase 2.
##
## Fase 1: lo que se mueve. Los controladores SUMAN esto a las teclas:
## teclado y gamepad van a la vez, sin modos.
## Fase 2: los botones de accion suelta se convierten en la TECLA que ya usa
## el juego (Input.parse_input_event), segun donde este el jugador. Cada
## controlador dice cada fotograma que manda (Gamepad.marca): "nave" a los
## mandos, "pie" andando, "speeder" montado. Una pulsacion larga es una tecla
## mantenida (estibar con Y, amarrar con R...).
##
## Esquema (nombres de Xbox; en PlayStation A=✕, B=○, X=□, Y=△, Back=Share/Select, Start=Options):
##   Siempre:  Start = Esc · Back+Start = ayuda (F12) · Back+↑ = mapa (F4) · Back+↓ = mochila (I)
##             Back+R3 = soltar/capturar el raton (Tab)
##   Nave:     stick izq = cabeceo y guiñada · stick der = lateral y vertical · RT/LT = adelante/atras
##             LB/RB = alabeo · A = impulso · X = freno (mantener)
##             Y = levantarse (H) · B = despegar/posarse (L) · ↑/↓ = limitador · ← = modo de vuelo (B)
##             → = crucero (N) · L3 = nivelar (J) · R3 = camara (C)
##             Back+A = desacoplado (V) · Back+X = G-safe (G) · Back+Y = asistido (Y)
##             Back+B = palanca de salto (K) · Back+LB = seguro de armas (F5) · Back+RB = visor (U)
##             Back+← = fijar enemigo (F3) · Back+→ = escaner (R)
##   A pie:    stick izq = andar · stick der = mirar · A = saltar · B = agacharse (mantener)
##             L3 = correr (hasta soltar el stick) · RT = disparar · LT = apuntar
##             X = usar (E) · Y = a los mandos / embarcar (H) · RB = recargar (R) · LB = botiquin (Q)
##             ←/→ = cambiar de arma · ↑ = bajar/subir en el hangar (F) · → con Back = linterna (L)
##             R3 = 1ª/3ª persona (P) · Back+X = escaner de circuitos (F8) · Back+Y = probador (O)
##             Back+A = vivienda (V) · Back+B = carreras (B) · Back+LB = speeder / obra (J)
##   Speeder:  stick izq = manillar · stick der = mirar · RT/LT = gas/atras · A = turbo · X = freno
##             Y = bajarse (E) · B = camara (C) · RB = escaner (R) · LB = escala del radar (Z)
##             ↑ = pantalla de radar (V) · Back+B = carreras (B)
##   Con un panel abierto (fase 3): cruceta o stick izq = moverse por los botones (ui_up...),
##             A = pulsar (ui_accept), B = cerrar (Esc), LB/RB = pestaña anterior/siguiente,
##             stick der = desplazar la lista. El boton elegido lleva un marco cian, solo
##             mientras se usa el gamepad (con el raton no se ve nada distinto).
##             X = clic derecho (opciones) sobre el boton elegido o el puntero.
##             CURSOR VIRTUAL, para lo que solo va con raton (estrellas del mapa, arrastrar):
##             se enciende solo si el panel no tiene botones, y con R3 en cualquiera. El stick
##             izq mueve el puntero, A = clic (mantener = arrastrar), X = clic derecho.
##
## Los numeros salen de los ajustes (server/ajustes/gamepad.js).

const ZONA_MUERTA := 0.15
const CURVA := 1.5
const MIRAR_VEL := 3.0          # rad/s con el stick a tope
const MIRAR_CURVA := 2.0
const GATILLO_ZONA := 0.08

# Lo que hace cada boton en cada sitio: una tecla (Key) o el raton ("rueda_arriba", "rueda_abajo").
const NAVE := {
	JOY_BUTTON_Y: KEY_H, JOY_BUTTON_B: KEY_L,
	JOY_BUTTON_DPAD_UP: KEY_EQUAL, JOY_BUTTON_DPAD_DOWN: KEY_MINUS,
	JOY_BUTTON_DPAD_LEFT: KEY_B, JOY_BUTTON_DPAD_RIGHT: KEY_N,
	JOY_BUTTON_LEFT_STICK: KEY_J, JOY_BUTTON_RIGHT_STICK: KEY_C,
}
const NAVE_BACK := {
	JOY_BUTTON_A: KEY_V, JOY_BUTTON_X: KEY_G, JOY_BUTTON_Y: KEY_Y, JOY_BUTTON_B: KEY_K,
	JOY_BUTTON_LEFT_SHOULDER: KEY_F5, JOY_BUTTON_RIGHT_SHOULDER: KEY_U,
	JOY_BUTTON_DPAD_LEFT: KEY_F3, JOY_BUTTON_DPAD_RIGHT: KEY_R,
}
const PIE := {
	JOY_BUTTON_X: KEY_E, JOY_BUTTON_Y: KEY_H,
	JOY_BUTTON_RIGHT_SHOULDER: KEY_R, JOY_BUTTON_LEFT_SHOULDER: KEY_Q,
	JOY_BUTTON_DPAD_LEFT: "rueda_arriba", JOY_BUTTON_DPAD_RIGHT: "rueda_abajo",
	JOY_BUTTON_DPAD_UP: KEY_F, JOY_BUTTON_RIGHT_STICK: KEY_P,
}
const PIE_BACK := {
	JOY_BUTTON_X: KEY_F8, JOY_BUTTON_Y: KEY_O, JOY_BUTTON_A: KEY_V, JOY_BUTTON_B: KEY_B,
	JOY_BUTTON_LEFT_SHOULDER: KEY_J, JOY_BUTTON_DPAD_RIGHT: KEY_L,
}
const SPEEDER := {
	JOY_BUTTON_Y: KEY_E, JOY_BUTTON_B: KEY_C,
	JOY_BUTTON_RIGHT_SHOULDER: KEY_R, JOY_BUTTON_LEFT_SHOULDER: KEY_Z,
	JOY_BUTTON_DPAD_UP: KEY_V,
}
const SPEEDER_BACK := {
	JOY_BUTTON_B: KEY_B,
}
const SIEMPRE := {
	JOY_BUTTON_START: KEY_ESCAPE,
}
const SIEMPRE_BACK := {
	JOY_BUTTON_START: KEY_F12, JOY_BUTTON_DPAD_UP: KEY_F4, JOY_BUTTON_DPAD_DOWN: KEY_I,
	JOY_BUTTON_RIGHT_STICK: KEY_TAB,
}
const PANEL := {
	JOY_BUTTON_B: "atras", JOY_BUTTON_START: KEY_ESCAPE,
	JOY_BUTTON_LEFT_SHOULDER: "pestana_ant", JOY_BUTTON_RIGHT_SHOULDER: "pestana_sig",
	JOY_BUTTON_X: "clic_der", JOY_BUTTON_RIGHT_STICK: "cursor",
}
# Con el cursor virtual (paneles de raton: el mapa, arrastrar en la mochila...): A es el clic.
const PANEL_CURSOR := {
	JOY_BUTTON_A: "clic_izq",
}
const CURSOR_VEL := 1100.0          # px/s con el stick a tope (en pixeles de la ventana)
# Los que se vigilan para la fase 2 (Back es el modificador: solo, no hace nada).
const VIGILADOS := [JOY_BUTTON_A, JOY_BUTTON_B, JOY_BUTTON_X, JOY_BUTTON_Y,
	JOY_BUTTON_LEFT_SHOULDER, JOY_BUTTON_RIGHT_SHOULDER, JOY_BUTTON_LEFT_STICK, JOY_BUTTON_RIGHT_STICK,
	JOY_BUTTON_DPAD_UP, JOY_BUTTON_DPAD_DOWN, JOY_BUTTON_DPAD_LEFT, JOY_BUTTON_DPAD_RIGHT, JOY_BUTTON_START]
# Con Back pulsado estos no cuentan como "mantenidos" (Back+A no es tambien impulso).
const CAPADOS_CON_BACK := [JOY_BUTTON_A, JOY_BUTTON_B, JOY_BUTTON_X, JOY_BUTTON_Y,
	JOY_BUTTON_LEFT_SHOULDER, JOY_BUTTON_RIGHT_SHOULDER, JOY_BUTTON_LEFT_STICK, JOY_BUTTON_RIGHT_STICK,
	JOY_BUTTON_DPAD_UP, JOY_BUTTON_DPAD_DOWN, JOY_BUTTON_DPAD_LEFT, JOY_BUTTON_DPAD_RIGHT]

static var _corre := false              # L3 pulsado: se corre hasta soltar el stick
static var _salto := 0.0                # A recien pulsada: vale unos instantes
static var _antes := {}                 # boton -> estaba pulsado el fotograma anterior
static var _enviado := {}               # boton -> lo que mando al pulsarlo (para soltar lo mismo)
static var _ctx := ""
static var _ctx_t := -1.0

## Costura de los bancos (sin ventana no hay gamepad): con algo dentro, los
## ejes y botones salen de aqui. {"ejes": {JOY_AXIS_*: v}, "botones": [JOY_BUTTON_*]}
static var prueba := {}
## Lo que la fase 2 ha mandado (para los bancos): [[tecla o raton, pulsada], ...]
static var registro: Array = []
## Cursor virtual encendido (ver PANEL_CURSOR). `_cursor_a_mano`: lo puso R3 (no se apaga solo).
static var cursor_virtual := false
static var _cursor_a_mano := false
# Los eventos que manda la fase 2 llevan este dispositivo: asi no cuentan como "teclado".
const DISPOSITIVO_GP := 77


## Se esta usando el gamepad (lo ultimo que se toco): solo entonces se ve el marco del foco y
## el foco salta solo al primer boton de un panel. Tocar el raton o el teclado lo apaga.
static var usando := false

var _capa: CanvasLayer
var _marco: Control
var _panel_antes: Node = null
var _t_mueve_cursor := 0
var _solte_raton := false


func _ready() -> void:
	# A pulsa el boton con el foco (de serie, ui_accept no trae ningun boton del gamepad).
	var a := InputEventJoypadButton.new()
	a.button_index = JOY_BUTTON_A
	a.device = -1
	if InputMap.has_action("ui_accept") and not InputMap.action_has_event("ui_accept", a):
		InputMap.action_add_event("ui_accept", a)
	_capa = CanvasLayer.new()
	_capa.layer = 126
	add_child(_capa)
	_marco = Control.new()
	_marco.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_marco.set_anchors_preset(Control.PRESET_FULL_RECT)
	_marco.draw.connect(_dibuja_marco)
	_capa.add_child(_marco)
	get_viewport().gui_focus_changed.connect(_al_foco)


func _input(ev: InputEvent) -> void:
	if ev is InputEventJoypadButton and ev.pressed:
		usando = true
	elif ev is InputEventJoypadMotion and absf(ev.axis_value) > 0.5:
		usando = true
	elif ev is InputEventMouseButton and ev.pressed and ev.device != DISPOSITIVO_GP:
		usando = false
	elif ev is InputEventMouseMotion and (ev as InputEventMouseMotion).relative.length() > 4.0 \
			and Time.get_ticks_msec() - _t_mueve_cursor > 150:
		usando = false
	elif ev is InputEventKey and ev.pressed and ev.device != DISPOSITIVO_GP:
		usando = false


func _process(delta: float) -> void:
	paso(delta)
	_navega(delta)


## Lo de cada fotograma (el nodo lo llama; los bancos, a mano).
static func paso(delta: float) -> void:
	if _crudo(JOY_BUTTON_LEFT_STICK) and not _antes.get(JOY_BUTTON_LEFT_STICK, false) and not _crudo(JOY_BUTTON_BACK):
		_corre = true
	if stick_izq().length() < 0.3:
		_corre = false
	if _crudo(JOY_BUTTON_A) and not _antes.get(JOY_BUTTON_A, false) and not _crudo(JOY_BUTTON_BACK) \
			and not _hay_panel():
		_salto = 0.2
	_salto = maxf(0.0, _salto - delta)
	_botones()


# ------------------------------------------------------------ fase 2

## Lo dice cada controlador cada fotograma: "nave", "pie" o "speeder".
static func marca(c: String) -> void:
	_ctx = c
	_ctx_t = Time.get_ticks_msec() / 1000.0


## Donde esta el jugador ahora ("" si nadie lo ha dicho hace poco: un menu, una animatica...).
static func contexto() -> String:
	return _ctx if Time.get_ticks_msec() / 1000.0 - _ctx_t < 0.3 else ""


static func _arbol() -> SceneTree:
	return Engine.get_main_loop() as SceneTree


static func _escribiendo() -> bool:
	var a := _arbol()
	if a == null or a.root == null:
		return false
	var foco := a.root.gui_get_focus_owner()
	return foco is LineEdit or foco is TextEdit


static func _hay_panel() -> bool:
	return UIStyle.hay_modal(_arbol())


## Lo que manda el boton `b` pulsado ahora (null si nada).
static func accion(b: JoyButton, con_back: bool, ctx: String, panel: bool, escribiendo: bool):
	if escribiendo:
		return KEY_ESCAPE if b == JOY_BUTTON_START else null
	if panel:
		if cursor_virtual and PANEL_CURSOR.has(b):
			return PANEL_CURSOR[b]
		return PANEL.get(b)
	var tablas: Array = []
	if con_back:
		tablas = [{"nave": NAVE_BACK, "pie": PIE_BACK, "speeder": SPEEDER_BACK}.get(ctx, {}), SIEMPRE_BACK]
	else:
		tablas = [{"nave": NAVE, "pie": PIE, "speeder": SPEEDER}.get(ctx, {}), SIEMPRE]
	for t in tablas:
		if (t as Dictionary).has(b):
			return t[b]
	return null


static func _botones() -> void:
	var back := _crudo(JOY_BUTTON_BACK)
	var ctx := contexto()
	for b in VIGILADOS:
		var ahora := _crudo(b)
		var era: bool = _antes.get(b, false)
		_antes[b] = ahora
		if ahora == era:
			continue
		if ahora:
			var que = accion(b, back, ctx, _hay_panel(), _escribiendo())
			if que != null:
				_enviado[b] = que
				_manda(que, true)
		elif _enviado.has(b):
			_manda(_enviado[b], false)
			_enviado.erase(b)


static func _manda(que, pulsada: bool) -> void:
	registro.append([que, pulsada])
	if registro.size() > 64:
		registro.pop_front()
	if que is String and que.begins_with("pestana"):
		if pulsada:
			cambia_pestana(-1 if que == "pestana_ant" else 1)
		return
	if que is String and que == "atras":
		# B: primero el menu emergente que haya (las opciones de un objeto); si no, Esc.
		var pop := menu_emergente()
		if pop != null:
			if pulsada:
				pop.hide()
			return
		que = KEY_ESCAPE
	if que is String and que == "cursor":
		if pulsada:
			cursor_virtual = not cursor_virtual
			_cursor_a_mano = true
		return
	if que is String and (que == "clic_izq" or que == "clic_der"):
		_clic(MOUSE_BUTTON_LEFT if que == "clic_izq" else MOUSE_BUTTON_RIGHT, pulsada)
		return
	if que is String:
		# La rueda: solo el golpe al pulsar.
		if not pulsada:
			return
		var a := _arbol()
		var ev := InputEventMouseButton.new()
		ev.button_index = MOUSE_BUTTON_WHEEL_UP if que == "rueda_arriba" else MOUSE_BUTTON_WHEEL_DOWN
		ev.pressed = true
		ev.device = DISPOSITIVO_GP
		if a and a.root:
			ev.position = a.root.get_visible_rect().size * 0.5
			ev.global_position = ev.position
		Input.parse_input_event(ev)
		var suelta := ev.duplicate() as InputEventMouseButton
		suelta.pressed = false
		Input.parse_input_event(suelta)
		return
	var k := InputEventKey.new()
	k.keycode = que
	k.physical_keycode = que
	k.pressed = pulsada
	k.device = DISPOSITIVO_GP
	Input.parse_input_event(k)


# ------------------------------------------------------------ fase 3: paneles

## El menu emergente visible (las opciones de un objeto de la mochila...), o null.
static func menu_emergente() -> PopupMenu:
	var a := _arbol()
	if a == null or a.root == null:
		return null
	for c in a.root.find_children("*", "PopupMenu", true, false):
		if (c as PopupMenu).visible:
			return c
	return null

## Un clic de raton: donde esta el puntero con el cursor virtual, o en el centro del boton
## elegido si no (X = opciones del objeto de la mochila).
static func _clic(boton_raton: MouseButton, pulsada: bool) -> void:
	var a := _arbol()
	if a == null or a.root == null:
		return
	var pos := a.root.get_mouse_position()
	if not cursor_virtual:
		var foco := a.root.gui_get_focus_owner()
		if foco == null:
			return
		var xf := foco.get_global_transform_with_canvas()
		pos = xf * (foco.size * 0.5)
		# El puntero de verdad tambien: los menus de opciones salen donde esta el puntero.
		if pulsada:
			a.root.warp_mouse(pos)
	# Lo de arriba es en pixeles del lienzo (1920x1080); el evento va en los de la ventana.
	pos = a.root.get_final_transform() * pos
	var ev := InputEventMouseButton.new()
	ev.button_index = boton_raton
	ev.pressed = pulsada
	ev.position = pos
	ev.global_position = pos
	ev.device = DISPOSITIVO_GP
	if pulsada:
		ev.button_mask = MOUSE_BUTTON_MASK_LEFT if boton_raton == MOUSE_BUTTON_LEFT else MOUSE_BUTTON_MASK_RIGHT
	Input.parse_input_event(ev)

## El panel de delante: el modal visible de la capa mas alta (el ultimo, si empatan).
static func panel_activo() -> Node:
	var a := _arbol()
	if a == null:
		return null
	var mejor: Node = null
	var capa_mejor := -1000000
	for n in a.get_nodes_in_group(UIStyle.GRUPO_MODAL):
		var visible := false
		if n is CanvasLayer:
			visible = (n as CanvasLayer).visible
		elif n is CanvasItem:
			visible = (n as CanvasItem).is_visible_in_tree()
		if not visible:
			continue
		var c := _capa_de(n)
		if c >= capa_mejor:
			capa_mejor = c
			mejor = n
	return mejor


static func _capa_de(n: Node) -> int:
	var p := n
	while p != null:
		if p is CanvasLayer:
			return (p as CanvasLayer).layer
		p = p.get_parent()
	return 0


## Lo que se puede elegir con la cruceta dentro de `panel`, en orden de lectura.
static func elegibles(panel: Node) -> Array:
	var out: Array = []
	for c in panel.find_children("*", "Control", true, false):
		var ct := c as Control
		if not ct.is_visible_in_tree() or ct.mouse_filter == Control.MOUSE_FILTER_IGNORE:
			continue
		if ct is BaseButton and (ct as BaseButton).disabled:
			continue
		if ct is BaseButton or (ct is Range and not ct is ScrollBar) or ct is ItemList or ct is Tree \
				or ct is TabBar or ct is LineEdit:
			out.append(ct)
	out.sort_custom(func(x, y):
		var rx: Rect2 = x.get_global_rect()
		var ry: Rect2 = y.get_global_rect()
		if absf(rx.position.y - ry.position.y) > 6.0:
			return rx.position.y < ry.position.y
		return rx.position.x < ry.position.x)
	return out


## Para navegar con el gamepad los botones tienen que poder tomar el foco: muchos lo tienen
## quitado (FOCUS_NONE) para que Espacio o Intro no los vuelvan a pulsar. Se les da solo
## mientras se usa el gamepad, y se les devuelve el suyo al cerrar el panel.
static func prepara_foco(panel: Node) -> void:
	for c in elegibles(panel):
		var ct := c as Control
		if ct.focus_mode == Control.FOCUS_NONE:
			ct.set_meta("gp_foco_era", Control.FOCUS_NONE)
			ct.focus_mode = Control.FOCUS_ALL


static func devuelve_foco(panel) -> void:
	if panel == null or not is_instance_valid(panel):
		return
	for c in panel.find_children("*", "Control", true, false):
		if (c as Control).has_meta("gp_foco_era"):
			(c as Control).focus_mode = int((c as Control).get_meta("gp_foco_era"))
			(c as Control).remove_meta("gp_foco_era")


static func _dentro(n: Node, panel: Node) -> bool:
	return n != null and panel != null and is_instance_valid(n) and (n == panel or panel.is_ancestor_of(n))


## LB/RB: la pestaña de al lado (la TabContainer o TabBar del foco, o la primera del panel).
static func cambia_pestana(paso_: int) -> void:
	var panel := panel_activo()
	if panel == null:
		return
	var foco: Node = _arbol().root.gui_get_focus_owner()
	var t: Node = null
	var p := foco
	while p != null and _dentro(p, panel):
		if p is TabContainer or p is TabBar:
			t = p
			break
		p = p.get_parent()
	if t == null:
		for c in panel.find_children("*", "TabContainer", true, false) + panel.find_children("*", "TabBar", true, false):
			if (c as Control).is_visible_in_tree():
				t = c
				break
	if t == null:
		return
	var n: int = t.get_tab_count()
	if n <= 1:
		return
	t.current_tab = posmod(int(t.current_tab) + paso_, n)


func _navega(delta: float) -> void:
	var panel := panel_activo()
	# (un panel que se cierra liberandose deja aqui un objeto muerto)
	if _panel_antes != null and not is_instance_valid(_panel_antes):
		_panel_antes = null
	if panel != _panel_antes:
		devuelve_foco(_panel_antes)
		_panel_antes = panel
		_cursor_a_mano = false
		cursor_virtual = false
		# Si el cursor virtual solto el raton capturado, al cerrar el panel se vuelve a capturar.
		if panel == null:
			if _solte_raton:
				Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
			_solte_raton = false
	var foco := get_viewport().gui_get_focus_owner()
	if panel == null:
		# Sin panel, ningun boton del HUD se queda con el foco: A (saltar) lo pulsaria, y la
		# cruceta lo moveria a la vez que hace lo suyo.
		if usando and foco is BaseButton:
			foco.release_focus()
		_marco.visible = false
		return
	if usando:
		# Un menu emergente abierto se maneja solo (ui_up/ui_down/ui_accept): se le da el foco
		# con la primera opcion marcada, y el panel de debajo se deja quieto.
		var pop := menu_emergente()
		if pop != null:
			if not pop.has_focus():
				pop.grab_focus()
			if pop.get_focused_item() < 0 and pop.item_count > 0:
				pop.set_focused_item(0)
			_marco.visible = false
			return
		prepara_foco(panel)
		var lista := elegibles(panel)
		# Sin nada que elegir (el mapa: solo estrellas), el cursor virtual se enciende solo.
		if not _cursor_a_mano:
			cursor_virtual = lista.is_empty()
		if cursor_virtual:
			if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and DisplayServer.get_name() != "headless":
				Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
				_solte_raton = true
			if foco is BaseButton:
				foco.release_focus()
			foco = null
			var v := _stick(JOY_AXIS_LEFT_X, JOY_AXIS_LEFT_Y, Ajustes.f("gamepad_zona_muerta", ZONA_MUERTA), 1.6)
			if v.length() > 0.0:
				var w := get_window()
				var m := w.get_mouse_position() + v * CURSOR_VEL * delta
				m = m.clamp(Vector2.ZERO, w.get_visible_rect().size - Vector2.ONE)
				_t_mueve_cursor = Time.get_ticks_msec()
				w.warp_mouse(m)
				# (sin ventana, warp no hace nada: el movimiento se manda a mano)
				var mv := InputEventMouseMotion.new()
				var mw := w.get_final_transform() * m
				mv.position = mw
				mv.global_position = mw
				mv.relative = v * CURSOR_VEL * delta
				mv.button_mask = Input.get_mouse_button_mask()
				mv.device = DISPOSITIVO_GP
				Input.parse_input_event(mv)
		elif not _dentro(foco, panel) or not (foco as Control).is_visible_in_tree():
			if not lista.is_empty():
				(lista[0] as Control).grab_focus()
				foco = lista[0]
		# El stick derecho desplaza la lista del foco (o la primera del panel).
		var d := _stick(JOY_AXIS_RIGHT_X, JOY_AXIS_RIGHT_Y, Ajustes.f("gamepad_zona_muerta", ZONA_MUERTA), 1.5)
		if d.length() > 0.0:
			var sc := _scroll_de(foco, panel)
			if sc:
				sc.scroll_vertical += int(d.y * 1400.0 * delta)
				sc.scroll_horizontal += int(d.x * 1400.0 * delta)
	_marco.visible = usando and foco is Control and _dentro(foco, panel)
	_marco.queue_redraw()


static func _scroll_de(foco: Node, panel: Node) -> ScrollContainer:
	var p := foco
	while p != null and _dentro(p, panel):
		if p is ScrollContainer:
			return p
		p = p.get_parent()
	for c in panel.find_children("*", "ScrollContainer", true, false):
		if (c as Control).is_visible_in_tree():
			return c
	return null


# Al cambiar el foco con la cruceta, la lista que lo contiene lo sigue.
func _al_foco(c: Control) -> void:
	if not usando or c == null:
		return
	var p := c.get_parent()
	while p != null:
		if p is ScrollContainer:
			(p as ScrollContainer).ensure_control_visible(c)
			break
		p = p.get_parent()


func _dibuja_marco() -> void:
	var foco := get_viewport().gui_get_focus_owner()
	if foco == null or not foco.is_visible_in_tree():
		return
	# El rect global esta en el lienzo de la capa del boton; el marco, en la suya (126): se
	# pasa por la pantalla para que case aunque una capa este escalada o movida.
	var xf := foco.get_global_transform_with_canvas()
	var r := Rect2(xf.origin, foco.size * xf.get_scale()).grow(3.0)
	var caja := StyleBoxFlat.new()
	caja.draw_center = false
	caja.border_color = Color(0.35, 0.95, 1.0, 0.95)
	caja.set_border_width_all(3)
	caja.set_corner_radius_all(6)
	caja.shadow_color = Color(0.2, 0.9, 1.0, 0.35)
	caja.shadow_size = 6
	_marco.draw_style_box(caja, r)


# ------------------------------------------------------------ fase 1

## Se pulso A para saltar: da true UNA vez (se gasta). La pulsacion vale
## 0,2 s: la fisica puede no pasar en el mismo fotograma, y si llega tarde
## (en el aire) no se guarda para el siguiente aterrizaje.
static func toma_salto() -> bool:
	if _salto <= 0.0:
		return false
	_salto = 0.0
	return true


## La tecla `k` la tiene pulsada ahora el gamepad (fase 2: un boton mantenido)?
static func mantiene(k) -> bool:
	return k in _enviado.values()


## Hay un gamepad conectado.
static func conectado() -> bool:
	return not prueba.is_empty() or not Input.get_connected_joypads().is_empty()


## El gamepad que se usa: el primero conectado (-1 si no hay ninguno).
static func _disp() -> int:
	if not prueba.is_empty():
		return 0
	var lista := Input.get_connected_joypads()
	return -1 if lista.is_empty() else int(lista[0])


## Sin foco la ventana no es del jugador (Godot sigue leyendo el gamepad
## con el juego detras: la nave giraria sola).
static func _con_foco() -> bool:
	if DisplayServer.get_name() == "headless" or not prueba.is_empty():
		return true
	var a := _arbol()
	return a != null and a.root != null and a.root.has_focus()


static func _stick(eje_x: JoyAxis, eje_y: JoyAxis, zona: float, curva: float) -> Vector2:
	var d := _disp()
	if d < 0 or not _con_foco():
		return Vector2.ZERO
	var v := Vector2(_eje(d, eje_x), _eje(d, eje_y))
	var l := v.length()
	# Zona muerta radial: en diagonal no se pierde nada (la de cuadrado
	# deja escalones al pasar de un eje a los dos).
	if l <= zona:
		return Vector2.ZERO
	var k := pow(clampf((l - zona) / (1.0 - zona), 0.0, 1.0), curva)
	return v / l * k


## Del circulo al cuadrado: en diagonal a tope da 1 en los dos ejes (el
## stick fisico es redondo y se quedaba en 0,71 de cada uno). Para la nave,
## igual que el puntero X4 (FlightControls._ejes_x4).
static func cuadrado(v: Vector2) -> Vector2:
	var m := maxf(absf(v.x), absf(v.y))
	if m < 0.0001:
		return Vector2.ZERO
	return (v * (v.length() / m)).clampf(-1.0, 1.0)


## Stick izquierdo, de -1 a 1 (y hacia abajo = +1, como en Godot).
static func stick_izq() -> Vector2:
	if _hay_panel():
		return Vector2.ZERO
	return _stick(JOY_AXIS_LEFT_X, JOY_AXIS_LEFT_Y,
			Ajustes.f("gamepad_zona_muerta", ZONA_MUERTA), Ajustes.f("gamepad_curva", CURVA))


## Stick derecho, de -1 a 1.
static func stick_der() -> Vector2:
	if _hay_panel():
		return Vector2.ZERO
	return _stick(JOY_AXIS_RIGHT_X, JOY_AXIS_RIGHT_Y,
			Ajustes.f("gamepad_zona_muerta", ZONA_MUERTA), Ajustes.f("gamepad_curva", CURVA))


static func _gatillo(eje: JoyAxis) -> float:
	var d := _disp()
	if d < 0 or not _con_foco():
		return 0.0
	var v := _eje(d, eje)
	var zona := Ajustes.f("gamepad_gatillo_zona", GATILLO_ZONA)
	return 0.0 if v <= zona else clampf((v - zona) / (1.0 - zona), 0.0, 1.0)


## Gatillo izquierdo (LT / L2), de 0 a 1.
static func gatillo_izq() -> float:
	return _gatillo(JOY_AXIS_TRIGGER_LEFT)


## Gatillo derecho (RT / R2), de 0 a 1.
static func gatillo_der() -> float:
	return _gatillo(JOY_AXIS_TRIGGER_RIGHT)


## RT menos LT: de -1 a 1 (acelerar / frenar o atras).
static func gatillos() -> float:
	if _hay_panel():
		return 0.0
	return gatillo_der() - gatillo_izq()


## A pie: disparar (RT) y apuntar (LT), como si fueran los botones del raton.
## Con un panel o un campo de texto delante, no.
static func dispara() -> bool:
	return gatillo_der() > 0.5 and not _hay_panel() and not _escribiendo()


static func apunta() -> bool:
	return gatillo_izq() > 0.5 and not _hay_panel() and not _escribiendo()


static func _eje(d: int, eje: JoyAxis) -> float:
	if not prueba.is_empty():
		return float(prueba.get("ejes", {}).get(eje, 0.0))
	return Input.get_joy_axis(d, eje)


static func _crudo(b: JoyButton) -> bool:
	if not prueba.is_empty():
		return b in prueba.get("botones", [])
	var d := _disp()
	return d >= 0 and _con_foco() and Input.is_joy_button_pressed(d, b)


## Un boton MANTENIDO (impulso, freno, agacharse...). Con Back pulsado no
## cuenta: Back+A es desacoplado, no tambien impulso.
static func boton(b: JoyButton) -> bool:
	if b in CAPADOS_CON_BACK and _crudo(JOY_BUTTON_BACK):
		return false
	# Con un panel abierto los botones son del panel, no del piloto.
	if _hay_panel():
		return false
	return _crudo(b)


## Correr a pie: L3 lo enciende y dura hasta soltar el stick.
static func corre() -> bool:
	return _corre


## Giro de la mirada para este fotograma, en radianes (x = a la derecha,
## y = hacia abajo, como el raton). Con «invertir» el eje vertical va al reves.
static func mirar(delta: float) -> Vector2:
	if _hay_panel():
		return Vector2.ZERO
	var v := _stick(JOY_AXIS_RIGHT_X, JOY_AXIS_RIGHT_Y,
			Ajustes.f("gamepad_zona_muerta", ZONA_MUERTA), Ajustes.f("gamepad_mirar_curva", MIRAR_CURVA))
	if Ajustes.i("gamepad_mirar_invertir", 0) != 0:
		v.y = -v.y
	return v * Ajustes.f("gamepad_mirar_vel", MIRAR_VEL) * delta
