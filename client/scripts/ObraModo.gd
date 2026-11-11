extends Node

# ============================================================
#  MODO OBRA: LEVANTAR LA CASA A MANO, PIEZA A PIEZA
#
#  Se entra con [J] a pie cerca de la propia parcela, o de una ajena de la
#  que se tenga llave de obra. Como el modo de decoracion ([B]):
#
#    "editar"    apuntar a una pieza la resalta: [X] la quita (solo el
#                dueño), [G] agarra una pieza libre para moverla, [J] abre
#                la paleta, [Esc] sale.
#    "colocando" el fantasma sigue a la mirada sobre el piso elegido, verde
#                si el servidor lo aceptaria y rojo si no. Clic izquierdo la
#                pone; [Q]/[Z] o la rueda la giran (las de rejilla a cuartos
#                de vuelta, las libres de 15 en 15 grados o de uno en uno con
#                [Mayus]); [RePag]/[AvPag] cambian de piso; clic derecho o
#                [Esc] cancela.
#    "moviendo"  lo mismo con una pieza libre que ya estaba.
#
#  REJILLA: el dueño la gira entera desde la paleta (de 15 en 15 grados o de
#  uno en uno); todo se apunta y se dibuja en ese marco (marco()).
#
#  Las paredes caen en el borde de celda mas cercano a donde se apunta; los
#  suelos, escaleras y columnas en la celda; las piezas libres donde se
#  apunta, con [Ctrl] a medio metro.
#
#  NADA SE DECIDE AQUI: el fantasma se pinta con ObraGeometria (la copia de
#  las reglas del servidor), pero lo que queda es lo que contesta el
#  servidor (s_obra_result / s_obra_cambio).
# ============================================================

const Geo := preload("res://scripts/ObraGeometria.gd")
const Obra := preload("res://scripts/ObraCasa.gd")
const DecoModo := preload("res://scripts/DecoModo.gd")

const ALCANCE_APUNTAR := 40.0
const ALCANCE_EDICION := 60.0
const PASO_GIRO := PI / 12.0
const PASO_GIRO_FINO := PI / 180.0
const PLAZO_RESPUESTA := 3.0
const BORDE := 16.0
const ANCHO_PANEL := 340.0

var fps_pilot: Node3D = null
var planet_node: Node3D = null
var main_manager: Node = null
var camara_forzada: Camera3D = null

var estado: String = ""
var tipo_actual: String = ""
var acabado: String = "piedra"
var piso: int = 0
var giro: float = 0.0
var mover_id: String = ""
var seleccionado_id: String = ""
var ultima: Dictionary = {}          # {ok, motivo, pieza}
var esperando: bool = false
var _espera_t: float = 0.0

var _capa: CanvasLayer = null
var _panel: PanelContainer = null
var _lista: ItemList = null
var _acabados: OptionButton = null
# Las piezas son cientos (las de los kits de los pueblos): se eligen por kit y se buscan por nombre.
var _kits: OptionButton = null
var _rejilla_lbl: Label = null
var _rejilla_btns: Array = []
var _busca: LineEdit = null
var kit_actual: String = "vivienda"
var _detalle: Label = null
var _pista: Label = null
var _aviso: Label = null
var _aviso_t: float = 0.0
# La bodega de la nave tal como la conto el servidor en la ultima respuesta (un invitado paga de ahi).
var _bodega: Dictionary = {}
var _fantasma: MeshInstance3D = null
var _resalte: MeshInstance3D = null
var _mat_ok: StandardMaterial3D = null
var _mat_mal: StandardMaterial3D = null
var _mat_resalte: StandardMaterial3D = null


func setup(p_pilot: Node3D, p_planet: Node3D, p_main: Node) -> void:
	fps_pilot = p_pilot
	planet_node = p_planet
	main_manager = p_main


func _ready() -> void:
	name = "ObraModo"
	_construye_ui()
	var red := _red()
	if red:
		red.obra_result.connect(_al_resultado)
		red.obra_catalogo_recibido.connect(_rellena_lista)


# ------------------------------------------------------------
#  Datos
# ------------------------------------------------------------

func _red() -> Node:
	return get_node_or_null("/root/NetworkManager")


func _planet_id() -> String:
	if planet_node != null and is_instance_valid(planet_node) and "player_id" in planet_node:
		return str(planet_node.get("player_id"))
	return ""


