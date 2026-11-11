extends Node3D

# ============================================================
#  LA CANTINA Y LA TIENDA DE UN PUEBLO, POR DENTRO
#
#  Uno por cada pb_cantina y pb_tienda del plano (PuebloDesierto._monta_locales),
#  con la misma transformacion que su pieza: la puerta en -Z, como en el kit
#  (tools/blender_pueblo_kit.py, cantina_dentro y tienda_dentro). Los muros de
#  fuera ya son huecos y tienen la puerta abierta de verdad: se entra andando,
#  sin cortes. Aqui va lo de dentro:
#
#   - la sala (<pieza>_dentro.glb: suelo, vigas, barra, mesas, estanterias...),
#     que solo se dibuja de cerca, y su colision (cajas del kit);
#   - de cerca (CERCA m) las luces de la sala, la gente (camarero y dos
#     parroquianos; el chatarrero) y, en la cantina, cuatro tragaperras
#     «Orbital 5» (TragaperrasMaquina.gd y su panel) y la radio; lejos (LEJOS),
#     todo eso se suelta;
#   - dentro de la cantina: la pantalla de las carreras (RetransmisionCarrera.gd,
#     con su locutor) y c_cantina_entra {puestoId} cada 30 s, que es lo que deja
#     jugar a las tragaperras (server/locales_pueblo.js lo comprueba con la pose
#     a pie); al salir, c_cantina_sale;
#   - [E]: en una tragaperras, juega; en la barra, el camarero te sirve algo; junto
#     al chatarrero (dentro, o desde la calle por el mostrador), su tienda
#     (TiendaChatarrero.gd).
#
#  SIN_LOCALES=1 (bancos) no monta nada de esto, para medir lo que cuesta.
# ============================================================

const PUEBLO := preload("res://scripts/PuebloDesierto.gd")
const AVATAR := preload("res://scripts/AvatarPersonaje.gd")
const TELE := preload("res://scripts/RetransmisionCarrera.gd")
const LOCUTOR := preload("res://scripts/LocutorCarreras.gd")
const ALTAVOZ := preload("res://scripts/AltavozRadio.gd")
const TRAGA := preload("res://scripts/TragaperrasMaquina.gd")
const TRAGA_PANEL := preload("res://scripts/TragaperrasPanel.gd")
const CANTINA := preload("res://scripts/CantinaCarreras.gd")
const TIENDA_PANEL := preload("res://scripts/TiendaChatarrero.gd")

const CERCA := 26.0
const LEJOS := 34.0
const VE_SALA := 45.0
const VIVO_CADA := 30.0
## Mas lejos que esto (m) la tele del pueblo no se anima.
const TELE_CERCA := 16.0
const ALCANCE_CHATARRERO := 2.6
const ALCANCE_BARRA := 1.1
const CADA := 0.15
## Luces de la sala encendidas a la vez (las mas centradas).
const MAX_LUCES := 7

var tipo := ""                 # "cantina" | "tienda"
var puesto_id := ""
var nombre_pueblo := ""
var pueblo: Node3D = null
## Los bancos: un nodo que hace de piloto (tests/pueblo_real.gd lo pasea por la puerta).
var piloto_banco: Node3D = null
var tragaperras: Array = []
var traga_panel: Node = null
var locutor: Node3D = null

var _n := ""
var _anclas: Dictionary = {}
var _sala := AABB()
## Lo alto del suelo de la sala (la losa que va ALZA por encima de la calle) y las puertas
## [xa, xb] de la fachada (z = _sala.position.z): ver suelo_en().
var _suelo_y := 0.0
var _puertas: Array = []
var _chatarrero := Vector3.ZERO
var _cerca := false
var _dentro := false
var _t := 0.0
var _vivo_t := 0.0
var _temporales: Array = []    # lo que se monta de cerca y se suelta lejos
var _gente: Array = []         # [{av, fijo}]
var _gente_pendiente := false
var _tele: Node = null
var _pantalla: StandardMaterial3D = null
var _pantalla_mi: MeshInstance3D = null
var _tienda: Node = null
var _congelado := false
var _red: Node
var _capa: CanvasLayer
var _label: Label
var _msg := ""
var _msg_t := 0.0
var _frase := 0
var _espejo := false


