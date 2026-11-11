extends Node

# ============================================================
#  RETRANSMISION DE LAS CARRERAS (la tele de la cantina)
#
#  Las carreras de speeders del sistema, en directo y con realizacion de
#  television, para las pantallas de la cantina (CantinaCarreras.gd). No se
#  graba nada ni se manda video: el servidor ya difunde a todo el sistema el
#  estado de cada carrera (s_carrera_estado, 5 por segundo: distancia
#  recorrida, lado y velocidad de cada piloto) y el plano de cada circuito
#  llega con el planeta (planetCities). Aqui se monta el circuito OTRA VEZ, en
#  un mundo aparte (SubViewport con own_world_3d), y se ruedan los pilotos con
#  esos datos, igual que los ve quien esta en el planeta.
#
#  EL MUNDO DE LA TELE: el circuito con su CircuitoCarreras de siempre (en modo
#  `retransmision`), colgado de un planeta "fantasma" que solo sabe su radio, su
#  semilla y su mar (lo que necesita PlanetTerrain para el relieve). El marco
#  se elige para que el circuito quede en el origen con la vertical en +Y. El
#  terreno de alrededor es una malla propia (en un hilo) con la misma cuenta de
#  PlanetTerrain y los colores del planeta; el cielo y el sol, los del planeta a
#  la hora que es alli de verdad (de noche se encienden los focos del circuito).
#
#  EL REALIZADOR: planos de 4 a 8 s -persecucion, lateral con teleobjetivo,
#  dron, grada, a bordo, portico de meta, parrilla- que salta a lo que pasa:
#  la salida, un adelantamiento entre los primeros, la ultima vuelta, la meta.
#  Sin carrera, un vuelo por el circuito con sus records.
#
#  ROTULOS (Control dentro del SubViewport): EN DIRECTO, la clasificacion con
#  diferencias (o las cuotas mientras se apuesta), vuelta y reloj, el rotulo
#  de la camara, la cuenta atras de las apuestas y los resultados.
#
#  MONITORES: tres pantallas pequeñas que comparten el mundo -el dron sobre el
#  lider, a bordo del lider y el mapa del circuito con los pilotos (2D)-.
#
#  Cuesta lo que se ve: con la cantina vacia (set_activa(false)) no se pinta
#  nada y el mundo de la tele no se procesa.
# ============================================================

const CIRCUITO := preload("res://scripts/CircuitoCarreras.gd")
const BASE := preload("res://scripts/BaseDesierto.gd")
const AMBIENTE := preload("res://scripts/AmbientePlaneta.gd")

const TAM_PROGRAMA := Vector2i(1280, 720)
const TAM_MONITOR := Vector2i(480, 270)
const HZ_PROGRAMA := 30.0
const HZ_MONITOR := 12.0
# El terreno: malla fina hasta R_DENTRO de la pista y cada vez mas basta hasta R_FUERA (que se curva con el planeta).
const PASO_DENTRO := 14.0
const CRECE_FUERA := 1.13
# Lo que se ve de una carrera ya acabada (los resultados) antes de pasar a otra cosa.
const RESULTADOS_S := 22.0
const ESTADO_CADUCA := 3.0

const NOMBRES_PLANO := {
	"persecucion": "CÁMARA PERSECUCIÓN", "lateral": "CÁMARA PISTA", "dron": "CÁMARA DRON",
	"grada": "CÁMARA GRADA", "bordo": "CÁMARA A BORDO", "portico": "CÁMARA META",
	"parrilla": "PARRILLA DE SALIDA", "vuelo": "EL CIRCUITO", "panorama": "PANORÁMICA",
}

## El planeta de la tele: lo que leen CircuitoCarreras y Speeder.gd de un planeta (radio, semilla, mar...).
class Fantasma extends Node3D:
	var planet_radius := 7000.0
	var terrain_seed := 0.0
	var sea_level := 0.0
	var biomas_extra := false
	var nieve := 0.7
	var planet_surface = null

	func linea_nieve() -> float:
		return nieve


## Lo que dibuja el mapa del monitor pequeño (la pista y los pilotos).
class Mapa extends Control:
	var tele = null

	func _draw() -> void:
		draw_rect(Rect2(Vector2.ZERO, size), Color(0.02, 0.05, 0.07))
		if tele == null or (tele._e as Dictionary).is_empty():
			draw_string(ThemeDB.fallback_font, Vector2(20, size.y * 0.5), tr("SIN SEÑAL"), HORIZONTAL_ALIGNMENT_LEFT, -1, 28, Color(0.4, 0.8, 0.9))
			return
		var e: Dictionary = tele._e
		var pts: PackedVector3Array = e["pts"]
		if pts.size() < 3:
			return
		var lo := Vector2(INF, INF)
		var hi := Vector2(-INF, -INF)
		for p in pts:
			lo = Vector2(minf(lo.x, p.x), minf(lo.y, p.z))
			hi = Vector2(maxf(hi.x, p.x), maxf(hi.y, p.z))
		var marco := Rect2(Vector2(16, 40), size - Vector2(32, 56))
		var esc := minf(marco.size.x / maxf(hi.x - lo.x, 1.0), marco.size.y / maxf(hi.y - lo.y, 1.0))
		var centro := marco.get_center()
		var medio := (lo + hi) * 0.5
		var a_pant := func(x: float, z: float) -> Vector2:
			return centro + (Vector2(x, z) - medio) * esc
		var linea := PackedVector2Array()
		for p in pts:
			linea.append(a_pant.call(p.x, p.z))
		linea.append(linea[0])
		draw_polyline(linea, Color(0.12, 0.3, 0.36), 9.0, true)
		draw_polyline(linea, Color(0.45, 0.9, 1.0), 2.5, true)
		var meta: Vector2 = linea[0]
		draw_circle(meta, 6.0, Color(1, 1, 1))
		draw_string(ThemeDB.fallback_font, Vector2(16, 28), tr("TELEMETRÍA · " + str(tele._nombre_circuito).to_upper()),
			HORIZONTAL_ALIGNMENT_LEFT, size.x - 32, 18, Color(0.6, 0.95, 1.0))
		var cc = tele._cc
		if cc == null or not is_instance_valid(cc):
			return
		for id in (e["pilotos"] as Dictionary).keys():
			var r: Dictionary = e["pilotos"][id]
			var p: Vector3 = cc.punto_local(e, float(r["d"]), float(r["lat"]))
			var q: Vector2 = a_pant.call(p.x, p.z)
			var col := Color(1.0, 0.85, 0.3) if int(r.get("pos", 0)) == 1 else (Color(0.5, 1.0, 0.6) if bool(r.get("jugador", false)) else Color(1, 1, 1))
			draw_circle(q, 7.0, Color(0, 0, 0))
			draw_circle(q, 5.0, col)
			if int(r.get("pos", 0)) > 0:
				draw_string(ThemeDB.fallback_font, q + Vector2(8, -6), str(int(r["pos"])), HORIZONTAL_ALIGNMENT_LEFT, -1, 16, col)


var activa := false
## Para los bancos sin juego: planetId -> {radius, seed, mar} (si no, se leen del planeta de verdad).
var planetas_banco := {}

var vp_programa: SubViewport
var vp_dron: SubViewport
var vp_bordo: SubViewport
var vp_mapa: SubViewport
var _cam: Camera3D
var _cam_dron: Camera3D
var _cam_bordo: Camera3D
var _mapa: Mapa

