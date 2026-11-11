extends CanvasLayer

# ============================================================
#  NOTICIAS DEL MUNDO
#
#  El titular de un evento, como texto en pantalla. Cuando haya locutor,
#  esto es lo que se le dara a leer; de momento se lee.
#
#  Llegan UNA VEZ, al dispararse el evento -lo que dura ya se nota en el
#  mundo, y repetir el titular cada tick lo convertiria en ruido-, asi
#  que hay que enseñarlas un rato y encolarlas si vienen juntas. Una
#  noticia que aparece y desaparece en el mismo fotograma no la lee
#  nadie.
#
#  NO DECIDE NADA. Solo enseña lo que el servidor ya redacto: si algun
#  dia el texto lo escribe otra cosa, esto no se entera.
# ============================================================

# Cuanto se queda cada titular en pantalla, y cuanto tarda en irse.
const DURACION := 8.0
const FUNDIDO := 1.2

# Ocho direcciones, que es lo que hace falta para saber hacia donde
# girar. Mas resolucion no ayuda: lo que se lee de un vistazo es "arriba
# a la izquierda", no 137 grados.
const FLECHAS := ["→", "↗", "↑", "↖", "←", "↙", "↓", "↘"]
# Por dentro de este angulo, el sitio esta DELANTE y no hay a donde
# girar.
const DELANTE := 0.30

var _panel: PanelContainer
var _texto: Label
var _detalle: Label
var _actual := ""
var _cola: Array = []
var _queda: float = 0.0

# La lista de eventos abiertos, siempre visible mientras los haya.
var _lista_panel: PanelContainer
var _lista: VBoxContainer


func _ready() -> void:
	name = "Noticias"
	layer = 4

	_panel = PanelContainer.new()
	var estilo := StyleBoxFlat.new()
	estilo.bg_color = Color(0.03, 0.06, 0.05, 0.86)
	estilo.border_color = Color(0.30, 0.85, 0.42, 0.9)
	estilo.set_border_width_all(1)
	estilo.set_corner_radius_all(3)
	estilo.set_content_margin_all(10)
	_panel.add_theme_stylebox_override("panel", estilo)
	# Centrada arriba, por debajo de la linea de estado: es donde se mira
	# cuando pasa algo, y no tapa ni el radar ni la vision general.
	_panel.anchor_left = 0.5
	_panel.anchor_right = 0.5
	_panel.anchor_top = 0.0
	# Mas ancha y en dos partes: el titular (la primera frase) y el
	# detalle, mas pequeño. De 660 px salian tres y cuatro lineas iguales
	# encima de la escalera del HUD.
	_panel.offset_left = -440.0
	_panel.offset_right = 440.0
	_panel.offset_top = 64.0
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_panel)

	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 2)
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.add_child(col)
	_texto = Label.new()
	_texto.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_texto.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_texto.add_theme_color_override("font_color", Color(0.62, 1.0, 0.66))
	_texto.add_theme_font_size_override("font_size", 16)
	_texto.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(_texto)
	_detalle = Label.new()
	_detalle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_detalle.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_detalle.add_theme_color_override("font_color", Color(0.62, 0.86, 0.66, 0.85))
	_detalle.add_theme_font_size_override("font_size", 13)
	_detalle.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(_detalle)

	_panel.visible = false

	# --- Lista de eventos abiertos ---
	#
	# El titular pasa en dieciseis segundos; esto se queda. Sin ello el
	# evento existe solo en el instante en que se anuncia, y un piloto que
	# estuviera mirando otra cosa se lo pierde entero.
	_lista_panel = PanelContainer.new()
	var e2 := StyleBoxFlat.new()
	e2.bg_color = Color(0.03, 0.06, 0.05, 0.72)
	e2.border_color = Color(0.22, 0.62, 0.30, 0.8)
	e2.set_border_width_all(1)
	e2.set_corner_radius_all(3)
	e2.set_content_margin_all(7)
	_lista_panel.add_theme_stylebox_override("panel", e2)
	_lista_panel.anchor_left = 0.5
	_lista_panel.anchor_right = 0.5
	_lista_panel.anchor_top = 0.0
	_lista_panel.offset_left = -230.0
	_lista_panel.offset_right = 230.0
	_lista_panel.offset_top = 150.0
	_lista_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_lista_panel)

	_lista = VBoxContainer.new()
	_lista.add_theme_constant_override("separation", 2)
	_lista.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_lista_panel.add_child(_lista)
	_lista_panel.visible = false


