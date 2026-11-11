extends Node3D

# ============================================================
#  PUESTOS DE CARGA
#
#  Los sitios de superficie donde se recoge y se entrega mercancia. NO se
#  generan aqui: los manda el servidor (server/puestos.js) ya resueltos,
#  con su marco local -ex, n, ez-, la cota de su cubierta y el tipo. La
#  distribucion de cada tipo -ranuras del muelle, bahias, terminal, pista,
#  colisiones- llega aparte, una vez, en `NetworkManager.puestos_modelos`,
#  y sale de server/puestos_modelos.json: el mismo archivo con el que
#  valida el servidor. El modelo es el GLB que genera
#  blender/puestos_carga.py a partir de los cinco modelos de superficie.
#
#  SUELO: NINGUNO aqui. La cubierta la da el analitico -PilotFPSController.
#  _suelo_bajo y PrediccionVuelo._suelo- con NetworkManager.suelo_de_puesto:
#  un PLANO a distancia deckRadius del centro del planeta. Lo que se dibuja
#  aqui a y=0 del holder es exactamente ese plano. Solo llevan colision
#  real los edificios y el mobiliario (cajas `colisiones` del JSON).
#
#  El holder es hijo del contenedor del planeta, en coordenadas LOCALES al
#  planeta: origen en n * deckRadius, base Basis(ex, n, ez), diestra y sin
#  escala.
# ============================================================

const TERRENO := preload("res://scripts/PlanetTerrain.gd")
const MODELOS_CAJA := preload("res://scripts/CajasModelos.gd")
const PUEBLO := preload("res://scripts/PuebloDesierto.gd")
const OLAS_MAR := preload("res://scripts/OlasMar.gd")

# Distancia de camara a la que se monta la geometria de un puesto (y a la
# que se desmonta, con histeresis). Desde 9 km el puesto ya ocupa pocos
# pixeles, pero se tiene que poder ver venir desde el aire.
const RANGO := 9000.0
const RANGO_FUERA := 11000.0
const LADOS := 64
const INTERVALO_BALIZA := 0.09

var planet_radius: float = 7000.0
var terrain_seed: float = 0.0
var sea_level: float = 0.0
var planet_id: String = ""

# id -> {"datos": Dictionary, "nodo": Node3D o null}
var _puestos: Dictionary = {}
var _escenas: Dictionary = {}
var _t: float = 0.0
var _mat_baliza_on: StandardMaterial3D
var _mat_baliza_off: StandardMaterial3D
var _mat_bahia: Dictionary = {}
# Cajas dibujadas en este planeta (muelles de los puestos y suelo): id -> Node3D.
var _cajas_nodos: Dictionary = {}
var _cajas_sucias := true


func _ready() -> void:
	add_to_group("puestos_carga")
	if not NetworkManager.cajas_cambiaron.is_connected(_al_cambiar_cajas):
		NetworkManager.cajas_cambiaron.connect(_al_cambiar_cajas)
	_mat_baliza_on = StandardMaterial3D.new()
	_mat_baliza_on.albedo_color = Color(1.0, 0.18, 0.1)
	_mat_baliza_on.emission_enabled = true
	_mat_baliza_on.emission = Color(1.0, 0.12, 0.05)
	_mat_baliza_on.emission_energy_multiplier = 9.0
	_mat_baliza_off = StandardMaterial3D.new()
	_mat_baliza_off.albedo_color = Color(0.25, 0.05, 0.04)
	for estado in ["espera", "tuya", "ocupada"]:
		var m := StandardMaterial3D.new()
		var c: Color = {"espera": Color(1.0, 0.55, 0.1), "tuya": Color(0.2, 1.0, 0.35),
			"ocupada": Color(1.0, 0.15, 0.1)}[estado]
		m.albedo_color = c
		m.emission_enabled = true
		m.emission = c
		m.emission_energy_multiplier = 6.0
		_mat_bahia[estado] = m


func setup(p_radius: float, lista: Array, p_seed: float, p_mar: float) -> void:
	planet_radius = p_radius
	terrain_seed = p_seed
	sea_level = p_mar
	for p in lista:
		if p is Dictionary:
			var id := str(p.get("id", ""))
			if id != "" and not _puestos.has(id):
				_puestos[id] = {"datos": p, "nodo": null}


# El nodo montado de un puesto -para convertir posiciones a su marco-, o null.
func nodo_de(id: String) -> Node3D:
	if not _puestos.has(id):
		return null
	var n = _puestos[id]["nodo"]
	return n if (n != null and is_instance_valid(n)) else null