var _mundo: Node3D
var _sol: DirectionalLight3D
var _cielo: ProceduralSkyMaterial
var _entorno: Environment
var _fantasma: Fantasma = null
var _cc: Node3D = null
var _e: Dictionary = {}
var _circ_id := ""
var _nombre_circuito := ""
var _nombre_planeta := ""
var _planeta_real: Node3D = null
var _B := Basis()
var _sol_t := 0.0
var _dia := 1.0

# El terreno, hecho en un hilo.
var _suelo: MeshInstance3D = null
var _tarea := -1
var _tarea_datos: Dictionary = {}

# Lo que dice el servidor.
var _red: Node = null
var _sesiones := {}          # circuitoId -> {"d": s_carrera_estado, "t": s}
var _cuotas := {}            # circuitoId -> {piloto: cuota}
var _fin := {}               # el ultimo s_carrera_fin, con su hora en "t"
var circuitos_sistema: Array = []   # de s_cantina: [{id, nombre, planetId, planeta, records...}]
var _proxima_t := 0.0        # hora (s) aproximada de la proxima carrera de la casa, para el rotulo

# El realizador.
var _plano := ""
var _plano_t := 0.0
var _plano_dur := 6.0
var _objetivo := ""
var _fijo := Vector3.ZERO
var _fijo_s := 0.0
var _cam_pos := Vector3.INF
var _pos_antes := {}
var _ultima_vuelta_avisada := -1

# El locutor (LocutorCarreras.gd, lo pone la cantina): lo que ya ha contado de cada carrera.
var locutor: Node = null
var _locutado_abre := ""
var _locutado_gana := ""
var _verde_t := -100.0
var _t := 0.0
var _acc_prog := 0.0
var _acc_mon := 0.0

# Rotulos.
var _ui: Control
var _marca_txt: Label
var _reloj_txt: Label
var _torre: VBoxContainer
var _torre_tit: Label
var _tercio: PanelContainer
var _tercio_cam: Label
var _tercio_txt: Label
var _tercio_t := 0.0
var _central: PanelContainer
var _central_txt: RichTextLabel
var _premio: PanelContainer
var _premio_txt: Label
var _premio_t := 0.0
var _rotulos_t := 0.0


func _ready() -> void:
	name = "Retransmision"
	_red = get_node_or_null("/root/NetworkManager")
	_monta_viewports()
	_monta_rotulos()
	if _red:
		if _red.has_signal("carrera_estado"):
			_red.carrera_estado.connect(_al_estado)
			_red.carrera_evento.connect(_al_evento)
			_red.carrera_fin.connect(_al_fin)
		if _red.has_signal("cantina_premio"):
			_red.cantina_premio.connect(_al_premio)
	set_activa(false)


func _exit_tree() -> void:
	if _tarea >= 0:
		WorkerThreadPool.wait_for_task_completion(_tarea)
		_tarea = -1


# ------------------------------------------------------------
#  Para la cantina
# ------------------------------------------------------------

func textura_programa() -> Texture2D:
	return vp_programa.get_texture()


func textura_dron() -> Texture2D:
	return vp_dron.get_texture()


func textura_bordo() -> Texture2D:
	return vp_bordo.get_texture()


func textura_mapa() -> Texture2D:
	return vp_mapa.get_texture()


## Sin los monitores pequeños (dron, a bordo, mapa): la cantina de los pueblos solo tiene la pantalla grande.
var con_monitores := true
## A que resolucion se pinta el 3D del programa (los rotulos siguen en 1280 x 720 y se escalan).
var tam_3d := TAM_PROGRAMA
## Cuantas veces por segundo se pinta el programa.
var hz_programa := HZ_PROGRAMA
## Sombras del sol y antialiasing en el mundo del programa (la cantina de los pueblos va sin ellos).
var calidad_alta := true


func set_activa(si: bool) -> void:
	activa = si
	if is_instance_valid(_mundo):
		_mundo.process_mode = Node.PROCESS_MODE_INHERIT if si else Node.PROCESS_MODE_DISABLED
	for vp in [vp_programa, vp_dron, vp_bordo, vp_mapa]:
		if vp != null:
			vp.render_target_update_mode = SubViewport.UPDATE_ONCE if si and (con_monitores or vp == vp_programa) 				else SubViewport.UPDATE_DISABLED


## Lo que manda el servidor al entrar en la cantina (s_cantina, accion "entra").
func al_entrar(d: Dictionary) -> void:
	circuitos_sistema = d.get("circuitos", [])
	var ahora := _ahora()
	for s in d.get("sesiones", []):
		if s is Dictionary:
			_sesiones[str(s.get("circuitoId", ""))] = {"d": s, "t": ahora}
	var cu = d.get("cuotas", {})
	if cu is Dictionary:
		for k in cu:
			_cuotas[str(k)] = cu[k]


## La carrera que se ve (o la que se apuesta en las maquinas): {circuitoId, estado...} o {}.
func sesion_actual() -> Dictionary:
	var s: Dictionary = _sesiones.get(_circ_id, {})
	if s.is_empty() or _ahora() - float(s["t"]) > ESTADO_CADUCA:
		return {}
	return s["d"]


func circuito_actual() -> String:
	return _circ_id


func nombre_circuito() -> String:
	return _nombre_circuito


func cuotas_de(circuito_id: String) -> Dictionary:
	return _cuotas.get(circuito_id, {})


func pon_cuotas(circuito_id: String, cuotas: Dictionary) -> void:
	_cuotas[circuito_id] = cuotas


# ------------------------------------------------------------
#  Montaje
# ------------------------------------------------------------

func _monta_viewports() -> void:
	vp_programa = SubViewport.new()
	vp_programa.name = "Programa"
	vp_programa.size = tam_3d
	if tam_3d != TAM_PROGRAMA:
		vp_programa.size_2d_override = TAM_PROGRAMA
		vp_programa.size_2d_override_stretch = true
	vp_programa.own_world_3d = true
	vp_programa.msaa_3d = Viewport.MSAA_2X if calidad_alta else Viewport.MSAA_DISABLED
	vp_programa.audio_listener_enable_3d = false
	add_child(vp_programa)
	_mundo = Node3D.new()
	_mundo.name = "Mundo"
	vp_programa.add_child(_mundo)
	var we := WorldEnvironment.new()
	_entorno = Environment.new()
	_entorno.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	_cielo = ProceduralSkyMaterial.new()
	sky.sky_material = _cielo
	_entorno.sky = sky
	_entorno.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	_entorno.ambient_light_energy = 0.6
	_entorno.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	_entorno.tonemap_white = 6.0
	_entorno.fog_enabled = true
	_entorno.fog_density = 0.00012
	_entorno.fog_aerial_perspective = 0.35
	_entorno.fog_sky_affect = 0.2
	_entorno.adjustment_enabled = true
	_entorno.adjustment_saturation = 1.15
	_entorno.adjustment_contrast = 1.08
	we.environment = _entorno
	_mundo.add_child(we)
	_sol = DirectionalLight3D.new()
	_sol.name = "Sol"
	_sol.shadow_enabled = calidad_alta
	_sol.directional_shadow_max_distance = 320.0
	_sol.light_energy = 1.25
	_mundo.add_child(_sol)
	_sol.look_at_from_position(Vector3.ZERO, Vector3(-0.4, -0.7, -0.3), Vector3.FORWARD)
	_cam = Camera3D.new()
	_cam.name = "CamPrograma"
	_cam.far = 9000.0
	_cam.near = 0.3
	_mundo.add_child(_cam)
	_cam.current = true
	# Los monitores pequeños ven el mismo mundo.
	vp_dron = _monitor("Dron")
	_cam_dron = Camera3D.new()
	_cam_dron.far = 9000.0
	vp_dron.add_child(_cam_dron)
	_cam_dron.current = true
	vp_bordo = _monitor("Bordo")
	_cam_bordo = Camera3D.new()
	_cam_bordo.far = 9000.0
	_cam_bordo.near = 0.2
	_cam_bordo.fov = 82.0
	vp_bordo.add_child(_cam_bordo)
	_cam_bordo.current = true
	vp_mapa = SubViewport.new()
	vp_mapa.name = "Mapa"
	vp_mapa.size = TAM_MONITOR
	vp_mapa.disable_3d = true
	add_child(vp_mapa)
	_mapa = Mapa.new()
	_mapa.tele = self
	_mapa.position = Vector2.ZERO
	_mapa.size = Vector2(TAM_MONITOR)
	vp_mapa.add_child(_mapa)


