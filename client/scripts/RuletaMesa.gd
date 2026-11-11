extends Node3D

# ============================================================
#  LA MESA DE RULETA DE LA CANTINA (lo que se ve)
#
#  Las reglas y la bola son del servidor (server/ruleta.js, ruleta_juego.js);
#  aqui se pinta la mesa y se juega:
#
#    EL PAÑO      una textura con RuletaPano.dibuja: casillas y las fichas
#                 de todos los de la mesa (las tuyas, doradas), el ganador
#                 marcado.
#    EL CILINDRO  la rueda (RuletaPano.dibuja_cilindro en otra textura) gira
#                 siempre; con «no va más» la bola rueda por la pista,
#                 frena, cae y se queda en el numero que ha dicho el servidor.
#    EL LETRERO   «HAGAN JUEGO · 23 s», «NO VA MÁS», «17 · ROJO».
#    EL PANEL     [E] junto a la mesa: RuletaPanel.gd.
#
#  Hijo de la cantina (CantinaCarreras.gd), en sus unidades. Mide LARGO x
#  FONDO; el jugador se pone por -z y el crupier por +z; el cilindro va en
#  el extremo de -x, junto al cero (en la ciudad, con su base zurda, el paño se lee del lado del jugador).
# ============================================================

const PANO := preload("res://scripts/RuletaPano.gd")
const PANEL := preload("res://scripts/RuletaPanel.gd")
const AVATAR := preload("res://scripts/AvatarPersonaje.gd")

const LARGO := 4.8
const FONDO := 1.9
const ALTO := 0.9
const X_RUEDA := -1.65              # el centro del cilindro, desde el centro de la mesa
const R_RUEDA := 0.55               # el plato que gira (la textura)
const R_PISTA := 0.62               # por donde rueda la bola
const R_CASILLA := 0.44             # donde se queda
const H_BOLA := 0.05
const VEL_ROTOR := 0.7              # rad/s
const T_CAE := 6.4                  # s desde el «no va más»: deja la pista
const T_DENTRO := 7.8               # y ya va en su casilla

var red: Node
var cantina: Node3D
var estado: Dictionary = {}
var estado_t := 0.0                  # cuando llego (s, reloj local)
var panel: CanvasLayer
var _vp_pano: SubViewport
var _lienzo_pano: Control
var _vp_rueda: SubViewport
var _mat_pano: StandardMaterial3D
var _mat_rueda: StandardMaterial3D
var _marco: Node3D                   # el del cilindro (con el espejo de la ciudad, si toca)
var _giro: Node3D
var _bola: MeshInstance3D
var _letrero: Label3D
var _alfa := 0.0
var _theta0 := 0.0
var _theta_f := 0.0                  # el angulo de la bola al dejar la pista (para enlazar)
var _ronda_giro := -1
var activa := false


class Lienzo extends Control:
	var mesa = null

	func _draw() -> void:
		if mesa == null:
			return
		draw_rect(Rect2(Vector2.ZERO, size), Color(0.04, 0.3, 0.13))
		var e: Dictionary = mesa.estado
		var gana := int(e["numero"]) if e.get("numero") != null and str(e.get("fase", "")) == "resultado" else -1
		PANO.dibuja(self, Rect2(Vector2(14, 14), size - Vector2(28, 28)), e.get("apuestas", []), gana)


class Rueda extends Control:
	func _draw() -> void:
		PANO.dibuja_cilindro(self, size * 0.5, size.x * 0.5 - 2.0)


