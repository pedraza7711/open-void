extends PanelContainer

# ============================================================
#  MERCADO DE CIUDAD
#
#  Aparece al posarse en la plataforma de una ciudad y desaparece al
#  despegar. Es el otro extremo de la mineria: hasta ahora se llenaba la
#  bodega y no habia donde vaciarla.
#
#  Lo que se enseña NO se calcula aqui. Los precios llegan del servidor
#  dentro de la ficha de la ciudad (s_init), y las operaciones las
#  resuelve el servidor, que ademas vuelve a comprobar que la nave esta
#  de verdad sobre la plataforma. Este panel es un mando a distancia.
#
#  Se ancla solo, con anclas y desplazamientos explicitos: confiar en que
#  el padre propague un preset ya dejo el radar fuera de pantalla dos
#  veces.
# ============================================================

const BORDE := 18.0
const ANCHO := 430.0

# Orden de presentacion. Fijo, para que la lista no baile entre visitas.
# Los tres ultimos solo salen de yacimientos submarinos (server/yacimientos.js).
const MINERALES := ["Feldespato", "Corindón", "Agua Pesada", "Piroxeno",
	"Salmuera", "Cristal Abisal", "Clatrato de Gas"]
# La pesca (server/cardumenes.js): sale en la tabla solo si se lleva.
const PESCADO := ["Sardina Estelar", "Atún de Plata", "Bacalao Polar", "Calamar Abisal"]

var _titulo: Label
var _sub: Label
var _tabla: VBoxContainer
var _pie: Label
var _btn_vender: Button
var _btn_reparar: Button
var _btn_repostar: Button
var _btn_ampliar: Button
var _sep_taller: HSeparator
var _titulo_taller: Label
var _taller: VBoxContainer
var _sep_naves: HSeparator
var _titulo_naves: Label
var _naves: VBoxContainer
var _aviso: Label
var _aviso_timer: float = 0.0

# Ultimo estado recibido, para saber si hay que redibujar.
var _ciudad_id: String = ""
var _firma: String = ""
var _btn_cajas: Button = null

# Lo pone MainManager cada paquete: true si el piloto va caminando.
var a_pie: bool = false
# Abierto a mano desde una terminal: entonces si se ve aunque vaya a pie.
var _terminal_abierta: bool = false


var is_dragging: bool = false
var drag_offset: Vector2 = Vector2.ZERO

