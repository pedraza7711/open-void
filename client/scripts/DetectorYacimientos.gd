extends Node

# ============================================================
#  DETECTOR DE YACIMIENTOS
#
#  Los yacimientos no se ven (ni rotulo, ni marca): hay que buscarlos. Este
#  es el instrumental para hacerlo, de lejos a cerca:
#
#    1. ESCANEO (la tecla del escaneo de largo alcance): sobre un planeta da
#       solo la direccion aproximada del yacimiento mas cercano, respecto al
#       morro, y la distancia en kilometros redondos.
#    2. PITIDO: por debajo de PITIDO_DESDE metros empieza a sonar, cada vez
#       mas rapido segun te acercas. Al entrar en la zona suena un aviso doble
#       y se calla (para minar en paz).
#    3. RADAR: por debajo de RADAR_DESDE metros el radar atmosferico lo pinta
#       (AtmosphereRadar lee `en_radar`).
#    4. El visor TERMICO de la cabina resalta las vetas (vision_cristal).
#
#  Solo pilotando: a pie, en un hangar o en una estacion no suena. Montado
#  en el SPEEDER si (grupo speeder_montado): funciona igual, desde el.
#  Los yacimientos llegan en los datos del planeta y cambian con
#  s_yacimientos (NetworkManager.get_deposits_for_planet).
#
#  BALIZAS: los yacimientos que el piloto ya sondeo con el speeder
#  (NetworkManager.sondeos, server/prospeccion.js) se marcan con una columna
#  de luz del color del mineral, visible de lejos, para volver con la nave.
# ============================================================

const PITIDO_DESDE := 2000.0
const RADAR_DESDE := 600.0
const INTERVALO_LEJOS := 1.6     # s entre pitidos al empezar a oirlo
const INTERVALO_CERCA := 0.16    # s entre pitidos al borde de la zona
const ALTURA_MAX := 2500.0       # m sobre el suelo: mas alto no detecta nada
const MUESTRAS := 22050

var main: Node = null
## Multiplica las dos distancias: los muebles de puente fabricados de la nave
## lo suben hasta un 15 % (server/deco_mejoras.js). Lo pone MainManager.
var alcance := 1.0

## Para los radares: [{x, y, dist, pos, mineral, marino}]: `x`,`y` en metros sobre el
## plano local (a la derecha, hacia el morro) y `pos` el centro en el mundo.
## Solo los que estan a menos de RADAR_DESDE.
var en_radar: Array = []
## El yacimiento en cuya zona esta la nave ({} si ninguno).
var dentro: Dictionary = {}
## Distancia al borde del mas cercano (INF si no hay).
var distancia := INF

var _pitido: AudioStreamPlayer
var _aviso: AudioStreamPlayer
var _hasta_pitido := 0.0
var _dentro_id := ""
var _balizas: Node3D = null
var _baliza_nodos: Dictionary = {}     # id -> MeshInstance3D

const BALIZA_ALTO := 260.0
const BALIZA_VER := 25000.0
const COLOR_MINERAL := {
	"Feldespato": Color(1.0, 0.65, 0.3), "Corindón": Color(0.75, 0.8, 0.9), "Piroxeno": Color(0.8, 0.5, 1.0),
	"Agua Pesada": Color(0.5, 0.85, 1.0), "Salmuera": Color(1.0, 0.85, 0.9), "Cristal Abisal": Color(0.4, 1.0, 0.8),
	"Clatrato de Gas": Color(1.0, 0.6, 0.45),
}


func _ready() -> void:
	name = "DetectorYacimientos"
	_pitido = AudioStreamPlayer.new()
	_pitido.stream = _tono([1320.0], 0.07)
	_pitido.volume_db = -10.0
	add_child(_pitido)
	_aviso = AudioStreamPlayer.new()
	_aviso.stream = _tono([990.0, 1480.0], 0.11)
	_aviso.volume_db = -8.0
	add_child(_aviso)


