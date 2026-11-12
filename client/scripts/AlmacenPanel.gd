extends Node

# ALMACEN DE LA CASA
#
# [K], a pie y cerca de tu casa: mover mineral entre la bodega de la nave y el
# almacen de la vivienda. No decide nada: cada boton manda "guarda N" o "saca N"
# y lo que se ve es lo que devuelve el servidor (que es quien comprueba que
# eres el dueño, que estas a pie dentro de tu plataforma y que caben las
# unidades). Por eso el panel se dibuja SIEMPRE desde los datos del servidor
# y no toca cantidades por su cuenta.
#
# Vive mientras dura el desembarco, como DecoModo: lo crea HangarInterior.

const ALCANCE := 34.0
const CAPACIDAD_DEFECTO := 2000
const MINERALES_BASE := ["Feldespato", "Corindón", "Agua Pesada", "Piroxeno",
	"Salmuera", "Cristal Abisal", "Clatrato de Gas"]
const TODO := 1000000000
const MOTIVOS := {
	"no_estas_a_pie": "Tienes que estar a pie",
	"estas_lejos": "Acércate a tu casa",
	"no_es_tuya": "Esa casa no es tuya",
	"no_tienes_casa": "No tienes vivienda",
	"no_tienes": "No llevas de eso en la bodega",
	"no_hay": "No hay de eso en el almacén",
	"almacen_lleno": "El almacén está lleno",
	"bodega_llena": "La bodega de la nave está llena",
	"objeto_desconocido": "Mineral desconocido",
	"cantidad_invalida": "Cantidad no válida",
	"nada_en_mano": "No llevas ninguna caja en brazos",
	"solo_refinado": "Aquí solo se guardan cajas de mineral refinado",
	"casa_llena": "No caben más cajas en casa",
	"manos_ocupadas": "Ya llevas una caja en brazos",
	"no_esta_ahi": "Esa caja ya no está",
}

var fps_pilot: Node3D = null
var planet_node: Node3D = null
var main_manager: Node = null

var visible_panel := false
var esperando := false
var capacidad := Ajustes.i("almacen_capacidad", CAPACIDAD_DEFECTO)

var _capa: CanvasLayer
var _panel: PanelContainer
var _filas: VBoxContainer
var _cuenta: Label
var _aviso: Label
var _aviso_t := 0.0
var _refresco := 0.0
var _espera_t := 0.0
var _firma := ""
# Las cajas de mineral refinado guardadas en casa (s_casa_cajas), y cuantas caben.
var _cajas: Array = []
var _cajas_max := 60
var _filas_cajas: VBoxContainer


func setup(p_pilot: Node3D, p_planet: Node3D, p_main: Node) -> void:
	fps_pilot = p_pilot
	planet_node = p_planet
	main_manager = p_main


func _ready() -> void:
	name = "AlmacenPanel"
	_construye_ui()
	var red := _red()
	if red:
		red.home_result.connect(_al_resultado)
		red.casa_cajas.connect(_al_cambiar_cajas)
		red.cajas_cambiaron.connect(_al_cambiar_mano)


func _red() -> Node:
	return get_node_or_null("/root/NetworkManager")


func _planet_id() -> String:
	if planet_node != null and is_instance_valid(planet_node) and "player_id" in planet_node:
		return str(planet_node.get("player_id"))
	return ""


func casa() -> Dictionary:
	var red := _red()
	return red.mi_casa_en(_planet_id()) if red else {}


func _holder() -> Node3D:
	if planet_node == null or not is_instance_valid(planet_node) or not ("planet_housing" in planet_node):
		return null
	var v = planet_node.get("planet_housing")
	var c := casa()
	if v == null or not is_instance_valid(v) or c.is_empty():
		return null
	return v.nodo_de_casa(str(c["id"]))


# "" si se puede abrir ahora, o el motivo.
func por_que_no() -> String:
	if fps_pilot == null or not is_instance_valid(fps_pilot):
		return "Tienes que estar a pie"
	if casa().is_empty():
		return "No tienes vivienda. Reclama una parcela con [V]"
	var h := _holder()
	if h == null or fps_pilot.global_position.distance_to(h.global_position) > Ajustes.f("almacen_alcance", ALCANCE):
		return "Acércate a tu casa"
	return ""


func _bodega() -> Dictionary:
	if main_manager != null and "local_ship_node" in main_manager:
		var n = main_manager.get("local_ship_node")
		if n != null and is_instance_valid(n) and "cargo_hold" in n:
			return n.get("cargo_hold")
	return {}