func _ready() -> void:
	name = "CityMarket"
	visible = false
	mouse_default_cursor_shape = Control.CURSOR_MOVE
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
	_titulo.add_theme_font_size_override("font_size", 20)
	caja.add_child(_titulo)

	_sub = Label.new()
	_sub.add_theme_font_size_override("font_size", 13)
	_sub.add_theme_color_override("font_color", Color(0.72, 0.78, 0.88))
	_sub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_sub.custom_minimum_size = Vector2(ANCHO - 28, 0)
	caja.add_child(_sub)

	caja.add_child(HSeparator.new())

	_tabla = VBoxContainer.new()
	_tabla.add_theme_constant_override("separation", 2)
	caja.add_child(_tabla)

	_pie = Label.new()
	_pie.add_theme_font_size_override("font_size", 14)
	caja.add_child(_pie)

	# --- Taller ---
	#
	# Debajo del mineral a proposito: primero se vende, y con lo que dan
	# se compra. Es el orden en el que se usa el panel.
	_sep_taller = HSeparator.new()
	caja.add_child(_sep_taller)

	_titulo_taller = Label.new()
	_titulo_taller.text = "TALLER"
	_titulo_taller.add_theme_font_size_override("font_size", 12)
	_titulo_taller.add_theme_color_override("font_color", Color(0.55, 0.62, 0.72))
	caja.add_child(_titulo_taller)

	_taller = VBoxContainer.new()
	_taller.add_theme_constant_override("separation", 4)
	caja.add_child(_taller)

	# --- Astillero: cambiar de clase de nave ---
	#
	# Solo aparece donde vendan naves (server/naves.js, CITY_ROLES.astillero).
	# Debajo del taller de modulos por el mismo motivo: es la compra grande,
	# la que se hace con lo que ya se junto mejorando la nave de siempre.
	_sep_naves = HSeparator.new()
	caja.add_child(_sep_naves)

	_titulo_naves = Label.new()
	_titulo_naves.text = "ASTILLERO — NAVES"
	_titulo_naves.add_theme_font_size_override("font_size", 12)
	_titulo_naves.add_theme_color_override("font_color", Color(0.55, 0.62, 0.72))
	caja.add_child(_titulo_naves)

	_naves = VBoxContainer.new()
	_naves.add_theme_constant_override("separation", 4)
	caja.add_child(_naves)

	caja.add_child(HSeparator.new())

	var fila := HBoxContainer.new()
	fila.add_theme_constant_override("separation", 6)
	caja.add_child(fila)

	_btn_vender = Button.new()
	_btn_vender.text = "Vender todo"
	_btn_vender.pressed.connect(func(): NetworkManager.send_sell_cargo(""))
	fila.add_child(_btn_vender)

	# Las cajas de la refineria de a bordo (server/refineria.js): todas las
	# que se llevan en la bodega o en brazos, al precio de aqui y un 30 % mas.
	_btn_cajas = Button.new()
	_btn_cajas.text = "Vender cajas"
	_btn_cajas.visible = false
	_btn_cajas.pressed.connect(func(): NetworkManager.send_sell_refinado())
	fila.add_child(_btn_cajas)

	_btn_reparar = Button.new()
	_btn_reparar.text = "Reparar"
	_btn_reparar.pressed.connect(func(): NetworkManager.send_repair())
	fila.add_child(_btn_reparar)

	# El deposito (server/combustible.js). En el mar sale gratis; aqui se paga.
	_btn_repostar = Button.new()
	_btn_repostar.text = "Repostar"
	_btn_repostar.pressed.connect(func(): NetworkManager.send_repostar())
	fila.add_child(_btn_repostar)

	_btn_ampliar = Button.new()
	_btn_ampliar.text = "Ampliar bodega"
	_btn_ampliar.pressed.connect(func(): NetworkManager.send_upgrade_cargo())
	fila.add_child(_btn_ampliar)

	# La mochila del piloto (lo rescatado en las estaciones abandonadas) se
	# vende aqui, con la misma rejilla de dentro (InventarioPanel) y el
	# precio del catalogo del servidor: un solo sitio donde vive el precio.
	# El gremio, el mercado entre pilotos y lo fabricado (IndustriaCiudad.gd).
	var btn_industria := Button.new()
	btn_industria.text = "Gremio y mercado"
	btn_industria.pressed.connect(_alterna_industria)
	fila.add_child(btn_industria)

	# Armas de mano y cargadores (ArmeriaCiudad.gd, server/armeria.js).
	var btn_armeria := Button.new()
	btn_armeria.text = "Armería"
	btn_armeria.pressed.connect(_alterna_armeria)
	fila.add_child(btn_armeria)

	# Las libreas de la nave (PinturaPanel.gd, server/pinturas.js): solo
	# donde la ciudad tiene el servicio "pintar" (los astilleros).
	_btn_pintura = Button.new()
	_btn_pintura.text = "Pintura"
	_btn_pintura.visible = false
	_btn_pintura.pressed.connect(_alterna_pintura)
	fila.add_child(_btn_pintura)

	var btn_mochila := Button.new()
	btn_mochila.text = "Mochila"
	btn_mochila.pressed.connect(_alterna_mochila)
	fila.add_child(btn_mochila)

	_aviso = Label.new()
	_aviso.add_theme_font_size_override("font_size", 13)
	_aviso.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_aviso.custom_minimum_size = Vector2(ANCHO - 28, 0)
	_aviso.visible = false
	caja.add_child(_aviso)

	NetworkManager.trade_result.connect(_al_operar)


