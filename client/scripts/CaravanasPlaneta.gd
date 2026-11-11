extends Node3D
## LAS CARAVANAS DE UN PLANETA (24/10/2026): trenes de carga de repulsion, tractores de orugas con
## trineos, rovers y carros de colono que van de pueblo en pueblo por los caminos (CaminosPlaneta.gd).
##
## No se simulan: cada ruta tiene un HORARIO (server/caravanas.js) y una caravana que salio en t0
## esta, en el instante t del reloj del servidor, donde la deja su perfil de velocidad. Asi todos los
## pilotos ven la misma caravana en el mismo sitio sin que viaje nada por la red. OJO PARIDAD: la
## cuenta (hash, periodo, salidas, perfil de curvas) es la de caravanas.js; la comprueba
## client/tests/caravanas_paridad.gd contra server/tests/caravanas_paridad.js.
##
## Solo se montan las que pasan a menos de VER de la camara. Lo unico local es la ESQUIVA: si el
## jugador (a pie, en speeder o con la nave posada) esta en su linea, la caravana se aparta de lado y
## frena un poco (`retraso`), y luego vuelve a su sitio. Salen en el radar (grupo caravanas_planeta,
## `en_radar`) y se apagan con el trafico de F10 (Engine meta "trafico_ambiental").
## Tambien el CARGUERO: de la ciudad a cada asentamiento, una nave de carga volando bajo.
## SIN_CARAVANAS=1 no monta nada.

const PUEBLO := preload("res://scripts/PuebloDesierto.gd")
const TRAFICO := preload("res://scripts/TraficoAmbiental.gd")

# --- Lo mismo que server/caravanas.js ---
const ESPERA := 40.0
const PERIODO := Vector2(900.0, 1700.0)
const VEL := Vector2(11.0, 18.0)
const FACTOR_CURVA_MIN := 0.4
const TIPOS := {
	"tierra": ["tren", "tren", "rover", "colono"],
	"grava": ["tren", "rover", "rover", "colono"],
	"nieve": ["trineo", "trineo", "rover"],
	"roca": ["rover", "rover", "tren"],
}

const VER := 4200.0              # m: se montan a menos de esto de la camara
const QUITA := 5000.0
const REPASO := 0.5              # s entre repasos de que caravanas hay
const RADAR := 6000.0
const ESQUIVA_MIRA := 40.0
const ESQUIVA_MAX := 6.5
const ESQUIVA_LATERAL := 3.0
const RETRASO_MAX := 45.0
# Las piezas y sus distancias de enganche (m entre el centro de una y el de la siguiente).
const PIEZAS := {
	"tren": {"cabeza": "cm_tractor", "remolque": ["cm_remolque_a", "cm_remolque_b"], "hueco": [7.45, 7.45], "flota": 0.0},
	"trineo": {"cabeza": "cm_oruga", "remolque": ["cm_trineo"], "hueco": [6.05, 6.3], "flota": 0.0},
	"rover": {"cabeza": "cm_rover", "remolque": [], "hueco": [0.0, 0.0], "flota": 0.0},
	"colono": {"cabeza": "cm_colono", "remolque": [], "hueco": [0.0, 0.0], "flota": 0.0},
}
const FLOTAN := ["cm_tractor", "cm_remolque_a", "cm_remolque_b", "cm_colono"]
# Carguero (TraficoAmbiental.gd): de la ciudad a los asentamientos.
const CARGUERO_PERIODO := Vector2(1500.0, 2600.0)
const CARGUERO_VEL := 85.0
const CARGUERO_ALTO := 160.0
const CARGUERO_VER := 9000.0

var planet_id := ""
var planet_radius := 7000.0
var caminos: Node = null          # CaminosPlaneta del mismo planeta
var main: Node = null             # MainManager (la nave local para el radar)

## Para el radar: [{x, y, dist, tipo}] sobre el plano local de la nave (derecha, morro).
var en_radar: Array = []

var _apagado := OS.get_environment("SIN_CARAVANAS") == "1"
var _rutas: Array = []            # rutas preparadas (ver _prepara)
var _vis: Dictionary = {}         # clave "k:j" -> {nodos: [MeshInstance3D], salida, ruta, off, off_v, retraso, h: []}
var _repaso := 0.0
var _activas: Array = []          # [{ruta, salida, clave}] que pasan cerca
var _cargueros: Dictionary = {}   # clave -> {nodo, ...}
var _plantilla_carguero: Node3D = null


