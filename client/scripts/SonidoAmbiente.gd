extends Node3D

# ============================================================
#  SONIDO DE SUPERFICIE
#
#  Lo que se oye en un planeta: el ambiente de la comarca (de dia y de
#  noche), el viento, sonidos sueltos alrededor, los pasos del piloto
#  segun el suelo y el golpe del tren al posarse.
#
#  Todo sale de datos que ya existen, sin un mensaje nuevo de red:
#  los pesos del bioma y la noche los calcula AmbientePlaneta (la misma
#  cuenta que pinta el suelo y la niebla), la altura y la velocidad las
#  tiene la nave, y los pasos se detectan mirando al piloto a pie (grupo
#  "piloto_a_pie", lo ponen PilotoAPie y PilotFPSController).
#
#  Los archivos se buscan por NOMBRE en CARPETA (lista completa en el
#  chat de la sesion que lo monto, y abajo en LECHOS / PUNTUALES /
#  SUELOS). Un archivo que no exista simplemente no suena, y cada
#  REESCANEO segundos se vuelve a mirar la carpeta: los sonidos que se
#  van dejando empiezan a sonar sin reiniciar el juego. Se aceptan sin
#  importar por el editor (AudioStreamOggVorbis.load_from_file).
#
#  Se cuelga de la nave del jugador local, igual que AmbientePlaneta.
#
#  En VUELO el viento de fondo y el mar ya los pone ShipAudio
#  (ambiente_atmosfera_bucle, ambiente_oceano_bucle): aqui el viento suave
#  solo suena a pie, el fuerte solo se suma a mucha velocidad, y la costa
#  baja dentro de la nave.
# ============================================================

signal pisada(pos: Vector3, arriba: Vector3, suelo: String, adelante: Vector3)

const BX := preload("res://scripts/BiomasExtra.gd")
const Ambiente = preload("res://scripts/AmbientePlaneta.gd")
const PatchTerrain = preload("res://scripts/PlanetTerrain.gd")
const Bosques = preload("res://scripts/Bosques.gd")

const CARPETA := "res://assets/sonido/biomas/"
const BUS := "Entorno"
const REESCANEO := 12.0

# Bioma de AmbientePlaneta -> lecho de sonido. Cada lecho tiene version de
# dia y de noche; si falta una se usa la otra.
const LECHOS := {
	"sabana": ["amb_sabana_dia", "amb_sabana_noche"],
	"pantano": ["amb_pantano_dia", "amb_pantano_noche"],
	"pradera": ["amb_pradera_dia", "amb_pradera_noche"],
	"setas": ["amb_setas_dia", "amb_setas_noche"],
	"aurora": ["amb_aurora_dia", "amb_aurora_noche"],
	"verde": ["amb_bosque_dia", "amb_bosque_noche"],
	"desierto": ["amb_desierto_dia", "amb_desierto_noche"],
	"roca": ["amb_montana", "amb_montana"],
	"nieve": ["amb_montana", "amb_montana"],
	"agua": ["amb_costa", "amb_costa"],
}

# Sonidos sueltos por bioma: [nombre, solo de dia, solo de noche].
const PUNTUALES := {
	"sabana": [["ave_sabana", true, false], ["rafaga", false, false]],
	"pantano": [["rana", false, false], ["chapoteo", false, false], ["burbuja", false, false]],
	"pradera": [["pajaro_canto", true, false], ["abeja_pasa", true, false]],
	"setas": [["esporas_puf", false, false], ["seta_cruje", false, false]],
	"aurora": [["hielo_cruje", false, false], ["rafaga", false, false]],
	"nieve": [["hielo_cruje", false, false], ["rafaga", false, false]],
	"verde": [["pajaro_canto", true, false]],
	"desierto": [["rafaga", false, false]],
	"roca": [["rafaga", false, false]],
}

# Suelos para los pasos. "metal" (cubiertas de ciudad, interior de la
# nave) es opcional: si no hay paso_metal, ahi no suena nada.
const SUELOS := ["hierba", "hierba_seca", "barro", "agua", "nieve", "musgo", "roca", "arena", "metal"]
const SUELOS_HIERBA := ["hierba", "hierba_seca", "musgo"]

# Volumen maximo de cada capa, en dB.
const DB_LECHO := -8.0
const DB_VIENTO := -10.0
const DB_PUNTUAL := -6.0
const DB_PASO := -20.0