## Un pitido sintetizado: uno o varios tonos seguidos, con ataque y caida
## cortos para que no chasquee.
func _tono(frecuencias: Array, dur: float) -> AudioStreamWAV:
	var datos := PackedByteArray()
	var n := int(dur * MUESTRAS)
	for f in frecuencias:
		for i in n:
			var t := float(i) / MUESTRAS
			var env := minf(1.0, float(i) / (0.005 * MUESTRAS)) * minf(1.0, float(n - i) / (0.02 * MUESTRAS))
			var v := sin(TAU * float(f) * t) * 0.6 + sin(TAU * float(f) * 2.0 * t) * 0.15
			var s := int(clampf(v * env, -1.0, 1.0) * 30000.0)
			datos.append(s & 0xFF)
			datos.append((s >> 8) & 0xFF)
		for i in int(0.03 * MUESTRAS):
			datos.append(0)
			datos.append(0)
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = MUESTRAS
	w.stereo = false
	w.data = datos
	return w


## El speeder montado, si se va en el (y entonces se detecta desde el).
func _speeder() -> Node3D:
	var sp := get_tree().get_first_node_in_group("speeder_montado") as Node3D
	return sp if sp != null and is_instance_valid(sp) else null


## Desde donde se detecta: el speeder montado o la nave.
func _fuente() -> Node3D:
	var sp := _speeder()
	return sp if sp != null else main.local_ship_node


func _pilotando() -> bool:
	if main == null or main.local_ship_node == null or not is_instance_valid(main.local_ship_node):
		return false
	if _speeder() != null:
		return true
	if main.current_hangar_node != null or main.estacion_sesion != null:
		return false
	if main.modo_a_pie != null and main.modo_a_pie.has_method("a_pie") and main.modo_a_pie.a_pie():
		return false
	return true


func _planeta_cerca(pos: Vector3) -> Node3D:
	var mejor: Node3D = null
	var md := INF
	for n in main.active_ships.values():
		if not is_instance_valid(n) or str(n.get("entity_type")) != "planet":
			continue
		var d: float = n.global_position.distance_to(pos) - float(n.planet_radius)
		if d < md:
			md = d
			mejor = n
	return mejor if md < Ajustes.f("detector_altura", ALTURA_MAX) + 1500.0 else null


## El yacimiento mas cercano: {dep, dist (al borde), x, y} en el plano local.
func _cercanos(nave: Node3D) -> Array:
	var out := []
	var planeta := _planeta_cerca(nave.global_position)
	if planeta == null:
		return out
	var red := get_node_or_null("/root/NetworkManager")
	if red == null:
		return out
	var centro := planeta.global_position
	var pos := nave.global_position
	var arriba := (pos - centro).normalized()
	var morro: Vector3 = nave.morro_mundo() if nave.has_method("morro_mundo") and nave == _speeder() \
		else nave.global_transform.basis.z
	morro = morro - arriba * morro.dot(arriba)
	if morro.length_squared() < 0.000001:
		var semilla := Vector3.UP if absf(arriba.y) < 0.9 else Vector3.RIGHT
		morro = semilla - arriba * semilla.dot(arriba)
	morro = morro.normalized()
	var derecha := morro.cross(arriba).normalized()   # mismo criterio que el radar
	var r := float(planeta.planet_radius)
	for d in red.get_deposits_for_planet(str(planeta.player_id)):
		if not (d is Dictionary):
			continue
		var n := Vector3(float(d.get("nx", 0)), float(d.get("ny", 0)), float(d.get("nz", 0))).normalized()
		var arco := acos(clampf(n.dot(arriba), -1.0, 1.0)) * r
		var v := centro + n * r - pos
		var vh := v - arriba * v.dot(arriba)
		out.append({"dep": d, "dist": arco - float(d.get("radius", 350.0)), "arco": arco,
			"x": vh.dot(derecha), "y": vh.dot(morro), "pos": centro + n * r})
	out.sort_custom(func(a, b): return a["dist"] < b["dist"])
	return out


