extends Node3D
# ============================================================
#  SPEEDER S-03: MOTO DE REPULSION PARA LA SUPERFICIE
#
#  Viaja en la bodega de la Freelancer (GarajeSpeeder.gd lo saca y lo
#  guarda). Montado, levita LEVITA metros sobre el suelo y corre a ras de
#  relieve; sin nadie encima se posa en sus patines.
#
#  EL SUELO ES EL MISMO QUE PISA EL PILOTO: la cota analitica del planeta
#  (PilotFPSController._suelo_bajo: relieve, cubiertas de ciudad, puestos,
#  casas) y, sobre el mar, la lamina del agua con sus olas. No hay
#  colisionador fisico del terreno, igual que para el piloto.
#
#  FISICA, en el marco del planeta (la vertical es la radial):
#    - vertical: un muelle con amortiguador hacia suelo + LEVITA, que solo
#      puede tirar hacia abajo con la gravedad. Asi, en una cresta a toda
#      velocidad, sale volando y cae en vez de pegarse al suelo.
#    - delante: empuje, turbo, freno y roce; de lado, agarre (derrapa un
#      poco en las curvas).
#    - giro: mas cerrado despacio que deprisa; se inclina en la curva.
#    - un muro (el suelo de delante sube mas de lo que salva el repulsor)
#      lo para en seco.
#    - ESQUIVA rocas (no arboles) (PlanetSurface.obstaculos_cerca): el rumbo
#      que lleva el jugador (`_rumbo`, el que mueven A/D) no se toca; encima
#      se suma un desvio (`_desvio`) para pasar por el costado mas corto de
#      lo que haya en el camino, que vuelve a cero en cuanto se ha librado.
#      Si aun asi roza algo (un bosque cerrado), frena y se aparta: no lo
#      atraviesa.
#    - LO SOLIDO: los edificios de las ciudades (no tienen colision: se
#      sacan de sus instancias, `_edificios`) entran en la misma lista que
#      los arboles. Las naves posadas, los puestos y las casas si tienen
#      cuerpos fisicos (MASCARA_SOLIDOS): unos rayos por delante los ven
#      venir para esquivarlos (`_rayos`) y el movimiento horizontal se hace
#      barriendo una caja del tamaño del speeder (`_barre`): al tocar, se
#      para en el contacto y resbala por la pared.
#
#  MODO CARRERA (`modo_carrera`, lo pone CarreraHUD mientras se esta inscrito
#  en una carrera): no esquiva nada solo -las rocas y los arcos del circuito
#  son el reto- y chocar sale caro: se pierde parte de la velocidad y unos
#  instantes no se acelera a tope (Ajustes carrera_choque_*).
#
#  LOS DEMAS LO VEN: GarajeSpeeder manda su estado (c_speeder) y cada
#  cliente pinta el de los otros con este mismo script en modo `remoto`
#  (ShipController._actualiza_speeder_remoto): sin fisica ni mandos, solo
#  el modelo, el jinete, las aletas, el polvo y el zumbido.
#
#  MANDOS: W acelera, S frena/marcha atras, A/D giran, Mayus turbo,
#  Espacio freno de aletas, C camara (fuera / ojos del jinete), raton mira.
# ============================================================

const MODELO := "res://assets/naves/speeder.glb"
const JINETE := preload("res://scripts/JineteSpeeder.gd")
const OLAS := preload("res://scripts/OlasMar.gd")
const BANDADAS := preload("res://scripts/BandadasAves.gd")
const AMBIENTE := preload("res://scripts/AmbientePlaneta.gd")
# Sensacion de velocidad en primera persona (shaders/velocidad_speeder):
# en su propia CanvasLayer, por encima de los filtros de PostProceso (-1) y
# por debajo del HUD (1), con su copia de pantalla para no pisarlos.
const SHADER_VELOCIDAD := preload("res://shaders/velocidad_speeder.gdshader")
const CAPA_VELOCIDAD := 0
const VEL_EFECTO_DESDE := 12.0   # m/s (~45 km/h): por debajo, nada
const TEMBLOR := 0.0022          # rad de vibracion de la camara a tope

const LEVITA := 0.45
const VEL_MAX := 41.7        # m/s (150 km/h)
const VEL_TURBO := 55.6      # m/s (200 km/h): el tope, con turbo
const VEL_ATRAS := 9.0
const EMPUJE := 13.0
const EMPUJE_TURBO := 17.0
const FRENO := 38.0
const ROCE := 0.22
const AGARRE := 4.5
const AGARRE_ESQUIVA := 16.0
const GIRO_LENTO := 2.0      # rad/s parado
const GIRO_RAPIDO := 0.75    # rad/s a toda velocidad
const GRAVEDAD := 16.0
const CAMPO := 8.0
const MUELLE := 80.0
const AMORTIGUA := 14.0
# Lo que puede subir de golpe el suelo delante sin que sea un muro.
const MURO := 2.6
const ALABEO_MAX := 0.5
# Esquiva: holgura lateral sobre el radio del obstaculo (medio ancho del
# speeder, 0,9, y algo de aire), desvio maximo y cada cuanto se pide la
# lista de obstaculos cercanos.
const ESQUIVA_MARGEN := 1.8
const DESVIO_MAX := 0.95
const OBST_RADIO := 90.0
const OBST_CADA := 0.2
# Lo que tiene cuerpo fisico y no es suelo: paredes de puestos y casas
# (capa 1) y el casco de las naves posadas (16, ShipController.CAPA_NAVE).
# La losa de las ciudades tambien esta en la 1, pero queda por debajo de
# la caja (que empieza a CAJA_SUELO sobre el origen).
const MASCARA_SOLIDOS := 1 | 16
# Con el jinete dentro (la cabeza va a ~1,9 sobre el origen): si no, se
# colaba por debajo de la panza de una nave posada.
const CAJA_TAM := Vector3(1.75, 1.75, 4.4)
const CAJA_SUELO := 0.3
const RAYOS_GRADOS := [-30.0, -15.0, 0.0, 15.0, 30.0]
# Ciudades: cada cuanto se vuelven a buscar sus instancias de edificios, y
# de que distancia al centro de una ciudad se miran sus edificios.
const EDIFICIOS_CADA := 5.0
const CIUDAD_RADIO := 1600.0

# Ojos del jinete si aun no los ha medido el esqueleto (marco del speeder).
const OJO_POR_DEFECTO := Vector3(0.0, 1.9, 0.18)

var planeta: Node3D = null
# La nave de la que salio (para el ambiente: noche, etc.).
var nave: Node3D = null
# Quien sabe donde esta el suelo (PilotFPSController): _suelo_bajo, _es_agua.
var piloto: Node = null

var montado := false
var velocidad := Vector3.ZERO
var adelante := Vector3.FORWARD
# Hacia donde quiere ir el jugador; `adelante` es eso mas el desvio de la esquiva.
var _rumbo := Vector3.FORWARD
var _desvio := 0.0
var _aparte := 0.0
var _obst: Array = []
var _reloj_obst := 0.0
# Los primeros `_n_esquiva` de `_obst` (rocas y edificios) se esquivan; el resto (arboles), no.
var _n_esquiva := 0
# Lo que han visto los rayos este fotograma (naves, puestos, casas).
var _obst_rayos: Array = []
var _caja_choque: BoxShape3D = null
# Sus propios cuerpos (las cajas de colision del .glb): fuera de todas las
# consultas, o la caja se chocaba consigo misma y se empujaba sin parar.
var _propios: Array[RID] = []
var _mmis_edificios: Array = []
var _reloj_edificios := 0.0
## Choques contra algo con cuerpo fisico (bancos de prueba).
var choques := 0
var _chocando := false
## Esquivando algo ahora mismo, y roces (bancos de prueba).
var esquivando := false
var roces := 0