func _ready() -> void:
	add_to_group("caravanas_planeta")
	if caminos and caminos.has_signal("red_lista"):
		caminos.red_lista.connect(_al_llegar_red)
		if not caminos.red.is_empty():
			_al_llegar_red()


func _al_llegar_red() -> void:
	_borra_todo()
	_rutas.clear()
	var red: Dictionary = caminos.red
	var rutas: Array = red.get("rutas", [])
	for k in rutas.size():
		_rutas.append(prepara(red, k, planet_id, planet_radius))


# ------------------------------------------------------------ la cuenta (paridad con caravanas.js)

static func hash32(txt: String) -> int:
	var h := 2166136261
	for i in txt.length():
		h ^= txt.unicode_at(i)
		h = (h * 16777619) & 0xFFFFFFFF
	return h


static func puntos_ruta(red: Dictionary, ruta: Dictionary) -> Array:
	var out: Array = []
	for par in ruta.get("tramos", []):
		var pts: Array = red["tramos"][int(par[0])]["pts"]
		var lista: Array = pts if int(par[1]) > 0 else pts.duplicate()
		if int(par[1]) < 0:
			lista.reverse()
		for i in range(1 if not out.is_empty() else 0, lista.size()):
			var q: Array = lista[i]
			out.append(Vector3(float(q[0]), float(q[1]), float(q[2])))
	return out


static func prepara(red: Dictionary, k: int, planeta_id: String, R: float) -> Dictionary:
	var ruta: Dictionary = red["rutas"][k]
	var pts: Array = puntos_ruta(red, ruta)
	var n := pts.size()
	var s := PackedFloat64Array()
	var tu := PackedFloat64Array()
	var f := PackedFloat64Array()
	s.resize(n)
	tu.resize(n)
	f.resize(maxi(0, n - 1))
	for i in n - 1:
		var peor := 1.0
		for j in [i, i + 1]:
			if j < 1 or j > n - 2:
				continue
			var a: Vector3 = pts[j] - pts[j - 1]
			var b: Vector3 = pts[j + 1] - pts[j]
			var la := a.length()
			var lb := b.length()
			if la <= 0.0 or lb <= 0.0:
				continue
			var c := a.dot(b) / (la * lb)
			var x := clampf((c - 0.82) / 0.18, 0.0, 1.0)
			peor = minf(peor, FACTOR_CURVA_MIN + (1.0 - FACTOR_CURVA_MIN) * x * x)
		f[i] = peor
		var L := acos(clampf((pts[i] as Vector3).dot(pts[i + 1]), -1.0, 1.0)) * R
		s[i + 1] = s[i] + L
		tu[i + 1] = tu[i] + L / peor
	var nodos: Array = red["nodos"]
	var h := hash32(planeta_id + ":ruta:" + str(nodos[int(ruta["a"])]["id"]) + ">" + str(nodos[int(ruta["b"])]["id"]))
	var periodo := PERIODO.x + float(h % 1000) / 1000.0 * (PERIODO.y - PERIODO.x)
	var firme := str(red["tramos"][int(ruta["tramos"][0][0])].get("firme", "tierra"))
	return {"k": k, "pts": pts, "s": s, "tu": tu, "f": f, "largo": s[n - 1] if n else 0.0,
		"tuTotal": tu[n - 1] if n else 0.0, "h": h, "periodo": periodo, "firme": firme}


static func salida(P: Dictionary, j: int) -> Dictionary:
	var h := hash32(str(P["h"]) + ":" + str(j))
	var periodo: float = P["periodo"]
	var t0 := j * periodo + float(h % 1000) / 1000.0 * 0.35 * periodo
	var vel := VEL.x + float((h >> 10) % 1000) / 1000.0 * (VEL.y - VEL.x)
	var tipos: Array = TIPOS.get(str(P["firme"]), TIPOS["tierra"])
	var tipo: String = tipos[(h >> 4) % tipos.size()]
	var rem := 0
	if tipo == "tren":
		rem = 2 + ((h >> 20) % 2)
	elif tipo == "trineo":
		rem = 1 + ((h >> 20) % 2)
	return {"j": j, "t0": t0, "vel": vel, "tipo": tipo, "sentido": 1 if (h >> 3) & 1 else -1,
		"remolques": rem, "dur": ESPERA * 2.0 + float(P["tuTotal"]) / vel, "h": h}


