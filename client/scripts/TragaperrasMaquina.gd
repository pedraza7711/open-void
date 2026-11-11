extends Node3D

# ============================================================
#  UNA TRAGAPERRAS DE LA CANTINA («ORBITAL 5»), LO QUE SE VE
#
#  Las reglas y el azar son del servidor (server/tragaperras.js,
#  tragaperras_juego.js). Aqui el mueble y la pantalla:
#
#    LA PANTALLA   un SubViewport con los cinco rodillos (TragaperrasSimbolos.
#                  dibuja_rodillos), el bote arriba y el premio abajo. Al
#                  tirar, los rodillos echan a girar en el acto; cuando llega
#                  el resultado, cada uno frena y se para (de izquierda a
#                  derecha) en lo que ha dicho el servidor. Luego se repasan
#                  las lineas ganadoras de una en una.
#    LAS LUCES     bombillas en el marco que corren; con premio, parpadean
#                  todas, y la luz de la maquina sube.
#    EL SONIDO     sintetizado (sin archivos): el tic-tic del giro, el golpe
#                  de cada rodillo al pararse, la musiquilla del premio.
#    LA PALANCA    baja y sube al tirar.
#
#  Hijo de la cantina (CantinaCarreras.gd), en sus unidades (una persona
#  mide 1,8). El frente de la maquina mira a +z; el jugador se pone delante.
#  El panel (TragaperrasPanel.gd) es uno para todas: lo abre la cantina con
#  [E] junto a una.
# ============================================================

signal termino(maquina)

const SIM := preload("res://scripts/TragaperrasSimbolos.gd")

const ANCHO := 0.82
const FONDO := 0.7
const ALTO := 2.05
const LARGO_CINTA := 30
const VEL := 15.0                  # simbolos por segundo, girando
const FRENA := 0.38                # s que tarda un rodillo en frenar
const ENTRE := 0.3                 # s entre que se para un rodillo y el siguiente
const MIN_GIRO := 0.75             # s girando como poco antes de que pare el primero
const VP := Vector2i(640, 560)
const CAJA := Rect2(30, 92, 580, 372)
const PINTA_RAPIDO := 30.0         # veces por segundo que se pinta la pantalla girando o con premio
const PINTA_QUIETA := 4.0          # y quieta (el bote late despacio)

var indice := 0
var cintas: Array = []             # [5][LARGO_CINTA] simbolos
var pos: Array = [0.0, 0.0, 0.0, 0.0, 0.0]
var bote := 0
var activa := false
var resultado: Dictionary = {}     # el ultimo s_tragaperras_resultado (o vista) que se esta pintando
var rotulo_abajo := ""
var jugador := ""                  # quien la esta usando (otro piloto), si se sabe

var _fase: Array = ["parado", "parado", "parado", "parado", "parado"]
var _para_en: Array = [0.0, 0.0, 0.0, 0.0, 0.0]      # cuando empieza a frenar cada rodillo
var _desde: Array = [0.0, 0.0, 0.0, 0.0, 0.0]
var _hasta: Array = [0.0, 0.0, 0.0, 0.0, 0.0]
var _t0 := 0.0
var _esperando := false            # girando sin resultado aun
var _t_fin := -100.0               # cuando se paro el ultimo
var _t := 0.0
var _vp: SubViewport
var _lienzo: Control
var _mat_pantalla: StandardMaterial3D
var _bombillas: Array = []
var _mat_on: StandardMaterial3D
var _mat_off: StandardMaterial3D
var _luz: OmniLight3D
var _palanca: Node3D
var _lado: Node3D
var _palanca_t := 9.0
var _voz: AudioStreamPlayer3D
var _voz2: AudioStreamPlayer3D
var _sonidos: Dictionary = {}
var _tic_t := 0.0
var _azar := RandomNumberGenerator.new()
var _pinta_t := 0.0
var _paso_luces := -1