func _almacen() -> Dictionary:
	var a = casa().get("almacen", {})
	return a if a is Dictionary else {}


# ------------------------------------------------------------
#  Entrada y apertura
# ------------------------------------------------------------

func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey and event.pressed and not event.echo):
		return
	if event.keycode == KEY_K:
		# A los mandos con rumbo de salto, [K] es la palanca (MotorSalto).
		var motor := get_tree().get_first_node_in_group("motor_salto")
		if motor != null and motor.quiere_tecla():
			return
		# Con el modo de decoracion activo [K] no hace nada: son dos modos de
		# la misma casa y no se pisan.
		var deco := get_parent().get_node_or_null("DecoModo") if get_parent() else null
		if deco != null and str(deco.get("estado")) != "":
			return
		alterna()
	elif event.keycode == KEY_ESCAPE and visible_panel:
		cierra()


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
	_libera_raton(true)
	_firma = ""
	var red := _red()
	if red:
		red.send_casa_cajas_pide()
	_dibuja()


func cierra() -> void:
	visible_panel = false
	_panel.visible = false
	_libera_raton(false)


func _libera_raton(libre: bool) -> void:
	if DisplayServer.get_name() == "headless":
		return
	if fps_pilot != null and is_instance_valid(fps_pilot) and fps_pilot.has_method("_capture_mouse"):
		fps_pilot._capture_mouse(not libre)


# ------------------------------------------------------------
#  Ordenes al servidor
# ------------------------------------------------------------

func guarda(item: String, n: int) -> bool:
	return _manda("store", item, n)


func saca(item: String, n: int) -> bool:
	return _manda("take", item, n)


func _manda(op: String, item: String, n: int) -> bool:
	if esperando:
		return false
	var red := _red()
	if red == null or not bool(red.get("is_connected_to_host")):
		_dice("Sin conexión con el servidor", false)
		return false
	esperando = true
	_espera_t = 4.0
	if op == "store":
		red.send_home_store(item, n)
	else:
		red.send_home_take(item, n)
	return true


# Guardar en casa la caja que se lleva en brazos, o coger una de las guardadas.
func guarda_caja() -> void:
	if esperando:
		return
	esperando = true
	_espera_t = 4.0
	_red().send_caja_a_casa()


func saca_caja(id: String) -> void:
	if esperando:
		return
	esperando = true
	_espera_t = 4.0
	_red().send_caja_de_casa(id)


func _al_cambiar_mano(_c: Dictionary) -> void:
	if visible_panel:
		_dibuja()


func _al_cambiar_cajas(info: Dictionary) -> void:
	esperando = false
	_espera_t = 0.0
	_cajas = info.get("cajas", [])
	_cajas_max = int(info.get("max", _cajas_max))
	var op := str(info.get("op", ""))
	if op != "lista":
		if bool(info.get("ok", false)):
			_dice("Caja guardada en casa" if op == "guarda" else "Caja en brazos: llévala a la nave o a una bahía", true)
		else:
			_dice(str(MOTIVOS.get(str(info.get("motivo", "")), "No se ha podido")), false)
	_firma = ""
	if visible_panel:
		_dibuja()


func _al_resultado(info: Dictionary) -> void:
	esperando = false
	_espera_t = 0.0
	capacidad = int(info.get("capacidad", capacidad))
	if info.get("cajas") is Array:
		_cajas = info["cajas"]
	if bool(info.get("ok", false)):
		var mov := int(info.get("movido", 0))
		var verbo := "Guardado" if str(info.get("op", "")) == "store" else "Sacado"
		_dice(tr("%s: %d de %s") % [verbo, mov, str(info.get("item", ""))], true)
	else:
		_dice(str(MOTIVOS.get(str(info.get("motivo", "")), "No se ha podido")), false)
	# Si el servidor dice que ya no estas en condiciones, el panel se cierra.
	var m := str(info.get("motivo", ""))
	if m == "estas_lejos" or m == "no_estas_a_pie" or m == "no_tienes_casa":
		cierra()
		return
	if visible_panel:
		_dibuja()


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
	# Te alejaste de la casa con el panel abierto: se cierra.
	if por_que_no() != "":
		_dice(por_que_no(), false)
		cierra()
		return
	# La bodega cambia sola (minado, mercado): se redibuja de vez en cuando.
	_refresco -= delta
	if _refresco <= 0.0:
		_refresco = 0.5
		_dibuja()