var _mochila: Control = null
var _industria: Control = null
var _armeria: Control = null
var _pintura: Control = null
var _btn_pintura: Button = null
var _creditos_ult := 0

func _alterna_pintura() -> void:
	if _pintura == null:
		_pintura = load("res://scripts/PinturaPanel.gd").new()
		get_parent().add_child(_pintura)
		_pintura.abre(_creditos_ult)
	else:
		_pintura.alterna(_creditos_ult)

func _alterna_armeria() -> void:
	if _armeria == null:
		_armeria = load("res://scripts/ArmeriaCiudad.gd").new()
		get_parent().add_child(_armeria)
		_armeria.abre()
	else:
		_armeria.alterna()

func _alterna_industria() -> void:
	if _industria == null:
		_industria = load("res://scripts/IndustriaCiudad.gd").new()
		get_parent().add_child(_industria)
		_industria.abre()
	else:
		_industria.alterna()

func _alterna_mochila() -> void:
	if _mochila == null:
		_mochila = load("res://scripts/InventarioPanel.gd").new()
		_mochila.puede_vender = true
		get_parent().add_child(_mochila)
	else:
		_mochila.visible = not _mochila.visible
	if _mochila.visible:
		NetworkManager.pide_inventario()


func _process(delta: float) -> void:
	if _mochila and _mochila.visible and not is_visible_in_tree():
		_mochila.visible = false
	if _industria and _industria.visible and not is_visible_in_tree():
		_industria.visible = false
	if _armeria and _armeria.visible and not is_visible_in_tree():
		_armeria.visible = false
	if _pintura and _pintura.visible and not is_visible_in_tree():
		_pintura.visible = false
	if _aviso_timer > 0.0:
		_aviso_timer -= delta
		if _aviso_timer <= 0.0:
			_aviso.visible = false


# Lo llama HangarInterior o el piloto al presionar E en la terminal
func open_terminal(custom_title: String = "") -> void:
	visible = !visible
	_terminal_abierta = visible
	if visible and custom_title != "":
		_titulo.text = custom_title

# Lo llama MainManager con el estado de la nave del jugador.
func actualiza(estado: Dictionary) -> void:
	# Con el piloto a pie (hangar, galeria, estacion) el panel no se pinta
	# solo: se compra desde la nave posada o desde una terminal ([E]).
	if a_pie and not _terminal_abierta:
		visible = false
		_firma = ""
		return
	if not a_pie:
		_terminal_abierta = false
	var id_ciudad := str(estado.get("landedCityId", ""))
	var id_casco := str(estado.get("townCityId", ""))
	var posado: bool = bool(estado.get("isLanded", false))

	# Posado DENTRO del casco urbano pero fuera de la plataforma. Pasa con
	# facilidad: el casco mide 300 unidades y la plataforma 110, asi que se
	# aterriza "en la ciudad" sin estar en la pista. Antes el panel no
	# aparecia y punto, y eso se lee como que el mercado esta roto -paso la
	# primera vez que se probo-. Ahora lo dice.
	if posado and id_ciudad == "" and id_casco != "":
		var casco: Dictionary = NetworkManager.find_city(id_casco)
		visible = true
		_ciudad_id = ""
		var nombre := str(casco.get("name", "la ciudad"))
		if _firma != "afueras:" + id_casco:
			_firma = "afueras:" + id_casco
			_pinta_afueras(nombre)
		return

	posado = posado and id_ciudad != ""
	visible = posado
	if not posado:
		_ciudad_id = ""
		_firma = ""
		return

	var ciudad: Dictionary = NetworkManager.find_city(id_ciudad)
	if ciudad.is_empty():
		# Puede pasar en el primer paquete tras un salto, antes de que
		# llegue la lista de ciudades del sector nuevo.
		return

	# Redibujar solo si algo ha cambiado: esto corre cada paquete.
	# Los PRECIOS entran en la firma. Ahora se mueven solos -un evento del
	# mundo los hunde o los dispara y luego se recuperan poco a poco-, y
	# sin esto el panel se quedaria con la tabla del momento en que se
	# poso: el piloto veria un precio y le pagarian otro.
	# El catalogo del taller entra en la firma por lo mismo que los
	# precios: los niveles cambian al comprar y el recargo depende de la
	# ciudad, asi que un panel que no lo mire se queda enseñando el precio
	# del modulo que ya montaste.
	var firma := tr("%s|%s|%s|%s|%d|%d|%d|%d|%s|%s|%d") % [
		JSON.stringify(NetworkManager.refinado_que_llevo()),
		id_ciudad,
		JSON.stringify(estado.get("cityPrices", {})),
		JSON.stringify([estado.get("cargoHold", {}), estado.get("lotesPur", {})]),
		int(estado.get("credits", 0)),
		int(estado.get("cargoCapacity", 0)),
		int(round(float(estado.get("armor", 100)))),
		int(round(float(estado.get("hull", 100)))),
		JSON.stringify(estado.get("cityModules", [])),
		JSON.stringify(estado.get("cityShips", [])),
		int(float(estado.get("combustible", -1.0))),
	]
	if firma == _firma:
		return
	_firma = firma
	_ciudad_id = id_ciudad
	_pinta(ciudad, estado)