static func estado(P: Dictionary, c: Dictionary, t: float) -> Dictionary:
	var dt: float = t - float(c["t0"])
	if dt < 0.0 or dt > float(c["dur"]):
		return {}
	var fase := "marcha"
	var u: float
	var tu_total: float = P["tuTotal"]
	if dt < ESPERA:
		u = 0.0
		fase = "sale"
	elif dt > float(c["dur"]) - ESPERA:
		u = tu_total
		fase = "llega"
	else:
		u = (dt - ESPERA) * float(c["vel"])
	if int(c["sentido"]) < 0:
		u = tu_total - u
	var tu: PackedFloat64Array = P["tu"]
	var lo := 0
	var hi := tu.size() - 1
	while hi - lo > 1:
		var m := (lo + hi) >> 1
		if tu[m] <= u:
			lo = m
		else:
			hi = m
	var seg := tu[hi] - tu[lo]
	var a := clampf((u - tu[lo]) / seg, 0.0, 1.0) if seg > 0.0 else 0.0
	var ss: PackedFloat64Array = P["s"]
	var s := ss[lo] + (ss[hi] - ss[lo]) * a
	var largo: float = P["largo"]
	var recorrido := s if int(c["sentido"]) > 0 else largo - s
	var ff: PackedFloat64Array = P["f"]
	var v := float(c["vel"]) * ff[mini(lo, ff.size() - 1)] if fase == "marcha" and ff.size() > 0 else 0.0
	return {"s": s, "recorrido": recorrido, "i": lo, "a": a, "fase": fase, "v": v}


static func activas(P: Dictionary, t: float) -> Array:
	var out: Array = []
	var periodo: float = P["periodo"]
	var dur_max := ESPERA * 2.0 + float(P["tuTotal"]) / VEL.x
	var j1 := int(floor(t / periodo))
	var j0 := int(floor((t - dur_max) / periodo)) - 1
	for j in range(j0, j1 + 1):
		var c := salida(P, j)
		var e := estado(P, c, t)
		if not e.is_empty():
			out.append({"salida": c, "estado": e})
	return out


## Si es >= 0, la hora que manda (s): la pone el modo director al reproducir una animatica con
## escenario "reloj", para que manadas y caravanas hagan lo mismo en la previa y en el render
## (que va mas despacio que el reloj de verdad).
static var reloj_fijo := -1.0


## El reloj del servidor, en segundos.
static func ahora() -> float:
	if reloj_fijo >= 0.0:
		return reloj_fijo
	var net = Engine.get_main_loop().root.get_node_or_null("/root/NetworkManager") if Engine.get_main_loop() else null
	var desfase := float(net.get("reloj_servidor_ms")) if net != null else 0.0
	return (Time.get_unix_time_from_system() * 1000.0 + desfase) / 1000.0


# ------------------------------------------------------------ por la ruta

## La direccion y el rumbo (hacia donde AVANZA la caravana) a `r` m recorridos por la ruta P en
## su `sentido`. Fuera de la ruta (los remolques al salir) sigue en linea recta.
func _en_ruta(P: Dictionary, sentido: int, r: float) -> Array:
	var largo: float = P["largo"]
	var s := r if sentido > 0 else largo - r
	var pts: Array = P["pts"]
	var ss: PackedFloat64Array = P["s"]
	var n := pts.size()
	var extra := 0.0
	if s < 0.0:
		extra = s
		s = 0.0
	elif s > largo:
		extra = s - largo
		s = largo
	var lo := 0
	var hi := n - 1
	while hi - lo > 1:
		var m := (lo + hi) >> 1
		if ss[m] <= s:
			lo = m
		else:
			hi = m
	var seg := ss[hi] - ss[lo]
	var a := (s - ss[lo]) / seg if seg > 0.0 else 0.0
	var pa: Vector3 = pts[lo]
	var pb: Vector3 = pts[hi]
	var d := pa.lerp(pb, a).normalized()
	var tg := (pb - pa)
	tg = (tg - d * tg.dot(d)).normalized()
	if extra != 0.0:
		d = (d + tg * (extra / planet_radius)).normalized()
	if sentido < 0:
		tg = -tg
	return [d, tg]