var _rozando := false
var arriba := Vector3.UP
## Velocidad hacia delante (m/s), para el HUD.
var rapidez := 0.0
## Mientras GarajeSpeeder lo mueve por la rampa, la fisica no corre.
var guiado := false
## En carrera: sin esquiva automatica y chocar castiga (ver cabecera).
var modo_carrera := false
var _aturdido := 0.0
## Choques en carrera (para la HUD y los bancos).
var choques_carrera := 0
## Golpes de fuera (cavador de dunas), para los bancos.
var golpes_externos := 0
## El de otro jugador: lo mueve la red, no la fisica ni el teclado.
var remoto := false

var modelo: Node3D = null
var jinete: Node3D = null
var camara: Camera3D = null
var primera_persona := false

var _aletas := {}
var _aletas_base := {}
var _patines: Array = []
var _patas := 1.0
var _patas_red := -1.0
var _giro := 0.0
var _freno := 0.0
var _alabeo := 0.0
var _cabeceo := 0.0
var _pos_planeta := Vector3.INF
var _mira := Vector2.ZERO
var _cam_pos := Vector3.INF
var _luz: OmniLight3D = null
var _faro: SpotLight3D = null
var _faro_t := 0.0
var _noche := false
var _polvo: CPUParticles3D = null
var _sonido: AudioStreamPlayer3D = null
var _gen: AudioStreamGeneratorPlayback = null
var _fase := 0.0
var _fase2 := 0.0
var _t := 0.0
var _efecto: CanvasLayer = null
var _mat_vel: ShaderMaterial = null
## 0..1, lo que se ve del efecto ahora (bancos de prueba).
var fuerza_velocidad := 0.0


func _ready() -> void:
	name = "Speeder"
	var escena := load(MODELO) as PackedScene
	if escena:
		modelo = escena.instantiate() as Node3D
		modelo.name = "Modelo"
		add_child(modelo)
		for n in ["Aleta_Sup_D", "Aleta_Inf_D", "Aleta_Sup_I", "Aleta_Inf_I"]:
			var a := modelo.find_child(n, true, false) as Node3D
			if a:
				_aletas[n] = a
				_aletas_base[n] = a.transform
		for c in modelo.find_children("Patin_*", "", true, false):
			_patines.append(c)
		if not _pintura.is_empty():
			PinturaNave.pinta(modelo, _pintura, PinturaNave.MALLAS_SPEEDER)
		for co in modelo.find_children("*", "CollisionObject3D", true, false):
			_propios.append((co as CollisionObject3D).get_rid())
	_luz = OmniLight3D.new()
	_luz.name = "Repulsores"
	_luz.light_color = Color(0.3, 0.75, 1.0)
	_luz.omni_range = 3.5
	_luz.light_energy = 0.0
	_luz.position = Vector3(0.0, 0.25, -0.2)
	add_child(_luz)
	# El faro: montado, alumbra la pista por delante (de noche se nota; de dia, apenas).
	_faro = SpotLight3D.new()
	_faro.name = "Faro"
	_faro.light_color = Color(1.0, 0.95, 0.85)
	_faro.spot_range = 70.0
	_faro.spot_angle = 28.0
	_faro.spot_attenuation = 0.8
	_faro.light_energy = 0.0
	_faro.position = Vector3(0.0, 1.0, -2.0)
	_faro.rotation.x = deg_to_rad(-7.0)
	_faro.distance_fade_enabled = true
	_faro.distance_fade_begin = 300.0
	_faro.distance_fade_length = 100.0
	add_child(_faro)
	_monta_polvo()
	_monta_sonido()


# Lo coloca parado en `pos`, mirando a `hacia` (tangente al suelo).
func coloca(pos: Vector3, hacia: Vector3) -> void:
	global_position = pos
	if is_instance_valid(planeta):
		arriba = (pos - planeta.global_position).normalized()
	adelante = (hacia - arriba * hacia.dot(arriba)).normalized()
	_rumbo = adelante
	_desvio = 0.0
	_aparte = 0.0
	velocidad = Vector3.ZERO
	_pos_planeta = planeta.global_position if is_instance_valid(planeta) else Vector3.INF
	_orienta(0.0)


# Solo el cuerpo encima (para el speeder de otro jugador: sin camara).
## La librea de la nave del dueño (PinturaNave.librea; {} = de serie).
var _pintura := {}

func pon_pintura(canales: Dictionary) -> void:
	_pintura = canales
	if is_instance_valid(modelo):
		PinturaNave.pinta(modelo, canales, PinturaNave.MALLAS_SPEEDER)


func pon_jinete(si: bool, atuendo: String = "", look: String = "") -> void:
	montado = si
	if si and jinete == null and modelo:
		jinete = JINETE.new()
		jinete.monta(modelo)
	if jinete:
		jinete.visible = si
		if si and (atuendo != "" or look != ""):
			jinete.viste(atuendo, look)
	if si and _sonido and not _sonido.playing:
		_sonido.play()
		_gen = _sonido.get_stream_playback() as AudioStreamGeneratorPlayback
	elif not si and _sonido:
		_sonido.stop()
		_gen = null


func monta_jinete() -> void:
	pon_jinete(true)
	if camara == null:
		camara = Camera3D.new()
		camara.name = "CamaraSpeeder"
		camara.fov = 72.0
		camara.near = 0.05
		camara.far = 600000.0  # lunas lejanas (wipe del 15/10/2026)
		add_child(camara)
		camara.top_level = true
	_cam_pos = Vector3.INF
	_mira = Vector2.ZERO
	camara.make_current()
	_monta_efecto()
	_monta_bandadas()
	# Para el detector de yacimientos y el salvamento: se escanea desde aqui.
	add_to_group("speeder_montado")


func desmonta_jinete() -> void:
	montado = false
	if is_in_group("speeder_montado"):
		remove_from_group("speeder_montado")
	if _sonido:
		_sonido.stop()
	_gen = null
	if jinete:
		jinete.visible = false
	if camara:
		camara.clear_current(false)
	if _efecto:
		_efecto.queue_free()
		_efecto = null
		_mat_vel = null
	fuerza_velocidad = 0.0


# Punto junto al estribo izquierdo, donde se baja el piloto.
## Un golpe de fuera (el cavador de dunas embiste con la pala): empuja y deja unos instantes sin
## acelerar a tope, como tras un choque en carrera. El de otro jugador lo mueve la red: nada.
func golpe_externo(impulso: Vector3, aturdir := 1.2) -> void:
	if remoto or guiado:
		return
	velocidad += impulso
	_aturdido = maxf(_aturdido, aturdir)
	golpes_externos += 1


func punto_bajada() -> Vector3:
	var der := adelante.cross(arriba).normalized()
	return global_position - der * 1.6 + arriba * 0.1


