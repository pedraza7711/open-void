extends Node

# ============================================================
#  LA ESTRUCTURA DE LA NAVE, QUE SE OYE  (20/10/2026)
#
#  Lo que llega a la cabina por el casco, no por el aire:
#
#    CRUJIDOS Y GEMIDOS   el casco cruje con la fuerza G SOSTENIDA (no con
#                         un pico de un instante), con el estres que lleva
#                         el IFCS (ifcs_estado.estres) y mas con la bodega
#                         cargada (ifcs.carga): la misma G tira mas de una
#                         carguera llena. Si la carga fuerte dura, gime; y
#                         al soltarla, el casco se asienta con un gemido.
#    BATANEO              el fuselaje traquetea al acercarse a la perdida:
#                         empieza BATANEO_MARGEN grados ANTES de alfaPerdida,
#                         cuando el IFCS aun no ha perdido nada (perdida = 0),
#                         y crece en la perdida. Es el aviso de verdad: el
#                         del HUD llega cuando ya se cae. VibracionCabina
#                         tiembla con el mismo numero (bataneo_previo).
#    GOLPE DE CAJA        el «¡CRASH! Carga suelta» de SeguimientoContrato:
#                         un golpe sordo contra el suelo de la bodega, con
#                         un rebote, mas fuerte cuanto mas rapida la caja.
#    TREN                 el motor del tren mientras la animacion se mueve
#                         (sale o se recoge), con el desbloqueo al empezar y
#                         el cierre al acabar; y el golpe al tocar suelo,
#                         segun la velocidad de bajada. Un toque duro cruje.
#
#  Y lo que trajo el vuelo del 20/10/2026 (telemetria del IFCS y sistemas):
#
#    HIELO                al cuajar en el casco (la telemetria `hielo` sube)
#                         chisporrotea fino, mas cuanto mas deprisa y mas
#                         grueso; al desprenderse (baja: reentrada, salir del
#                         frio) salta a placas, con chasquido y golpecitos,
#                         a rafagas en la reentrada. En la sublimacion lenta
#                         del vacio no suena. El hielo adelanta la perdida
#                         (IFCS.HIELO_PERDIDA): el bataneo empieza antes y
#                         traquetea mas (HIELO_BATANEO).
#    MOTORES TOCADOS      de Main.sistemas_estado (motor_1..4): uno tocado
#                         (salud < 1, aun rinde entero) suena aspero, a
#                         fallos; uno que ya no rinde (salud < 60 %) tose, a
#                         menudo y mas con gas. Cada lado por su bus con
#                         panoramica (MotorBabor/MotorEstribor -> Motor): se
#                         oye de que lado esta el malo, y los exteriores mas
#                         graves. Uno que se para en marcha se apaga con su
#                         ultima tos y la turbina cayendo.
#    COLCHON DE AIRE      el efecto suelo (telemetria `suelo`) a velocidad:
#                         un retumbo grave de la panza mientras dura y un
#                         golpe de aire suave al entrar. Colgada despacio
#                         sobre el suelo, o posada, nada.
#
#  Todo se fabrica aqui (sintesis modal: impulsos de friccion que excitan
#  los modos de una chapa), en segundo plano al arrancar, como el zumbido
#  de ShipAudio. Nada grabado, nada descargado.
#
#  Solo cliente (sin servidor ni paridad). Va por el bus "Motor" de
#  ShipAudio: llega por la estructura, y en la cabina se oye igual o mas.
#  Desde fuera, los crujidos, el bataneo y la caja bajan FUERA_DB; el tren
#  y la toma se oyen igual (son mecanismos de fuera).
#
#  Lo monta ShipAudio (hijo suyo) y lee la nave del jugador por su cuenta:
#  no hace falta tocar ShipController. Bancos: tests/estructura_sonora.gd
#  (cada causa, headless) y tests/estructura_en_juego.gd (juego real).
# ============================================================

const HZ := 22050

# --- Crujidos ---
const CRUJIDO_DB := -10.0
# G a la que empieza a crujir y G a la que cruje a tope (sin carga).
const G_UMBRAL := 2.2
const G_PLENO := 6.0
# Constante de tiempo de la "G sostenida" (s): un tiron de un instante no cruje.
const G_SOSTENIDA_S := 1.2
# Cuanto multiplica la carga el exceso de G (1 + carga * esto; carga 0..1,5).
const PESO_CARGA := 0.7
# Lo que suma el estres del IFCS (0..1) a la tension del casco.
const ESTRES_PESO := 0.45

# --- Bataneo ---
const BATANEO_DB := -7.0
# Grados antes de alfaPerdida a los que empieza a traquetear.
const BATANEO_MARGEN := 4.0
# alfaPerdida de la Cendal Laborer (IFCS.PERFIL_BASE.aero), si la nave no
# trae la suya en la prediccion.
const ALFA_PERDIDA := 15.0

# --- Golpe de una caja suelta ---
const GOLPE_CARGA_DB := -3.0

# --- Tren ---
const TREN_DB := -12.0
const TOMA_DB := -2.0
# Velocidad de bajada (m/s) de un toque duro: ahi la toma suena a tope y cruje.
const TOMA_DURA := 4.0

# Desde fuera de la cabina (vista de persecucion): crujidos, bataneo y caja.
const FUERA_DB := -9.0

# Segundos de silencio al aparecer una nave: el tren que se coloca y el
# "aterrizaje" del primer paquete no son nada que oir.
const SILENCIO_INICIO := 1.5

# --- Hielo en el casco (telemetria `hielo` del IFCS, 0..1) ---
const HIELO_DB := -14.0
const HIELO_SUELTA_DB := -8.0
# Lo que tiene que crecer (1/s) para chisporrotear, y bajar para soltarse a
# placas. El IFCS cuaja hasta ~0,011/s, funde a 0,02/s, en la reentrada
# hasta 0,5/s y en el vacio sublima a 0,002/s (eso no suena).
const HIELO_CUAJA_MIN := 0.0015
const HIELO_SUELTA_MIN := 0.006
# Cuanto mas bataneo con el casco helado a tope (x 1 + hielo * esto).
const HIELO_BATANEO := 0.6
const IFCS_GD := preload("res://scripts/IFCS.gd")

# --- Motores tocados (Main.sistemas_estado.piezas) ---
const MOTOR_DB := -10.0
const TOS_DB := -6.0
# Los cuatro motores principales y su x (m a estribor; plano_freelancer.js).
const MOTORES := {"motor_1": -10.92, "motor_2": -7.88, "motor_3": 7.88, "motor_4": 10.92}
# Lo que se abre a cada lado el sonido de un motor (panoramica del bus).
const LADO_PAN := 0.6
const BUS_LADO := {"b": "MotorBabor", "e": "MotorEstribor"}

# --- Efecto suelo (telemetria `suelo`, 0..1) ---
const COLCHON_DB := -16.0

const VOCES := 5

var en_cabina := false

# Lo que ha sonado, para el banco: {que, db, t}.
var disparos: Array = []
# Estado que el banco puede leer.
var tension := 0.0
var g_sostenida := 1.0
var nivel_bataneo := 0.0
var tren_giro := 0.0
# Naves distintas vistas (el banco en juego lo mira).
var reinicios := 0
var hielo := 0.0
# Lo que cambia el hielo (1/s), suavizado: la telemetria llega a saltos.
var ritmo_hielo := 0.0
var nivel_motor := {"b": 0.0, "e": 0.0}
var nivel_colchon := 0.0

