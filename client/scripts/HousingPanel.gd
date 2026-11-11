extends PanelContainer

# ============================================================
#  PANEL DE VIVIENDA
#
#  Se abre a mano, con [V], caminando por la superficie de un planeta
#  -no hace falta estar cerca de nada: una parcela puede ser cualquier
#  punto del planeta-. El sitio es el que hay bajo los pies, o el que se
#  elija DESDE ARRIBA (ColocarCasa.gd: vista cenital, con giro), que queda
#  en NetworkManager.sitio_casa. El panel NO decide si el sitio vale: eso lo dice
#  el servidor en cada respuesta a c_housing_preview, con las mismas
#  coordenadas que usaria para vender. Aqui solo se enseña lo que
#  contesta y se pide confirmacion para comprar.
#
#  Igual que CityMarket: un mando a distancia, no una autoridad.
# ============================================================

const BORDE := 18.0
const ANCHO := 380.0
const REFRESCO := 1.2
const VistaPrevia := preload("res://scripts/DecoVistaPrevia.gd")

var _titulo: Label
var _estado: Label
var _pie: Label
var _btn_reclamar: Button
var _chk_reaparecer: CheckButton
var _estilo_opt: OptionButton
var _estilo_desc: Label
var _vista: Control
var _btn_cambiar: Button
var _btn_mudar: Button
var _btn_eliminar: Button
var _btn_cenital: Button
var _sitio_lbl: Label
var _btn_pies: Button
# Obra (la casa hecha a mano, [J]): llaves para que otros construyan, y desmontarlo todo.
var _caja_obra: VBoxContainer
var _llave_nombre: LineEdit
var _llaves_lista: VBoxContainer
var _btn_desmontar: Button
# Se esta escondiendo para ir a la vista cenital: no hay que olvidar el sitio.
var _yendo_cenital := false
# Mudar y derribar piden confirmacion: el primer clic arma el boton y el segundo, si llega antes de
# CONFIRMA_S, lo hace. Derribar no tiene vuelta atras.
const CONFIRMA_S := 4.0
var _armado := ""
var _armado_t := 0.0
var _mudanza_ok := false
var _coste_mudanza := 0
# Lo que dice el servidor: el cliente solo ve las casas del sistema en el que esta, y la tuya puede
# estar en otro. Sin esto saldria «Reclamar» (y el servidor lo rechaza) en vez de «Mudar».
var _tiene_casa_srv := false
var _casa_donde := ""
var _creditos := 0
var _estilo_sel := "basica"
var _coste_sel := 0
var _poniendo := false
var _aviso: Label
var _aviso_timer: float = 0.0
var _reloj_refresco: float = 0.0

var _ultimo_ok: bool = false