func _unhandled_input(evento: InputEvent) -> void:
	if not montado or remoto:
		return
	if evento is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		_mira.x = clampf(_mira.x - OpcionesControles.raton(evento.relative).x * 0.0025, -2.6, 2.6)
		_mira.y = clampf(_mira.y - OpcionesControles.raton(evento.relative).y * 0.0025, -1.1, 0.9)
	elif evento is InputEventKey and evento.pressed and not evento.echo:
		if evento.keycode == KEY_C:
			primera_persona = not primera_persona
			_cam_pos = Vector3.INF
			get_viewport().set_input_as_handled()
		elif evento.keycode == KEY_ESCAPE:
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	elif evento is InputEventMouseButton and evento.pressed and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


# ------------------------------------------------------------
#  El suelo
# ------------------------------------------------------------

func _datos() -> Array:
	var rad: float = float(planeta.get("planet_radius")) if "planet_radius" in planeta else 7000.0
	var sem: float = float(planeta.get("terrain_seed")) if "terrain_seed" in planeta else 0.0
	var mar: float = float(planeta.get("sea_level")) if "sea_level" in planeta else 0.0
	return [rad, sem, mar]


# Radio del suelo en la direccion `dir` (desde el centro del planeta): sobre
# el mar, la lamina con su ola.
func suelo(dir: Vector3) -> float:
	var d := _datos()
	var r: float
	if is_instance_valid(piloto) and piloto.has_method("_suelo_bajo"):
		r = piloto._suelo_bajo(dir, d[0], d[1], d[2])
		if piloto.has_method("_es_agua") and piloto._es_agua(dir, d[0], d[1], d[2], r):
			var lava := float(planeta.get("lava_activity")) if planeta.get("lava_activity") != null else 0.0
			r += OLAS.altura(planeta.global_basis.inverse() * dir, d[0], d[2], d[1], lava)
	else:
		r = PilotFPSController.TERRENO.surface_radius(dir, d[0], d[1], d[2])
	return maxf(r, _suelo_visto(dir, r))


# Nunca por debajo de lo que se DIBUJA: lejos del centro del parche la malla
# suaviza el relieve y en las vaguadas queda por encima del suelo de verdad (ver
# PlanetSurface.RECENTRAR_SUELO); por el suelo de verdad, el speeder se veia
# hundido en la pista. Solo hacia arriba y con tope: lo que se ve es la cuenta
# buena salvo ese error, y si la malla aun no esta (o es la esfera lejana) no vale.
const VISTO_MAX := 30.0

func _suelo_visto(dir: Vector3, r: float) -> float:
	var ps = planeta.get("planet_surface") if is_instance_valid(planeta) else null
	if not (ps is Node3D) or not is_instance_valid(ps) or not ps.has_method("altura_vista"):
		return r
	var v: float = ps.altura_vista(((ps as Node3D).global_basis.inverse() * dir).normalized())
	if v <= r or v > r + VISTO_MAX:
		return r
	return v


func _suelo_en(p: Vector3) -> float:
	return suelo((p - planeta.global_position).normalized())


# ------------------------------------------------------------
#  Fisica
# ------------------------------------------------------------