class Lienzo extends Control:
	var m = null

	func _draw() -> void:
		if m == null:
			return
		draw_rect(Rect2(Vector2.ZERO, size), Color(0.05, 0.02, 0.1))
		# Arriba, el nombre y el bote.
		var f := ThemeDB.fallback_font
		draw_rect(Rect2(0, 0, size.x, 70), Color(0.12, 0.03, 0.22))
		var titulo := "ORBITAL 5"
		draw_string_outline(f, Vector2(24, 50), titulo, HORIZONTAL_ALIGNMENT_LEFT, -1, 40, 6, Color(0, 0, 0))
		draw_string(f, Vector2(24, 50), tr(titulo), HORIZONTAL_ALIGNMENT_LEFT, -1, 40, Color(1.0, 0.45, 0.85))
		var b := tr("BOTE  %s CR") % m.miles(m.bote)
		var bw := f.get_string_size(tr(b), HORIZONTAL_ALIGNMENT_LEFT, -1, 30).x
		var pulso := 0.75 + 0.25 * sin(m._t * 4.0)
		draw_string_outline(f, Vector2(size.x - bw - 24, 46), b, HORIZONTAL_ALIGNMENT_LEFT, -1, 30, 6, Color(0, 0, 0))
		draw_string(f, Vector2(size.x - bw - 24, 46), tr(b), HORIZONTAL_ALIGNMENT_LEFT, -1, 30, Color(1.0, 0.85, 0.3) * pulso)
		SIM.dibuja_rodillos(self, m, CAJA, m._t)
		# Abajo, lo que toca decir.
		var t: String = m.rotulo_abajo
		if t != "":
			var tw := f.get_string_size(tr(t), HORIZONTAL_ALIGNMENT_LEFT, -1, 34).x
			draw_string_outline(f, Vector2((size.x - tw) * 0.5, size.y - 30), t, HORIZONTAL_ALIGNMENT_LEFT, -1, 34, 6, Color(0, 0, 0))
			draw_string(f, Vector2((size.x - tw) * 0.5, size.y - 30), tr(t), HORIZONTAL_ALIGNMENT_LEFT, -1, 34, Color(1.0, 0.9, 0.4))