## p: la pieza del plano (pb_cantina o pb_tienda), en el marco del pueblo.
func monta(p: Dictionary, p_pueblo: Node3D) -> void:
	pueblo = p_pueblo
	_n = str(p.get("n", ""))
	tipo = "cantina" if _n.contains("_cantina") else "tienda"     # pb_cantina, pb_cantina_b, pn_cantina...
	name = "Local_" + tipo
	transform = PUEBLO.transform_pieza(p)
	_red = get_node_or_null("/root/NetworkManager")
	var dentro: Dictionary = p.get("dentro", {}) if p.get("dentro") is Dictionary else {}
	if dentro.is_empty():
		_monta_sala_fija()          # los pueblos sin interior generado (la nieve): la pieza <n>_dentro del kit
	else:
		_anclas = dentro.get("anclas", {}) if dentro.get("anclas") is Dictionary else {}
		var sala: Array = dentro.get("sala", [])
		if sala.size() == 6:
			_sala = AABB(Vector3(float(sala[0]), float(sala[1]), float(sala[2])), Vector3.ZERO) \
				.expand(Vector3(float(sala[3]), float(sala[4]), float(sala[5]))).grow(0.05)
		var ch: Array = _anclas.get("chatarrero", [])
		if not ch.is_empty():
			_chatarrero = _v(ch[0])
		_monta_sala(dentro)
	_mide_suelo()
	add_to_group("local_pueblo")
	_capa = CanvasLayer.new()
	_capa.layer = 11
	add_child(_capa)
	_label = Label.new()
	_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	_label.offset_top = -196
	_label.offset_bottom = -152
	_label.offset_left = -460
	_label.offset_right = 460
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_label.add_theme_font_size_override("font_size", 18)
	_label.add_theme_color_override("font_color", Color(1.0, 0.85, 0.55))
	_label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	_label.add_theme_constant_override("outline_size", 6)
	_capa.add_child(_label)
	if tipo == "cantina" and _red and _red.has_signal("cantina"):
		_red.cantina.connect(_al_cantina)


## La sala que ha generado el servidor (server/interiores.js): una MultiMesh por pieza del kit pbi_
## (con el tinte de la paleta del pueblo en las tenibles), el suelo embaldosado y la colision.
func _monta_sala(dentro: Dictionary) -> void:
	if dentro.is_empty():
		return
	var kit := PUEBLO.kit()
	var int_kit: Dictionary = kit.get("interior", {})
	var tenibles: Array = int_kit.get("tenibles", [])
	var solidos: Dictionary = kit.get("piezas", {})
	var grupos: Dictionary = {}           # n -> [[Transform3D, Color]]
	var cuerpo := StaticBody3D.new()
	cuerpo.name = "Muebles"
	var piezas: Array = _piezas_de(dentro)
	# El suelo: parches de 1 m de la pieza que diga el servidor (los del borde, recortados)
	var suelo := str(dentro.get("suelo", ""))
	var alza := float(dentro.get("alza", 0.0))
	if suelo != "" and _sala.size != Vector3.ZERO:
		var x0 := _sala.position.x + 0.05
		var z0 := _sala.position.z + 0.05
		var x1 := _sala.end.x - 0.05
		var z1 := _sala.end.z - 0.05
		var x := x0
		while x < x1 - 0.001:
			var sx := minf(1.0, x1 - x)
			var z := z0
			while z < z1 - 0.001:
				var sz := minf(1.0, z1 - z)
				piezas.append({"n": suelo, "x": x + sx * 0.5, "y": alza, "z": z + sz * 0.5, "r": 0, "e": [sx, 1.0, sz]})
				z += 1.0
			x += 1.0
	for p in piezas:
		var n := str(p.get("n", ""))
		var r := int(p.get("r", 0)) % 4
		var e := Vector3.ONE
		if p.get("e") is Array and (p["e"] as Array).size() == 3:
			e = Vector3(float(p["e"][0]), float(p["e"][1]), float(p["e"][2]))
		var o := Vector3(float(p.get("x", 0.0)), float(p.get("y", 0.0)), float(p.get("z", 0.0)))
		var giro := Basis(Vector3.UP, -float(r) * PI * 0.5)
		var col := Color(1, 1, 1)
		if p.has("t"):
			col = Color.html(str(p["t"])).srgb_to_linear()
		if not grupos.has(n):
			grupos[n] = []
		grupos[n].append([Transform3D(giro * Basis.from_scale(e), o), col])
		for c in solidos.get(n, []):
			var q := PUEBLO._rq(float(c[0]) * e.x, float(c[2]) * e.z, r)
			var t := Vector3(float(c[3]) * e.x, float(c[4]) * e.y, float(c[5]) * e.z)
			if r % 2 == 1:
				t = Vector3(t.z, t.y, t.x)
			_caja(cuerpo, o + Vector3(q.x, float(c[1]) * e.y, q.y), t)
	for c in dentro.get("solidos", []):
		_caja(cuerpo, Vector3(float(c[0]), float(c[1]), float(c[2])), Vector3(float(c[3]), float(c[4]), float(c[5])))
	add_child(cuerpo)
	for n in grupos.keys():
		var m := PUEBLO.malla(n)
		if m == null:
			continue
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		var tinte: bool = n in tenibles
		mm.use_colors = tinte
		mm.mesh = m
		var lista: Array = grupos[n]
		mm.instance_count = lista.size()
		for i in lista.size():
			mm.set_instance_transform(i, lista[i][0])
			if tinte:
				mm.set_instance_color(i, lista[i][1])
		var mmi := MultiMeshInstance3D.new()
		mmi.name = n
		mmi.multimesh = mm
		# Dentro no entra el sol: sin sombras. Se ve por la puerta desde la calle, pero no de lejos.
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mmi.visibility_range_end = VE_SALA
		mmi.visibility_range_end_margin = 10.0
		mmi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
		add_child(mmi)


