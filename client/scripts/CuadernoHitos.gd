extends PanelContainer
## EL CUADERNO DE HITOS (23/10/2026): lo que el piloto ha descubierto por los planetas.
##
## Mayus+R (o MainManager.abre_cuaderno). Lo registrado lo guarda Senales.gd en user://cuaderno_hitos.json
## (nombre, tipo, familia, firma, bitacora, sitio, si fue el primero del servidor). Aqui:
##   - el MAPA del planeta (equirectangular): tierra, mar, desierto y nieve sacados del relieve en un hilo
##     (PlanetTerrain + AmbientePlaneta.clasifica, la cuenta que pinta el terreno), las ciudades, donde
##     esta uno y cada hito descubierto con el color de su familia; el elegido, marcado;
##   - la LISTA (filtrable por familia), con ★ si fue el primero del servidor;
##   - la FICHA del elegido: tipo, señal, cuando y las dos frases de su bitacora.
## Se elige el planeta entre los que tienen algo descubierto (el actual, por defecto).

const PT := preload("res://scripts/PlanetTerrain.gd")
const AMB := preload("res://scripts/AmbientePlaneta.gd")
const SENALES := preload("res://scripts/Senales.gd")
const FAMILIA := {"hn": "Naufragios", "ha": "Antenas", "hc": "Campamentos", "hm": "Minería", "hx": "Antiguos",
	"hg": "Geología", "hv": "Militar", "hs": "Ciencia y socorro", "hf": "Instalaciones", "rumor": "Rumores"}
const COLOR_KIT := {"hn": Color(0.55, 0.8, 1.0), "ha": Color(0.95, 0.95, 0.5), "hc": Color(1.0, 0.6, 0.3),
	"hm": Color(0.85, 0.65, 0.4), "hx": Color(0.8, 0.55, 1.0), "hg": Color(0.6, 1.0, 0.7), "hv": Color(0.7, 0.75, 0.55),
	"hs": Color(1.0, 0.45, 0.45), "hf": Color(0.95, 0.95, 0.95), "rumor": Color(1.0, 0.85, 0.4)}
const TIPO_TEXTO := {
	"planta_mineral": "Planta de mineral", "cargadero": "Cargadero", "granja": "Granja", "invernaderos": "Invernaderos",
	"terminal_portuaria": "Terminal de carga", "parque_tanques": "Parque de tanques", "observatorio": "Observatorio",
	"radiotelescopio": "Radiotelescopios", "centro_logistico": "Centro logístico", "estacion_servicio": "Estación de servicio",
	"caserio": "Caserío", "parque_eolico": "Parque eólico", "fortin": "Fortín", "puesto_radar": "Puesto de radar",
	"capsula": "Cápsula de escape", "lanzadera": "Lanzadera estrellada", "caza": "Caza derribado", "satelite": "Satélite caído",
	"sonda": "Sonda", "suministros": "Suministros", "torre_com": "Torre de comunicaciones", "repetidor": "Repetidor",
	"faro": "Faro de navegación", "meteo": "Estación meteorológica", "huerto_solar": "Huerto solar", "generador": "Generador",
	"nomadas": "Campamento nómada", "prospectores": "Campamento de prospección", "chatarreros": "Desguace",
	"cazadores": "Refugio de cazadores", "bocamina": "Mina", "pozo": "Pozo de extracción", "excavadora": "Excavadora",
	"grua": "Obra parada", "oleoducto": "Oleoducto", "monolito": "Monolito", "obelisco": "Obelisco", "circulo": "Círculo de piedras",
	"arco_tallado": "Arco tallado", "estatua": "Estatua colosal", "piramide": "Pirámide escalonada", "columnata": "Columnata",
	"arco_natural": "Arco natural", "chimeneas": "Chimeneas de roca", "geiser": "Géiser", "cristales": "Cristales gigantes",
	"roca_equilibrio": "Roca en equilibrio", "crater": "Cráter de impacto", "fumarolas": "Fumarolas", "cueva": "Cueva",
	"esqueleto": "Esqueleto colosal", "tanque": "Blindado", "bunker": "Búnker", "trinchera": "Trinchera", "torreta": "Batería caída",
	"control": "Puesto de control", "mech": "Andador caído", "socorro": "Baliza de socorro", "dron": "Dron caído",
	"muestreo": "Punto de muestreo", "laboratorio": "Laboratorio de campaña",
	# Lo que cuentan los viajeros (fase 4 de pasajeros): una zona, no un sitio
	"rumor_guarida": "Rumor de una guarida", "rumor_pecio": "Rumor de un pecio", "rumor_yacimiento": "Rumor de mineral",
	"rumor_ruina": "Rumor de unas ruinas", "rumor_cueva": "Rumor de una cueva",
}
const MAPA_W := 512
const MAPA_H := 256