func _physics_process(delta: float) -> void:
	if guiado or remoto or not is_instance_valid(planeta):
		return
	var c := planeta.global_position
	# Si el planeta se mueve, el speeder va con el.
	if _pos_planeta != Vector3.INF:
		global_position += c - _pos_planeta
	_pos_planeta = c
	var p := global_position
	var r := (p - c).length()
	arriba = (p - c) / r
	adelante = (adelante - arriba * adelante.dot(arriba)).normalized()
	_rumbo = (_rumbo - arriba * _rumbo.dot(arriba)).normalized()
	var der := adelante.cross(arriba).normalized()
	var antes := adelante

	# --- mandos ---
	var acel := 0.0
	var gira := 0.0
	var turbo := false
	var frena := false
	# Escribiendo en el chat las teclas son del campo, no del manillar.
	var foco := get_viewport().gui_get_focus_owner()
	if montado and not (foco is LineEdit or foco is TextEdit) and not ModoFoto.activo:
		if Teclas.pulsada(KEY_W) or Teclas.pulsada(KEY_UP):
			acel += 1.0
		if Teclas.pulsada(KEY_S) or Teclas.pulsada(KEY_DOWN):
			acel -= 1.0
		if Teclas.pulsada(KEY_A) or Teclas.pulsada(KEY_LEFT):
			gira += 1.0
		if Teclas.pulsada(KEY_D) or Teclas.pulsada(KEY_RIGHT):
			gira -= 1.0
		turbo = Teclas.pulsada(KEY_SHIFT)
		frena = Teclas.pulsada(KEY_SPACE)
		# Gamepad (esquema en Gamepad.gd): se suma a las teclas.
		if not remoto:
			Gamepad.marca("speeder")
		if not remoto and not UIStyle.hay_modal(get_tree()):
			acel = clampf(acel + Gamepad.gatillos(), -1.0, 1.0)
			gira = clampf(gira - Gamepad.stick_izq().x, -1.0, 1.0)
			turbo = turbo or Gamepad.boton(JOY_BUTTON_A)
			frena = frena or Gamepad.boton(JOY_BUTTON_X)
			var giro: Vector2 = Gamepad.mirar(delta)
			_mira.x = clampf(_mira.x - giro.x, -2.6, 2.6)
			_mira.y = clampf(_mira.y - giro.y, -1.1, 0.9)

	var v_f := velocidad.dot(adelante)
	var v_l := velocidad.dot(der)
	var v_r := velocidad.dot(arriba)

	# --- delante ---
	var tope := Ajustes.f("speeder_vel_turbo", VEL_TURBO) if turbo else Ajustes.f("speeder_vel_max", VEL_MAX)
	# Tras un choque en carrera, unos instantes sin acelerar a tope.
	if _aturdido > 0.0:
		_aturdido -= delta
		tope *= 0.45
	if acel > 0.0:
		if v_f < tope:
			# acel < 1 solo con gatillo a medias: empuja menos (tecla = 1).
			v_f = minf(v_f + (Ajustes.f("speeder_empuje_turbo", EMPUJE_TURBO) if turbo else Ajustes.f("speeder_empuje", EMPUJE)) * acel * delta, tope)
		else:
			v_f = maxf(v_f - Ajustes.f("speeder_freno", FRENO) * 0.3 * delta, tope)
	elif acel < 0.0:
		if v_f > 0.5:
			v_f -= Ajustes.f("speeder_freno", FRENO) * -acel * delta
		else:
			v_f = maxf(v_f - 6.0 * delta, -Ajustes.f("speeder_vel_atras", VEL_ATRAS))
	else:
		v_f -= v_f * Ajustes.f("speeder_roce", ROCE) * delta
	if frena:
		v_f = move_toward(v_f, 0.0, Ajustes.f("speeder_freno", FRENO) * 1.4 * delta)
	if not montado:
		v_f = move_toward(v_f, 0.0, 12.0 * delta)
	# Esquivando, los repulsores agarran de lado: si derrapa como en una
	# curva normal, a 200 km/h se desliza contra el tronco que esta rodeando.
	v_l *= exp(-(Ajustes.f("speeder_agarre_esquiva", AGARRE_ESQUIVA) if esquivando else Ajustes.f("speeder_agarre", AGARRE)) * delta)

	# --- giro ---
	_giro = lerpf(_giro, gira, 1.0 - exp(-6.0 * delta))
	var rapido := clampf(absf(v_f) / Ajustes.f("speeder_vel_turbo", VEL_TURBO), 0.0, 1.0)
	var tasa := _giro * lerpf(Ajustes.f("speeder_giro_lento", GIRO_LENTO), Ajustes.f("speeder_giro_rapido", GIRO_RAPIDO), rapido)
	if v_f < -0.5:
		tasa = -tasa
	_rumbo = _rumbo.rotated(arriba, tasa * delta).normalized()
	# Girando, la linea a la que volver es la nueva: la que marca el jugador.
	if absf(gira) > 0.1 or absf(v_f) < 0.5:
		_aparte = 0.0
	if _esquiva(p, v_f, acel > 0.0, delta):
		v_f = move_toward(v_f, minf(v_f, 8.0), Ajustes.f("speeder_freno", FRENO) * delta)
	adelante = _rumbo.rotated(arriba, _desvio).normalized()
	der = adelante.cross(arriba).normalized()

	# --- suelo y altura ---
	var bajo := suelo(arriba)
	var lejos := clampf(absf(v_f) * 0.18, 1.6, 14.0)
	var p_del := p + adelante * lejos * signf(v_f if absf(v_f) > 0.5 else 1.0)
	var delante := _suelo_en(p_del)
	var objetivo := maxf(bajo, lerpf(bajo, delante, 0.35)) + (Ajustes.f("speeder_levita", LEVITA) if montado else 0.0)
	# Muro: el suelo de delante sube mas de lo que salva el repulsor.
	var cerca := _suelo_en(p + adelante * signf(v_f) * 1.5) if absf(v_f) > 1.0 else bajo
	if cerca - r > Ajustes.f("speeder_muro", MURO) and absf(v_f) > 1.0:
		v_f = -v_f * 0.15
	var alto := r - objetivo
	# Dentro del campo de los repulsores (CAMPO m) el muelle empuja y tambien
	# tira hacia el suelo; fuera, solo la gravedad. Y sin subir mas deprisa
	# de lo que pide la pendiente: si no, cada duna era un trampolin.
	var a_r := -Ajustes.f("speeder_muelle", MUELLE) * alto - Ajustes.f("speeder_amortigua", AMORTIGUA) * v_r
	if not montado:
		a_r = -Ajustes.f("speeder_muelle", MUELLE) * 2.0 * alto - Ajustes.f("speeder_amortigua", AMORTIGUA) * 1.6 * v_r
	elif alto > Ajustes.f("speeder_campo", CAMPO):
		a_r = -Ajustes.f("speeder_gravedad", GRAVEDAD) * 2.0
	a_r = maxf(a_r, -Ajustes.f("speeder_gravedad", GRAVEDAD) * 4.0)
	v_r += a_r * delta
	var sube := (delante - bajo) / maxf(lejos / maxf(absf(v_f), 1.0), 0.05)
	if alto > -0.2:
		v_r = minf(v_r, maxf(sube, 0.0) + 1.5)
	velocidad = adelante * v_f + der * v_l + arriba * v_r
	var paso := velocidad * delta
	var paso_v := arriba * paso.dot(arriba)
	p += _barre(p, paso - paso_v) + paso_v
	p = _desencaja(p)
	p = _aparta(p, delta)
	_aparte += velocidad.dot(_rumbo.cross(arriba).normalized()) * delta
	# Nunca por debajo del suelo.
	var r2 := (p - c).length()
	var minimo := suelo((p - c) / r2) + (0.15 if montado else 0.0)
	if r2 < minimo:
		p = c + (p - c) / r2 * minimo
		if velocidad.dot(arriba) < 0.0:
			velocidad -= arriba * velocidad.dot(arriba)
	global_position = p
	rapidez = v_f
	_freno = lerpf(_freno, 1.0 if (frena or (acel < 0.0 and v_f > 0.5)) else 0.0, 1.0 - exp(-8.0 * delta))

	# Cabeceo con la pendiente (suelo detras y delante) y alabeo en la curva.
	var detras := _suelo_en(p - adelante * 1.8)
	var frente := _suelo_en(p + adelante * 2.2)
	var cab := atan2(frente - detras, 4.0) if alto < 0.8 else _cabeceo * 0.98
	_cabeceo = lerpf(_cabeceo, clampf(cab, -0.6, 0.6), 1.0 - exp(-5.0 * delta))
	# Se inclina con lo que gira de verdad (mando y esquiva).
	var giro_real := antes.signed_angle_to(adelante, arriba) / maxf(delta, 0.001)
	var alab := -clampf(giro_real / 1.2, -1.0, 1.0) * Ajustes.f("speeder_alabeo", ALABEO_MAX) * clampf(absf(v_f) / 30.0, 0.0, 1.0)
	_alabeo = lerpf(_alabeo, alab, 1.0 - exp(-4.0 * delta))
	_orienta(delta)


# ------------------------------------------------------------
#  Esquivar arboles y rocas
# ------------------------------------------------------------

func _pide_obstaculos(p: Vector3, delta: float) -> void:
	_reloj_obst -= delta
	if _reloj_obst > 0.0:
		return
	_reloj_obst = OBST_CADA
	_obst.clear()
	_n_esquiva = 0
	var ps = planeta.get("planet_surface") if is_instance_valid(planeta) else null
	if not (ps is Node3D) or not is_instance_valid(ps) or not ps.has_method("obstaculos_cerca"):
		_edificios(p, OBST_CADA)
		_n_esquiva = _obst.size()
		return
	var xf: Transform3D = (ps as Node3D).global_transform
	var local := xf.affine_inverse() * p
	for o in ps.obstaculos_cerca(local, OBST_RADIO, "roca"):
		_obst.append([xf * (o[0] as Vector3), float(o[1]), float(o[2])])
	_edificios(p, OBST_CADA)
	# Los arboles no se esquivan (se atraviesa el bosque a mano), pero siguen
	# siendo solidos: el tronco frena (_aparta) y la camara no se mete en la copa.
	_n_esquiva = _obst.size()
	for o in ps.obstaculos_cerca(local, OBST_RADIO, "arbol"):
		_obst.append([xf * (o[0] as Vector3), float(o[1]), float(o[2])])


