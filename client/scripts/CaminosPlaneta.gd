extends Node3D
## LOS CAMINOS DE UN PLANETA (24/10/2026): pistas entre la ciudad, los pueblos, los muelles y
## algunas ruinas (server/caminos.js). La red entera llega una vez (c_caminos_pide -> s_caminos) y
## aqui solo se trabaja lo cercano:
##   - LA PISTA se pinta en el shader del terreno (planet_biomes.gdshader, `camino_*`): los tramos a
##     menos de SEL_RADIO de la camara, en grupos con su circulo. Nunca flota ni se hunde y se ve
##     desde el aire. Se rehace al moverse REHACE m;
##   - LA VEGETACION se aparta (PlanetSurface.set_caminos) a menos de VEDA_RADIO;
##   - EL ATREZZO (kit cm_ de tools/blender_caminos_kit.py) en trozos de TROZO m a menos de
##     ATREZZO_RADIO, uno por fotograma: tendido de postes con su cable, mojones cada km, balizas en
##     la nieve, pasarelas en los vados, el poste de señales de cada cruce y salida de pueblo (con los
##     rotulos: destino y km) y el muelle frente a cada puesto flotante.
## Las caravanas (CaravanasPlaneta.gd) usan la misma red: `red_lista` avisa cuando llega.
## SIN_CAMINOS=1 no monta nada.

signal red_lista

const PUEBLO := preload("res://scripts/PuebloDesierto.gd")
const PIDE_ALTURA := 60000.0     # m sobre el radio: mas arriba no se piden
const SEL_RADIO := 7500.0        # m: tramos que van al shader
const REHACE := 300.0
const VEDA_RADIO := 3200.0
const VEDA_REHACE := 600.0
const ATREZZO_RADIO := 1900.0
const ATREZZO_FUERA := 2600.0
const TROZO := 450.0             # m de pista por trozo de atrezzo
const POSTE_CADA := 48.0
const BALIZA_CADA := 55.0
const PASARELA_LARGO := 4.0
const MUELLE_LARGO := 66.0
const FIRMES := {"tierra": 0.0, "grava": 1.0, "nieve": 2.0, "roca": 3.0}
const MAX_SEG := 128
const POR_GRUPO := 8
const GRUPOS := 16

var planet_id := ""
var planet_radius := 7000.0
var terrain_seed := 0.0
var sea_level := 0.0
var surface: Node = null          # PlanetSurface del mismo planeta
var mats: Array = []              # ShaderMaterial del terreno (parche y esfera)

## La red tal como llega (nodos, tramos, rutas, cruces, aereas) y lo preparado aqui.
var red: Dictionary = {}
## [{pts: PackedVector3Array, medio, firme (texto), f (numero), agua: Array, postes, largo, cum: PackedFloat64Array}]
var tramos: Array = []
var nodos: Array = []             # [{id, nombre, tipo, d: Vector3, radio, puesto, orilla, mar}]

var _apagado := OS.get_environment("SIN_CAMINOS") == "1"
var _t_pide := 0.0
var _pedido := false
var _ult_sel := Vector3.ZERO
var _ult_veda := Vector3.ZERO
var _ult_atrezzo := Vector3.ZERO
var _trozos: Array = []           # [{t, i0, i1, c: Vector3}] (todos)
var _montados: Dictionary = {}    # indice de trozo -> Node3D
var _cola: Array = []
var _cruces_montados: Dictionary = {}  # indice de cruce -> Node3D
var _muelles_montados: Dictionary = {}
var _mat_cable: StandardMaterial3D = null


func _ready() -> void:
	var net := get_node_or_null("/root/NetworkManager")
	if net and net.has_signal("caminos"):
		net.caminos.connect(_al_llegar)