func _ready() -> void:
	# Modal (UIStyle): con el panel abierto las letras y el gamepad son suyos (Gamepad.gd, fase 3).
	UIStyle.modal(self)
	name = "HousingPanel"
	visible = false
	anchor_left = 1.0
	anchor_right = 1.0
	anchor_top = 0.0
	anchor_bottom = 0.0
	offset_left = -ANCHO - BORDE
	offset_right = -BORDE
	offset_top = BORDE
	grow_horizontal = Control.GROW_DIRECTION_BEGIN

	var margen := MarginContainer.new()
	margen.add_theme_constant_override("margin_left", 14)
	margen.add_theme_constant_override("margin_right", 14)
	margen.add_theme_constant_override("margin_top", 10)
	margen.add_theme_constant_override("margin_bottom", 12)
	add_child(margen)

	var caja := VBoxContainer.new()
	caja.add_theme_constant_override("separation", 6)
	margen.add_child(caja)

	_titulo = Label.new()
	_titulo.text = "🏠 Vivienda"
	_titulo.add_theme_font_size_override("font_size", 20)
	caja.add_child(_titulo)

	_estado = Label.new()
	_estado.add_theme_font_size_override("font_size", 13)
	_estado.add_theme_color_override("font_color", Color(0.72, 0.78, 0.88))
	_estado.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_estado.custom_minimum_size = Vector2(ANCHO - 28, 0)
	caja.add_child(_estado)

	caja.add_child(HSeparator.new())

	_pie = Label.new()
	_pie.add_theme_font_size_override("font_size", 14)
	caja.add_child(_pie)

	# Estilo de la casa: se elige al reclamar y se puede cambiar despues. Lo que cambia es el
	# aspecto por fuera y por dentro; el tamaño y el sitio de los muebles, no.
	_estilo_opt = OptionButton.new()
	_estilo_opt.item_selected.connect(_al_elegir_estilo)
	caja.add_child(_estilo_opt)
	_vista = VistaPrevia.new()
	_vista.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	caja.add_child(_vista)
	_estilo_desc = Label.new()
	_estilo_desc.add_theme_font_size_override("font_size", 12)
	_estilo_desc.add_theme_color_override("font_color", Color(0.72, 0.78, 0.88))
	_estilo_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_estilo_desc.custom_minimum_size = Vector2(ANCHO - 28, 0)
	caja.add_child(_estilo_desc)

	# El sitio: bajo los pies, o elegido desde arriba con su giro.
	_sitio_lbl = Label.new()
	_sitio_lbl.add_theme_font_size_override("font_size", 13)
	_sitio_lbl.add_theme_color_override("font_color", Color(1.0, 0.86, 0.5))
	_sitio_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_sitio_lbl.custom_minimum_size = Vector2(ANCHO - 28, 0)
	caja.add_child(_sitio_lbl)
	var fila_sitio := HBoxContainer.new()
	caja.add_child(fila_sitio)
	_btn_cenital = Button.new()
	_btn_cenital.text = "🗺 Elegir el sitio desde arriba"
	_btn_cenital.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_btn_cenital.pressed.connect(_a_cenital)
	fila_sitio.add_child(_btn_cenital)
	_btn_pies = Button.new()
	_btn_pies.text = "📍 Bajo mis pies"
	_btn_pies.tooltip_text = "Olvidar el sitio elegido y usar el que hay bajo tus pies"
	_btn_pies.pressed.connect(func():
		NetworkManager.sitio_casa = {}
		_pinta_sitio()
		_reloj_refresco = 0.0)
	fila_sitio.add_child(_btn_pies)

	_btn_reclamar = Button.new()
	_btn_reclamar.text = "Reclamar esta parcela"
	_btn_reclamar.disabled = true
	_btn_reclamar.pressed.connect(func(): NetworkManager.send_claim_housing(_estilo_sel))
	caja.add_child(_btn_reclamar)

	_btn_cambiar = Button.new()
	_btn_cambiar.text = "Cambiar el estilo de mi casa"
	_btn_cambiar.visible = false
	_btn_cambiar.pressed.connect(func(): NetworkManager.send_home_style(_estilo_sel))
	caja.add_child(_btn_cambiar)

	_btn_mudar = Button.new()
	_btn_mudar.visible = false
	_btn_mudar.pressed.connect(func(): _pulsa("mudar"))
	caja.add_child(_btn_mudar)

	_btn_eliminar = Button.new()
	_btn_eliminar.visible = false
	_btn_eliminar.add_theme_color_override("font_color", Color(1.0, 0.62, 0.55))
	_btn_eliminar.pressed.connect(func(): _pulsa("eliminar"))
	caja.add_child(_btn_eliminar)

	_caja_obra = VBoxContainer.new()
	_caja_obra.visible = false
	caja.add_child(_caja_obra)
	_caja_obra.add_child(HSeparator.new())
	var et_obra := Label.new()
	et_obra.text = "🏗 Obra  ·  [J] para construir"
	_caja_obra.add_child(et_obra)
	var fila_llave := HBoxContainer.new()
	_caja_obra.add_child(fila_llave)
	_llave_nombre = LineEdit.new()
	_llave_nombre.placeholder_text = "Piloto conectado…"
	_llave_nombre.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	fila_llave.add_child(_llave_nombre)
	var dar := Button.new()
	dar.text = "Dar llave"
	dar.pressed.connect(func():
		if _llave_nombre.text.strip_edges() != "":
			NetworkManager.send_obra_llave(_llave_nombre.text.strip_edges())
			_llave_nombre.text = "")
	fila_llave.add_child(dar)
	var esc := Button.new()
	esc.text = "Dar llave a mi escuadrón"
	esc.pressed.connect(func(): NetworkManager.send_obra_llave("", true))
	_caja_obra.add_child(esc)
	_llaves_lista = VBoxContainer.new()
	_caja_obra.add_child(_llaves_lista)
	_btn_desmontar = Button.new()
	_btn_desmontar.add_theme_color_override("font_color", Color(1.0, 0.62, 0.55))
	_btn_desmontar.pressed.connect(func(): _pulsa("desmontar"))
	_caja_obra.add_child(_btn_desmontar)

	_chk_reaparecer = CheckButton.new()
	_chk_reaparecer.text = "Reaparecer en mi casa al morir"
	_chk_reaparecer.visible = false
	_chk_reaparecer.toggled.connect(func(v):
		if not _poniendo:
			NetworkManager.send_home_respawn(v))
	caja.add_child(_chk_reaparecer)

	_aviso = Label.new()
	_aviso.add_theme_font_size_override("font_size", 13)
	_aviso.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_aviso.custom_minimum_size = Vector2(ANCHO - 28, 0)
	_aviso.visible = false
	caja.add_child(_aviso)

	# Al cerrarse por la via que sea (tecla, o solo tras reclamar), el piloto vuelve a mirar con el raton.
	visibility_changed.connect(func():
		# Cerrado a mano, el sitio elegido se olvida; camino de la vista cenital, no.
		if not visible and not _yendo_cenital:
			NetworkManager.sitio_casa = {}
		if not visible and not _yendo_cenital and DisplayServer.get_name() != "headless" and _piloto() != null:
			_raton_libre(false))
	NetworkManager.housing_preview.connect(_al_preview)
	NetworkManager.housing_result.connect(_al_resultado)
	NetworkManager.housing_style_result.connect(_al_resultado_estilo)
	NetworkManager.home_respawn.connect(func(_i): _refresca_casilla())
	NetworkManager.obra_llaves.connect(func(info):
		if not bool(info.get("ok", false)):
			_muestra(_motivo_legible(str(info.get("motivo", ""))), false)
		elif int(info.get("dadas", 0)) > 0:
			_muestra("Llave de obra dada.", true)
		_pinta_obra())
	NetworkManager.obra_result.connect(func(info):
		if str(info.get("op", "")) == "desmontar" and visible:
			_muestra("Obra desmontada: el material que cabía ha vuelto al almacén." if bool(info.get("ok", false))
				else _motivo_legible(str(info.get("motivo", ""))), bool(info.get("ok", false)))
		_pinta_obra())