# ------------------------------------------------------------ cada fotograma

func _process(delta: float) -> void:
	en_radar = []
	if _apagado or _rutas.is_empty():
		return
	if not bool(Engine.get_meta("trafico_ambiental", true)):
		_borra_todo()
		return
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var cam_l := to_local(cam.global_position)
	var alt := cam_l.length() - planet_radius
	if alt > 30000.0:
		_borra_todo()
		return
	var t := ahora()
	_repaso -= delta
	if _repaso <= 0.0:
		_repaso = REPASO
		_repasa(t, cam_l)
	var vistas := {}
	for x in _activas:
		var clave: String = x["clave"]
		var P: Dictionary = _rutas[int(x["ruta"])]
		var c: Dictionary = x["salida"]
		var e := estado(P, c, t)
		if e.is_empty():
			continue
		var g: Dictionary = _vis.get(clave, {})
		if g.is_empty():
			g = _crea(clave, c, int(x["ruta"]))
			_vis[clave] = g
		vistas[clave] = true
		_mueve(g, P, c, e, delta, cam_l)
	for clave in _vis.keys():
		if not vistas.has(clave):
			_borra(clave)
	_cargueros_mueve(t, cam_l, delta)
	_radar(t)


func _repasa(t: float, cam_l: Vector3) -> void:
	_activas.clear()
	var cam_d := cam_l.normalized()
	var cos_ver := cos(VER / planet_radius)
	for k in _rutas.size():
		var P: Dictionary = _rutas[k]
		for x in activas(P, t):
			var c: Dictionary = x["salida"]
			var e: Dictionary = x["estado"]
			var d: Vector3 = _en_ruta(P, int(c["sentido"]), float(e["recorrido"]))[0]
			var clave := "%d:%d" % [k, int(c["j"])]
			var cerca := d.dot(cam_d) >= cos_ver
			if cerca or (_vis.has(clave) and d.dot(cam_d) >= cos(QUITA / planet_radius)):
				_activas.append({"ruta": k, "salida": c, "clave": clave})


func _crea(clave: String, c: Dictionary, k: int) -> Dictionary:
	var tipo: String = c["tipo"]
	var def: Dictionary = PIEZAS.get(tipo, PIEZAS["rover"])
	var nombres: Array = [def["cabeza"]]
	var rem: Array = def["remolque"]
	var h: int = c["h"]
	for i in int(c["remolques"]):
		if rem.is_empty():
			break
		nombres.append(rem[(h >> (6 + i)) % rem.size()])
	var nodos: Array = []
	for nm in nombres:
		var mi := MeshInstance3D.new()
		mi.mesh = PUEBLO.malla(nm)
		mi.name = nm
		mi.visibility_range_end = QUITA
		add_child(mi)
		nodos.append(mi)
	(nodos[0] as Node3D).add_to_group("caravana")
	var luz: OmniLight3D = null
	# De noche, faros: una luz delante de la cabeza (no proyecta sombra).
	luz = OmniLight3D.new()
	luz.light_color = Color(1.0, 0.92, 0.75)
	luz.omni_range = 18.0
	luz.light_energy = 0.0
	luz.shadow_enabled = false
	nodos[0].add_child(luz)
	luz.position = Vector3(0.0, 1.6, -6.0)
	return {"nodos": nodos, "nombres": nombres, "ruta": k, "tipo": tipo, "off": 0.0, "off_v": 0.0, "retraso": 0.0,
		"h": [], "luz": luz, "t_suelo": 0.0, "fase": randf() * TAU, "huecos": def["hueco"]}


func _borra(clave: String) -> void:
	var g: Dictionary = _vis.get(clave, {})
	for n in g.get("nodos", []):
		if is_instance_valid(n):
			n.queue_free()
	_vis.erase(clave)