var _nave: Node = null

var _streams: Dictionary = {}      # nombre -> AudioStream (o null si no esta)
var _variantes: Dictionary = {}    # base -> Array[AudioStream]
var _t_escaneo: float = 0.0

var _lechos: Dictionary = {}       # nombre de archivo -> AudioStreamPlayer
var _vol_lecho: Dictionary = {}    # nombre de archivo -> volumen lineal suavizado
var _viento: Dictionary = {}       # "viento_suave" | "viento_fuerte" | "ventisca" -> player
var _roce: AudioStreamPlayer = null
var _vol_roce: float = 0.0

var _pool3d: Array[AudioStreamPlayer3D] = []
var _pool_i: int = 0
var _t_puntual: float = 4.0

# Pasos
var _piloto: CharacterBody3D = null
var _ultima_pos: Vector3 = Vector3.ZERO
var _acumulado: float = 0.0
var _en_suelo: bool = true
var _vel_vertical: float = 0.0
var _suelo: String = ""
var _t_suelo: float = 0.0
var _izquierdo: bool = false

var _estaba_posada: bool = false


func _ready() -> void:
	top_level = true
	_crea_bus()
	for i in range(6):
		var p := AudioStreamPlayer3D.new()
		p.bus = BUS
		p.unit_size = 14.0
		p.max_distance = 160.0
		add_child(p)
		_pool3d.append(p)
	_roce = AudioStreamPlayer.new()
	_roce.bus = BUS
	add_child(_roce)
	_escanea()


func configura(nave: Node) -> void:
	_nave = nave
	_estaba_posada = bool(nave.get("is_landed"))


func _crea_bus() -> void:
	if AudioServer.get_bus_index(BUS) != -1:
		return
	var idx := AudioServer.bus_count
	AudioServer.add_bus(idx)
	AudioServer.set_bus_name(idx, BUS)
	AudioServer.set_bus_send(idx, "Master")


# ------------------------------------------------------------
#  Archivos
# ------------------------------------------------------------

# Un sonido por nombre (sin extension), o null. Importado por el editor
# si lo esta; si no, leido del disco tal cual.
func _carga(nombre: String, en_bucle: bool) -> AudioStream:
	var ruta := CARPETA + nombre + ".ogg"
	var s: AudioStream = null
	if ResourceLoader.exists(ruta):
		s = load(ruta) as AudioStream
	else:
		var abs_ruta := ProjectSettings.globalize_path(ruta)
		if FileAccess.file_exists(abs_ruta):
			s = AudioStreamOggVorbis.load_from_file(abs_ruta)
	if s is AudioStreamOggVorbis:
		(s as AudioStreamOggVorbis).loop = en_bucle
	return s


func _escanea() -> void:
	var bucles: Array = ["viento_suave", "viento_fuerte", "ventisca", "roce_hierba", "latido", "respiracion_g"]
	for par in LECHOS.values():
		for n in par:
			if not bucles.has(n):
				bucles.append(n)
	for n in bucles:
		if _streams.get(n) == null:
			_streams[n] = _carga(n, true)
	# Sonidos con variantes: nombre_1, nombre_2... (o el nombre a secas).
	var bases: Array = []
	for lista in PUNTUALES.values():
		for e in lista:
			if not bases.has(e[0]):
				bases.append(e[0])
	for s in SUELOS:
		bases.append("paso_" + s)
		bases.append("caida_" + s)
		bases.append("posado_" + s)
	for b in bases:
		var lista: Array = []
		var sola := _carga(b, false)
		if sola:
			lista.append(sola)
		for i in range(1, 13):
			var v := _carga("%s_%d" % [b, i], false)
			if v:
				lista.append(v)
		_variantes[b] = lista


func _una(base: String) -> AudioStream:
	var lista: Array = _variantes.get(base, [])
	if lista.is_empty():
		return null
	return lista[randi() % lista.size()]


# ------------------------------------------------------------
#  Bucle
# ------------------------------------------------------------