func _process(delta: float) -> void:
	if _apagado:
		return
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var p := to_local(cam.global_position)
	var dist := p.length()
	if dist < 1.0:
		return
	var dir := p / dist
	if red.is_empty():
		_t_pide -= delta
		if dist < planet_radius + PIDE_ALTURA and _t_pide <= 0.0:
			_pide()
		return
	if _ult_sel == Vector3.ZERO or _ult_sel.distance_to(dir) * planet_radius > REHACE:
		_ult_sel = dir
		_selecciona(dir, dist - planet_radius)
	if _ult_veda == Vector3.ZERO or _ult_veda.distance_to(dir) * planet_radius > VEDA_REHACE:
		_ult_veda = dir
		_veda(dir)
	if dist - planet_radius < 3000.0:
		if _ult_atrezzo == Vector3.ZERO or _ult_atrezzo.distance_to(dir) * planet_radius > 120.0:
			_ult_atrezzo = dir
			_reparte_atrezzo(dir)
		if not _cola.is_empty():
			_monta_siguiente()
	elif not _montados.is_empty() or not _cruces_montados.is_empty() or not _muelles_montados.is_empty():
		_desmonta_todo()


func _pide() -> void:
	var net := get_node_or_null("/root/NetworkManager")
	if net == null or not net.is_connected_to_host:
		return
	_t_pide = 5.0
	net.send_json({"type": "c_caminos_pide", "planeta": planet_id})


func _al_llegar(data: Dictionary) -> void:
	if str(data.get("planeta", "")) != planet_id or not (data.get("red") is Dictionary):
		return
	red = data["red"]
	nodos.clear()
	for n in red.get("nodos", []):
		var o: Dictionary = (n as Dictionary).duplicate()
		o["d"] = _v(n.get("d", [0, 1, 0]))
		if n.has("orilla"):
			o["orilla"] = _v(n["orilla"])
			o["mar"] = _v(n["mar"])
		nodos.append(o)
	tramos.clear()
	_trozos.clear()
	for k in (red.get("tramos", []) as Array).size():
		var t: Dictionary = red["tramos"][k]
		var pts := PackedVector3Array()
		for q in t.get("pts", []):
			pts.append(_v(q))
		var cum := PackedFloat64Array()
		cum.resize(pts.size())
		for i in range(1, pts.size()):
			cum[i] = cum[i - 1] + _arco(pts[i - 1], pts[i])
		var e := {"pts": pts, "medio": float(t.get("medio", 3.2)), "firme": str(t.get("firme", "tierra")),
			"f": float(FIRMES.get(str(t.get("firme", "tierra")), 0.0)), "agua": t.get("agua", []),
			"postes": bool(t.get("postes", false)), "largo": cum[cum.size() - 1] if cum.size() else 0.0,
			"cum": cum, "a": int(t.get("a", 0)), "b": int(t.get("b", 0))}
		tramos.append(e)
		# Los trozos de atrezzo
		var i0 := 0
		while i0 < pts.size() - 1:
			var i1 := i0 + 1
			while i1 < pts.size() - 1 and cum[i1] - cum[i0] < TROZO:
				i1 += 1
			_trozos.append({"t": k, "i0": i0, "i1": i1, "c": pts[(i0 + i1) / 2]})
			i0 = i1
	_ult_sel = Vector3.ZERO
	_ult_veda = Vector3.ZERO
	_ult_atrezzo = Vector3.ZERO
	_desmonta_todo()
	red_lista.emit()


static func _v(a) -> Vector3:
	if a is Array and a.size() >= 3:
		return Vector3(float(a[0]), float(a[1]), float(a[2]))
	return Vector3.UP


func _arco(a: Vector3, b: Vector3) -> float:
	return acos(clampf(a.dot(b), -1.0, 1.0)) * planet_radius


# ------------------------------------------------------------ la pista en el shader