var main: Node = null
var senales: Node = null
var _planetas: OptionButton
var _resumen: Label
var _filtros: HBoxContainer
var _lista: ItemList
var _mapa: Control
var _ficha: RichTextLabel
var _planeta := ""
var _filtro := ""
var _ids: Array = []          # ids de la lista, en orden
var _elegido := ""
var _texturas: Dictionary = {}    # planeta -> ImageTexture del mapa
var _tarea := -1
var _img_tarea: Image = null
var _planeta_tarea := ""
var _datos_tarea: Array = []
var _zona := true              # Zona (50 x 25 km alrededor) o el planeta entero
var _centro := Vector3.ZERO    # centro de la zona (direccion)
var _clave_tarea := ""
var _modo_btn: Button
const ZONA_W := 25000.0        # semiancho de la zona (m); el alto, la mitad


func _ready() -> void:
	name = "CuadernoHitos"
	visible = false
	anchor_left = 0.5
	anchor_right = 0.5
	anchor_top = 0.5
	anchor_bottom = 0.5
	offset_left = -700
	offset_right = 700
	offset_top = -400
	offset_bottom = 400
	add_theme_stylebox_override("panel", UIStyle.panel(Color(0.04, 0.06, 0.09, 0.97), Color(0.3, 0.75, 1.0, 0.6), 10))
	var margen := MarginContainer.new()
	for lado in ["left", "right", "top", "bottom"]:
		margen.add_theme_constant_override("margin_" + lado, 14)
	add_child(margen)
	var caja := VBoxContainer.new()
	caja.add_theme_constant_override("separation", 8)
	margen.add_child(caja)

	var cab := HBoxContainer.new()
	cab.add_theme_constant_override("separation", 10)
	caja.add_child(cab)
	var titulo := Label.new()
	titulo.text = "Cuaderno de hitos"
	titulo.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var banda := UIStyle.cabecera(titulo, "mapa")
	banda.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cab.add_child(banda)
	_modo_btn = Button.new()
	_modo_btn.text = "Ver el planeta"
	_modo_btn.pressed.connect(func():
		_zona = not _zona
		_modo_btn.text = "Ver la zona" if not _zona else "Ver el planeta"
		_pide_textura(_planeta)
		_mapa.queue_redraw())
	cab.add_child(_modo_btn)
	_planetas = OptionButton.new()
	_planetas.item_selected.connect(func(i): _elige_planeta(str(_planetas.get_item_metadata(i))))
	cab.add_child(_planetas)
	var cerrar := Button.new()
	cerrar.text = "Cerrar"
	cerrar.pressed.connect(func(): visible = false)
	cab.add_child(cerrar)

	_resumen = Label.new()
	_resumen.add_theme_font_size_override("font_size", 14)
	_resumen.modulate = Color(1, 1, 1, 0.8)
	caja.add_child(_resumen)
	_filtros = HBoxContainer.new()
	_filtros.add_theme_constant_override("separation", 4)
	caja.add_child(_filtros)

	var cuerpo := HBoxContainer.new()
	cuerpo.size_flags_vertical = Control.SIZE_EXPAND_FILL
	cuerpo.add_theme_constant_override("separation", 12)
	caja.add_child(cuerpo)
	var izq := VBoxContainer.new()
	izq.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	izq.size_flags_stretch_ratio = 2.2
	cuerpo.add_child(izq)
	_mapa = Control.new()
	_mapa.custom_minimum_size = Vector2(880, 440)
	_mapa.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_mapa.draw.connect(_dibuja_mapa)
	_mapa.gui_input.connect(_clic_mapa)
	izq.add_child(_mapa)
	var der := VBoxContainer.new()
	der.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	der.add_theme_constant_override("separation", 8)
	cuerpo.add_child(der)
	_lista = ItemList.new()
	_lista.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_lista.add_theme_font_size_override("font_size", 15)
	_lista.item_selected.connect(func(i): _elige(str(_ids[i])))
	der.add_child(_lista)
	_ficha = RichTextLabel.new()
	_ficha.bbcode_enabled = true
	_ficha.fit_content = false
	_ficha.custom_minimum_size = Vector2(0, 220)
	_ficha.add_theme_font_size_override("normal_font_size", 15)
	der.add_child(_ficha)
	visibility_changed.connect(func():
		if visible:
			UIStyle.aparece(self)
			refresca())
	UIStyle.modal(self)


