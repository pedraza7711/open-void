extends Node3D

# ============================================================
#  LA CANTINA DE LAS CARRERAS («La Última Vuelta», nivel -3 de la galeria)
#
#  Una sala bajo la galeria comercial del subte (CiudadMetro.gd: se baja en el
#  ascensor de la esquina del fondo) donde los pilotos se juntan a ver las
#  carreras de speeders del sistema EN DIRECTO y a apostar:
#
#    PANTALLA GRANDE   el programa de RetransmisionCarrera.gd: realizacion de
#                      tele con varias camaras, clasificacion, cuotas, reloj.
#    MONITORES         sobre la barra: el dron, a bordo del lider y el mapa.
#    MAQUINAS          cuatro recreativas de apuestas: [E] abre el panel con
#                      la carrera abierta, los pilotos y sus cuotas; se apuesta
#                      al ganador (c_carrera_apuesta, como junto al circuito: el
#                      servidor lo deja porque estas en la cantina).
#    TABLON            las cuotas de la proxima carrera, en grande, en la pared.
#    LA BARRA          [E]: el droide camarero te sirve algo (y opina).
#    EL LOCUTOR        la voz de la tele (LocutorCarreras.gd): narra la carrera
#                      por un altavoz sobre la pantalla; solo se oye dentro.
#    LA RULETA         en el medio del fondo (RuletaMesa.gd).
#    LAS TRAGAPERRAS   cinco «ORBITAL 5» contra la pared de la pantalla, del
#                      lado de la barra (TragaperrasMaquina.gd): [E] delante de
#                      una abre su panel (TragaperrasPanel.gd, uno para todas).
#
#  Estar dentro se le dice al servidor (c_cantina_entra, y cada 30 s mientras
#  sigues; c_cantina_sale al irte): asi deja apostar desde aqui y la casa va
#  abriendo carreras en los circuitos del sistema aunque no haya nadie en el
#  planeta (server/carreras_juego.js, la cantina). La tele solo se pinta con
#  alguien dentro.
#
#  Hijo del metro, en sus unidades de modelo (una persona mide 1,8). El origen
#  de este nodo es (CiudadMetro.GX_GALERIA, CiudadMetro.Y_CANTINA, 0): la sala
#  va de x = -14 a 14, de z = 10 a 34 y de y = 0 a 6 (ALTO). El ascensor queda
#  contra la pared del fondo (z = 34), en x = -10.
# ============================================================

const TELE := preload("res://scripts/RetransmisionCarrera.gd")
const AVATAR := preload("res://scripts/AvatarPersonaje.gd")
const ALTAVOZ := preload("res://scripts/AltavozRadio.gd")
const LOCUTOR := preload("res://scripts/LocutorCarreras.gd")
const RULETA := preload("res://scripts/RuletaMesa.gd")
const TRAGA := preload("res://scripts/TragaperrasMaquina.gd")
const TRAGA_PANEL := preload("res://scripts/TragaperrasPanel.gd")
const DECO := "res://assets/decoracion/%s.glb"

const X0 := -14.0
const X1 := 14.0
const Z0 := 10.0
const Z1 := 34.0
const ALTO := 6.0
const NOMBRE := "LA ÚLTIMA VUELTA"
# Las maquinas de apuestas, contra la pared de -x, mirando a +x.
const MAQUINAS := [15.5, 18.5, 21.5, 24.5]
const X_MAQUINA := -13.1
# La barra, a lo largo de z, con el camarero por detras (hacia +x).
const X_BARRA := 10.2
const Z_BARRA := Vector2(15.0, 29.0)
# Las tragaperras, contra la pared del frente (z = Z0), entre la pantalla grande y la esquina de +x, mirando a +z.
const TRAGAPERRAS := [5.6, 7.0, 8.4, 9.8, 11.2]
const Z_TRAGA := Z0 + 0.45
const VIVO_CADA := 30.0
const CANTIDADES := [50, 100, 500, 1000]

const FRASES_BARRA := [
	"El droide camarero te sirve algo azul que burbujea. «Invita la casa. La casa siempre gana: puede permitírselo».",
	"«¿Lo de siempre?» No has estado aquí en tu vida. Te lo sirve igual.",
	"Licor de cactus de Kaisu. Sabe a arena y a malas decisiones.",
	"«Si apuestas al favorito, brindo contigo. Si apuestas al de x21, brindo por ti».",
	"El camarero limpia un vaso con un trapo más sucio que el vaso.",
	"«Aquí las bebidas son gratis. Las apuestas, no».",
	"«El último que ganó aquí una fortuna se compró un speeder. Lo vimos correr ayer. Perdió».",
]

var _metro: Node3D
var _red: Node
var _tele: Node = null
## El comentarista de la tele, colgado sobre la pantalla grande.
var locutor: Node3D = null
## La mesa de ruleta (RuletaMesa.gd), en el medio del fondo de la sala.
var ruleta: Node3D = null
## Las tragaperras (TragaperrasMaquina.gd) y su panel (TragaperrasPanel.gd).
var tragaperras: Array = []
var traga_panel: CanvasLayer = null
var _solidos: Array = []
var _mats_pantalla: Array = []      # [material, que textura] de cada pantalla
var _tablon: Label3D
var _espejo := false
var _dentro := false
## Los bancos sin piloto: se hace como si hubiera alguien dentro.
var dentro_banco := false
var _vivo_t := 0.0
var _tablon_t := 0.0
var _frase := 0