func _unidades_caja() -> float:
	return float(NetworkManager.refineria.get("unidades", 5))


func _pinta_afueras(nombre: String) -> void:
	_titulo.text = nombre
	_sub.text = "Estás en las afueras, no en la plataforma. Despega con [L], sitúate sobre el círculo liso del centro —justo debajo del rótulo con el nombre— y vuelve a bajar."
	for hijo in _tabla.get_children():
		hijo.queue_free()
	_pie.text = ""
	_btn_vender.visible = false
	_btn_cajas.visible = false
	_btn_reparar.visible = false
	_btn_repostar.visible = false
	_btn_ampliar.visible = false
	_pinta_taller([], 0)
	_pinta_naves([], 0)


func _pinta(ciudad: Dictionary, estado: Dictionary) -> void:
	_btn_vender.visible = true
	_titulo.text = str(ciudad.get("name", "Ciudad"))
	_sub.text = str(ciudad.get("roleBlurb", ""))

	# Precios VIVOS si el servidor los manda -y los manda siempre que se
	# tenga una ciudad debajo-. La tabla de la lista de ciudades es la de
	# partida, la que se calculo al arrancar; desde que hay eventos del
	# mundo esa tabla ya no es la verdad, y lo que se enseña tiene que ser
	# exactamente lo que se va a cobrar al vender.
	var precios: Dictionary = estado.get("cityPrices", {})
	if precios.is_empty():
		precios = ciudad.get("prices", {})
	var bodega: Dictionary = estado.get("cargoHold", {})
	var servicios: Array = ciudad.get("services", [])

	for hijo in _tabla.get_children():
		hijo.queue_free()

	# Cabecera. Cada linea: mineral, cuanto llevas, a cuanto lo pagan aqui,
	# y lo que suma. El precio se enseña SIEMPRE, lleves o no lleves: es lo
	# que te dice si merece la pena volver con la bodega llena.
	_tabla.add_child(_linea("MINERAL", "LLEVAS", "PRECIO", "TOTAL", true))

	var total := 0
	var lineas: Array = MINERALES.duplicate()
	for pez in PESCADO:
		if int(bodega.get(pez, 0)) > 0:
			lineas.append(pez)
	# La pureza media de lo que llevas (server/lotes.js): la ciudad compra por
	# clase pero paga de 0,7 a 1,3 veces segun ella. Lo que se enseña es lo
	# que se cobra.
	var purezas: Dictionary = estado.get("lotesPur", {})
	for ore in lineas:
		var cantidad := int(bodega.get(ore, 0))
		var precio := int(precios.get(ore, 0))
		var nombre := str(ore)
		var importe := cantidad * precio
		if cantidad > 0 and purezas.has(ore):
			var pz: Dictionary = purezas[ore]
			nombre = tr("%s · P%d ×%s") % [ore, int(pz.get("pur", 0)), str(pz.get("factor", 1)).replace(".", ",")]
			importe = int(round(cantidad * precio * float(pz.get("factor", 1))))
		total += importe
		_tabla.add_child(_linea(nombre,
			str(cantidad) if cantidad > 0 else "—",
			str(precio),
			str(importe) if importe > 0 else "—",
			false, cantidad > 0))

	# Las cajas de mineral refinado: otra linea por mineral, a precio de
	# aqui por sus unidades y el 30 % del refinado (economy.valorRefinado).
	var refinado := NetworkManager.refinado_que_llevo()
	var total_cajas := 0
	for ore in MINERALES:
		if not refinado.has(ore):
			continue
		var l: Dictionary = refinado[ore]
		var precio_caja := int(round(float(precios.get(ore, 0)) * Ajustes.f("refinado_bonus", NetworkManager.REFINADO_BONUS) * _unidades_caja()))
		var importe_c := int(round(float(precios.get(ore, 0)) * Ajustes.f("refinado_bonus", NetworkManager.REFINADO_BONUS) * float(l.get("valor_factor", 0.0))))
		total_cajas += importe_c
		_tabla.add_child(_linea(tr("⚙ %s ×%d") % [ore, int(l.get("cajas", 0))],
			tr("%d u") % int(l.get("unidades", 0)), tr("%d/caja") % precio_caja, str(importe_c), false, true))
	_btn_cajas.visible = total_cajas > 0
	_btn_cajas.text = tr("Vender cajas (%s)") % _miles(total_cajas)

	var usado := int(estado.get("cargoUsed", 0))
	var capacidad := int(estado.get("cargoCapacity", 0))
	var creditos := int(estado.get("credits", 0))
	_pie.text = tr("Bodega %d/%d m³      Créditos: %s") % [usado, capacidad, _miles(creditos)]

	_btn_vender.disabled = (total <= 0)
	_btn_vender.text = tr("Vender todo (%s)") % _miles(total) if total > 0 else "Vender todo"

	# Reparacion: el escudo no se cobra porque se regenera solo, asi que
	# solo cuenta lo que falta de blindaje y casco.
	var falta_armor: float = maxf(0.0, float(estado.get("maxArmor", 100)) - float(estado.get("armor", 100)))
	var falta_hull: float = maxf(0.0, float(estado.get("maxHull", 100)) - float(estado.get("hull", 100)))
	var hay_danos := (falta_armor + falta_hull) > 0.5
	_btn_reparar.visible = servicios.has("reparar")
	_btn_pintura.visible = servicios.has("pintar")
	_creditos_ult = int(estado.get("credits", 0))
	_btn_reparar.disabled = not hay_danos
	_btn_reparar.text = "Reparar" if hay_danos else "Sin daños"

	var comb := float(estado.get("combustible", -1.0))
	var falta_comb := maxf(0.0, float(estado.get("combustibleMax", 100.0)) - comb) if comb >= 0.0 else 0.0
	_btn_repostar.visible = servicios.has("repostar") and comb >= 0.0
	_btn_repostar.disabled = falta_comb < 1.0
	_btn_repostar.text = (tr("Repostar (%d u)") % int(ceil(falta_comb))) if falta_comb >= 1.0 else "Depósito lleno"

	# El boton de ampliar bodega DESAPARECE: la bodega es un modulo mas y
	# ya sale en el taller de abajo. Tenerlo en los dos sitios enseñaria
	# dos precios de la misma cosa -y en el puerto serian distintos, porque
	# alli hay recargo.
	_btn_ampliar.visible = false

	_pinta_taller(estado.get("cityModules", []), creditos)
	_pinta_naves(estado.get("cityShips", []), creditos)