func _unhandled_input(ev: InputEvent) -> void:
	if visible and ev is InputEventKey and ev.pressed and not ev.echo and ev.keycode == KEY_ESCAPE:
		visible = false
		get_viewport().set_input_as_handled()


func alterna() -> void:
	visible = not visible


func _cuaderno() -> Dictionary:
	return senales.cuaderno if senales else {}


## El planeta en el que esta uno (su id), o "".
func _planeta_actual() -> String:
	var nave: Node3D = main.local_ship_node if main else null
	if nave == null:
		return ""
	var mejor := ""
	var md := INF
	for n in main.active_ships.values():
		if is_instance_valid(n) and str(n.get("entity_type")) == "planet":
			var d: float = n.global_position.distance_to(nave.global_position) - float(n.planet_radius)
			if d < md:
				md = d
				mejor = str(n.player_id)
	return mejor if md < 60000.0 else ""


func _nodo_planeta(pid: String) -> Node3D:
	if main == null:
		return null
	for n in main.active_ships.values():
		if is_instance_valid(n) and str(n.get("entity_type")) == "planet" and str(n.player_id) == pid:
			return n
	return null


func refresca() -> void:
	var c := _cuaderno()
	var planetas := {}
	for id in c:
		planetas[str(c[id].get("planeta", ""))] = true
	var actual := _planeta_actual()
	if actual != "":
		planetas[actual] = true
	_planetas.clear()
	var i := 0
	for pid in planetas:
		var n := 0
		for id in c:
			if str(c[id].get("planeta", "")) == pid:
				n += 1
		_planetas.add_item(tr("%s%s · %d") % [_nombre_planeta(pid), "  (aquí)" if pid == actual else "", n])
		_planetas.set_item_metadata(i, pid)
		i += 1
	if _planeta == "" or not planetas.has(_planeta):
		_planeta = actual if actual != "" else (str(planetas.keys()[0]) if not planetas.is_empty() else "")
	for k in range(_planetas.item_count):
		if str(_planetas.get_item_metadata(k)) == _planeta:
			_planetas.select(k)
	_elige_planeta(_planeta)


func _nombre_planeta(pid: String) -> String:
	var n := _nodo_planeta(pid)
	if n and str(n.get("ship_name")) != "":
		return str(n.get("ship_name"))
	return pid.replace("planet_", "Planeta ")


func _elige_planeta(pid: String) -> void:
	_planeta = pid
	_pon_centro(pid)
	_pide_textura(pid)
	_rehace_filtros()
	_rehace_lista()
	_mapa.queue_redraw()


func _de_aqui() -> Array:
	var c := _cuaderno()
	var out: Array = []
	for id in c:
		if str(c[id].get("planeta", "")) == _planeta:
			out.append(id)
	out.sort_custom(func(a, b): return str(c[a].get("cuando", "")) > str(c[b].get("cuando", "")))
	return out