func _process(delta: float) -> void:
	if _aviso_timer > 0.0:
		_aviso_timer -= delta
		if _aviso_timer <= 0.0:
			_aviso.visible = false
	if not visible:
		return
	if _armado != "":
		_armado_t -= delta
		if _armado_t <= 0.0:
			_armado = ""
			_pinta_modo(_creditos)
	# Con el panel abierto el raton es del panel. Otros (el modo decoracion, el propio piloto al
	# hacer clic fuera) lo recapturaban y no habia forma de pulsar nada.
	if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and DisplayServer.get_name() != "headless":
		_raton_libre(true)
	_reloj_refresco -= delta
	if _reloj_refresco <= 0.0:
		_reloj_refresco = REFRESCO
		NetworkManager.send_housing_preview(_estilo_sel)


# Lo llama HangarInterior al presionar [V] caminando por la superficie.
func open_terminal(_custom_title: String = "") -> void:
	visible = !visible
	_armado = ""
	if DisplayServer.get_name() != "headless":
		_raton_libre(visible)
	if not visible:
		_vista.limpia()
	if visible:
		_estado.text = "Consultando el terreno bajo tus pies…"
		_btn_reclamar.disabled = true
		_reloj_refresco = 0.0
		_refresca_casilla()
		_rellena_estilos()
		_pinta_sitio()


# A la vista cenital (ColocarCasa.gd, la crea HangarInterior al desembarcar): el
# panel se esconde y vuelve solo con vuelve_de_cenital().
func _a_cenital() -> void:
	var colocar := get_tree().get_first_node_in_group("colocar_casa")
	if colocar == null or not colocar.has_method("abre"):
		_muestra("Solo se puede caminando por la superficie de un planeta.", false)
		return
	_yendo_cenital = true
	visible = false
	_vista.limpia()
	colocar.abre(_estilo_sel)
	if not bool(colocar.get("activo")):
		vuelve_de_cenital()


func vuelve_de_cenital() -> void:
	_yendo_cenital = false
	if not visible:
		open_terminal()
	_pinta_sitio()