# Una fila por modulo: que es, en que nivel vas, en que se nota el
# siguiente y cuanto cuesta. Todo viene YA CALCULADO del servidor; aqui no
# se decide ni un numero.
func _pinta_taller(catalogo, creditos: int) -> void:
	for hijo in _taller.get_children():
		hijo.queue_free()
	var hay: bool = catalogo is Array and not (catalogo as Array).is_empty()
	_sep_taller.visible = hay
	_titulo_taller.visible = hay
	_taller.visible = hay
	if not hay:
		return

	for m in catalogo:
		var fila := HBoxContainer.new()
		fila.add_theme_constant_override("separation", 8)

		var nivel := int(m.get("nivel", 0))
		var de := int(m.get("de", 0))
		var al_maximo: bool = m.get("coste") == null

		# Los anchos suman 402, que es ANCHO menos los margenes. La tabla
		# del mineral de arriba suma lo mismo, y por eso las dos rejillas
		# se leen como una sola. Pasarse no rompe nada pero ensancha el
		# panel entero hacia la izquierda, porque va anclado a la derecha.
		var nombre := Label.new()
		nombre.text = tr("%s %s") % [str(m.get("icono", "")), str(m.get("label", ""))]
		nombre.custom_minimum_size = Vector2(160, 0)
		nombre.clip_text = true
		nombre.add_theme_font_size_override("font_size", 13)
		nombre.add_theme_color_override("font_color",
			Color(0.62, 0.68, 0.76) if al_maximo else Color(0.86, 0.9, 0.96))
		fila.add_child(nombre)

		# Los puntos llenos son lo que ya has pagado. Se lee de un vistazo
		# y no obliga a traducir "2/3" mentalmente.
		var puntos := Label.new()
		puntos.text = "●".repeat(nivel) + "○".repeat(maxi(0, de - nivel))
		puntos.custom_minimum_size = Vector2(42, 0)
		puntos.add_theme_font_size_override("font_size", 13)
		puntos.add_theme_color_override("font_color", Color(0.98, 0.82, 0.42))
		fila.add_child(puntos)

		var efecto := Label.new()
		efecto.custom_minimum_size = Vector2(92, 0)
		efecto.add_theme_font_size_override("font_size", 12)
		efecto.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		if al_maximo:
			efecto.text = tr("%s %s") % [_num(m.get("ahora", 0)), str(m.get("unidad", ""))]
			efecto.add_theme_color_override("font_color", Color(0.5, 0.54, 0.6))
		else:
			efecto.text = tr("%s → %s") % [_num(m.get("ahora", 0)), _num(m.get("despues", 0))]
			efecto.add_theme_color_override("font_color", Color(0.55, 0.85, 0.62))
		fila.add_child(efecto)
		# Lo que no cabe en la fila (la bodega tambien sube los kilos de cajas).
		if str(m.get("nota", "")) != "":
			fila.tooltip_text = str(m["nota"])
			nombre.tooltip_text = str(m["nota"])
			nombre.mouse_filter = Control.MOUSE_FILTER_PASS
			nombre.text += " ⓘ"

		var boton := Button.new()
		boton.custom_minimum_size = Vector2(84, 0)
		# El andamiaje (server/industria.js): con tres o mas fabricantes de
		# esta familia en el sistema, la tienda ya no lo vende.
		if bool(m.get("retirado", false)):
			boton.text = "Encárgalo"
			boton.disabled = true
			boton.tooltip_text = tr("Hay %d pilotos fabricándolo en el sistema: búscalo en «Gremio y mercado».") % int(m.get("fabricantes", 0))
			fila.add_child(boton)
			_taller.add_child(fila)
			continue
		if int(m.get("fabricantes", 0)) > 0:
			nombre.tooltip_text = tr("Más caro: hay %d pilotos fabricándolo en el sistema.") % int(m.get("fabricantes", 0))
		if al_maximo:
			boton.text = "Máximo"
			boton.disabled = true
		else:
			var coste := int(m.get("coste", 0))
			boton.text = _miles(coste)
			# Se enseña SIEMPRE, aunque no llegue el dinero: saber lo que
			# cuesta lo siguiente es la mitad del motivo para ir a minar.
			boton.disabled = creditos < coste
			var id := str(m.get("id", ""))
			boton.pressed.connect(func(): NetworkManager.send_buy_module(id))
		fila.add_child(boton)

		_taller.add_child(fila)


