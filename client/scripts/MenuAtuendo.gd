extends CanvasLayer

# ============================================================
#  PROBADOR: VESTIRSE PRENDA A PRENDA (tecla O)
#
#  Se viste por HUECOS (casco, pechera, botas, capa...), y en cada hueco
#  cabe cualquier prenda de cualquier estilo: un casco de comando con una
#  capa de noble y unas botas de minero. La lista "Conjuntos" pone uno
#  entero de golpe, y "— Nada —" deja un hueco vacio.
#
#  DOS MODOS:
#   - Normal (la tecla O): solo lo que tienes. "Vestir" lo guarda y se lo
#     dice al servidor (NetworkManager.send_look), que comprueba que todo
#     sea tuyo.
#   - Tienda (abre_tienda, desde las tiendas de ropa de la galeria del
#     metro): todo lo de la tienda con su precio; se prueba gratis y se
#     compra por prenda o el conjunto entero (sale con descuento). Lo que
#     no es tuyo se puede probar pero no vestir.
#
#  La vista previa gira en su propio mundo 3D; se arrastra para girarla y
#  los botones de abajo le ponen a caminar, correr, saltar o saludar.
#  Se monta la primera vez que se abre.
# ============================================================

const AVATAR := preload("res://scripts/AvatarPersonaje.gd")
const UI := preload("res://scripts/UIStyle.gd")
const CATALOGO_PERSONAJE := "res://personaje/exportados/catalogo.json"

const ANIMACIONES := [
	["Quieto", "Idle"],
	["Caminar", "Caminar"],
	["Correr", "Correr"],
	["Saltar", "Saltar"],
	["Saludar", "Saludar"],
]

# Los huecos en el orden en que se leen (de la cabeza a los pies), con el
# nombre que se enseña.
const HUECOS := [
	["Cabeza", "Casco / cabeza"], ["Cara", "Cara"], ["Cuello", "Cuello"],
	["Hombreras", "Hombreras"], ["Capa", "Capa"], ["Espalda", "Espalda"],
	["Chaqueta", "Chaqueta"], ["Pechera", "Pechera"], ["Torso", "Torso"],
	["Brazales", "Brazales"], ["Manos", "Guantes"], ["Cintura", "Cinturón"],
	["Faldon", "Faldón"], ["Piernas", "Pantalón"], ["Musleras", "Musleras"],
	["Rodilleras", "Rodilleras"], ["Grebas", "Grebas"], ["Pies", "Botas"],
]

var _raiz: Control
var _huecos: ItemList
var _lista: ItemList
var _llevas: Label
var _estado: Label
var _titulo: Label
var _caja: PanelContainer
var _vista: SubViewportContainer
var _visor: SubViewport
var _avatar = null
var _pivote: Node3D
var _b_vestir: Button
var _b_pieza: Button
var _b_conjunto: Button
var _botones_cuerpo: Dictionary = {}
var _raton_antes: int = Input.MOUSE_MODE_VISIBLE
var _girando := true
var _saltando := false
var _vy := 0.0
var _pausa := 0.0

# Modo tienda y los conjuntos que vende la tienda ([] = todos).
var tienda := false
var _filtro: Array = []
var _cuerpo: String = "Masculino"
# Lo que se esta probando: hueco -> id de prenda.
var _prueba: Dictionary = {}
# El hueco que se esta mirando ("" = la lista de conjuntos).
var _hueco: String = ""
# Lo que es cada fila de la lista: {tipo: "conjunto"|"pieza"|"nada", valor}.
var _filas: Array = []
# Los conjuntos listados, con el cuerpo delante (como AvatarPersonaje).
var _nombres: PackedStringArray = []
# El ultimo conjunto elegido en la lista, con el cuerpo delante.
var _elegido: String = ""
# La fila seleccionada (para comprar).
var _sel: Dictionary = {}

static var _cat_local: Dictionary = {}