# El panel de la maquina de apuestas.
var _capa: CanvasLayer
var _panel: PanelContainer
var _panel_cab: Label
var _panel_txt: RichTextLabel
var _panel_lista: VBoxContainer
var _panel_mias: VBoxContainer
var _panel_saldo: Label
var _abierto := false
var _info: Dictionary = {}
var _info_t := 0.0
var _pinta_t := 0.0
var _creditos := -1


func prepara(metro: Node3D) -> void:
	_metro = metro
	_red = get_node_or_null("/root/NetworkManager")
	_cascara()
	_pantallas()
	_barra()
	_maquinas()
	_mobiliario()
	ruleta = RULETA.new()
	ruleta.name = "Ruleta"
	ruleta.position = Vector3(1.6, 0.0, 26.4)
	add_child(ruleta)
	ruleta.monta(self, metro)
	_tragaperras()
	_gente()
	_luces()
	_rotulos()
	# La musica de fondo es la radio del mundo (AltavozRadio.gd): cuatro altavoces colgados en las
	# esquinas, mirando al centro, para que se oiga igual en toda la sala.
	for esquina: Vector2 in [Vector2(X0 + 1.0, Z0 + 1.0), Vector2(X1 - 1.0, Z0 + 1.0), Vector2(X0 + 1.0, Z1 - 1.0), Vector2(X1 - 1.0, Z1 - 1.0)]:
		var altavoz := ALTAVOZ.new()
		altavoz.name = "AltavozRadio"
		altavoz.position = Vector3(esquina.x, ALTO - 1.2, esquina.y)
		# Su frente es +z (en la galeria, giro PI = mirando a la entrada).
		altavoz.rotation.y = atan2(0.0 - esquina.x, (Z0 + Z1) * 0.5 - esquina.y)
		altavoz.alcance = 26.0
		add_child(altavoz)
	locutor = LOCUTOR.new()
	locutor.name = "LocutorCarreras"
	locutor.position = Vector3(0.0, 5.75, Z0 + 0.5)
	add_child(locutor)
	_monta_panel()
	if _red:
		if _red.has_signal("cantina"):
			_red.cantina.connect(_al_cantina)
		if _red.has_signal("carrera"):
			_red.carrera.connect(_al_carrera)


func _exit_tree() -> void:
	if _dentro:
		_sale()
	if is_instance_valid(_capa):
		_capa.queue_free()
	if is_instance_valid(traga_panel):
		traga_panel.queue_free()


# ------------------------------------------------------------
#  Para el metro
# ------------------------------------------------------------

func _local(p: Vector3) -> Vector3:
	return p - position


## Lo que dice la linea de abajo de la pantalla, segun donde estes (p: coordenadas del metro).
func aviso(p: Vector3) -> String:
	if _abierto or (ruleta != null and ruleta.panel.abierto) or (traga_panel != null and traga_panel.abierto):
		return ""
	var l := _local(p)
	if ruleta != null and ruleta.junto(l):
		return "E — Jugar a la ruleta"
	var t := _traga_en(l)
	if t != null:
		if t.jugador != "" and t.girando():
			return tr("La está usando %s") % t.jugador
		return "E — Jugar a la tragaperras «Orbital 5»"
	var m := _maquina_en(l)
	if m >= 0:
		return "E — Máquina de apuestas"
	if _en_barra(l):
		return "E — Pedir algo en la barra"
	if l.z > Z1 - 7.0 and l.x < -6.0:
		return tr("Cantina «%s»   ·   carreras en directo   ·   apuestas en las máquinas de neón rosa") % NOMBRE.capitalize()
	return ""


## [E] dentro de la cantina. Devuelve true si habia algo que hacer.
func interactua(p: Vector3) -> bool:
	var l := _local(p)
	if ruleta != null and ruleta.junto(l):
		ruleta.panel.abre()
		return true
	var t := _traga_en(l)
	if t != null and traga_panel != null:
		traga_panel.abre(t)
		return true
	if _maquina_en(l) >= 0:
		_abre_panel()
		return true
	if _en_barra(l):
		_frase = (_frase + 1 + randi() % (FRASES_BARRA.size() - 1)) % FRASES_BARRA.size()
		_metro._msg = FRASES_BARRA[_frase]
		_metro._msg_t = 5.0
		return true
	return false


func _maquina_en(l: Vector3) -> int:
	for i in MAQUINAS.size():
		if absf(l.x - (X_MAQUINA + 1.2)) < 1.1 and absf(l.z - float(MAQUINAS[i])) < 1.0:
			return i
	return -1


func _traga_en(l: Vector3) -> Node3D:
	for t in tragaperras:
		if t.junto(l):
			return t
	return null


func _en_barra(l: Vector3) -> bool:
	return l.x > X_BARRA - 2.2 and l.x < X_BARRA - 0.4 and l.z > Z_BARRA.x and l.z < Z_BARRA.y


## Con la base de la ciudad zurda, lo que se ve en una pantalla sale al reves: se le da la vuelta.
func hornea(espejo: bool) -> void:
	_espejo = espejo
	for m in _mats_pantalla:
		var mat := m[0] as StandardMaterial3D
		mat.uv1_scale = Vector3(-1.0 if espejo else 1.0, 1.0, 1.0)
		mat.uv1_offset = Vector3(1.0 if espejo else 0.0, 0.0, 0.0)
	if ruleta != null:
		ruleta.hornea(espejo)
	for t in tragaperras:
		t.hornea(espejo)