var _h_ant := -1.0
var _cuaja := 0.0
var _sig_cuaja := 0.008
var _suelta := 0.0
var _sig_placa := 0.015
var _t_placa := 0.0
var _vivos := {}
var _motores_on_ant := false
var _t_tos := {"b": 0.0, "e": 0.0}
var _en_colchon := false
var _voces_lado := {"b": [], "e": []}
var _bucle_lado := {}
var _colchon: AudioStreamPlayer

var _sonidos: Dictionary = {}
var _tarea := -1
var _voces: Array = []
var _voz_sig := 0
var _bat: AudioStreamPlayer
var _tren: AudioStreamPlayer

var _reloj := 0.0
var _silencio := SILENCIO_INICIO
var _iniciada := false
var _t_crujido := 0.0
var _tension_max := 0.0
var _posada_ant := false
var _vdesc_max := 0.0
var _tren_mov := false
var _tren_fuera := false
var _tren_suena := false
var _nave_ant: Node = null
var _pos_ant := Vector3.ZERO
var _hay_pos := false
var _rng := RandomNumberGenerator.new()
var _ticks_ant := 0


func _ready() -> void:
	name = "EstructuraSonora"
	_rng.randomize()
	for i in VOCES:
		_voces.append(_reproductor())
	_bat = _reproductor()
	_tren = _reproductor()
	_colchon = _reproductor()
	for lado in BUS_LADO:
		var bus := _bus_lado(BUS_LADO[lado], -LADO_PAN if lado == "b" else LADO_PAN)
		for k in 2:
			_voces_lado[lado].append(_reproductor(bus))
		_bucle_lado[lado] = _reproductor(bus)
	_tarea = WorkerThreadPool.add_task(func(): _sonidos = fabrica())
	var red := get_node_or_null("/root/NetworkManager")
	if red and red.has_signal("carga_golpe"):
		red.connect("carga_golpe", al_golpe_carga)


func _exit_tree() -> void:
	espera()


## Espera a que acaben de fabricarse los sonidos (el banco, y al salir).
func espera() -> void:
	if _tarea >= 0:
		WorkerThreadPool.wait_for_task_completion(_tarea)
		_tarea = -1


func listo() -> bool:
	return not _sonidos.is_empty()


func _reproductor(bus := "") -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.bus = bus if bus != "" else ("Motor" if AudioServer.get_bus_index("Motor") != -1 else "Master")
	add_child(p)
	return p


# Un bus de un lado de la nave: panoramica y de ahi al bus "Motor" (que en
# la cabina sube, como el resto de lo que llega por la estructura).
static func _bus_lado(nombre: String, pan: float) -> String:
	if AudioServer.get_bus_index(nombre) != -1:
		return nombre
	var idx := AudioServer.bus_count
	AudioServer.add_bus(idx)
	AudioServer.set_bus_name(idx, nombre)
	AudioServer.set_bus_send(idx, "Motor" if AudioServer.get_bus_index("Motor") != -1 else "Master")
	var p := AudioEffectPanner.new()
	p.pan = pan
	AudioServer.add_bus_effect(idx, p)
	return nombre


# Una nave nueva (o la misma, recien montada): se olvida lo de antes.
func reinicia() -> void:
	_silencio = SILENCIO_INICIO
	_iniciada = false
	_hay_pos = false
	_vdesc_max = 0.0
	g_sostenida = 1.0
	tension = 0.0
	_tension_max = 0.0
	_h_ant = -1.0
	ritmo_hielo = 0.0
	_cuaja = 0.0
	_suelta = 0.0
	_vivos.clear()
	_en_colchon = false


# ------------------------------------------------------------
#  LECTURA DE LA NAVE
# ------------------------------------------------------------

func _nave_local() -> Node3D:
	var main := get_node_or_null("/root/Main")
	var red := get_node_or_null("/root/NetworkManager")
	if main == null or red == null or not ("active_ships" in main):
		return null
	var n = main.active_ships.get(red.local_player_id)
	return n if n != null and is_instance_valid(n) and n is Node3D else null


func _process(delta: float) -> void:
	# El silencio de inicio va con el reloj de verdad: al aparecer la nave se
	# compilan sombreadores y los fotogramas largos traen un delta recortado.
	var ahora := Time.get_ticks_msec()
	if _ticks_ant > 0:
		_silencio = maxf(0.0, _silencio - maxf((ahora - _ticks_ant) / 1000.0 - delta, 0.0))
	_ticks_ant = ahora
	var nave := _nave_local()
	if nave == null:
		# Sin _nave_ant = null: si la misma nave vuelve, no es nueva.
		paso(delta, {"sin_nave": true})
		return
	if nave != _nave_ant:
		_nave_ant = nave
		reinicia()
		reinicios += 1
	paso(delta, lee_nave(nave, delta))


## Lo que hace falta de la nave, en un diccionario (el banco los fabrica).
func lee_nave(nave: Node3D, delta: float) -> Dictionary:
	var t := telemetria(nave)
	var est = nave.get("ifcs_estado")
	var e: Dictionary = est if est is Dictionary else {}
	var l := {
		"posada": nave.get("is_landed") == true,
		"atmosfera": nave.get("is_in_atmosphere") == true,
		"t": t,
		"estres": _num(e.get("estres")),
		"carga": _num(e.get("carga")),
		"alfa_perdida": alfa_perdida(nave),
		"tren_fuera": nave.get("tren_fuera") == true,
		"motores_on": nave.get("motores_on") != false,
		"motores": motores(sistemas(nave)),
	}
	var ap = nave.get("tren_animador")
	l["tren_moviendo"] = ap is AnimationPlayer and is_instance_valid(ap) and (ap as AnimationPlayer).is_playing() \
		and str((ap as AnimationPlayer).current_animation) == str(nave.get("_anim_tren"))
	# Velocidad de bajada: la de la prediccion si vuela con ella; si no, lo
	# que baja el nodo por su vertical (con los saltos del origen fuera).
	var pos := nave.global_position
	if _hay_pos and delta > 0.0:
		var d := pos - _pos_ant
		if d.length() / delta < 400.0:
			l["v_desc"] = -d.dot(nave.global_transform.basis.y.normalized()) / delta
	_pos_ant = pos
	_hay_pos = true
	if t.has("vVer"):
		l["v_desc"] = -_num(t.get("vVer"))
	return l


# La del IFCS: la prediccion si vuela con ella (fresca, a cada fotograma);
# si no, la del servidor. Como VibracionCabina._telemetria.
static func telemetria(nave: Node) -> Dictionary:
	var p = nave.get("prediccion")
	if p != null and bool(p.get("activa")) and p.get("t") is Dictionary and not (p.get("t") as Dictionary).is_empty():
		return p.get("t")
	var i = nave.get("ifcs_estado")
	return i if i is Dictionary else {}


static func alfa_perdida(nave: Node) -> float:
	var p = nave.get("prediccion") if nave else null
	if p != null and p.get("perfil") is Dictionary:
		var ae = (p.get("perfil") as Dictionary).get("aero")
		if ae is Dictionary and ae.has("alfaPerdida"):
			return float(ae["alfaPerdida"])
	return ALFA_PERDIDA


## alfaPerdida con el casco helado: el IFCS la baja hielo * HIELO_PERDIDA.
static func alfa_perdida_hielo(alfa_perd: float, h: float) -> float:
	return alfa_perd - clampf(h, 0.0, 1.0) * Ajustes.f("hielo_perdida", IFCS_GD.HIELO_PERDIDA)