## Las piezas de la sala como diccionarios {n, x, y, z, r, e, t}. Llegan compactadas en `pz`
## (server/interiores.js, paraCliente): tablas de nombres y tintes y 9 numeros por pieza.
static func _piezas_de(dentro: Dictionary) -> Array:
	if not dentro.get("pz") is Dictionary:
		return (dentro.get("piezas", []) as Array).duplicate()
	var pz: Dictionary = dentro["pz"]
	var nombres: Array = pz.get("n", [])
	var tintes: Array = pz.get("t", [])
	var q: Array = pz.get("q", [])
	var out: Array = []
	var i := 0
	while i + 8 < q.size():
		var p := {"n": str(nombres[int(q[i])]), "x": float(q[i + 2]), "y": float(q[i + 3]), "z": float(q[i + 4]),
			"r": int(q[i + 5]), "e": [float(q[i + 6]), float(q[i + 7]), float(q[i + 8])]}
		var ti := int(q[i + 1])
		if ti >= 0:
			p["t"] = tintes[ti]
		out.append(p)
		i += 9
	return out


## Interior fijo: una sola pieza <n>_dentro del kit, con sus anclas (sala, luz, traga, tele, barra,
## camarero, parroquiano) y sus cajas; el chatarrero, en el ancla puestero de la pieza de fuera.
func _monta_sala_fija() -> void:
	var kit := PUEBLO.kit()
	var anclas: Dictionary = kit.get("anclas", {})
	_anclas = anclas.get(_n + "_dentro", {})
	var sala: Array = _anclas.get("sala", [])
	if sala.size() == 2:
		_sala = AABB(_v(sala[0]), Vector3.ZERO).expand(_v(sala[1])).grow(0.05)
	var pst: Array = (anclas.get(_n, {}) as Dictionary).get("puestero", [])
	if not pst.is_empty():
		_chatarrero = _v(pst[0])
	var m := PUEBLO.malla(_n + "_dentro")
	if m != null:
		var mi := MeshInstance3D.new()
		mi.name = "Sala"
		mi.mesh = m
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.visibility_range_end = VE_SALA
		mi.visibility_range_end_margin = 10.0
		mi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
		add_child(mi)
	var cuerpo := StaticBody3D.new()
	cuerpo.name = "Muebles"
	for c in (kit.get("piezas", {}) as Dictionary).get(_n + "_dentro", []):
		_caja(cuerpo, Vector3(float(c[0]), float(c[1]), float(c[2])), Vector3(float(c[3]), float(c[4]), float(c[5])))
	add_child(cuerpo)