func _rehace_filtros() -> void:
	for h in _filtros.get_children():
		h.queue_free()
	var c := _cuaderno()
	var cuenta := {}
	var total := 0
	var primeros := 0
	for id in _de_aqui():
		var k := str(c[id].get("k", ""))
		cuenta[k] = int(cuenta.get(k, 0)) + 1
		total += 1
		if bool(c[id].get("primero", false)):
			primeros += 1
	_resumen.text = tr("%d descubiertos en este planeta, %d el primero del servidor · %d en total · Mayús+R abre y cierra") % [
		total, primeros, c.size()]
	var todos := Button.new()
	todos.text = "Todos"
	todos.toggle_mode = true
	todos.button_pressed = _filtro == ""
	todos.pressed.connect(func():
		_filtro = ""
		_rehace_filtros()
		_rehace_lista()
		_mapa.queue_redraw())
	_filtros.add_child(todos)
	for k in FAMILIA:
		var b := Button.new()
		b.text = "%s %s %d" % [SENALES.KIT_ICONO.get(k, ""), FAMILIA[k], int(cuenta.get(k, 0))]
		b.toggle_mode = true
		b.button_pressed = _filtro == k
		b.disabled = not cuenta.has(k)
		b.add_theme_color_override("font_color", COLOR_KIT[k])
		var kk: String = k
		b.pressed.connect(func():
			_filtro = "" if _filtro == kk else kk
			_rehace_filtros()
			_rehace_lista()
			_mapa.queue_redraw())
		_filtros.add_child(b)


func _rehace_lista() -> void:
	_lista.clear()
	_ids = []
	var c := _cuaderno()
	for id in _de_aqui():
		var e: Dictionary = c[id]
		if _filtro != "" and str(e.get("k", "")) != _filtro:
			continue
		_ids.append(id)
		var i := _lista.add_item("%s %s%s" % [SENALES.KIT_ICONO.get(str(e.get("k", "")), "·"), Idioma.traduce(str(e.get("nm", ""))),
			"  ★" if bool(e.get("primero", false)) else ""])
		_lista.set_item_custom_fg_color(i, COLOR_KIT.get(str(e.get("k", "")), Color.WHITE))
	if _ids.is_empty():
		_elegido = ""
		_ficha.text = "[i]Aún no has registrado ningún hito aquí.[/i]\n\nLas señales del radar (manchas de color) llevan a ellos: " \
			+ tr("[b][R][/b] identifica la más cercana, y al llegar (a pie, en speeder o con la nave posada) quedan registrados en este cuaderno.")
	elif not _elegido in _ids:
		_elige(str(_ids[0]))
	else:
		_lista.select(_ids.find(_elegido))


func _elige(id: String) -> void:
	_elegido = id
	var e: Dictionary = _cuaderno().get(id, {})
	if _ids.has(id):
		_lista.select(_ids.find(id))
	var k := str(e.get("k", ""))
	var col: Color = COLOR_KIT.get(k, Color.WHITE)
	var t := tr("[font_size=20][color=#%s]%s[/color][/font_size]\n") % [col.to_html(false), Idioma.traduce(str(e.get("nm", "")))]
	t += tr("%s · %s · señal: %s\n") % [TIPO_TEXTO.get(str(e.get("t", "")), str(e.get("t", ""))), FAMILIA.get(k, ""),
		SENALES.FIRMA_TEXTO.get(str(e.get("f", "")), "")]
	t += tr("[color=#999999]Registrado: %s%s[/color]\n\n") % [str(e.get("cuando", "")).replace("T", " "),
		"  ·  [color=#ffd060]★ el primero del servidor[/color]" if bool(e.get("primero", false)) else ""]
	for b in e.get("bit", []):
		t += tr("[i]%s[/i]\n\n") % Idioma.traduce(str(b))
	_ficha.text = t
	_mapa.queue_redraw()


# ------------------------------------------------------------ el mapa

## La posicion en el mapa (0..1): en la zona, la proyeccion plana alrededor de su centro; en el
## planeta, longitud y latitud.
func _en(d: Vector3) -> Vector2:
	if not _zona:
		return en_mapa(d)
	var pl := _nodo_planeta(_planeta)
	var radio := float(pl.planet_radius) if pl else 80000.0
	return en_zona(d, _centro, radio)