## Lo que el hielo multiplica el bataneo (1 sin hielo).
static func refuerzo_hielo(h: float) -> float:
	return 1.0 + clampf(h, 0.0, 1.0) * Ajustes.f("estructura_hielo_bataneo", HIELO_BATANEO)


## El estado de los sistemas de a bordo: el de la nave si lo trae (el banco)
## o el de Main (lo que manda el servidor, ver ShipController._cuenta_averias).
static func sistemas(nave: Node) -> Dictionary:
	var s = nave.get("sistemas_estado") if nave != null else null
	if not (s is Dictionary):
		var ml := Engine.get_main_loop()
		var main: Node = (ml as SceneTree).root.get_node_or_null("Main") if ml is SceneTree else null
		s = main.get("sistemas_estado") if main != null else null
	return s if s is Dictionary else {}


## Los motores principales que trae el estado: {id, x, lado b/e, salud,
## rend, vivo, mal}. Sin piezas, ninguno (se da por sana).
static func motores(sist: Dictionary) -> Array:
	var out: Array = []
	var piezas = sist.get("piezas")
	if not (piezas is Dictionary):
		return out
	for id in MOTORES:
		var p = piezas.get(id)
		if not (p is Dictionary):
			continue
		var salud := _num(p.get("salud"), 1.0)
		var rend := _num(p.get("rend"), 1.0)
		var vivo := _num(p.get("op"), 1.0) != 0.0 and salud > 0.0 and rend > 0.0
		var x: float = MOTORES[id]
		out.append({"id": id, "x": x, "lado": "b" if x < 0.0 else "e", "salud": salud, "rend": rend,
			"vivo": vivo, "mal": mal_motor(salud, rend) if vivo else 0.0})
	return out


## 0..1: lo mal que suena un motor en marcha. Tocado (rinde entero, salud
## por encima del 60 %): 0,15-0,45, aspero. Sin rendir entero: 0,5-1, tose.
static func mal_motor(salud: float, rend: float) -> float:
	if salud >= 0.999:
		return 0.0
	if rend >= 0.999:
		return lerpf(0.15, 0.45, clampf((1.0 - salud) / 0.4, 0.0, 1.0))
	return lerpf(0.5, 1.0, clampf((1.0 - rend) / 0.65, 0.0, 1.0))


## Por lado (b, e): `mal` del peor motor en marcha, su `x`, y `falta`: el
## empuje que no da ese lado (1 por motor parado).
static func lados_motor(lista: Array) -> Dictionary:
	var r := {"b": {"mal": 0.0, "falta": 0.0, "x": -7.88}, "e": {"mal": 0.0, "falta": 0.0, "x": 7.88}}
	for m in lista:
		var s: Dictionary = r[m["lado"]]
		s["falta"] = float(s["falta"]) + (clampf(1.0 - float(m["rend"]), 0.0, 1.0) if m["vivo"] else 1.0)
		if float(m["mal"]) > float(s["mal"]):
			s["mal"] = m["mal"]
			s["x"] = m["x"]
	return r


## Los exteriores, mas grandes de gondola, suenan algo mas graves.
static func tono_motor(x: float) -> float:
	return 0.9 if absf(x) > 9.0 else 1.0


# ------------------------------------------------------------
#  CUANDO SUENA CADA COSA
# ------------------------------------------------------------

## 0..1: cuanto del bataneo es aviso previo (antes de la perdida).
static func bataneo_previo(alfa_abs: float, alfa_perd: float) -> float:
	var margen := maxf(Ajustes.f("estructura_bataneo_margen", BATANEO_MARGEN), 0.1)
	var x := clampf((alfa_abs - (alfa_perd - margen)) / margen, 0.0, 1.0)
	# Entra deprisa: a mitad del margen ya va por tres cuartos.
	return x * (2.0 - x)


## Sin presion dinamica no hay bataneo: colgada de los propulsores, o
## bajando en vertical para posarse, el α no dice nada del ala.
static func factor_aire(v_aire: float) -> float:
	return clampf((v_aire - 10.0) / 30.0, 0.0, 1.0)


## 0..1: lo fuerte del bataneo. 0,7 justo al borde de la perdida, 1 dentro.
static func bataneo(alfa_abs: float, perdida: float, v_aire: float, alfa_perd: float) -> float:
	var n := bataneo_previo(alfa_abs, alfa_perd) * 0.7 + clampf(perdida, 0.0, 1.0) * 0.6
	return clampf(n, 0.0, 1.0) * factor_aire(v_aire)


## 0..1: la tension del casco con la G sostenida, el estres y la carga.
static func tension_casco(g_sost: float, estres: float, carga: float) -> float:
	var umbral := Ajustes.f("estructura_g_umbral", G_UMBRAL)
	var pleno := maxf(Ajustes.f("estructura_g_pleno", G_PLENO), umbral + 0.1)
	# La carga multiplica lo que pasa de 1 g: volar recto con la bodega llena
	# no cruje, tirar de ella si.
	var peso := 1.0 + clampf(carga, 0.0, 1.5) * Ajustes.f("estructura_peso_carga", PESO_CARGA)
	var g_ef := 1.0 + maxf(g_sost - 1.0, 0.0) * peso
	var x := clampf((g_ef - umbral) / (pleno - umbral), 0.0, 1.0)
	return clampf(x + clampf(estres, 0.0, 1.0) * ESTRES_PESO, 0.0, 1.0)