func _borra_todo() -> void:
	for clave in _vis.keys():
		_borra(clave)
	_activas.clear()
	for k in _cargueros.keys():
		if is_instance_valid(_cargueros[k]["nodo"]):
			_cargueros[k]["nodo"].queue_free()
	_cargueros.clear()


func _suelo(d: Vector3) -> float:
	var ps = caminos.surface if caminos else null
	if ps != null and is_instance_valid(ps) and ps.has_method("altura_vista"):
		var r: float = ps.altura_vista(d)
		if r > 0.0:
			return r
	return PlanetTerrain.surface_radius(d, planet_radius, float(caminos.terrain_seed), -1e9)


func _mueve(g: Dictionary, P: Dictionary, c: Dictionary, e: Dictionary, delta: float, cam_l: Vector3) -> void:
	var sentido: int = c["sentido"]
	var r: float = float(e["recorrido"]) - float(g["retraso"])
	var cab := _en_ruta(P, sentido, r)
	var d0: Vector3 = cab[0]
	var tg0: Vector3 = cab[1]
	_esquiva(g, d0, tg0, cam_l, float(e["v"]), delta)
	var off: float = g["off"]
	var nodos: Array = g["nodos"]
	var huecos: Array = g["huecos"]
	var dist_cam := (d0 * planet_radius).distance_to(cam_l)
	# Lejos, el suelo se mide menos a menudo.
	g["t_suelo"] = float(g["t_suelo"]) - delta
	var mide := float(g["t_suelo"]) <= 0.0 or (g["h"] as Array).size() != nodos.size()
	if mide:
		g["t_suelo"] = 0.0 if dist_cam < 600.0 else 0.25
	var hs: Array = g["h"]
	if hs.size() != nodos.size():
		hs.resize(nodos.size())
		hs.fill(NAN)
	var acum := 0.0
	g["fase"] = float(g["fase"]) + delta
	for i in nodos.size():
		if i > 0:
			acum += float(huecos[mini(i - 1, huecos.size() - 1)]) if i == 1 else float(huecos[mini(1, huecos.size() - 1)])
		var q := cab if i == 0 else _en_ruta(P, sentido, r - acum)
		var d: Vector3 = q[0]
		var tg: Vector3 = q[1]
		var der := tg.cross(d).normalized()
		d = (d + der * (off / planet_radius)).normalized()
		if mide or is_nan(float(hs[i])):
			var obj := _suelo(d)
			hs[i] = obj if is_nan(float(hs[i])) or delta <= 0.0 else lerpf(float(hs[i]), obj, 1.0 - exp(-10.0 * maxf(delta, 0.016)))
		var alto: float = hs[i]
		var nm: String = g["nombres"][i]
		if nm in FLOTAN:
			alto += 0.12 + sin(float(g["fase"]) * 2.1 + i) * 0.06
		# Cabeceo con el relieve: la normal del suelo entre delante y detras.
		var up := d
		if dist_cam < 1200.0 and mide:
			var dl := (d + tg * (2.5 / planet_radius)).normalized()
			var dt := (d - tg * (2.5 / planet_radius)).normalized()
			var cab_k := clampf((_suelo(dl) - _suelo(dt)) / 5.0, -0.5, 0.5)
			g["cab_%d" % i] = cab_k
		var cabeceo: float = g.get("cab_%d" % i, 0.0)
		var z := -(tg + up * cabeceo).normalized()
		var x := up.cross(z).normalized()
		var y := z.cross(x).normalized()
		(nodos[i] as Node3D).transform = Transform3D(Basis(x, y, z), d * alto)
	g["h"] = hs
	# Faros de noche (la luz del sol: el lado del planeta).
	var luz: OmniLight3D = g["luz"]
	if is_instance_valid(luz):
		luz.light_energy = 1.6 if _es_noche(d0) and dist_cam < 900.0 else 0.0


func _es_noche(d: Vector3) -> bool:
	var sol := get_node_or_null("/root/Main/StarLight") as DirectionalLight3D
	if sol == null:
		return false
	var hacia_sol := sol.global_transform.basis.z
	var up_w := (global_transform.basis * d).normalized()
	return up_w.dot(hacia_sol) < -0.05