func _process(delta: float) -> void:
	_t_escaneo -= delta
	if _t_escaneo <= 0.0:
		_t_escaneo = REESCANEO
		_escanea()
	var cam := get_viewport().get_camera_3d()
	if _nave == null or not is_instance_valid(_nave) or cam == null:
		return
	global_position = cam.global_position

	var amb = _nave.get("ambiente")
	var en_aire: bool = bool(_nave.get("is_in_atmosphere"))
	var cubierto: float = _nave._a_cubierto() if _nave.has_method("_a_cubierto") else 0.0
	var en_cabina: bool = bool(_nave.get("_en_cabina"))
	# Las comarcas nuevas suenan como la que heredan (BiomasExtra.pliega).
	var pesos: Dictionary = BX.pliega(amb.pesos()) if amb else {}
	var noche: float = amb.noche() if amb and amb.has_method("noche") else 0.0
	# El ambiente de la comarca se oye cerca del suelo (el mismo techo que su
	# niebla); dentro de la cabina, amortiguado; bajo cubierta, casi nada.
	var presencia: float = (amb.fuerza() if amb else 0.0) if en_aire else 0.0
	var aislado := (0.30 if en_cabina else 1.0) * (1.0 - cubierto * 0.85)

	var a_pie := _piloto != null
	if not a_pie:
		pesos = pesos.duplicate()
		pesos["agua"] = float(pesos.get("agua", 0.0)) * 0.3
	_actualiza_lechos(pesos, noche, presencia * aislado, delta)
	_actualiza_viento(pesos, en_aire, aislado, delta)
	if en_aire and presencia > 0.3 and cubierto < 0.5:
		_actualiza_puntuales(pesos, noche, cam, delta)
	_actualiza_pasos(delta)
	_actualiza_posado()
	_actualiza_cuerpo(delta)


func _actualiza_lechos(pesos: Dictionary, noche: float, ganancia: float, delta: float) -> void:
	var objetivo := {}
	for bioma in LECHOS:
		var w := float(pesos.get(bioma, 0.0)) * ganancia
		if w <= 0.0:
			continue
		var par: Array = LECHOS[bioma]
		var dia_s = _streams.get(par[0])
		var noche_s = _streams.get(par[1])
		var n_dia: String = par[0] if dia_s else par[1]
		var n_noche: String = par[1] if noche_s else par[0]
		objetivo[n_dia] = float(objetivo.get(n_dia, 0.0)) + w * (1.0 - noche)
		objetivo[n_noche] = float(objetivo.get(n_noche, 0.0)) + w * noche
	var k := clampf(delta / 1.5, 0.0, 1.0)
	var nombres: Array = _vol_lecho.keys()
	for n in objetivo:
		if not nombres.has(n):
			nombres.append(n)
	for n in nombres:
		var v := lerpf(float(_vol_lecho.get(n, 0.0)), clampf(float(objetivo.get(n, 0.0)), 0.0, 1.0), k)
		_vol_lecho[n] = v
		_pon_bucle(_lechos, n, v, Ajustes.f("ambiente_lecho_db", DB_LECHO))


# Un bucle no posicional: se crea al hacer falta, suena mientras tenga
# volumen y se pausa (sin perder su punto) cuando no.
func _pon_bucle(tabla: Dictionary, nombre: String, vol: float, db_max: float, tono: float = 1.0) -> void:
	var s = _streams.get(nombre)
	if s == null:
		return
	var p: AudioStreamPlayer = tabla.get(nombre)
	if p == null:
		if vol < 0.003:
			return
		p = AudioStreamPlayer.new()
		p.bus = BUS
		p.stream = s
		add_child(p)
		tabla[nombre] = p
		# Cada bucle arranca en un punto al azar: dos lechos iguales en dos
		# partidas no suenan sincronizados.
		p.play(randf() * maxf(s.get_length() - 1.0, 0.0))
	if p.stream != s:
		p.stream = s
		p.play()
	p.volume_db = db_max + linear_to_db(maxf(vol, 0.0001))
	p.pitch_scale = tono
	p.stream_paused = vol < 0.003


# El cuerpo del piloto bajo fuerza G: el latido sube con el estres y la
# respiracion forzada (la maniobra anti-G) suena mientras se aguanta. Los
# archivos son opcionales: latido.ogg y respiracion_g.ogg.
var _cuerpo: Dictionary = {}
var _vol_latido := 0.0
var _vol_resp := 0.0