# Ajusta `_desvio` para librar lo que haya delante en el rumbo del jugador
# y, con el camino libre, para volver poco a poco a su linea (`_aparte`:
# metros a la derecha de ella). Devuelve si conviene frenar (no da tiempo a
# rodearlo a esta velocidad).
#
# Signos: un desplazamiento lateral > 0 es a la DERECHA; un `_desvio` > 0
# gira a la IZQUIERDA (rotacion positiva sobre la vertical).
func _esquiva(p: Vector3, v_f: float, acelera: bool, delta: float) -> bool:
	_pide_obstaculos(p, delta)
	var quiere := 0.0
	var frenar := false
	esquivando = false
	if modo_carrera:
		# En carrera manda el piloto: lo que haya delante, se rodea a mano.
		_obst_rayos = []
		_desvio = lerpf(_desvio, 0.0, 1.0 - exp(-6.0 * delta))
		return false
	# Tambien despacio si se acelera: si no, metido entre arboles se quedaba
	# clavado contra un tronco sin buscar el hueco.
	if montado and (v_f > 2.0 or (acelera and v_f > -0.5)):
		var der := _rumbo.cross(arriba).normalized()
		var alcance := clampf(v_f * 1.8, 16.0, 80.0)
		var ventana := maxf(v_f * 1.2, 12.0)
		var cerca: Array = []
		_obst_rayos = _rayos(p, v_f)
		for o in _obst.slice(0, _n_esquiva) + _obst_rayos:
			var d: Vector3 = (o[0] as Vector3) - p
			var along := d.dot(_rumbo)
			if along < -2.0 or along > alcance:
				continue
			var lat := d.dot(der)
			var blando: float = o[1] + Ajustes.f("speeder_esquiva_margen", ESQUIVA_MARGEN)
			var duro: float = o[2] + Ajustes.f("speeder_esquiva_margen", ESQUIVA_MARGEN)
			if absf(lat) < blando + 8.0 + absf(_aparte):
				cerca.append([along, lat, blando, duro])
		# Desplazamientos laterales candidatos: seguir recto (0), volver a la
		# linea del jugador (-_aparte) y los dos costados de cada obstaculo,
		# por fuera de la copa y por fuera del tronco. Lo que llega en el
		# proximo segundo largo (`ventana`) manda: ningun tronco ni roca y lo
		# menos posible de copa; lo de mas lejos pesa poco, ya se rodeara (si
		# hubiera que librar TODO hasta 80 m casi nunca habria hueco). Gana el
		# mas corto, mejor si acerca a la linea y si sigue hacia el lado al
		# que ya se esta apartando.
		var cands: Array = [0.0, -_aparte]
		for b in cerca:
			for r in [b[2], b[3]]:
				cands.append(b[1] - r)
				cands.append(b[1] + r)
		var mejor := 0.0
		var coste_mejor := INF
		var duro_mejor := 0.0
		for sft in cands:
			var coste := absf(sft) * 0.5 + absf(_aparte + sft) * 0.5
			var duro := 0.0
			for b in cerca:
				var hueco := absf(b[1] - sft)
				var peso := 1.0 if b[0] < ventana else 0.25
				if hueco < b[3] and b[0] < ventana:
					duro += b[3] - hueco
				if hueco < b[2]:
					coste += (b[2] - hueco) * 6.0 * peso
			coste += duro * 60.0
			if absf(_desvio) > 0.05 and sft != 0.0 and signf(sft) == signf(_desvio):
				coste += 3.0
			if coste < coste_mejor:
				coste_mejor = coste
				mejor = sft
				duro_mejor = duro
		# A que distancia esta lo primero que obliga a apartarse.
		var primero := INF
		for b in cerca:
			if absf(b[1]) < b[2] and b[0] > -1.0:
				primero = minf(primero, b[0])
		if primero < INF:
			esquivando = true
			# Despacio puede apartarse mas (casi de lado); deprisa, menos.
			var tope := lerpf(1.35, Ajustes.f("speeder_desvio_max", DESVIO_MAX), clampf(v_f / Ajustes.f("speeder_vel_turbo", VEL_TURBO), 0.0, 1.0))
			quiere = clampf(-atan2(mejor, maxf(primero - 1.5, 2.5)) * 1.25, -tope, tope)
			if duro_mejor > 0.0 or (absf(quiere) >= tope * 0.98 and primero < v_f):
				frenar = true
		elif absf(mejor) > 0.3:
			# Camino libre: de vuelta a la linea, sin prisa.
			quiere = clampf(-atan2(mejor, 35.0), -0.25, 0.25)
	var ritmo := 9.0 if absf(quiere) > absf(_desvio) else 2.5
	_desvio = lerpf(_desvio, quiere, 1.0 - exp(-ritmo * delta))
	return frenar


# Los edificios de las ciudades cercanas, como obstaculos: su huella (la
# caja de la malla en planta, escalada) aproximada por un circulo entre el
# inscrito y el circunscrito. Las instancias se buscan cada EDIFICIOS_CADA s.
func _edificios(p: Vector3, delta: float) -> void:
	_reloj_edificios -= delta
	if _reloj_edificios <= 0.0:
		_reloj_edificios = EDIFICIOS_CADA
		_mmis_edificios.clear()
		var ciudades := planeta.find_child("Ciudades", true, false) if is_instance_valid(planeta) else null
		if ciudades != null:
			_mmis_edificios = ciudades.find_children("Edificios_*", "MultiMeshInstance3D", true, false)
	var r2 := OBST_RADIO * OBST_RADIO
	for n in _mmis_edificios:
		var mmi := n as MultiMeshInstance3D
		if mmi == null or not is_instance_valid(mmi) or mmi.multimesh == null or mmi.multimesh.mesh == null:
			continue
		var ciudad := mmi.get_parent() as Node3D
		if ciudad != null and ciudad.global_position.distance_to(p) > CIUDAD_RADIO:
			continue
		var mm := mmi.multimesh
		var caja := mm.mesh.get_aabb()
		var gt := mmi.global_transform
		for i in mm.instance_count:
			var xf := gt * mm.get_instance_transform(i)
			var centro := xf * caja.get_center()
			if centro.distance_squared_to(p) > r2 * 4.0:
				continue
			var sx := caja.size.x * xf.basis.x.length()
			var sz := caja.size.z * xf.basis.z.length()
			var radio := 0.5 * sqrt(sx * sx + sz * sz) * 0.85
			if radio < 0.3:
				continue   # oculto por el editor de mapa (escala 0)
			# Para la camara, la planta de verdad: el eje x del edificio y sus
			# medios lados (un circulo se comia la calle en uno alargado).
			var ex := xf.basis.x.normalized()
			_obst.append([centro, radio, radio, ex, sx * 0.5 + 0.5, sz * 0.5 + 0.5])


# Lo que tiene cuerpo fisico delante (naves posadas, paredes de puestos y
# casas): cinco rayos en abanico a la altura del speeder. Cada impacto es un
# obstaculo pequeño para la esquiva (una pared son varios impactos).
func _rayos(p: Vector3, v_f: float) -> Array:
	var out: Array = []
	if not montado or not is_inside_tree():
		return out
	var espacio := get_world_3d().direct_space_state
	var largo := clampf(absf(v_f) * 1.6, 14.0, 70.0)
	# Dos alturas: la del speeder y la de la cabeza del jinete (una nave
	# posada deja hueco debajo de la panza, pero no tanto).
	for alto in [0.9, 1.9]:
		var desde: Vector3 = p + arriba * alto
		for g in RAYOS_GRADOS:
			var dir := _rumbo.rotated(arriba, deg_to_rad(g))
			var q := PhysicsRayQueryParameters3D.create(desde, desde + dir * largo, MASCARA_SOLIDOS, _propios)
			var h := espacio.intersect_ray(q)
			if not h.is_empty():
				out.append([h["position"] as Vector3, 0.6, 0.4])
	return out