func paso(delta: float, l: Dictionary) -> void:
	_reloj += delta
	_silencio = maxf(0.0, _silencio - delta)
	var sin_nave := bool(l.get("sin_nave", false))
	var posada := bool(l.get("posada", false))
	var atm := bool(l.get("atmosfera", false))
	var t: Dictionary = l.get("t", {})
	var fuera := 0.0 if en_cabina else Ajustes.f("estructura_fuera_db", FUERA_DB)

	# --- Crujidos ---
	var n := 1.0
	if not t.is_empty():
		var gv := _num(t.get("gVer"))
		var gl := _num(t.get("gLat"))
		var ga := _num(t.get("gAde"))
		n = sqrt(gv * gv + gl * gl + 0.25 * ga * ga)
	if posada or sin_nave:
		n = 1.0
	g_sostenida = lerpf(g_sostenida, n, 1.0 - exp(-delta / maxf(G_SOSTENIDA_S, 0.05)))
	var carga := _num(l.get("carga"))
	var tens := 0.0 if (posada or sin_nave) else tension_casco(g_sostenida, _num(l.get("estres")), carga)
	if tens > 0.02 and tension <= 0.02:
		# La primera llega pronto: el casco se queja en cuanto se carga.
		_t_crujido = _rng.randf_range(0.15, 0.6)
	tension = tens
	_tension_max = maxf(_tension_max, tens)
	if tens > 0.02:
		_t_crujido -= delta
		if _t_crujido <= 0.0:
			_t_crujido = lerpf(5.0, 0.6, tens) * _rng.randf_range(0.6, 1.4)
			var gime := tens > 0.55 and _rng.randf() < 0.35
			var tono := _rng.randf_range(0.88, 1.12) / (1.0 + clampf(carga, 0.0, 1.5) * 0.08)
			_suena_variante("gemido" if gime else "crujido",
				Ajustes.f("estructura_crujidos_db", CRUJIDO_DB) + linear_to_db(lerpf(0.35, 1.0, tens)) + fuera, tono)
	elif _tension_max > 0.6 and tens < 0.15:
		# Al soltar una carga fuerte el casco se asienta.
		_tension_max = 0.0
		_suena_variante("gemido", Ajustes.f("estructura_crujidos_db", CRUJIDO_DB) - 6.0 + fuera, _rng.randf_range(0.85, 0.95))
	elif tens < 0.15:
		_tension_max = minf(_tension_max, 0.6)

	var puede := _iniciada and _silencio <= 0.0

	# --- Hielo en el casco ---
	if sin_nave or t.is_empty():
		_h_ant = -1.0
	else:
		var h := clampf(_num(t.get("hielo")), 0.0, 1.0)
		var dh := h - _h_ant if _h_ant >= 0.0 else 0.0
		# Un salto de golpe es un dato nuevo (nave nueva, el servidor que
		# corrige), no hielo que cuaje o se suelte.
		if absf(dh) > 0.12:
			dh = 0.0
		_h_ant = h
		hielo = h
		if delta > 0.0:
			ritmo_hielo = lerpf(ritmo_hielo, dh / delta, 1.0 - exp(-delta / 0.5))
		_t_placa -= delta
		if ritmo_hielo > HIELO_CUAJA_MIN:
			# Cuaja: chisporroteo cada poco hielo nuevo, mas fuerte cuanto mas grueso.
			_cuaja += maxf(dh, 0.0)
			if _cuaja >= _sig_cuaja:
				_cuaja = 0.0
				_sig_cuaja = _rng.randf_range(0.005, 0.012)
				if puede:
					var deprisa := lerpf(0.6, 1.0, clampf(ritmo_hielo / IFCS_GD.HIELO_ACUMULA, 0.0, 1.0))
					_suena_variante("hielo_cruje", Ajustes.f("estructura_hielo_db", HIELO_DB) + linear_to_db(lerpf(0.45, 1.0, h) * deprisa) + fuera,
						_rng.randf_range(0.9, 1.12))
		else:
			_cuaja = 0.0
		if h <= 0.0005 and dh >= 0.0:
			# Ya no queda: lo perdido antes no salta despues.
			_suelta = 0.0
		elif ritmo_hielo < -HIELO_SUELTA_MIN:
			# Se suelta a placas: una cada tanto hielo perdido, y a rafagas
			# (no mas de una cada 0,07-0,16 s) en la reentrada.
			_suelta += maxf(-dh, 0.0)
			if _suelta >= _sig_placa and _t_placa <= 0.0:
				var f := clampf(-ritmo_hielo / 0.15, 0.3, 1.0)
				_suelta = 0.0
				_sig_placa = _rng.randf_range(0.01, 0.025)
				_t_placa = _rng.randf_range(0.07, 0.16)
				if puede:
					_suena_variante("hielo_suelta", Ajustes.f("estructura_hielo_suelta_db", HIELO_SUELTA_DB) + linear_to_db(f) + fuera,
						_rng.randf_range(0.88, 1.15))
		else:
			_suelta = 0.0

	# --- Bataneo ---
	var obj_bat := 0.0
	if atm and not posada and not sin_nave and not t.is_empty():
		# Con el casco helado la perdida llega antes, y traquetea mas.
		var ap := alfa_perdida_hielo(_num(l.get("alfa_perdida"), ALFA_PERDIDA), hielo)
		obj_bat = bataneo(absf(_num(t.get("alfa"))), _num(t.get("perdida")), _num(t.get("vAire")), ap) * refuerzo_hielo(hielo)
	nivel_bataneo = lerpf(nivel_bataneo, obj_bat, 1.0 - exp(-6.0 * delta))
	_pon_bucle(_bat, "bataneo", nivel_bataneo,
		Ajustes.f("estructura_bataneo_db", BATANEO_DB) + fuera, 0.9 + 0.25 * nivel_bataneo)

	# --- Toma de suelo ---
	var vdesc := clampf(_num(l.get("v_desc")), 0.0, 20.0)
	_vdesc_max = maxf(vdesc, _vdesc_max - delta * 3.0)
	if not sin_nave:
		if posada and not _posada_ant and _iniciada and _silencio <= 0.0:
			var f := _vdesc_max / maxf(Ajustes.f("estructura_toma_dura", TOMA_DURA), 0.1)
			_suena_variante("toma", Ajustes.f("estructura_toma_db", TOMA_DB) + linear_to_db(lerpf(0.2, 1.0, minf(f, 1.0))),
				lerpf(1.05, 0.9, minf(f, 1.0)))
			if f > 1.0:
				# Un toque duro: el casco protesta.
				_suena_variante("gemido" if f > 1.5 else "crujido", Ajustes.f("estructura_crujidos_db", CRUJIDO_DB) + fuera,
					_rng.randf_range(0.85, 1.0))
		_posada_ant = posada

	# --- Tren ---
	var mov := bool(l.get("tren_moviendo", false)) and not sin_nave
	var tren_fuera := bool(l.get("tren_fuera", false))
	if mov and not _tren_mov:
		# El tren que se coloca al aparecer la nave no suena.
		_tren_suena = _iniciada and _silencio <= 0.0
		_tren_fuera = tren_fuera
		if _tren_suena:
			_suena_variante("desbloqueo", Ajustes.f("estructura_tren_db", TREN_DB) - 2.0, 1.15)
			_registra("tren_motor", 0.0)
	elif not mov and _tren_mov:
		if _tren_suena:
			_suena_variante("cierre", Ajustes.f("estructura_tren_db", TREN_DB) + 4.0, 1.0 if _tren_fuera else 1.1)
		_tren_suena = false
	_tren_mov = mov
	tren_giro = move_toward(tren_giro, 1.0 if _tren_suena else 0.0, delta / (0.35 if _tren_suena else 0.22))
	# Recogerlo cuesta mas (contra el aire y el peso): mas grave y mas fuerte.
	_pon_bucle(_tren, "tren", tren_giro, Ajustes.f("estructura_tren_db", TREN_DB) + (0.0 if _tren_fuera else 1.5),
		lerpf(0.7, 1.0, tren_giro) * (1.04 if _tren_fuera else 0.94))

	# --- Motores tocados ---
	var on := bool(l.get("motores_on", true)) and not sin_nave
	var lista: Array = l.get("motores", []) if on else []
	var lados := lados_motor(lista)
	var gas := 0.0 if posada else clampf(_num(t.get("empAde")), 0.0, 1.0)
	for m in lista:
		# Un motor que se para con la nave en marcha (no al apagarla: entonces
		# _vivos se vacia y al encender no hay "antes").
		if _vivos.get(m["id"]) == true and not m["vivo"] and _motores_on_ant and puede:
			_suena_lado(m["lado"], "motor_muere", Ajustes.f("estructura_tos_db", TOS_DB) + 2.0, tono_motor(m["x"]))
	_vivos.clear()
	for m in lista:
		_vivos[m["id"]] = m["vivo"]
	_motores_on_ant = on
	for lado in BUS_LADO:
		var s: Dictionary = lados[lado]
		var mal := float(s["mal"])
		var tono := tono_motor(float(s["x"]))
		nivel_motor[lado] = lerpf(nivel_motor[lado], mal * lerpf(0.35, 1.0, gas), 1.0 - exp(-4.0 * delta))
		_pon_bucle(_bucle_lado[lado], "motor_irregular", nivel_motor[lado], Ajustes.f("estructura_motor_db", MOTOR_DB),
			tono * lerpf(0.92, 1.12, gas))
		if on and mal >= 0.5 and puede:
			_t_tos[lado] -= delta
			if _t_tos[lado] <= 0.0:
				# Cuanto peor rinde y mas gas se le pide, mas a menudo tose.
				_t_tos[lado] = lerpf(4.5, 0.9, (mal - 0.5) / 0.5) / lerpf(0.6, 1.3, gas) * _rng.randf_range(0.6, 1.4)
				_suena_lado(lado, "tos", Ajustes.f("estructura_tos_db", TOS_DB) + linear_to_db(lerpf(0.5, 1.0, mal) * lerpf(0.6, 1.0, gas)),
					tono * _rng.randf_range(0.92, 1.08))
		else:
			# La primera tos llega pronto.
			_t_tos[lado] = _rng.randf_range(0.3, 1.2)

	# --- Colchon de aire (efecto suelo) ---
	var obj_col := 0.0
	if atm and not posada and not sin_nave and not t.is_empty():
		obj_col = clampf(_num(t.get("suelo")), 0.0, 1.0) * clampf((_num(t.get("vAire")) - 20.0) / 50.0, 0.0, 1.0)
	nivel_colchon = lerpf(nivel_colchon, obj_col, 1.0 - exp(-3.0 * delta))
	_pon_bucle(_colchon, "colchon", nivel_colchon, Ajustes.f("estructura_colchon_db", COLCHON_DB) + fuera, 0.9 + 0.2 * nivel_colchon)
	if not _en_colchon and nivel_colchon > 0.35:
		_en_colchon = true
		if puede:
			_suena_variante("colchon_entra", Ajustes.f("estructura_colchon_db", COLCHON_DB) + 6.0 + fuera, _rng.randf_range(0.92, 1.08))
	elif _en_colchon and nivel_colchon < 0.12:
		_en_colchon = false

	if not sin_nave:
		_iniciada = true