func _viviendas() -> Node:
	if planet_node != null and is_instance_valid(planet_node) and "planet_housing" in planet_node:
		var v = planet_node.get("planet_housing")
		return v if (v != null and is_instance_valid(v)) else null
	return null


# La casa en la que se construye: la propia si esta cerca; si no, la mas
# cercana de la que se tenga llave.
func casa() -> Dictionary:
	var red := _red()
	var v := _viviendas()
	if red == null or v == null or fps_pilot == null or not is_instance_valid(fps_pilot):
		return {}
	var mejor: Dictionary = {}
	var mejor_d := ALCANCE_EDICION
	for h in red.get_houses_for_planet(_planet_id()):
		if not (h is Dictionary) or not (bool(h.get("mio", false)) or bool(h.get("llave", false))):
			continue
		var nodo: Node3D = v.nodo_de_casa(str(h.get("id", "")))
		if nodo == null:
			continue
		var d := fps_pilot.global_position.distance_to(nodo.global_position)
		if d < mejor_d or (bool(h.get("mio", false)) and d <= ALCANCE_EDICION and not bool(mejor.get("mio", false))):
			mejor = h
			mejor_d = d
	return mejor


func holder() -> Node3D:
	var v := _viviendas()
	var c := casa()
	if v == null or c.is_empty():
		return null
	return v.nodo_de_casa(str(c["id"]))


# El giro de la rejilla de la obra de la casa en la que se construye (rad).
func rejilla() -> float:
	return Geo.rejilla_de(casa())


# El marco de la rejilla: el holder de la casa girado lo que diga la rejilla. En el
# se apunta, y el fantasma y el resalte van girados con el.
func marco() -> Transform3D:
	var h := holder()
	if h == null:
		return Transform3D()
	return h.global_transform * _giro_rejilla()


func _giro_rejilla() -> Transform3D:
	return Transform3D(Basis(Vector3.UP, rejilla()), Vector3.ZERO)


func gira_rejilla(grados: float) -> void:
	var c := casa()
	if not bool(c.get("mio", false)):
		aviso("Solo el dueño gira la rejilla.", false)
		return
	if esperando:
		return
	esperando = true
	_espera_t = PLAZO_RESPUESTA
	var g := Geo.normaliza_giro(rejilla() + deg_to_rad(grados))
	# A grado entero, para que los numeros sean redondos.
	g = deg_to_rad(roundf(rad_to_deg(g)))
	_red().send_obra_rejilla(g)


func _cat() -> Dictionary:
	var red := _red()
	return red.obra_catalogo if red else {}


func _cfg_voladizo() -> int:
	return int(Ajustes.f("obra_voladizo", 1.0))


func _cfg_pisos() -> int:
	return int(Ajustes.f("obra_pisos", 4.0))


func _acabados_ids() -> Array:
	var red := _red()
	var out: Array = []
	if red:
		for a in red.obra_datos.get("acabados", []):
			out.append(str(a.get("id", "")))
	return out


func por_que_no() -> String:
	if fps_pilot == null or not is_instance_valid(fps_pilot):
		return "Tienes que estar a pie"
	if _cat().is_empty():
		return "Todavía no ha llegado el catálogo de obra"
	if casa().is_empty():
		return "Acércate a tu parcela (o a una de la que tengas llave de obra)"
	return ""


# ------------------------------------------------------------
#  Entrada
# ------------------------------------------------------------

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		match event.keycode:
			KEY_J:
				alterna()
			KEY_ESCAPE:
				if estado != "":
					atras()
					get_viewport().set_input_as_handled()
			KEY_X:
				if estado == "editar":
					quita_seleccionada()
			KEY_G:
				if estado == "editar":
					agarra()
			KEY_Q:
				if estado == "colocando" or estado == "moviendo":
					rota(-1.0, event.shift_pressed)
			KEY_Z:
				if estado == "colocando" or estado == "moviendo":
					rota(1.0, event.shift_pressed)
			KEY_PAGEUP:
				if estado != "":
					cambia_piso(1)
			KEY_PAGEDOWN:
				if estado != "":
					cambia_piso(-1)
	elif event is InputEventMouseButton and event.pressed:
		if estado == "colocando" or estado == "moviendo":
			if event.button_index == MOUSE_BUTTON_LEFT and _captura():
				confirma()
			elif event.button_index == MOUSE_BUTTON_RIGHT:
				atras()
			elif event.button_index == MOUSE_BUTTON_WHEEL_UP:
				rota(-1.0, event.shift_pressed)
			elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
				rota(1.0, event.shift_pressed)