# Mueve en horizontal barriendo la caja del speeder: si toca algo solido, se
# queda en el contacto, pierde la velocidad contra la pared y resbala lo que
# le quede del paso a lo largo de ella. Devuelve el desplazamiento hecho.
func _barre(p: Vector3, mov: Vector3) -> Vector3:
	if mov.length_squared() < 1e-8 or not is_inside_tree():
		return mov
	if _caja_choque == null:
		_caja_choque = BoxShape3D.new()
		_caja_choque.size = CAJA_TAM
	var espacio := get_world_3d().direct_space_state
	var der := adelante.cross(arriba).normalized()
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = _caja_choque
	q.collision_mask = MASCARA_SOLIDOS
	q.exclude = _propios
	q.margin = 0.02
	q.transform = Transform3D(Basis(der, arriba, -adelante),
		p + arriba * (CAJA_SUELO + CAJA_TAM.y * 0.5) + adelante * 0.2)
	var hecho := Vector3.ZERO
	var queda := mov
	var choca := false
	for intento in 2:
		q.motion = queda
		var f := espacio.cast_motion(q)
		if f.is_empty() or f[0] >= 1.0:
			hecho += queda
			break
		choca = true
		var seguro: float = f[0]
		hecho += queda * seguro
		q.transform.origin += queda * seguro
		# La normal de lo que toca, en el punto donde chocaria.
		var q2 := PhysicsShapeQueryParameters3D.new()
		q2.shape = _caja_choque
		q2.collision_mask = MASCARA_SOLIDOS
		q2.exclude = _propios
		q2.margin = q.margin
		q2.transform = q.transform
		q2.transform.origin += queda * (f[1] - seguro)
		var info := espacio.get_rest_info(q2)
		var n: Vector3 = info.get("normal", -queda.normalized())
		n -= arriba * n.dot(arriba)
		if n.length_squared() < 1e-6:
			break
		n = n.normalized()
		var contra := velocidad.dot(-n)
		if contra > 0.0:
			velocidad += n * contra
		queda = queda * (1.0 - seguro)
		queda -= n * minf(queda.dot(n), 0.0)
	if choca and not _chocando:
		choques += 1
		_castigo_carrera()
	_chocando = choca
	return hecho


# En carrera, un golpe fuerte contra algo solido (roca, arco, grada) cuesta
# velocidad y unos instantes sin acelerar a tope.
func _castigo_carrera() -> void:
	if not modo_carrera or absf(rapidez) < 15.0:
		return
	choques_carrera += 1
	velocidad *= 1.0 - Ajustes.f("carrera_choque_freno", 0.45)
	_aturdido = Ajustes.f("carrera_choque_aturde", 0.9)


# Si despues de moverse la caja esta metida en algo solido (subiendo con el
# relieve bajo la panza de una nave, por ejemplo: la vertical no se barre),
# se saca en horizontal lo que se haya metido, y pierde la velocidad contra
# eso. Como mucho cuatro pasos por fotograma.
func _desencaja(p: Vector3) -> Vector3:
	if not is_inside_tree() or _caja_choque == null:
		return p
	var espacio := get_world_3d().direct_space_state
	var der := adelante.cross(arriba).normalized()
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = _caja_choque
	q.collision_mask = MASCARA_SOLIDOS
	q.exclude = _propios
	var base := Basis(der, arriba, -adelante)
	for intento in 4:
		q.transform = Transform3D(base, p + arriba * (CAJA_SUELO + CAJA_TAM.y * 0.5) + adelante * 0.2)
		var pares := espacio.collide_shape(q, 8)
		if pares.is_empty():
			break
		var prof := 0.0
		for i in range(0, pares.size() - 1, 2):
			prof = maxf(prof, (pares[i + 1] as Vector3).distance_to(pares[i]))
		var info := espacio.get_rest_info(q)
		var n: Vector3 = info.get("normal", -adelante)
		n -= arriba * n.dot(arriba)
		if n.length() < 0.3:
			# Lo toca por arriba o por abajo (una panza): fuera por donde vino.
			n = -velocidad - arriba * (-velocidad).dot(arriba)
			if n.length() < 0.1:
				n = -adelante
		n = n.normalized()
		p += n * clampf(prof + 0.03, 0.05, 1.0)
		var contra := velocidad.dot(-n)
		if contra > 0.0:
			velocidad += n * contra
		if not _chocando:
			choques += 1
		_chocando = true
	return p


# Red de seguridad: si aun asi se mete en un tronco o una roca, se aparta y
# pierde la velocidad que llevaba contra el.
func _aparta(p: Vector3, delta: float) -> Vector3:
	var roza := false
	for o in _obst:
		var d: Vector3 = p - (o[0] as Vector3)
		d -= arriba * d.dot(arriba)
		var minimo: float = o[2] + 0.8
		var dist := d.length()
		if dist >= minimo or dist < 0.001:
			continue
		var n := d / dist
		p += n * (minimo - dist)
		var contra := velocidad.dot(-n)
		if contra > 0.0:
			velocidad += n * contra
		velocidad *= exp(-3.0 * delta)
		roza = true
	if roza and not _rozando:
		roces += 1
	_rozando = roza
	return p


func _orienta(delta: float) -> void:
	var der := adelante.cross(arriba).normalized()
	global_transform.basis = Basis(der, arriba, -adelante)
	if modelo == null:
		return
	_t += delta
	var flota := 0.0
	if montado:
		flota = sin(_t * 2.3) * 0.025 + sin(_t * 5.1) * 0.008
	var b := Basis(Vector3.RIGHT, _cabeceo) * Basis(Vector3.FORWARD, _alabeo)
	# El giro, sobre el centro del speeder (no sobre el origen del asiento).
	var centro := Vector3(0.0, 0.8, 0.0)
	modelo.transform = Transform3D(b, centro - b * centro + Vector3(0.0, flota, 0.0))
	# Aletas: giran con la direccion y se abren al frenar.
	for n in _aletas:
		var arriba_a: bool = n.begins_with("Aleta_Sup")
		var abre := deg_to_rad(38.0) * _freno * (-1.0 if arriba_a else 1.0)
		var guia := Basis(Vector3.UP, _giro * deg_to_rad(22.0)) * Basis(Vector3.RIGHT, abre)
		_aletas[n].transform = Transform3D(guia * _aletas_base[n].basis, _aletas_base[n].origin)
	# Patines: fuera parado, dentro levitando.
	var patas_quiere := 0.0 if (montado or guiado) else 1.0
	if remoto and _patas_red >= 0.0:
		patas_quiere = _patas_red
	_patas = move_toward(_patas, patas_quiere, delta * 2.0)
	for pt in _patines:
		pt.scale = Vector3(1.0, lerpf(0.12, 1.0, _patas), 1.0)
	if _luz:
		_luz.light_energy = lerpf(_luz.light_energy, 2.2 if montado else 0.0, 1.0 - exp(-3.0 * delta))
	if _faro:
		# Solo de noche: de dia no se nota y cada luz cuesta.
		_faro_t -= delta
		if _faro_t <= 0.0:
			_faro_t = 1.0
			var estrella := get_node_or_null("/root/Main/StarLight") as DirectionalLight3D
			_noche = estrella != null and arriba.dot(estrella.global_transform.basis.z.normalized()) < 0.12
		var quiere_faro := 9.0 if (montado and _noche) else 0.0
		_faro.light_energy = lerpf(_faro.light_energy, quiere_faro, 1.0 - exp(-3.0 * delta))
		_faro.visible = _faro.light_energy > 0.05
	if jinete:
		jinete.giro = _giro


