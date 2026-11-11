extends PanelContainer

# PINTURA DE LA NAVE (las libreas)
#
# Se abre desde el mercado de un astillero (CityMarket, boton "Pintura"). A
# la izquierda las libreas del catalogo (server/pinturas.js); a la derecha
# la nave girando con la que se elija. Elegir una tambien la PRUEBA en la
# nave de verdad (solo en este cliente: ShipController.prueba_pintura) hasta
# cerrar. Se compra una vez y luego se cambia gratis entre las tuyas. El
# precio, si es tuya y si se puede, lo decide el servidor.
#
# Panel aparte y no dentro de CityMarket: aquel se rehace entero cada vez
# que cambian los creditos, el combustible o el daño, y se llevaria el visor.

const MODELO := "res://assets/naves/freelancer_max.glb"

var _lista: VBoxContainer
var _creditos: Label
var _nombre: Label
var _boton: Button
var _aviso: Label
var _aviso_t := 0.0
var _modelo: Node3D = null
var _elegida := ""
var _creditos_n := 0


func _ready() -> void:
	# Modal (UIStyle): con el panel abierto las letras y el gamepad son suyos (Gamepad.gd, fase 3).
	UIStyle.modal(self)
	name = "PinturaPanel"
	visible = false
	anchor_left = 0.5
	anchor_right = 0.5
	anchor_top = 0.5
	anchor_bottom = 0.5
	offset_left = -430
	offset_right = 430
	offset_top = -290
	offset_bottom = 290
	var margen := MarginContainer.new()
	for lado in ["left", "right", "top", "bottom"]:
		margen.add_theme_constant_override("margin_" + lado, 14)
	add_child(margen)
	var caja := VBoxContainer.new()
	caja.add_theme_constant_override("separation", 8)
	margen.add_child(caja)

	var cab := HBoxContainer.new()
	caja.add_child(cab)
	var titulo := Label.new()
	titulo.text = "Pintura — Cendal Laborer"
	titulo.add_theme_font_size_override("font_size", 20)
	titulo.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cab.add_child(titulo)
	_creditos = Label.new()
	_creditos.add_theme_font_size_override("font_size", 15)
	cab.add_child(_creditos)
	var cerrar := Button.new()
	cerrar.text = "Cerrar"
	cerrar.pressed.connect(func(): visible = false)
	cab.add_child(cerrar)
	var nota := Label.new()
	nota.text = "Una librea se compra una vez; cambiar entre las tuyas es gratis (aquí, en el astillero)."
	nota.add_theme_font_size_override("font_size", 13)
	nota.modulate = Color(1, 1, 1, 0.7)
	caja.add_child(nota)

	var cuerpo := HBoxContainer.new()
	cuerpo.size_flags_vertical = Control.SIZE_EXPAND_FILL
	cuerpo.add_theme_constant_override("separation", 12)
	caja.add_child(cuerpo)
	var sc := ScrollContainer.new()
	sc.custom_minimum_size = Vector2(300, 0)
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	cuerpo.add_child(sc)
	_lista = VBoxContainer.new()
	_lista.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_lista.add_theme_constant_override("separation", 4)
	sc.add_child(_lista)

	var derecha := VBoxContainer.new()
	derecha.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cuerpo.add_child(derecha)
	derecha.add_child(_crea_visor())
	var pie := HBoxContainer.new()
	derecha.add_child(pie)
	_nombre = Label.new()
	_nombre.add_theme_font_size_override("font_size", 16)
	_nombre.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pie.add_child(_nombre)
	_boton = Button.new()
	_boton.pressed.connect(_al_boton)
	pie.add_child(_boton)
	_aviso = Label.new()
	_aviso.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_aviso.add_theme_font_size_override("font_size", 14)
	_aviso.visible = false
	caja.add_child(_aviso)

	NetworkManager.pinturas_cambio.connect(_pinta)
	NetworkManager.pinturas_catalogo.connect(_pinta)
	NetworkManager.pintura_result.connect(_al_resultado)
	visibility_changed.connect(_al_cambiar_visible)
	tree_exiting.connect(func(): _prueba(""))