## Los segmentos cercanos (de lejos, uno de cada 2 o 4 puntos) en grupos con su circulo.
func _selecciona(dir: Vector3, altura: float) -> void:
	var radio := SEL_RADIO + clampf(altura, 0.0, 8000.0) * 0.6
	var cand: Array = []    # [a, b, medio, f, d] en el orden de la pista
	var cos_r := cos(radio / planet_radius)
	for t in tramos:
		var pts: PackedVector3Array = t["pts"]
		var n := pts.size()
		var i := 0
		while i < n - 1:
			var d := pts[i].dot(dir)
			var paso := 1
			if d < cos_r:
				# Lejos: se salta hasta que vuelva a acercarse (de 4 en 4).
				i += 4
				continue
			var m := acos(clampf(d, -1.0, 1.0)) * planet_radius
			paso = 1 if m < 1500.0 else (2 if m < 3500.0 else 4)
			var j := mini(i + paso, n - 1)
			cand.append([pts[i], pts[j], float(t["medio"]), float(t["f"]), m])
			i = j
	if cand.size() > MAX_SEG:
		# Los mas cercanos, sin perder el orden (los grupos siguen siendo trozos seguidos).
		var orden := range(cand.size())
		orden.sort_custom(func(x, y): return cand[x][4] < cand[y][4])
		var quedan := {}
		for k in MAX_SEG:
			quedan[orden[k]] = true
		var c2: Array = []
		for k in cand.size():
			if quedan.has(k):
				c2.append(cand[k])
		cand = c2
	var sa := PackedVector4Array()
	var sb := PackedVector4Array()
	var gr := PackedVector4Array()
	for k in cand.size():
		var a: Vector3 = cand[k][0]
		var b: Vector3 = cand[k][1]
		sa.append(Vector4(a.x, a.y, a.z, cand[k][2]))
		sb.append(Vector4(b.x, b.y, b.z, cand[k][3]))
	var g := 0
	while g * POR_GRUPO < cand.size() and g < GRUPOS:
		var c := Vector3.ZERO
		var i0 := g * POR_GRUPO
		var i1 := mini(i0 + POR_GRUPO, cand.size())
		for k in range(i0, i1):
			c += (cand[k][0] as Vector3) + (cand[k][1] as Vector3)
		c = c.normalized()
		var ang := 0.0
		for k in range(i0, i1):
			ang = maxf(ang, maxf(acos(clampf(c.dot(cand[k][0]), -1.0, 1.0)), acos(clampf(c.dot(cand[k][1]), -1.0, 1.0))))
		ang += 40.0 / planet_radius
		gr.append(Vector4(c.x, c.y, c.z, cos(ang)))
		g += 1
	var n_seg := mini(cand.size(), g * POR_GRUPO)
	sa.resize(MAX_SEG)
	sb.resize(MAX_SEG)
	gr.resize(GRUPOS)
	for m in _materiales():
		m.set_shader_parameter("camino_n", n_seg)
		m.set_shader_parameter("camino_grupos", g)
		m.set_shader_parameter("camino_a", sa)
		m.set_shader_parameter("camino_b", sb)
		m.set_shader_parameter("camino_grupo", gr)


func _materiales() -> Array:
	var out: Array = []
	for m in mats:
		if m is ShaderMaterial:
			out.append(m)
	if is_instance_valid(surface):
		var sm = surface.get("_material")
		if sm is ShaderMaterial and not out.has(sm):
			out.append(sm)
	return out


## Para los bancos: cuantos segmentos ve ahora el shader.
func segmentos_en_shader() -> int:
	var ms := _materiales()
	return int(ms[0].get_shader_parameter("camino_n")) if not ms.is_empty() else 0


# ------------------------------------------------------------ vegetacion

