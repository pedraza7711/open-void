extends Node3D

# ============================================================
#  SALVAMENTO
#
#  Los incidentes del mar (server/salvamento.js), vistos y resueltos:
#
#    naufragio — balsas naranjas con un naufrago y una bengala que parpadea.
#                Se recogen nadando hasta ellas o amarizando al lado.
#    pecio     — un casco escorado y medio hundido en un bajio, con boyas
#                amarillas en los puntos que quedan por registrar.
#    alijo     — unas cajas y una boya junto a la costa. No se pintan hasta
#                que el escaneo (R) lo encuentra de cerca.
#
#  Y en TIERRA (medio "tierra"), para ir en speeder o andando:
#
#    restos    — una nave estrellada tierra adentro, humeando, con su carga
#                desperdigada en montones de cajas por registrar.
#    zulo      — contrabando enterrado: cajas medio tapadas y una baliza. Como
#                el alijo, no se pinta hasta que el escaner lo encuentra.
#    carguero  — (fase 4, A DOS) un carguero pesado partido en dos secciones.
#                Cada una tiene su JUNTA (luz roja, junto al casco) y su
#                AMARRE (anillo azul, fuera): uno corta a pie en la junta y
#                otro sostiene en el amarre, en el speeder o con la nave
#                posada. Las dos acciones se piden solas al estar en el sitio
#                y el servidor suelta la seccion cuando las dos coinciden.
#
#  Montado en el speeder, "uno" es el speeder (grupo speeder_montado): desde
#  el se escanea y se registra pasando al lado (ALCANCE_SPEEDER).
#
#  Todo flota con las olas (OlasMar). Las acciones van solas: al llegar
#  nadando (o amarizando, para los naufragos) se le pide al servidor, que es
#  quien comprueba la distancia y reparte. Tambien: los avisos al acercarse,
#  el texto del escaneo, los puntos del radar (`en_radar`) y lo que va
#  saliendo. Lo crea MainManager, como los cardumenes.
# ============================================================

const PatchTerrain = preload("res://scripts/PlanetTerrain.gd")
const OLAS := preload("res://scripts/OlasMar.gd")
const AMBIENTE := preload("res://scripts/AmbientePlaneta.gd")

const VER_DESDE := 3000.0
const RADAR_DESDE := 2500.0
const AVISO_DESDE := 90.0
const ESCANEO_ALCANCE := 40000.0
const ALIJO_ESCANEO := 1500.0      # m: de mas lejos el escaner no lo distingue
const ALCANCE_PIE := 3.5           # algo menos que el servidor (4,5), por el retraso
const ALCANCE_NAVE := 25.0         # idem (30)
const ALCANCE_SPEEDER := 6.5       # idem (8), montado en el speeder
const PECIO_GLB := "res://assets/salvamento/pecio.glb"
# Los restos en tierra: el casco de la Freelancer (la plantilla del trafico de
# ambiente, tren y rampa recogidos), chamuscado. La carga, con las cajas de
# decorar la casa, va desperdigada alrededor (server: CARGA_RESTOS).
const TRAFICO := preload("res://scripts/TraficoAmbiental.gd")
const CAJAS_RESTOS := ["nv_pale_cajas", "nv_cajas_apiladas", "nv_caja_sellada", "nv_caja_suministros",
	"nv_caja_municion", "nv_caja_herramientas", "nv_caja_alargada"]
const ESCALA_CAJAS := 1.6
const HOLLIN := """
shader_type spatial;
render_mode blend_mul, unshaded, cull_back;
varying vec3 lp;
void vertex() { lp = VERTEX; }
float h3(vec3 p) { p = fract(p * 0.3183099 + 0.1); p *= 17.0; return fract(p.x * p.y * p.z * (p.x + p.y + p.z)); }
float ruido(vec3 x) {
	vec3 i = floor(x); vec3 f = fract(x); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(h3(i), h3(i + vec3(1, 0, 0)), f.x), mix(h3(i + vec3(0, 1, 0)), h3(i + vec3(1, 1, 0)), f.x), f.y),
		mix(mix(h3(i + vec3(0, 0, 1)), h3(i + vec3(1, 0, 1)), f.x), mix(h3(i + vec3(0, 1, 1)), h3(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}
void fragment() {
	float n = ruido(lp * 0.18) * 0.6 + ruido(lp * 0.7) * 0.3 + ruido(lp * 2.5) * 0.1;
	float hollin = smoothstep(0.36, 0.6, n);
	ALBEDO = mix(vec3(0.66, 0.6, 0.55), vec3(0.07, 0.06, 0.05), hollin);
}
"""

const ICONO := {"naufragio": "🛟", "pecio": "⚓", "alijo": "📦", "restos": "💥", "zulo": "🗝️", "carguero": "🏗️"}
const COLOR_RADAR := {"naufragio": Color(1.0, 0.45, 0.2), "pecio": Color(0.95, 0.85, 0.3), "alijo": Color(0.7, 1.0, 0.5),
	"restos": Color(1.0, 0.6, 0.25), "zulo": Color(0.7, 1.0, 0.5), "carguero": Color(0.4, 0.75, 1.0)}