func _actualiza_cuerpo(delta: float) -> void:
	var i = _nave.get("ifcs_estado")
	var estres := 0.0
	var g_ver := 0.0
	if i is Dictionary:
		estres = float((i as Dictionary).get("estres", 0.0))
		g_ver = float((i as Dictionary).get("gVer", 0.0))
	_vol_latido = move_toward(_vol_latido, clampf((estres - 0.1) / 0.6, 0.0, 1.0), delta * 0.8)
	_vol_resp = move_toward(_vol_resp, 1.0 if g_ver > 4.0 or estres > 0.35 else 0.0, delta * 2.0)
	# El latido se acelera con el estres.
	_pon_bucle(_cuerpo, "latido", _vol_latido, -4.0, 0.9 + estres * 0.6)
	_pon_bucle(_cuerpo, "respiracion_g", _vol_resp, -6.0)


func _actualiza_viento(pesos: Dictionary, en_aire: bool, aislado: float, _delta: float) -> void:
	var vel: float = float(_nave.get("current_speed"))
	var alt: float = float(_nave.get("altitude"))
	var aire := 1.0 if en_aire else 0.0
	var a_pie := _piloto != null
	var suave := aire * (1.0 if a_pie else 0.0) * aislado * 0.6
	var fuerte := aire * clampf((vel - 80.0) / 200.0, 0.0, 1.0) * aislado
	# Dentro de una nube suena el viento aunque se vaya despacio.
	fuerte = maxf(fuerte, aire * float(_nave.get("en_nube") if _nave.get("en_nube") != null else 0.0) * 0.7)
	var frio := float(pesos.get("nieve", 0.0)) + float(pesos.get("aurora", 0.0))
	var amb_c = _nave.get("ambiente")
	if amb_c and amb_c.has_method("ventisca"):
		# Episodios de clima: la ventisca suena fuerte y la tormenta de polvo
		# trae el viento fuerte aunque se este a pie.
		frio += amb_c.ventisca() * 1.5
		fuerte = maxf(fuerte, aire * amb_c.tormenta() * aislado)
	var ventisca := aire * clampf(frio, 0.0, 1.0) * clampf((1400.0 - alt) / 1000.0, 0.0, 1.0) * aislado
	_pon_bucle(_viento, "viento_suave", suave, Ajustes.f("ambiente_viento_db", DB_VIENTO))
	_pon_bucle(_viento, "viento_fuerte", fuerte, Ajustes.f("ambiente_viento_db", DB_VIENTO) + 2.0, 0.9 + clampf(vel / 600.0, 0.0, 0.4))
	_pon_bucle(_viento, "ventisca", ventisca, Ajustes.f("ambiente_viento_db", DB_VIENTO))


func _actualiza_puntuales(pesos: Dictionary, noche: float, cam: Camera3D, delta: float) -> void:
	if float(_nave.get("altitude")) > 150.0 and _piloto == null:
		return
	_t_puntual -= delta
	if _t_puntual > 0.0:
		return
	_t_puntual = randf_range(3.0, 9.0)
	# Bioma por ruleta de pesos.
	var total := 0.0
	for b in PUNTUALES:
		total += float(pesos.get(b, 0.0))
	if total < 0.05:
		return
	var tirada := randf() * total
	var bioma := ""
	for b in PUNTUALES:
		tirada -= float(pesos.get(b, 0.0))
		if tirada <= 0.0:
			bioma = b
			break
	if bioma == "":
		return
	var candidatos: Array = []
	for e in PUNTUALES[bioma]:
		if e[1] and noche > 0.5:
			continue
		if e[2] and noche < 0.5:
			continue
		if not (_variantes.get(e[0], []) as Array).is_empty():
			candidatos.append(e[0])
	if candidatos.is_empty():
		return
	var s := _una(candidatos[randi() % candidatos.size()])
	# A un lado, entre 8 y 35 m, a ras de suelo.
	var arriba := _arriba_aqui(cam.global_position)
	var lado := arriba.cross(Vector3.FORWARD if absf(arriba.z) < 0.9 else Vector3.RIGHT).normalized()
	lado = lado.rotated(arriba, randf() * TAU)
	var p := _siguiente_3d()
	p.stream = s
	p.global_position = cam.global_position + lado * randf_range(8.0, 35.0) + arriba * randf_range(-2.0, 4.0)
	p.volume_db = Ajustes.f("ambiente_puntual_db", DB_PUNTUAL) + randf_range(-4.0, 0.0)
	p.pitch_scale = randf_range(0.94, 1.06)
	p.play()


func _siguiente_3d() -> AudioStreamPlayer3D:
	var p := _pool3d[_pool_i]
	_pool_i = (_pool_i + 1) % _pool3d.size()
	return p