func _veda(dir: Vector3) -> void:
	if not is_instance_valid(surface) or not surface.has_method("set_caminos"):
		return
	var cos_r := cos(VEDA_RADIO / planet_radius)
	var lista: Array = []
	for t in tramos:
		var pts: PackedVector3Array = t["pts"]
		var trozo := PackedVector3Array()
		for i in pts.size():
			if pts[i].dot(dir) >= cos_r:
				trozo.append(pts[i])
			elif trozo.size() > 0:
				trozo.append(pts[i])
				if trozo.size() >= 2:
					lista.append({"puntos": trozo, "medio": float(t["medio"]) + 2.5})
				trozo = PackedVector3Array()
		if trozo.size() >= 2:
			lista.append({"puntos": trozo, "medio": float(t["medio"]) + 2.5})
	surface.set_caminos(lista)


# ------------------------------------------------------------ atrezzo

func _reparte_atrezzo(dir: Vector3) -> void:
	var dentro := cos(ATREZZO_RADIO / planet_radius)
	var fuera := cos(ATREZZO_FUERA / planet_radius)
	for k in _trozos.size():
		var d: float = (_trozos[k]["c"] as Vector3).dot(dir)
		if d >= dentro and not _montados.has(k) and not _cola.has(["trozo", k]):
			_cola.append(["trozo", k])
		elif d < fuera and _montados.has(k):
			_montados[k].queue_free()
			_montados.erase(k)
	var cruces: Array = red.get("cruces", [])
	for k in cruces.size():
		var d: float = _v(cruces[k].get("d", [0, 1, 0])).dot(dir)
		if d >= dentro and not _cruces_montados.has(k) and not _cola.has(["cruce", k]):
			_cola.append(["cruce", k])
		elif d < fuera and _cruces_montados.has(k):
			if is_instance_valid(_cruces_montados[k]):
				_cruces_montados[k].queue_free()
			_cruces_montados.erase(k)
	for k in nodos.size():
		if str(nodos[k].get("tipo", "")) != "muelle":
			continue
		var d: float = (nodos[k]["orilla"] as Vector3).dot(dir)
		if d >= dentro and not _muelles_montados.has(k) and not _cola.has(["muelle", k]):
			_cola.append(["muelle", k])
		elif d < fuera and _muelles_montados.has(k):
			_muelles_montados[k].queue_free()
			_muelles_montados.erase(k)


func _monta_siguiente() -> void:
	var c: Array = _cola.pop_front()
	var k: int = c[1]
	match str(c[0]):
		"trozo":
			if not _montados.has(k):
				_montados[k] = _monta_trozo(_trozos[k])
		"cruce":
			if not _cruces_montados.has(k):
				_cruces_montados[k] = _monta_cruce(red["cruces"][k])
		"muelle":
			if not _muelles_montados.has(k):
				_muelles_montados[k] = _monta_muelle(nodos[k])


func _desmonta_todo() -> void:
	for n in _montados.values():
		n.queue_free()
	for n in _cruces_montados.values():
		n.queue_free()
	for n in _muelles_montados.values():
		n.queue_free()
	_montados.clear()
	_cruces_montados.clear()
	_muelles_montados.clear()
	_cola.clear()


func _suelo(d: Vector3) -> float:
	return PlanetTerrain.surface_radius(d, planet_radius, terrain_seed, -1e9)


func _radio_mar() -> float:
	return planet_radius + PlanetTerrain.MIN_HEIGHT + sea_level * PlanetTerrain.amplitud(planet_radius)


## El punto a `s` m del comienzo del tramo `t` (direccion) y su rumbo (tangente unitaria).
func punto_tramo(t: Dictionary, s: float) -> Array:
	var pts: PackedVector3Array = t["pts"]
	var cum: PackedFloat64Array = t["cum"]
	s = clampf(s, 0.0, float(t["largo"]))
	var lo := 0
	var hi := cum.size() - 1
	while hi - lo > 1:
		var m := (lo + hi) / 2
		if cum[m] <= s:
			lo = m
		else:
			hi = m
	var seg := cum[hi] - cum[lo]
	var a := (s - cum[lo]) / seg if seg > 0.0 else 0.0
	var d := pts[lo].lerp(pts[hi], a).normalized()
	var tg := pts[hi] - pts[lo]
	tg = (tg - d * tg.dot(d)).normalized()
	return [d, tg]