func _process(delta: float) -> void:
	en_radar = []
	dentro = {}
	distancia = INF
	_pinta_balizas()
	if not _pilotando():
		_dentro_id = ""
		return
	var nave: Node3D = _fuente()
	var alt := float(nave.get("altitude")) if nave.get("altitude") != null else 0.0
	if alt > Ajustes.f("detector_altura", ALTURA_MAX):
		_dentro_id = ""
		return
	var lista := _cercanos(nave)
	if lista.is_empty():
		_dentro_id = ""
		return
	var c: Dictionary = lista[0]
	distancia = float(c["dist"])
	for x in lista:
		if float(x["arco"]) < Ajustes.f("detector_radar_desde", RADAR_DESDE) * alcance + float(x["dep"].get("radius", 350.0)):
			en_radar.append({"x": x["x"], "y": x["y"], "dist": x["arco"], "pos": x["pos"],
				"mineral": str(x["dep"].get("oreType", "")), "marino": bool(x["dep"].get("marino", false))})

	if distancia <= 0.0:
		dentro = c["dep"]
		var id := str(dentro.get("id", ""))
		if id != _dentro_id:
			_dentro_id = id
			_aviso.play()
			if main.has_method("avisa"):
				if bool(dentro.get("marino", false)):
					main.avisa(tr("🌊 Sobre un yacimiento submarino: %s (×%s, %d m de fondo). Amariza para minar.") % [
						str(dentro.get("name", "")), str(dentro.get("richness", "")), int(dentro.get("profundidad", 0))])
				elif _speeder() != null:
					main.avisa(tr("⛏️ En la zona de %s (×%s): para casi del todo para clavar la sonda.") % [
						str(dentro.get("name", "")), str(dentro.get("richness", ""))])
				else:
					main.avisa(tr("⛏️ Sobre un yacimiento: %s (×%s)") % [str(dentro.get("name", "")),
						str(dentro.get("richness", ""))])
		return
	_dentro_id = ""
	if distancia > Ajustes.f("detector_pitido_desde", PITIDO_DESDE) * alcance:
		_hasta_pitido = 0.0
		return
	_hasta_pitido -= delta
	if _hasta_pitido <= 0.0:
		var k := clampf(distancia / (Ajustes.f("detector_pitido_desde", PITIDO_DESDE) * alcance), 0.0, 1.0)
		_hasta_pitido = lerpf(Ajustes.f("detector_ritmo_cerca", INTERVALO_CERCA), Ajustes.f("detector_ritmo_lejos", INTERVALO_LEJOS), k * k)
		_pitido.pitch_scale = lerpf(1.25, 1.0, k)
		_pitido.play()


## El escaneo sobre un planeta: direccion aproximada del mas cercano.
## Devuelve el texto, o "" si no hay planeta debajo.
func escaneo() -> String:
	if not _pilotando():
		return ""
	var lista := _cercanos(_fuente())
	if lista.is_empty():
		return ""
	var c: Dictionary = lista[0]
	var marino := bool(c["dep"].get("marino", false))
	if float(c["dist"]) <= 0.0:
		if marino:
			return "📡 Firma química intensa bajo el agua: estás encima del yacimiento"
		return "📡 Firma mineral intensa: estás encima del yacimiento"
	var ang := atan2(float(c["x"]), float(c["y"]))   # 0 delante, + a la derecha
	var sectores := ["delante", "delante a la derecha", "a la derecha", "detrás a la derecha",
		"detrás", "detrás a la izquierda", "a la izquierda", "delante a la izquierda"]
	var i := int(round(fposmod(ang, TAU) / (TAU / 8.0))) % 8
	var km := maxf(1.0, round(float(c["arco"]) / 1000.0))
	if marino:
		return tr("📡 Firma química submarina %s, a unos %d km") % [tr(sectores[i]), int(km)]
	return tr("📡 Firma mineral débil %s, a unos %d km") % [tr(sectores[i]), int(km)]


## Para el visor termico (vision_cristal): el centro del planeta de debajo y
## sus yacimientos como vec4 (direccion, radio angular). Sin planeta, vacio.
func vetas_termica() -> Dictionary:
	if main == null or main.local_ship_node == null or not is_instance_valid(main.local_ship_node):
		return {}
	var planeta := _planeta_cerca(main.local_ship_node.global_position)
	var red := get_node_or_null("/root/NetworkManager")
	if planeta == null or red == null:
		return {}
	var r := float(planeta.planet_radius)
	# El shader solo tiene sitio para cuatro: los mas cercanos, que con los
	# del mar ya hay mas de cuatro por planeta.
	var arriba: Vector3 = (main.local_ship_node.global_position - planeta.global_position).normalized()
	var todas: Array = []
	for d in red.get_deposits_for_planet(str(planeta.player_id)):
		if not (d is Dictionary):
			continue
		var n := Vector3(float(d.get("nx", 0)), float(d.get("ny", 0)), float(d.get("nz", 0))).normalized()
		todas.append(Vector4(n.x, n.y, n.z, float(d.get("radius", 350.0)) / r))
	todas.sort_custom(func(a, b): return Vector3(a.x, a.y, a.z).dot(arriba) > Vector3(b.x, b.y, b.z).dot(arriba))
	var lista: Array = todas.slice(0, 4)
	while lista.size() < 4:
		lista.append(Vector4.ZERO)
	return {"centro": planeta.global_position, "vetas": lista}