static func base_de(p: Dictionary) -> Basis:
	var ex: Array = p.get("ex", [1.0, 0.0, 0.0])
	var ez: Array = p.get("ez", [0.0, 0.0, 1.0])
	var n := Vector3(float(p.get("nx", 0.0)), float(p.get("ny", 1.0)), float(p.get("nz", 0.0))).normalized()
	return Basis(Vector3(float(ex[0]), float(ex[1]), float(ex[2])), n,
		Vector3(float(ez[0]), float(ez[1]), float(ez[2])))


static func origen_de(p: Dictionary) -> Vector3:
	var n := Vector3(float(p.get("nx", 0.0)), float(p.get("ny", 1.0)), float(p.get("nz", 0.0))).normalized()
	return n * float(p.get("deckRadius", 7000.0))


func _al_cambiar_cajas(_c: Dictionary) -> void:
	_cajas_sucias = true


func _process(delta: float) -> void:
	_t += delta
	if _cajas_sucias:
		_cajas_sucias = false
		_sincroniza_cajas()
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	for id in _puestos.keys():
		var e: Dictionary = _puestos[id]
		var p: Dictionary = e["datos"]
		var d := cam.global_position.distance_to(to_global(origen_de(p)))
		var nodo = e["nodo"]
		if nodo == null and d < RANGO:
			e["nodo"] = _construye(p)
			_cajas_sucias = true
		elif nodo != null and d > RANGO_FUERA:
			(nodo as Node).queue_free()
			e["nodo"] = null
			_cajas_sucias = true
		elif nodo != null:
			_anima(nodo as Node3D)


# Balizas de la pista: se encienden de una en una dando la vuelta, como las
# luces de aproximacion. Una vuelta cada ~1,1 s.
func _anima(nodo: Node3D) -> void:
	var balizas: Array = nodo.get_meta("balizas", [])
	if balizas.is_empty():
		return
	var enc := int(_t / INTERVALO_BALIZA) % balizas.size()
	for k in range(balizas.size()):
		var b = balizas[k]
		if b is MeshInstance3D and (b as MeshInstance3D).mesh != null:
			var m: Material = _mat_baliza_on if (k == enc or k == (enc + 6) % balizas.size()) else _mat_baliza_off
			if (b as MeshInstance3D).get_surface_override_material(0) != m:
				(b as MeshInstance3D).set_surface_override_material(0, m)


# Pone la luz de una bahia en "espera" (ambar), "tuya" (verde: es la de tu
# entrega) u "ocupada" (roja).
func marca_bahia(puesto_id: String, n: int, estado: String) -> void:
	var nodo := nodo_de(puesto_id)
	if nodo == null or not _mat_bahia.has(estado):
		return
	var luces: Dictionary = nodo.get_meta("luces_bahia", {})
	var mi = luces.get(n)
	if mi is MeshInstance3D and (mi as MeshInstance3D).mesh != null:
		(mi as MeshInstance3D).set_surface_override_material(0, _mat_bahia[estado])


func _escena(ruta: String) -> PackedScene:
	if not _escenas.has(ruta):
		_escenas[ruta] = load(ruta) if ResourceLoader.exists(ruta) else null
	return _escenas[ruta]