# El carguero a dos: alcances algo por debajo de los del servidor (10 y 40 m), por el retraso.
const ALCANCE_AMARRE_SPEEDER := 8.5
const ALCANCE_AMARRE_NAVE := 34.0
const ESCALA_CARGUERO := 1.35
## Como va el desguace a dos: {rol, falta, t} del ultimo "esperando".
var desguace: Dictionary = {}

var main: Node = null
## Para el radar: [{x, y, dist, tipo}].
var en_radar: Array = []
## Los alijos ya encontrados con el escaner.
var revelados: Dictionary = {}
## Lo que les queda al radar y al escaner (1 = todo): baja en una ventisca
## (AmbientePlaneta.merma_radar_en, la cuenta de server/clima.js).
var merma := 1.0
var _merma_t := 0.0

var _vis: Dictionary = {}          # id -> {nodo, piezas: {idx: Node3D}, tipo}
var _pedido: Dictionary = {}       # "id:idx" -> ms del ultimo intento
var _avisado: Dictionary = {}      # id -> true
var _t := 0.0
var _mats := {}


func _ready() -> void:
	name = "Salvamento"
	top_level = true
	_mats["balsa"] = _mat(Color(1.0, 0.42, 0.08), 0.6)
	_mats["persona"] = _mat(Color(0.95, 0.8, 0.2), 0.7)
	_mats["casco"] = _mat(Color(0.22, 0.16, 0.13), 0.9, 0.3)
	_mats["oxido"] = _mat(Color(0.45, 0.22, 0.1), 0.95)
	_mats["boya"] = _mat(Color(1.0, 0.85, 0.1), 0.4, 0.0, Color(1.0, 0.7, 0.1), 1.5)
	_mats["caja"] = _mat(Color(0.3, 0.33, 0.25), 0.8)
	_mats["bengala"] = _mat(Color(1.0, 0.15, 0.1), 0.3, 0.0, Color(1.0, 0.1, 0.05), 6.0)
	_mats["amarre"] = _mat(Color(0.25, 0.55, 1.0), 0.4, 0.2, Color(0.2, 0.5, 1.0), 2.5)
	var red := get_node_or_null("/root/NetworkManager")
	if red != null:
		red.salvamento_noticia.connect(_al_noticia)
		red.salvamento_resultado.connect(_al_resultado)
		red.salvamento_pago.connect(_al_pago)