# Llega un titular. Se encola: dos eventos seguidos no pueden pisarse.
func anuncia(texto: String) -> void:
	if texto.strip_edges() == "":
		return
	_cola.append(texto)


func _process(delta: float) -> void:
	if _queda > 0.0:
		_queda -= delta
		# Se va desvaneciendo, no se apaga de golpe.
		_panel.modulate.a = clampf(_queda / FUNDIDO, 0.0, 1.0)
		if _queda <= 0.0:
			_panel.visible = false
		return

	if _cola.is_empty():
		return
	_actual = str(_cola.pop_front())
	var partes := partes_de(_actual)
	_texto.text = partes[0]
	_detalle.text = partes[1]
	_detalle.visible = partes[1] != ""
	_panel.modulate.a = 1.0
	_panel.visible = true
	_queda = Ajustes.f("noticias_s", DURACION)


# Para los bancos: lo que se esta enseñando ahora, o vacio.
func en_pantalla() -> String:
	return _actual if _panel.visible else ""


## El titular y el detalle de una noticia. Sin el emoji del principio: los
## mas nuevos no estan en la fuente y salian como un glifo raro.
static func partes_de(t: String) -> PackedStringArray:
	t = t.strip_edges()
	while t != "" and (t.unicode_at(0) >= 0x2190 or t.unicode_at(0) == 0x200D):
		t = t.substr(1).strip_edges()
	var corte := -1
	for sep in [". ", ": "]:
		var i := t.find(sep)
		if i > 0 and i < 170 and (corte < 0 or i < corte):
			corte = i
	if corte < 0 or corte >= t.length() - 2:
		return PackedStringArray([t, ""])
	var fin := corte + (1 if t[corte] == "." else 0)
	var detalle := t.substr(corte + 1).strip_edges()
	return PackedStringArray([t.substr(0, fin).strip_edges(), detalle.left(1).to_upper() + detalle.substr(1)])