func _monitor(nombre: String) -> SubViewport:
	var vp := SubViewport.new()
	vp.name = nombre
	vp.size = TAM_MONITOR
	# El mundo propio del programa (con own_world_3d, `world_3d` del viewport es null: hay que buscarlo).
	vp.world_3d = vp_programa.find_world_3d()
	vp.audio_listener_enable_3d = false
	add_child(vp)
	return vp


## Busca un circuito por id en todos los planetas que se conocen: {datos, planetId} o {}.
func _busca_circuito(id: String) -> Dictionary:
	if _red == null:
		return {}
	var pc = _red.get("planet_cities")
	if not (pc is Dictionary):
		return {}
	for pid in pc:
		for c in _red.get_circuitos_for_planet(str(pid)):
			if c is Dictionary and str(c.get("id", "")) == id:
				return {"datos": c, "planetId": str(pid)}
	return {}


func _monta_circuito(id: String) -> void:
	var hallado := _busca_circuito(id)
	if hallado.is_empty():
		return
	_desmonta_circuito()
	var c: Dictionary = hallado["datos"]
	var pid := str(hallado["planetId"])
	_circ_id = id
	_nombre_circuito = str(c.get("nombre", "Circuito"))
	_nombre_planeta = pid
	for k in circuitos_sistema:
		if k is Dictionary and str(k.get("id", "")) == id:
			_nombre_planeta = _nombre_corto(str(k.get("planeta", pid)))
	_fantasma = Fantasma.new()
	_fantasma.name = "Planeta"
	var main := get_node_or_null("/root/Main")
	var reales = main.get("active_ships") if main != null else null
	_planeta_real = null
	if planetas_banco.has(pid):
		var pb: Dictionary = planetas_banco[pid]
		_fantasma.planet_radius = float(pb.get("radius", 7000.0))
		_fantasma.terrain_seed = float(pb.get("seed", 0.0))
		_fantasma.sea_level = float(pb.get("mar", 0.0))
	elif reales is Dictionary and reales.has(pid) and is_instance_valid(reales[pid]):
		_planeta_real = reales[pid]
		_fantasma.planet_radius = float(_planeta_real.get("planet_radius"))
		_fantasma.terrain_seed = float(_planeta_real.get("terrain_seed"))
		_fantasma.sea_level = float(_planeta_real.get("sea_level"))
		_fantasma.biomas_extra = bool(_planeta_real.get("biomas_extra"))
		if _planeta_real.has_method("linea_nieve"):
			_fantasma.nieve = float(_planeta_real.linea_nieve())
	# El circuito, en el origen y de pie: el planeta va donde haga falta para eso.
	_B = BASE.base_de(c)
	var O := BASE.origen_de(c)
	_fantasma.transform = Transform3D(_B, O).affine_inverse()
	_mundo.add_child(_fantasma)
	_cc = CIRCUITO.new()
	_cc.retransmision = true
	_cc.estrella = _sol
	_cc.name = "Circuito"
	_fantasma.add_child(_cc)
	_cc.planet_id = pid
	_cc.setup(_fantasma.planet_radius, [c], _fantasma.terrain_seed, _fantasma.sea_level, _fantasma)
	_e = _cc.entrada(id)
	_colores_planeta(c)
	_lanza_terreno(c, O)
	_actualiza_sol()
	_pos_antes.clear()
	_ultima_vuelta_avisada = -1
	_corta("vuelo" if sesion_actual().is_empty() else "parrilla", "")


## "🌍 Jita Prime I (Planeta Gigante 7km)" -> "Jita Prime I": sin el icono ni la ficha, para el rotulo.
static func _nombre_corto(n: String) -> String:
	var re := RegEx.create_from_string("^[^\\p{L}\\p{N}]+")
	return re.sub(n.get_slice(" (", 0), "").strip_edges()


func _desmonta_circuito() -> void:
	if is_instance_valid(_fantasma):
		_fantasma.queue_free()
	_fantasma = null
	_cc = null
	_e = {}
	_suelo = null
	_circ_id = ""


## Los colores del planeta: cielo, niebla y el suelo de la malla.
func _colores_planeta(c: Dictionary) -> void:
	var cielo: Array = [Color(0.32, 0.5, 0.78), Color(0.72, 0.8, 0.88)]
	var pal: Dictionary = {}
	if is_instance_valid(_planeta_real):
		if _planeta_real.has_method("cielo"):
			cielo = _planeta_real.cielo()
		if _planeta_real.has_method("paleta"):
			pal = _planeta_real.paleta()
	_cielo.set_meta("arriba", cielo[0])
	_cielo.set_meta("horizonte", cielo[1])
	# El suelo del sitio: lo que dice la comarca del circuito.
	var n := Vector3(float(c.get("nx", 0.0)), float(c.get("ny", 1.0)), float(c.get("nz", 0.0))).normalized()
	var w: Dictionary = AMBIENTE.clasifica_comarca(n, _fantasma.terrain_seed, _fantasma.sea_level, _fantasma.planet_radius,
		_fantasma.nieve, _fantasma.biomas_extra)
	var base: Color = pal.get("steppe_color", Color(0.45, 0.38, 0.24))
	if float(w.get("nieve", 0.0)) > 0.5:
		base = pal.get("ice_color", Color(0.72, 0.77, 0.82))
	elif float(w.get("desierto", 0.0)) > 0.5:
		base = pal.get("desert_color", Color(0.55, 0.42, 0.24))
	elif float(w.get("roca", 0.0)) > 0.5:
		base = pal.get("rock_color", Color(0.36, 0.33, 0.3))
	elif float(w.get("verde", 0.0)) > 0.4:
		base = pal.get("lowland_color", Color(0.25, 0.33, 0.13))
	var kit := str(c.get("kit", ""))
	if kit == "volcanico":
		base = pal.get("rock_color", Color(0.2, 0.18, 0.17))
	_tarea_datos = {"base": base, "roca": pal.get("rock_color", Color(0.36, 0.33, 0.3)),
		"acantilado": pal.get("cliff_color", Color(0.24, 0.22, 0.2))}
	_cielo.ground_bottom_color = base.darkened(0.6)
	_cielo.ground_horizon_color = cielo[1]