static func _mat(c: Color, rugoso: float, metal: float = 0.0, emite: Color = Color.BLACK, energia: float = 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = rugoso
	m.metallic = metal
	if energia > 0.0:
		m.emission_enabled = true
		m.emission = emite
		m.emission_energy_multiplier = energia
	return m


func _malla(mesh: Mesh, mat: Material, padre: Node3D, pos: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	padre.add_child(mi)
	return mi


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
	return mejor if md < 8000.0 else null


func _r_mar(pl: Node3D) -> float:
	var r := float(pl.planet_radius)
	return r + PatchTerrain.MIN_HEIGHT + float(pl.sea_level) * PatchTerrain.amplitud(r)


# Donde esta "uno" ahora: el piloto si va a pie, si no la nave.
func _yo() -> Dictionary:
	var nave: Node3D = main.local_ship_node if main != null else null
	if nave == null or not is_instance_valid(nave):
		return {}
	var sp := get_tree().get_first_node_in_group("speeder_montado") as Node3D
	if sp != null and is_instance_valid(sp):
		return {"pos": sp.global_position, "a_pie": true, "nave": nave, "speeder": true, "morro": sp.morro_mundo()}
	# A pie va por ModoAPie (ciudades) o por HangarInterior, que es como se
	# baja con [F] junto a la nave posada en el campo (current_hangar_node).
	var pie = main.get("modo_a_pie")
	if (pie != null and pie.has_method("a_pie") and pie.a_pie()) or main.get("current_hangar_node") != null:
		var piloto := get_tree().get_first_node_in_group("piloto_a_pie") as Node3D
		if piloto != null and is_instance_valid(piloto):
			return {"pos": piloto.global_position, "a_pie": true, "nave": nave}
	return {"pos": nave.global_position, "a_pie": false, "nave": nave,
		"amarizada": bool(nave.get("amarizada")) and bool(nave.get("is_landed"))}


func _incidentes(planeta: Node3D) -> Array:
	var red := get_node_or_null("/root/NetworkManager")
	if red == null:
		return []
	var pid := str(planeta.player_id)
	var out: Array = []
	for inc in red.salvamento:
		if inc is Dictionary and str(inc.get("planetId", "")) == pid:
			out.append(inc)
	return out


func _visible(inc: Dictionary) -> bool:
	return not bool(inc.get("oculto", false)) or revelados.has(str(inc.get("id", "")))


func _limpia(id: String) -> void:
	if _vis.has(id):
		(_vis[id]["nodo"] as Node).queue_free()
		_vis.erase(id)


func _process(delta: float) -> void:
	_t += delta
	en_radar = []
	var yo := _yo()
	if yo.is_empty():
		for id in _vis.keys():
			_limpia(id)
		return
	var planeta := _planeta_cerca(yo["pos"])
	if planeta == null:
		for id in _vis.keys():
			_limpia(id)
		return
	var con_mar := float(planeta.get("sea_level")) > 0.0
	var c := planeta.global_position
	_merma_t -= delta
	if _merma_t <= 0.0:
		_merma_t = 1.0
		merma = AMBIENTE.merma_radar_en(planeta, yo["pos"])
	var r_mar := _r_mar(planeta)
	var r := float(planeta.planet_radius)
	var cam := get_viewport().get_camera_3d()
	var ref: Vector3 = cam.global_position if cam != null else yo["pos"]
	var arriba: Vector3 = ((yo["pos"] as Vector3) - c).normalized()
	var nave: Node3D = yo["nave"]
	var morro: Vector3 = yo.get("morro", nave.global_transform.basis.z)
	morro = morro - arriba * morro.dot(arriba)
	if morro.length_squared() < 0.000001:
		morro = (Vector3.UP if absf(arriba.y) < 0.9 else Vector3.RIGHT) - arriba * arriba.dot(Vector3.UP if absf(arriba.y) < 0.9 else Vector3.RIGHT)
	morro = morro.normalized()
	var derecha := morro.cross(arriba).normalized()
	var vistos := {}
	var ahora := Time.get_ticks_msec()
	for inc in _incidentes(planeta):
		var id := str(inc.get("id", ""))
		var tipo := str(inc.get("tipo", ""))
		var n := Vector3(float(inc.get("nx", 0)), float(inc.get("ny", 0)), float(inc.get("nz", 0))).normalized()
		var tierra := _en_tierra(inc)
		if not tierra and not con_mar:
			continue
		var centro := c + n * (_suelo(planeta, n) if tierra else r_mar)
		var arco: float = acos(clampf(n.dot(arriba), -1.0, 1.0)) * r
		if not _visible(inc):
			continue
		if arco < RADAR_DESDE * merma:
			var v := centro - (yo["pos"] as Vector3)
			var vh := v - arriba * v.dot(arriba)
			en_radar.append({"x": vh.dot(derecha), "y": vh.dot(morro), "dist": arco, "tipo": tipo})
		if arco < AVISO_DESDE and not _avisado.has(id) and main.has_method("avisa"):
			_avisado[id] = true
			main.avisa({
				"naufragio": "🛟 Náufragos en el agua: nada hasta las balsas o amariza a su lado (a menos de 30 m) para subirlos a bordo.",
				"pecio": "⚓ Pecio encallado: nada hasta las boyas amarillas para registrar el casco.",
				"alijo": "📦 El alijo está aquí: nada hasta la boya para abrirlo.",
				"restos": "💥 Una Laborer estrellada: la carga ha salido despedida. Pasa junto a cada montón de cajas (luz ámbar) para registrarlo.",
				"zulo": "🗝️ El zulo está aquí: acércate a la baliza para desenterrarlo.",
				"carguero": "🏗️ El carguero partido: hacen falta DOS. Uno corta a pie en la junta (luz roja) mientras otro "
					+ tr("sostiene la sección desde el amarre (anillo azul) con el speeder o con la nave posada."),
			}.get(tipo, ""))
		if minf(centro.distance_to(ref), centro.distance_to(yo["pos"])) < VER_DESDE:
			vistos[id] = true
			_pinta(inc, planeta, n, r_mar)
		# Lo que se resuelve solo al llegar.
		for e in inc.get("elementos", []):
			if bool(e.get("hecho", false)):
				continue
			var ne := Vector3(float(e["nx"]), float(e["ny"]), float(e["nz"])).normalized()
			var pe: Vector3 = c + ne * (_suelo(planeta, ne) if tierra else r_mar)
			var d := (yo["pos"] as Vector3).distance_to(pe)
			if tierra:
				# En tierra, como el servidor: el arco sobre el suelo. La
				# altura de `_suelo` no es la de la malla que se pisa, y en 3D
				# unos metros de desnivel dejaban la baliza siempre "lejos".
				d = acos(clampf(ne.dot(arriba), -1.0, 1.0)) * r
			var cerca := false
			if e.has("ax"):
				# A dos: a pie (sin speeder) en la junta corta; en el speeder o
				# con la nave posada en el amarre, sostiene.
				var na := Vector3(float(e["ax"]), float(e["ay"]), float(e["az"])).normalized()
				var da: float = acos(clampf(na.dot(arriba), -1.0, 1.0)) * r
				if yo["a_pie"] and bool(yo.get("speeder", false)):
					cerca = da < ALCANCE_AMARRE_SPEEDER
				elif yo["a_pie"]:
					cerca = d < (Ajustes.f("salv_alcance_pie", ALCANCE_PIE / 0.7777778) * 0.7777778) + 0.5
				else:
					cerca = da < ALCANCE_AMARRE_NAVE and bool((yo["nave"] as Node3D).get("is_landed"))
			elif yo["a_pie"] and bool(yo.get("speeder", false)):
				cerca = d < (Ajustes.f("salv_alcance_speeder", ALCANCE_SPEEDER / 0.8125) * 0.8125) + 1.0
			elif yo["a_pie"]:
				cerca = d < (Ajustes.f("salv_alcance_pie", ALCANCE_PIE / 0.7777778) * 0.7777778) + 1.5   # la altura de la ola: se mira en 3D
			elif tipo == "naufragio" and bool(yo.get("amarizada", false)):
				cerca = d < (Ajustes.f("salv_alcance_nave", ALCANCE_NAVE / 0.8333333) * 0.8333333) + 4.0
			var clave := "%s:%d" % [id, int(e["idx"])]
			if cerca and ahora - int(_pedido.get(clave, -10000)) > 1200:
				_pedido[clave] = ahora
				var red := get_node_or_null("/root/NetworkManager")
				if red != null:
					red.send_salvamento_accion(id, int(e["idx"]))
	for id in _vis.keys():
		if not vistos.has(id):
			_limpia(id)


func _pinta(inc: Dictionary, planeta: Node3D, n: Vector3, r_mar: float) -> void:
	var id := str(inc.get("id", ""))
	var tipo := str(inc.get("tipo", ""))
	if not _vis.has(id):
		_vis[id] = _nuevo(inc)
	var v: Dictionary = _vis[id]
	var c := planeta.global_position
	var t := OLAS.reloj()
	var hechos := {}
	for e in inc.get("elementos", []):
		if bool(e.get("hecho", false)):
			hechos[int(e["idx"])] = true
	var tierra := _en_tierra(inc)
	if tipo == "pecio" or tipo == "restos" or tipo == "carguero":
		# El casco no flota: esta encallado (o estrellado, medio enterrado y
		# mas escorado). Solo las boyas suben y bajan.
		var h := Vector3(float(inc.get("hx", 0)), float(inc.get("hy", 0)), float(inc.get("hz", 1)))
		h = (h - n * h.dot(n)).normalized()
		var lado := n.cross(h).normalized()
		var base := Basis(lado, n, h)
		# La Freelancer, de panza y con el morro clavado; el barco, escorado.
		var esc := base.rotated(h, deg_to_rad(11.0 if tierra else 24.0)).rotated(lado, deg_to_rad(7.0 if tierra else -5.0))
		var r_base := (_suelo(planeta, n) - 2.2) if tierra else (r_mar - 1.8)
		if tipo == "carguero":
			# Partido y posado de panza, poco escorado; mas grande que el pecio.
			esc = base.rotated(h, deg_to_rad(5.0)).scaled(Vector3.ONE * ESCALA_CARGUERO)
			r_base = _suelo(planeta, n) - 1.5
		(v["nodo"] as Node3D).global_transform = Transform3D(esc, c + n * r_base)
		# Los amarres (anillos azules) de cada seccion que queda.
		for e2 in inc.get("elementos", []):
			var am: Node3D = (v.get("amarres", {}) as Dictionary).get(int(e2["idx"]))
			if am == null:
				continue
			am.visible = not bool(e2.get("hecho", false))
			var na := Vector3(float(e2.get("ax", 0)), float(e2.get("ay", 0)), float(e2.get("az", 0))).normalized()
			var ha := (h - na * h.dot(na)).normalized()
			am.global_transform = Transform3D(Basis(na.cross(ha).normalized(), na, ha), c + na * (_suelo(planeta, na) + 0.05))
			var lz := am.get_node_or_null("Luz") as OmniLight3D
			if lz != null:
				lz.light_energy = 2.0 if str(e2.get("sostiene", "")) != "" else (1.2 + 0.8 * sin(_t * 3.0))
		var llano := (v["nodo"] as Node3D).get_node_or_null("Llano") as Node3D
		if llano != null:
			llano.global_transform = Transform3D(base, c + n * _suelo(planeta, n))
	for e in inc.get("elementos", []):
		var idx := int(e["idx"])
		var pieza: Node3D = v["piezas"].get(idx)
		if pieza == null:
			continue
		pieza.visible = not hechos.has(idx)
		if not pieza.visible:
			continue
		var ne := Vector3(float(e["nx"]), float(e["ny"]), float(e["nz"])).normalized()
		var h2 := Vector3(float(inc.get("hx", 0)), float(inc.get("hy", 0)), float(inc.get("hz", 1)))
		h2 = (h2 - ne * h2.dot(ne)).normalized()
		if tierra:
			var bt := Basis(ne.cross(h2).normalized(), ne, h2).rotated(ne, float(idx) * 1.3)
			pieza.global_transform = Transform3D(bt, c + ne * (_suelo(planeta, ne) - 0.15))
			# La luz de emergencia de la carga de los restos parpadea; la de
			# la junta del carguero, mas deprisa si alguien esta cortando.
			var luz_c := pieza.get_node_or_null("Luz") as OmniLight3D
			if luz_c != null:
				var rapido := 4.0 if str(e.get("corta", "")) != "" else 0.8
				luz_c.light_energy = 2.5 if fmod(_t * rapido + idx * 0.37, 1.0) < 0.3 else 0.0
			continue
		var ola := OLAS.altura_en(planeta, c + ne * r_mar, t)
		var b := Basis(ne.cross(h2).normalized(), ne, h2).rotated(ne, float(idx) * 1.3 + sin(_t * 0.3 + idx) * 0.3)
		pieza.global_transform = Transform3D(b, c + ne * (r_mar + ola + 0.1))
		# La bengala de los naufragos parpadea.
		var luz := pieza.get_node_or_null("Luz") as OmniLight3D
		if luz != null:
			luz.light_energy = 3.0 if fmod(_t + idx * 0.37, 1.0) < 0.5 else 0.4


func _nuevo(inc: Dictionary) -> Dictionary:
	var id := str(inc.get("id", ""))
	var tipo := str(inc.get("tipo", ""))
	var nodo := Node3D.new()
	nodo.name = "Incidente_" + id
	nodo.top_level = true
	add_child(nodo)
	var piezas := {}
	var con_casco := tipo == "pecio" or tipo == "restos" or tipo == "carguero"
	var modelo_pecio: PackedScene = load(PECIO_GLB) if (tipo == "pecio" or tipo == "carguero") and ResourceLoader.exists(PECIO_GLB) else null
	var amarres := {}
	if tipo == "restos" and _freelancer_estrellada(nodo, int(inc.get("semilla", 0))):
		pass
	elif modelo_pecio != null:
		# El casco: un carguero de 34 m partido en dos (tools/blender_pecio.py).
		nodo.add_child(modelo_pecio.instantiate())
	elif con_casco:
		# Sin el glb: el carguero de cajas de antes.
		var caja := BoxMesh.new()
		caja.size = Vector3(9.0, 7.0, 34.0)
		_malla(caja, _mats["casco"], nodo)
		var puente := BoxMesh.new()
		puente.size = Vector3(6.0, 5.0, 7.0)
		_malla(puente, _mats["oxido"], nodo, Vector3(0, 5.5, -9.0))
		var mastil := CylinderMesh.new()
		mastil.top_radius = 0.25
		mastil.bottom_radius = 0.35
		mastil.height = 9.0
		_malla(mastil, _mats["oxido"], nodo, Vector3(0, 10.0, -9.0))
	for e in inc.get("elementos", []):
		var p := Node3D.new()
		p.top_level = true
		nodo.add_child(p)
		piezas[int(e["idx"])] = p
		if tipo == "naufragio":
			var balsa := CylinderMesh.new()
			balsa.top_radius = 1.2
			balsa.bottom_radius = 1.1
			balsa.height = 0.4
			_malla(balsa, _mats["balsa"], p, Vector3(0, 0.2, 0))
			var cuerpo := CapsuleMesh.new()
			cuerpo.radius = 0.28
			cuerpo.height = 1.3
			_malla(cuerpo, _mats["persona"], p, Vector3(0.2, 0.9, 0))
			var bengala := SphereMesh.new()
			bengala.radius = 0.12
			bengala.height = 0.24
			_malla(bengala, _mats["bengala"], p, Vector3(0.55, 1.9, 0))
			var luz := OmniLight3D.new()
			luz.name = "Luz"
			luz.light_color = Color(1.0, 0.2, 0.1)
			luz.omni_range = 25.0
			luz.position = Vector3(0.55, 2.1, 0)
			p.add_child(luz)
		elif tipo == "pecio":
			var boya := SphereMesh.new()
			boya.radius = 0.6
			boya.height = 1.0
			_malla(boya, _mats["boya"], p, Vector3(0, 0.3, 0))
		elif tipo == "restos":
			_carga_tirada(p, int(inc.get("semilla", 0)) + int(e["idx"]) * 31)
		elif tipo == "carguero":
			# La junta: una placa con chispas y una luz roja.
			var placa := BoxMesh.new()
			placa.size = Vector3(1.6, 2.2, 0.3)
			_malla(placa, _mats["oxido"], p, Vector3(0, 1.1, 0))
			var chispa := SphereMesh.new()
			chispa.radius = 0.18
			chispa.height = 0.36
			_malla(chispa, _mats["bengala"], p, Vector3(0, 1.6, 0.25))
			var luz_j := OmniLight3D.new()
			luz_j.name = "Luz"
			luz_j.light_color = Color(1.0, 0.25, 0.1)
			luz_j.omni_range = 14.0
			luz_j.position = Vector3(0, 2.0, 0.6)
			p.add_child(luz_j)
			# El amarre: un anillo azul en el suelo con su mastil.
			var a := Node3D.new()
			a.top_level = true
			nodo.add_child(a)
			var anillo := TorusMesh.new()
			anillo.inner_radius = 3.2
			anillo.outer_radius = 3.7
			_malla(anillo, _mats["amarre"], a, Vector3(0, 0.1, 0))
			var mastil_a := CylinderMesh.new()
			mastil_a.top_radius = 0.07
			mastil_a.bottom_radius = 0.1
			mastil_a.height = 3.0
			_malla(mastil_a, _mats["amarre"], a, Vector3(3.45, 1.5, 0))
			var luz_a := OmniLight3D.new()
			luz_a.name = "Luz"
			luz_a.light_color = Color(0.3, 0.6, 1.0)
			luz_a.omni_range = 18.0
			luz_a.position = Vector3(3.45, 3.2, 0)
			a.add_child(luz_a)
			amarres[int(e["idx"])] = a
		elif tipo == "zulo":
			# Baliza de tierra: un mastil con la luz amarilla arriba, para
			# verla entre la hierba; en el zulo, las cajas medio enterradas.
			var palo := CylinderMesh.new()
			palo.top_radius = 0.06
			palo.bottom_radius = 0.09
			palo.height = 2.6
			_malla(palo, _mats["oxido"], p, Vector3(0, 1.3, 0))
			var luz_b := SphereMesh.new()
			luz_b.radius = 0.32
			luz_b.height = 0.64
			_malla(luz_b, _mats["boya"], p, Vector3(0, 2.75, 0))
			if tipo == "zulo":
				for k in 3:
					var cz := BoxMesh.new()
					cz.size = Vector3(1.2, 0.9, 1.6)
					_malla(cz, _mats["caja"], p, Vector3((k - 1) * 1.4 + 1.6, -0.15 + (0.35 if k == 1 else 0.0), 0.2 * k))
		else:
			for k in 3:
				var cj := BoxMesh.new()
				cj.size = Vector3(1.2, 0.9, 1.6)
				_malla(cj, _mats["caja"], p, Vector3((k - 1) * 1.4, 0.1 + (0.5 if k == 1 else 0.0), 0.2 * k))
			var boya2 := SphereMesh.new()
			boya2.radius = 0.4
			boya2.height = 0.8
			_malla(boya2, _mats["boya"], p, Vector3(0, 0.5, 2.0))
	if tipo == "restos" or tipo == "carguero":
		_humo(nodo)
	return {"nodo": nodo, "piezas": piezas, "tipo": tipo, "amarres": amarres}


# El casco de la Freelancer estrellada: chamuscado, con llamas y chatarra
# alrededor. false si no hay modelo (entonces sale el barco de cajas).
func _freelancer_estrellada(nodo: Node3D, semilla: int) -> bool:
	if not TRAFICO._prepara_plantilla():
		return false
	if not _mats.has("hollin"):
		var sh := Shader.new()
		sh.code = HOLLIN
		var hm := ShaderMaterial.new()
		hm.shader = sh
		_mats["hollin"] = hm
		_mats["chatarra"] = _mat(Color(0.12, 0.11, 0.1), 0.85, 0.6)
	# Medio giro sobre Y: el .glb mira a -Z y aqui el morro va a +Z (`h`).
	var casco := Node3D.new()
	casco.transform = Transform3D(Basis(Vector3(-1, 0, 0), Vector3(0, 1, 0), Vector3(0, 0, -1)), Vector3.ZERO)
	nodo.add_child(casco)
	for pl in TRAFICO._plantilla:
		var mi := MeshInstance3D.new()
		mi.mesh = pl["mesh"]
		mi.transform = pl["xf"]
		var mats: Array = pl["mats"]
		for i in mats.size():
			if mats[i] != null:
				mi.set_surface_override_material(i, mats[i])
		mi.material_overlay = _mats["hollin"]
		casco.add_child(mi)
	var azar := RandomNumberGenerator.new()
	azar.seed = semilla
	# Llamas en el ala hundida, en un motor y en el morro.
	for donde in [Vector3(-11.0, 2.5, 2.0), Vector3(4.0, 4.5, -14.0), Vector3(1.5, 3.0, 15.0)]:
		_llamas(nodo, donde)
	# Chatarra: chapas y trozos sueltos por el suelo. Van en "Llano", que
	# sigue el suelo y no la inclinacion del casco (lo coloca _pinta).
	var llano := Node3D.new()
	llano.name = "Llano"
	llano.top_level = true
	nodo.add_child(llano)
	for k in 14:
		var trozo := BoxMesh.new()
		trozo.size = Vector3(azar.randf_range(0.6, 3.0), azar.randf_range(0.08, 0.6), azar.randf_range(0.6, 2.5))
		var m := _malla(trozo, _mats["chatarra"], llano,
			Vector3(azar.randf_range(-22.0, 22.0), 0.0, azar.randf_range(-34.0, 26.0)))
		m.rotation = Vector3(azar.randf_range(-0.5, 0.5), azar.randf() * TAU, azar.randf_range(-0.5, 0.5))
	return true


# Un fuego pequeno que no se apaga: llamas de particulas y una luz naranja.
func _llamas(nodo: Node3D, donde: Vector3) -> void:
	var f := CPUParticles3D.new()
	f.amount = 28
	f.lifetime = 0.9
	var q := QuadMesh.new()
	q.size = Vector2(1.6, 1.6)
	var m := StandardMaterial3D.new()
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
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
	f.mesh = q
	f.direction = Vector3(0, 1, 0)
	f.spread = 15.0
	f.initial_velocity_min = 1.5
	f.initial_velocity_max = 3.0
	f.gravity = Vector3.ZERO
	f.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	f.emission_sphere_radius = 0.8
	var col := Gradient.new()
	col.set_color(0, Color(1.0, 0.75, 0.3, 0.9))
	col.set_color(1, Color(0.8, 0.15, 0.02, 0.0))
	f.color_ramp = col
	f.position = donde
	nodo.add_child(f)
	var luz := OmniLight3D.new()
	luz.light_color = Color(1.0, 0.5, 0.15)
	luz.light_energy = 2.0
	luz.omni_range = 14.0
	luz.position = donde + Vector3(0, 1.0, 0)
	nodo.add_child(luz)


# La carga que salio despedida: unas cajas de las de la casa, tiradas de
# cualquier manera, y una luz de emergencia ambar que parpadea encima.
func _carga_tirada(p: Node3D, semilla: int) -> void:
	var azar := RandomNumberGenerator.new()
	azar.seed = semilla
	var cuantas := azar.randi_range(3, 4)
	for k in cuantas:
		# La primera, las apiladas (1,5 m): encima va la luz.
		var nombre: String = CAJAS_RESTOS[1] if k == 0 else CAJAS_RESTOS[azar.randi() % CAJAS_RESTOS.size()]
		var ruta := "res://assets/decoracion/%s.glb" % nombre
		var esc: PackedScene = load(ruta) if ResourceLoader.exists(ruta) else null
		var caja: Node3D = esc.instantiate() if esc != null else null
		if caja == null:
			var bm := BoxMesh.new()
			bm.size = Vector3(0.7, 0.5, 0.7)
			caja = _malla(bm, _mats["caja"], p)
		else:
			p.add_child(caja)
		var ang := TAU * float(k) / float(cuantas) + azar.randf_range(-0.4, 0.4)
		var rr := 0.0 if k == 0 else azar.randf_range(1.0, 1.9)
		caja.position = Vector3(cos(ang) * rr, 0.0, sin(ang) * rr)
		caja.rotation = Vector3(0.0, azar.randf() * TAU, 0.0)
		if k > 0 and azar.randf() < 0.4:
			caja.rotation.z = azar.randf_range(-1.6, 1.6)   # volcada de lado
			caja.position.y = 0.25
		caja.scale = Vector3.ONE * ESCALA_CAJAS
	var foco := SphereMesh.new()
	foco.radius = 0.12
	foco.height = 0.24
	_malla(foco, _mats["boya"], p, Vector3(0, 1.6, 0))
	var luz := OmniLight3D.new()
	luz.name = "Luz"
	luz.light_color = Color(1.0, 0.7, 0.15)
	luz.omni_range = 9.0
	luz.position = Vector3(0, 1.8, 0)
	p.add_child(luz)


# Columna de humo de los restos: se ve de lejos y ayuda a encontrarlos.
func _humo(nodo: Node3D) -> void:
	var humo := CPUParticles3D.new()
	humo.name = "Humo"
	humo.amount = 60
	humo.lifetime = 9.0
	humo.local_coords = false
	var q := QuadMesh.new()
	q.size = Vector2(5.0, 5.0)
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
	humo.mesh = q
	humo.direction = Vector3(0, 1, 0)
	humo.spread = 12.0
	humo.initial_velocity_min = 3.0
	humo.initial_velocity_max = 5.0
	humo.gravity = Vector3.ZERO
	humo.scale_amount_min = 1.0
	humo.scale_amount_max = 2.2
	var curva := Curve.new()
	curva.add_point(Vector2(0, 0.5))
	curva.add_point(Vector2(1, 3.0))
	humo.scale_amount_curve = curva
	var col := Gradient.new()
	col.set_color(0, Color(0.16, 0.15, 0.14, 0.55))
	col.set_color(1, Color(0.4, 0.4, 0.42, 0.0))
	humo.color_ramp = col
	humo.position = Vector3(0, 3.0, 4.0)
	nodo.add_child(humo)


func _en_tierra(inc: Dictionary) -> bool:
	return str(inc.get("medio", "mar")) == "tierra"


# Radio del suelo en `n` (para lo de tierra).
func _suelo(planeta: Node3D, n: Vector3) -> float:
	return PatchTerrain.surface_radius(n, float(planeta.planet_radius), float(planeta.get("terrain_seed")),
		float(planeta.get("sea_level")))


func _al_noticia(texto: String) -> void:
	if main == null:
		return
	var noticias = main.get("noticias")
	if noticias != null:
		noticias.anuncia(texto)


func _al_resultado(d: Dictionary) -> void:
	if main == null or not main.has_method("avisa"):
		return
	if not bool(d.get("ok", false)):
		print("[SALVAMENTO] rechazado: ", d.get("motivo", "?"), " ", d.get("id", ""), " #", d.get("idx", ""))
		return
	var tipo := str(d.get("tipo", ""))
	if bool(d.get("esperando", false)):
		# A dos: este papel ya esta. Se avisa una vez cada pocos segundos.
		var ahora := Time.get_ticks_msec() / 1000.0
		if ahora - float(desguace.get("t", -100.0)) > 6.0 or str(desguace.get("rol", "")) != str(d.get("rol", "")):
			main.avisa(texto_espera(d))
		desguace = {"rol": str(d.get("rol", "")), "falta": str(d.get("falta", "")), "t": ahora}
		return
	if bool(d.get("coop", false)):
		desguace = {}
		main.avisa(texto_desguace(d))
		return
	if tipo == "naufrago" or tipo == "naufragio":
		main.avisa(tr("🛟 Náufrago a bordo (%d). Llévalos a cualquier ciudad: pagan por cada uno.") % int(d.get("rescatados", 0)))
		return
	var partes: Array = []
	for b in d.get("botin", []):
		partes.append(tr("%d× %s") % [int(b.get("n", 1)), _nombre(str(b.get("id", "")))])
	var txt: String = {"pecio": "⚓ Pecio registrado: ", "restos": "💥 Restos registrados: ",
		"zulo": "🗝️ Zulo desenterrado: "}.get(tipo, "📦 Alijo abierto: ") + ", ".join(partes)
	if (d.get("noCupo", []) as Array).size() > 0:
		txt += " (no te cabía todo en la mochila)"
	main.avisa(txt)


## Lo que se dice mientras se espera al otro piloto del desguace.
static func texto_espera(d: Dictionary) -> String:
	if bool(d.get("solo", false)):
		return "🏗️ No puedes cortar y sostener a la vez: hace falta otro piloto."
	if str(d.get("rol", "")) == "corta":
		return "🏗️ Cortando la junta… falta alguien que SOSTENGA la sección desde el anillo azul (speeder o nave posada)."
	return "🏗️ Sosteniendo la sección… falta alguien que CORTE la junta a pie (luz roja)."


## La seccion suelta: con quien, el botin y la paga.
func texto_desguace(d: Dictionary) -> String:
	var otros := []
	for p in d.get("pilotos", []):
		otros.append(str(p.get("nombre", "")))
	var partes: Array = []
	for b in d.get("botin", []):
		partes.append(tr("%d× %s") % [int(b.get("n", 1)), _nombre(str(b.get("id", "")))])
	var t := tr("🏗️ Sección suelta (%s)%s") % [" y ".join(otros), (": " + ", ".join(partes)) if not partes.is_empty() else ""]
	var rep: Array = d.get("reparto", [])
	if not rep.is_empty():
		t += tr(". El desguace paga %d cr, a repartir entre %d") % [int(d.get("recompensa", 0)), rep.size()]
	if bool(d.get("terminado", false)):
		t += ". ¡Carguero desguazado!"
	return t


func _al_pago(d: Dictionary) -> void:
	if main != null and main.has_method("avisa"):
		main.avisa(tr("💰 %d náufragos entregados en %s: +%d créditos") % [int(d.get("n", 0)), str(d.get("ciudad", "")), int(d.get("total", 0))])


func _nombre(id: String) -> String:
	var red := get_node_or_null("/root/NetworkManager")
	if red != null and red.get("catalogo_objetos") is Dictionary and (red.catalogo_objetos as Dictionary).has(id):
		return str(red.catalogo_objetos[id].get("nombre", id))
	return id.replace("_", " ")


## El escaneo: el incidente mas cercano, y si es un alijo cerca, lo descubre.
func escaneo() -> String:
	var yo := _yo()
	if yo.is_empty():
		return ""
	var planeta := _planeta_cerca(yo["pos"])
	if planeta == null:
		return ""
	var c := planeta.global_position
	var arriba: Vector3 = ((yo["pos"] as Vector3) - c).normalized()
	var r := float(planeta.planet_radius)
	var mejor: Dictionary = {}
	var md := INF
	# En una ventisca el escaner ve menos (lo mismo que el radar).
	merma = AMBIENTE.merma_radar_en(planeta, yo["pos"])
	for inc in _incidentes(planeta):
		var n := Vector3(float(inc.get("nx", 0)), float(inc.get("ny", 0)), float(inc.get("nz", 0))).normalized()
		var arco: float = acos(clampf(n.dot(arriba), -1.0, 1.0)) * r
		if bool(inc.get("oculto", false)):
			if arco > ALIJO_ESCANEO * merma:
				continue
			if not revelados.has(str(inc["id"])):
				revelados[str(inc["id"])] = true
		if arco < md:
			md = arco
			mejor = inc
	if mejor.is_empty() or md > ESCANEO_ALCANCE * merma:
		if merma < 0.95:
			return tr("🌨️ La ventisca ciega el escáner: no ve más allá de %d km") % int(maxf(1.0, round(ESCANEO_ALCANCE * merma / 1000.0)))
		return ""
	var tipo := str(mejor.get("tipo", ""))
	var que: String = {"naufragio": "Náufragos", "pecio": "Pecio encallado", "alijo": "Alijo localizado",
		"restos": "Nave estrellada", "zulo": "Zulo localizado", "carguero": "Carguero partido (a dos)"}.get(tipo, tipo)
	que = tr(que)
	var n2 := Vector3(float(mejor.get("nx", 0)), float(mejor.get("ny", 0)), float(mejor.get("nz", 0))).normalized()
	var morro: Vector3 = yo.get("morro", (yo["nave"] as Node3D).global_transform.basis.z)
	morro = morro - arriba * morro.dot(arriba)
	if morro.length_squared() < 0.000001:
		return tr("%s %s a unos %d km") % [ICONO.get(tipo, ""), que, int(maxf(1.0, round(md / 1000.0)))]
	morro = morro.normalized()
	var derecha := morro.cross(arriba).normalized()
	var v := (c + n2 * r) - (yo["pos"] as Vector3)
	var ang := atan2(v.dot(derecha), v.dot(morro))
	var sectores := ["delante", "delante a la derecha", "a la derecha", "detrás a la derecha",
		"detrás", "detrás a la izquierda", "a la izquierda", "delante a la izquierda"]
	var i := int(round(fposmod(ang, TAU) / (TAU / 8.0))) % 8
	if md < 1000.0:
		return tr("%s %s %s, a %d m") % [ICONO.get(tipo, ""), que, tr(sectores[i]), int(md)]
	return tr("%s %s %s, a unos %d km") % [ICONO.get(tipo, ""), que, tr(sectores[i]), int(maxf(1.0, round(md / 1000.0)))]