func _ready() -> void:
	name = "MenuAtuendo"
	layer = 20
	_raiz = Control.new()
	UIStyle.modal(_raiz)
	_raiz.set_anchors_preset(Control.PRESET_FULL_RECT)
	_raiz.theme = UI.build_theme()
	# Tapa toda la pantalla: sin esto, mover el raton por el menu tambien
	# giraria la vista del piloto que esta detras.
	_raiz.mouse_filter = Control.MOUSE_FILTER_STOP
	_raiz.visible = false
	add_child(_raiz)

	var velo := ColorRect.new()
	velo.color = Color(0, 0, 0, 0.45)
	velo.set_anchors_preset(Control.PRESET_FULL_RECT)
	_raiz.add_child(velo)

	var panel := PanelContainer.new()
	_caja = panel
	panel.set_anchors_preset(Control.PRESET_CENTER)
	panel.custom_minimum_size = Vector2(1040, 600)
	panel.position = -panel.custom_minimum_size * 0.5
	panel.add_theme_stylebox_override("panel", UI.panel(UI.COL_PANEL_BG_SOLID, UI.COL_BORDER_BRIGHT))
	_raiz.add_child(panel)

	var margen := MarginContainer.new()
	for lado in ["left", "right", "top", "bottom"]:
		margen.add_theme_constant_override("margin_" + lado, 14)
	panel.add_child(margen)

	var columnas := HBoxContainer.new()
	columnas.add_theme_constant_override("separation", 12)
	margen.add_child(columnas)

	# --- Izquierda: cuerpo y huecos ---
	var izq := VBoxContainer.new()
	izq.custom_minimum_size = Vector2(170, 0)
	columnas.add_child(izq)
	_titulo = Label.new()
	_titulo.text = "PROBADOR"
	izq.add_child(UIStyle.cabecera(_titulo, "probador"))
	var cuerpos := HBoxContainer.new()
	izq.add_child(cuerpos)
	for c in AVATAR.CUERPOS:
		var bc := Button.new()
		bc.text = "♂" if c == "Masculino" else "♀"
		bc.tooltip_text = c
		bc.toggle_mode = true
		bc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var de_cuerpo: String = c
		bc.pressed.connect(func(): _pon_cuerpo(de_cuerpo, true))
		cuerpos.add_child(bc)
		_botones_cuerpo[c] = bc
	_huecos = ItemList.new()
	_huecos.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_huecos.add_item("★ Conjuntos")
	for h in HUECOS:
		_huecos.add_item(h[1])
	_huecos.item_selected.connect(func(i): _pon_hueco("" if i == 0 else str(HUECOS[i - 1][0])))
	izq.add_child(_huecos)

	# --- En medio: lo que cabe en ese hueco ---
	var med := VBoxContainer.new()
	med.custom_minimum_size = Vector2(290, 0)
	columnas.add_child(med)
	var ayuda := Label.new()
	ayuda.text = "Elige para probar · doble clic para vestir"
	ayuda.add_theme_color_override("font_color", UI.COL_TEXT_DIM)
	ayuda.add_theme_font_size_override("font_size", 12)
	med.add_child(ayuda)
	_lista = ItemList.new()
	_lista.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_lista.item_selected.connect(_al_elegir)
	_lista.item_activated.connect(func(_i): _vestir())
	med.add_child(_lista)

	# --- Derecha: el personaje ---
	var der := VBoxContainer.new()
	der.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	columnas.add_child(der)
	_vista = SubViewportContainer.new()
	_vista.stretch = true
	_vista.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_vista.gui_input.connect(_al_arrastrar)
	_vista.tooltip_text = "Arrastra para girarlo"
	der.add_child(_vista)
	_visor = SubViewport.new()
	_visor.own_world_3d = true
	_visor.msaa_3d = Viewport.MSAA_4X
	_vista.add_child(_visor)
	var anims := HBoxContainer.new()
	anims.alignment = BoxContainer.ALIGNMENT_CENTER
	der.add_child(anims)
	for par in ANIMACIONES:
		var b := Button.new()
		b.text = par[0]
		b.custom_minimum_size = Vector2(80, 28)
		var anim: String = par[1]
		b.pressed.connect(func(): _anima(anim))
		anims.add_child(b)
	_llevas = Label.new()
	_llevas.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_llevas.add_theme_font_size_override("font_size", 12)
	_llevas.add_theme_color_override("font_color", UI.COL_TEXT_DIM)
	der.add_child(_llevas)
	_estado = Label.new()
	_estado.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_estado.add_theme_color_override("font_color", UI.COL_CYAN)
	der.add_child(_estado)
	var botones := HBoxContainer.new()
	botones.alignment = BoxContainer.ALIGNMENT_END
	der.add_child(botones)
	_b_pieza = Button.new()
	_b_pieza.custom_minimum_size = Vector2(150, 34)
	_b_pieza.pressed.connect(_compra_pieza)
	botones.add_child(_b_pieza)
	_b_conjunto = Button.new()
	_b_conjunto.custom_minimum_size = Vector2(170, 34)
	_b_conjunto.pressed.connect(_compra_conjunto)
	botones.add_child(_b_conjunto)
	_b_vestir = Button.new()
	_b_vestir.text = "Vestir"
	_b_vestir.custom_minimum_size = Vector2(110, 34)
	_b_vestir.add_theme_color_override("font_color", UI.COL_GREEN)
	_b_vestir.pressed.connect(_vestir)
	botones.add_child(_b_vestir)
	var cerrar := Button.new()
	cerrar.text = "Cerrar"
	cerrar.custom_minimum_size = Vector2(100, 34)
	cerrar.pressed.connect(cierra)
	botones.add_child(cerrar)

	var red := _red()
	if red:
		red.ropa_cambio.connect(func():
			if abierto():
				_rellena())
		red.ropa_compra_result.connect(_al_comprar)
		red.look_result.connect(_al_vestir)