## «¡CRASH! Carga suelta» (NetworkManager.carga_golpe): golpe sordo en la
## bodega. Lo mismo que SeguimientoContrato cuenta como caja suelta: no el
## impacto del casco, ni el aterrizaje duro, ni una caja que se cae.
func al_golpe_carga(d: Dictionary) -> void:
	if d.has("explosion") or d.has("fuga") or d.has("frio"):
		return
	var v := -1.0
	for g in d.get("golpes", []):
		if g is Dictionary and not (bool(g.get("impacto", false)) or bool(g.get("aterrizaje", false)) or bool(g.get("caida", false))):
			v = maxf(v, _num(g.get("v")))
	if v < 0.0:
		return
	var f := clampf((v - 0.4) / 5.0, 0.25, 1.0)
	var fuera := 0.0 if en_cabina else Ajustes.f("estructura_fuera_db", FUERA_DB)
	_suena_variante("golpe_carga", Ajustes.f("estructura_golpe_carga_db", GOLPE_CARGA_DB) + linear_to_db(f) + fuera,
		_rng.randf_range(0.9, 1.08) * lerpf(1.08, 0.92, f))


# ------------------------------------------------------------
#  REPRODUCCION
# ------------------------------------------------------------

func _registra(que: String, db: float, lado := "") -> void:
	var d := {"que": que, "db": db, "t": _reloj}
	if lado != "":
		d["lado"] = lado
	disparos.append(d)
	if disparos.size() > 128:
		disparos.pop_front()


func _suena_variante(que: String, db: float, tono: float) -> void:
	_registra(que, db)
	# Una voz libre; si no hay, la mas antigua.
	var p: AudioStreamPlayer = null
	for i in VOCES:
		var c: AudioStreamPlayer = _voces[(_voz_sig + i) % VOCES]
		if not c.playing:
			p = c
			break
	if p == null:
		p = _voces[_voz_sig]
	_voz_sig = (_voz_sig + 1) % VOCES
	_suena_en(p, que, db, tono)


# Por las voces de un lado (b, e): sale por su bus, con su panoramica.
func _suena_lado(lado: String, que: String, db: float, tono: float) -> void:
	_registra(que, db, lado)
	var voces: Array = _voces_lado[lado]
	var p: AudioStreamPlayer = voces[0] if not voces[0].playing or voces[1].playing else voces[1]
	_suena_en(p, que, db, tono)


func _suena_en(p: AudioStreamPlayer, que: String, db: float, tono: float) -> void:
	var lista: Array = _sonidos.get(que, [])
	if lista.is_empty():
		return
	p.stream = lista[_rng.randi() % lista.size()]
	p.volume_db = db
	p.pitch_scale = clampf(tono, 0.5, 2.0)
	p.play()


func _pon_bucle(p: AudioStreamPlayer, que: String, nivel: float, db: float, tono: float) -> void:
	if p == null:
		return
	if nivel < 0.003:
		if p.playing:
			p.stop()
		return
	if p.stream == null:
		var lista: Array = _sonidos.get(que, [])
		if lista.is_empty():
			return
		p.stream = lista[0]
	p.volume_db = db + linear_to_db(nivel)
	p.pitch_scale = clampf(tono, 0.5, 2.0)
	if not p.playing:
		p.play(_rng.randf() * maxf(p.stream.get_length() - 0.05, 0.0))


static func _num(v, defecto := 0.0) -> float:
	return float(v) if v is float or v is int else defecto


# ------------------------------------------------------------
#  FABRICA DE SONIDOS
#
#  Sintesis modal: una chapa o una viga suenan a sus modos (frecuencias
#  propias, inarmonicas en el metal). Se excitan con impulsos -de friccion
#  (pegar y soltar) para el crujido, de golpe para la caja y la toma- y
#  cada modo es un resonador de dos polos que suena y se apaga solo.
# ------------------------------------------------------------

static func fabrica() -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = 20261020
	var s := {"crujido": [], "gemido": [], "golpe_carga": [], "toma": [], "desbloqueo": [], "cierre": [],
		"bataneo": [], "tren": []}
	for k in 5:
		s["crujido"].append(_wav(_crujido(rng), false))
	for k in 3:
		s["gemido"].append(_wav(_gemido(rng), false))
	for k in 3:
		s["golpe_carga"].append(_wav(_golpe_caja(rng), false))
	for k in 2:
		s["toma"].append(_wav(_toma(rng), false))
	var clac := _wav(_clac(rng), false)
	s["desbloqueo"].append(clac)
	s["cierre"].append(clac)
	s["bataneo"].append(_wav(_bataneo(rng), true))
	s["tren"].append(_wav(_motor_tren(rng), true))
	s["hielo_cruje"] = []
	for k in 4:
		s["hielo_cruje"].append(_wav(_hielo_cruje(rng), false))
	s["hielo_suelta"] = []
	for k in 4:
		s["hielo_suelta"].append(_wav(_hielo_suelta(rng), false))
	s["tos"] = []
	for k in 4:
		s["tos"].append(_wav(_tos(rng), false))
	s["motor_muere"] = [_wav(_motor_muere(rng), false)]
	s["motor_irregular"] = [_wav(_motor_irregular(rng), true)]
	s["colchon"] = [_wav(_colchon_aire(rng), true)]
	s["colchon_entra"] = [_wav(_colchon_entra(rng), false)]
	return s