func _construye(p: Dictionary) -> Node3D:
	if p.get("plano") is Dictionary:
		return _construye_pueblo(p)
	var red := get_node_or_null("/root/NetworkManager")
	var modelos: Dictionary = red.puestos_modelos if red else {}
	var m: Dictionary = modelos.get(str(p.get("tipo", "")), {})
	var holder := Node3D.new()
	holder.name = "Puesto_" + str(p.get("id", "?"))
	add_child(holder)
	holder.transform = Transform3D(base_de(p), origen_de(p))

	# --- cubierta y talud
	var mi := MeshInstance3D.new()
	mi.name = "Cubierta"
	mi.mesh = _malla_cubierta(p)
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	mat.roughness = 0.92
	# Las normales van puestas a mano; sin culling no importa el sentido de
	# giro de cada triangulo (la losa, el canto y el talud se ven de un lado).
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mi.material_override = mat
	holder.add_child(mi)

	# --- el modelo del puesto
	var escena := _escena(str(p.get("modelo", m.get("modelo", ""))))
	var balizas: Array = []
	var luces: Dictionary = {}
	if escena != null:
		var modelo := escena.instantiate() as Node3D
		modelo.name = "Modelo"
		holder.add_child(modelo)
		for k in range(24):
			var b := modelo.find_child("PT_baliza_%02d" % k, true, false)
			if b == null:
				break
			balizas.append(_malla_de(b))
		for k in range(1, 9):
			var l := modelo.find_child("PT_luz_bahia_%d" % k, true, false)
			if l != null:
				luces[k] = _malla_de(l)
	holder.set_meta("balizas", balizas)
	holder.set_meta("luces_bahia", luces)

	# --- colision de edificios y mobiliario (el suelo es el analitico)
	var cuerpo := StaticBody3D.new()
	cuerpo.name = "Estructura"
	for c in m.get("colisiones", []):
		if not (c is Dictionary):
			continue
		var cc: Array = c.get("c", [0, 0, 0])
		var tt: Array = c.get("t", [1, 1, 1])
		var cs := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(maxf(float(tt[0]), 0.05), maxf(float(tt[1]), 0.05), maxf(float(tt[2]), 0.05))
		cs.shape = box
		cs.position = Vector3(float(cc[0]), float(cc[1]), float(cc[2]))
		cuerpo.add_child(cs)
	holder.add_child(cuerpo)

	# --- luz: dos focos sobre el muelle y una luz en la terminal. Sin
	# sombras: son de ambiente, para que de noche el muelle se lea.
	var term: Dictionary = m.get("terminal", {})
	var tp: Array = term.get("pos", [0, 0, 0])
	var luz := OmniLight3D.new()
	luz.name = "LuzTerminal"
	luz.position = Vector3(float(tp[0]), 2.6, float(tp[2]) - 0.6)
	luz.omni_range = 7.0
	luz.light_energy = 1.2
	luz.light_color = Color(0.6, 0.9, 1.0)
	holder.add_child(luz)
	var ranuras: Array = m.get("ranuras", [])
	if not ranuras.is_empty():
		var c0: Array = (ranuras[0] as Dictionary).get("pos", [0, 0, 0])
		var c1: Array = (ranuras[ranuras.size() - 1] as Dictionary).get("pos", [0, 0, 0])
		var foco := OmniLight3D.new()
		foco.name = "LuzMuelle"
		foco.position = Vector3((float(c0[0]) + float(c1[0])) * 0.5, 6.0, (float(c0[2]) + float(c1[2])) * 0.5)
		foco.omni_range = 16.0
		foco.omni_attenuation = 0.8
		foco.light_energy = 1.6
		foco.light_color = Color(1.0, 0.92, 0.78)
		holder.add_child(foco)

	return holder


# Un PUEBLO (planetas aridos, server/pueblos.js): sin cubierta ni modelo fijo;
# lo monta PuebloDesierto con el plano que trae el puesto. Deja las mismas
# metas que un puesto normal (balizas, luces de bahia) para _anima y marca_bahia.
func _construye_pueblo(p: Dictionary) -> Node3D:
	var holder := Node3D.new()
	holder.name = "Puesto_" + str(p.get("id", "?"))
	add_child(holder)
	holder.transform = Transform3D(base_de(p), origen_de(p))
	var pb: Node3D = PUEBLO.new()
	holder.add_child(pb)
	# SIN_PUEBLOS=1 (bancos): el pueblo no se dibuja, para medir lo que cuesta
	if OS.get_environment("SIN_PUEBLOS") != "":
		pb.plano = {}
		holder.set_meta("balizas", [])
		holder.set_meta("luces_bahia", {})
		return holder
	pb.puesto_id = str(p.get("id", ""))
	pb.nombre_pueblo = str(p.get("nombre", ""))
	pb.monta(p["plano"], func(x: float, z: float) -> float: return _suelo_local(p, x, z))
	# Un asentamiento del mar calma el oleaje en su radio (OlasMar.remansos: shader y flotacion)
	if str((p["plano"] as Dictionary).get("estilo", "")) == "mar" or str((p["plano"] as Dictionary).get("variante", "")) == "mar":
		OLAS_MAR.pon_remanso(terrain_seed, str(p.get("id", "")), Vector3(float(p.get("nx", 0.0)), float(p.get("ny", 1.0)), float(p.get("nz", 0.0))),
			float((p["plano"] as Dictionary).get("radio", 100.0)))
	holder.set_meta("balizas", pb.balizas)
	holder.set_meta("luces_bahia", pb.luces_bahia)
	return holder


# La cota del suelo (terreno allanado, el que pisa el piloto) bajo (x, z) del
# marco local de un puesto, en ese marco.
func _suelo_local(p: Dictionary, x: float, z: float) -> float:
	var base := base_de(p)
	var o := origen_de(p)
	var dir := (o + base * Vector3(x, 0.0, z)).normalized()
	var r := TERRENO.surface_radius(dir, planet_radius, terrain_seed, sea_level)
	var red := get_node_or_null("/root/NetworkManager")
	if red != null:
		r = red.nivela_casas(red.get_allanados_for_planet(planet_id), dir, planet_radius, r)
	return (base.inverse() * (dir * r - o)).y