func monta(cantina: Node3D, metro: Node3D, i: int) -> void:
	indice = i
	_azar.seed = 1000 + i
	for r in 5:
		var c: Array = []
		for k in LARGO_CINTA:
			c.append(_al_azar())
		cintas.append(c)
		pos[r] = float(_azar.randi_range(0, LARGO_CINTA - 1))
	var tonos := [Color(0.55, 0.1, 0.45), Color(0.1, 0.3, 0.6), Color(0.6, 0.35, 0.05), Color(0.1, 0.45, 0.4), Color(0.45, 0.12, 0.6)]
	var cuerpo := _mat(tonos[i % tonos.size()], 0.4, 0.5)
	var negro := _mat(Color(0.04, 0.04, 0.05), 0.5, 0.3)
	var cromo := _mat(Color(0.8, 0.8, 0.85), 0.2, 1.0)
	# El mueble: la base, el cuerpo con la pantalla inclinada, la repisa de los botones y el copete.
	_caja(Vector3(ANCHO, 0.95, FONDO), Vector3(0.0, 0.475, 0.0), cuerpo)
	_caja(Vector3(ANCHO + 0.02, 0.06, FONDO + 0.02), Vector3(0.0, 0.03, 0.0), negro)
	_caja(Vector3(ANCHO, 0.95, FONDO * 0.75), Vector3(0.0, 1.425, -FONDO * 0.125), cuerpo)
	_caja(Vector3(ANCHO - 0.04, 0.08, 0.3), Vector3(0.0, 0.99, FONDO * 0.5 - 0.05), negro)
	_caja(Vector3(ANCHO + 0.06, 0.3, FONDO * 0.8), Vector3(0.0, ALTO - 0.15, -FONDO * 0.1), negro)
	_caja(Vector3(ANCHO - 0.08, 0.06, 0.04), Vector3(0.0, 0.15, FONDO * 0.5 + 0.005), cromo)
	# Botones de la repisa.
	var colores := [Color(1.0, 0.2, 0.2), Color(1.0, 0.8, 0.1), Color(0.2, 1.0, 0.4), Color(0.2, 0.6, 1.0)]
	for k in 4:
		_caja(Vector3(0.1, 0.03, 0.07), Vector3(-0.24 + k * 0.16, 1.045, FONDO * 0.5 - 0.08), _mat(colores[k], 0.3, 0.0, 2.0))
	# La bandeja de los creditos.
	_caja(Vector3(0.4, 0.06, 0.12), Vector3(0.0, 0.3, FONDO * 0.5 + 0.04), cromo)
	# La pantalla: el dibujo de los rodillos.
	_vp = SubViewport.new()
	_vp.size = VP
	_vp.disable_3d = true
	_vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	add_child(_vp)
	_lienzo = Lienzo.new()
	_lienzo.m = self
	_lienzo.size = Vector2(VP)
	_vp.add_child(_lienzo)
	var q := QuadMesh.new()
	q.size = Vector2(0.66, 0.66 * float(VP.y) / VP.x)
	_mat_pantalla = StandardMaterial3D.new()
	_mat_pantalla.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_mat_pantalla.albedo_texture = _vp.get_texture()
	_mat_pantalla.cull_mode = BaseMaterial3D.CULL_DISABLED
	var pant := MeshInstance3D.new()
	pant.mesh = q
	pant.material_override = _mat_pantalla
	pant.position = Vector3(0.0, 1.45, FONDO * 0.25 + 0.012)
	pant.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(pant)
	var marco := _caja(Vector3(0.74, 0.66, 0.02), Vector3(0.0, 1.45, FONDO * 0.25 + 0.001), cromo)
	# El copete: el nombre en neon, con bombillas alrededor.
	var l: Label3D = metro._rotulo(self, "ORBITAL 5", Vector3(0.0, ALTO - 0.15, FONDO * 0.3 + 0.02), 0.0, 64, 0.0021,
		Color(1.0, 0.5, 0.9), 8)
	l.shaded = false
	_mat_on = _mat(Color(1.0, 0.85, 0.4), 0.3, 0.0, 6.0)
	_mat_off = _mat(Color(0.35, 0.25, 0.12), 0.5)
	var esfera := SphereMesh.new()
	esfera.radius = 0.022
	esfera.height = 0.044
	esfera.radial_segments = 8
	esfera.rings = 4
	for k in 9:
		for y: float in [ALTO - 0.02, ALTO - 0.28]:
			var b := MeshInstance3D.new()
			b.mesh = esfera
			b.position = Vector3(-ANCHO * 0.5 + 0.06 + k * (ANCHO - 0.12) / 8.0, y, FONDO * 0.3 + 0.03)
			b.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(b)
			_bombillas.append(b)
	# La palanca, al costado derecho (+x; con la ciudad zurda, se le da la vuelta en hornea).
	_lado = Node3D.new()
	add_child(_lado)
	_palanca = Node3D.new()
	_palanca.position = Vector3(ANCHO * 0.5 + 0.05, 1.1, 0.05)
	_lado.add_child(_palanca)
	_caja(Vector3(0.08, 0.16, 0.16), Vector3(ANCHO * 0.5 + 0.04, 1.1, 0.05), cromo).reparent(_lado, false)
	var vara := CylinderMesh.new()
	vara.top_radius = 0.015
	vara.bottom_radius = 0.015
	vara.height = 0.45
	var mv := MeshInstance3D.new()
	mv.mesh = vara
	mv.material_override = cromo
	mv.position = Vector3(0.04, 0.22, 0.0)
	_palanca.add_child(mv)
	var bola := SphereMesh.new()
	bola.radius = 0.05
	bola.height = 0.1
	var mb := MeshInstance3D.new()
	mb.mesh = bola
	mb.material_override = _mat(Color(0.9, 0.1, 0.15), 0.25, 0.0, 0.6)
	mb.position = Vector3(0.04, 0.46, 0.0)
	_palanca.add_child(mb)
	_luz = metro._luz(self, Vector3(0.0, 1.7, 1.0), 3.2, 1.2, tonos[i % tonos.size()].lightened(0.4))
	# Los sonidos.
	for n in ["tic", "para", "gana", "grande", "gratis"]:
		_sonidos[n] = _sintetiza(n)
	_voz = AudioStreamPlayer3D.new()
	_voz.unit_size = 4.0
	_voz.max_distance = 18.0
	_voz.volume_db = -6.0
	_voz.position = Vector3(0.0, 1.4, 0.3)
	add_child(_voz)
	_voz2 = AudioStreamPlayer3D.new()
	_voz2.unit_size = 4.0
	_voz2.max_distance = 18.0
	_voz2.volume_db = -10.0
	_voz2.position = Vector3(0.0, 1.4, 0.3)
	add_child(_voz2)
	_luces(0.0)