func _process(delta: float) -> void:
	_actualiza_polvo()
	_alimenta_sonido()
	if remoto:
		_orienta(delta)
		return
	if not montado or camara == null:
		return
	var ojos: Vector3 = OJO_POR_DEFECTO
	if jinete and jinete.ojos != Vector3.INF:
		ojos = jinete.ojos
	if jinete:
		jinete.primera_persona = primera_persona
		jinete._cabeza_suave = Vector2(_mira.x, _mira.y) if primera_persona else Vector2.ZERO
	var rapido := clampf(absf(rapidez) / Ajustes.f("speeder_vel_turbo", VEL_TURBO), 0.0, 1.0)
	camara.fov = lerpf(camara.fov, lerpf(72.0, 88.0, rapido), 1.0 - exp(-3.0 * delta))
	_actualiza_efecto(delta)
	if primera_persona:
		var ojo_g: Vector3 = jinete.global_transform * ojos if jinete else modelo.global_transform * ojos
		var base := modelo.global_transform.basis
		var mira := base * (Basis(Vector3.UP, _mira.x) * Basis(Vector3.RIGHT, _mira.y))
		# Vibracion: dos senos que no se repiten igual, mas fuerte con el efecto.
		var temb := Ajustes.f("speeder_temblor", TEMBLOR) * fuerza_velocidad
		mira = mira * Basis.from_euler(Vector3(sin(_t * 37.0) * temb + sin(_t * 61.0) * temb * 0.5,
			sin(_t * 29.0 + 1.3) * temb, sin(_t * 23.0 + 0.7) * temb * 0.6))
		camara.global_transform = Transform3D(mira.orthonormalized(), ojo_g)
		if _mat_vel != null:
			_mat_vel.set_shader_parameter("fuga", _punto_fuga())   # con la camara ya girada
		return
	# Fuera: detras y por encima, con la mirada del raton orbitando; se
	# recentra sola al ir deprisa.
	if absf(rapidez) > 8.0:
		_mira = _mira.lerp(Vector2(0.0, 0.0), 1.0 - exp(-1.5 * delta))
	var der := adelante.cross(arriba).normalized()
	var orbita := Basis(arriba, _mira.x) * Basis(der, _mira.y * 0.6)
	var dist := lerpf(5.0, 6.6, rapido)
	# Detras del RUMBO del jugador: al esquivar se ve al speeder apartarse.
	var quiere := global_position + orbita * (-(_rumbo if montado else adelante) * dist) + arriba * (1.9 + _mira.y * -1.5)
	# No por debajo del suelo.
	var c := planeta.global_position if is_instance_valid(planeta) else Vector3.ZERO
	if is_instance_valid(planeta):
		var rq := (quiere - c).length()
		var sq := _suelo_en(quiere) + 0.6
		if rq < sq:
			quiere = c + (quiere - c) / rq * sq
	# Como un brazo con muelle: si entre la cabeza del jinete y donde
	# quiere ir la camara hay una roca, la copa baja de un pino o un
	# edificio, se acerca hasta quedar fuera (empujarla de lado la metia en
	# la fachada de enfrente en una calle estrecha).
	var cabeza := global_position + arriba * 1.8
	var t_ok := 1.0
	for k in 9:
		var t := 1.0 - k * 0.1
		var punto := cabeza.lerp(quiere, t)
		var libre := true
		for o in _obst:
			var d: Vector3 = punto - (o[0] as Vector3)
			var vert := d.dot(arriba)
			d -= arriba * vert
			if (o as Array).size() > 3:
				# Edificio: dentro de su planta (y por debajo de su azotea, de sobra).
				var ex: Vector3 = o[3]
				var ez := arriba.cross(ex).normalized()
				if absf(d.dot(ex)) < float(o[4]) and absf(d.dot(ez)) < float(o[5]) and vert < 200.0:
					libre = false
					break
			elif d.length() < float(o[1]) + 0.6 and vert < float(o[1]) * 2.5 + 1.0:
				libre = false
				break
		if libre:
			t_ok = t
			break
		t_ok = t
	quiere = cabeza.lerp(quiere, t_ok)
	# Se suaviza el sitio RELATIVO al speeder, no el absoluto: si no, a
	# 120 m/s la camara se quedaba decenas de metros atras.
	var rel := quiere - global_position
	if _cam_pos == Vector3.INF:
		_cam_pos = rel
	_cam_pos = _cam_pos.lerp(rel, 1.0 - exp(-7.0 * delta))
	var objetivo := global_position + arriba * 1.2 + adelante * 2.5
	camara.global_position = global_position + _cam_pos
	if (objetivo - camara.global_position).length() > 0.01:
		camara.look_at(objetivo, arriba)


# ------------------------------------------------------------
#  Bandadas que se espantan al pasar (BandadasAves.gd, perfil del speeder)
#
#  BandadasAves lee de su "nave" lo mismo que de una nave de verdad: estas
#  propiedades y funciones son esa cara.
# ------------------------------------------------------------

var _bandadas: Node3D = null
var _comarca: Dictionary = {}
var _comarca_t := 0.0

var is_in_atmosphere: bool:
	get: return true
var is_landed: bool:
	get: return not montado
var current_speed: float:
	get: return absf(rapidez)
var altitude: float:
	get:
		if not is_instance_valid(planeta):
			return 9999.0
		return (global_position - planeta.global_position).length() - suelo(arriba)
var ambiente:
	get: return nave.get("ambiente") if is_instance_valid(nave) else null


func _busca_planeta() -> Node3D:
	return planeta


func morro_mundo() -> Vector3:
	return adelante


# Los biomas de donde va el speeder (no de donde quedo la nave), un par de
# veces por segundo: la misma cuenta que hace la nave para su ambiente.
func pesos_comarca() -> Dictionary:
	var ahora := Time.get_ticks_msec() / 1000.0
	if ahora - _comarca_t > 0.5 or _comarca.is_empty():
		_comarca_t = ahora
		var d := _datos()
		var linea: float = planeta.linea_nieve() if planeta.has_method("linea_nieve") else 0.70
		var extra: bool = bool(planeta.get("biomas_extra")) if planeta.get("biomas_extra") != null else false
		_comarca = AMBIENTE.clasifica_comarca(arriba, d[1], d[2], d[0], linea, extra)
	return _comarca


func _monta_bandadas() -> void:
	if _bandadas != null or remoto:
		return
	_bandadas = BANDADAS.new()
	_bandadas.name = "Bandadas"
	_bandadas.perfil_speeder()
	add_child(_bandadas)
	_bandadas.configura(self)


# ------------------------------------------------------------
#  Sensacion de velocidad (primera persona)
# ------------------------------------------------------------

func _monta_efecto() -> void:
	if _efecto != null or remoto:
		return
	_efecto = CanvasLayer.new()
	_efecto.name = "EfectoVelocidad"
	_efecto.layer = CAPA_VELOCIDAD
	var copia := BackBufferCopy.new()
	copia.copy_mode = BackBufferCopy.COPY_MODE_VIEWPORT
	_efecto.add_child(copia)
	var rect := ColorRect.new()
	rect.name = "Velocidad"
	rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_mat_vel = ShaderMaterial.new()
	_mat_vel.shader = SHADER_VELOCIDAD
	rect.material = _mat_vel
	_efecto.add_child(rect)
	_efecto.visible = false
	add_child(_efecto)


func _actualiza_efecto(delta: float) -> void:
	if _mat_vel == null:
		return
	var quiere := 0.0
	if primera_persona:
		quiere = clampf((absf(rapidez) - Ajustes.f("speeder_efecto_desde", VEL_EFECTO_DESDE)) / (Ajustes.f("speeder_vel_turbo", VEL_TURBO) - Ajustes.f("speeder_efecto_desde", VEL_EFECTO_DESDE)), 0.0, 1.0)
		quiere = quiere * quiere * (3.0 - 2.0 * quiere)
	fuerza_velocidad = lerpf(fuerza_velocidad, quiere, 1.0 - exp(-4.0 * delta))
	_efecto.visible = fuerza_velocidad > 0.01
	_mat_vel.set_shader_parameter("fuerza", fuerza_velocidad)