static func _caja(cuerpo: StaticBody3D, c: Vector3, t: Vector3) -> void:
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(maxf(t.x, 0.05), maxf(t.y, 0.05), maxf(t.z, 0.05))
	cs.shape = box
	cs.position = c
	cuerpo.add_child(cs)


## Donde se pone el chatarrero (para que PuebloDesierto no ponga ahi otro puestero), en el marco de la pieza.
## El suelo de la sala: la losa mas grande de la colision que quede a ras de suelo; y las puertas
## (las aberturas de la cascara que llegan al suelo; los mostradores a la calle no).
func _mide_suelo() -> void:
	var mejor := 0.0
	var m := get_node_or_null("Muebles")
	if m != null:
		for cs in m.get_children():
			if not (cs is CollisionShape3D and (cs as CollisionShape3D).shape is BoxShape3D):
				continue
			var t: Vector3 = ((cs as CollisionShape3D).shape as BoxShape3D).size
			var arriba: float = (cs as CollisionShape3D).position.y + t.y * 0.5
			if arriba < 0.6 and t.x * t.z > mejor:
				mejor = t.x * t.z
				_suelo_y = maxf(arriba, 0.0)
	_puertas.clear()
	var an: Dictionary = (PUEBLO.kit().get("anclas", {}) as Dictionary).get(_n, {})
	for a in an.get("abertura", []):
		if a is Array and (a as Array).size() >= 5 and float(a[1]) < 0.3:
			_puertas.append([minf(float(a[0]), float(a[3])), maxf(float(a[0]), float(a[3]))])


## A que altura (en el marco del local) se pisa en el punto global `g`, o NAN si no es cosa del local.
## La sala tiene la losa del suelo un palmo por encima de la calle, y el piloto a pie
## (PilotFPSController) se pega al suelo que calcula a mano -el del pueblo, sin la losa-:
## eso lo hundia en ella, y la capsula se zafaba hacia donde podia (a veces, por la puerta, a la
## calle); y entrar era chocar con el canto de la losa, que habia que saltar. Con esto el suelo
## a mano sube a la losa dentro y, delante de cada puerta, en rampa.
const RAMPA_LLENA := 0.6     # de la cara de dentro de la fachada hacia fuera: ya a ras de la losa (radio + margen)
const RAMPA := 1.8           # y aqui ya a ras de la calle
func suelo_en(g: Vector3) -> float:
	if _suelo_y <= 0.0 or _sala.size == Vector3.ZERO:
		return NAN
	var l := to_local(g)
	if l.y < -1.5 or l.y > 1.2:
		return NAN
	var x0 := _sala.position.x + 0.05
	var x1 := _sala.end.x - 0.05
	var z0 := _sala.position.z + 0.05
	var z1 := _sala.end.z - 0.05
	if l.x >= x0 and l.x <= x1 and l.z >= z0 and l.z <= z1:
		return _suelo_y
	if l.z < z0 and l.z > z0 - RAMPA:
		for pu in _puertas:
			if l.x >= float(pu[0]) - 0.1 and l.x <= float(pu[1]) + 0.1:
				return _suelo_y * clampf((l.z - (z0 - RAMPA)) / (RAMPA - RAMPA_LLENA), 0.0, 1.0)
	return NAN


func sitio_chatarrero() -> Vector3:
	return _chatarrero


func en_sala(l: Vector3) -> bool:
	return _sala.has_point(l)


static func _v(a) -> Vector3:
	return Vector3(float(a[0]), float(a[1]), float(a[2]))


func _exit_tree() -> void:
	if _dentro and tipo == "cantina":
		_manda({"type": "c_cantina_sale"})
	_suelta_piloto()
	for n in [traga_panel, _tienda]:
		if n != null and is_instance_valid(n):
			n.queue_free()


# ------------------------------------------------------------
#  Para TragaperrasMaquina (lo que en la ciudad hace el metro)
# ------------------------------------------------------------