## Marco de una pieza: en la direccion d, mirando a lo largo de `tg` (su -Z), a la cota r.
func _marco(d: Vector3, tg: Vector3, r: float) -> Transform3D:
	var up := d
	var z := -tg
	var x := up.cross(z).normalized()
	z = x.cross(up).normalized()
	return Transform3D(Basis(x, up, z), d * r)


func _multimalla(nombre: String, xfs: Array, sombra := true) -> MultiMeshInstance3D:
	var malla := PUEBLO.malla(nombre)
	if malla == null or xfs.is_empty():
		return null
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = malla
	mm.instance_count = xfs.size()
	for i in xfs.size():
		mm.set_instance_transform(i, xfs[i])
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.name = nombre
	if not sombra:
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.visibility_range_end = ATREZZO_FUERA
	return mi


func _monta_trozo(tr: Dictionary) -> Node3D:
	var t: Dictionary = tramos[int(tr["t"])]
	var cum: PackedFloat64Array = t["cum"]
	var s0: float = cum[int(tr["i0"])]
	var s1: float = cum[int(tr["i1"])]
	var nodo := Node3D.new()
	nodo.name = "Trozo_%d_%d" % [int(tr["t"]), int(tr["i0"])]
	add_child(nodo)
	var medio: float = t["medio"]
	# Postes del tendido, con su cable (a la derecha de la pista).
	if bool(t["postes"]):
		var xfs: Array = []
		var s := ceilf(s0 / POSTE_CADA) * POSTE_CADA
		while s <= s1:
			var q := punto_tramo(t, s)
			var d: Vector3 = q[0]
			var tg: Vector3 = q[1]
			var der := tg.cross(d).normalized()
			var dp := (d + der * ((medio + 4.0) / planet_radius)).normalized()
			xfs.append(_marco(dp, tg, _suelo(dp) - 0.2))
			s += POSTE_CADA
		var mi := _multimalla("cm_poste", xfs)
		if mi:
			nodo.add_child(mi)
		if xfs.size() >= 2:
			nodo.add_child(_cables(xfs))
	# Mojones cada km (a la izquierda) y balizas en la nieve.
	var mojones: Array = []
	var s_km := ceilf(s0 / 1000.0) * 1000.0
	while s_km <= s1 and s_km > 0.0:
		var q := punto_tramo(t, s_km)
		var d: Vector3 = q[0]
		var tg: Vector3 = q[1]
		var izq := d.cross(tg).normalized()
		var dp := (d + izq * ((medio + 1.6) / planet_radius)).normalized()
		mojones.append(_marco(dp, izq, _suelo(dp) - 0.1))
		s_km += 1000.0
	var mm := _multimalla("cm_mojon", mojones, false)
	if mm:
		nodo.add_child(mm)
	if str(t["firme"]) == "nieve":
		var bal: Array = []
		var s := ceilf(s0 / BALIZA_CADA) * BALIZA_CADA
		var lado := 1.0
		while s <= s1:
			var q := punto_tramo(t, s)
			var d: Vector3 = q[0]
			var tg: Vector3 = q[1]
			var der := tg.cross(d).normalized() * lado
			var dp := (d + der * ((medio + 1.2) / planet_radius)).normalized()
			bal.append(_marco(dp, tg, _suelo(dp) - 0.15))
			s += BALIZA_CADA
			lado = -lado
		var mb := _multimalla("cm_baliza", bal, false)
		if mb:
			nodo.add_child(mb)
	# Pasarelas en los vados (a la cota del agua o del suelo, la mas alta).
	var tablas: Array = []
	for ag in t["agua"]:
		var a0: float = cum[clampi(int(ag[0]), 0, cum.size() - 1)]
		var a1: float = cum[clampi(int(ag[1]), 0, cum.size() - 1)]
		var desde := maxf(a0 - 6.0, s0)
		var hasta := minf(a1 + 6.0, s1)
		# Solo donde hay agua de verdad (y una tabla mas a cada lado, para apoyar en la orilla).
		var mar := _radio_mar()
		var marcas: Array = []
		var s := desde
		while s < hasta:
			var q := punto_tramo(t, s + PASARELA_LARGO * 0.5)
			var d: Vector3 = q[0]
			marcas.append([q, _suelo(d) < mar + 0.15])
			s += PASARELA_LARGO
		for k in marcas.size():
			var moja: bool = marcas[k][1] or (k > 0 and marcas[k - 1][1]) or (k + 1 < marcas.size() and marcas[k + 1][1])
			if moja:
				var q: Array = marcas[k][0]
				tablas.append(_marco(q[0], q[1], maxf(_suelo(q[0]), mar) + 0.05))
	var mp := _multimalla("cm_pasarela", tablas)
	if mp:
		nodo.add_child(mp)
	return nodo