func _malla_de(n: Node) -> MeshInstance3D:
	if n is MeshInstance3D:
		return n
	for h in n.get_children():
		var r := _malla_de(h)
		if r != null:
			return r
	return null


# Cubierta plana de radio `plataformaRadio` a y=0 y talud hasta el terreno
# real, angulo a angulo: el pie del talud sigue al relieve (la leccion de
# las ciudades: una losa con canto vertical se lee como una moneda).
func _malla_cubierta(p: Dictionary) -> ArrayMesh:
	var radio := float(p.get("plataformaRadio", 50.0))
	var talud := float(p.get("talud", 10.0))
	var base := base_de(p)
	var o := origen_de(p)
	# Tierra compactada, no hormigon: el muelle, la pista y las bahias ya traen
	# su propio pavimento en el modelo. Una losa oscura del tamaño de toda la
	# huella se leia desde el aire como una moneda puesta sobre el terreno.
	# En sRGB (vertex_color_is_srgb): con la luz del juego -sol 2,6- un albedo
	# lineal de 0,34 ya salia blanco.
	var col_losa := Color(0.40, 0.37, 0.33)
	var col_borde := Color(0.50, 0.40, 0.18)
	var col_talud := Color(0.52, 0.44, 0.33)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var borde: Array[Vector3] = []
	var pie: Array[Vector3] = []
	for k in range(LADOS):
		var a := TAU * float(k) / float(LADOS)
		var h := Vector3(cos(a), 0.0, sin(a))
		borde.append(h * radio)
		# pie del talud: el terreno bajo el punto a radio + talud del plano
		var loc := h * (radio + talud)
		var dir := (o + base * loc).normalized()
		var r := TERRENO.surface_radius(dir, planet_radius, terrain_seed, sea_level)
		var q := base.inverse() * (dir * r - o)
		pie.append(Vector3(q.x, minf(q.y, -0.2) - 0.8, q.z))
	# Godot toma como cara frontal la de giro HORARIO vista desde fuera. Con la
	# losa al reves la normal se invierte en el sombreado (el material no tiene
	# culling) y la cubierta salia iluminada por debajo: azul oscura a pleno sol.
	var tri := func(a: Vector3, b: Vector3, c: Vector3) -> void:
		st.add_vertex(a)
		st.add_vertex(c)
		st.add_vertex(b)
	for k in range(LADOS):
		var k2 := (k + 1) % LADOS
		# losa
		st.set_color(col_losa)
		st.set_normal(Vector3.UP)
		tri.call(Vector3(0.0, -0.01, 0.0), borde[k2] + Vector3(0.0, -0.01, 0.0), borde[k] + Vector3(0.0, -0.01, 0.0))
		# franja de borde (un canto de 30 cm con color de aviso)
		var e0 := borde[k] + Vector3(0.0, -0.01, 0.0)
		var e1 := borde[k2] + Vector3(0.0, -0.01, 0.0)
		var d0 := borde[k] + Vector3(0.0, -0.35, 0.0)
		var d1 := borde[k2] + Vector3(0.0, -0.35, 0.0)
		st.set_color(col_borde)
		var nb := borde[k].normalized()
		st.set_normal(nb)
		tri.call(e0, e1, d0)
		tri.call(d0, e1, d1)
		# talud hasta el pie
		st.set_color(col_talud)
		var nt := (nb + Vector3.UP * 0.6).normalized()
		st.set_normal(nt)
		tri.call(d0, d1, pie[k])
		tri.call(pie[k], d1, pie[k2])
	return st.commit()


# ------------------------------------------------------------
#  Cajas en los muelles y en el suelo de este planeta
#
#  Las del muelle cuelgan del holder de su puesto (solo si esta montado),
#  en su ranura: el pale mide 0,14 y la segunda altura se apoya en la
#  primera. Las del suelo cuelgan de este nodo, en coordenadas del planeta.
#  Nada de esto tiene colision: se levantan apuntando (CargaAPie.gd).
# ------------------------------------------------------------