func _luz(padre: Node3D, pos: Vector3, alcance: float, energia: float, color: Color) -> OmniLight3D:
	var l := OmniLight3D.new()
	l.position = pos
	l.omni_range = alcance
	l.light_energy = energia
	l.light_color = color
	l.shadow_enabled = false
	padre.add_child(l)
	return l


func _rotulo(padre: Node3D, texto: String, pos: Vector3, giro_y: float, fuente: int, pixel: float,
		color: Color = Color(1.0, 1.0, 1.0), contorno: int = 8) -> Label3D:
	var r := Label3D.new()
	r.text = texto
	r.font_size = fuente
	r.pixel_size = pixel
	r.modulate = color
	r.outline_size = contorno
	r.position = pos
	r.rotation.y = giro_y
	if _espejo:
		r.scale.x = -1.0
	padre.add_child(r)
	return r


# ------------------------------------------------------------
#  Cada cuadro
# ------------------------------------------------------------

func _piloto() -> Node3D:
	if piloto_banco != null and is_instance_valid(piloto_banco):
		return piloto_banco
	for p in get_tree().get_nodes_in_group("piloto_a_pie"):
		if p is Node3D and (p as Node3D).is_inside_tree() and (p as Node3D).is_visible_in_tree():
			return p
	return null


func _process(delta: float) -> void:
	for g in _gente:
		if is_instance_valid(g["av"]) and not bool(g["fijo"]):
			g["av"].mueve(Vector3.ZERO, true, false, delta)
	if _msg_t > 0.0:
		_msg_t -= delta
	if _congelado and not _algo_abierto():
		_suelta_piloto()
	_t -= delta
	if _t > 0.0:
		return
	_t = CADA
	var piloto := _piloto()
	var l: Vector3
	if piloto != null:
		l = to_local(piloto.global_position)
	else:
		var cam := get_viewport().get_camera_3d()
		if cam == null:
			return
		l = to_local(cam.global_position)
	var d := l.length()
	if not _cerca and d < CERCA:
		_acerca()
	elif _cerca and d > LEJOS:
		_aleja()
	if _cerca and _gente_pendiente:
		_crea_gente()
	var dentro := piloto != null and en_sala(l + Vector3(0.0, 0.3, 0.0))
	if tipo == "cantina":
		if dentro and not _dentro:
			_entra()
		elif not dentro and _dentro:
			_sale()
		if _dentro:
			_vivo_t -= CADA
			if _vivo_t <= 0.0:
				_vivo_t = VIVO_CADA
				_manda({"type": "c_cantina_entra", "puestoId": puesto_id})
			_tele_si_la_miras()
	else:
		_dentro = dentro
	_label.text = _aviso(l) if piloto != null and _cerca else ""


## Si el piloto de este cliente esta dentro (para la ayuda F12).
func piloto_dentro() -> bool:
	return _dentro


## La tele monta un circuito entero en su mundo (y gasta CPU aunque se pinte poco): en el pueblo solo se
## anima mientras se mira, de cerca; si no, se queda con la ultima imagen.
func _tele_si_la_miras() -> void:
	if _tele == null or not is_instance_valid(_tele) or _pantalla_mi == null:
		return
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var a := _pantalla_mi.global_position - cam.global_position
	var d := a.length()
	var mira := -cam.global_transform.basis.z
	var activa: bool = d < TELE_CERCA and mira.dot(a / maxf(d, 0.01)) > (0.2 if _tele.activa else 0.35)
	if activa != _tele.activa:
		_tele.set_activa(activa)


func _aviso(l: Vector3) -> String:
	if _algo_abierto():
		return ""
	if _msg_t > 0.0:
		return _msg
	if tipo == "cantina":
		var t := _traga_en(l)
		if t != null:
			if t.jugador != "" and t.girando():
				return tr("La está usando %s") % t.jugador
			return "[E] Jugar a la tragaperras «Orbital 5»"
		if _en_barra(l):
			return "[E] Pedir algo en la barra"
		return ""
	if _junto_chatarrero(l):
		return "[E] Hablar con el chatarrero (compra y venta)"
	return ""