# ------------------------------------------------------------
#  El terreno (en un hilo)
# ------------------------------------------------------------

func _lanza_terreno(c: Dictionary, O: Vector3) -> void:
	if _tarea >= 0:
		WorkerThreadPool.wait_for_task_completion(_tarea)
		_tarea = -1
	var r_dentro := float(c.get("radio", 1200.0)) + 450.0
	var r_fuera := minf(_fantasma.planet_radius * 0.62, r_dentro + 4500.0)
	var xs := PackedFloat32Array()
	var x := PASO_DENTRO
	var lado := PackedFloat32Array()
	while x < r_dentro:
		lado.append(x)
		x += PASO_DENTRO
	var paso := PASO_DENTRO
	while x < r_fuera:
		lado.append(x)
		paso *= CRECE_FUERA
		x += paso
	for i in range(lado.size() - 1, -1, -1):
		xs.append(-lado[i])
	xs.append(0.0)
	for v in lado:
		xs.append(v)
	var datos := _tarea_datos.duplicate()
	datos.merge({"B": _B, "O": O, "xs": xs, "radio": _fantasma.planet_radius, "semilla": _fantasma.terrain_seed,
		"mar": _fantasma.sea_level, "circ": _circ_id})
	_tarea_datos = datos
	_tarea = WorkerThreadPool.add_task(_hila_terreno.bind(datos), false, "Terreno de la tele")


## En el hilo: los puntos, normales y colores de la malla del suelo.
static func _hila_terreno(d: Dictionary) -> void:
	var B: Basis = d["B"]
	var O: Vector3 = d["O"]
	var xs: PackedFloat32Array = d["xs"]
	var n := xs.size()
	var pts := PackedVector3Array()
	pts.resize(n * n)
	var Bt := B.transposed()
	for j in n:
		for i in n:
			var q := B * Vector3(xs[i], 0.0, xs[j]) + O
			var dir := q.normalized()
			var r := PlanetTerrain.surface_radius(dir, float(d["radio"]), float(d["semilla"]), float(d["mar"]))
			# Un poco por debajo: la cinta de la pista va pegada al relieve de verdad, y esta malla es mas basta.
			pts[j * n + i] = Bt * (dir * (r - 0.7) - O)
	var nor := PackedVector3Array()
	nor.resize(n * n)
	var col := PackedColorArray()
	col.resize(n * n)
	var base: Color = d["base"]
	var roca: Color = d["roca"]
	var acant: Color = d["acantilado"]
	var centro := -(Bt * O)
	for j in n:
		for i in n:
			var k := j * n + i
			var a := pts[j * n + mini(i + 1, n - 1)] - pts[j * n + maxi(i - 1, 0)]
			var b := pts[mini(j + 1, n - 1) * n + i] - pts[maxi(j - 1, 0) * n + i]
			var nn := b.cross(a).normalized()
			nor[k] = nn
			var arriba := (pts[k] - centro).normalized()
			var pend := nn.dot(arriba)
			var h := float((i * 73856093) ^ (j * 19349663)) / 2147483647.0
			var c := base.lerp(roca, smoothstep(0.93, 0.8, pend)).lerp(acant, smoothstep(0.8, 0.62, pend))
			c = c.darkened(0.06 * fposmod(h, 1.0))
			col[k] = c
	var idx := PackedInt32Array()
	idx.resize((n - 1) * (n - 1) * 6)
	var w := 0
	for j in n - 1:
		for i in n - 1:
			var a := j * n + i
			idx[w] = a
			idx[w + 1] = a + 1
			idx[w + 2] = a + n
			idx[w + 3] = a + 1
			idx[w + 4] = a + n + 1
			idx[w + 5] = a + n
			w += 6
	d["pts"] = pts
	d["nor"] = nor
	d["col"] = col
	d["idx"] = idx


func _recoge_terreno() -> void:
	if _tarea < 0 or not WorkerThreadPool.is_task_completed(_tarea):
		return
	WorkerThreadPool.wait_for_task_completion(_tarea)
	_tarea = -1
	var d := _tarea_datos
	if str(d.get("circ", "")) != _circ_id or not is_instance_valid(_fantasma) or not d.has("pts"):
		return
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = d["pts"]
	arr[Mesh.ARRAY_NORMAL] = d["nor"]
	arr[Mesh.ARRAY_COLOR] = d["col"]
	arr[Mesh.ARRAY_INDEX] = d["idx"]
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 1.0
	# Algo de grano (manchas de unos metros) sobre el color liso, proyectado desde arriba.
	var ruido := FastNoiseLite.new()
	ruido.frequency = 0.035
	ruido.fractal_octaves = 4
	var tex := NoiseTexture2D.new()
	tex.noise = ruido
	tex.seamless = true
	tex.width = 256
	tex.height = 256
	var rampa := Gradient.new()
	rampa.set_color(0, Color(0.62, 0.62, 0.62))
	rampa.set_color(1, Color(1.0, 1.0, 1.0))
	tex.color_ramp = rampa
	mat.albedo_texture = tex
	mat.uv1_triplanar = true
	mat.uv1_world_triplanar = true
	mat.uv1_scale = Vector3(0.05, 0.05, 0.05)
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.surface_set_material(0, mat)
	_suelo = MeshInstance3D.new()
	_suelo.name = "Suelo"
	_suelo.mesh = m
	_suelo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_mundo.add_child(_suelo)
	# Que se vaya con el circuito.
	_fantasma.tree_exiting.connect(_suelo.queue_free)
	_tarea_datos = {}


# ------------------------------------------------------------
#  El sol y el cielo, los de alli
# ------------------------------------------------------------

func _actualiza_sol() -> void:
	var al_sol := Vector3(0.35, 0.75, 0.25).normalized()
	var estrella := get_node_or_null("/root/Main/StarLight") as DirectionalLight3D
	if is_instance_valid(_planeta_real) and estrella != null:
		var cc_real = _planeta_real.get("planet_circuitos")
		if cc_real is Node3D and is_instance_valid(cc_real):
			var M: Basis = (cc_real as Node3D).global_transform.basis.orthonormalized() * _B
			al_sol = (M.inverse() * estrella.global_transform.basis.z).normalized()
	_dia = smoothstep(-0.08, 0.3, al_sol.y)
	var lado := Vector3.RIGHT if absf(al_sol.y) > 0.95 else Vector3.UP
	_sol.look_at_from_position(Vector3.ZERO, -al_sol, lado)
	_sol.light_energy = lerpf(0.0, 1.25, _dia)
	_sol.visible = _dia > 0.01
	var arriba: Color = _cielo.get_meta("arriba", Color(0.32, 0.5, 0.78))
	var horiz: Color = _cielo.get_meta("horizonte", Color(0.72, 0.8, 0.88))
	# De noche no se apaga del todo: es la tele, y el circuito tiene sus focos.
	var k := lerpf(0.09, 1.0, _dia)
	_cielo.sky_top_color = arriba * k
	_cielo.sky_horizon_color = horiz * k
	_cielo.ground_horizon_color = horiz * k
	_entorno.fog_light_color = horiz * k
	_entorno.ambient_light_energy = lerpf(0.45, 0.6, _dia)