func _red() -> Node:
	return get_node_or_null("/root/NetworkManager")


func _unhandled_input(evento: InputEvent) -> void:
	if not (evento is InputEventKey and evento.pressed and not evento.echo):
		return
	if evento.keycode == KEY_O:
		# Escribiendo en un campo de texto (chat, login) la O es una letra.
		var foco := get_viewport().gui_get_focus_owner()
		if foco is LineEdit or foco is TextEdit:
			return
		get_viewport().set_input_as_handled()
		if abierto():
			cierra()
		elif not tienda:
			abre()
	elif evento.keycode == KEY_ESCAPE and abierto():
		get_viewport().set_input_as_handled()
		cierra()


func abierto() -> bool:
	return _raiz.visible


# El probador de siempre: solo lo tuyo.
func abre() -> void:
	tienda = false
	_filtro = []
	_abre_con(_look_actual())


# El probador de una tienda de ropa: lo que vende (`conjuntos`, [] = todo),
# con precio. Con `inicial`, se prueba ese conjunto nada mas abrir.
func abre_tienda(conjuntos: Array = [], inicial: String = "", titulo: String = "TIENDA DE ROPA") -> void:
	tienda = true
	_filtro = conjuntos.duplicate()
	var look := _look_actual()
	if inicial != "":
		look = _look_de_conjunto(inicial, look.get_slice("|", 0))
	_abre_con(look)
	_titulo.text = titulo


func _abre_con(look: String) -> void:
	if _avatar == null:
		_monta_vista()
	_titulo.text = "PROBADOR"
	_lee_look(look)
	_pon_cuerpo(_cuerpo, false)
	_aplica()
	_anima("Idle")
	_raton_antes = Input.mouse_mode
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_raiz.visible = true
	UIStyle.aparece(_caja)
	_estado.text = ""
	_huecos.select(0)
	_pon_hueco("")
	_lista.grab_focus()


func cierra() -> void:
	_raiz.visible = false
	tienda = false
	Input.mouse_mode = _raton_antes


# ------------------------------------------------------------
#  Catalogo y propiedad
# ------------------------------------------------------------