func _traga_en(l: Vector3) -> Node3D:
	for t in tragaperras:
		# junto() mira en el marco del padre sin giro: se le pasa `l` como si la maquina no estuviera girada
		if is_instance_valid(t) and t.junto(t.position + t.transform.affine_inverse() * l):
			return t
	return null


func _en_barra(l: Vector3) -> bool:
	var b: Array = _anclas.get("barra", [])
	if b.size() < 2 or not en_sala(l + Vector3(0.0, 0.3, 0.0)):
		return false
	var a := _v(b[0])
	var c := _v(b[1])
	var q := Geometry3D.get_closest_point_to_segment(Vector3(l.x, a.y, l.z), a, c)
	return q.distance_to(Vector3(l.x, a.y, l.z)) < ALCANCE_BARRA


func _junto_chatarrero(l: Vector3) -> bool:
	return Vector2(l.x - _chatarrero.x, l.z - _chatarrero.z).length() < ALCANCE_CHATARRERO and absf(l.y - _chatarrero.y) < 2.5


func _algo_abierto() -> bool:
	return (traga_panel != null and is_instance_valid(traga_panel) and traga_panel.abierto) \
		or (_tienda != null and is_instance_valid(_tienda) and _tienda.abierto)


# ------------------------------------------------------------
#  [E]
# ------------------------------------------------------------

func _input(ev: InputEvent) -> void:
	if not _cerca or not (ev is InputEventKey and ev.pressed and not ev.echo and ev.keycode == KEY_E):
		return
	if _algo_abierto():
		return
	var piloto := _piloto()
	if piloto == null:
		return
	var l := to_local(piloto.global_position)
	if interactua(l):
		get_viewport().set_input_as_handled()


## [E] en `l` (marco de la pieza). Devuelve true si habia algo que hacer.
func interactua(l: Vector3) -> bool:
	if tipo == "cantina":
		var t := _traga_en(l)
		if t != null and traga_panel != null:
			traga_panel.abre(t)
			_congela_piloto()
			return true
		if _en_barra(l):
			_frase = (_frase + 1 + randi() % (CANTINA.FRASES_BARRA.size() - 1)) % CANTINA.FRASES_BARRA.size()
			_msg = CANTINA.FRASES_BARRA[_frase]
			_msg_t = 5.0
			for g in _gente:
				if str(g.get("papel", "")) == "camarero" and is_instance_valid(g["av"]):
					g["av"].accion("Interactuar")
			return true
		return false
	if _junto_chatarrero(l):
		abre_tienda()
		return true
	return false


func abre_tienda() -> void:
	if _tienda == null or not is_instance_valid(_tienda):
		_tienda = TIENDA_PANEL.new()
		get_tree().root.add_child(_tienda)
	_tienda.abre(nombre_pueblo)
	_congela_piloto()
	for g in _gente:
		if str(g.get("papel", "")) == "chatarrero" and is_instance_valid(g["av"]):
			g["av"].accion("Saludar")


func _congela_piloto() -> void:
	var p := _piloto()
	if p == null:
		return
	_congelado = true
	p.set("usar_mando", true)
	p.set("mando", Vector2.ZERO)
	if p.has_method("_capture_mouse"):
		p._capture_mouse(false)
	else:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _suelta_piloto() -> void:
	if not _congelado:
		return
	_congelado = false
	var p := _piloto()
	if p == null:
		return
	p.set("usar_mando", false)
	if p.has_method("_capture_mouse"):
		p._capture_mouse(true)


# ------------------------------------------------------------
#  Cerca / lejos
# ------------------------------------------------------------