## Mueve `off` (metros a la derecha de la pista) para librar al jugador; si no da, frena (retraso).
func _esquiva(g: Dictionary, d: Vector3, tg: Vector3, cam_l: Vector3, v: float, delta: float) -> void:
	var obst: Array = []
	for n in get_tree().get_nodes_in_group("speeder_montado") + get_tree().get_nodes_in_group("piloto_a_pie"):
		if n is Node3D and (n as Node3D).is_visible_in_tree():
			obst.append([to_local((n as Node3D).global_position), 3.0])
	var nave: Node3D = main.local_ship_node if main != null and is_instance_valid(main.get("local_ship_node")) else null
	if nave != null:
		var pl := to_local(nave.global_position)
		if pl.length() - _suelo(pl.normalized()) < 30.0:
			obst.append([pl, 14.0])
	# La camara siempre (a pie es el piloto; en el modo foto, el que mira).
	obst.append([cam_l, 2.0])
	var p := d * planet_radius
	var der := tg.cross(d).normalized()
	var off: float = g["off"]
	var quiere := 0.0
	var frena := false
	for o in obst:
		var dd: Vector3 = (o[0] as Vector3) - p
		var a := dd.dot(tg)
		if a < -4.0 or a > ESQUIVA_MIRA:
			continue
		var l := dd.dot(der)
		var libra: float = float(o[1]) + 2.6
		if absf(l - quiere) < libra:
			quiere = l - libra if off <= l else l + libra
			if absf(quiere) > ESQUIVA_MAX and a < 18.0:
				frena = true
	quiere = clampf(quiere, -ESQUIVA_MAX, ESQUIVA_MAX)
	var v_quiere := clampf((quiere - off) * 1.5, -ESQUIVA_LATERAL, ESQUIVA_LATERAL)
	g["off_v"] = lerpf(float(g["off_v"]), v_quiere, 1.0 - exp(-4.0 * delta))
	g["off"] = off + float(g["off_v"]) * delta
	# Frena (se queda atras de su horario) y luego lo recupera.
	var ret: float = g["retraso"]
	if frena:
		ret = minf(ret + v * 0.85 * delta, RETRASO_MAX)
	else:
		ret = maxf(ret - 2.5 * delta, 0.0)
	g["retraso"] = ret


# ------------------------------------------------------------ el carguero

## De la ciudad a cada asentamiento (red.aereas): una nave de carga a CARGUERO_ALTO sobre el
## suelo, ida y vuelta con su horario (mismo hash que las rutas).
func _cargueros_mueve(t: float, cam_l: Vector3, delta: float) -> void:
	var red: Dictionary = caminos.red if caminos else {}
	var aereas: Array = red.get("aereas", [])
	if aereas.is_empty():
		return
	var cam_d := cam_l.normalized()
	var vistos := {}
	var nodos: Array = caminos.nodos
	for k in aereas.size():
		var a: Dictionary = nodos[int(aereas[k]["a"])]
		var b: Dictionary = nodos[int(aereas[k]["b"])]
		var da: Vector3 = a["d"]
		var db: Vector3 = b["d"]
		var largo := acos(clampf(da.dot(db), -1.0, 1.0)) * planet_radius
		if largo < 2000.0:
			continue
		var h := hash32(planet_id + ":carguero:" + str(a["id"]) + ">" + str(b["id"]))
		var periodo := CARGUERO_PERIODO.x + float(h % 1000) / 1000.0 * (CARGUERO_PERIODO.y - CARGUERO_PERIODO.x)
		var dur := largo / CARGUERO_VEL
		var j := int(floor(t / periodo))
		for jj in [j - 1, j]:
			var h2 := hash32(str(h) + ":" + str(jj))
			var t0: float = jj * periodo + float(h2 % 1000) / 1000.0 * 0.3 * periodo
			var f: float = (t - t0) / dur
			if f < 0.0 or f > 1.0:
				continue
			var ida := (h2 >> 3) & 1 == 1
			var desde := da if ida else db
			var hasta := db if ida else da
			var d := desde.slerp(hasta, f).normalized()
			if d.dot(cam_d) < cos(CARGUERO_VER / planet_radius):
				continue
			var clave := "%d:%d" % [k, jj]
			vistos[clave] = true
			var e: Dictionary = _cargueros.get(clave, {})
			if e.is_empty():
				var nodo := _nuevo_carguero()
				if nodo == null:
					return
				e = {"nodo": nodo, "h": NAN}
				_cargueros[clave] = e
			var tg := (hasta - desde)
			tg = (tg - d * tg.dot(d)).normalized()
			# Sube al salir y baja al llegar; en medio, a su altura sobre el relieve (suave).
			var sube := clampf(minf(f, 1.0 - f) * largo / 1500.0, 0.0, 1.0)
			var obj := PlanetTerrain.surface_radius(d, planet_radius, float(caminos.terrain_seed), float(caminos.sea_level)) + 40.0 + CARGUERO_ALTO * sube
			var hh: float = e["h"]
			hh = obj if is_nan(hh) else maxf(lerpf(hh, obj, 1.0 - exp(-0.8 * delta)), obj - 60.0)
			e["h"] = hh
			# La nave mira a +Z (TraficoAmbiental): Basis(lado, arriba, morro).
			var lado := d.cross(tg).normalized()
			(e["nodo"] as Node3D).transform = Transform3D(Basis(lado, d, tg), d * hh)
	for clave in _cargueros.keys():
		if not vistos.has(clave):
			if is_instance_valid(_cargueros[clave]["nodo"]):
				_cargueros[clave]["nodo"].queue_free()
			_cargueros.erase(clave)