# {piezas: {id: {slot, conjunto, cuerpos, precio, nombre}}, conjuntos: {n: {piezas, precio}}}
# El del servidor (con precios); sin conexion, el del personaje (sin ellos).
func _cat() -> Dictionary:
	var red := _red()
	if red and not red.ropa_catalogo.is_empty():
		return red.ropa_catalogo
	if _cat_local.is_empty():
		var f := FileAccess.open(CATALOGO_PERSONAJE, FileAccess.READ)
		var d = JSON.parse_string(f.get_as_text()) if f else null
		var piezas := {}
		var conjuntos := {}
		if d is Dictionary:
			for p in d.get("prendas", []):
				if str(p.get("conjunto", "")) == "":
					continue
				var id := str(p["id"])
				if not piezas.has(id):
					piezas[id] = {"slot": p["slot"], "conjunto": p["conjunto"], "cuerpos": [],
						"precio": 0, "nombre": bonito(id.replace(str(p["conjunto"]) + "_", ""))}
				piezas[id]["cuerpos"].append(p["cuerpo"])
			for n in d.get("conjuntos", {}):
				var ids: Array = d["conjuntos"][n].get("Masculino", d["conjuntos"][n].get("Femenino", []))
				conjuntos[n] = {"piezas": ids.filter(func(i): return piezas.has(i)), "precio": 0}
		_cat_local = {"piezas": piezas, "conjuntos": conjuntos}
	return _cat_local


# Los nombres salen de los ids del catalogo, sin tildes ("Cinturon",
# "Pantalon"): esto los pone bien para la vista. El id no cambia.
const PALABRAS := {
	"Aristocrata": "Aristócrata",
	"Arnes": "Arnés",
	"Asimetrica": "Asimétrica",
	"Astronomo": "Astrónomo",
	"Campeon": "Campeón",
	"Cana": "Caña",
	"Capitan": "Capitán",
	"Carronero": "Carroñero",
	"Chaman": "Chamán",
	"Cibernetico": "Cibernético",
	"Cinturon": "Cinturón",
	"Conico": "Cónico",
	"Cordon": "Cordón",
	"Corpino": "Corpiño",
	"Diplomatico": "Diplomático",
	"Dragon": "Dragón",
	"Espia": "Espía",
	"Fajin": "Fajín",
	"Faldon": "Faldón",
	"Gambeson": "Gambesón",
	"Guardian": "Guardián",
	"Habito": "Hábito",
	"Jubon": "Jubón",
	"Mascara": "Máscara",
	"Medico": "Médico",
	"Monoculo": "Monóculo",
	"Municion": "Munición",
	"Musico": "Músico",
	"Nomada": "Nómada",
	"Oraculo": "Oráculo",
	"Paladin": "Paladín",
	"Pantalon": "Pantalón",
	"Panuelo": "Pañuelo",
	"Puas": "Púas",
	"Raida": "Raída",
	"Republica": "República",
	"Rigido": "Rígido",
	"Simbolos": "Símbolos",
	"Sobretunica": "Sobretúnica",
	"Tactico": "Táctico",
	"Tecnico": "Técnico",
	"Termica": "Térmica",
	"Termico": "Térmico",
	"Tunica": "Túnica",
	"Sabacc": "Naipes",
	"Swoop": "Moto",
}


static func bonito(id: String) -> String:
	var palabras := id.replace("_", " ").split(" ", false)
	for i in palabras.size():
		palabras[i] = PALABRAS.get(palabras[i], palabras[i])
	return " ".join(palabras)


func _tiene(id: String) -> bool:
	var red := _red()
	# Sin conexion (o sin catalogo del servidor) no hay tienda: todo vale.
	if red == null or red.ropa_catalogo.is_empty():
		return true
	return red.tiene_prenda(id)


func _pieza(id: String) -> Dictionary:
	return _cat()["piezas"].get(id, {})