func _dice(texto: String, bien: bool) -> void:
	if _aviso == null:
		return
	_aviso.text = texto
	_aviso.add_theme_color_override("font_color", Color(0.55, 0.95, 0.6) if bien else Color(1.0, 0.6, 0.55))
	_aviso.visible = true
	_aviso_t = 2.5


# ------------------------------------------------------------
#  Interfaz
# ------------------------------------------------------------

func _construye_ui() -> void:
	_capa = CanvasLayer.new()
	_capa.name = "CapaAlmacen"
	_capa.layer = 26
	add_child(_capa)

	_panel = PanelContainer.new()

	# Modal (UIStyle): con el panel abierto las letras y el gamepad son suyos (Gamepad.gd, fase 3).

	UIStyle.modal(_panel)
	_panel.name = "PanelAlmacen"
	_panel.visible = false
	_panel.anchor_left = 0.5
	_panel.anchor_right = 0.5
	_panel.anchor_top = 0.5
	_panel.anchor_bottom = 0.5
	_panel.offset_left = -330
	_panel.offset_right = 330
	_panel.offset_top = -280
	_panel.offset_bottom = 280
	_capa.add_child(_panel)

	var margen := MarginContainer.new()
	for lado in ["left", "right", "top", "bottom"]:
		margen.add_theme_constant_override("margin_" + lado, 14)
	_panel.add_child(margen)
	var caja := VBoxContainer.new()
	caja.add_theme_constant_override("separation", 8)
	margen.add_child(caja)

	var titulo := Label.new()
	titulo.text = "📦 Almacén de la casa"
	titulo.add_theme_font_size_override("font_size", 20)
	caja.add_child(titulo)

	_cuenta = Label.new()
	_cuenta.add_theme_font_size_override("font_size", 12)
	_cuenta.add_theme_color_override("font_color", Color(0.65, 0.72, 0.82))
	caja.add_child(_cuenta)

	_filas = VBoxContainer.new()
	_filas.add_theme_constant_override("separation", 6)
	_filas.size_flags_vertical = Control.SIZE_EXPAND_FILL
	caja.add_child(_filas)

	caja.add_child(HSeparator.new())
	var t2 := Label.new()
	t2.text = "⚙ Cajas de mineral refinado"
	t2.add_theme_font_size_override("font_size", 16)
	caja.add_child(t2)
	_filas_cajas = VBoxContainer.new()
	_filas_cajas.add_theme_constant_override("separation", 4)
	caja.add_child(_filas_cajas)

	var pie := HBoxContainer.new()
	caja.add_child(pie)
	var cerrar := Button.new()
	cerrar.text = "Cerrar [K]"
	cerrar.pressed.connect(func(): cierra())
	pie.add_child(cerrar)
	# El taller de fabricacion (TallerPanel.gd) usa lo que hay aqui.
	var taller := Button.new()
	taller.text = "🛠 Taller [N]"
	taller.pressed.connect(func():
		var t := get_parent().get_node_or_null("TallerPanel") if get_parent() else null
		if t != null:
			cierra()
			t.alterna())
	pie.add_child(taller)

	_aviso = Label.new()
	_aviso.name = "AvisoAlmacen"
	_aviso.visible = false
	_aviso.anchor_left = 0.5
	_aviso.anchor_right = 0.5
	_aviso.anchor_top = 0.72
	_aviso.anchor_bottom = 0.72
	_aviso.offset_left = -300
	_aviso.offset_right = 300
	_aviso.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_aviso.add_theme_font_size_override("font_size", 17)
	_aviso.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	_aviso.add_theme_constant_override("outline_size", 6)
	_capa.add_child(_aviso)


func _minerales() -> Array:
	var lista: Array = MINERALES_BASE.duplicate()
	for k in _bodega().keys():
		if not lista.has(str(k)):
			lista.append(str(k))
	for k in _almacen().keys():
		if not lista.has(str(k)):
			lista.append(str(k))
	return lista