func _nuevo_carguero() -> Node3D:
	# El casco de la Laborer de TraficoAmbiental (la misma plantilla estatica: no carga nada nuevo).
	if not TRAFICO._prepara_plantilla():
		return null
	var raiz := Node3D.new()
	raiz.name = "Carguero"
	add_child(raiz)
	var casco := Node3D.new()
	casco.transform = Transform3D(Basis(Vector3(-1, 0, 0), Vector3(0, 1, 0), Vector3(0, 0, -1)), Vector3.ZERO)
	raiz.add_child(casco)
	for pl in TRAFICO._plantilla:
		var mi := MeshInstance3D.new()
		mi.mesh = pl["mesh"]
		mi.transform = pl["xf"]
		var ms: Array = pl["mats"]
		for i in ms.size():
			if ms[i] != null:
				mi.set_surface_override_material(i, ms[i])
		mi.visibility_range_end = CARGUERO_VER
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		casco.add_child(mi)
	return raiz


# ------------------------------------------------------------ radar

func _radar(t: float) -> void:
	var nave: Node3D = main.local_ship_node if main != null and is_instance_valid(main.get("local_ship_node")) else null
	if nave == null:
		return
	var nl := to_local(nave.global_position)
	var arriba_l := nl.normalized()
	var cos_r := cos(RADAR / planet_radius)
	var arriba := (nave.global_position - global_position).normalized()
	var morro: Vector3 = nave.global_transform.basis.z
	morro = morro - arriba * morro.dot(arriba)
	if morro.length_squared() < 0.000001:
		return
	morro = morro.normalized()
	var derecha := morro.cross(arriba).normalized()
	for k in _rutas.size():
		var P: Dictionary = _rutas[k]
		for x in activas(P, t):
			var c: Dictionary = x["salida"]
			var d: Vector3 = _en_ruta(P, int(c["sentido"]), float(x["estado"]["recorrido"]))[0]
			if d.dot(arriba_l) < cos_r:
				continue
			var w := global_transform * (d * planet_radius)
			var v := w - nave.global_position
			var vh := v - arriba * v.dot(arriba)
			en_radar.append({"x": vh.dot(derecha), "y": vh.dot(morro), "dist": acos(clampf(d.dot(arriba_l), -1.0, 1.0)) * planet_radius,
				"tipo": str(c["tipo"]), "pos": w})


## Para los bancos: las caravanas montadas ahora [{tipo, pos (global), piezas}].
func montadas() -> Array:
	var out: Array = []
	for clave in _vis:
		var g: Dictionary = _vis[clave]
		var n: Node3D = g["nodos"][0]
		out.append({"clave": clave, "tipo": g["tipo"], "pos": n.global_position, "piezas": (g["nodos"] as Array).size(),
			"off": g["off"], "retraso": g["retraso"]})
	return out