func _en_tienda(conjunto: String) -> bool:
	return _filtro.is_empty() or _filtro.has(conjunto)


func _look_actual() -> String:
	var red := _red()
	if red and str(red.look) != "":
		return str(red.look)
	var atu: String = str(red.atuendo) if red and str(red.atuendo) != "" else AVATAR.ATUENDO_DEFECTO
	return _look_de_conjunto(AVATAR.sin_cuerpo(atu), AVATAR.cuerpo_de(atu))


func _look_de_conjunto(conjunto: String, cuerpo: String) -> String:
	var c: Dictionary = _cat()["conjuntos"].get(conjunto, {})
	var ids: PackedStringArray = []
	for id in c.get("piezas", []):
		if (_pieza(id).get("cuerpos", []) as Array).has(cuerpo):
			ids.append(id)
	return cuerpo + "|" + ",".join(ids)


func _lee_look(look: String) -> void:
	_prueba.clear()
	var cuerpo := look.get_slice("|", 0)
	_cuerpo = cuerpo if cuerpo in AVATAR.CUERPOS else "Masculino"
	for id in look.get_slice("|", 1).split(",", false):
		var p := _pieza(id)
		if not p.is_empty():
			_prueba[str(p["slot"])] = id


func _look_probado() -> String:
	var ids: PackedStringArray = []
	for h in HUECOS:
		if _prueba.has(h[0]):
			ids.append(_prueba[h[0]])
	return _cuerpo + "|" + ",".join(ids)


# ------------------------------------------------------------
#  Listas
# ------------------------------------------------------------

func _pon_cuerpo(de_cuerpo: String, probar: bool) -> void:
	_cuerpo = de_cuerpo
	for c in _botones_cuerpo:
		_botones_cuerpo[c].set_pressed_no_signal(c == de_cuerpo)
	# Lo que se estaba probando sigue puesto, si existe en ese cuerpo.
	for h in _prueba.keys():
		if not (_pieza(_prueba[h]).get("cuerpos", []) as Array).has(de_cuerpo):
			_prueba.erase(h)
	_rellena()
	if probar:
		_aplica()


func _pon_hueco(h: String) -> void:
	_hueco = h
	_rellena()


func _rellena() -> void:
	_lista.clear()
	_filas = []
	_nombres = PackedStringArray()
	var cat := _cat()
	if _hueco == "":
		var nombres: Array = cat["conjuntos"].keys()
		nombres.sort()
		for n in nombres:
			if tienda and not _en_tienda(n):
				continue
			var ids: Array = cat["conjuntos"][n]["piezas"]
			var mias := ids.filter(func(i): return _tiene(i)).size()
			if not tienda and mias == 0:
				continue
			var texto := bonito(str(n))
			if tienda:
				texto += "   " + ("✓" if mias == ids.size() else tr("%d cr") % int(cat["conjuntos"][n].get("precio", 0)))
			elif mias < ids.size():
				texto += tr("   (%d/%d)") % [mias, ids.size()]
			_lista.add_item(texto)
			_filas.append({"tipo": "conjunto", "valor": n})
			_nombres.append(AVATAR.con_cuerpo(n, _cuerpo))
	else:
		_lista.add_item("— Nada —")
		_filas.append({"tipo": "nada", "valor": ""})
		var ids: Array = []
		for id in cat["piezas"]:
			var p: Dictionary = cat["piezas"][id]
			if str(p["slot"]) != _hueco or not (p["cuerpos"] as Array).has(_cuerpo):
				continue
			if tienda and not _en_tienda(str(p["conjunto"])):
				continue
			if not tienda and not _tiene(id):
				continue
			ids.append(id)
		ids.sort_custom(func(a, b): return str(cat["piezas"][a]["conjunto"]) < str(cat["piezas"][b]["conjunto"]))
		for id in ids:
			var p: Dictionary = cat["piezas"][id]
			var texto := tr("%s · %s") % [bonito(str(p["nombre"])), bonito(str(p["conjunto"]))]
			if tienda:
				texto += "   " + ("✓" if _tiene(id) else tr("%d cr") % int(p.get("precio", 0)))
			_lista.add_item(texto)
			_filas.append({"tipo": "pieza", "valor": id})
			if _prueba.get(_hueco, "") == id:
				_lista.select(_lista.item_count - 1)
	_pinta()