func _cables(xfs: Array) -> MeshInstance3D:
	var anclas: Dictionary = PUEBLO.kit().get("anclas", {}).get("cm_poste", {})
	var puntas: Array = []
	for nombre in ["cable_i", "cable_c", "cable_d"]:
		var a = anclas.get(nombre)
		if a is Array and not a.is_empty() and a[0] is Array:
			puntas.append(Vector3(float(a[0][0]), float(a[0][1]), float(a[0][2])))
	if puntas.is_empty():
		puntas = [Vector3(-1.0, 7.6, 0.0), Vector3(0.0, 8.2, 0.0), Vector3(1.0, 7.6, 0.0)]
	var im := ImmediateMesh.new()
	im.surface_begin(Mesh.PRIMITIVE_LINES)
	for i in xfs.size() - 1:
		var xa: Transform3D = xfs[i]
		var xb: Transform3D = xfs[i + 1]
		for p in puntas:
			var a: Vector3 = xa * p
			var b: Vector3 = xb * p
			var abajo := -(a.normalized())
			# Comba: ocho tramos que cuelgan hasta 0,9 m en el centro.
			var prev := a
			for j in range(1, 9):
				var f := float(j) / 8.0
				var c := a.lerp(b, f) + abajo * (4.0 * f * (1.0 - f) * 0.9)
				im.surface_add_vertex(prev)
				im.surface_add_vertex(c)
				prev = c
	im.surface_end()
	var mi := MeshInstance3D.new()
	mi.mesh = im
	mi.name = "Cables"
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if _mat_cable == null:
		_mat_cable = StandardMaterial3D.new()
		_mat_cable.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_mat_cable.albedo_color = Color(0.06, 0.06, 0.06)
	mi.material_override = _mat_cable
	mi.visibility_range_end = 900.0
	return mi