func colisiones() -> void:
	var o := position
	var caja := func(x0: float, x1: float, y0: float, y1: float, z0: float, z1: float):
		_metro._caja(o.x + x0, o.x + x1, o.y + y0, o.y + y1, o.z + z0, o.z + z1)
	caja.call(X0, X1, -0.6, 0.0, Z0, Z1)                               # suelo
	caja.call(X0 - 0.6, X0, 0.0, ALTO, Z0, Z1)                         # paredes
	caja.call(X1, X1 + 0.6, 0.0, ALTO, Z0, Z1)
	caja.call(X0, X1, 0.0, ALTO, Z0 - 0.6, Z0)
	caja.call(X0, X1, 0.0, ALTO, Z1, Z1 + 0.6)
	caja.call(X_BARRA - 0.45, X_BARRA + 0.45, 0.0, 1.15, Z_BARRA.x, Z_BARRA.y)   # la barra
	for z in MAQUINAS:
		caja.call(X0, X_MAQUINA + 0.55, 0.0, 2.0, float(z) - 0.55, float(z) + 0.55)
	if ruleta != null:
		var r: AABB = ruleta.caja()
		caja.call(r.position.x, r.end.x, 0.0, r.end.y, r.position.z, r.end.z)
	for t in tragaperras:
		var c2: AABB = t.caja()
		caja.call(c2.position.x, c2.end.x, 0.0, c2.end.y, Z0, c2.end.z)
	for n in _solidos:
		if not is_instance_valid(n):
			continue
		var c := AABB()
		if n.has_method("viste"):
			c = AABB((n as Node3D).position - Vector3(0.3, 0.0, 0.3), Vector3(0.6, 1.8, 0.6))
		else:
			var primero := true
			for v in (n as Node3D).find_children("*", "VisualInstance3D", true, false):
				var vi := v as VisualInstance3D
				var a: AABB = ((n as Node3D).transform * _relativa(vi, n)) * vi.get_aabb()
				c = a if primero else c.merge(a)
				primero = false
		if c.size == Vector3.ZERO:
			continue
		caja.call(c.position.x, c.end.x, maxf(c.position.y, 0.0), minf(c.end.y, 2.2), c.position.z, c.end.z)


# ------------------------------------------------------------
#  Dentro o fuera
# ------------------------------------------------------------

func _process(delta: float) -> void:
	var piloto = _metro.get("_piloto") if is_instance_valid(_metro) else null
	var dentro := dentro_banco
	if piloto is Node3D and is_instance_valid(piloto):
		var p: Vector3 = _metro.to_local((piloto as Node3D).global_position)
		dentro = _metro.en_cantina(p)
	if dentro and not _dentro:
		_entra()
	elif not dentro and _dentro:
		_sale()
	if not _dentro:
		return
	_vivo_t -= delta
	if _vivo_t <= 0.0:
		_vivo_t = VIVO_CADA
		_manda({"type": "c_cantina_entra"})
	_tablon_t -= delta
	if _tablon_t <= 0.0:
		_tablon_t = 0.5
		_pinta_tablon()
	if _abierto:
		_info_t -= delta
		if _info_t <= 0.0:
			_pide_info()
		_pinta_t -= delta
		if _pinta_t <= 0.0:
			_pinta_t = 0.5
			_pinta_panel()


func _manda(d: Dictionary) -> void:
	if _red and _red.has_method("send_json"):
		_red.send_json(d)


func _entra() -> void:
	_dentro = true
	_vivo_t = VIVO_CADA
	_manda({"type": "c_cantina_entra"})
	if _tele == null:
		_tele = TELE.new()
		_tele.locutor = locutor
		add_child(_tele)
		for m in _mats_pantalla:
			var mat := m[0] as StandardMaterial3D
			match str(m[1]):
				"programa": mat.albedo_texture = _tele.textura_programa()
				"dron": mat.albedo_texture = _tele.textura_dron()
				"bordo": mat.albedo_texture = _tele.textura_bordo()
				"mapa": mat.albedo_texture = _tele.textura_mapa()
			mat.albedo_color = Color(1, 1, 1)
	_tele.set_activa(true)
	locutor.set_activo(true)
	if ruleta != null:
		ruleta.set_activa(true)
	if traga_panel != null:
		traga_panel.nueva_sesion()
	for t in tragaperras:
		t.set_activa(true)


func _sale() -> void:
	_dentro = false
	_manda({"type": "c_cantina_sale"})
	locutor.set_activo(false)
	if ruleta != null:
		ruleta.set_activa(false)
	for t in tragaperras:
		t.set_activa(false)
	if traga_panel != null:
		traga_panel.cierra()
	if _tele != null:
		_tele.set_activa(false)
	if _abierto:
		_cierra_panel()


func _al_cantina(d: Dictionary) -> void:
	if str(d.get("accion", "")) == "entra" and bool(d.get("ok", false)) and _tele != null:
		_tele.al_entrar(d)
	if d.has("credits"):
		_creditos = int(d["credits"])


func _al_carrera(d: Dictionary) -> void:
	if d.has("credits"):
		_creditos = int(d["credits"])
	var accion := str(d.get("accion", ""))
	if accion == "info" and bool(d.get("ok", false)) and _tele != null and str(d.get("circuitoId", "")) == _tele.circuito_actual():
		_info = d
		if d.get("cuotas") is Dictionary and not (d["cuotas"] as Dictionary).is_empty():
			_tele.pon_cuotas(str(d["circuitoId"]), d["cuotas"])
		if _abierto:
			_pinta_panel()
	elif accion == "apuesta" and _abierto:
		_pide_info()


# ------------------------------------------------------------
#  La sala
# ------------------------------------------------------------