func monta(p_cantina: Node3D, metro: Node3D) -> void:
	cantina = p_cantina
	red = get_node_or_null("/root/NetworkManager")
	var madera := _mat(Color(0.25, 0.12, 0.05), 0.4)
	var oscuro := _mat(Color(0.06, 0.05, 0.05), 0.5)
	# El mueble: pie, faldon y el canto acolchado.
	_caja(Vector3(LARGO - 0.6, ALTO - 0.15, FONDO - 0.5), Vector3(0.0, (ALTO - 0.15) * 0.5, 0.0), oscuro)
	_caja(Vector3(LARGO, 0.12, FONDO), Vector3(0.0, ALTO - 0.06, 0.0), madera)
	var canto := _mat(Color(0.12, 0.05, 0.04), 0.7)
	_caja(Vector3(LARGO, 0.1, 0.12), Vector3(0.0, ALTO + 0.03, -FONDO * 0.5 + 0.06), canto)
	_caja(Vector3(LARGO, 0.1, 0.12), Vector3(0.0, ALTO + 0.03, FONDO * 0.5 - 0.06), canto)
	_caja(Vector3(0.12, 0.1, FONDO), Vector3(-LARGO * 0.5 + 0.06, ALTO + 0.03, 0.0), canto)
	# El paño: textura dibujada (se repinta cuando cambian las fichas).
	_vp_pano = SubViewport.new()
	_vp_pano.size = Vector2i(1300, 640)
	_vp_pano.disable_3d = true
	_vp_pano.render_target_update_mode = SubViewport.UPDATE_ONCE
	add_child(_vp_pano)
	_lienzo_pano = Lienzo.new()
	_lienzo_pano.mesa = self
	_lienzo_pano.size = Vector2(_vp_pano.size)
	_vp_pano.add_child(_lienzo_pano)
	var pm := PlaneMesh.new()
	pm.size = Vector2(LARGO - 1.55, 1.6)
	_mat_pano = StandardMaterial3D.new()
	_mat_pano.albedo_texture = _vp_pano.get_texture()
	_mat_pano.roughness = 0.95
	var pano := MeshInstance3D.new()
	pano.mesh = pm
	pano.material_override = _mat_pano
	# Girado: lo de arriba del dibujo queda al fondo (+z) y el cero junto al cilindro (+x).
	pano.rotation.y = PI
	pano.position = Vector3(0.72, ALTO + 0.005, 0.0)
	pano.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(pano)
	# El cilindro.
	_marco = Node3D.new()
	_marco.position = Vector3(X_RUEDA, ALTO, 0.0)
	add_child(_marco)
	var cuenco := CylinderMesh.new()
	cuenco.top_radius = 0.72
	cuenco.bottom_radius = 0.6
	cuenco.height = 0.2
	var mc := MeshInstance3D.new()
	mc.mesh = cuenco
	mc.material_override = madera
	mc.position = Vector3(0.0, 0.0, 0.0)
	_marco.add_child(mc)
	var pista := CylinderMesh.new()
	pista.top_radius = 0.66
	pista.bottom_radius = 0.66
	pista.height = 0.02
	var mp := MeshInstance3D.new()
	mp.mesh = pista
	mp.material_override = _mat(Color(0.55, 0.42, 0.25), 0.35)
	mp.position = Vector3(0.0, 0.1, 0.0)
	_marco.add_child(mp)
	_vp_rueda = SubViewport.new()
	_vp_rueda.size = Vector2i(512, 512)
	_vp_rueda.disable_3d = true
	_vp_rueda.transparent_bg = true
	# Fondo transparente: sin FSR ni FXAA de serie (project.godot), que lo dejan opaco.
	_vp_rueda.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
	_vp_rueda.scaling_3d_scale = 1.0
	_vp_rueda.screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED
	_vp_rueda.render_target_update_mode = SubViewport.UPDATE_ONCE
	add_child(_vp_rueda)
	var rueda := Rueda.new()
	rueda.size = Vector2(512, 512)
	_vp_rueda.add_child(rueda)
	_giro = Node3D.new()
	_giro.position = Vector3(0.0, 0.115, 0.0)
	_marco.add_child(_giro)
	var plato := PlaneMesh.new()
	plato.size = Vector2(R_RUEDA * 2.0, R_RUEDA * 2.0)
	_mat_rueda = StandardMaterial3D.new()
	_mat_rueda.albedo_texture = _vp_rueda.get_texture()
	_mat_rueda.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	_mat_rueda.roughness = 0.4
	var mr := MeshInstance3D.new()
	mr.mesh = plato
	mr.material_override = _mat_rueda
	_giro.add_child(mr)
	var torreta := CylinderMesh.new()
	torreta.top_radius = 0.02
	torreta.bottom_radius = 0.07
	torreta.height = 0.12
	var mt := MeshInstance3D.new()
	mt.mesh = torreta
	mt.material_override = _mat(Color(0.85, 0.72, 0.35), 0.25, 0.9)
	mt.position = Vector3(0.0, 0.06, 0.0)
	_giro.add_child(mt)
	var bola := SphereMesh.new()
	bola.radius = 0.022
	bola.height = 0.044
	_bola = MeshInstance3D.new()
	_bola.mesh = bola
	_bola.material_override = _mat(Color(0.95, 0.95, 0.92), 0.15)
	_marco.add_child(_bola)
	_bola.visible = false
	# El letrero, siempre de cara (top_level: sin el espejo de la ciudad).
	_letrero = Label3D.new()
	_letrero.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_letrero.font_size = 64
	_letrero.pixel_size = 0.004
	_letrero.outline_size = 10
	_letrero.modulate = Color(1.0, 0.85, 0.4)
	_letrero.shaded = false
	_letrero.top_level = true
	add_child(_letrero)
	# La lampara y el crupier.
	metro._luz(self, Vector3(0.0, 2.6, 0.0), 6.0, 2.2, Color(1.0, 0.9, 0.7))
	var crupier = AVATAR.new()
	crupier.name = "Crupier"
	var n := "Camarero_Cantina"
	if not ResourceLoader.exists("%s/%s_%s.tres" % [AVATAR.CARPETA_CONJUNTOS, AVATAR.cuerpo_de(n), AVATAR.sin_cuerpo(n)]):
		n = "Mercader"
	crupier.viste(n)
	crupier.position = Vector3(0.4, 0.0, FONDO * 0.5 + 0.55)
	crupier.rotation.y = 0.0        # su frente es -z: mira a la mesa
	add_child(crupier)
	panel = PANEL.new()
	panel.mesa = self
	get_tree().root.add_child.call_deferred(panel)
	if red:
		if red.has_signal("ruleta"):
			red.ruleta.connect(_al_estado)
		if red.has_signal("ruleta_resultado"):
			red.ruleta_resultado.connect(func(d): if is_instance_valid(panel): panel.al_resultado(d))
		if red.has_signal("ruleta_respuesta"):
			red.ruleta_respuesta.connect(func(d): if is_instance_valid(panel): panel.al_respuesta(d))


