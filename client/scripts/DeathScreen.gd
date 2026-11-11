extends Control

# ============================================================
#  PANTALLA DE MUERTE
#
#  Antes, con el casco a cero, el jugador desaparecia sin explicacion: la
#  nave dejaba de moverse, dejaba de recibir estado y ningun mando hacia
#  nada. Parecia que el juego se habia colgado, porque no habia nada en
#  pantalla que dijera lo contrario.
#
#  Esto no es solo decoracion: es la unica señal de que el juego sigue
#  vivo y de cuanto falta para volver.
# ============================================================

var _fondo: ColorRect
var _titulo: Label
var _sub: Label
var _cuenta: Label

var _restante := 0.0
var _asesino := ""


func _ready() -> void:
	name = "DeathScreen"
	visible = false
	_lleno(self)

	_fondo = ColorRect.new()
	_fondo.color = Color(0.28, 0.02, 0.02, 0.55)
	_lleno(_fondo)
	add_child(_fondo)

	# Un VBox con PRESET_CENTER no centra nada: el preset coloca la caja
	# usando el tamaño que tiene EN ESE MOMENTO, que es cero, y luego los
	# hijos la hacen crecer desde ahi. El texto acababa saliendose por
	# arriba a la izquierda. CenterContainer centra a su hijo de verdad,
	# midiendolo primero.
	var centro := CenterContainer.new()
	_lleno(centro)
	add_child(centro)

	var caja := VBoxContainer.new()
	caja.alignment = BoxContainer.ALIGNMENT_CENTER
	caja.add_theme_constant_override("separation", 10)
	caja.mouse_filter = Control.MOUSE_FILTER_IGNORE
	centro.add_child(caja)

	_titulo = _etiqueta(caja, 54, Color(1.0, 0.86, 0.82))
	_titulo.text = "NAVE DESTRUIDA"
	_sub = _etiqueta(caja, 20, Color(0.92, 0.80, 0.78))
	_cuenta = _etiqueta(caja, 26, Color(1.0, 0.95, 0.72))

	NetworkManager.you_died.connect(_al_morir)
	NetworkManager.respawned.connect(_al_reaparecer)


func _lleno(c: Control) -> void:
	# Anclas Y desplazamientos, explicitos. Confiar en que
	# set_anchors_preset deje el control a tamaño de pantalla ya dejo el
	# radar fuera de la vista dos veces, y aqui volvio a pasar: el panel
	# se quedaba a tamaño cero, el fondo rojo no cubria nada y los
	# rotulos se dibujaban desbordando por la esquina.
	c.anchor_left = 0.0
	c.anchor_top = 0.0
	c.anchor_right = 1.0
	c.anchor_bottom = 1.0
	c.offset_left = 0.0
	c.offset_top = 0.0
	c.offset_right = 0.0
	c.offset_bottom = 0.0
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE


func _etiqueta(padre: Node, tam: int, color: Color) -> Label:
	var l := Label.new()
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", tam)
	l.add_theme_color_override("font_color", color)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	l.add_theme_constant_override("outline_size", 8)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	padre.add_child(l)
	return l


func _al_morir(info: Dictionary) -> void:
	_asesino = str(info.get("killerName", ""))
	_restante = float(info.get("seconds", 8))
	_sub.text = (tr("Destruido por ") + _asesino) if _asesino != "" else "Casco perforado"
	_pinta_cuenta()
	visible = true


func _al_reaparecer(info: Dictionary) -> void:
	visible = false
	_restante = 0.0
	var estacion := str(info.get("stationName", ""))
	if bool(info.get("enCasa", false)):
		estacion = "tu casa"
	var main := get_node_or_null("/root/Main")
	if main and main.hud_label:
		# El estado de la nave se ve en el HUD, pero el motivo de tener el
		# casco al 35 % no: si no se dice, parece un fallo.
		main.hud_label.text = (tr("🛠️ Reapareces en ") + estacion
			+ tr(" | Casco ") + str(int(info.get("hull", 0)))
			+ tr("% y blindaje ") + str(int(info.get("armor", 0)))
			+ tr("% — repara en una ciudad"))


func _process(delta: float) -> void:
	if not visible:
		return
	if _restante > 0.0:
		_restante = maxf(0.0, _restante - delta)
		_pinta_cuenta()


func _pinta_cuenta() -> void:
	if _restante > 0.05:
		_cuenta.text = tr("Reapareciendo en %d...") % int(ceil(_restante))
	else:
		# La cuenta la lleva el servidor; si el cliente llega a cero antes
		# es que el paquete viene de camino.
		_cuenta.text = "Reapareciendo..."