func _pinta_sitio() -> void:
	var s: Dictionary = NetworkManager.sitio_casa
	_btn_pies.visible = not s.is_empty()
	if s.is_empty():
		_sitio_lbl.text = "📍 Sitio: bajo tus pies. Desde arriba puedes elegirlo con precisión y girar la casa."
	else:
		_sitio_lbl.text = tr("🗺 Sitio elegido desde arriba · giro %d°") % int(round(rad_to_deg(float(s.get("giro", 0.0)))))
	_pinta_modo(_creditos)


# Llena el desplegable con los estilos que ofrece el servidor, conservando el elegido.
func _rellena_estilos() -> void:
	var lista: Array = NetworkManager.estilos_casa
	if lista.is_empty():
		return
	_estilo_opt.clear()
	var idx_sel := 0
	for i in range(lista.size()):
		var e: Dictionary = lista[i]
		var nombre := str(e["nombre"])
		# Las variantes de un estilo llevan delante el nombre de su familia, para agruparlas en la lista.
		if str(e["id"]) != str(e.get("familia", e["id"])):
			nombre = tr("%s · %s") % [str(e["familia"]).capitalize(), nombre]
		_estilo_opt.add_item(tr("%s   (+%s)") % [nombre, _miles(int(e.get("extra", 0)))] if int(e.get("extra", 0)) > 0 else nombre)
		_estilo_opt.set_item_metadata(i, str(e["id"]))
		if str(e["id"]) == _estilo_sel:
			idx_sel = i
	_estilo_opt.select(idx_sel)
	_al_elegir_estilo(idx_sel)


func _al_elegir_estilo(i: int) -> void:
	var lista: Array = NetworkManager.estilos_casa
	if i < 0 or i >= lista.size():
		return
	var e: Dictionary = lista[i]
	_estilo_sel = str(e["id"])
	_estilo_desc.text = str(e.get("descripcion", ""))
	# Vista previa 3D de la cascara; la basica no tiene modelo aparte.
	var ruta := "res://assets/casas/%s.glb" % _estilo_sel
	if _estilo_sel != "basica" and ResourceLoader.exists(ruta):
		_vista.muestra(ruta)
	else:
		_vista.limpia()
	_reloj_refresco = 0.0   # pide el precio del estilo elegido
	_pinta_modo(-1)


# El piloto que camina ahora (desembarcado en campo abierto o en el hangar de una ciudad), o null.
func _piloto() -> Node:
	var main := get_node_or_null("/root/Main")
	if main == null:
		return null
	var hg = main.get("current_hangar_node")
	if hg != null and is_instance_valid(hg) and hg.get("fps_pilot") != null and is_instance_valid(hg.get("fps_pilot")):
		return hg.get("fps_pilot")
	var modo = main.get("modo_a_pie")
	if modo != null and is_instance_valid(modo) and modo.get("piloto") != null and is_instance_valid(modo.get("piloto")):
		return modo.get("piloto")
	return null


# Suelta (o recoge) el raton por el piloto, para que deje tambien de mirar con el; sin piloto, a pelo.
func _raton_libre(libre: bool) -> void:
	var p := _piloto()
	if p != null and p.has_method("_capture_mouse"):
		p._capture_mouse(not libre)
	else:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if libre else Input.MOUSE_MODE_CAPTURED


# Mudar / eliminar: primer clic arma, segundo clic hace.
func _pulsa(que: String) -> void:
	if _armado != que:
		_armado = que
		_armado_t = CONFIRMA_S
		_pinta_modo(_creditos)
		return
	_armado = ""
	if que == "mudar":
		NetworkManager.send_housing_move()
	elif que == "desmontar":
		NetworkManager.send_obra_desmontar()
	else:
		NetworkManager.send_housing_delete()
	_pinta_modo(_creditos)