# ------------------------------------------------------------
#  Lo que dice el servidor
# ------------------------------------------------------------

func _ahora() -> float:
	return Time.get_ticks_msec() / 1000.0


func _al_estado(d: Dictionary) -> void:
	_sesiones[str(d.get("circuitoId", ""))] = {"d": d, "t": _ahora()}


func _al_evento(d: Dictionary) -> void:
	var cid := str(d.get("circuitoId", ""))
	var tipo := str(d.get("tipo", ""))
	if tipo == "abre" and d.get("cuotas") is Dictionary:
		_cuotas[cid] = d["cuotas"]
	if cid != _circ_id or not activa:
		return
	match tipo:
		"salida":
			_corta("parrilla", "")
			_lanza_tercio("Pilotos en la parrilla: ¡salida en 5 segundos!")
			_locuta("salida")
		"verde":
			_corta("portico", "")
			_plano_dur = 3.5
			_lanza_tercio("¡VERDE! ¡Arrancan!")
			_verde_t = _ahora()
			_locuta("verde")
		"meta":
			_corta("portico", "")
			_plano_dur = 5.0
			_lanza_tercio(str(d.get("texto", "")))
			# El primero que cruza es el ganador; los demas no se cantan.
			var carrera := str(d.get("carreraId", cid))
			if carrera != _locutado_gana:
				_locutado_gana = carrera
				var quien := str(d.get("texto", "")).get_slice(" cruza la meta", 0)
				_locuta("gana", _voz_de(quien), "gana_jugador")
		"noticia":
			_lanza_tercio(str(d.get("texto", "")).trim_prefix("🏁 "))


func _al_fin(d: Dictionary) -> void:
	_fin = d.duplicate()
	_fin["t"] = _ahora()
	_proxima_t = _ahora() + 60.0 + RESULTADOS_S


func _al_premio(d: Dictionary) -> void:
	var cobran: Array = d.get("cobran", [])
	var t := tr("🏆 %s gana %s") % [str(d.get("ganador", "?")), str(d.get("nombre", ""))]
	if not cobran.is_empty():
		var partes: Array = []
		for c in cobran:
			partes.append(tr("%s +%d CR") % [str(c.get("nombre", "")), int(c.get("cantidad", 0))])
		t += tr("\n💰 Cobran: ") + ", ".join(partes)
	else:
		t += "\nNadie acertó: la casa se lo queda todo"
	_premio_txt.text = t
	_premio.visible = true
	_premio_t = 9.0
	_locuta("premio_nadie" if cobran.is_empty() else ("premio_uno" if cobran.size() == 1 else "premio_varios"))


# ------------------------------------------------------------
#  Cada fotograma
# ------------------------------------------------------------

func _process(delta: float) -> void:
	_recoge_terreno()
	if not activa:
		return
	_t += delta
	_elige_circuito()
	_sol_t -= delta
	if _sol_t <= 0.0:
		_sol_t = 10.0
		if is_instance_valid(_fantasma):
			_actualiza_sol()
	if not _e.is_empty():
		_realiza(delta)
		if con_monitores:
			_camara_dron(delta)
			_camara_bordo(delta)
	_rotulos(delta)
	_locutor_al_dia()
	# Se pinta a su ritmo, no a cada fotograma del juego.
	_acc_prog += delta
	if _acc_prog >= 1.0 / hz_programa:
		_acc_prog = 0.0
		vp_programa.render_target_update_mode = SubViewport.UPDATE_ONCE
	_acc_mon += delta
	if con_monitores and _acc_mon >= 1.0 / HZ_MONITOR:
		_acc_mon = 0.0
		_mapa.queue_redraw()
		for vp in [vp_dron, vp_bordo, vp_mapa]:
			vp.render_target_update_mode = SubViewport.UPDATE_ONCE


## Que circuito se ve: la carrera en marcha del sistema; si no, la que se apuesta; si no, la ultima.
func _elige_circuito() -> void:
	var mejor := ""
	var nota := -1.0
	var ahora := _ahora()
	for cid in _sesiones:
		var s: Dictionary = _sesiones[cid]
		if ahora - float(s["t"]) > ESTADO_CADUCA:
			continue
		var d: Dictionary = s["d"]
		if str(d.get("modo", "")) != "carrera":
			continue
		var n := {"corriendo": 3.0, "salida": 3.0, "inscripcion": 2.0, "fin": 1.0}.get(str(d.get("estado", "")), 0.0) as float
		if cid == _circ_id:
			n += 0.5
		if n > nota:
			nota = n
			mejor = cid
	if mejor == "" and not _fin.is_empty() and ahora - float(_fin["t"]) < RESULTADOS_S:
		mejor = str(_fin.get("circuitoId", ""))
	if mejor == "" and _circ_id == "":
		for k in circuitos_sistema:
			if k is Dictionary:
				mejor = str(k.get("id", ""))
				break
	if mejor != "" and mejor != _circ_id:
		_monta_circuito(mejor)


# ------------------------------------------------------------
#  El realizador
# ------------------------------------------------------------

func _pilotos() -> Array:
	var out: Array = []
	if _e.is_empty():
		return out
	for id in (_e["pilotos"] as Dictionary).keys():
		var r: Dictionary = _e["pilotos"][id]
		if is_instance_valid(r.get("sp")):
			r["id"] = id
			out.append(r)
	out.sort_custom(func(a, b): return _orden(a) < _orden(b))
	return out


static func _orden(r: Dictionary) -> int:
	var p := int(r.get("pos", 0))
	return p if p > 0 else 99


func _r(id: String) -> Dictionary:
	if _e.is_empty():
		return {}
	var r: Dictionary = (_e["pilotos"] as Dictionary).get(id, {})
	return r if is_instance_valid(r.get("sp")) else {}


func _arriba(p: Vector3) -> Vector3:
	if is_instance_valid(_fantasma):
		return (p - _fantasma.global_position).normalized()
	return Vector3.UP


func _corta(plano: String, objetivo: String) -> void:
	_plano = plano
	_objetivo = objetivo
	_plano_t = 0.0
	_plano_dur = randf_range(4.5, 8.0)
	_cam_pos = Vector3.INF
	_fijo_s = 0.0
	_tercio_cam.text = "●  " + str(NOMBRES_PLANO.get(plano, plano.to_upper()))
	_cam.fov = 60.0
	if _e.is_empty() or _cc == null:
		return
	var r := _r(objetivo)
	var ancho := float(_e["ancho"])
	match plano:
		"lateral":
			# Junto a la pista, por delante del piloto: lo ve venir y pasar.
			var s0 := (float(r["d"]) if not r.is_empty() else 0.0) + randf_range(70.0, 120.0)
			var lado := -1.0 if randf() < 0.5 else 1.0
			_fijo = _cc.en_pista(_e, s0, lado * (ancho * 0.5 + randf_range(10.0, 22.0)), randf_range(1.6, 4.0))
			_fijo_s = s0
		"grada":
			_fijo = _sitio_grada(float(r["d"]) if not r.is_empty() else 0.0)
		"portico":
			_fijo = _cc.en_pista(_e, 12.0, -(ancho * 0.5 + 7.0), 3.2)
		"parrilla":
			_fijo = _cc.en_pista(_e, 30.0, randf_range(-4.0, 4.0), 2.6)