# ------------------------------------------------------------
#  Pasos
# ------------------------------------------------------------

func _busca_piloto() -> CharacterBody3D:
	for n in get_tree().get_nodes_in_group("piloto_a_pie"):
		if n is CharacterBody3D and n.is_inside_tree() and (n as Node3D).is_visible_in_tree():
			return n
	return null


func _actualiza_pasos(delta: float) -> void:
	var p := _busca_piloto()
	if p != _piloto:
		_piloto = p
		if p:
			_ultima_pos = p.global_position
			_acumulado = 0.0
			_en_suelo = true
	if _piloto == null:
		_vol_roce = move_toward(_vol_roce, 0.0, delta * 2.0)
		_pon_roce(_vol_roce)
		return
	var escala: float = float(_piloto.get("_escala")) if _piloto.get("_escala") != null else 1.0
	var arriba: Vector3 = _piloto.up_direction.normalized()
	var mov := _piloto.global_position - _ultima_pos
	_ultima_pos = _piloto.global_position
	var horiz := mov - arriba * mov.dot(arriba)
	# Un teletransporte (bajar de la nave, entrar al hangar) no es un paso.
	if horiz.length() > 3.0 * escala:
		horiz = Vector3.ZERO
	# Anclado a algo que se mueve (el tren del subte, la cabina del ascensor): lo lleva el vehiculo,
	# no camina. Sin esto el viaje en subte sonaba a pasos todo el recorrido.
	var anclado: bool = _piloto.get("ancla") != null and is_instance_valid(_piloto.get("ancla"))
	if anclado:
		horiz = Vector3.ZERO
		_acumulado = 0.0
		_en_suelo = true
	# Sobre el terreno de un planeta no hay colision: el suelo lo calcula el
	# propio PilotFPSController (relieve analitico) y is_on_floor() da siempre
	# falso. Sin esto no habia pasos, ni huellas, en campo abierto.
	var en_suelo: bool = _piloto.is_on_floor() or _piloto.get("_en_suelo") == true
	var v_vert := _piloto.velocity.dot(arriba)

	_t_suelo -= delta
	if _t_suelo <= 0.0 or _suelo == "":
		_t_suelo = 0.25
		_suelo = suelo_en(_piloto.global_position)

	if en_suelo and not _en_suelo and _vel_vertical < -3.0 * escala:
		_suena_pie("caida_" + _suelo, "paso_" + _suelo, 2.0)
		pisada.emit(_piloto.global_position, arriba, _suelo, horiz.normalized())
	_en_suelo = en_suelo
	_vel_vertical = v_vert

	var vel_h := horiz.length() / maxf(delta, 0.0001)
	if en_suelo:
		_acumulado += horiz.length()
		var zancada := escala * lerpf(0.70, 1.15, clampf(vel_h / (5.0 * escala), 0.0, 1.0))
		if _acumulado >= zancada:
			_acumulado = 0.0
			_izquierdo = not _izquierdo
			_suena_pie("paso_" + _suelo, "", 0.0)
			var adelante := horiz.normalized()
			var lado := arriba.cross(adelante).normalized() * (0.12 * escala) * (1.0 if _izquierdo else -1.0)
			pisada.emit(_piloto.global_position + lado, arriba, _suelo, adelante)
	# Roce de la hierba al cruzarla.
	var en_hierba := en_suelo and SUELOS_HIERBA.has(_suelo)
	var obj := clampf(vel_h / (3.0 * escala), 0.0, 1.0) if en_hierba else 0.0
	_vol_roce = move_toward(_vol_roce, obj, delta * 3.0)
	_pon_roce(_vol_roce)


func _pon_roce(v: float) -> void:
	var s = _streams.get("roce_hierba")
	if s == null:
		return
	if _roce.stream != s:
		_roce.stream = s
	if v > 0.003 and not _roce.playing:
		_roce.play(randf() * maxf(s.get_length() - 1.0, 0.0))
	_roce.volume_db = Ajustes.f("ambiente_pasos_db", DB_PASO) + linear_to_db(maxf(v, 0.0001))
	_roce.stream_paused = v <= 0.003


func _suena_pie(base: String, alternativa: String, extra_db: float) -> void:
	var s := _una(base)
	if s == null and alternativa != "":
		s = _una(alternativa)
	if s == null or _piloto == null:
		return
	var p := _siguiente_3d()
	p.stream = s
	p.global_position = _piloto.global_position
	p.volume_db = Ajustes.f("ambiente_pasos_db", DB_PASO) + extra_db + randf_range(-2.0, 0.0)
	p.pitch_scale = randf_range(0.92, 1.08)
	p.play()