# Con casa: se puede CAMBIAR el estilo, MUDARLA aqui o derribarla. Sin ella: se reclama la parcela
# con el estilo elegido.
func _pinta_modo(creditos: int) -> void:
	var mia := NetworkManager.mi_casa()
	var tiene := not mia.is_empty() or _tiene_casa_srv
	_btn_reclamar.visible = not tiene
	# El estilo se cambia junto a la casa: con ella en otro sistema no hay boton.
	_btn_cambiar.visible = not mia.is_empty()
	_btn_mudar.visible = tiene
	_btn_eliminar.visible = tiene
	if tiene:
		var puede := _mudanza_ok and (creditos < 0 or creditos >= _coste_mudanza)
		var donde := "al sitio elegido" if not NetworkManager.sitio_casa.is_empty() else "aquí"
		_btn_mudar.text = (tr("¿Seguro? Pulsa otra vez para mudar tu casa %s") % donde if _armado == "mudar"
			else tr("Mudar mi casa %s (%s créditos)") % [donde, _miles(_coste_mudanza)])
		_btn_mudar.disabled = not puede
		_btn_eliminar.text = ("¿Seguro? Pulsa otra vez: se derriba y no se devuelve el dinero" if _armado == "eliminar"
			else "Eliminar mi casa")
	_pinta_obra()
	if mia.is_empty():
		return
	var actual := str(mia.get("estilo", "basica"))
	var cambio := 0
	for e in NetworkManager.estilos_casa:
		if str(e["id"]) == _estilo_sel:
			cambio = int(e.get("cambio", 0))
	var cred := creditos if creditos >= 0 else 0
	_btn_cambiar.text = tr("Tu casa es «%s». Ya es ese estilo") % _estilo_sel if _estilo_sel == actual else tr("Cambiar el estilo (%s créditos)") % _miles(cambio)
	_btn_cambiar.disabled = _estilo_sel == actual or (creditos >= 0 and cred < cambio)


# Las llaves de obra dadas y el boton de desmontar, de la casa propia.
func _pinta_obra() -> void:
	var mia := NetworkManager.mi_casa()
	_caja_obra.visible = not mia.is_empty()
	if mia.is_empty():
		return
	for n in _llaves_lista.get_children():
		n.queue_free()
	for nombre in mia.get("llaves", []):
		var fila := HBoxContainer.new()
		var l := Label.new()
		l.text = "🔑 " + str(nombre)
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		fila.add_child(l)
		var quitar := Button.new()
		quitar.text = "Quitar"
		var n_ := str(nombre)
		quitar.pressed.connect(func(): NetworkManager.send_obra_llave(n_, false, true))
		fila.add_child(quitar)
		_llaves_lista.add_child(fila)
	var n_piezas: int = (mia.get("piezas", []) as Array).size()
	_btn_desmontar.visible = n_piezas > 0
	_btn_desmontar.text = (tr("¿Seguro? Pulsa otra vez para desmontar las %d piezas") % n_piezas if _armado == "desmontar"
		else tr("Desmontar toda la obra (%d piezas)") % n_piezas)


func _al_resultado_estilo(info: Dictionary) -> void:
	if bool(info.get("ok", false)):
		_muestra("Estilo cambiado. Los muebles siguen donde estaban.", true)
	else:
		match str(info.get("motivo", "")):
			"estas_lejos", "no_estas_a_pie":
				_muestra("Tienes que estar a pie junto a tu casa.", false)
			"sin_creditos":
				_muestra("No te alcanzan los créditos.", false)
			"ya_tiene_ese_estilo":
				_muestra("Tu casa ya tiene ese estilo.", false)
			_:
				_muestra("No se ha podido cambiar el estilo.", false)
	_reloj_refresco = 0.0


# La casilla solo existe si tienes casa, y refleja lo que dice el servidor.
func _refresca_casilla() -> void:
	var c := NetworkManager.mi_casa()
	_chk_reaparecer.visible = not c.is_empty()
	_poniendo = true
	_chk_reaparecer.button_pressed = bool(c.get("reaparecer", false))
	_poniendo = false


func _al_preview(info: Dictionary) -> void:
	if not visible:
		return
	if _estilo_opt.item_count != NetworkManager.estilos_casa.size():
		_rellena_estilos()
	_ultimo_ok = bool(info.get("ok", false))
	var coste := int(info.get("coste", 0))
	var creditos := int(info.get("credits", 0))
	_creditos = creditos
	_coste_mudanza = int(info.get("mudanza", 0))
	_mudanza_ok = _ultimo_ok
	_tiene_casa_srv = bool(info.get("tieneCasa", false))
	_casa_donde = str(info.get("casaDonde", ""))
	var lejos := NetworkManager.mi_casa().is_empty() and _tiene_casa_srv
	var tiene := not NetworkManager.mi_casa().is_empty() or _tiene_casa_srv
	if _ultimo_ok:
		if lejos and _casa_donde != "":
			_estado.text = tr("Tu casa está en %s. Este sitio vale para mudarla aquí, con todo lo que tiene dentro.") % _casa_donde
		else:
			_estado.text = ("Este sitio vale para mudar tu casa aquí, con todo lo que tiene dentro." if tiene
				else "Este sitio vale para construir. La parcela es tuya en cuanto la reclames.")
	else:
		_estado.text = _motivo_legible(str(info.get("motivo", "")))
	_coste_sel = coste
	_pie.text = tr("Precio: %s créditos      Tienes: %s") % [_miles(coste), _miles(creditos)]
	_btn_reclamar.disabled = not (_ultimo_ok and creditos >= coste)
	_pinta_modo(creditos)


