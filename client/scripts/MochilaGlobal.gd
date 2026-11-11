extends CanvasLayer

# ============================================================
#  LA MOCHILA, EN CUALQUIER SITIO
#
#  [I] abre la mochila del piloto (InventarioPanel) donde sea: volando,
#  en la cabina, a pie en un planeta, dentro de la nave o en la ciudad.
#  Dentro de una estacion o base la abre EstacionSesion (que ademas
#  para al piloto y guarda el arma), asi que alli se le pasa la tecla.
#
#  Al abrirla suelta el raton (sin el, ni se arrastra ni hay clic derecho)
#  y al cerrarla lo devuelve como estaba. En vuelo lo suelta por
#  FlightControls, para que el clic en la mochila no dispare los canones.
#
#  abre_bolsa(id): [E] sobre la bolsa de un caido la abre aqui, al lado de
#  la mochila (BolsaPanel), para pasar cosas de una a otra.
# ============================================================

const PANEL := preload("res://scripts/InventarioPanel.gd")
const BOLSA := preload("res://scripts/BolsaPanel.gd")

var main: Node = null
var panel: Control = null
var bolsa: Control = null
var _offset_panel := 0.0
# Quien tenia el raton capturado al abrir: "vuelo", "pie" o "".
var _devolver := ""


func setup(p_main: Node) -> void:
	main = p_main


func _ready() -> void:
	name = "MochilaGlobal"
	add_to_group("mochila_global")
	layer = 12
	panel = PANEL.new()
	UIStyle.modal(panel)
	panel.tecla_cerrar = "[I]"
	panel.visible = false
	add_child(panel)
	_offset_panel = panel.offset_left
	bolsa = BOLSA.new()
	bolsa.visible = false
	bolsa.cerrar_pedido.connect(cierra)
	add_child(bolsa)
	NetworkManager.bolsa_abierta.connect(_al_bolsa)


func _unhandled_input(ev: InputEvent) -> void:
	if not (ev is InputEventKey and ev.pressed and not ev.echo):
		return
	if ev.keycode == KEY_I and bolsa.visible:
		cierra()
		get_viewport().set_input_as_handled()
	elif ev.keycode == KEY_I and not ev.shift_pressed and not ev.ctrl_pressed and not ev.alt_pressed:
		var est = main.get("estacion_sesion") if main else null
		if est != null and is_instance_valid(est) and est.has_method("alterna_mochila"):
			if panel.visible:
				cierra()
			est.alterna_mochila()
		else:
			alterna()
		get_viewport().set_input_as_handled()
	elif ev.keycode == KEY_ESCAPE and panel.visible:
		cierra()
		get_viewport().set_input_as_handled()


func alterna() -> void:
	if panel.visible:
		cierra()
	else:
		abre()


func abre() -> void:
	# Vender solo tiene sentido posado en una ciudad (el servidor lo
	# comprueba igual: vendeDeInventario).
	var mercado = main.get("city_market") if main else null
	panel.puede_vender = mercado != null and is_instance_valid(mercado) and mercado.is_visible_in_tree()
	panel.visible = true
	UIStyle.aparece(panel)
	NetworkManager.pide_inventario()
	panel.refresca()
	_suelta_raton()


func cierra() -> void:
	if bolsa.visible:
		_cierra_bolsa()
	if not panel.visible:
		return
	panel.visible = false
	_devuelve_raton()


## [E] sobre una bolsa del suelo: abrirla al lado de la mochila (o, si ya
## estaba abierta, cerrarla).
func abre_bolsa(id: String) -> void:
	if bolsa.visible and bolsa.bolsa_id == id:
		cierra()
		return
	if not panel.visible:
		abre()
	panel.bolsa_id = id
	# La bolsa a la izquierda del centro y la mochila a la derecha.
	panel.offset_left = 8
	bolsa.offset_left = -bolsa.custom_minimum_size.x - 8
	bolsa.offset_right = -8
	bolsa.visible = true
	bolsa.abre(id)
	panel.refresca()


func bolsa_abierta() -> bool:
	return bolsa.visible


func _al_bolsa(d: Dictionary) -> void:
	if not bolsa.visible or str(d.get("bolsaId", "")) != bolsa.bolsa_id:
		return
	# Vaciada, ya no esta o te has ido lejos: se cierra la bolsa y la mochila
	# se queda abierta con el aviso.
	var razon := str(d.get("razon", ""))
	var se_fue := not bool(d.get("ok", true)) and razon in ["Esa bolsa ya no está.", "Demasiado lejos.", "Aquí no hay nada que recoger."]
	if se_fue or (bool(d.get("ok", true)) and (d.get("cosas", []) as Array).is_empty()):
		_cierra_bolsa()
		panel._info.text = razon if se_fue else "Te lo has llevado todo."


func _cierra_bolsa() -> void:
	bolsa.visible = false
	bolsa.bolsa_id = ""
	panel.bolsa_id = ""
	panel.offset_left = _offset_panel


func _process(_delta: float) -> void:
	# Si entras en una estacion con la mochila abierta, manda la de alli.
	if panel.visible and not bolsa.visible and main and main.get("estacion_sesion") != null:
		cierra()


func _suelta_raton() -> void:
	_devolver = ""
	if DisplayServer.get_name() == "headless":
		return
	var pie := _pie_activo()
	var fc = main.get("flight_controls") if main else null
	if pie != null and pie.has_method("_capture_mouse") and bool(pie.get("is_mouse_captured")):
		pie._capture_mouse(false)
		_devolver = "pie"
	elif pie != null and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		_devolver = "raton"
	elif fc != null and bool(fc.get("is_enabled")) and bool(fc.get("mouse_captured")):
		fc._set_capture(false)
		_devolver = "vuelo"
	elif Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		_devolver = "raton"


func _devuelve_raton() -> void:
	var quien := _devolver
	_devolver = ""
	match quien:
		"pie":
			var pie := _pie_activo()
			if pie != null and pie.has_method("_capture_mouse"):
				pie._capture_mouse(true)
		"vuelo":
			var fc = main.get("flight_controls") if main else null
			if fc != null and bool(fc.get("is_enabled")):
				fc._set_capture(true)
		"raton":
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


## El piloto a pie que se esta usando ahora (el de PilotoAPie existe
## siempre, pero dormido mientras se vuela).
func _pie_activo() -> Node:
	for p in get_tree().get_nodes_in_group("piloto_a_pie"):
		if p.is_inside_tree() and p.is_processing_unhandled_input():
			return p
	return null