# Que suelo hay en `pos`: el bioma del punto exacto (no la comarca), con
# las charcas del pantano y las cubiertas de ciudad aparte.
func suelo_en(pos: Vector3) -> String:
	var planeta: Node3D = _nave._busca_planeta() if _nave and _nave.has_method("_busca_planeta") else null
	if planeta == null:
		return "metal"
	if _nave.has_method("_a_cubierto") and _nave._a_cubierto() > 0.5:
		return "metal"
	return suelo_de(planeta, pos)


# Lo mismo sin nave: lo usa tambien el polvo de las naves ajenas.
static func suelo_de(planeta: Node3D, pos: Vector3) -> String:
	var rel := pos - planeta.global_position
	var r := rel.length()
	var n := rel / maxf(r, 0.001)
	var semilla := float(planeta.get("terrain_seed") if planeta.get("terrain_seed") != null else 0.0)
	var mar := float(planeta.get("sea_level") if planeta.get("sea_level") != null else 0.0)
	var radio := float(planeta.get("planet_radius") if planeta.get("planet_radius") != null else 7000.0)
	var extra: bool = bool(planeta.get("biomas_extra")) if planeta.get("biomas_extra") != null else false
	var suelo_r := PatchTerrain.surface_radius(n, radio, semilla, mar)
	# Lejos del terreno: cubierta de ciudad, puesto, o el interior de la nave
	# (que es una copia fisica en otra parte).
	if absf(r - suelo_r) > 6.0:
		return "metal"
	var linea: float = planeta.linea_nieve() if planeta.has_method("linea_nieve") 		else (0.80 if str(planeta.get("planet_type")) == "volcanic" else 0.70)
	var b: Dictionary = Ambiente.clasifica(n, semilla, mar, radio, linea, extra)
	if float(b["agua"]) > 0.45:
		return "agua"
	# Charcas del pantano (y de las comarcas con charcas): la MISMA mancha
	# que pinta el shader (bx_charca).
	var en_charca := 0.0
	var cantidad := 0.0
	for t in range(BX.NT):
		var w_ch := float(b.get(BX.CLAVES[t], 0.0))
		if BX.def(t).has("charcas") and w_ch > en_charca:
			en_charca = w_ch
			cantidad = float(BX.def(t)["charcas"][1])
	b = BX.pliega(b)
	if en_charca > 0.4:
		var wp := n * radio
		var manchas := Bosques.vnoise(wp / 38.0 + Vector3(4.1, 9.3, 2.7)) * 0.65 \
			+ Bosques.vnoise(wp / 7.0 + Vector3(1.3, 5.5, 8.8)) * 0.35
		if smoothstep(0.62 - 0.15 * cantidad, 0.70 - 0.15 * cantidad, manchas) > 0.5:
			return "agua"
	var mapa := {"nieve": "nieve", "aurora": "nieve", "desierto": "arena", "roca": "roca",
		"verde": "hierba", "sabana": "hierba_seca", "pantano": "barro", "pradera": "hierba",
		"setas": "musgo"}
	var mejor := "roca"
	var wm := -1.0
	for k in mapa:
		var w := float(b.get(k, 0.0))
		if w > wm:
			wm = w
			mejor = mapa[k]
	return mejor


func _arriba_aqui(pos: Vector3) -> Vector3:
	var planeta: Node3D = _nave._busca_planeta() if _nave and _nave.has_method("_busca_planeta") else null
	if planeta == null:
		return Vector3.UP
	return (pos - planeta.global_position).normalized()


# ------------------------------------------------------------
#  Posado
# ------------------------------------------------------------

func _actualiza_posado() -> void:
	var posada: bool = bool(_nave.get("is_landed"))
	if posada and not _estaba_posada:
		var suelo := suelo_en((_nave as Node3D).global_position)
		var s := _una("posado_" + suelo)
		if s:
			var p := _siguiente_3d()
			p.stream = s
			p.global_position = (_nave as Node3D).global_position
			p.volume_db = Ajustes.f("ambiente_puntual_db", DB_PUNTUAL)
			p.pitch_scale = randf_range(0.95, 1.05)
			p.play()
	_estaba_posada = posada