func _al_azar() -> String:
	# Los de abajo salen mas (como en las tiras de verdad).
	var pesos := [8, 8, 7, 5, 4, 3, 2, 2, 1]
	var n := _azar.randi_range(0, 39)
	for k in pesos.size():
		n -= int(pesos[k])
		if n < 0:
			return SIM.SIMBOLOS[k]
	return "chatarra"


func _mat(c: Color, rugoso: float = 0.6, metal: float = 0.0, emite: float = 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = rugoso
	m.metallic = metal
	if emite > 0.0:
		m.emission_enabled = true
		m.emission = c
		m.emission_energy_multiplier = emite
	return m


func _caja(tam: Vector3, p: Vector3, mat: Material) -> MeshInstance3D:
	var b := BoxMesh.new()
	b.size = tam
	var mi := MeshInstance3D.new()
	mi.mesh = b
	mi.material_override = mat
	mi.position = p
	add_child(mi)
	return mi


## La caja que ocupa (en el espacio de la cantina), para la colision.
func caja() -> AABB:
	return AABB(position - Vector3(ANCHO * 0.5 + 0.1, 0.0, FONDO * 0.5), Vector3(ANCHO + 0.2, ALTO, FONDO))


## Si `l` (coordenadas de la cantina) esta delante de la maquina.
func junto(l: Vector3) -> bool:
	var d := l - position
	return absf(d.x) < ANCHO * 0.5 + 0.12 and d.z > FONDO * 0.5 - 0.1 and d.z < FONDO * 0.5 + 1.5


## Con la base de la ciudad zurda, la pantalla se ve al reves: se voltea la textura.
func hornea(espejo: bool) -> void:
	_mat_pantalla.uv1_scale = Vector3(-1.0 if espejo else 1.0, 1.0, 1.0)
	_mat_pantalla.uv1_offset = Vector3(1.0 if espejo else 0.0, 0.0, 0.0)
	_lado.scale.x = -1.0 if espejo else 1.0


func set_activa(si: bool) -> void:
	activa = si
	_pinta_t = 0.0
	_repinta()


## La pantalla se pinta a su ritmo (no a cada fotograma): rapido girando o celebrando, despacio quieta.
func _repinta() -> void:
	_lienzo.queue_redraw()
	_vp.render_target_update_mode = SubViewport.UPDATE_ONCE


static func miles(v: int) -> String:
	var s := str(absi(v))
	var out := ""
	while s.length() > 3:
		out = "." + s.substr(s.length() - 3) + out
		s = s.substr(0, s.length() - 3)
	return ("-" if v < 0 else "") + s + out


# ------------------------------------------------------------
#  El giro
# ------------------------------------------------------------

func girando() -> bool:
	return _esperando or _fase.any(func(f): return f != "parado")


## Echa a girar los rodillos ya (antes de que conteste el servidor).
func empieza() -> void:
	_t0 = _t
	_esperando = true
	resultado = {}
	rotulo_abajo = ""
	_palanca_t = 0.0
	for r in 5:
		_fase[r] = "gira"


## Lo que ha salido: cada rodillo frenara hasta su simbolo, de izquierda a derecha.
## `d`: s_tragaperras_resultado o s_tragaperras_vista ({rodillos[5][3], ganadoras, premio, ...}).
func pon_resultado(d: Dictionary) -> void:
	if not girando():
		empieza()
	resultado = d
	_esperando = false
	if d.has("bote"):
		bote = int(d["bote"])
	var base := maxf(_t + 0.15, _t0 + MIN_GIRO)
	for r in 5:
		_para_en[r] = base + r * ENTRE


## El servidor no ha dejado tirar: los rodillos se paran donde esten.
func cancela() -> void:
	_esperando = false
	for r in 5:
		if _fase[r] != "parado":
			_fase[r] = "parado"
			pos[r] = round(pos[r])
	_voz.stop()


func _process(delta: float) -> void:
	_t += delta
	var antes := girando()
	for r in 5:
		match str(_fase[r]):
			"gira":
				pos[r] = float(pos[r]) + VEL * delta
				if not _esperando and not resultado.is_empty() and _t >= float(_para_en[r]):
					_frena(r)
			"frena":
				var s := clampf((_t - float(_para_en[r])) / FRENA, 0.0, 1.0)
				# Frena con un pequeño rebote al final.
				var e := 1.0 - pow(1.0 - s, 3.0)
				var rebote := sin(s * PI) * 0.12 * s
				pos[r] = lerpf(float(_desde[r]), float(_hasta[r]), e) + rebote
				if s >= 1.0:
					pos[r] = float(_hasta[r])
					_fase[r] = "parado"
					_suena("para", _voz2)
					if r == 4:
						_al_parar()
	if girando():
		_tic_t -= delta
		if _tic_t <= 0.0:
			_tic_t = 0.075
			_suena("tic", _voz)
	elif antes:
		_tic_t = 0.0
	# La palanca: baja y sube.
	_palanca_t += delta
	var baja := clampf(1.0 - absf(_palanca_t - 0.18) / 0.18, 0.0, 1.0)
	_palanca.rotation.x = baja * 1.1
	var premio := int(resultado.get("premio", 0)) if not girando() else 0
	_luces(_t if premio <= 0 else _t * 4.0, premio > 0 and _t - _t_fin < 6.0)
	if activa:
		_pinta_t -= delta
		if _pinta_t <= 0.0:
			_pinta_t = 1.0 / (PINTA_RAPIDO if (girando() or premio > 0 and _t - _t_fin < 6.0) else PINTA_QUIETA)
			_repinta()


func _frena(r: int) -> void:
	_fase[r] = "frena"
	_desde[r] = pos[r]
	var hasta := ceilf(float(pos[r]) + VEL * FRENA / 3.0)
	_hasta[r] = hasta
	# Lo que ha dicho el servidor, en la cinta: fila 0 (arriba) = hasta + 2.
	var rod: Array = resultado.get("rodillos", [])
	if rod.size() == 5:
		var col: Array = rod[r]
		for f in 3:
			cintas[r][posmod(int(hasta) + 2 - f, LARGO_CINTA)] = str(col[f])


func _al_parar() -> void:
	_t_fin = _t
	var premio := int(resultado.get("premio", 0))
	var apostado := int(resultado.get("apostado", 0))
	var g = resultado.get("gratis")
	if int(resultado.get("boteGanado", 0)) > 0:
		rotulo_abajo = tr("¡¡BOTE!!  %s CR") % miles(int(resultado["boteGanado"]))
		_suena("grande", _voz)
	elif g is Dictionary and int(g.get("ganadas", 0)) > 0:
		rotulo_abajo = tr("¡%d TIRADAS GRATIS!") % int(g["ganadas"])
		_suena("gratis", _voz)
	elif premio > 0:
		rotulo_abajo = tr("PREMIO  %s CR") % miles(premio)
		_suena("grande" if apostado > 0 and premio >= apostado * 10 else "gana", _voz)
	elif g is Dictionary and int(g.get("quedan", 0)) > 0:
		rotulo_abajo = tr("GRATIS: QUEDAN %d") % int(g["quedan"])
	else:
		rotulo_abajo = ""
	if jugador != "" and premio > 0:
		rotulo_abajo = tr("%s · %s") % [jugador, rotulo_abajo]
	termino.emit(self)


## Las celdas que brillan (las de las lineas premiadas y las nebulosas): {Vector2i(rodillo, fila): brillo}.
func celdas_premio(t: float) -> Dictionary:
	var out := {}
	if girando() or resultado.is_empty():
		return out
	var b := 0.6 + 0.4 * sin(t * 8.0)
	for g in resultado.get("ganadoras", []):
		var lin := int(g.get("linea", 1)) - 1
		if lin < 0 or lin >= SIM.LINEAS.size():
			continue
		for r in int(g.get("n", 0)):
			out[Vector2i(r, int(SIM.LINEAS[lin][r]))] = b
	var sc = resultado.get("scatter")
	if sc is Dictionary:
		for c in sc.get("celdas", []):
			out[Vector2i(int(c[0]), int(c[1]))] = b
	return out


## La linea ganadora que toca enseñar ahora (van pasando): {linea, filas, n} o {}.
func linea_que_se_ve(t: float) -> Dictionary:
	if girando() or resultado.is_empty():
		return {}
	var gs: Array = resultado.get("ganadoras", [])
	if gs.is_empty():
		return {}
	var k := int((t - _t_fin) / 1.1) % gs.size()
	var g: Dictionary = gs[k]
	var lin := int(g.get("linea", 1)) - 1
	if lin < 0 or lin >= SIM.LINEAS.size():
		return {}
	return {"linea": lin, "filas": SIM.LINEAS[lin], "n": int(g.get("n", 3))}


func _luces(t: float, todas: bool = false) -> void:
	var paso := int(t * 6.0)
	# Solo cuando cambia el paso del parpadeo (cambiar 18 materiales a cada fotograma costaba).
	var clave := paso * 2 + (1 if todas else 0)
	if clave == _paso_luces:
		return
	_paso_luces = clave
	for k in _bombillas.size():
		var on := (paso % 2 == 0) if todas else ((k + paso) % 3 == 0)
		(_bombillas[k] as MeshInstance3D).material_override = _mat_on if on else _mat_off
	if _luz:
		_luz.light_energy = (2.0 + sin(t * 10.0) * 0.9) if todas else 1.2


# ------------------------------------------------------------
#  Los sonidos (sintetizados, como los de CombateFX.gd)
# ------------------------------------------------------------

func _suena(n: String, p: AudioStreamPlayer3D) -> void:
	if not activa or not _sonidos.has(n) or not p.is_inside_tree():
		return
	p.stream = _sonidos[n]
	p.play()


func _sintetiza(id: String) -> AudioStreamWAV:
	var fs := 22050
	var dur: float = {"tic": 0.03, "para": 0.12, "gana": 0.7, "grande": 1.8, "gratis": 1.3}[id]
	var n := int(fs * dur)
	var datos := PackedByteArray()
	datos.resize(n * 2)
	var semilla := 4242
	var fase := 0.0
	# Las notas de las musiquillas (Hz) y lo que dura cada una.
	var notas: Array = {"gana": [523.0, 659.0, 784.0, 1047.0], "grande": [523.0, 659.0, 784.0, 1047.0, 784.0, 1047.0, 1319.0, 1568.0],
		"gratis": [392.0, 523.0, 659.0, 784.0, 988.0, 1175.0]}.get(id, [])
	for i in n:
		var t := float(i) / fs
		semilla = (semilla * 1103515245 + 12345) & 0x7fffffff
		var ruido := float(semilla) / 0x7fffffff * 2.0 - 1.0
		var v := 0.0
		match id:
			"tic":
				fase += TAU * 1800.0 / fs
				v = (sin(fase) * 0.4 + ruido * 0.3) * exp(-t * 180.0)
			"para":
				fase += TAU * lerpf(180.0, 70.0, t / dur) / fs
				v = sin(fase) * exp(-t * 30.0) * 0.8 + ruido * exp(-t * 90.0) * 0.4
			_:
				var cada := dur / notas.size()
				var k := mini(int(t / cada), notas.size() - 1)
				var tl := t - k * cada
				fase += TAU * float(notas[k]) / fs
				# Onda cuadrada suave, como de recreativa, con un poco de vibrato en la ultima.
				var cuadrada := 1.0 if sin(fase) > 0.0 else -1.0
				v = (cuadrada * 0.25 + sin(fase * 2.0) * 0.15) * exp(-tl * 5.0) * clampf(tl / 0.005, 0.0, 1.0)
		datos.encode_s16(i * 2, int(clampf(v, -1.0, 1.0) * 26000.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = fs
	w.data = datos
	return w