func _captura() -> bool:
	return fps_pilot != null and is_instance_valid(fps_pilot) and bool(fps_pilot.get("is_mouse_captured"))


func alterna() -> void:
	if estado == "":
		var motivo := por_que_no()
		if motivo != "":
			aviso(motivo, false)
			return
		estado = "editar"
		abre_paleta()
		return
	if _panel.visible:
		cierra_paleta()
	else:
		abre_paleta()


func atras() -> void:
	match estado:
		"colocando", "moviendo":
			_quita_fantasma()
			_muestra_original(true)
			estado = "editar"
			tipo_actual = ""
			mover_id = ""
		"editar":
			if _panel.visible:
				cierra_paleta()
			else:
				sale()


func sale() -> void:
	_muestra_original(true)
	_quita_fantasma()
	_quita_resalte()
	_panel.visible = false
	_pista.visible = false
	estado = ""
	tipo_actual = ""
	mover_id = ""
	seleccionado_id = ""


func abre_paleta() -> void:
	if estado == "colocando" or estado == "moviendo":
		atras()
	_rellena_lista()
	_panel.visible = true
	_libera_raton(true)


func cierra_paleta() -> void:
	_panel.visible = false
	_libera_raton(false)


func _libera_raton(libre: bool) -> void:
	if DisplayServer.get_name() == "headless":
		return
	if fps_pilot != null and is_instance_valid(fps_pilot) and fps_pilot.has_method("_capture_mouse"):
		fps_pilot._capture_mouse(not libre)


func inicia_colocacion(tipo: String) -> void:
	if not _cat().has(tipo):
		return
	_quita_fantasma()
	estado = "colocando"
	tipo_actual = tipo
	mover_id = ""
	giro = 0.0
	_panel.visible = false
	_libera_raton(false)
	_crea_fantasma(tipo, acabado)


func agarra() -> void:
	if seleccionado_id == "":
		return
	for p in casa().get("piezas", []):
		if str(p["id"]) == seleccionado_id:
			if str(p["r"]) != "l":
				aviso("Las piezas de rejilla no se mueven: quítala con [X] y ponla en otro sitio.", false)
				return
			mover_id = seleccionado_id
			tipo_actual = str(p["tipo"])
			giro = float(p.get("giro", 0.0))
			piso = int(p.get("p", 0))
			estado = "moviendo"
			_quita_resalte()
			_crea_fantasma(tipo_actual, str(p.get("acabado", "piedra")))
			return


func rota(signo: float, fino: bool) -> void:
	var e: Dictionary = _cat().get(tipo_actual, {})
	if str(e.get("ranura", "")) == "libre":
		giro = Geo.normaliza_giro(giro + signo * (PASO_GIRO_FINO if fino else PASO_GIRO))
	else:
		giro = Geo.normaliza_giro(giro + signo * PI / 2.0)


func cambia_piso(d: int) -> void:
	piso = clampi(piso + d, 0, _cfg_pisos())
	aviso(Idioma.t("Piso %d") % piso, true)


func confirma() -> bool:
	if esperando or ultima.is_empty():
		return false
	if not bool(ultima.get("ok", false)):
		aviso(Geo.motivo_legible(str(ultima.get("motivo", ""))), false)
		return false
	var red := _red()
	var c := casa()
	if red == null or c.is_empty():
		return false
	esperando = true
	_espera_t = PLAZO_RESPUESTA
	var p: Dictionary = ultima["pieza"]
	if estado == "moviendo":
		red.send_obra_mover(str(c["id"]), _planet_id(), mover_id, float(p["x"]), float(p["z"]), int(p["p"]), float(p["giro"]))
	else:
		var d := _propuesta()
		red.send_obra_poner(str(c["id"]), _planet_id(), d)
	return true


func quita_seleccionada() -> void:
	if seleccionado_id == "" or esperando:
		return
	var c := casa()
	if not bool(c.get("mio", false)):
		aviso("Solo el dueño quita piezas.", false)
		return
	esperando = true
	_espera_t = PLAZO_RESPUESTA
	_red().send_obra_quitar(str(c["id"]), _planet_id(), seleccionado_id)