static func _wav(x: PackedFloat32Array, bucle: bool) -> AudioStreamWAV:
	var datos := PackedByteArray()
	datos.resize(x.size() * 2)
	for i in x.size():
		datos.encode_s16(i * 2, int(clampf(x[i], -1.0, 1.0) * 32000.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = HZ
	w.stereo = false
	w.data = datos
	if bucle:
		w.loop_mode = AudioStreamWAV.LOOP_FORWARD
		w.loop_begin = 0
		w.loop_end = x.size()
	return w


static func _vacio(seg: float) -> PackedFloat32Array:
	var x := PackedFloat32Array()
	x.resize(int(seg * HZ))
	return x


# Un modo: resonador de dos polos a `f` Hz con `ancho` Hz de banda (mas
# estrecho = suena mas tiempo). Sale normalizado a pico 1.
static func _modo(x: PackedFloat32Array, f: float, ancho: float) -> PackedFloat32Array:
	var r := exp(-PI * ancho / HZ)
	var c := 2.0 * r * cos(TAU * f / HZ)
	var r2 := r * r
	var y := PackedFloat32Array()
	y.resize(x.size())
	var y1 := 0.0
	var y2 := 0.0
	for i in x.size():
		var v := x[i] + c * y1 - r2 * y2
		y[i] = v
		y2 = y1
		y1 = v
	return _normaliza(y, 1.0)


# Varios modos sobre la misma excitacion: [[f, ancho, peso], ...].
static func _modos(x: PackedFloat32Array, modos: Array) -> PackedFloat32Array:
	var y := PackedFloat32Array()
	y.resize(x.size())
	for m in modos:
		var r := _modo(x, float(m[0]), float(m[1]))
		var w := float(m[2])
		for i in y.size():
			y[i] += r[i] * w
	return y


static func _paso_bajo(x: PackedFloat32Array, fc: float) -> PackedFloat32Array:
	var a := 1.0 - exp(-TAU * fc / HZ)
	var y := PackedFloat32Array()
	y.resize(x.size())
	var v := 0.0
	for i in x.size():
		v += (x[i] - v) * a
		y[i] = v
	return y


static func _normaliza(x: PackedFloat32Array, pico: float) -> PackedFloat32Array:
	var m := 0.0
	for v in x:
		m = maxf(m, absf(v))
	if m > 1e-9:
		var k := pico / m
		for i in x.size():
			x[i] *= k
	return x


# Rampa de entrada y salida: cortar una onda a medias es un chasquido.
static func _fundido(x: PackedFloat32Array, entra: float, sale: float) -> PackedFloat32Array:
	var ne := maxi(int(entra * HZ), 1)
	var ns := maxi(int(sale * HZ), 1)
	var n := x.size()
	for i in mini(ne, n):
		x[i] *= float(i) / ne
	for i in mini(ns, n):
		x[n - 1 - i] *= float(i) / ns
	return x


# Bucle sin costura: los `cruce` segundos de mas del final se funden (a
# potencia constante) sobre el principio.
static func _bucle(x: PackedFloat32Array, cruce: float) -> PackedFloat32Array:
	var c := int(cruce * HZ)
	var largo := x.size() - c
	var y := x.slice(0, largo)
	for i in c:
		var a := float(i) / c
		y[i] = x[i] * sin(a * PI * 0.5) + x[largo + i] * cos(a * PI * 0.5)
	return y


# Tren de impulsos de pegar y soltar (friccion de chapa contra chapa), con
# el ritmo yendo de `ini` a `fin` impulsos por segundo, un vaiven al azar y
# la envolvente `sobre(u)` (u de 0 a 1 en `seg`).
static func _friccion(rng: RandomNumberGenerator, seg: float, cola: float, ini: float, fin: float,
		ataque: float, caida: float) -> PackedFloat32Array:
	var x := _vacio(seg + cola)
	var n := int(seg * HZ)
	var fase := 0.0
	var deriva := 0.0
	var oleaje := rng.randf() * TAU
	for i in n:
		var u := float(i) / n
		if i % 256 == 0:
			deriva = clampf(deriva + rng.randf_range(-0.08, 0.08), -0.3, 0.3)
		var ritmo := lerpf(ini, fin, u * u * (3.0 - 2.0 * u)) * (1.0 + deriva)
		fase += ritmo / HZ
		if fase >= 1.0:
			fase -= 1.0 + rng.randf_range(0.0, 0.25)
			var sobre := clampf(u / ataque, 0.0, 1.0) * clampf((1.0 - u) / caida, 0.0, 1.0)
			sobre *= 0.75 + 0.25 * sin(u * 9.0 + oleaje)
			x[i] = rng.randf_range(0.55, 1.0) * sobre
	return x


static func _crujido(rng: RandomNumberGenerator) -> PackedFloat32Array:
	var seg := rng.randf_range(0.45, 1.05)
	var sube := rng.randf() < 0.6
	var a := rng.randf_range(25.0, 55.0)
	var b := rng.randf_range(70.0, 140.0)
	var x := _friccion(rng, seg, 0.35, a if sube else b, b if sube else a, 0.25, 0.3)
	var f0 := rng.randf_range(150.0, 330.0)
	var y := _modos(x, [[f0, 10.0, 1.0], [f0 * 2.31, 14.0, 0.55], [f0 * 3.87, 20.0, 0.35], [f0 * 5.6, 28.0, 0.2]])
	y = _paso_bajo(y, 2600.0)
	return _fundido(_normaliza(y, 0.9), 0.003, 0.05)


static func _gemido(rng: RandomNumberGenerator) -> PackedFloat32Array:
	var seg := rng.randf_range(1.4, 2.2)
	var r := rng.randf_range(70.0, 105.0)
	var x := _friccion(rng, seg, 0.6, r, r * rng.randf_range(0.72, 0.85), 0.35, 0.35)
	var f0 := rng.randf_range(58.0, 88.0)
	var y := _modos(x, [[f0, 4.0, 1.0], [f0 * 1.93, 6.0, 0.8], [f0 * 3.1, 8.0, 0.55], [f0 * 4.4, 12.0, 0.35],
		[f0 * 6.2, 18.0, 0.2]])
	y = _paso_bajo(y, 1200.0)
	return _fundido(_normaliza(y, 0.9), 0.01, 0.15)


# Golpe sordo: una sinusoide grave que cae de tono (la masa contra el
# suelo) y una rafaga corta de ruido que excita los modos de la chapa.
static func _golpe(x: PackedFloat32Array, en: int, amp: float, f_fin: float, f_ini: float, caida: float,
		rng: RandomNumberGenerator) -> void:
	var fase := 0.0
	for i in range(en, x.size()):
		var t := float(i - en) / HZ
		if t > caida * 7.0:
			break
		var f := f_fin + (f_ini - f_fin) * exp(-t / 0.03)
		fase += f / HZ
		var env := (1.0 - exp(-t / 0.002)) * exp(-t / caida)
		x[i] += sin(TAU * fase) * env * amp
	for i in range(en, mini(en + int(0.006 * HZ), x.size())):
		x[i] += rng.randf_range(-1.0, 1.0) * amp * 0.5


static func _golpe_caja(rng: RandomNumberGenerator) -> PackedFloat32Array:
	var x := _vacio(0.85)
	_golpe(x, 0, 1.0, 48.0, rng.randf_range(85.0, 105.0), 0.09, rng)
	# El rebote de la caja, mas flojo.
	var rebote := int(rng.randf_range(0.11, 0.17) * HZ)
	_golpe(x, rebote, 0.3, 52.0, 90.0, 0.06, rng)
	var ex := _vacio(0.85)
	for i in int(0.006 * HZ):
		ex[i] = rng.randf_range(-1.0, 1.0)
		ex[rebote + i] = rng.randf_range(-0.3, 0.3)
	var k := rng.randf_range(0.9, 1.1)
	var chapa := _modos(ex, [[120.0 * k, 12.0, 1.0], [235.0 * k, 18.0, 0.7], [405.0 * k, 25.0, 0.45], [690.0 * k, 40.0, 0.25]])
	for i in x.size():
		x[i] += chapa[i] * 0.6
	x = _paso_bajo(x, 1800.0)
	return _fundido(_normaliza(x, 0.95), 0.002, 0.08)


# La toma: el golpe grave de la nave entera sobre los amortiguadores, el
# resoplido del amortiguador y el casco que resuena.
static func _toma(rng: RandomNumberGenerator) -> PackedFloat32Array:
	var x := _vacio(1.1)
	_golpe(x, 0, 1.0, 32.0, 60.0, 0.16, rng)
	_golpe(x, int(0.004 * HZ), 0.45, 64.0, 80.0, 0.1, rng)
	var amort := _vacio(1.1)
	for i in int(0.25 * HZ):
		amort[i] = rng.randf_range(-1.0, 1.0) * exp(-float(i) / HZ / 0.06)
	amort = _normaliza(_paso_bajo(_paso_bajo(amort, 350.0), 350.0), 0.5)
	var ex := _vacio(1.1)
	ex[0] = 1.0
	# Las patas, que tocan casi a la vez.
	for k in 3:
		ex[int(rng.randf_range(0.015, 0.06) * HZ)] = rng.randf_range(0.3, 0.6)
	var casco := _modos(ex, [[150.0, 5.0, 1.0], [320.0, 7.0, 0.7], [590.0, 9.0, 0.5], [940.0, 14.0, 0.3]])
	var patas := _modos(ex, [[700.0, 60.0, 1.0], [1450.0, 90.0, 0.6]])
	for i in x.size():
		x[i] += amort[i] + casco[i] * 0.35 + patas[i] * 0.15
	x = _paso_bajo(x, 2200.0)
	return _fundido(_normaliza(x, 0.95), 0.002, 0.1)


# El cerrojo del tren: metalico y seco.
static func _clac(rng: RandomNumberGenerator) -> PackedFloat32Array:
	var x := _vacio(0.45)
	var ex := _vacio(0.45)
	for i in int(0.003 * HZ):
		ex[i] = rng.randf_range(-1.0, 1.0)
	var m := _modos(ex, [[190.0, 20.0, 1.0], [540.0, 35.0, 0.6], [1270.0, 50.0, 0.4], [2350.0, 70.0, 0.25]])
	_golpe(x, 0, 0.7, 70.0, 95.0, 0.05, rng)
	for i in x.size():
		x[i] += m[i]
	return _fundido(_normaliza(x, 0.9), 0.001, 0.05)


# El motor del tren: un actuador electrico (zumbido con sus armonicos y el
# engranaje) y el siseo del hidraulico. Bucle de 1 s.
static func _motor_tren(rng: RandomNumberGenerator) -> PackedFloat32Array:
	var largo := 1.0
	var cruce := 0.2
	var x := _vacio(largo + cruce)
	var f := 118.0
	var fase := 0.0
	for i in x.size():
		var t := float(i) / HZ
		fase += f * (1.0 + 0.015 * sin(TAU * 7.0 * t)) / HZ
		var p := TAU * fase
		var v := 0.0
		for k in range(1, 11):
			v += sin(p * k) / k * (1.3 if k % 2 == 1 else 0.7)
		v += sin(p * 7.0) * 0.12 * (1.0 + sin(p))
		x[i] = v
	x = _normaliza(_paso_bajo(x, 1500.0), 1.0)
	var ruido := _vacio(largo + cruce)
	for i in ruido.size():
		ruido[i] = rng.randf_range(-1.0, 1.0)
	ruido = _modo(ruido, 1400.0, 900.0)
	for i in x.size():
		x[i] += ruido[i] * 0.25
	return _normaliza(_bucle(x, cruce), 0.7)


# El bataneo: el aire despegado golpea el fuselaje a rafagas de 5 a 10 por
# segundo (retumbo grave) y cada golpe hace traquetear los paneles. Bucle de 2 s.
static func _bataneo(rng: RandomNumberGenerator) -> PackedFloat32Array:
	var largo := 2.0
	var cruce := 0.3
	var n := int((largo + cruce) * HZ)
	# Los golpes de aire: bultos de 60 a 120 ms, a saltos.
	var sobre := PackedFloat32Array()
	sobre.resize(n)
	var t := 0.0
	while t < largo + cruce:
		var d := rng.randf_range(0.06, 0.12)
		var a := rng.randf_range(0.4, 1.0)
		var i0 := int(t * HZ)
		var nd := int(d * HZ)
		for i in nd:
			if i0 + i < n:
				sobre[i0 + i] += a * 0.5 * (1.0 - cos(TAU * float(i) / nd))
		t += rng.randf_range(0.08, 0.2)
	var ruido := _vacio(largo + cruce)
	for i in n:
		ruido[i] = rng.randf_range(-1.0, 1.0)
	var retumbo := _normaliza(_paso_bajo(_paso_bajo(ruido, 120.0), 120.0), 1.0)
	var ex := _vacio(largo + cruce)
	for i in n:
		if rng.randf() < 18.0 / HZ * (0.3 + sobre[i]):
			ex[i] = rng.randf_range(-1.0, 1.0)
	var paneles := _modos(ex, [[420.0, 45.0, 1.0], [690.0, 55.0, 0.7], [1130.0, 70.0, 0.45], [1720.0, 85.0, 0.25]])
	paneles = _normaliza(paneles, 1.0)
	var x := _vacio(largo + cruce)
	for i in n:
		x[i] = retumbo[i] * (0.25 + sobre[i]) + paneles[i] * 0.45
	return _normaliza(_bucle(x, cruce), 0.85)


# Hielo que cuaja: un chisporroteo de grietas diminutas (impulsos sueltos
# sobre modos agudos y anchos, de cristal) y alguno mas grave.
static func _hielo_cruje(rng: RandomNumberGenerator) -> PackedFloat32Array:
	var seg := rng.randf_range(0.45, 0.9)
	var ex := _vacio(seg + 0.15)
	for k in rng.randi_range(9, 22):
		var u := rng.randf()
		ex[int(u * seg * HZ)] += rng.randf_range(-1.0, 1.0) * (0.5 + 0.5 * sin(PI * u))
	var f0 := rng.randf_range(2300.0, 3300.0)
	var y := _modos(ex, [[f0, 260.0, 1.0], [f0 * 1.63, 340.0, 0.6], [f0 * 2.4, 420.0, 0.35], [f0 * 0.42, 150.0, 0.45]])
	return _fundido(_normaliza(y, 0.8), 0.003, 0.04)


# Una placa de hielo que salta: el chasquido seco de la grieta y los
# golpecitos de los trozos contra el casco.
static func _hielo_suelta(rng: RandomNumberGenerator) -> PackedFloat32Array:
	var x := _vacio(0.75)
	var ex := _vacio(0.75)
	for i in int(0.0015 * HZ):
		ex[i] = rng.randf_range(-1.0, 1.0)
	var k := rng.randf_range(0.88, 1.12)
	var chasquido := _modos(ex, [[1500.0 * k, 90.0, 1.0], [2650.0 * k, 130.0, 0.7], [4200.0 * k, 200.0, 0.45], [6100.0 * k, 300.0, 0.25]])
	var trozos := _vacio(0.75)
	var t := rng.randf_range(0.05, 0.1)
	for j in rng.randi_range(2, 4):
		trozos[int(t * HZ)] = rng.randf_range(0.25, 0.6)
		t += rng.randf_range(0.04, 0.12)
	var k2 := rng.randf_range(0.9, 1.1)
	var casco := _modos(trozos, [[430.0 * k2, 35.0, 1.0], [910.0 * k2, 50.0, 0.6], [1750.0 * k2, 80.0, 0.35]])
	_golpe(x, 0, 0.25, 180.0, 260.0, 0.02, rng)
	for i in x.size():
		x[i] += chasquido[i] + casco[i] * 0.5
	return _fundido(_normaliza(_paso_bajo(x, 7000.0), 0.9), 0.001, 0.05)


# Un motor que tose: dos a cuatro petardazos graves (la combustion que
# falla y revienta), con su soplo de ruido, a trompicones.
static func _tos(rng: RandomNumberGenerator) -> PackedFloat32Array:
	var largo := rng.randf_range(0.8, 1.2)
	var x := _vacio(largo)
	var ruido := _vacio(largo)
	var t := 0.0
	for b in rng.randi_range(2, 4):
		var amp := rng.randf_range(0.6, 1.0) * (1.0 if b == 0 else 0.8)
		var i0 := int(t * HZ)
		_golpe(x, i0, amp, rng.randf_range(34.0, 44.0), rng.randf_range(70.0, 95.0), rng.randf_range(0.04, 0.07), rng)
		var dur := rng.randf_range(0.06, 0.14)
		for i in int(dur * HZ):
			if i0 + i < ruido.size():
				ruido[i0 + i] += rng.randf_range(-1.0, 1.0) * exp(-float(i) / HZ / (dur * 0.35)) * amp
		t += dur + rng.randf_range(0.07, 0.2)
		if t > largo - 0.3:
			break
	ruido = _normaliza(_paso_bajo(_paso_bajo(ruido, 500.0), 500.0), 0.6)
	for i in x.size():
		x[i] += ruido[i]
	return _fundido(_normaliza(_paso_bajo(x, 1800.0), 0.9), 0.002, 0.08)


# Un motor que se para en marcha: su ultima tos y la turbina que cae de
# tono hasta callarse.
static func _motor_muere(rng: RandomNumberGenerator) -> PackedFloat32Array:
	var x := _vacio(2.8)
	_golpe(x, 0, 0.9, 38.0, 85.0, 0.06, rng)
	_golpe(x, int(0.17 * HZ), 0.6, 36.0, 80.0, 0.05, rng)
	var fase := 0.0
	for i in x.size():
		var t := float(i) / HZ
		fase += (70.0 + 300.0 * exp(-t / 0.8)) / HZ
		var p := TAU * fase
		var env := clampf(t / 0.05, 0.0, 1.0) * exp(-t / 1.0) * 0.55
		x[i] += (sin(p) + 0.45 * sin(2.0 * p) + 0.25 * sin(3.0 * p) + 0.12 * sin(5.0 * p)) * env
	return _fundido(_normaliza(_paso_bajo(x, 2400.0), 0.9), 0.002, 0.3)


# Un motor tocado: las explosiones de la combustion (~24 por segundo) con
# fallos sueltos, algun petardazo y dos o tres huecos en que falla de
# seguido. Bucle de 2,4 s.
static func _motor_irregular(rng: RandomNumberGenerator) -> PackedFloat32Array:
	var largo := 2.4
	var cruce := 0.3
	var n := int((largo + cruce) * HZ)
	var ex := _vacio(largo + cruce)
	var chorro := _vacio(largo + cruce)
	var huecos: Array = []
	for k in 3:
		var a := rng.randf_range(0.0, largo + cruce - 0.2)
		huecos.append([a, a + rng.randf_range(0.08, 0.2)])
	var t := 0.0
	while t < largo + cruce:
		var hueco := false
		for h in huecos:
			if t >= float(h[0]) and t < float(h[1]):
				hueco = true
		var r := rng.randf()
		if not hueco and r > 0.16:
			var amp := rng.randf_range(0.5, 1.0) * (1.8 if r > 0.93 else 1.0)
			var i0 := mini(int(t * HZ), n - 1)
			ex[i0] = amp
			for i in int(0.03 * HZ):
				if i0 + i < n:
					chorro[i0 + i] += rng.randf_range(-1.0, 1.0) * amp * exp(-float(i) / HZ / 0.008)
		t += (1.0 / 24.0) * rng.randf_range(0.8, 1.25)
	var y := _modos(ex, [[52.0, 7.0, 1.0], [104.0, 10.0, 0.6], [163.0, 16.0, 0.4], [260.0, 28.0, 0.25]])
	chorro = _normaliza(_paso_bajo(chorro, 700.0), 1.0)
	for i in n:
		y[i] = y[i] + chorro[i] * 0.5
	return _normaliza(_bucle(_normaliza(y, 1.0), cruce), 0.75)


# El colchon de aire bajo la panza: un retumbo grave que va y viene y las
# chapas de abajo zumbando con la presion. Bucle de 3 s.
static func _colchon_aire(rng: RandomNumberGenerator) -> PackedFloat32Array:
	var largo := 3.0
	var cruce := 0.4
	var n := int((largo + cruce) * HZ)
	var ruido := _vacio(largo + cruce)
	for i in n:
		ruido[i] = rng.randf_range(-1.0, 1.0)
	var grave := _normaliza(_paso_bajo(_paso_bajo(_paso_bajo(ruido, 150.0), 150.0), 150.0), 1.0)
	var ex := _vacio(largo + cruce)
	var fase := rng.randf() * TAU
	for i in n:
		var ola := 0.6 + 0.4 * sin(TAU * 0.7 * float(i) / HZ + fase)
		if rng.randf() < 40.0 / HZ * ola:
			ex[i] = rng.randf_range(-1.0, 1.0)
		grave[i] *= 0.55 + 0.45 * ola
	var panza := _modos(ex, [[88.0, 6.0, 1.0], [176.0, 9.0, 0.45], [265.0, 14.0, 0.25]])
	var x := _vacio(largo + cruce)
	for i in n:
		x[i] = grave[i] + panza[i] * 0.35
	return _normaliza(_bucle(x, cruce), 0.8)


# Al entrar en el colchon: un golpe de aire sordo contra la panza.
static func _colchon_entra(rng: RandomNumberGenerator) -> PackedFloat32Array:
	var x := _vacio(1.0)
	_golpe(x, 0, 0.8, 30.0, 52.0, 0.22, rng)
	var soplo := _vacio(1.0)
	for i in int(0.6 * HZ):
		var t := float(i) / HZ
		soplo[i] = rng.randf_range(-1.0, 1.0) * (1.0 - exp(-t / 0.03)) * exp(-t / 0.18)
	soplo = _normaliza(_paso_bajo(_paso_bajo(soplo, 320.0), 320.0), 0.6)
	for i in x.size():
		x[i] += soplo[i]
	return _fundido(_normaliza(_paso_bajo(x, 1200.0), 0.9), 0.003, 0.15)