## Una grada por delante del piloto (o la que haya); si no hay gradas, un sitio alto junto a la pista.
func _sitio_grada(d: float) -> Vector3:
	var pl: Dictionary = (_e["datos"] as Dictionary).get("plano", {})
	var mejor := Vector3.INF
	var md := INF
	var L := float(_e["L"])
	for g in pl.get("deco", []):
		if not (g is Dictionary) or str(g.get("tipo", "")) != "grada" or g.get("x") == null:
			continue
		var s := float(g.get("i", 0.0)) * float(_e["paso"])
		var ds := fposmod(s - d, L)
		if ds < md:
			md = ds
			var t: Vector3 = _cc.rumbo_local(_e, s)
			var fuera := Vector3(-t.z, 0.0, t.x) * float(g.get("lado", 1.0))
			var p := Vector3(float(g["x"]), 0.0, float(g["z"])) + fuera * 10.0
			p.y = _cc._suelo(_e, p.x, p.z) + 9.0
			mejor = _cc._a_global(_e, p)
	if mejor == Vector3.INF:
		return _cc.en_pista(_e, d + 150.0, float(_e["ancho"]) * 0.5 + 40.0, 18.0)
	return mejor


func _realiza(delta: float) -> void:
	_plano_t += delta
	var est := sesion_actual()
	var fase := str(est.get("estado", ""))
	var lista := _pilotos()
	_detecta_adelantamientos(lista)
	# Ultima vuelta del lider.
	if fase == "corriendo" and not lista.is_empty():
		var vueltas := int(est.get("vueltas", 1))
		for p in est.get("pilotos", []):
			if int(p[7]) == 1 and int(p[6]) == vueltas - 1 and vueltas > 1 and _ultima_vuelta_avisada != vueltas:
				_ultima_vuelta_avisada = vueltas
				_lanza_tercio(tr("🔔 ¡ÚLTIMA VUELTA para %s!") % str(p[1]))
				_locuta("ultima", str(p[1]) if int(p[2]) == 0 else "", "ultima_generico")
				_corta("persecucion", str(p[0]))
	var acabado := _plano_t > _plano_dur
	if _plano == "lateral" and not _r(_objetivo).is_empty() and float(_r(_objetivo)["d"]) > _fijo_s + 35.0:
		acabado = true
	if (_plano in ["persecucion", "bordo", "lateral", "grada", "dron"]) and _r(_objetivo).is_empty():
		acabado = true
	if acabado:
		_siguiente(fase, lista)
	_coloca(_cam, _plano, _objetivo, delta, true)


func _siguiente(fase: String, lista: Array) -> void:
	if fase in ["corriendo", "salida"] and not lista.is_empty():
		var opciones := ["persecucion", "lateral", "dron", "grada", "bordo", "persecucion", "lateral"]
		opciones.erase(_plano)
		var plano: String = opciones[randi() % opciones.size()]
		# A quien: el lider, o un duelo apretado si lo hay.
		var quien: Dictionary = lista[0]
		var duelos: Array = []
		for k in range(1, mini(lista.size(), 6)):
			var a: Dictionary = lista[k - 1]
			var b: Dictionary = lista[k]
			if absf(float(a["d"]) - float(b["d"])) < 18.0:
				duelos.append(b)
		if not duelos.is_empty() and randf() < 0.6:
			quien = duelos[randi() % duelos.size()]
		elif randf() < 0.3 and lista.size() > 1:
			quien = lista[randi() % mini(lista.size(), 4)]
		_corta(plano, str(quien["id"]))
	elif fase == "inscripcion":
		var opciones := ["parrilla", "panorama", "vuelo", "grada"]
		opciones.erase(_plano)
		_corta(opciones[randi() % opciones.size()], "")
	else:
		var opciones := ["vuelo", "panorama"]
		opciones.erase(_plano)
		_corta(opciones[0], "")


func _detecta_adelantamientos(lista: Array) -> void:
	for r in lista:
		var id := str(r["id"])
		var pos := int(r.get("pos", 0))
		var antes := int(_pos_antes.get(id, pos))
		_pos_antes[id] = pos
		if pos > 0 and pos < antes and pos <= 4 and str(sesion_actual().get("estado", "")) == "corriendo":
			_lanza_tercio(tr("¡%s adelanta y pasa %dº!") % [str(r.get("nombre", "")), pos])
			# Los primeros segundos tras el verde el orden baila: eso no es un adelantamiento.
			if _ahora() - _verde_t > 6.0:
				var voz := _voz_de(str(r.get("nombre", "")))
				if pos == 1:
					_locuta("lider", voz, "lider_generico")
				else:
					_locuta("adelanta", voz, "adelanta_generico")
			if _plano_t > 1.5:
				_corta("persecucion" if randf() < 0.6 else "lateral", id)


# ------------------------------------------------------------
#  El locutor
# ------------------------------------------------------------

func _locuta(evento: String, piloto: String = "", alternativa: String = "") -> void:
	if locutor != null and is_instance_valid(locutor) and activa:
		locutor.di(evento, piloto, alternativa)


## El nombre para la voz: el de un piloto de la casa (tipo 0 en el estado); "" si es un jugador.
func _voz_de(nombre: String) -> String:
	for p in sesion_actual().get("pilotos", []):
		if str(p[1]) == nombre:
			return nombre if int(p[2]) == 0 else ""
	return ""


## Cada fotograma: la fase para el relleno, y las apuestas abiertas (una vez por carrera, en
## cuanto se sabe quien corre y a cuanto se paga: al abrirse o al entrar en la cantina).
func _locutor_al_dia() -> void:
	if locutor == null or not is_instance_valid(locutor):
		return
	var est := sesion_actual()
	var fase := str(est.get("estado", ""))
	locutor.fase = fase
	var carrera := str(est.get("carreraId", ""))
	if fase != "inscripcion" or carrera == "" or carrera == _locutado_abre:
		return
	var cuotas: Dictionary = _cuotas.get(_circ_id, {})
	var filas: Array = est.get("pilotos", [])
	if cuotas.is_empty() or filas.is_empty():
		return
	_locutado_abre = carrera
	var fav: Array = []
	var alta: Array = []
	for p in filas:
		var c := float(cuotas.get(str(p[0]), 0.0))
		if c <= 0.0:
			continue
		if fav.is_empty() or c < float(fav[1]):
			fav = [p, c]
		if alta.is_empty() or c > float(alta[1]):
			alta = [p, c]
	_locuta("apertura")
	if not fav.is_empty():
		_locuta("favorito", str(fav[0][1]) if int(fav[0][2]) == 0 else "", "favorito_jugador")
	if not alta.is_empty() and alta[0] != fav[0]:
		_locuta("cuota_alta", str(alta[0][1]) if int(alta[0][2]) == 0 else "", "cuota_alta_jugador")