func _al_resultado(info: Dictionary) -> void:
	if info.get("bodega") is Dictionary:
		_bodega = info["bodega"]
	esperando = false
	_espera_t = 0.0
	var op := str(info.get("op", ""))
	if bool(info.get("ok", false)):
		if op == "mover":
			_quita_fantasma()
			estado = "editar"
			mover_id = ""
			tipo_actual = ""
			aviso("Movida", true)
		elif op == "rejilla":
			aviso(Idioma.t("Rejilla girada a %d°") % roundi(rad_to_deg(wrapf(float(info.get("rejilla", 0.0)), -PI, PI))), true)
			_muestra_rejilla()
		elif op == "quitar":
			var vuelto: Dictionary = info.get("vuelto", {})
			var txt := "Desmontada"
			if not vuelto.is_empty():
				var partes: Array = []
				for k in vuelto:
					partes.append("%d %s" % [int(vuelto[k]), k])
				txt += Idioma.t(": vuelve al almacén ") + ", ".join(partes)
			aviso(txt, true)
			seleccionado_id = ""
		else:
			aviso("Puesta", true)
	else:
		var m := str(info.get("motivo", ""))
		var txt := Geo.motivo_legible(m)
		if m == "faltan_materiales":
			txt = Idioma.t("Faltan %d de %s en %s.") % [int(info.get("n", 0)), str(info.get("falta", "material")),
				"tu bodega" if str(info.get("de", "")) == "bodega" else "el almacén de la casa"]
		aviso(txt, false)


# ------------------------------------------------------------
#  Apuntar
# ------------------------------------------------------------

func _camara() -> Camera3D:
	if camara_forzada != null and is_instance_valid(camara_forzada):
		return camara_forzada
	return get_viewport().get_camera_3d()


func _rayo() -> Array:
	var h := holder()
	var cam := _camara()
	if h == null or cam == null:
		return []
	var inv := marco().affine_inverse()
	return [inv * cam.global_position, (inv.basis * -cam.global_transform.basis.z).normalized()]


# Lo que se propondria al servidor apuntando con el rayo `r` (coordenadas de la
# casa) al plano del piso actual: {tipo, acabado, p, i, j, lado, giro} o {x, z}.
# Funcion pura del rayo, para los bancos.
static func propuesta_para(o: Vector3, d: Vector3, e: Dictionary, p_piso: int, p_giro: float, p_acabado: String, fino: bool) -> Dictionary:
	if absf(d.y) < 1e-4:
		return {}
	var t := (p_piso * Geo.ALTO - o.y) / d.y
	if t <= 0.0 or t > ALCANCE_APUNTAR:
		return {}
	var q := o + d * t
	var out := {"tipo": str(e["id"]), "acabado": p_acabado, "p": p_piso, "giro": p_giro}
	var ranura := str(e.get("ranura", ""))
	if ranura == "libre":
		var paso := 0.5 if fino else 0.001
		out["x"] = snappedf(q.x, paso)
		out["z"] = snappedf(q.z, paso)
		return out
	var fx := q.x / Geo.CELDA
	var fz := q.z / Geo.CELDA
	var i := int(roundf(fx))
	var j := int(roundf(fz))
	if ranura == "borde":
		var dx := fx - i
		var dz := fz - j
		if absf(dx) > absf(dz):
			out["lado"] = "x"
			out["i"] = i if dx > 0.0 else i - 1
			out["j"] = j
		else:
			out["lado"] = "z"
			out["i"] = i
			out["j"] = j if dz > 0.0 else j - 1
	else:
		out["i"] = i
		out["j"] = j
	return out


func _propuesta() -> Dictionary:
	var r := _rayo()
	var e: Dictionary = _cat().get(tipo_actual, {})
	if r.is_empty() or e.is_empty():
		return {}
	return propuesta_para(r[0], r[1], e, piso, giro, acabado, Teclas.pulsada(KEY_CTRL))


func _process(delta: float) -> void:
	if esperando:
		_espera_t -= delta
		if _espera_t <= 0.0:
			esperando = false
			aviso("El servidor no ha contestado", false)
	if _aviso_t > 0.0:
		_aviso_t -= delta
		if _aviso_t <= 0.0:
			_aviso.visible = false
	if estado == "":
		return
	if not _panel.visible and fps_pilot != null and is_instance_valid(fps_pilot) \
			and not bool(fps_pilot.get("is_mouse_captured")) and DisplayServer.get_name() != "headless":
		fps_pilot._capture_mouse(true)
	var motivo := por_que_no()
	if motivo != "":
		aviso(motivo, false)
		sale()
		return
	if estado == "colocando" or estado == "moviendo":
		_actualiza_fantasma()
	else:
		_actualiza_seleccion()
	_actualiza_pista()