func _dibuja() -> void:
	if _filas == null:
		return
	# Solo se reconstruye si cambio algo: rehacer los botones mientras el jugador
	# tiene uno pulsado le comeria el clic.
	var red := _red()
	var en_mano: Dictionary = red.caja_en_mano() if red else {}
	var firma := JSON.stringify([_bodega(), _almacen(), capacidad, esperando, _cajas.size(), str(en_mano.get("id", ""))])
	if firma == _firma and _filas.get_child_count() > 0:
		return
	_firma = firma
	for h in _filas.get_children():
		# Se saca del arbol ya, no solo se marca: si no, la fila nueva con el mismo
		# nombre se llamaria distinto y no se podria encontrar.
		_filas.remove_child(h)
		h.queue_free()
	var bodega := _bodega()
	var almacen := _almacen()
	var total := 0
	for v in almacen.values():
		total += int(v)
	_cuenta.text = tr("Guardado: %d / %d unidades") % [total, capacidad]

	var cab := HBoxContainer.new()
	cab.add_child(_texto("Mineral", 140, true))
	cab.add_child(_texto("Bodega", 60, true))
	cab.add_child(_texto("Guardar", 130, true))
	cab.add_child(_texto("Almacén", 70, true))
	cab.add_child(_texto("Sacar", 130, true))
	_filas.add_child(cab)

	for m in _minerales():
		var en_nave := int(bodega.get(m, 0))
		var en_casa := int(almacen.get(m, 0))
		var fila := HBoxContainer.new()
		fila.name = "Fila_" + str(m).replace(" ", "_")
		fila.add_child(_texto(str(m), 140, false))
		fila.add_child(_texto(str(en_nave), 60, false))
		var g := HBoxContainer.new()
		g.custom_minimum_size = Vector2(130, 0)
		for par in [["1", 1], ["10", 10], ["Todo", TODO]]:
			g.add_child(_boton(par[0], en_nave < 1, func(): guarda(m, par[1])))
		fila.add_child(g)
		fila.add_child(_texto(str(en_casa), 70, false))
		var s := HBoxContainer.new()
		s.custom_minimum_size = Vector2(130, 0)
		for par in [["1", 1], ["10", 10], ["Todo", TODO]]:
			s.add_child(_boton(par[0], en_casa < 1, func(): saca(m, par[1])))
		fila.add_child(s)
		_filas.add_child(fila)
	_dibuja_cajas(en_mano)


# Las cajas: lo que se lleva en brazos (para guardarlo) y lo guardado por
# mineral (para coger una). Se guardan y se sacan DE UNA EN UNA y a mano: la
# caja sale a los brazos y hay que llevarla a la nave o a la bahia de un puesto.
func _dibuja_cajas(en_mano: Dictionary) -> void:
	for h in _filas_cajas.get_children():
		_filas_cajas.remove_child(h)
		h.queue_free()
	var arriba := HBoxContainer.new()
	var refinada := str(en_mano.get("mineral", "")) != ""
	var txt := tr("En brazos: ") + (str(en_mano.get("nombre", "")) if not en_mano.is_empty() else "nada")
	arriba.add_child(_texto(txt, 360, false))
	arriba.add_child(_boton("Guardar en casa", not refinada or esperando, func(): guarda_caja()))
	_filas_cajas.add_child(arriba)
	var por: Dictionary = {}
	for c in _cajas:
		var m := str((c as Dictionary).get("mineral", ""))
		if not por.has(m):
			por[m] = []
		(por[m] as Array).append(c)
	var cuenta := _texto(tr("Guardadas: %d / %d cajas") % [_cajas.size(), _cajas_max], 300, true)
	_filas_cajas.add_child(cuenta)
	for m in por.keys():
		var lista: Array = por[m]
		var unidades := 0
		for c in lista:
			unidades += int((c as Dictionary).get("unidades", 0))
		var fila := HBoxContainer.new()
		fila.add_child(_texto(tr("%s refinado") % m, 200, false))
		fila.add_child(_texto(tr("%d cajas · %d u") % [lista.size(), unidades], 160, false))
		var id := str((lista[0] as Dictionary).get("id", ""))
		fila.add_child(_boton("Coger una", not en_mano.is_empty() or esperando, func(): saca_caja(id)))
		_filas_cajas.add_child(fila)


func _texto(t: String, ancho: int, cabecera: bool) -> Label:
	var l := Label.new()
	l.text = t
	l.custom_minimum_size = Vector2(ancho, 0)
	if cabecera:
		l.add_theme_font_size_override("font_size", 12)
		l.add_theme_color_override("font_color", Color(0.65, 0.72, 0.82))
	return l


func _boton(t: String, apagado: bool, accion: Callable) -> Button:
	var b := Button.new()
	b.text = t
	b.disabled = apagado
	b.pressed.connect(accion)
	return b


func _exit_tree() -> void:
	# Con el desembarco se va el panel: que el raton no se quede suelto si se
	# baja de la casa con el panel abierto.
	visible_panel = false