func _acerca() -> void:
	_cerca = true
	var sin := OS.get_environment("LOCAL_SIN")      # bancos: tele,gente,luces,traga (para medir)
	_espejo = global_transform.basis.determinant() < 0.0
	var luces: Array = (_anclas.get("luz", []) as Array).duplicate()
	var centro := _sala.get_center()
	luces.sort_custom(func(a, b): return Vector2(float(a[0]) - centro.x, float(a[2]) - centro.z).length() \
		< Vector2(float(b[0]) - centro.x, float(b[2]) - centro.z).length())
	for l in ([] if sin.contains("luces") else luces.slice(0, MAX_LUCES)):
		var luz := OmniLight3D.new()
		luz.position = _v(l)
		luz.light_color = Color(float(l[3]), float(l[4]), float(l[5]))
		luz.omni_range = float(l[6])
		luz.omni_attenuation = 1.2
		luz.light_energy = 1.6
		luz.shadow_enabled = false
		add_child(luz)
		_temporales.append(luz)
	_gente_pendiente = not sin.contains("gente")
	if tipo == "cantina":
		var i := 0
		for a in ([] if sin.contains("traga") else _anclas.get("traga", [])):
			var t := TRAGA.new()
			t.name = "Tragaperras%d" % (i + 1)
			t.position = _v(a)
			if (a as Array).size() > 3:
				t.rotation.y = -float(a[3]) * PI * 0.5
			add_child(t)
			t.monta(self, self, i)
			# Dentro no hay sol: sin sombras; y sin su luz propia (la sala ya tiene faroles)
			for gi in t.find_children("*", "GeometryInstance3D", true, false):
				(gi as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			for luz in t.find_children("*", "OmniLight3D", true, false):
				(luz as OmniLight3D).visible = false
			if _espejo:
				t.hornea(true)
			tragaperras.append(t)
			_temporales.append(t)
			i += 1
		traga_panel = TRAGA_PANEL.new()
		get_tree().root.add_child(traga_panel)
		traga_panel.pon_maquinas(tragaperras)
		# La radio del mundo, en dos rincones del techo.
		for esq in [Vector3(-5.6, 3.2, -4.2), Vector3(5.6, 3.2, 4.2)]:
			var altavoz := ALTAVOZ.new()
			altavoz.name = "AltavozRadio"
			altavoz.position = esq
			altavoz.rotation.y = atan2(-esq.x, -esq.z)
			altavoz.alcance = 16.0
			add_child(altavoz)
			_temporales.append(altavoz)
		locutor = LOCUTOR.new()
		locutor.name = "LocutorCarreras"
		var te: Array = (_anclas.get("tele", [[0, 2, 0]]) as Array)[0]
		locutor.position = _v(te) + Vector3(0.0, -1.3, 0.0)
		add_child(locutor)
		_temporales.append(locutor)
		_monta_pantalla()


func _aleja() -> void:
	_cerca = false
	if _dentro:
		_sale()
	_suelta_piloto()
	for n in _temporales:
		if is_instance_valid(n):
			(n as Node).queue_free()
	_temporales.clear()
	tragaperras.clear()
	locutor = null
	_tele = null
	_pantalla = null
	_pantalla_mi = null
	if traga_panel != null and is_instance_valid(traga_panel):
		traga_panel.queue_free()
	traga_panel = null
	if _tienda != null and is_instance_valid(_tienda):
		_tienda.cierra()
	for g in _gente:
		if is_instance_valid(g["nodo"]):
			(g["nodo"] as Node).queue_free()
	_gente.clear()
	_gente_pendiente = false
	_label.text = ""


## La pantalla de las carreras: un cuadro sobre el hueco que deja el kit (ancla `tele`, mira a -Z).
func _monta_pantalla() -> void:
	var te: Array = _anclas.get("tele", [])
	if te.is_empty():
		return
	var a: Array = te[0]
	var q := QuadMesh.new()
	q.size = Vector2(float(a[3]), float(a[4]))
	_pantalla = StandardMaterial3D.new()
	_pantalla.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_pantalla.albedo_color = Color(0.05, 0.07, 0.1)
	if _espejo:
		_pantalla.uv1_scale = Vector3(-1.0, 1.0, 1.0)
		_pantalla.uv1_offset = Vector3(1.0, 0.0, 0.0)
	var mi := MeshInstance3D.new()
	mi.name = "Pantalla"
	_pantalla_mi = mi
	mi.mesh = q
	mi.material_override = _pantalla
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# la pantalla del kit mira al -Z de su pieza; un QuadMesh mira a +Z
	var giro := -float(a[5]) * PI * 0.5 if a.size() > 5 else 0.0
	var b := Basis(Vector3.UP, giro)
	mi.position = _v(a) + b * Vector3(0.0, 0.0, -0.012)
	mi.rotation.y = giro + PI
	add_child(mi)
	_temporales.append(mi)
	var brillo := _luz(self, _v(a) + b * Vector3(0.0, 0.0, -2.0), 6.0, 0.6, Color(0.6, 0.8, 1.0))
	_temporales.append(brillo)


func _crea_gente() -> void:
	if pueblo == null or not ("_listos" in pueblo):
		_gente_pendiente = false
		return
	var listos: Array = pueblo.get("_listos")
	if listos.is_empty():
		return                  # la ropa aun se esta cargando: se vuelve a mirar
	_gente_pendiente = false
	var sitios: Array = []      # [pos, lado, papel, fijo]
	if tipo == "cantina":
		for c in _anclas.get("camarero", []):
			sitios.append([_v(c), int(c[3]), "camarero", ""])
		for c in _anclas.get("parroquiano", []):
			sitios.append([_v(c), int(c[3]), "parroquiano", ""])
	else:
		var ch: Array = _anclas.get("chatarrero", [])
		sitios.append([_chatarrero, int(ch[0][3]) if not ch.is_empty() and (ch[0] as Array).size() > 3 else 0, "chatarrero", ""])
	for s in sitios:
		var nombre: String = listos[randi() % listos.size()]
		for x in listos:
			if (s[2] == "camarero" and str(x).contains("Camarero")) or (s[2] == "chatarrero" and str(x).contains("Carronero")):
				nombre = x
		var raiz := Node3D.new()
		raiz.name = s[2].capitalize()
		raiz.position = s[0]
		raiz.basis = Basis(Vector3.UP, -float(s[1]) * PI * 0.5)
		add_child(raiz)
		var av = AVATAR.new()
		av.name = "Cuerpo"
		av.viste(nombre)
		raiz.add_child(av)
		# Dentro no entra el sol: sin sombra (cada cuerpo se pintaba otra vez en cada cascada).
		for gi in raiz.find_children("*", "GeometryInstance3D", true, false):
			(gi as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_gente.append({"nodo": raiz, "av": av, "papel": s[2], "fijo": s[3] != ""})


# ------------------------------------------------------------
#  Dentro o fuera de la cantina
# ------------------------------------------------------------

func _manda(d: Dictionary) -> void:
	if _red and _red.has_method("send_json"):
		_red.send_json(d)


func _entra() -> void:
	_dentro = true
	_vivo_t = VIVO_CADA
	_manda({"type": "c_cantina_entra", "puestoId": puesto_id})
	if _pantalla != null and _tele == null and not OS.get_environment("LOCAL_SIN").contains("tele"):
		_tele = TELE.new()
		_tele.locutor = locutor
		_tele.con_monitores = false
		_tele.tam_3d = Vector2i(854, 480)
		_tele.hz_programa = 15.0
		_tele.calidad_alta = false
		add_child(_tele)
		_temporales.append(_tele)
		_pantalla.albedo_texture = _tele.textura_programa()
		_pantalla.albedo_color = Color(1, 1, 1)
	if _tele != null:
		_tele.set_activa(true)
	if locutor != null and is_instance_valid(locutor):
		locutor.set_activo(true)
	for t in tragaperras:
		if is_instance_valid(t):
			t.set_activa(true)
	if traga_panel != null and is_instance_valid(traga_panel):
		traga_panel.nueva_sesion()


func _sale() -> void:
	_dentro = false
	_manda({"type": "c_cantina_sale"})
	if locutor != null and is_instance_valid(locutor):
		locutor.set_activo(false)
	for t in tragaperras:
		if is_instance_valid(t):
			t.set_activa(false)
	if traga_panel != null and is_instance_valid(traga_panel):
		traga_panel.cierra()
	if _tele != null and is_instance_valid(_tele):
		_tele.set_activa(false)


func _al_cantina(d: Dictionary) -> void:
	if str(d.get("accion", "")) == "entra" and bool(d.get("ok", false)) and str(d.get("ciudadId", "")) == "pueblo_" + puesto_id \
			and _tele != null and is_instance_valid(_tele):
		_tele.al_entrar(d)