func _actualiza_fantasma() -> void:
	if _fantasma == null or not is_instance_valid(_fantasma):
		return
	var d := _propuesta()
	if d.is_empty():
		_fantasma.visible = false
		ultima = {}
		return
	if estado == "moviendo":
		d["tipo"] = tipo_actual
	var c := casa()
	var red := _red()
	var cand := Geo.candidata(_cat(), _acabados_ids(), d, _cfg_pisos())
	if not bool(cand["ok"]):
		ultima = cand
		_fantasma.visible = false
		return
	var pieza: Dictionary = cand["pieza"]
	var v := Geo.valida(_cat(), red.deco_catalogo if red else {}, c, pieza, _cfg_voladizo(), mover_id)
	ultima = {"ok": bool(v["ok"]), "motivo": str(v.get("motivo", "")), "pieza": pieza}
	_fantasma.visible = true
	_fantasma.transform = _giro_rejilla() * Obra.transform_dibujo(pieza, _cat().get(str(pieza.get("tipo", "")), {}))
	_fantasma.material_overlay = _mat("ok") if bool(v["ok"]) else _mat("mal")


func _actualiza_seleccion() -> void:
	seleccionado_id = ""
	var r := _rayo()
	if _panel.visible or r.is_empty():
		_quita_resalte()
		return
	var mejor := INF
	var elegido: Dictionary = {}
	var cat := _cat()
	for p in casa().get("piezas", []):
		var e: Dictionary = cat.get(str(p["tipo"]), {})
		if e.is_empty():
			continue
		var f := Geo.forma(p, e)
		var rect: Dictionary = f["rect"]
		var tr: Array = f["tramo"]
		var caja := {"ancho": float(rect["hx"]) * 2.0, "fondo": float(rect["hz"]) * 2.0,
			"alto": float(tr[1]) - float(tr[0]), "elevacion": 0.0, "montaje": "suelo"}
		var g := atan2(-float(rect["exz"]), float(rect["exx"]))
		var t := DecoModo.rayo_contra_objeto(r[0], r[1], caja, float(rect["cx"]), float(rect["cz"]), g, float(tr[0]))
		if t >= 0.0 and t < mejor and t <= ALCANCE_APUNTAR:
			mejor = t
			elegido = {"p": p, "caja": caja, "g": g, "rect": rect, "y": float(tr[0])}
	if elegido.is_empty():
		_quita_resalte()
		return
	seleccionado_id = str(elegido["p"]["id"])
	_pon_resalte(elegido)


# ------------------------------------------------------------
#  Fantasma y resalte
# ------------------------------------------------------------

func _crea_fantasma(tipo: String, acab: String) -> void:
	_quita_fantasma()
	var h := holder()
	if h == null:
		return
	_fantasma = MeshInstance3D.new()
	_fantasma.name = "FantasmaObra"
	var e: Dictionary = _cat().get(tipo, {})
	var m := Obra._malla(Obra.ruta_de(tipo, acab, e))
	if m == null:
		var b := BoxMesh.new()
		b.size = Vector3(float(e.get("ancho", 1.0)), float(e.get("alto", 1.0)), float(e.get("fondo", 1.0)))
		m = b
	_fantasma.mesh = m
	_fantasma.transparency = 0.35
	_fantasma.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_fantasma.visible = false
	h.add_child(_fantasma)
	_muestra_original(false)


func _quita_fantasma() -> void:
	if _fantasma != null and is_instance_valid(_fantasma):
		_fantasma.queue_free()
	_fantasma = null
	ultima = {}


# La pieza que se mueve no se esconde (va en un MultiMesh): se avisa en la pista.
func _muestra_original(_si: bool) -> void:
	pass


func _mat(k: String) -> StandardMaterial3D:
	if _mat_ok == null:
		_mat_ok = _material(Color(0.25, 1.0, 0.35, 0.40))
		_mat_mal = _material(Color(1.0, 0.25, 0.20, 0.45))
		_mat_resalte = _material(Color(1.0, 0.85, 0.2, 0.28))
	return _mat_ok if k == "ok" else (_mat_mal if k == "mal" else _mat_resalte)