## Pone una camara en su sitio para un plano.
func _coloca(cam: Camera3D, plano: String, objetivo: String, delta: float, suave: bool) -> void:
	var r := _r(objetivo)
	var quiere := cam.global_position
	var mira := cam.global_position + -cam.global_basis.z
	var fov := 60.0
	var t := _t
	match plano:
		"persecucion", "bordo", "dron":
			if r.is_empty():
				return
			var sp: Node3D = r["sp"]
			var P := sp.global_position
			var U := _arriba(P)
			var F: Vector3 = sp.get("adelante") if sp.get("adelante") is Vector3 else -sp.global_basis.z
			F = (F - U * F.dot(U)).normalized()
			if plano == "persecucion":
				quiere = P - F * 9.5 + U * 3.0
				mira = P + F * 8.0 + U * 0.8
				fov = 62.0
			elif plano == "bordo":
				quiere = P + U * 1.65 + F * 0.2
				mira = P + F * 40.0 + U * 0.6
				fov = 84.0
				suave = false
			else:
				var centro := _centro_grupo(P)
				quiere = centro + U * 55.0 - F * 45.0 + F.cross(U) * 20.0 * sin(t * 0.2)
				mira = centro
				fov = 50.0
		"lateral", "grada":
			if r.is_empty():
				return
			quiere = _fijo
			mira = (r["sp"] as Node3D).global_position + _arriba(_fijo) * 0.8
			var dist := quiere.distance_to(mira)
			fov = clampf(rad_to_deg(2.0 * atan(14.0 / maxf(dist, 1.0))), 9.0, 55.0) if plano == "lateral" else clampf(rad_to_deg(2.0 * atan(22.0 / maxf(dist, 1.0))), 8.0, 40.0)
			suave = false
		"portico":
			quiere = _fijo
			var lider := _pilotos()
			if not lider.is_empty() and (lider[0]["sp"] as Node3D).global_position.distance_to(_fijo) < 180.0:
				mira = (lider[0]["sp"] as Node3D).global_position
			else:
				mira = _cc.en_pista(_e, -40.0, 0.0, 1.0)
			fov = 48.0
			suave = false
		"parrilla":
			quiere = _fijo + _arriba(_fijo) * sin(t * 0.4) * 0.3
			mira = _cc.en_pista(_e, -35.0, 0.0, 1.2)
			fov = 46.0
			suave = false
		"vuelo":
			var s := fposmod(t * 32.0, float(_e["L"]))
			quiere = _cc.en_pista(_e, s, 0.0, 38.0)
			mira = _cc.en_pista(_e, s + 140.0, 0.0, 2.0)
			fov = 58.0
		"panorama":
			var radio := float((_e["datos"] as Dictionary).get("radio", 1200.0))
			var centro: Vector3 = _cc._a_global(_e, Vector3.ZERO)
			var U := _arriba(centro)
			var ex := (_cc.global_basis * Vector3.RIGHT).normalized()
			var ez := U.cross(ex).normalized()
			ex = ez.cross(U).normalized()
			var a := t * 0.05
			quiere = centro + (ex * cos(a) + ez * sin(a)) * radio * 1.1 + U * radio * 0.45
			mira = centro
			fov = 55.0
	if suave and cam.global_position.distance_to(quiere) < 200.0:
		quiere = cam.global_position.lerp(quiere, 1.0 - exp(-6.0 * delta))
	cam.global_position = quiere
	if quiere.distance_to(mira) > 0.05:
		var U2 := _arriba(quiere)
		if absf((mira - quiere).normalized().dot(U2)) > 0.995:
			U2 = -cam.global_basis.z
		cam.look_at(mira, U2)
	cam.fov = lerpf(cam.fov, fov, 1.0 - exp(-5.0 * delta)) if suave else fov


func _centro_grupo(defecto: Vector3) -> Vector3:
	var lista := _pilotos()
	if lista.is_empty():
		return defecto
	var c := Vector3.ZERO
	var n := 0
	for r in lista.slice(0, 3):
		c += (r["sp"] as Node3D).global_position
		n += 1
	return c / float(n)


func _camara_dron(delta: float) -> void:
	var lista := _pilotos()
	if lista.is_empty():
		_coloca(_cam_dron, "panorama", "", delta, true)
	else:
		_coloca(_cam_dron, "dron", str(lista[0]["id"]), delta, true)


func _camara_bordo(delta: float) -> void:
	var lista := _pilotos()
	if lista.is_empty():
		var s := fposmod(_t * 26.0 + float(_e["L"]) * 0.5, float(_e["L"]))
		_cam_bordo.global_position = _cc.en_pista(_e, s, 0.0, 2.2)
		_cam_bordo.look_at(_cc.en_pista(_e, s + 40.0, 0.0, 1.5), _arriba(_cam_bordo.global_position))
	else:
		_coloca(_cam_bordo, "bordo", str(lista[0]["id"]), delta, false)


# ------------------------------------------------------------
#  Rotulos
# ------------------------------------------------------------

func _caja(color_borde: Color, fondo: Color = Color(0.03, 0.04, 0.07, 0.82)) -> StyleBoxFlat:
	var e := StyleBoxFlat.new()
	e.bg_color = fondo
	e.border_color = color_borde
	e.border_width_left = 6
	e.set_content_margin_all(10)
	e.content_margin_left = 16
	return e


func _texto(padre: Control, tam: int, color: Color = Color(1, 1, 1)) -> Label:
	var l := Label.new()
	l.add_theme_font_size_override("font_size", tam)
	l.add_theme_color_override("font_color", color)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
	l.add_theme_constant_override("outline_size", 4)
	padre.add_child(l)
	return l


func _monta_rotulos() -> void:
	_ui = Control.new()
	_ui.name = "Rotulos"
	_ui.size = Vector2(TAM_PROGRAMA)
	_ui.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vp_programa.add_child(_ui)
	# Mosca: EN DIRECTO y el circuito.
	var marca := PanelContainer.new()
	marca.add_theme_stylebox_override("panel", _caja(Color(0.95, 0.15, 0.2)))
	marca.position = Vector2(28, 24)
	_ui.add_child(marca)
	var mv := VBoxContainer.new()
	mv.add_theme_constant_override("separation", 0)
	marca.add_child(mv)
	var directo := _texto(mv, 22, Color(1.0, 0.3, 0.3))
	directo.text = "●  EN DIRECTO  ·  CANAL CARRERAS"
	_marca_txt = _texto(mv, 30)
	# Reloj y vuelta.
	var reloj := PanelContainer.new()
	reloj.add_theme_stylebox_override("panel", _caja(Color(1.0, 0.8, 0.25)))
	reloj.position = Vector2(TAM_PROGRAMA.x - 330, 24)
	reloj.custom_minimum_size = Vector2(300, 0)
	_ui.add_child(reloj)
	_reloj_txt = _texto(reloj, 30, Color(1.0, 0.92, 0.7))
	_reloj_txt.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	# La torre de la clasificacion.
	var torre := PanelContainer.new()
	torre.add_theme_stylebox_override("panel", _caja(Color(0.3, 0.85, 1.0)))
	torre.position = Vector2(28, 132)
	torre.custom_minimum_size = Vector2(360, 0)
	_ui.add_child(torre)
	_torre = VBoxContainer.new()
	_torre.add_theme_constant_override("separation", 2)
	torre.add_child(_torre)
	_torre_tit = _texto(_torre, 18, Color(0.55, 0.9, 1.0))
	# Tercio inferior: la camara y lo que pasa.
	_tercio = PanelContainer.new()
	_tercio.add_theme_stylebox_override("panel", _caja(Color(1.0, 0.55, 0.15)))
	_tercio.position = Vector2(28, TAM_PROGRAMA.y - 128)
	_tercio.custom_minimum_size = Vector2(720, 0)
	_ui.add_child(_tercio)
	var tv := VBoxContainer.new()
	_tercio.add_child(tv)
	_tercio_cam = _texto(tv, 18, Color(1.0, 0.7, 0.4))
	_tercio_txt = _texto(tv, 30)
	# El panel central: apuestas abiertas, resultados, sin carrera.
	_central = PanelContainer.new()
	_central.add_theme_stylebox_override("panel", _caja(Color(1.0, 0.8, 0.25), Color(0.02, 0.03, 0.05, 0.86)))
	_central.position = Vector2(TAM_PROGRAMA.x - 560, 120)
	_central.custom_minimum_size = Vector2(530, 0)
	_ui.add_child(_central)
	_central_txt = RichTextLabel.new()
	_central_txt.bbcode_enabled = true
	_central_txt.fit_content = true
	_central_txt.scroll_active = false
	_central_txt.custom_minimum_size = Vector2(510, 0)
	_central_txt.add_theme_font_size_override("normal_font_size", 22)
	_central_txt.add_theme_font_size_override("bold_font_size", 30)
	_central.add_child(_central_txt)
	# Los que cobran.
	_premio = PanelContainer.new()
	_premio.add_theme_stylebox_override("panel", _caja(Color(0.4, 1.0, 0.5), Color(0.02, 0.08, 0.04, 0.9)))
	_premio.position = Vector2(TAM_PROGRAMA.x * 0.5 - 380, TAM_PROGRAMA.y * 0.5 - 70)
	_premio.custom_minimum_size = Vector2(760, 0)
	_premio.visible = false
	_ui.add_child(_premio)
	_premio_txt = _texto(_premio, 32, Color(0.85, 1.0, 0.85))
	_premio_txt.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_premio_txt.custom_minimum_size = Vector2(730, 0)
	_premio_txt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER


func _lanza_tercio(t: String) -> void:
	_tercio_txt.text = t
	_tercio_t = 5.0


static func tiempo(s: float) -> String:
	if s <= 0.0:
		return "--"
	var m := int(s / 60.0)
	var r := s - m * 60.0
	return ("%d:%04.1f" % [m, r]) if m > 0 else ("%.1f s" % r)


func _rotulos(delta: float) -> void:
	var est := sesion_actual()
	var fase := str(est.get("estado", ""))
	_marca_txt.text = tr("%s  ·  %s") % [_nombre_circuito if _nombre_circuito != "" else "Sin señal", _nombre_planeta]
	# Reloj.
	if fase == "corriendo":
		var lider := 0
		for p in est.get("pilotos", []):
			if int(p[7]) == 1:
				lider = int(p[6])
		_reloj_txt.text = tr("VUELTA %d/%d   %s") % [mini(lider + 1, int(est.get("vueltas", 1))), int(est.get("vueltas", 1)),
			tiempo(float(est.get("reloj", 0)) / 1000.0)]
	elif fase == "salida":
		_reloj_txt.text = tr("SALIDA EN %d") % int(ceil(float(est.get("quedan", 0)) / 1000.0))
	elif fase == "inscripcion":
		_reloj_txt.text = tr("APUESTAS: %d s") % int(ceil(float(est.get("quedan", 0)) / 1000.0))
	else:
		_reloj_txt.text = Time.get_time_string_from_system().substr(0, 5)
	# Tercio: el rotulo de la camara siempre que haya carrera; la linea de lo que pasa, unos segundos.
	_tercio_t -= delta
	if _tercio_t <= 0.0 and _tercio_txt.text != "":
		_tercio_txt.text = ""
	_tercio_txt.visible = _tercio_txt.text != ""
	_tercio.visible = fase in ["corriendo", "salida", "inscripcion"] or _tercio_txt.text != ""
	if _premio_t > 0.0:
		_premio_t -= delta
		if _premio_t <= 0.0:
			_premio.visible = false
	# Lo demas cambia despacio: cuatro veces por segundo.
	_rotulos_t -= delta
	if _rotulos_t > 0.0:
		return
	_rotulos_t = 0.25
	# Torre.
	for h in _torre.get_children():
		if h != _torre_tit:
			h.queue_free()
	var filas: Array = (est.get("pilotos", []) as Array).duplicate()
	filas.sort_custom(func(a, b): return int(a[7]) < int(b[7]))
	var cuotas: Dictionary = _cuotas.get(_circ_id, {})
	_torre.get_parent().visible = not filas.is_empty()
	_torre_tit.text = "CUOTAS  (gana el que paga)" if fase == "inscripcion" else "CLASIFICACIÓN"
	var d_lider := float(filas[0][3]) if not filas.is_empty() else 0.0
	var v_lider := maxf(float(filas[0][5]) if not filas.is_empty() else 30.0, 20.0)
	for p in filas.slice(0, 8):
		var l := _texto(_torre, 22, Color(0.6, 1.0, 0.7) if int(p[2]) == 1 else Color(1, 1, 1))
		var extra := ""
		if fase == "inscripcion":
			extra = "x%.1f" % float(cuotas.get(str(p[0]), 0.0))
		elif str(p[8]) == "fin":
			extra = tiempo(float(p[9]))
		elif str(p[8]) in ["fuera", "descalificado"]:
			extra = "FUERA"
		elif int(p[7]) == 1:
			extra = "LÍDER"
		else:
			extra = tr("+%.1f") % ((d_lider - float(p[3])) / v_lider)
		l.text = "%d  %-16s %8s" % [int(p[7]), str(p[1]).substr(0, 16), extra]
	# Central.
	var t := ""
	if fase == "inscripcion":
		t = tr("[b]APUESTAS ABIERTAS[/b]\nSale en [color=#ffd36a]%d s[/color]  ·  bolsa %d CR\nApuesta en las máquinas de la cantina.") % [
			int(ceil(float(est.get("quedan", 0)) / 1000.0)), int(est.get("bolsa", 0))]
	elif fase == "" and not _fin.is_empty() and _ahora() - float(_fin["t"]) < RESULTADOS_S and str(_fin.get("circuitoId", "")) == _circ_id:
		t = "[b]RESULTADOS[/b]\n"
		for r in (_fin.get("resultados", []) as Array).slice(0, 6):
			var tt := tiempo(float(r.get("tiempo", 0))) if str(r.get("estado", "")) == "fin" else "—"
			t += tr("%d. %s   %s%s\n") % [int(r.get("pos", 0)), str(r.get("nombre", "")), tt,
				(tr("   [color=#ffd36a]%d CR[/color]") % int(r.get("premio", 0))) if int(r.get("premio", 0)) > 0 else ""]
	elif fase == "" or fase == "fin":
		t = "[b]PRÓXIMA CARRERA[/b]\nLa casa abre otra en breve. ¡Ve preparando las apuestas!\n"
		var recs: Dictionary = (_e.get("datos", {}) as Dictionary).get("records", {}) if not _e.is_empty() else {}
		var rv: Dictionary = recs.get("vuelta", {})
		if not rv.is_empty():
			t += tr("Récord de vuelta: %s (%s)") % [tiempo(float(rv.get("t", 0))), str(rv.get("nombre", ""))]
	_central_txt.text = t
	_central.visible = t != ""