func _al_resultado(info: Dictionary) -> void:
	var op := str(info.get("op", ""))
	if bool(info.get("ok", false)):
		# Hecho: el sitio elegido ya no hace falta.
		NetworkManager.sitio_casa = {}
		_pinta_sitio()
		match op:
			"mudar":
				_muestra("Casa mudada aquí, con sus muebles y su almacén.", true)
			"eliminar":
				_tiene_casa_srv = false
				_muestra("Casa derribada. Los muebles han vuelto a tu inventario.", true)
			_:
				_muestra("Vivienda reclamada. Ya puedes entrar caminando.", true)
		_refresca_casilla()
		_reloj_refresco = 0.0
		if op == "":
			visible = false
			_vista.limpia()
	else:
		_muestra(_motivo_legible(str(info.get("motivo", ""))), false)


func _motivo_legible(motivo: String) -> String:
	match motivo:
		"no_estas_a_pie":
			return "Tienes que estar desembarcado, caminando, para reclamar terreno."
		"no_estas_posado", "no_es_un_planeta", "posicion_invalida":
			return "Tienes que estar de pie sobre la superficie de un planeta."
		"demasiado_lejos":
			return "El sitio elegido está demasiado lejos de ti. Acércate o elige otro."
		"agua":
			return "Aquí hay agua. Busca tierra firme."
		"pendiente":
			return "El terreno es demasiado accidentado aquí."
		"en_ciudad":
			return "Estás dentro del casco de una ciudad. No se puede construir aquí."
		"sobre_yacimiento":
			return "Hay un yacimiento minero justo debajo. Busca otro sitio."
		"vecino_cerca":
			return "Hay otra vivienda demasiado cerca. Aléjate un poco más."
		"ya_tienes_casa":
			return "Ya tienes una vivienda. Usa «Mudar» para traerla aquí."
		"no_tienes_casa":
			return "No tienes vivienda."
		"almacen_lleno":
			return "El almacén de la casa tiene mineral: sácalo antes de derribarla."
		"cajas_en_casa":
			return "Hay cajas guardadas en la casa: sácalas antes de derribarla."
		"sin_creditos", "sin_sesion":
			return "No te alcanzan los créditos."
		"hay_obra":
			return "Hay obra levantada en la parcela: desmóntala antes de derribar."
		"obra_estorba":
			return "Lo que has construido está donde iría la casa: quítalo primero."
		"muebles_estorban":
			return "Hay muebles donde iría la casa: muévelos antes de cambiar el estilo."
		"muebles_dentro":
			return "Saca los muebles de dentro de la casa antes de dejar la parcela vacía."
		"no_conectado":
			return "No hay ningún piloto conectado con ese nombre."
		"sin_escuadron":
			return "No estás en ningún escuadrón."
		"demasiadas_llaves":
			return "Has dado ya todas las llaves que se pueden."
		"no_tiene_llave":
			return "Ese piloto no tiene llave."
		"estilo_desconocido":
			return "Estilo de casa desconocido."
		"direccion_invalida":
			return "Posición no válida."
		"":
			return ""
		_:
			return motivo


func _muestra(texto: String, bien: bool) -> void:
	_aviso.text = texto
	_aviso.add_theme_color_override("font_color",
		Color(0.55, 0.92, 0.6) if bien else Color(0.95, 0.6, 0.55))
	_aviso.visible = true
	_aviso_timer = 4.0


func _miles(n: int) -> String:
	var s := str(absi(n))
	var out := ""
	var c := 0
	for i in range(s.length() - 1, -1, -1):
		out = s[i] + out
		c += 1
		if c % 3 == 0 and i > 0:
			out = "." + out
	return ("-" if n < 0 else "") + out