func _material(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color = c
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m


func _pon_resalte(sel: Dictionary) -> void:
	var h := holder()
	if h == null:
		return
	if _resalte == null or not is_instance_valid(_resalte):
		_resalte = MeshInstance3D.new()
		_resalte.name = "ResalteObra"
		_resalte.mesh = BoxMesh.new()
		_resalte.material_override = _mat("resalte")
		_resalte.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if _resalte.get_parent() != h:
		if _resalte.get_parent() != null:
			_resalte.get_parent().remove_child(_resalte)
		h.add_child(_resalte)
	var caja: Dictionary = sel["caja"]
	(_resalte.mesh as BoxMesh).size = Vector3(float(caja["ancho"]) + 0.06, float(caja["alto"]) + 0.06, float(caja["fondo"]) + 0.06)
	var rect: Dictionary = sel["rect"]
	_resalte.transform = _giro_rejilla() * Transform3D(Basis(Vector3.UP, float(sel["g"])),
		Vector3(float(rect["cx"]), float(sel["y"]) + float(caja["alto"]) * 0.5, float(rect["cz"])))
	_resalte.visible = true


func _quita_resalte() -> void:
	if _resalte != null and is_instance_valid(_resalte):
		_resalte.visible = false


# ------------------------------------------------------------
#  Interfaz
# ------------------------------------------------------------

func _construye_ui() -> void:
	_capa = CanvasLayer.new()
	_capa.name = "CapaObra"
	_capa.layer = 25
	add_child(_capa)

	_panel = PanelContainer.new()
	_panel.name = "PanelObra"
	_panel.visible = false
	_panel.anchor_bottom = 1.0
	_panel.offset_left = BORDE
	_panel.offset_right = BORDE + ANCHO_PANEL
	_panel.offset_top = BORDE
	_panel.offset_bottom = -BORDE
	_capa.add_child(_panel)
	var margen := MarginContainer.new()
	for lado in ["left", "right", "top", "bottom"]:
		margen.add_theme_constant_override("margin_" + lado, 12)
	_panel.add_child(margen)
	var caja := VBoxContainer.new()
	caja.add_theme_constant_override("separation", 6)
	margen.add_child(caja)

	var titulo := Label.new()
	titulo.text = "🏗 Construir"
	caja.add_child(UIStyle.cabecera(titulo))

	var fila_ac := HBoxContainer.new()
	caja.add_child(fila_ac)
	var et := Label.new()
	et.text = "Acabado:"
	fila_ac.add_child(et)
	_acabados = OptionButton.new()
	_acabados.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_acabados.item_selected.connect(func(i):
		acabado = str(_acabados.get_item_metadata(i))
		_muestra_detalle())
	fila_ac.add_child(_acabados)

	# La rejilla de la obra entera: solo la gira el dueño.
	var fila_rej := HBoxContainer.new()
	fila_rej.add_theme_constant_override("separation", 4)
	caja.add_child(fila_rej)
	_rejilla_lbl = Label.new()
	_rejilla_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	fila_rej.add_child(_rejilla_lbl)
	for paso in [-15.0, -1.0, 1.0, 15.0]:
		var b := Button.new()
		b.text = "%+d°" % int(paso)
		b.tooltip_text = Idioma.t("Gira toda la obra alrededor del centro de la parcela")
		b.pressed.connect(func(): gira_rejilla(paso))
		fila_rej.add_child(b)
		_rejilla_btns.append(b)

	var fila_kit := HBoxContainer.new()
	caja.add_child(fila_kit)
	var et_kit := Label.new()
	et_kit.text = "Kit:"
	fila_kit.add_child(et_kit)
	_kits = OptionButton.new()
	_kits.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_kits.item_selected.connect(func(i):
		kit_actual = str(_kits.get_item_metadata(i))
		_rellena_piezas())
	fila_kit.add_child(_kits)

	_busca = LineEdit.new()
	_busca.placeholder_text = Idioma.t("Buscar pieza (en todos los kits)…")
	_busca.clear_button_enabled = true
	_busca.text_changed.connect(func(_t): _rellena_piezas())
	caja.add_child(_busca)

	_lista = ItemList.new()
	_lista.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_lista.custom_minimum_size = Vector2(0, 260)
	_lista.item_activated.connect(func(i): inicia_colocacion(str(_lista.get_item_metadata(i))))
	_lista.item_selected.connect(func(_i): _muestra_detalle())
	caja.add_child(_lista)

	_detalle = Label.new()
	_detalle.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_detalle.add_theme_font_size_override("font_size", 12)
	_detalle.add_theme_color_override("font_color", Color(0.75, 0.8, 0.9))
	_detalle.custom_minimum_size = Vector2(0, 60)
	caja.add_child(_detalle)

	var fila := HBoxContainer.new()
	caja.add_child(fila)
	var poner := Button.new()
	poner.text = "Colocar"
	poner.pressed.connect(func():
		var sel := _lista.get_selected_items()
		if sel.size() > 0:
			inicia_colocacion(str(_lista.get_item_metadata(sel[0]))))
	fila.add_child(poner)
	var cerrar := Button.new()
	cerrar.text = "Cerrar [J]"
	cerrar.pressed.connect(func(): cierra_paleta())
	fila.add_child(cerrar)

	_pista = Label.new()
	_pista.visible = false
	_pista.anchor_left = 0.5
	_pista.anchor_right = 0.5
	_pista.anchor_top = 1.0
	_pista.anchor_bottom = 1.0
	_pista.offset_left = -420
	_pista.offset_right = 420
	_pista.offset_top = -86
	_pista.offset_bottom = -40
	_pista.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_pista.add_theme_font_size_override("font_size", 14)
	_pista.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	_pista.add_theme_constant_override("outline_size", 6)
	_capa.add_child(_pista)

	_aviso = Label.new()
	_aviso.visible = false
	_aviso.anchor_left = 0.5
	_aviso.anchor_right = 0.5
	_aviso.anchor_top = 0.62
	_aviso.anchor_bottom = 0.62
	_aviso.offset_left = -400
	_aviso.offset_right = 400
	_aviso.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_aviso.add_theme_font_size_override("font_size", 18)
	_aviso.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	_aviso.add_theme_constant_override("outline_size", 8)
	_capa.add_child(_aviso)


func _rellena_lista() -> void:
	if _lista == null:
		return
	var red := _red()
	if red == null:
		return
	_acabados.clear()
	for a in red.obra_datos.get("acabados", []):
		_acabados.add_item(str(a.get("nombre", a.get("id", ""))))
		_acabados.set_item_metadata(_acabados.item_count - 1, str(a.get("id", "")))
		if str(a.get("id", "")) == acabado:
			_acabados.select(_acabados.item_count - 1)
	# Los kits, en el orden del servidor, con cuantas piezas trae cada uno.
	var cuantas := {}
	for e in red.obra_datos.get("piezas", []):
		var k := str(e.get("kit", "vivienda"))
		cuantas[k] = int(cuantas.get(k, 0)) + 1
	var grupos: Array = red.obra_datos.get("grupos", [])
	if grupos.is_empty():
		grupos = [{"id": "vivienda", "nombre": "Vivienda"}]
	_kits.clear()
	for g in grupos:
		var gid := str(g.get("id", ""))
		if int(cuantas.get(gid, 0)) == 0:
			continue
		_kits.add_item("%s (%d)" % [Idioma.t(str(g.get("nombre", gid))), int(cuantas[gid])])
		_kits.set_item_metadata(_kits.item_count - 1, gid)
		if gid == kit_actual:
			_kits.select(_kits.item_count - 1)
	if _kits.selected < 0 and _kits.item_count > 0:
		_kits.select(0)
		kit_actual = str(_kits.get_item_metadata(0))
	_muestra_rejilla()
	_rellena_piezas()


func _muestra_rejilla() -> void:
	if _rejilla_lbl == null:
		return
	var mia := bool(casa().get("mio", false))
	_rejilla_lbl.text = Idioma.t("Rejilla: %d°") % roundi(rad_to_deg(wrapf(rejilla(), -PI, PI)))
	for b in _rejilla_btns:
		(b as Button).disabled = not mia


# La lista de piezas: las del kit elegido o, si se esta buscando, las de todos los kits que casen.
func _rellena_piezas() -> void:
	var red := _red()
	if red == null or _lista == null:
		return
	var filtro := _busca.text.strip_edges().to_lower() if _busca != null else ""
	var nombre_kit := {}
	for g in red.obra_datos.get("grupos", []):
		nombre_kit[str(g.get("id", ""))] = Idioma.t(str(g.get("nombre", "")))
	_lista.clear()
	for e in red.obra_datos.get("piezas", []):
		var k := str(e.get("kit", "vivienda"))
		var nombre := Idioma.t(str(e.get("nombre", e.get("id", ""))))
		if filtro == "":
			if k != kit_actual:
				continue
		elif not (filtro in nombre.to_lower() or filtro in str(e.get("id", "")).to_lower()):
			continue
		var grupo: String = str({"celda": "▦", "volumen": "▤", "borde": "▮", "libre": "✦"}.get(str(e.get("ranura", "")), "·"))
		var txt := "%s  %s" % [grupo, nombre]
		if filtro != "" and k != "vivienda":
			txt += "  ·  " + str(nombre_kit.get(k, k))
		_lista.add_item(txt)
		_lista.set_item_metadata(_lista.item_count - 1, str(e["id"]))
		_lista.set_item_tooltip(_lista.item_count - 1, "%.1f × %.1f m, %.1f m de alto" % [float(e.get("ancho", 0)), float(e.get("fondo", 0)), float(e.get("alto", 0))])
	_muestra_detalle()


# El coste de la pieza elegida con el acabado elegido, y lo que hay para pagarlo.
func _muestra_detalle() -> void:
	var sel := _lista.get_selected_items()
	var c := casa()
	var mia := bool(c.get("mio", false))
	var de_donde := "almacén de la casa" if mia else "tu bodega"
	if sel.is_empty():
		_detalle.text = Idioma.t("Elige una pieza. Se paga con material del %s.") % de_donde
		return
	var e: Dictionary = _cat().get(str(_lista.get_item_metadata(sel[0])), {})
	var red := _red()
	var ac: Dictionary = {}
	for a in red.obra_datos.get("acabados", []):
		if str(a.get("id", "")) == acabado:
			ac = a
	var fuente: Dictionary = c.get("almacen", {}) if mia else _bodega
	var lineas: Array = []
	var factor := float(ac.get("factor", 1.0))
	var n := maxi(1, int(roundf(float(e.get("n", 1)) * factor)))
	lineas.append(_linea_coste(n, ac.get("clases", []), fuente))
	if int(e.get("vidrio", 0)) > 0:
		lineas.append(_linea_coste(int(e["vidrio"]), red.obra_datos.get("vidrio", []), fuente))
	_detalle.text = Idioma.t("%s\nCuesta: %s\nSe paga del %s.") % [Idioma.t(str(e.get("nombre", ""))), "  ·  ".join(lineas), de_donde]
	if Obra.es_de_kit(e):
		_detalle.text += Idioma.t("\n%.1f × %.1f m. Pieza de pueblo: se ve como en el pueblo; el acabado solo dice con qué se paga.") % [
			float(e.get("ancho", 0)), float(e.get("fondo", 0))]


static func _linea_coste(n: int, clases: Array, fuente: Dictionary) -> String:
	var hay := 0
	for k in clases:
		hay = maxi(hay, int(fuente.get(str(k), 0)))
	return Idioma.t("%d de %s (tienes %d)") % [n, " / ".join(clases), hay]


func _actualiza_pista() -> void:
	_pista.visible = not _panel.visible
	var c := casa()
	var donde := "tu parcela" if bool(c.get("mio", false)) else Idioma.t("la parcela de ") + str(c.get("ownerName", "?"))
	match estado:
		"editar":
			var quitar := "  ·  [X] quitar" if bool(c.get("mio", false)) else ""
			_pista.text = Idioma.t("Obra en %s · piso %d  ·  [J] paleta%s  ·  [G] mover pieza libre  ·  [RePág]/[AvPág] piso  ·  [Esc] salir") % [donde, piso, quitar]
		"colocando", "moviendo":
			var e: Dictionary = _cat().get(tipo_actual, {})
			var txt := Idioma.t("%s · piso %d  ·  clic: poner  ·  [Q]/[Z] o rueda: girar  ·  [RePág]/[AvPág] piso  ·  clic dcho: cancelar") % [str(e.get("nombre", "")), piso]
			if str(e.get("ranura", "")) == "libre":
				txt += "  ·  [Ctrl] a medio metro"
			if not ultima.is_empty() and not bool(ultima.get("ok", false)):
				txt += "\n" + Geo.motivo_legible(str(ultima.get("motivo", "")))
			_pista.text = txt


func aviso(texto: String, bien: bool) -> void:
	_aviso.text = texto
	_aviso.add_theme_color_override("font_color", Color(0.6, 1.0, 0.65) if bien else Color(1.0, 0.6, 0.5))
	_aviso.visible = true
	_aviso_t = 2.5