# Una fila por CLASE de nave que venda este astillero: nombre, para que
# sirve, y un boton para cambiarte a ella (o "Tu nave" si ya es la que
# llevas). El precio y las reglas -si la puedes pagar, si ya la tienes-
# los decide el servidor; aqui solo se pinta lo que manda.
func _pinta_naves(catalogo, creditos: int) -> void:
	for hijo in _naves.get_children():
		hijo.queue_free()
	var hay: bool = catalogo is Array and not (catalogo as Array).is_empty()
	_sep_naves.visible = hay
	_titulo_naves.visible = hay
	_naves.visible = hay
	if not hay:
		return

	for n in catalogo:
		var caja := VBoxContainer.new()
		caja.add_theme_constant_override("separation", 2)

		var fila := HBoxContainer.new()
		fila.add_theme_constant_override("separation", 8)

		var tuya: bool = bool(n.get("tuya", false))

		var nombre := Label.new()
		nombre.text = str(n.get("nombre", ""))
		nombre.custom_minimum_size = Vector2(160, 0)
		nombre.clip_text = true
		nombre.add_theme_font_size_override("font_size", 13)
		nombre.add_theme_color_override("font_color",
			Color(0.55, 0.9, 0.62) if tuya else Color(0.86, 0.9, 0.96))
		fila.add_child(nombre)

		var interior := Label.new()
		interior.text = "🚶 transitable" if bool(n.get("interior", false)) else ""
		interior.custom_minimum_size = Vector2(92, 0)
		interior.add_theme_font_size_override("font_size", 11)
		interior.add_theme_color_override("font_color", Color(0.6, 0.7, 0.82))
		fila.add_child(interior)

		var boton := Button.new()
		boton.custom_minimum_size = Vector2(110, 0)
		var precio := int(n.get("precio", 0))
		var id := str(n.get("id", ""))
		if tuya:
			boton.text = "Tu nave"
			boton.disabled = true
		else:
			boton.text = _miles(precio) if precio > 0 else "Gratis"
			boton.disabled = creditos < precio
			boton.pressed.connect(func(): NetworkManager.send_buy_ship(id))
		fila.add_child(boton)

		caja.add_child(fila)

		var blurb := Label.new()
		blurb.text = str(n.get("blurb", ""))
		blurb.custom_minimum_size = Vector2(390, 0)
		blurb.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		blurb.add_theme_font_size_override("font_size", 11)
		blurb.add_theme_color_override("font_color", Color(0.55, 0.6, 0.68))
		caja.add_child(blurb)

		_naves.add_child(caja)