func _al_elegir(i: int) -> void:
	if i < 0 or i >= _filas.size():
		return
	_sel = _filas[i]
	match str(_sel["tipo"]):
		"conjunto":
			_elegido = AVATAR.con_cuerpo(str(_sel["valor"]), _cuerpo)
			# En la tienda se prueba entero; en el probador, lo que tienes.
			_prueba.clear()
			for id in _cat()["conjuntos"][_sel["valor"]]["piezas"]:
				var p := _pieza(id)
				if (p["cuerpos"] as Array).has(_cuerpo) and (tienda or _tiene(id)):
					_prueba[str(p["slot"])] = id
		"nada":
			_prueba.erase(_hueco)
		"pieza":
			_prueba[_hueco] = str(_sel["valor"])
	_aplica()


func _aplica() -> void:
	if _avatar:
		_avatar.viste_look(_look_probado())
	_pinta()


# Lo que se lleva, los botones y sus precios.
func _pinta() -> void:
	var partes: PackedStringArray = []
	var faltan := 0
	for h in HUECOS:
		if _prueba.has(h[0]):
			var id: String = _prueba[h[0]]
			partes.append("%s: %s%s" % [h[1], bonito(str(_pieza(id).get("nombre", id))), "" if _tiene(id) else " *"])
			if not _tiene(id):
				faltan += 1
	_llevas.text = " · ".join(partes) + ("\n* no es tuyo todavía" if faltan > 0 else "")
	_b_vestir.disabled = faltan > 0
	_b_pieza.visible = tienda
	_b_conjunto.visible = tienda
	if not tienda:
		return
	var sel_pieza := str(_sel.get("tipo", "")) == "pieza"
	var id_sel := str(_sel.get("valor", ""))
	_b_pieza.disabled = not sel_pieza or _tiene(id_sel)
	_b_pieza.text = tr("Comprar %d cr") % int(_pieza(id_sel).get("precio", 0)) if sel_pieza else "Comprar prenda"
	var conj := _conjunto_sel()
	var c: Dictionary = _cat()["conjuntos"].get(conj, {})
	var le_faltan: Array = (c.get("piezas", []) as Array).filter(func(i): return not _tiene(i))
	_b_conjunto.disabled = conj == "" or le_faltan.is_empty()
	_b_conjunto.text = (tr("Conjunto %s") % bonito(conj)) if conj != "" else "Comprar conjunto"


# El conjunto de lo seleccionado (una fila de conjunto, o el de la prenda).
func _conjunto_sel() -> String:
	match str(_sel.get("tipo", "")):
		"conjunto":
			return str(_sel["valor"])
		"pieza":
			return str(_pieza(str(_sel["valor"])).get("conjunto", ""))
	return ""


# ------------------------------------------------------------
#  Vestir y comprar
# ------------------------------------------------------------

func _vestir() -> void:
	var look := _look_probado()
	for id in look.get_slice("|", 1).split(",", false):
		if not _tiene(id):
			_estado.text = "Te falta alguna prenda: cómprala primero."
			return
	var red := _red()
	if red:
		red.send_look(look)
	if not tienda:
		cierra()
	else:
		_estado.text = "✓ Vestido."


func _compra_pieza() -> void:
	var red := _red()
	if red and str(_sel.get("tipo", "")) == "pieza":
		red.send_ropa_compra(str(_sel["valor"]))


func _compra_conjunto() -> void:
	var red := _red()
	var conj := _conjunto_sel()
	if red and conj != "":
		red.send_ropa_compra("", conj)