func _mat(c: Color, emite: float = 0.0, rugoso: float = 0.8, metal: float = 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = rugoso
	m.metallic = metal
	if emite > 0.0:
		m.emission_enabled = true
		m.emission = c
		m.emission_energy_multiplier = emite
	return m


func _caja(tam: Vector3, pos: Vector3, mat: Material, sombra: bool = false) -> MeshInstance3D:
	var b := BoxMesh.new()
	b.size = tam
	var mi := MeshInstance3D.new()
	mi.mesh = b
	mi.material_override = mat
	mi.position = pos
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if sombra else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	return mi


func _cascara() -> void:
	var ancho := X1 - X0
	var fondo := Z1 - Z0
	var cz := (Z0 + Z1) * 0.5
	# Suelo de baldosas oscuras (una caja por baldosa seria mucho: dos tonos en damero con una sola malla).
	var suelo := _mat(Color(0.09, 0.07, 0.06), 0.0, 0.55)
	_caja(Vector3(ancho, 0.1, fondo), Vector3(0.0, -0.05, cz), suelo)
	var claro := _mat(Color(0.14, 0.1, 0.08), 0.0, 0.5)
	for i in int(ancho / 2.0):
		for j in int(fondo / 2.0):
			if (i + j) % 2 == 0:
				_caja(Vector3(1.96, 0.02, 1.96), Vector3(X0 + 1.0 + i * 2.0, 0.005, Z0 + 1.0 + j * 2.0), claro)
	# Paredes de chapa con costillas, techo oscuro con vigas.
	var chapa := _mat(Color(0.13, 0.13, 0.15), 0.0, 0.6, 0.4)
	var costilla := _mat(Color(0.07, 0.07, 0.08), 0.0, 0.5, 0.6)
	_caja(Vector3(0.2, ALTO, fondo), Vector3(X0 - 0.1, ALTO * 0.5, cz), chapa)
	_caja(Vector3(0.2, ALTO, fondo), Vector3(X1 + 0.1, ALTO * 0.5, cz), chapa)
	_caja(Vector3(ancho, ALTO, 0.2), Vector3(0.0, ALTO * 0.5, Z0 - 0.1), chapa)
	_caja(Vector3(ancho, ALTO, 0.2), Vector3(0.0, ALTO * 0.5, Z1 + 0.1), chapa)
	for z in range(int(Z0) + 3, int(Z1), 3):
		_caja(Vector3(0.25, ALTO, 0.3), Vector3(X0 + 0.12, ALTO * 0.5, z), costilla)
		_caja(Vector3(0.25, ALTO, 0.3), Vector3(X1 - 0.12, ALTO * 0.5, z), costilla)
	_caja(Vector3(ancho, 0.2, fondo), Vector3(0.0, ALTO + 0.1, cz), _mat(Color(0.05, 0.05, 0.06)))
	for z in range(int(Z0) + 4, int(Z1), 4):
		_caja(Vector3(ancho, 0.35, 0.3), Vector3(0.0, ALTO - 0.17, z), costilla)
	# Zocalo y neones a lo largo de las paredes (rosa en la de las maquinas, cian en la de la barra).
	var zocalo := _mat(Color(0.05, 0.04, 0.04))
	_caja(Vector3(0.1, 0.3, fondo), Vector3(X0 + 0.05, 0.15, cz), zocalo)
	_caja(Vector3(0.1, 0.3, fondo), Vector3(X1 - 0.05, 0.15, cz), zocalo)
	_caja(Vector3(0.06, 0.06, fondo - 1.0), Vector3(X0 + 0.08, ALTO - 0.6, cz), _mat(Color(1.0, 0.25, 0.65), 4.0))
	_caja(Vector3(0.06, 0.06, fondo - 1.0), Vector3(X1 - 0.08, ALTO - 0.6, cz), _mat(Color(0.2, 0.85, 1.0), 4.0))
	_caja(Vector3(ancho - 1.0, 0.06, 0.06), Vector3(0.0, ALTO - 0.6, Z1 - 0.08), _mat(Color(1.0, 0.65, 0.2), 3.0))


func _pantalla(tam: Vector2, pos: Vector3, giro: float, que: String, marco: float = 0.12) -> void:
	var q := QuadMesh.new()
	q.size = tam
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(0.02, 0.03, 0.04)
	# Las dos caras: bajo la base zurda de la ciudad, la de delante pasa a ser la de detras.
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	var mi := MeshInstance3D.new()
	mi.mesh = q
	mi.material_override = mat
	mi.position = pos
	mi.rotation.y = giro
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	_mats_pantalla.append([mat, que])
	# El marco, detras.
	var m := _caja(Vector3(tam.x + marco * 2.0, tam.y + marco * 2.0, 0.12), pos, _mat(Color(0.04, 0.04, 0.05), 0.0, 0.4, 0.5))
	m.rotation.y = giro
	m.position -= Basis(Vector3.UP, giro) * Vector3(0.0, 0.0, 0.07)


func _pantallas() -> void:
	# La grande, en la pared del frente (mira a +z, hacia la sala).
	_pantalla(Vector2(8.0, 4.5), Vector3(0.0, 3.25, Z0 + 0.16), 0.0, "programa", 0.2)
	# Los monitores, colgados sobre la barra, mirando a la sala (-x).
	var que := ["dron", "mapa", "bordo"]
	for i in 3:
		var z := lerpf(Z_BARRA.x + 2.0, Z_BARRA.y - 2.0, float(i) / 2.0)
		_pantalla(Vector2(2.6, 1.46), Vector3(X_BARRA + 0.6, 4.2, z), -PI * 0.5, que[i], 0.08)
		for s: float in [-1.0, 1.0]:
			_caja(Vector3(0.04, ALTO - 4.9, 0.04), Vector3(X_BARRA + 0.66, (ALTO + 4.9) * 0.5, z + s * 1.0), _mat(Color(0.1, 0.1, 0.1)))


func _barra() -> void:
	var largo := Z_BARRA.y - Z_BARRA.x
	var cz := (Z_BARRA.x + Z_BARRA.y) * 0.5
	var madera := _mat(Color(0.22, 0.1, 0.05), 0.0, 0.45)
	var cuerpo := _mat(Color(0.08, 0.07, 0.07), 0.0, 0.6, 0.3)
	_caja(Vector3(0.8, 1.05, largo), Vector3(X_BARRA, 0.525, cz), cuerpo, true)
	_caja(Vector3(1.1, 0.08, largo + 0.3), Vector3(X_BARRA - 0.1, 1.09, cz), madera, true)
	_caja(Vector3(0.04, 0.05, largo), Vector3(X_BARRA - 0.42, 0.9, cz), _mat(Color(0.2, 0.85, 1.0), 5.0))
	# Estanterias con botellas en la pared de detras.
	for y: float in [1.5, 2.2, 2.9]:
		_caja(Vector3(0.35, 0.05, largo - 2.0), Vector3(X1 - 0.3, y, cz), madera)
	var azar := RandomNumberGenerator.new()
	azar.seed = 77
	var botellas := ["nv_botella_licor", "botella", "nv_juego_copas", "jarra", "nv_botella_licor"]
	for y: float in [1.5, 2.2, 2.9]:
		var z := Z_BARRA.x + 1.4
		while z < Z_BARRA.y - 1.4:
			_pon(botellas[azar.randi() % botellas.size()], Vector3(X1 - 0.3, y + 0.03, z), azar.randf_range(-PI, PI), 0.3, 0.6)
			z += azar.randf_range(0.5, 0.9)
	_pon("dispensador_cantina", Vector3(X1 - 0.5, 0.0, Z_BARRA.x + 1.0), -PI * 0.5, 1.2, 2.2)
	_pon("nv_dispensador_bebidas", Vector3(X1 - 0.5, 0.0, Z_BARRA.y - 1.0), -PI * 0.5, 1.0, 1.9)
	_pon("nv_barril_cerveza", Vector3(X1 - 0.6, 0.0, cz), 0.0, 0.9, 1.2)
	# Encima de la barra.
	_pon("nv_juego_copas", Vector3(X_BARRA - 0.1, 1.13, cz - 3.0), 0.3, 0.6, 0.4)
	_pon("nv_coctelera", Vector3(X_BARRA - 0.1, 1.13, cz + 2.0), 0.0, 0.3, 0.4)
	_pon("nv_copa_carreras", Vector3(X_BARRA - 0.1, 1.13, Z_BARRA.y - 0.8), -PI * 0.5, 0.5, 0.8)
	# Taburetes.
	var z2 := Z_BARRA.x + 1.0
	while z2 < Z_BARRA.y - 0.5:
		var t := _pon("taburete_alto", Vector3(X_BARRA - 1.2, 0.0, z2), 0.0, 0.6, 1.0)
		if t:
			_solidos.append(t)
		z2 += 2.0


func _maquinas() -> void:
	for z in MAQUINAS:
		_pon("nv_recreativa", Vector3(X_MAQUINA, 0.0, float(z)), PI * 0.5, 1.1, 2.0)
		var l: Label3D = _metro._rotulo(self, "APUESTAS", Vector3(X_MAQUINA + 0.05, 2.25, float(z)), PI * 0.5, 48, 0.006,
			Color(1.0, 0.35, 0.75), 6)
		l.shaded = false
		# Cada maquina con su luz y una pantallita encendida.
		_metro._luz(self, Vector3(X_MAQUINA + 1.6, 1.9, float(z)), 3.2, 1.6, Color(1.0, 0.45, 0.8))
		_caja(Vector3(0.05, 0.5, 0.8), Vector3(X_MAQUINA + 0.62, 1.45, float(z)), _mat(Color(0.35, 0.9, 1.0), 2.5))
	# El tablon de las cuotas, encima.
	_caja(Vector3(0.1, 2.5, 9.6), Vector3(X0 + 0.15, 3.95, (MAQUINAS[0] + MAQUINAS[3]) * 0.5), _mat(Color(0.02, 0.02, 0.03), 0.0, 0.3))
	_tablon = _metro._rotulo(self, "", Vector3(X0 + 0.25, 3.95, (MAQUINAS[0] + MAQUINAS[3]) * 0.5), PI * 0.5, 34, 0.0085,
		Color(1.0, 0.85, 0.4), 0)
	_tablon.shaded = false
	_tablon.width = 980.0
	_tablon.autowrap_mode = TextServer.AUTOWRAP_OFF
	_tablon.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_tablon.vertical_alignment = VERTICAL_ALIGNMENT_CENTER


func _tragaperras() -> void:
	for i in TRAGAPERRAS.size():
		var t := TRAGA.new()
		t.name = "Tragaperras%d" % (i + 1)
		t.position = Vector3(float(TRAGAPERRAS[i]), 0.0, Z_TRAGA)
		add_child(t)
		t.monta(self, _metro, i)
		tragaperras.append(t)
	var cx := (float(TRAGAPERRAS[0]) + float(TRAGAPERRAS[TRAGAPERRAS.size() - 1])) * 0.5
	var l: Label3D = _metro._rotulo(self, "SLOTS", Vector3(cx, 3.5, Z0 + 0.12), 0.0, 96, 0.011, Color(1.0, 0.85, 0.3), 10)
	l.shaded = false
	_caja(Vector3(TRAGAPERRAS[TRAGAPERRAS.size() - 1] - TRAGAPERRAS[0] + 1.2, 0.05, 0.05), Vector3(cx, 3.0, Z0 + 0.08),
		_mat(Color(1.0, 0.8, 0.25), 4.0))
	_metro._luz(self, Vector3(cx, 3.0, Z0 + 2.2), 9.0, 2.4, Color(1.0, 0.75, 0.45))
	traga_panel = TRAGA_PANEL.new()
	get_tree().root.add_child.call_deferred(traga_panel)
	traga_panel.pon_maquinas(tragaperras)


func _mobiliario() -> void:
	# Mesas altas en el medio, con taburetes.
	# (en el medio del fondo esta la ruleta: RuletaMesa.gd)
	for p: Vector2 in [Vector2(-4.0, 20.5), Vector2(2.5, 21.0), Vector2(-8.5, 25.5)]:
		var m := _pon("mesa_alta", Vector3(p.x, 0.0, p.y), 0.0, 1.1, 1.15)
		if m:
			_solidos.append(m)
		for k in 3:
			var a := k * TAU / 3.0 + 0.4
			_pon("taburete_alto", Vector3(p.x + cos(a) * 0.95, 0.0, p.y + sin(a) * 0.95), a, 0.55, 0.95)
	# Sofas delante de la pantalla.
	for x: float in [-3.4, 3.4]:
		var s := _pon("sofa", Vector3(x, 0.0, Z0 + 5.6), PI, 3.0, 1.1)
		if s:
			_solidos.append(s)
	# Reservados en dos esquinas, una mesa de cartas, la gramola, plantas, carteles.
	var r1 := _pon("reservado_cantina", Vector3(X1 - 2.2, 0.0, Z1 - 2.0), PI, 3.6, 1.6)
	if r1:
		_solidos.append(r1)
	var r2 := _pon("reservado_cantina", Vector3(X0 + 2.3, 0.0, Z0 + 2.1), 0.0, 3.6, 1.6)
	if r2:
		_solidos.append(r2)
	var mc := _pon("mesa_cartas", Vector3(-5.5, 0.0, 29.0), 0.2, 1.8, 0.9)
	if mc:
		_solidos.append(mc)
	_pon("nv_baraja_apuestas", Vector3(-5.5, 0.82, 29.0), 0.6, 0.4, 0.2)
	var g := _pon("gramola", Vector3(5.5, 0.0, Z1 - 0.6), PI, 1.2, 1.8)
	if g:
		_solidos.append(g)
	for p: Vector3 in [Vector3(X0 + 0.7, 0.0, Z1 - 4.3), Vector3(X1 - 0.7, 0.0, Z0 + 0.8), Vector3(-X1 + 5.0, 0.0, Z0 + 0.6)]:
		_pon("planta", p, 0.0, 1.0, 2.2)
	for p: Vector3 in [Vector3(X1 - 0.12, 3.3, Z_BARRA.y + 2.2), Vector3(X0 + 0.12, 2.8, Z1 - 7.0)]:
		_pon("nv_poster_carreras", p, -PI * 0.5 if p.x > 0.0 else PI * 0.5, 1.6, 2.0)
	_pon("nv_droide_camarero", Vector3(X1 - 1.6, 0.0, Z_BARRA.x + 4.5), -PI * 0.5, 1.0, 1.7)
	for z: float in [14.0, 22.0, 30.0]:
		for x: float in [-6.0, 0.0, 6.0]:
			_pon("nv_lampara_colgante", Vector3(x, ALTO - 1.1, z), 0.0, 0.8, 1.0)


func _gente() -> void:
	var gente := [
		[Vector3(X1 - 1.4, 0.0, Z_BARRA.x + 8.0), Vector3(-1.0, 0.0, 0.0), "Camarero_Cantina"],
		[Vector3(6.4, 0.0, Z1 - 1.0), Vector3(0.0, 0.0, -1.0), "Musico_Cantina"],
		[Vector3(-6.3, 0.0, 29.9), Vector3(0.5, 0.0, -1.0), "Jugador_Sabacc"],
		[Vector3(-1.2, 0.0, 17.5), Vector3(0.1, 0.0, -1.0), "Contrabandista"],
		[Vector3(1.0, 0.0, 18.0), Vector3(-0.1, 0.0, -1.0), "Femenino_Bailarina_Cantina"],
		[Vector3(X_BARRA - 1.3, 0.0, 24.5), Vector3(-0.3, 0.0, -1.0), "Nomada_Desierto"],
	]
	for g in gente:
		var av = AVATAR.new()
		av.name = "Parroquiano"
		var n := str(g[2])
		if not ResourceLoader.exists("%s/%s_%s.tres" % [AVATAR.CARPETA_CONJUNTOS, AVATAR.cuerpo_de(n), AVATAR.sin_cuerpo(n)]):
			n = "Mercader"
		av.viste(n)
		var dir: Vector3 = g[1]
		av.position = g[0]
		av.rotation.y = atan2(-dir.x, -dir.z)      # su frente es -z
		add_child(av)
		_solidos.append(av)


func _luces() -> void:
	var calida := Color(1.0, 0.78, 0.55)
	for z: float in [14.0, 22.0, 30.0]:
		for x: float in [-6.0, 0.0, 6.0]:
			_metro._luz(self, Vector3(x, ALTO - 1.6, z), 13.0, 2.4, calida)
	_metro._luz(self, Vector3(X_BARRA + 1.5, 3.0, (Z_BARRA.x + Z_BARRA.y) * 0.5), 14.0, 2.6, Color(0.5, 0.85, 1.0))
	# Relleno bajo, para que se vea el suelo y la gente.
	for x: float in [-8.0, 0.0, 8.0]:
		for z: float in [16.0, 28.0]:
			_metro._luz(self, Vector3(x, 2.2, z), 10.0, 1.7, Color(1.0, 0.85, 0.7))
	_metro._luz(self, Vector3(X0 + 2.5, 2.4, (MAQUINAS[0] + MAQUINAS[3]) * 0.5), 11.0, 2.6, Color(1.0, 0.35, 0.75))
	# El brillo de la pantalla grande sobre la sala.
	_metro._luz(self, Vector3(0.0, 3.2, Z0 + 2.5), 11.0, 0.9, Color(0.6, 0.8, 1.0))


func _rotulos() -> void:
	var l: Label3D = _metro._rotulo(self, "★  " + NOMBRE + "  ★", Vector3(0.0, 5.85 - 0.2, Z0 + 0.25), 0.0, 96, 0.0075,
		Color(1.0, 0.4, 0.75), 10)
	l.shaded = false
	var l2: Label3D = _metro._rotulo(self, "BARRA", Vector3(X1 - 0.25, 4.0, (Z_BARRA.x + Z_BARRA.y) * 0.5), -PI * 0.5, 96, 0.008,
		Color(0.3, 0.9, 1.0), 10)
	l2.shaded = false


# ------------------------------------------------------------
#  Piezas del catalogo (como GaleriaAmbiente._pon)
# ------------------------------------------------------------

func _pon(id: String, pos: Vector3, giro: float, lado: float = 0.0, alto: float = 0.0) -> Node3D:
	var ruta := DECO % id
	if not ResourceLoader.exists(ruta):
		push_warning("CantinaCarreras: falta " + ruta)
		return null
	var escena := load(ruta) as PackedScene
	if escena == null:
		return null
	var n := escena.instantiate() as Node3D
	n.name = "Cantina_" + id
	n.rotation.y = giro
	var caja := _caja_local(n)
	var s := 1.0
	if lado > 0.0:
		s = minf(s, lado / maxf(maxf(caja.size.x, caja.size.z), 0.01))
	if alto > 0.0:
		s = minf(s, alto / maxf(caja.size.y, 0.01))
	n.scale = Vector3.ONE * s
	n.position = pos - Vector3(0.0, caja.position.y * s, 0.0)
	add_child(n)
	for g in n.find_children("*", "GeometryInstance3D", true, false):
		(g as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return n


func _caja_local(n: Node3D) -> AABB:
	var caja := AABB()
	var primero := true
	var giro := Transform3D(Basis(Vector3.UP, n.rotation.y), Vector3.ZERO)
	for v in n.find_children("*", "VisualInstance3D", true, false):
		var vi := v as VisualInstance3D
		var a: AABB = (giro * _relativa(vi, n)) * vi.get_aabb()
		caja = a if primero else caja.merge(a)
		primero = false
	return caja


func _relativa(hijo: Node3D, raiz: Node3D) -> Transform3D:
	var xf := Transform3D.IDENTITY
	var n: Node = hijo
	while n != null and n != raiz:
		if n is Node3D:
			xf = (n as Node3D).transform * xf
		n = n.get_parent()
	return xf


# ------------------------------------------------------------
#  El tablon de las cuotas
# ------------------------------------------------------------

func _pinta_tablon() -> void:
	if _tablon == null or _tele == null:
		return
	var est: Dictionary = _tele.sesion_actual()
	var fase := str(est.get("estado", ""))
	var t := tr("PRÓXIMA CARRERA\n%s\n\n") % str(_tele.nombre_circuito()).to_upper()
	if fase == "inscripcion":
		t = tr("APUESTAS ABIERTAS · SALE EN %d s\n%s\n\n") % [int(ceil(float(est.get("quedan", 0)) / 1000.0)), str(_tele.nombre_circuito()).to_upper()]
		var cuotas: Dictionary = _tele.cuotas_de(_tele.circuito_actual())
		for p in est.get("pilotos", []):
			t += tr("%s   x%.1f\n") % [str(p[1]), float(cuotas.get(str(p[0]), 0.0))]
	elif fase == "corriendo" or fase == "salida":
		t = tr("EN CARRERA · APUESTAS CERRADAS\n%s\n\n") % str(_tele.nombre_circuito()).to_upper()
		var filas: Array = (est.get("pilotos", []) as Array).duplicate()
		filas.sort_custom(func(a, b): return int(a[7]) < int(b[7]))
		for p in filas.slice(0, 6):
			t += tr("%d  %s\n") % [int(p[7]), str(p[1])]
	else:
		t += "La casa abre otra en breve.\nApuesta al ganador en las máquinas."
	_tablon.text = t


# ------------------------------------------------------------
#  La maquina de apuestas
# ------------------------------------------------------------

func _estilo(borde: Color) -> StyleBoxFlat:
	var e := StyleBoxFlat.new()
	e.bg_color = Color(0.05, 0.03, 0.06, 0.94)
	e.border_color = borde
	e.set_border_width_all(2)
	e.set_corner_radius_all(6)
	e.set_content_margin_all(16)
	return e


func _monta_panel() -> void:
	_capa = CanvasLayer.new()
	_capa.layer = 31
	get_tree().root.add_child.call_deferred(_capa)
	_panel = PanelContainer.new()
	_panel.add_theme_stylebox_override("panel", _estilo(Color(1.0, 0.35, 0.75)))
	_panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_panel.custom_minimum_size = Vector2(640, 0)
	_panel.visible = false
	_capa.add_child(_panel)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	_panel.add_child(v)
	_panel_cab = Label.new()
	_panel_cab.text = "🎰  MÁQUINA DE APUESTAS  ·  Canal Carreras"
	_panel_cab.add_theme_font_size_override("font_size", 24)
	_panel_cab.add_theme_color_override("font_color", Color(1.0, 0.55, 0.85))
	v.add_child(_panel_cab)
	_panel_txt = RichTextLabel.new()
	_panel_txt.bbcode_enabled = true
	_panel_txt.fit_content = true
	_panel_txt.scroll_active = false
	_panel_txt.custom_minimum_size = Vector2(600, 0)
	v.add_child(_panel_txt)
	_panel_lista = VBoxContainer.new()
	_panel_lista.add_theme_constant_override("separation", 4)
	v.add_child(_panel_lista)
	_panel_mias = VBoxContainer.new()
	v.add_child(_panel_mias)
	var pie := HBoxContainer.new()
	v.add_child(pie)
	_panel_saldo = Label.new()
	_panel_saldo.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_panel_saldo.add_theme_color_override("font_color", Color(1.0, 0.85, 0.4))
	pie.add_child(_panel_saldo)
	var cerrar := Button.new()
	cerrar.text = "[Esc] Cerrar"
	cerrar.pressed.connect(_cierra_panel)
	pie.add_child(cerrar)


func _abre_panel() -> void:
	if _tele == null:
		return
	_abierto = true
	_panel.visible = true
	_info = {}
	_pide_info()
	_pinta_panel()
	var piloto = _metro.get("_piloto")
	if piloto != null:
		piloto.usar_mando = true
		piloto.mando = Vector2.ZERO
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _cierra_panel() -> void:
	_abierto = false
	_panel.visible = false
	var piloto = _metro.get("_piloto")
	if piloto != null:
		piloto.usar_mando = false
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _unhandled_input(ev: InputEvent) -> void:
	if not _abierto or not (ev is InputEventKey and ev.pressed and not ev.echo):
		return
	if ev.keycode == KEY_ESCAPE or ev.keycode == KEY_E:
		_cierra_panel()
		get_viewport().set_input_as_handled()


func _pide_info() -> void:
	_info_t = 2.0
	if _tele != null and _tele.circuito_actual() != "":
		_manda({"type": "c_carrera_info", "circuitoId": _tele.circuito_actual()})


func _apuesta(piloto: String, cantidad: int) -> void:
	if _tele == null:
		return
	_manda({"type": "c_carrera_apuesta", "circuitoId": _tele.circuito_actual(), "piloto": piloto, "cantidad": cantidad})


func _pinta_panel() -> void:
	if _tele == null:
		return
	var est: Dictionary = _tele.sesion_actual()
	var fase := str(est.get("estado", ""))
	var nombre := str(_tele.nombre_circuito())
	var t := tr("[b]%s[/b]\n") % (nombre if nombre != "" else "Sin señal")
	match fase:
		"inscripcion":
			t += tr("[color=#ffd36a]Apuestas abiertas: sale en %d s[/color]  ·  bolsa %d CR  ·  %d vueltas\n") % [
				int(ceil(float(est.get("quedan", 0)) / 1000.0)), int(est.get("bolsa", 0)), int(est.get("vueltas", 1))]
			t += "Se apuesta al GANADOR. Si acierta, cobras lo apostado por su cuota."
		"salida", "corriendo":
			t += "[color=#7fe0ff]Carrera en marcha: apuestas cerradas.[/color] Mírala en la pantalla grande."
		_:
			t += "No hay apuestas abiertas ahora mismo. La casa abre otra carrera en breve."
	_panel_txt.text = t
	for h in _panel_lista.get_children():
		h.queue_free()
	for h in _panel_mias.get_children():
		h.queue_free()
	if fase == "inscripcion":
		var cuotas: Dictionary = _info.get("cuotas", {}) if (_info.get("cuotas") is Dictionary and not (_info["cuotas"] as Dictionary).is_empty()) else _tele.cuotas_de(_tele.circuito_actual())
		for p in est.get("pilotos", []):
			var fila := HBoxContainer.new()
			fila.add_theme_constant_override("separation", 6)
			var nom := Label.new()
			nom.custom_minimum_size = Vector2(250, 0)
			nom.text = str(p[1]) + ("  (piloto)" if int(p[2]) == 1 else "")
			fila.add_child(nom)
			var cu := Label.new()
			cu.custom_minimum_size = Vector2(70, 0)
			cu.text = "x%.1f" % float(cuotas.get(str(p[0]), 0.0))
			cu.add_theme_color_override("font_color", Color(1.0, 0.85, 0.4))
			fila.add_child(cu)
			for cant: int in CANTIDADES:
				var b := Button.new()
				b.text = "%d" % cant
				b.custom_minimum_size = Vector2(62, 0)
				b.disabled = _creditos >= 0 and _creditos < cant
				b.pressed.connect(_apuesta.bind(str(p[0]), cant))
				fila.add_child(b)
			_panel_lista.add_child(fila)
	for a in _info.get("misApuestas", []):
		var l := Label.new()
		l.text = tr("🎟  Tu boleto: %d CR a %s, a x%.1f  →  cobras %d si gana") % [int(a.get("cantidad", 0)), str(a.get("pilotoNombre", "")),
			float(a.get("cuota", 0)), int(round(float(a.get("cantidad", 0)) * float(a.get("cuota", 0))))]
		l.add_theme_color_override("font_color", Color(0.6, 1.0, 0.6))
		_panel_mias.add_child(l)
	_panel_saldo.text = (tr("Saldo: %d CR") % _creditos) if _creditos >= 0 else ""