## El poste de señales de un cruce o de la salida de un pueblo, con un brazo por pista.
func _monta_cruce(c: Dictionary) -> Node3D:
	var nodo := Node3D.new()
	nodo.name = "Senal"
	add_child(nodo)
	var d := _v(c.get("d", [0, 1, 0]))
	var rotulos: Array = c.get("rotulos", [])
	if rotulos.is_empty():
		return nodo
	# A un lado de la primera pista: al borde, no en medio.
	var r0: Dictionary = rotulos[0]
	var t0: Dictionary = tramos[int(r0["tramo"])]
	var tg0 := _rumbo_desde(t0, int(r0["sentido"]))
	var der0 := tg0.cross(d).normalized()
	var dp := (d + der0 * ((float(t0["medio"]) + 3.0) / planet_radius) - tg0 * (4.0 / planet_radius)).normalized()
	var base := _marco(dp, tg0, _suelo(dp) - 0.2)
	var mi := _multimalla("cm_senal", [base])
	if mi:
		nodo.add_child(mi)
	var anclas: Dictionary = PUEBLO.kit().get("anclas", {}).get("cm_senal", {})
	var brazos: Array = []
	var txt: Array = []
	for i in mini(rotulos.size(), 4):
		var r: Dictionary = rotulos[i]
		var t: Dictionary = tramos[int(r["tramo"])]
		var tg := _rumbo_desde(t, int(r["sentido"]))
		# Las anclas del kit son listas de puntos: [[x, y, z]].
		var a = anclas.get("brazo_%d" % i, [])
		var alto := 3.05 - i * 0.42
		if a is Array and not a.is_empty() and a[0] is Array:
			alto = float(a[0][1])
		var o: Vector3 = base * Vector3(0.0, alto, 0.0)
		# El brazo apunta (+X de la pieza) hacia la pista que sale.
		var x := (tg - dp * tg.dot(dp)).normalized()
		var z := x.cross(dp).normalized()
		var texto := Idioma.t("%s  %s km") % [str(r.get("a", "")), String.num(float(r.get("km", 0.0)), 1).replace(".", ",")]
		var largo := maxf(1.6, texto.length() * 0.078 + 0.45)
		brazos.append(Transform3D(Basis(x * (largo / 1.6), dp, z), o))
		txt.append([texto, Transform3D(Basis(x, dp, z), o), largo])
	var mb := _multimalla("cm_brazo", brazos, false)
	if mb:
		nodo.add_child(mb)
	for e in txt:
		for cara in [1.0, -1.0]:
			var l := Label3D.new()
			l.text = e[0]
			l.font_size = 52
			l.pixel_size = 0.0028
			l.modulate = Color(0.08, 0.07, 0.06)
			l.outline_size = 0
			l.double_sided = false
			l.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
			var xf: Transform3D = e[1]
			# Delante y detras del tablon (el texto se lee siempre de izquierda a derecha).
			var bz: Vector3 = xf.basis.z * cara
			var bx: Vector3 = xf.basis.x * cara
			var orig: Vector3 = xf.origin + bz * 0.04 + xf.basis.x * (0.12 if cara > 0.0 else float(e[2]) - 0.12)
			l.transform = Transform3D(Basis(bx, xf.basis.y, bz), orig)
			l.visibility_range_end = 220.0
			nodo.add_child(l)
	return nodo


func _rumbo_desde(t: Dictionary, sentido: int) -> Vector3:
	var pts: PackedVector3Array = t["pts"]
	var a: Vector3 = pts[0] if sentido > 0 else pts[pts.size() - 1]
	# Unos metros adentro: el rumbo de la salida, no el del primer punto.
	var s := minf(30.0, float(t["largo"]))
	var q := punto_tramo(t, s if sentido > 0 else float(t["largo"]) - s)
	var v: Vector3 = (q[0] as Vector3) - a
	return (v - a * v.dot(a)).normalized()


## El muelle: de la orilla hacia el puesto flotante, a la cota del agua.
func _monta_muelle(n: Dictionary) -> Node3D:
	var nodo := Node3D.new()
	nodo.name = "Muelle"
	add_child(nodo)
	var o: Vector3 = n["orilla"]
	var m: Vector3 = n["mar"]
	var tg := (m - o)
	tg = (tg - o * tg.dot(o)).normalized()
	var xfs: Array = []
	var mar := _radio_mar()
	# Arranca 6 m antes del agua (la orilla del servidor es precisa; por si acaso se busca aqui).
	var s0 := -40.0
	while s0 < 40.0 and _suelo((o + tg * (s0 / planet_radius)).normalized()) >= mar:
		s0 += 2.0
	var s := s0 - 6.0
	while s < s0 + MUELLE_LARGO:
		var d := (o + tg * ((s + 3.0) / planet_radius)).normalized()
		xfs.append(_marco(d, tg, maxf(mar + 0.4, _suelo(d) + 0.05)))
		s += 6.0
	var mi := _multimalla("cm_muelle", xfs)
	if mi:
		nodo.add_child(mi)
	return nodo