func _exit_tree() -> void:
	if is_instance_valid(panel):
		panel.queue_free()


func _mat(c: Color, rugoso: float = 0.6, metal: float = 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = rugoso
	m.metallic = metal
	return m


func _caja(tam: Vector3, pos: Vector3, mat: Material) -> MeshInstance3D:
	var b := BoxMesh.new()
	b.size = tam
	var mi := MeshInstance3D.new()
	mi.mesh = b
	mi.material_override = mat
	mi.position = pos
	add_child(mi)
	return mi


## La caja que ocupa (en el espacio de la cantina), para la colision.
func caja() -> AABB:
	return AABB(position - Vector3(LARGO * 0.5, 0.0, FONDO * 0.5), Vector3(LARGO, ALTO, FONDO))


## Si `l` (coordenadas de la cantina) esta junto a la mesa, por el lado del jugador.
func junto(l: Vector3) -> bool:
	var d := l - position
	return absf(d.x) < LARGO * 0.5 + 0.6 and d.z > -FONDO * 0.5 - 1.8 and d.z < -FONDO * 0.5 + 0.2


## Con la base de la ciudad zurda: el paño se voltea en la textura y el cilindro con un espejo propio.
func hornea(espejo: bool) -> void:
	# Volteada la u, se lee de frente desde el lado del jugador y el cero cae en el extremo del cilindro.
	_mat_pano.uv1_scale = Vector3(-1.0 if espejo else 1.0, 1.0, 1.0)
	_mat_pano.uv1_offset = Vector3(1.0 if espejo else 0.0, 0.0, 0.0)
	_marco.scale.x = -1.0 if espejo else 1.0


func set_activa(si: bool) -> void:
	if si and not activa and is_instance_valid(panel):
		panel.nueva_sesion()
	activa = si
	if si and red and red.has_method("send_json"):
		red.send_json({"type": "c_ruleta_mesa"})
	if not si and is_instance_valid(panel):
		panel.cierra()


# ------------------------------------------------------------
#  La red
# ------------------------------------------------------------

func _al_estado(d: Dictionary) -> void:
	estado = d
	estado_t = Time.get_ticks_msec() / 1000.0
	_vp_pano.render_target_update_mode = SubViewport.UPDATE_ONCE
	_lienzo_pano.queue_redraw()
	if str(d.get("fase", "")) == "girando" and int(d.get("ronda", -1)) != _ronda_giro:
		_ronda_giro = int(d.get("ronda", -1))
		_theta0 = randf() * TAU
	if is_instance_valid(panel):
		panel.al_estado(d)


## Lo que falta de la fase (s).
func quedan() -> float:
	return maxf(0.0, float(estado.get("quedan", 0)) / 1000.0 - (Time.get_ticks_msec() / 1000.0 - estado_t))


# ------------------------------------------------------------
#  La rueda y la bola
# ------------------------------------------------------------

func _process(delta: float) -> void:
	if not activa:
		return
	_alfa = fmod(_alfa + VEL_ROTOR * delta, TAU)
	_giro.rotation.y = _alfa
	var fase := str(estado.get("fase", ""))
	var seg := TAU / 37.0
	match fase:
		"girando":
			var g: Dictionary = estado.get("giro", {}) if estado.get("giro") is Dictionary else {}
			var t := float(g.get("pasado", 0)) / 1000.0 + (Time.get_ticks_msec() / 1000.0 - estado_t)
			_coloca_bola(t, int(estado.get("numero", 0)), seg)
			_letrero.text = "NO VA MÁS"
		"resultado":
			_en_casilla(int(estado.get("numero", 0)), seg, 0.0)
			var n := int(estado.get("numero", 0))
			_letrero.text = tr("%d · %s") % [n, "VERDE" if n == 0 else ("ROJO" if PANO.es_rojo(n) else "NEGRO")]
		"apuestas":
			var h: Array = estado.get("historial", [])
			if h.is_empty():
				_bola.visible = false
			else:
				_en_casilla(int(h[0]), seg, 0.0)
			_letrero.text = tr("HAGAN JUEGO · %d s") % int(ceil(quedan()))
		_:
			_bola.visible = false
			_letrero.text = "RULETA"
	_letrero.global_position = global_transform * Vector3(0.0, 2.1, 0.0)


func _en_casilla(n: int, seg: float, alto: float) -> void:
	var k := PANO.CILINDRO.find(n)
	var th := k * seg - _alfa
	_bola.visible = true
	_bola.position = Vector3(cos(th) * R_CASILLA, 0.125 + H_BOLA * 0.5 + alto, sin(th) * R_CASILLA)


func _coloca_bola(t: float, n: int, seg: float) -> void:
	_bola.visible = true
	var w0 := 9.0
	var w1 := 2.2
	var a := (w0 - w1) / T_CAE
	var tf := minf(t, T_CAE)
	var theta_f := _theta0 + w0 * tf - 0.5 * a * tf * tf + (w1 * (t - T_CAE) if t > T_CAE else 0.0)
	if t < T_CAE:
		_theta_f = theta_f
		var y := 0.16 + 0.004 * sin(t * 30.0)
		_bola.position = Vector3(cos(theta_f) * R_PISTA, y, sin(theta_f) * R_PISTA)
		return
	var k := PANO.CILINDRO.find(n)
	var th_t := k * seg - _alfa
	# El destino, en la vuelta mas cercana a por donde va.
	th_t += round((theta_f - th_t) / TAU) * TAU
	var s := clampf((t - T_CAE) / (T_DENTRO - T_CAE), 0.0, 1.0)
	var e := s * s * (3.0 - 2.0 * s)
	var th := lerpf(theta_f, th_t, e)
	var r := lerpf(R_PISTA, R_CASILLA, e)
	# Un par de botes al caer.
	var bote := absf(sin(s * PI * 3.0)) * 0.03 * (1.0 - s)
	_bola.position = Vector3(cos(th) * r, lerpf(0.16, 0.125 + H_BOLA * 0.5, e) + bote, sin(th) * r)