func _sincroniza_cajas() -> void:
	var vigentes := {}
	var red := NetworkManager
	for c in red.cajas.values():
		var u: Dictionary = c.get("ubicacion", {})
		var tipo := str(u.get("tipo", ""))
		var t := Transform3D()
		var padre: Node3D = null
		if tipo == "muelle":
			var pid := str(u.get("puestoId", ""))
			var holder := nodo_de(pid)
			if holder == null:
				continue
			var datos: Dictionary = _puestos[pid]["datos"]
			var m: Dictionary = red.modelo_de_puesto(datos)
			var ranuras: Array = m.get("ranuras", [])
			var n := int(u.get("ranura", 1))
			if n < 1 or n > ranuras.size():
				continue
			var pos: Array = (ranuras[n - 1] as Dictionary).get("pos", [0, 0, 0])
			var y := float(pos[1])
			if int(u.get("nivel", 0)) > 0:
				y += _alto_debajo(pid, n)
			t = Transform3D(Basis(), Vector3(float(pos[0]), y, float(pos[2])))
			padre = holder
		elif tipo == "suelo":
			var dir := Vector3(float(u.get("nx", 0.0)), float(u.get("ny", 1.0)), float(u.get("nz", 0.0)))
			if str(u.get("planetId", "")) != planet_id:
				continue
			var arriba := dir.normalized()
			var semilla := Vector3.UP if absf(arriba.y) < 0.9 else Vector3.RIGHT
			var x := semilla.cross(arriba).normalized()
			var z := x.cross(arriba).normalized()
			var b := Basis(x, arriba, z).rotated(arriba, float(u.get("giro", 0.0)))
			t = Transform3D(b, arriba * float(u.get("r", planet_radius)))
			padre = self
		else:
			continue
		var id := str(c.get("id", ""))
		vigentes[id] = true
		var nodo = _cajas_nodos.get(id)
		if nodo == null or not is_instance_valid(nodo) or (nodo as Node).get_parent() != padre 				or str((nodo as Node).get_meta("aspecto", "")) != _aspecto(c):
			if nodo != null and is_instance_valid(nodo):
				(nodo as Node).queue_free()
			nodo = MODELOS_CAJA.instancia(c)
			(nodo as Node3D).name = "Caja_" + id
			(nodo as Node).set_meta("caja_id", id)
			(nodo as Node).set_meta("aspecto", _aspecto(c))
			padre.add_child(nodo)
			_cajas_nodos[id] = nodo
		(nodo as Node3D).transform = t
	for id in _cajas_nodos.keys():
		if not vigentes.has(id):
			var sobra = _cajas_nodos[id]
			if sobra != null and is_instance_valid(sobra):
				(sobra as Node).queue_free()
			_cajas_nodos.erase(id)


func _aspecto(c: Dictionary) -> String:
	return str(c.get("talla", "")) + "_" + str(c.get("categoria", ""))


func _alto_debajo(puesto_id: String, ranura: int) -> float:
	for c in NetworkManager.cajas.values():
		var u: Dictionary = c.get("ubicacion", {})
		if str(u.get("tipo", "")) == "muelle" and str(u.get("puestoId", "")) == puesto_id 				and int(u.get("ranura", 0)) == ranura and int(u.get("nivel", 0)) == 0:
			return NetworkManager.medidas_caja(str(c.get("talla", "M"))).y
	return 0.8


# Las cajas dibujadas a menos de `radio` de `pos` (global): [{id, nodo, d}],
# de la mas cercana a la mas lejana. Lo usa CargaAPie.gd para apuntar.
func cajas_cerca(pos: Vector3, radio: float) -> Array:
	var out: Array = []
	for id in _cajas_nodos.keys():
		var n = _cajas_nodos[id]
		if n == null or not is_instance_valid(n):
			continue
		var d := (n as Node3D).global_position.distance_to(pos)
		if d <= radio:
			out.append({"id": id, "nodo": n, "d": d})
	out.sort_custom(func(a, b): return a["d"] < b["d"])
	return out


# El puesto (datos) en cuya cubierta esta `pos` (global), o vacio.
func puesto_en(pos: Vector3) -> Dictionary:
	var dir := to_local(pos).normalized()
	for id in _puestos.keys():
		var p: Dictionary = _puestos[id]["datos"]
		if NetworkManager.en_puesto(p, dir):
			return p
	return {}


# El puesto cuya terminal de contratos esta a menos de `radio` de `pos`
# (global), o vacio. Lo usa CargaAPie.gd para ofrecer la [E].
func terminal_cerca(pos: Vector3, radio: float) -> Dictionary:
	for id in _puestos.keys():
		var holder := nodo_de(id)
		if holder == null:
			continue
		var datos: Dictionary = _puestos[id]["datos"]
		var m: Dictionary = NetworkManager.modelo_de_puesto(datos)
		var t: Array = (m.get("terminal", {}) as Dictionary).get("pos", [])
		if t.size() < 3:
			continue
		if holder.to_global(Vector3(float(t[0]), float(t[1]), float(t[2]))).distance_to(pos) <= radio:
			return datos
	return {}