# ------------------------------------------------------------
#  Balizas de lo sondeado
# ------------------------------------------------------------

func _pinta_balizas() -> void:
	var red := get_node_or_null("/root/NetworkManager")
	if main == null or red == null:
		return
	var cam := get_viewport().get_camera_3d()
	if _balizas == null:
		_balizas = Node3D.new()
		_balizas.name = "BalizasProspeccion"
		_balizas.top_level = true
		add_child(_balizas)
	var quiero := {}
	var sondeos: Dictionary = red.sondeos if red.get("sondeos") is Dictionary else {}
	for id in sondeos:
		var b: Dictionary = sondeos[id]
		var planeta: Node3D = null
		for n in main.active_ships.values():
			if is_instance_valid(n) and str(n.get("entity_type")) == "planet" and str(n.get("player_id")) == str(b.get("planetId", "")):
				planeta = n
				break
		if planeta == null:
			continue
		var d := Vector3(float(b.get("nx", 0)), float(b.get("ny", 0)), float(b.get("nz", 0))).normalized()
		var r := PatchTerrainB.surface_radius(d, float(planeta.planet_radius), float(planeta.get("terrain_seed")),
			float(planeta.get("sea_level")))
		var base := planeta.global_position + d * r
		if cam != null and cam.global_position.distance_to(base) > BALIZA_VER:
			continue
		quiero[id] = true
		var m: MeshInstance3D = _baliza_nodos.get(id)
		if m == null or not is_instance_valid(m):
			m = _nueva_baliza(str(b.get("ore", "")))
			_balizas.add_child(m)
			_baliza_nodos[id] = m
		var arriba := d
		var x := arriba.cross(Vector3.RIGHT if absf(arriba.x) < 0.9 else Vector3.FORWARD).normalized()
		m.global_transform = Transform3D(Basis(x, arriba, x.cross(arriba)), base + arriba * BALIZA_ALTO * 0.5)
	for id in _baliza_nodos.keys():
		if not quiero.has(id):
			var m2: Node = _baliza_nodos[id]
			if is_instance_valid(m2):
				m2.queue_free()
			_baliza_nodos.erase(id)


const PatchTerrainB = preload("res://scripts/PlanetTerrain.gd")

func _nueva_baliza(mineral: String) -> MeshInstance3D:
	var c: Color = COLOR_MINERAL.get(mineral, Color(0.6, 1.0, 0.7))
	var cil := CylinderMesh.new()
	cil.top_radius = 1.5
	cil.bottom_radius = 4.0
	cil.height = BALIZA_ALTO
	cil.radial_segments = 12
	cil.cap_top = false
	cil.cap_bottom = false
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.albedo_color = Color(c.r, c.g, c.b, 0.55)
	mat.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_ALPHA
	mat.distance_fade_min_distance = 8.0
	mat.distance_fade_max_distance = 40.0
	var mi := MeshInstance3D.new()
	mi.name = "Baliza_" + mineral
	mi.mesh = cil
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.extra_cull_margin = 500.0
	# Nucleo: un hilo mas fino y mas intenso dentro, que se lee de lejos.
	var nucleo := MeshInstance3D.new()
	var cn := CylinderMesh.new()
	cn.top_radius = 0.35
	cn.bottom_radius = 0.8
	cn.height = BALIZA_ALTO
	cn.radial_segments = 8
	cn.cap_top = false
	cn.cap_bottom = false
	nucleo.mesh = cn
	var mn := mat.duplicate() as StandardMaterial3D
	mn.albedo_color = Color(minf(c.r * 1.6, 1.0), minf(c.g * 1.6, 1.0), minf(c.b * 1.6, 1.0), 0.9)
	nucleo.material_override = mn
	nucleo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.add_child(nucleo)
	return mi