# Refresca la lista de eventos abiertos.
#
# `desde` es donde esta la nave y los tres vectores son los ejes de la
# VISTA: hacia donde se mira, su derecha y su arriba. Se piden sueltos y
# no como una base a proposito: una camara mira hacia su -Z y una nave
# hacia su +Z, y pasar "la base" sin decir cual acaba con la flecha
# apuntando justo al reves. Aqui no hay norte que valga de arbitro.
func pon_eventos(lista: Array, desde: Vector3, morro: Vector3,
		derecha: Vector3, arriba: Vector3) -> void:
	# Se DESCUELGAN antes de liberarlas, no solo queue_free.
	#
	# queue_free no borra hasta el final del fotograma, y esto se llama con
	# cada estado del mundo -diez veces por segundo-: las etiquetas viejas
	# seguirian colgadas mientras se añaden las nuevas y la lista se
	# apilaria sobre si misma.
	for hijo in _lista.get_children():
		_lista.remove_child(hijo)
		hijo.queue_free()

	if lista.is_empty():
		_lista_panel.visible = false
		return
	_lista_panel.visible = true

	for e in lista:
		var l := Label.new()
		l.add_theme_font_size_override("font_size", 13)
		var tipo: String = str(e.get("tipo", ""))
		var escasez: bool = tipo == "escasez"
		var batalla: bool = tipo == "batalla"
		var patrulla: bool = tipo == "patrulla"
		var convoy: bool = tipo == "convoy"
		var derelicto: bool = tipo == "derelicto"
		# Lo que QUEDA del evento, de 1 a 0. Baja porque alguien se esta
		# llevando el mineral -la flota de mineros, otro piloto o tu mismo-,
		# asi que es la unica forma que tiene el que va de camino de saber
		# que llega tarde antes de llegar.
		var resto: float = clampf(float(e.get("resto", 1.0)), 0.0, 1.0)
		# Agotado es que no quede NADA, no que el porcentaje redondee a cero:
		# con una veta grande, la ultima unidad da 0,0%. Se enseña 1% antes
		# que mentir diciendo que se acabo.
		# Agotado es que no quede NADA, no que el porcentaje redondee a cero:
		# con una veta grande, la ultima unidad da 0,0%.
		#
		# Esto casi nunca se ve, y es a proposito: NetworkManager saca de la
		# lista lo que ya no tiene nada, porque una flecha que apunta a un
		# sitio vacio manda al piloto a volar setenta y seis metros para
		# encontrarse la nada. Se queda por si acaso -entre que se pica la
		# ultima unidad y llega la lista nueva pasan segundos- y apagado,
		# para que no se lea como un destino.
		var seco: bool = float(e.get("restante", 1.0)) <= 0.0
		var color := Color(1.0, 0.78, 0.30) if escasez else Color(0.55, 0.95, 0.60)
		if seco:
			color = Color(0.55, 0.55, 0.55)
		if batalla:
			# De una batalla lo que se quiere saber es COMO VA, y eso son
			# dos numeros. La suma no dice nada: no distingue "van
			# empatados" de "uno ya perdio".
			color = Color(1.0, 0.55, 0.45)
		elif patrulla:
			color = Color(1.0, 0.45, 0.45)
		elif convoy:
			color = Color(0.55, 0.75, 1.0)
		elif derelicto:
			color = Color(0.75, 0.65, 1.0)
		l.add_theme_color_override("font_color", color)
		l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var estado: String
		if batalla:
			estado = "%s %d - %d %s" % [
				_corto(str(e.get("faccionA", ""))),
				int(e.get("fuerzaA", 0)),
				int(e.get("fuerzaB", 0)),
				_corto(str(e.get("faccionB", "")))]
		elif patrulla:
			estado = "dispersada" if seco else "activa, no te acerques desarmado"
		elif convoy:
			estado = tr("en ") + _lugar(e)
			estado += " · descargado" if seco else " · precio bajo mientras dure"
		elif escasez:
			estado = tr("en ") + _lugar(e)
			estado += " · cubierta" if seco else tr(" · falta %d%%") % maxi(1, int(round(resto * 100.0)))
		elif derelicto:
			estado = tr("nivel %d · cerca de %s") % [int(e.get("nivel", 1)), _lugar(e)]
		else:
			estado = "(veta agotada)" if seco else tr("(veta al %d%%)") % maxi(1, int(round(resto * 100.0)))
		var icono := "⛏"
		if batalla:
			icono = "⚔"
		elif patrulla:
			icono = "☠"
		elif convoy:
			icono = "📦"
		elif escasez:
			icono = "💰"
		elif derelicto:
			icono = "🛰"
		l.text = tr("%s %s %s · %s · %s") % [
			icono,
			("Combate" if batalla else ("Patrulla pirata" if patrulla
				else ("Estación abandonada" if derelicto else str(e.get("recurso", ""))))),
			estado,
			_distancia(desde, e),
			_flecha(desde, morro, derecha, arriba, e)]
		_lista.add_child(l)


# La ciudad CON su planeta: cada planeta tiene su "Refinería Gamma" y
# a secas el piloto busca el evento en la que no es.
func _lugar(e: Dictionary) -> String:
	var ciudad := str(e.get("ciudad", ""))
	var planeta := str(e.get("planeta", ""))
	return ciudad + " (" + planeta + ")" if planeta != "" else ciudad


# El nombre de una faccion en corto, para que quepan los dos bandos y los
# dos numeros en una linea.
func _corto(faccion: String) -> String:
	match faccion:
		"guardia": return "Guardia"
		"pirata": return "Piratas"
		"civil": return "Civiles"
		"piloto": return "Pilotos"
	return faccion


func _distancia(desde: Vector3, e: Dictionary) -> String:
	var d := desde.distance_to(_sitio(e))
	if d >= 1000.0:
		return tr("%.1f km") % (d / 1000.0)
	return tr("%d m") % int(d)


func _sitio(e: Dictionary) -> Vector3:
	return Vector3(float(e.get("x", 0.0)), float(e.get("y", 0.0)),
		float(e.get("z", 0.0)))


# Hacia donde girar, en ocho direcciones y en ejes de la vista.
func _flecha(desde: Vector3, morro: Vector3, derecha: Vector3,
		arriba: Vector3, e: Dictionary) -> String:
	var v := _sitio(e) - desde
	if v.length_squared() < 1.0:
		return "aquí"
	v = v.normalized()
	if v.dot(morro.normalized()) > 1.0 - DELANTE * DELANTE * 0.5:
		return "delante"
	var x := v.dot(derecha.normalized())
	var y := v.dot(arriba.normalized())
	if absf(x) < 0.0001 and absf(y) < 0.0001:
		return "detrás"
	var ang := atan2(y, x)
	var i := int(round(ang / (TAU / 8.0)))
	return FLECHAS[((i % 8) + 8) % 8]