static func _base_zona(c: Vector3) -> Array:
	var t := (Vector3.UP if absf(c.y) < 0.9 else Vector3.RIGHT).cross(c).normalized()
	# x hacia el este, y hacia el norte (arriba en el mapa)
	var e := Vector3.UP.cross(c).normalized() if absf(c.y) < 0.999 else t
	var n := c.cross(e).normalized()
	return [e, n]


static func en_zona(d: Vector3, c: Vector3, radio: float) -> Vector2:
	var bs := _base_zona(c)
	var dc := maxf(d.dot(c), 0.01)
	var u := d.dot(bs[0]) / dc * radio
	var v := d.dot(bs[1]) / dc * radio
	return Vector2(0.5 + u / (2.0 * ZONA_W), 0.5 - v / ZONA_W)


static func dir_de_zona(p: Vector2, c: Vector3, radio: float) -> Vector3:
	var bs := _base_zona(c)
	var u := (p.x - 0.5) * 2.0 * ZONA_W
	var v := (0.5 - p.y) * ZONA_W
	return (c + bs[0] * u / radio + bs[1] * v / radio).normalized()


static func en_mapa(d: Vector3) -> Vector2:
	var lon := atan2(d.x, d.z)
	var lat := asin(clampf(d.y, -1.0, 1.0))
	return Vector2(0.5 + lon / TAU, 0.5 - lat / PI)


static func dir_de_mapa(p: Vector2) -> Vector3:
	var lon := (p.x - 0.5) * TAU
	var lat := (0.5 - p.y) * PI
	return Vector3(sin(lon) * cos(lat), sin(lat), cos(lon) * cos(lat))


func _clave(pid: String) -> String:
	if not _zona:
		return pid
	return "%s|%d|%d|%d" % [pid, int(_centro.x * 400), int(_centro.y * 400), int(_centro.z * 400)]


## El centro de la zona: donde esta uno si esta en ese planeta; si no, el ultimo hito descubierto alli.
func _pon_centro(pid: String) -> void:
	var pl := _nodo_planeta(pid)
	var nave: Node3D = main.local_ship_node if main else null
	if pl and nave and pid == _planeta_actual():
		_centro = (pl.global_basis.inverse() * (nave.global_position - pl.global_position)).normalized()
		return
	var ids := _de_aqui()
	if not ids.is_empty():
		var e: Dictionary = _cuaderno()[ids[0]]
		_centro = Vector3(float(e.get("nx", 0)), float(e.get("ny", 1)), float(e.get("nz", 0))).normalized()
	else:
		_centro = Vector3.UP


func _pide_textura(pid: String) -> void:
	if _texturas.has(_clave(pid)) or _tarea != -1:
		return
	var n := _nodo_planeta(pid)
	if n == null:
		return
	var surf = n.get("planet_surface")
	var linea := float(surf.get("_linea_nieve")) if surf else 0.7
	_datos_tarea = [float(n.get("terrain_seed")), float(n.get("sea_level")), float(n.planet_radius), linea]
	_datos_tarea.append_array([_zona, _centro])
	_planeta_tarea = pid
	_clave_tarea = _clave(pid)
	_tarea = WorkerThreadPool.add_task(_calcula_textura, true, "Mapa del cuaderno")


func _calcula_textura() -> void:
	var semilla: float = _datos_tarea[0]
	var mar: float = _datos_tarea[1]
	var radio: float = _datos_tarea[2]
	var linea: float = _datos_tarea[3]
	var zona: bool = _datos_tarea[4]
	var centro: Vector3 = _datos_tarea[5]
	var img := Image.create(MAPA_W, MAPA_H, false, Image.FORMAT_RGB8)
	for y in range(MAPA_H):
		for x in range(MAPA_W):
			var q := Vector2((x + 0.5) / MAPA_W, (y + 0.5) / MAPA_H)
			var d := dir_de_zona(q, centro, radio) if zona else dir_de_mapa(q)
			var b: Dictionary = AMB.clasifica(d, semilla, mar, radio, linea)
			var col := Color(0.20, 0.33, 0.17)
			if float(b["agua"]) > 0.5:
				var e := PT.elevation(d, semilla, radio)
				col = Color(0.06, 0.16, 0.32).lerp(Color(0.12, 0.32, 0.48), clampf(1.0 - (mar - e) * 6.0, 0.0, 1.0))
			elif float(b["nieve"]) > 0.5:
				col = Color(0.82, 0.86, 0.9)
			elif float(b["roca"]) > 0.5:
				col = Color(0.42, 0.38, 0.34)
			elif float(b["desierto"]) > 0.5:
				col = Color(0.62, 0.5, 0.32)
			img.set_pixel(x, y, col)
	_img_tarea = img