func _al_comprar(d: Dictionary) -> void:
	if not abierto():
		return
	if bool(d.get("ok", false)):
		_estado.text = tr("✓ Comprado por %d cr. Te quedan %d cr.") % [int(d.get("coste", 0)), int(d.get("credits", 0))]
	else:
		var motivos := {"sin_creditos": "No tienes créditos suficientes.", "ya_lo_tienes": "Ya lo tienes.",
			"no_estas_en_ciudad": "Solo se compra en la galería comercial de una ciudad."}
		_estado.text = "✗ " + str(motivos.get(str(d.get("motivo", "")), str(d.get("motivo", ""))))
	_rellena()


func _al_vestir(d: Dictionary) -> void:
	if abierto() and not bool(d.get("ok", false)):
		_estado.text = tr("✗ No se pudo vestir: %s") % str(d.get("motivo", ""))


# ------------------------------------------------------------
#  Vista previa
# ------------------------------------------------------------

func _anima(nombre: String) -> void:
	if _avatar == null:
		return
	_saltando = nombre == "Saltar"
	_avatar.position.y = 0.0
	_vy = 0.0
	_pausa = 0.15
	_avatar.fija("" if _saltando else nombre)


func _simula_salto(delta: float) -> void:
	var en_suelo: bool = _avatar.position.y <= 0.0 and _vy <= 0.0
	if en_suelo:
		_avatar.position.y = 0.0
		_vy = 0.0
		_pausa -= delta
		if _pausa <= 0.0:
			_vy = 4.2
			_pausa = 1.1
			en_suelo = false
	if not en_suelo:
		_vy -= 9.8 * delta
		_avatar.position.y = maxf(_avatar.position.y + _vy * delta, 0.0)
	_avatar.mueve(Vector3(0.0, _vy, 0.0), en_suelo, false, delta)


func _al_arrastrar(evento: InputEvent) -> void:
	if evento is InputEventMouseMotion and evento.button_mask & MOUSE_BUTTON_MASK_LEFT:
		_girando = false
		_pivote.rotation.y += evento.relative.x * 0.012


func _process(delta: float) -> void:
	if not abierto() or _pivote == null:
		return
	if _girando:
		_pivote.rotation.y += delta * 0.35
	if _saltando:
		_simula_salto(delta)


# El mundo propio de la vista previa: suelo, luces, camara y personaje.
func _monta_vista() -> void:
	var mundo := Node3D.new()
	_visor.add_child(mundo)

	var entorno := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.035, 0.07, 0.11)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.55, 0.65, 0.78)
	env.ambient_light_energy = 0.7
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	entorno.environment = env
	mundo.add_child(entorno)

	var sol := DirectionalLight3D.new()
	sol.light_energy = 1.5
	sol.shadow_enabled = true
	mundo.add_child(sol)
	sol.rotation_degrees = Vector3(-40, 35, 0)
	# Luz de contorno por detras, fria: separa la silueta del fondo.
	var contra := DirectionalLight3D.new()
	contra.light_energy = 0.8
	contra.light_color = Color(0.5, 0.8, 1.0)
	mundo.add_child(contra)
	contra.rotation_degrees = Vector3(-20, 200, 0)

	var suelo := MeshInstance3D.new()
	var disco := CylinderMesh.new()
	disco.top_radius = 1.1
	disco.bottom_radius = 1.15
	disco.height = 0.06
	suelo.mesh = disco
	suelo.position.y = -0.03
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.1, 0.16, 0.22)
	mat.metallic = 0.6
	mat.roughness = 0.35
	suelo.material_override = mat
	mundo.add_child(suelo)

	_pivote = Node3D.new()
	mundo.add_child(_pivote)
	_avatar = AVATAR.new()
	# El frente del personaje es -Z; la camara esta en +Z.
	_avatar.rotation.y = PI
	_pivote.add_child(_avatar)

	var cam := Camera3D.new()
	cam.fov = 32.0
	mundo.add_child(cam)
	cam.look_at_from_position(Vector3(0, 1.25, 5.2), Vector3(0, 0.95, 0))