# La nave en su propio mundo: luz, fondo y camara fijos; la nave gira.
func _crea_visor() -> Control:
	var cont := SubViewportContainer.new()
	cont.stretch = true
	cont.custom_minimum_size = Vector2(500, 380)
	cont.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var vp := SubViewport.new()
	vp.own_world_3d = true
	vp.msaa_3d = Viewport.MSAA_4X
	cont.add_child(vp)
	var entorno := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.06, 0.07, 0.09)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.55, 0.6, 0.7)
	env.ambient_light_energy = 0.6
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	entorno.environment = env
	vp.add_child(entorno)
	var sol := DirectionalLight3D.new()
	sol.rotation_degrees = Vector3(-40.0, 35.0, 0.0)
	sol.light_energy = 1.6
	vp.add_child(sol)
	var contra := DirectionalLight3D.new()
	contra.rotation_degrees = Vector3(-20.0, 200.0, 0.0)
	contra.light_energy = 0.5
	contra.light_color = Color(0.7, 0.8, 1.0)
	vp.add_child(contra)
	var cam := Camera3D.new()
	cam.fov = 40.0
	cam.position = Vector3(0.0, 20.0, 74.0)
	vp.add_child(cam)
	cam.look_at_from_position(cam.position, Vector3(0.0, 0.0, 0.0))
	if ResourceLoader.exists(MODELO):
		var escena := load(MODELO) as PackedScene
		if escena:
			_modelo = escena.instantiate() as Node3D
			PinturaNave.aplica(_modelo)
			# Centrada: el .glb va de z -18 a +23 (la rampa por detras).
			var giro := Node3D.new()
			giro.name = "Giro"
			vp.add_child(giro)
			_modelo.position = Vector3(0.0, -3.0, -2.5)
			giro.add_child(_modelo)
	return cont


func _process(delta: float) -> void:
	if visible and _modelo and is_instance_valid(_modelo):
		(_modelo.get_parent() as Node3D).rotate_y(delta * 0.35)
	if _aviso_t > 0.0:
		_aviso_t -= delta
		if _aviso_t <= 0.0:
			_aviso.visible = false


func abre(creditos: int) -> void:
	_creditos_n = creditos
	_elegida = NetworkManager.pintura_puesta
	visible = true
	var n := _nave_propia()
	if n and "matricula" in n and _modelo:
		PinturaNave.pon_matricula(_modelo, str(n.matricula))
	_pinta()


func alterna(creditos: int) -> void:
	if visible:
		visible = false
	else:
		abre(creditos)


func _nave_propia() -> Node:
	var main := get_tree().current_scene
	if main and "local_ship_node" in main:
		var n = main.get("local_ship_node")
		if n != null and is_instance_valid(n) and n.has_method("prueba_pintura"):
			return n
	return null


func _prueba(id: String) -> void:
	var n := _nave_propia()
	if n:
		n.prueba_pintura(id)


func _al_cambiar_visible() -> void:
	if not visible:
		_prueba("")


# El panel vive en el HUD: si el mercado se cierra (despegar, salir de la
# terminal), este tambien.
func cierra() -> void:
	visible = false


func _ids() -> Array:
	var ids: Array = [""]
	var cat := PinturaNave.catalogo
	var resto: Array = cat.keys()
	resto.sort_custom(func(a, b): return int(cat[a].get("precio", 0)) < int(cat[b].get("precio", 0)))
	ids.append_array(resto)
	return ids


func _nombre_de(id: String) -> String:
	return "De serie" if id == "" else str(PinturaNave.catalogo.get(id, {}).get("nombre", id))


func _pinta() -> void:
	if _lista == null:
		return
	_creditos.text = tr("%d cr") % _creditos_n
	for h in _lista.get_children():
		_lista.remove_child(h)
		h.queue_free()
	for id in _ids():
		_lista.add_child(_fila(id))
	_elige(_elegida, false)