func _process(_delta: float) -> void:
	if _tarea != -1 and WorkerThreadPool.is_task_completed(_tarea):
		WorkerThreadPool.wait_for_task_completion(_tarea)
		_tarea = -1
		if _img_tarea:
			_texturas[_clave_tarea] = ImageTexture.create_from_image(_img_tarea)
			_img_tarea = null
		_mapa.queue_redraw()
		if not _texturas.has(_clave(_planeta)):
			_pide_textura(_planeta)


func _rect_mapa() -> Rect2:
	var s := _mapa.size
	var w := minf(s.x, s.y * 2.0)
	var h := w * 0.5
	return Rect2(Vector2((s.x - w) * 0.5, 0.0), Vector2(w, h))


func _dibuja_mapa() -> void:
	var r := _rect_mapa()
	if _texturas.has(_clave(_planeta)):
		_mapa.draw_texture_rect(_texturas[_clave(_planeta)], r, false)
	else:
		_mapa.draw_rect(r, Color(0.08, 0.1, 0.13))
		_mapa.draw_string(ThemeDB.fallback_font, r.get_center() - Vector2(90, 0), tr("Trazando el mapa…"), HORIZONTAL_ALIGNMENT_LEFT, -1, 16,
			Color(1, 1, 1, 0.6))
	# reticula: de 30 grados en el planeta, de 5 km en la zona
	var cols := 10 if _zona else 12
	var filas := 5 if _zona else 6
	for i in range(1, cols):
		var x := r.position.x + r.size.x * i / float(cols)
		_mapa.draw_line(Vector2(x, r.position.y), Vector2(x, r.end.y), Color(1, 1, 1, 0.07), 1.0)
	for j in range(1, filas):
		var y := r.position.y + r.size.y * j / float(filas)
		_mapa.draw_line(Vector2(r.position.x, y), Vector2(r.end.x, y), Color(1, 1, 1, 0.07 if (j != 3 or _zona) else 0.15), 1.0)
	if _zona:
		_mapa.draw_string(ThemeDB.fallback_font, r.position + Vector2(8, r.size.y - 10), tr("5 km entre líneas · N arriba"),
			HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(1, 1, 1, 0.7))
	_mapa.draw_rect(r, Color(0.3, 0.8, 1.0, 0.5), false, 1.5)
	var fuente := ThemeDB.fallback_font
	# los caminos (CaminosPlaneta.gd) y sus pueblos
	var pl_n := _nodo_planeta(_planeta)
	var cam_n: Node = pl_n.planet_caminos if pl_n and pl_n.get("planet_caminos") != null else null
	if cam_n and is_instance_valid(cam_n) and not cam_n.tramos.is_empty():
		var col_c := Color(0.95, 0.78, 0.45, 0.85)
		for t in cam_n.tramos:
			var pts: PackedVector3Array = t["pts"]
			var prev := Vector2.INF
			var paso := 1 if _zona else 4
			var i := 0
			while i < pts.size():
				var q := r.position + _en(pts[i]) * r.size
				# Sin unir los dos bordes del mapa del planeta (la costura de la longitud).
				if prev != Vector2.INF and prev.distance_to(q) < r.size.x * 0.3 and (r.has_point(q) or r.has_point(prev)):
					_mapa.draw_line(prev, q, Color(0, 0, 0, 0.5), 3.0)
					_mapa.draw_line(prev, q, col_c, 1.6 if _zona else 1.0)
				prev = q
				i = i + paso if i + paso < pts.size() or i == pts.size() - 1 else pts.size() - 1
		for n in cam_n.nodos:
			if str(n.get("tipo", "")) != "pueblo" and str(n.get("tipo", "")) != "muelle":
				continue
			var q := r.position + _en(n["d"]) * r.size
			if r.has_point(q):
				_mapa.draw_rect(Rect2(q - Vector2(3, 3), Vector2(6, 6)), col_c)
				if _zona:
					_mapa.draw_string(fuente, q + Vector2(6, -4), str(n.get("nombre", "")), HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(col_c, 0.9))
	# ciudades
	var red := get_node_or_null("/root/NetworkManager")
	if red and red.has_method("get_cities_for_planet"):
		for c in red.get_cities_for_planet(_planeta):
			if c is Dictionary:
				var p := r.position + _en(Vector3(float(c.get("nx", 0)), float(c.get("ny", 1)), float(c.get("nz", 0))).normalized()) * r.size
				if not r.grow(4).has_point(p):
					continue
				_mapa.draw_colored_polygon(PackedVector2Array([p + Vector2(0, -6), p + Vector2(6, 0), p + Vector2(0, 6), p + Vector2(-6, 0)]),
					Color(1, 1, 1, 0.9))
				_mapa.draw_string(fuente, p + Vector2(9, 4), str(c.get("name", "")), HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(1, 1, 1, 0.85))
	# los hitos
	var cu := _cuaderno()
	for id in _de_aqui():
		var e: Dictionary = cu[id]
		var k := str(e.get("k", ""))
		var p := r.position + _en(Vector3(float(e.get("nx", 0)), float(e.get("ny", 1)), float(e.get("nz", 0))).normalized()) * r.size
		if not r.grow(4).has_point(p):
			continue
		var col: Color = COLOR_KIT.get(k, Color.WHITE)
		if _filtro != "" and k != _filtro:
			col = Color(col, 0.2)
		# Un rumor es una zona: su circulo (en la vista de la zona, a escala; en el planeta, un aro fijo)
		if k == "rumor":
			var rad := float(e.get("radio", 3000.0)) / (2.0 * ZONA_W) * r.size.x if _zona else 9.0
			_mapa.draw_circle(p, rad, Color(col, col.a * 0.12))
			_mapa.draw_arc(p, rad, 0.0, TAU, 32, Color(col, col.a * 0.8), 1.5)
		_mapa.draw_circle(p, 4.5, Color(0, 0, 0, col.a * 0.7))
		_mapa.draw_circle(p, 3.5, col)
		if bool(e.get("primero", false)):
			_mapa.draw_arc(p, 6.5, 0.0, TAU, 14, Color(1.0, 0.82, 0.3, col.a), 1.5)
		if id == _elegido:
			_mapa.draw_arc(p, 11.0, 0.0, TAU, 20, Color.WHITE, 2.0)
			_mapa.draw_string(fuente, p + Vector2(13, -8), Idioma.traduce(str(e.get("nm", ""))), HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color.WHITE)
	# uno mismo
	var pl := _nodo_planeta(_planeta)
	var nave: Node3D = main.local_ship_node if main else null
	if pl and nave:
		var d := (nave.global_position - pl.global_position).normalized()
		d = (pl.global_basis.inverse() * d).normalized()
		var p := r.position + _en(d) * r.size
		_mapa.draw_colored_polygon(PackedVector2Array([p + Vector2(0, -8), p + Vector2(6, 6), p + Vector2(-6, 6)]), Color(0.3, 1.0, 0.5))
		_mapa.draw_string(fuente, p + Vector2(9, 12), tr("Tú"), HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(0.3, 1.0, 0.5))


func _clic_mapa(ev: InputEvent) -> void:
	if not (ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT):
		return
	var r := _rect_mapa()
	var cu := _cuaderno()
	var mejor := ""
	var md := 14.0
	for id in _ids:
		var e: Dictionary = cu[id]
		var p := r.position + _en(Vector3(float(e.get("nx", 0)), float(e.get("ny", 1)), float(e.get("nz", 0))).normalized()) * r.size
		var dd := p.distance_to(ev.position)
		if dd < md:
			md = dd
			mejor = id
	if mejor != "":
		_elige(mejor)