# 4.0 se lee mejor como "4" y 2.5 tiene que seguir siendo "2,5".
func _num(v) -> String:
	var f := float(v)
	if is_equal_approx(f, roundf(f)):
		return str(int(roundf(f)))
	return String.num(f, 1).replace(".", ",")


func _linea(a: String, b: String, c: String, d: String,
		cabecera: bool = false, resaltado: bool = false) -> HBoxContainer:
	var fila := HBoxContainer.new()
	var anchos := [170, 70, 70, 80]
	var textos := [a, b, c, d]
	for i in range(4):
		var l := Label.new()
		l.text = textos[i]
		l.custom_minimum_size = Vector2(anchos[i], 0)
		l.add_theme_font_size_override("font_size", 12 if cabecera else 14)
		if i > 0:
			l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		if cabecera:
			l.add_theme_color_override("font_color", Color(0.55, 0.62, 0.72))
		elif resaltado:
			l.add_theme_color_override("font_color", Color(0.98, 0.92, 0.62))
		else:
			l.add_theme_color_override("font_color", Color(0.5, 0.54, 0.6))
		fila.add_child(l)
	return fila


func _al_operar(info: Dictionary) -> void:
	_firma = ""   # forzar redibujado con los numeros nuevos
	if bool(info.get("ok", false)):
		var accion := str(info.get("action", ""))
		if accion == "c_sell_cargo":
			# Con el desglose por pureza: cuanto subio o bajo cada mineral por su lote.
			var partes: Array = []
			for l in info.get("desglose", []):
				var f := float(l.get("factor", 1))
				partes.append(tr("%d %s ×%s = %s") % [int(l.get("cantidad", 0)), str(l.get("ore", "")), String.num(f, 2).replace(".", ","), _miles(int(l.get("importe", 0)))])
			var txt := tr("Vendido por %s créditos.") % _miles(int(info.get("total", 0)))
			if not partes.is_empty():
				txt += " (" + "; ".join(partes) + tr(" — ×pureza del lote)")
			_muestra(txt, true)
			var mm := get_node_or_null("/root/Main")
			if mm == null:
				mm = get_tree().current_scene
			if mm and mm.has_method("anota"):
				mm.anota(txt)
		elif accion == "c_sell_refinado":
			var n := 0
			for l in info.get("desglose", []):
				n += int((l as Dictionary).get("cajas", 0))
			_muestra(tr("%d %s de refinado vendidas por %s créditos.") % [n, "caja" if n == 1 else "cajas", _miles(int(info.get("total", 0)))], true)
		elif accion == "c_repair":
			_muestra(tr("Nave reparada por %s créditos.") % _miles(int(info.get("total", 0))), true)
		elif accion == "c_repostar":
			_muestra(tr("%s u de combustible por %s créditos (%d/%d).") % [_num(info.get("unidades", 0)),
				_miles(int(info.get("total", 0))), int(info.get("combustible", 0)), int(info.get("combustibleMax", 0))], true)
		elif info.has("label"):
			# Se dice en que se nota, no solo que se ha comprado: "montado
			# el motor" no responde a la unica pregunta que tiene el
			# piloto delante del boton.
			_muestra(tr("%s nivel %d/%d: %s %s.") % [
				str(info.get("label", "Módulo")),
				int(info.get("nivel", 0)), int(info.get("de", 0)),
				_num(info.get("despues", 0)), str(info.get("unidad", ""))], true)
		else:
			_muestra(tr("Bodega ampliada a %d m³.") % int(info.get("cargoCapacity", 0)), true)
	else:
		_muestra(str(info.get("reason", "No ha podido ser.")), false)


func _muestra(texto: String, bien: bool) -> void:
	_aviso.text = texto
	_aviso.add_theme_color_override("font_color",
		Color(0.55, 0.92, 0.6) if bien else Color(0.95, 0.6, 0.55))
	_aviso.visible = true
	_aviso_timer = 4.0


# 30000 se lee peor que 30.000 cuando es lo que decide si compras algo.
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

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_LEFT:
			if event.pressed:
				is_dragging = true
				drag_offset = get_global_mouse_position() - global_position
				var parent_control = get_parent()
				if parent_control:
					parent_control.move_child(self, parent_control.get_child_count() - 1)
			else:
				is_dragging = false
	elif event is InputEventMouseMotion and is_dragging:
		var viewport_size = get_viewport_rect().size
		var new_pos = get_global_mouse_position() - drag_offset
		new_pos.x = clamp(new_pos.x, 0, viewport_size.x - size.x)
		new_pos.y = clamp(new_pos.y, 0, viewport_size.y - size.y)
		global_position = new_pos