func _muestra(color: Array) -> ColorRect:
	var r := ColorRect.new()
	r.custom_minimum_size = Vector2(18, 18)
	if color.size() >= 3:
		r.color = Color(float(color[0]), float(color[1]), float(color[2])).linear_to_srgb()
	return r


func _fila(id: String) -> Control:
	var b := Button.new()
	b.toggle_mode = true
	b.button_pressed = id == _elegida
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.custom_minimum_size = Vector2(0, 34)
	var fila := HBoxContainer.new()
	fila.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fila.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	fila.offset_left = 8
	fila.offset_right = -8
	fila.add_theme_constant_override("separation", 6)
	b.add_child(fila)
	var canales := PinturaNave.librea(id) if id != "" else {
		"primario": [0.55, 0.56, 0.575], "secundario": [0.22, 0.23, 0.245]}
	for c in ["primario", "secundario"]:
		var m := _muestra(canales.get(c, []))
		m.mouse_filter = Control.MOUSE_FILTER_IGNORE
		fila.add_child(m)
	var n := Label.new()
	n.text = _nombre_de(id)
	n.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	n.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	fila.add_child(n)
	var p := Label.new()
	p.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	if id == NetworkManager.pintura_puesta:
		p.text = "puesta"
		p.modulate = Color(0.6, 1.0, 0.6)
	elif NetworkManager.tiene_pintura(id):
		p.text = "tuya"
		p.modulate = Color(0.7, 0.85, 1.0)
	else:
		p.text = tr("%d cr") % int(PinturaNave.catalogo.get(id, {}).get("precio", 0))
	fila.add_child(p)
	b.pressed.connect(_elige.bind(id))
	return b


func _elige(id: String, probar := true) -> void:
	_elegida = id
	for b in _lista.get_children():
		if b is Button:
			(b as Button).set_pressed_no_signal(b.get_index() == _ids().find(id))
	if _modelo:
		PinturaNave.pinta(_modelo, PinturaNave.librea(id))
	if probar:
		_prueba(id)
	_nombre.text = _nombre_de(id)
	var precio := int(PinturaNave.catalogo.get(id, {}).get("precio", 0))
	if id == NetworkManager.pintura_puesta:
		_boton.text = "Es la que llevas"
		_boton.disabled = true
	elif NetworkManager.tiene_pintura(id):
		_boton.text = "Ponérmela"
		_boton.disabled = false
	else:
		_boton.text = tr("Comprar · %d cr") % precio
		_boton.disabled = _creditos_n < precio


func _al_boton() -> void:
	if NetworkManager.tiene_pintura(_elegida):
		NetworkManager.send_pintura_pon(_elegida)
	else:
		NetworkManager.send_pintura_compra(_elegida)


const MOTIVOS := {
	"no_estas_en_astillero": "Solo en un astillero.",
	"sin_creditos": "No te llega el dinero.",
	"ya_la_tienes": "Ya es tuya.",
	"no_es_tuya": "Primero hay que comprarla.",
	"nave_sin_libreas": "Esta nave no se puede pintar.",
	"librea_desconocida": "Esa librea ya no existe.",
}


func _al_resultado(data: Dictionary) -> void:
	_creditos_n = int(data.get("credits", _creditos_n))
	if bool(data.get("ok", false)):
		if str(data.get("orden", "")) == "compra":
			_avisa(tr("Comprada: %s (%d cr). Ya puedes ponértela.") % [_nombre_de(str(data.get("id", ""))),
				int(data.get("coste", 0))], Color(0.6, 1.0, 0.6))
		else:
			_avisa(tr("Pintada con %s.") % _nombre_de(str(data.get("id", ""))), Color(0.6, 1.0, 0.6))
	else:
		_avisa(str(MOTIVOS.get(str(data.get("motivo", "")), "No se pudo.")), Color(1.0, 0.6, 0.5))
	_pinta()


func _avisa(texto: String, color: Color) -> void:
	_aviso.text = texto
	_aviso.modulate = color
	_aviso.visible = true
	_aviso_t = 4.0