# Donde cae en pantalla la direccion de marcha: las estelas salen de ahi y no
# del centro, para que al girar la cabeza el efecto no gire con ella (se
# queda pegado al camino). Mirando de lado o atras, el punto sale por el borde.
func _punto_fuga() -> Vector2:
	var por_defecto := Vector2(0.5, 0.46)
	if camara == null or not primera_persona:
		return por_defecto
	var loc := camara.global_transform.basis.inverse() * adelante
	if loc.z > -0.05:
		var lado := Vector2(loc.x, -loc.y)
		if lado.length() < 0.001:
			return por_defecto
		return Vector2(0.5, 0.5) + lado.normalized() * 1.1
	var tam := camara.get_viewport().get_visible_rect().size
	var aspecto := tam.x / maxf(tam.y, 1.0)
	var t := tan(deg_to_rad(camara.fov) * 0.5)
	var f := Vector2(0.5 + loc.x / -loc.z / (2.0 * t * aspecto), 0.5 - loc.y / -loc.z / (2.0 * t) - 0.04)
	return f.clamp(Vector2(-0.6, -0.6), Vector2(1.6, 1.6))


# ------------------------------------------------------------
#  Polvo bajo los repulsores
# ------------------------------------------------------------

func _monta_polvo() -> void:
	_polvo = CPUParticles3D.new()
	_polvo.name = "Polvo"
	_polvo.amount = 90
	_polvo.lifetime = 1.4
	_polvo.local_coords = false
	_polvo.emitting = false
	var q := QuadMesh.new()
	q.size = Vector2(1.2, 1.2)
	var m := StandardMaterial3D.new()
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	m.vertex_color_use_as_albedo = true
	var tex := GradientTexture2D.new()
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(0.5, 0.0)
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 1))
	g.set_color(1, Color(1, 1, 1, 0))
	tex.gradient = g
	m.albedo_texture = tex
	q.material = m
	_polvo.mesh = q
	_polvo.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	_polvo.emission_box_extents = Vector3(0.6, 0.05, 0.8)
	_polvo.direction = Vector3(0, 1, 1)
	_polvo.spread = 35.0
	_polvo.initial_velocity_min = 1.5
	_polvo.initial_velocity_max = 4.0
	_polvo.gravity = Vector3.ZERO
	_polvo.damping_min = 1.5
	_polvo.damping_max = 3.0
	_polvo.scale_amount_min = 0.6
	_polvo.scale_amount_max = 1.8
	var curva := Curve.new()
	curva.add_point(Vector2(0, 0.4))
	curva.add_point(Vector2(1, 1.6))
	_polvo.scale_amount_curve = curva
	var col := Gradient.new()
	col.set_color(0, Color(0.72, 0.62, 0.5, 0.35))
	col.set_color(1, Color(0.72, 0.62, 0.5, 0.0))
	_polvo.color_ramp = col
	_polvo.position = Vector3(0.0, 0.0, 1.2)
	add_child(_polvo)


func _actualiza_polvo() -> void:
	if _polvo == null:
		return
	var corre := montado and absf(rapidez) > 6.0
	_polvo.emitting = corre
	if corre:
		# Siempre a ras de suelo, aunque salte.
		var c := planeta.global_position if is_instance_valid(planeta) else Vector3.ZERO
		var r := _suelo_en(global_position) if is_instance_valid(planeta) else 0.0
		_polvo.global_position = c + arriba * (r + 0.1) - adelante * 1.2
		_polvo.speed_scale = lerpf(0.8, 2.0, clampf(absf(rapidez) / Ajustes.f("speeder_vel_turbo", VEL_TURBO), 0.0, 1.0))


# ------------------------------------------------------------
#  Zumbido del motor (sintetizado: no hay muestra grabada)
# ------------------------------------------------------------

const MEZCLA := 22050.0

func _monta_sonido() -> void:
	var g := AudioStreamGenerator.new()
	g.mix_rate = MEZCLA
	g.buffer_length = 0.15
	_sonido = AudioStreamPlayer3D.new()
	_sonido.name = "Motor"
	_sonido.stream = g
	_sonido.volume_db = -8.0
	_sonido.unit_size = 6.0
	_sonido.position = Vector3(0.0, 0.9, 1.9)
	add_child(_sonido)


func _alimenta_sonido() -> void:
	if _gen == null:
		return
	if not montado:
		return
	var rapido := clampf(absf(rapidez) / Ajustes.f("speeder_vel_turbo", VEL_TURBO), 0.0, 1.0)
	var f1 := lerpf(55.0, 190.0, rapido)
	var f2 := f1 * 2.02
	var vol := lerpf(0.10, 0.22, rapido)
	var n := _gen.get_frames_available()
	for i in n:
		_fase = fmod(_fase + f1 / MEZCLA, 1.0)
		_fase2 = fmod(_fase2 + f2 / MEZCLA, 1.0)
		var s := (2.0 * _fase - 1.0) * 0.55 + sin(_fase2 * TAU) * 0.35 + (randf() - 0.5) * 0.18
		_gen.push_frame(Vector2.ONE * s * vol)


# ------------------------------------------------------------
#  Red
# ------------------------------------------------------------

# Lo que se manda a los demas (GarajeSpeeder, a 10 por segundo).
func estado_red() -> Dictionary:
	return {
		"x": snappedf(global_position.x, 0.01), "y": snappedf(global_position.y, 0.01),
		"z": snappedf(global_position.z, 0.01),
		"fx": snappedf(adelante.x, 0.001), "fy": snappedf(adelante.y, 0.001), "fz": snappedf(adelante.z, 0.001),
		"ux": snappedf(arriba.x, 0.001), "uy": snappedf(arriba.y, 0.001), "uz": snappedf(arriba.z, 0.001),
		"m": 1 if montado else 0, "v": snappedf(rapidez, 0.1), "g": snappedf(_giro, 0.01),
		"f": snappedf(_freno, 0.01), "a": snappedf(_alabeo, 0.01), "c": snappedf(_cabeceo, 0.01),
		"p": snappedf(_patas, 0.01),
	}


# El de otro jugador: lo que manda su cliente. Los angulos se suavizan; la
# posicion la interpola ShipController (como la del piloto a pie).
func aplica_red(e: Dictionary, delta: float) -> void:
	var k := 1.0 - exp(-10.0 * delta)
	var f := Vector3(float(e.get("fx", 0.0)), float(e.get("fy", 0.0)), float(e.get("fz", -1.0)))
	var u := Vector3(float(e.get("ux", 0.0)), float(e.get("uy", 1.0)), float(e.get("uz", 0.0)))
	if u.length_squared() > 0.5:
		arriba = arriba.slerp(u.normalized(), k).normalized()
	if f.length_squared() > 0.5:
		adelante = adelante.slerp(f.normalized(), k).normalized()
	adelante = (adelante - arriba * adelante.dot(arriba)).normalized()
	rapidez = float(e.get("v", 0.0))
	_giro = lerpf(_giro, float(e.get("g", 0.0)), k)
	_freno = lerpf(_freno, float(e.get("f", 0.0)), k)
	_alabeo = lerpf(_alabeo, float(e.get("a", 0.0)), k)
	_cabeceo = lerpf(_cabeceo, float(e.get("c", 0.0)), k)
	_patas_red = float(e.get("p", 1.0))
