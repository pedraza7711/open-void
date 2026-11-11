extends Node3D

# ============================================================
#  ESTACION ABANDONADA: el edificio
#
#  Construye, a partir del plano que manda el servidor (s_estacion, ver
#  server/estaciones.js), la estacion por la que se camina: un modulo del
#  kit (tools/blender_estacion_kit.py) por celda, girado, las paredes que
#  tapan los huecos sin salida, puertas correderas entre salas y pasillos,
#  las cajas de botin, las luces del tema y a los compañeros que estan
#  dentro.
#
#  Este nodo NO decide nada: que caja esta abierta, quien esta dentro y por
#  donde se sale lo dice el servidor. Aqui solo se dibuja y se da colision.
#
#  DONDE ESTA. Se monta en ORIGEN (lejos de todo) y su propia capa de
#  fisica (CAPA) y de dibujo (CAPA_VISUAL): la camara del piloto dentro
#  solo ve esa capa, asi que planetas, naves y sol no se dibujan ni
#  iluminan el interior aunque esten "ahi". Las coordenadas del plano son
#  locales a este nodo, que no gira: por eso sirve de pose_frame.
# ============================================================

const ORIGEN := Vector3(0.0, -3000.0, 0.0)
const CAPA := 32
const CAPA_VISUAL := 1 << 19
# Lo que solo paran los disparos, no el piloto: minas y torretas.
const CAPA_BLANCO := 64
const RUTA_KIT := "res://assets/estacion/"
# El interior de una base del desierto (desc.kit == "base") se monta con su kit:
# las mismas piezas en el lenguaje del desierto, prefijo bi_, mas las salas
# colosales de 3 x 3 (tools/blender_base_interior_kit.py).
const KITS := {"estacion": ["res://assets/estacion/", "est_"], "base": ["res://assets/base_interior/", "bi_"]}
const RUTA_CAJAS := "res://assets/cajas/"
const AVATAR := preload("res://scripts/AvatarPersonaje.gd")
const PELIGROS := preload("res://scripts/PeligrosEstacion.gd")
const ROMANOS := ["", "I", "II", "III"]

# Cuantos pasos por el grafo de celdas se dibujan alrededor del piloto:
# en una estacion de pasillos no se ve mas alla, y dibujar las 32 celdas
# con sus luces seria pagar por lo que tapan las paredes.
const PASOS_VISIBLES := 3
const MAX_LUCES := 8
# SOMBRAS. Una luz puntual con sombra dibuja la escena seis veces (las caras
# de su cubo), asi que solo la llevan las LUCES_CON_SOMBRA mas cercanas al
# piloto: la de su celda y las de al lado. Lo lejano no se nota.
const LUCES_CON_SOMBRA := 3
static var sombras := true
const RADIO_PUERTA := 2.6
const DX := [0, 1, 0, -1]
const DZ := [-1, 0, 1, 0]

var desc: Dictionary = {}
var celda := 8.0
var _colisiones: Dictionary = {}
var _ruta_kit := RUTA_KIT
var _pre := "est_"
# Los efectos que marca el kit en cada pieza: [tipo, x, y, z, dx, dy, dz].
var _fx: Dictionary = {}
# Que lados canonicos de cada pieza tienen hueco (el resto de la pieza es pared).
var _huecos: Dictionary = {}
# Las salas grandes (2 x 2 celdas): id -> nodo de la pieza, que se ve si se ve
# cualquiera de sus celdas.
var _grandes: Dictionary = {}
var _escenas: Dictionary = {}
var _celdas: Array = []          # {nodo, luz, i, x, z, sala}
var _por_clave: Dictionary = {}
var _puertas: Array = []         # {hoja, cuerpo, cerrada_pos, eje, abierta, cerradura}
var _cajas: Dictionary = {}      # id -> {nodo, dato, abierta, marca}
var _avatares: Dictionary = {}   # id -> {nodo, objetivo, rumbo, previa, arma}
var _bolsas: Dictionary = {}     # id -> {nodo, dato}
# Los enemigos, con la misma forma que _avatares (y el cartel de su vida).
# La clave es "e:<id>", la misma que usa el servidor en sus disparos.
var _enemigos: Dictionary = {}
var _mat_luz: StandardMaterial3D
var _t_visible := 0.0
var _celda_piloto := -1
var mi_id := ""
var piloto: Node3D = null
var peligros: Node3D = null


func construye(p_desc: Dictionary, abiertas: Array) -> void:
	desc = p_desc
	celda = float(desc.get("celda", 8.0))
	var kit: Array = KITS.get(str(desc.get("kit", "estacion")), KITS["estacion"])
	_ruta_kit = str(kit[0])
	_pre = str(kit[1])
	name = "EstacionAbandonada"
	position = ORIGEN
	_carga_colisiones()
	var tema: Dictionary = desc.get("tema", {})
	var luz: Array = tema.get("luz", [0.9, 0.95, 1.0])
	var col := Color(float(luz[0]), float(luz[1]), float(luz[2]))
	# El material de las tiras de luz del kit (es_luz), del color del tema:
	# las mismas mallas, otra estacion.
	_mat_luz = StandardMaterial3D.new()
	_mat_luz.albedo_color = col
	_mat_luz.emission_enabled = true
	_mat_luz.emission = col
	_mat_luz.emission_energy_multiplier = 3.0

	for c in desc.get("celdas", []):
		_monta_celda(c, col, float(tema.get("decadencia", 0.3)))
	_monta_puertas()
	for cj in desc.get("cajas", []):
		_monta_caja(cj, abiertas.has(str(cj.get("id", ""))))
	_actualiza_visibles(true)


# Fase 4: los peligros (menos los que ya no estan) y las puertas con tarjeta
# que ya abrio alguien. Aparte de construye() porque lo trae s_estacion y no
# el plano.
func pon_fase4(puertas_abiertas: Array, peligros_fuera: Array) -> void:
	for id in puertas_abiertas:
		abre_cerradura(str(id), false)
	peligros = PELIGROS.new()
	add_child(peligros)
	peligros.monta(self, desc.get("peligros", []), peligros_fuera)


func nodo_celda(i: int) -> Node3D:
	return _celdas[i]["nodo"] if i >= 0 and i < _celdas.size() else null


# La luz de una sala, a medias y de otro color (una sala sin presion).
func atenua_luz(i: int, factor: float, col: Color) -> void:
	if i < 0 or i >= _celdas.size():
		return
	var c = _celdas[i]
	c["energia"] = float(c["energia"]) * factor
	c["luz"].light_energy = c["energia"]
	c["luz"].light_color = col


func _carga_colisiones() -> void:
	var f := FileAccess.open(_ruta_kit + "colisiones.json", FileAccess.READ)
	if f == null:
		push_error("[Estacion] sin colisiones.json")
		return
	var d = JSON.parse_string(f.get_as_text())
	if d is Dictionary:
		_colisiones = d.get("piezas", {})
		_fx = d.get("fx", {})
		_huecos = d.get("huecos", {})


func _escena(nombre: String) -> PackedScene:
	if not _escenas.has(nombre):
		_escenas[nombre] = load(_ruta_kit + nombre + ".glb") if ResourceLoader.exists(_ruta_kit + nombre + ".glb") else null
	return _escenas[nombre]


# Una pieza del kit, con su colision de cajas y todo en las capas de la
# estacion. `xf` es donde va, en coordenadas de la estacion.
func _pieza(nombre: String, xf: Transform3D, padre: Node3D) -> Node3D:
	var esc := _escena(nombre)
	if esc == null:
		push_warning("[Estacion] falta la pieza " + nombre)
		return null
	var n := esc.instantiate() as Node3D
	n.name = nombre
	n.transform = xf
	padre.add_child(n, true)
	_prepara_visual(n)
	var cajas: Array = _colisiones.get(nombre, [])
	if not cajas.is_empty():
		var cuerpo := StaticBody3D.new()
		cuerpo.collision_layer = CAPA
		cuerpo.collision_mask = 0
		n.add_child(cuerpo)
		for b in cajas:
			var col := CollisionShape3D.new()
			var forma := BoxShape3D.new()
			forma.size = Vector3(float(b[3]), float(b[4]), float(b[5]))
			col.shape = forma
			col.position = Vector3(float(b[0]), float(b[1]), float(b[2]))
			cuerpo.add_child(col)
	for f in _fx.get(nombre, []):
		_pon_fx(n, str(f[0]), Vector3(float(f[1]), float(f[2]), float(f[3])), Vector3(float(f[4]), float(f[5]), float(f[6])))
	return n


func _prepara_visual(n: Node) -> void:
	for m in n.find_children("*", "VisualInstance3D", true, false):
		m.layers = CAPA_VISUAL
	if n is VisualInstance3D:
		n.layers = CAPA_VISUAL
	for mi in n.find_children("*", "MeshInstance3D", true, false):
		var malla: Mesh = mi.mesh
		if malla == null:
			continue
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if sombras \
			else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		for k in malla.get_surface_count():
			var mat := malla.surface_get_material(k)
			if mat and (mat.resource_name == "es_luz" or mat.resource_name == "bi_luz"):
				mi.set_surface_override_material(k, _mat_luz)


func _giro(rot: int) -> Basis:
	# Un cuarto de vuelta N->E (horario visto desde arriba) es -90 grados
	# sobre Y en Godot. Ver la cabecera de server/estaciones.js.
	return Basis(Vector3.UP, -float(rot) * PI / 2.0)


func centro_celda(c: Dictionary) -> Vector3:
	return Vector3(float(c["x"]) * celda, 0.0, float(c["z"]) * celda)


func _monta_celda(c: Dictionary, col: Color, decadencia: float) -> void:
	var raiz := Node3D.new()
	raiz.name = "Celda%d" % int(c["i"])
	raiz.position = centro_celda(c)
	add_child(raiz)
	var mod := str(c["mod"])
	var nombre := _pre + "%s_v%d" % [mod, int(c.get("variante", 0))]
	var grande := int(c.get("grande", -1))
	if grande >= 0:
		# Sala grande: una sola pieza para sus cuatro celdas, centrada en el
		# bloque; la pone su primera celda (parte 0, la de menor x y z), en un
		# nodo propio que se ve si se ve cualquiera de las cuatro.
		if int(c.get("parte", 0)) == 0:
			var bloque := Node3D.new()
			bloque.name = "Grande%d" % grande
			# 2 x 2, o 3 x 3 las colosales de las bases (`tam`).
			var lado_b := float(int(c.get("tam", 2)) - 1) * 0.5
			bloque.position = centro_celda(c) + Vector3(celda * lado_b, 0.0, celda * lado_b)
			add_child(bloque)
			_pieza(nombre, Transform3D.IDENTITY, bloque)
			_grandes[grande] = bloque
	else:
		_pieza(nombre, Transform3D(_giro(int(c["rot"])), Vector3.ZERO), raiz)
	var es_sala := not mod.begins_with("pasillo")
	var puertas: Array = c["puertas"]
	# (Del JSON llegan como 0.0, 2.0: a enteros, o has() no los encuentra.)
	var huecos: Array = []
	for h in _huecos.get(nombre, [0, 1, 2, 3]):
		huecos.append(int(h))
	if es_sala:
		# Los huecos que no llevan a ningun sitio se tapan. La esclusa no
		# tiene hueco al N (su compuerta es la pared del modelo), y hay piezas
		# con paredes ciegas (el puente, al E y al O).
		for lado in 4:
			if int(puertas[lado]) != 0:
				continue
			if mod == "esclusa" and lado == 0:
				continue
			if grande < 0 and not huecos.has((lado - int(c["rot"]) + 4) % 4):
				continue
			# En la sala final, uno de los huecos ciegos es la compuerta de evacuacion.
			var ev = desc.get("evacuacion")
			var es_evac: bool = ev is Dictionary and int(ev.get("celda", -1)) == int(c["i"]) and int(ev.get("lado", -1)) == lado
			_pieza(_pre + ("evacuacion" if es_evac else "pared_cierre"), Transform3D(_giro(lado), Vector3.ZERO), raiz)
			if es_evac:
				# Una luz verde propia: la salida se ve desde la puerta de la sala.
				var lv := OmniLight3D.new()
				lv.light_color = Color(0.35, 1.0, 0.5)
				lv.light_energy = 0.5
				lv.omni_range = 4.0
				lv.layers = CAPA_VISUAL
				lv.light_cull_mask = CAPA_VISUAL
				lv.position = Vector3(DX[lado], 0.0, DZ[lado]) * (celda * 0.5 - 0.8) + Vector3(0.0, 2.2, 0.0)
				raiz.add_child(lv)

	var luz := OmniLight3D.new()
	var alto := float(c.get("alto", 4.0))
	# Donde va la luz: en un punto LIBRE del techo, porque con sombras una luz
	# metida en un mueble deja la sala a oscuras (en el centro estan el nucleo
	# del reactor, la caja de la grua de la bodega...). En una sala, sobre un
	# brazo de la cruz de paso; en una grande, bajo la campana de su lampara.
	if not es_sala:
		luz.position = Vector3(0.0, 2.7, 0.0)
	elif alto > 7.0:
		# Colosal: bajo la campana de su celda, alta.
		luz.position = Vector3(0.0, 5.4, 0.0)
	elif alto > 4.0:
		luz.position = Vector3(0.0, 4.3, 0.0)
	else:
		luz.position = Vector3(0.0, 3.3, 1.9)
	luz.light_color = col
	luz.light_energy = (2.0 if alto <= 4.0 else (2.6 if alto <= 7.0 else 3.2)) if es_sala else 1.0
	luz.omni_range = (9.0 if alto <= 4.0 else (12.0 if alto <= 7.0 else 13.0)) if es_sala else 5.5
	luz.omni_attenuation = 1.2
	luz.shadow_enabled = false
	# Para cuando le toque llevar sombra (_actualiza_visibles).
	luz.omni_shadow_mode = OmniLight3D.SHADOW_CUBE
	luz.shadow_bias = 0.04
	luz.shadow_normal_bias = 1.2
	luz.shadow_blur = 1.5
	luz.light_cull_mask = CAPA_VISUAL
	# Una luz tambien es un objeto de una capa: la camara de dentro solo ve
	# CAPA_VISUAL, y una luz en la capa 1 no alumbraria nada.
	luz.layers = CAPA_VISUAL
	raiz.add_child(luz)
	var dato := {"nodo": raiz, "luz": luz, "i": int(c["i"]), "x": int(c["x"]), "z": int(c["z"]),
		"sala": es_sala, "puertas": puertas, "energia": luz.light_energy, "grande": grande,
		# Las estaciones mas destrozadas tienen luces que fallan.
		"parpadea": hash(int(c["i"]) * 7919 + int(desc.get("semilla", 0))) % 100 < int(decadencia * 45.0)}
	_celdas.append(dato)
	_por_clave["%d,%d" % [int(c["x"]), int(c["z"])]] = dato


# Una puerta corredera en cada paso que da a una sala: los pasillos entre
# si no la llevan. Se abre sola al acercarse cualquiera, como las de la
# nave (NaveInterior.mueve_puertas); es solo aspecto, el servidor no la ve.
func _monta_puertas() -> void:
	var hechas := {}
	for c in _celdas:
		for lado in 4:
			if int(c["puertas"][lado]) == 0:
				continue
			var v = _por_clave.get("%d,%d" % [int(c["x"]) + DX[lado], int(c["z"]) + DZ[lado]])
			if v == null:
				continue
			if not (c["sala"] or v["sala"]):
				continue
			# Dentro de una sala grande no hay puertas: es un solo espacio.
			if int(c["grande"]) >= 0 and int(c["grande"]) == int(v["grande"]):
				continue
			var k := "%d_%d" % [mini(int(c["i"]), int(v["i"])), maxi(int(c["i"]), int(v["i"]))]
			if hechas.has(k):
				continue
			hechas[k] = true
			var pos := Vector3(float(c["x"]) * celda + DX[lado] * celda * 0.5, 0.0,
				float(c["z"]) * celda + DZ[lado] * celda * 0.5)
			var gira := Basis(Vector3.UP, PI / 2.0) if lado % 2 == 1 else Basis()
			var hoja := _pieza(_pre + "puerta", Transform3D(gira, pos), self)
			if hoja == null:
				continue
			var cuerpo: StaticBody3D = null
			for h in hoja.get_children():
				if h is StaticBody3D:
					cuerpo = h
			var p := {"hoja": hoja, "cuerpo": cuerpo, "cerrada": pos,
				"eje": gira * Vector3.RIGHT, "abierta": 0.0, "cerradura": "", "marca": null}
			var cerr := _cerradura_entre(int(c["i"]), int(v["i"]))
			if not cerr.is_empty():
				_pon_cerradura(p, cerr, gira)
			_puertas.append(p)


func _cerradura_entre(a: int, b: int) -> Dictionary:
	for q in desc.get("cerraduras", []):
		if (int(q["a"]) == a and int(q["b"]) == b) or (int(q["a"]) == b and int(q["b"]) == a):
			return q
	return {}


# Una puerta con tarjeta: un lector con luz roja a cada lado y el nivel que
# pide. Cerrada no se abre al acercarse (ver _mueve_puertas).
func _pon_cerradura(p: Dictionary, cerr: Dictionary, gira: Basis) -> void:
	p["cerradura"] = str(cerr["id"])
	p["nivel"] = int(str(cerr.get("llave", "llave_nivel_1")).right(1))
	var marca := Node3D.new()
	marca.position = p["cerrada"]
	marca.basis = gira
	add_child(marca)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(1.0, 0.12, 0.08)
	mat.emission_enabled = true
	mat.emission = Color(1.0, 0.12, 0.08)
	mat.emission_energy_multiplier = 4.0
	for lado in [-1.0, 1.0]:
		# El lector, junto al marco, a la altura de la mano.
		var lector := MeshInstance3D.new()
		var caja := BoxMesh.new()
		caja.size = Vector3(0.22, 0.32, 0.06)
		lector.mesh = caja
		lector.material_override = mat
		lector.position = Vector3(1.55, 1.25, 0.21 * lado)
		lector.layers = CAPA_VISUAL
		marca.add_child(lector)
		var cartel := Label3D.new()
		cartel.text = tr("🔒 NIVEL ") + ROMANOS[clampi(int(p["nivel"]), 1, 3)]
		cartel.font_size = 40
		cartel.pixel_size = 0.004
		cartel.outline_size = 8
		# De una cara: el de cada lado de la puerta se lee solo desde ese lado.
		cartel.double_sided = false
		cartel.modulate = Color(1.0, 0.35, 0.25)
		cartel.position = Vector3(0.0, 2.35, 0.2 * lado)
		cartel.rotation.y = 0.0 if lado > 0 else PI
		cartel.layers = CAPA_VISUAL
		marca.add_child(cartel)
	p["marca"] = marca
	p["mat_lector"] = mat


func abre_cerradura(id: String, con_efecto: bool = true) -> void:
	for p in _puertas:
		if p["cerradura"] != id:
			continue
		p["cerradura"] = ""
		var mat: StandardMaterial3D = p["mat_lector"]
		mat.albedo_color = Color(0.2, 1.0, 0.4)
		mat.emission = Color(0.2, 1.0, 0.4)
		for n in p["marca"].get_children():
			if n is Label3D:
				n.text = "🔓"
				n.modulate = Color(0.4, 1.0, 0.5)
		if con_efecto:
			var voz := AudioStreamPlayer3D.new()
			voz.stream = load("res://scripts/ArmaMano.gd").sonido("mina_pita")
			voz.pitch_scale = 0.6
			p["marca"].add_child(voz)
			voz.play()


func es_cerradura(id: String) -> bool:
	for p in _puertas:
		if p["cerradura"] == id:
			return true
	return false


func nivel_cerradura(id: String) -> int:
	for p in _puertas:
		if p["cerradura"] == id:
			return int(p["nivel"])
	return 0


# La puerta con tarjeta cerrada que se tiene delante, o "".
func cerradura_apuntada(desde: Vector3, mira: Vector3, alcance: float) -> String:
	for p in _puertas:
		if p["cerradura"] == "":
			continue
		var centro: Vector3 = p["cerrada"] + Vector3(0.0, 1.3, 0.0)
		var hacia := centro - desde
		if hacia.length() < alcance and hacia.normalized().dot(mira) > 0.6:
			return p["cerradura"]
	return ""


func _monta_caja(cj: Dictionary, abierta: bool) -> void:
	var ruta := RUTA_CAJAS + str(cj.get("modelo", "caja_M_normal")) + ".glb"
	if not ResourceLoader.exists(ruta):
		ruta = RUTA_CAJAS + "caja_M_normal.glb"
	var esc := load(ruta) as PackedScene
	var raiz := Node3D.new()
	raiz.position = Vector3(float(cj["px"]), 0.0, float(cj["pz"]))
	raiz.rotation.y = float(cj.get("rot", 0)) * PI / 2.0
	add_child(raiz)
	var n := esc.instantiate() as Node3D
	raiz.add_child(n)
	_prepara_visual(n)
	# Apoyada en el suelo, sea donde sea su origen en el .glb.
	var caja_aabb := _aabb(n)
	n.position.y = -caja_aabb.position.y
	var cuerpo := StaticBody3D.new()
	cuerpo.collision_layer = CAPA
	cuerpo.collision_mask = 0
	var col := CollisionShape3D.new()
	var forma := BoxShape3D.new()
	forma.size = caja_aabb.size
	col.shape = forma
	col.position = Vector3(caja_aabb.get_center().x, caja_aabb.size.y * 0.5, caja_aabb.get_center().z)
	cuerpo.add_child(col)
	raiz.add_child(cuerpo)
	# La marca de "sin registrar": una tira de luz encima que se apaga al
	# abrirla. Asi se ve de un vistazo que queda por mirar en una sala.
	var marca := MeshInstance3D.new()
	var tira := BoxMesh.new()
	tira.size = Vector3(caja_aabb.size.x * 0.7, 0.03, 0.08)
	marca.mesh = tira
	var mm := StandardMaterial3D.new()
	mm.emission_enabled = true
	var rara := str(cj.get("tabla", "")) == "rara"
	var cm := Color(1.0, 0.75, 0.2) if rara else Color(0.3, 0.9, 1.0)
	mm.albedo_color = cm
	mm.emission = cm
	mm.emission_energy_multiplier = 2.5
	marca.material_override = mm
	marca.position = Vector3(caja_aabb.get_center().x, caja_aabb.size.y + 0.02, caja_aabb.get_center().z)
	marca.layers = CAPA_VISUAL
	raiz.add_child(marca)
	_cajas[str(cj["id"])] = {"nodo": raiz, "dato": cj, "abierta": false, "marca": marca, "alto": caja_aabb.size.y,
		"cuerpo": cuerpo}
	if abierta:
		marca_abierta(str(cj["id"]))


func _aabb(n: Node3D) -> AABB:
	var total := AABB()
	var primera := true
	for mi in n.find_children("*", "MeshInstance3D", true, false):
		var a: AABB = (n.global_transform.affine_inverse() * mi.global_transform) * mi.get_aabb() \
			if n.is_inside_tree() else mi.transform * mi.get_aabb()
		total = a if primera else total.merge(a)
		primera = false
	if primera:
		return AABB(Vector3(-0.5, 0.0, -0.5), Vector3.ONE)
	return total


func marca_abierta(caja_id: String) -> void:
	var c = _cajas.get(caja_id)
	if c == null or c["abierta"]:
		return
	c["abierta"] = true
	c["marca"].visible = false
	# La tapa fuera: la caja se queda, pero se ve saqueada.
	for mi in c["nodo"].find_children("*", "MeshInstance3D", true, false):
		if mi == c["marca"]:
			continue
		mi.transparency = 0.0
		var oscuro := StandardMaterial3D.new()
		oscuro.albedo_color = Color(0.25, 0.25, 0.27)
		oscuro.roughness = 0.9
		mi.material_overlay = null
		mi.material_override = oscuro


# Si desde `a` se ve `b` (coordenadas de la estacion): lo primero que cruza
# el rayo es el cuerpo de la propia caja, o nada. Sin esto se registraban
# cajas a traves de una pared.
func _a_la_vista(a: Vector3, b: Vector3, cuerpo: Object) -> bool:
	var q := PhysicsRayQueryParameters3D.create(to_global(a), to_global(b), CAPA)
	var r := get_world_3d().direct_space_state.intersect_ray(q)
	return r.is_empty() or r["collider"] == cuerpo


# La caja sin abrir que se esta mirando, a mano. `desde` y `mira` en
# coordenadas de la estacion. Misma idea que CargaAPie._apunta_caja_fuera:
# la mas centrada en la mirada dentro del alcance.
func caja_apuntada(desde: Vector3, mira: Vector3, alcance: float) -> String:
	var mejor := ""
	var mejor_d := 0.0
	for id in _cajas:
		var c = _cajas[id]
		if c["abierta"]:
			continue
		var centro: Vector3 = c["nodo"].position + Vector3(0.0, float(c["alto"]) * 0.5, 0.0)
		var hacia := centro - desde
		var d := hacia.length()
		if d > alcance or d < 0.01:
			continue
		var alinea := hacia.normalized().dot(mira)
		if alinea < 0.8:
			continue
		if not _a_la_vista(desde, centro, c["cuerpo"]):
			continue
		if mejor == "" or alinea > mejor_d:
			mejor = id
			mejor_d = alinea
	return mejor


func punto_salida() -> Vector3:
	var s: Dictionary = desc.get("entrada", {}).get("salida", {})
	return Vector3(float(s.get("px", 0.0)), 0.0, float(s.get("pz", 0.0)))


# Donde hay que estar para evacuar por la capsula del puente (o INF si no hay).
func punto_evacuacion() -> Vector3:
	var e = desc.get("evacuacion")
	if not (e is Dictionary):
		return Vector3.INF
	return Vector3(float(e.get("sx", 0.0)), 0.0, float(e.get("sz", 0.0)))


func pared_evacuacion() -> Vector3:
	var e = desc.get("evacuacion")
	if not (e is Dictionary):
		return Vector3.INF
	return Vector3(float(e.get("px", 0.0)), 1.35, float(e.get("pz", 0.0)))


# ------------------------------------------------------------
#  Efectos del kit: vapor de una tuberia rota, chispas de un cable pelado
# ------------------------------------------------------------

var _chispas: Array = []
static var _sonidos_fx: Dictionary = {}


func _pon_fx(pieza: Node3D, tipo: String, pos: Vector3, dir: Vector3) -> void:
	var p := CPUParticles3D.new()
	p.position = pos
	p.layers = CAPA_VISUAL
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mat.vertex_color_use_as_albedo = true
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	var quad := QuadMesh.new()
	quad.material = mat
	p.mesh = quad
	var voz := AudioStreamPlayer3D.new()
	voz.unit_size = 3.0
	voz.max_distance = 14.0
	if tipo == "vapor":
		# Un chorro que se abre y se deshace: siempre, con su silbido. Cada
		# particula es una mancha redonda y difusa, no un cuadrado.
		mat.albedo_texture = _mancha()
		mat.disable_receive_shadows = true
		quad.size = Vector2(0.22, 0.22)
		p.amount = 40
		p.lifetime = 1.1
		p.direction = dir.normalized() if dir.length() > 0.01 else Vector3.DOWN
		p.spread = 14.0
		p.gravity = Vector3(0.0, 0.35, 0.0)
		p.initial_velocity_min = 1.6
		p.initial_velocity_max = 2.4
		p.damping_min = 2.0
		p.damping_max = 3.0
		p.scale_amount_min = 0.4
		p.scale_amount_max = 1.0
		var curva := Curve.new()
		curva.add_point(Vector2(0.0, 0.3))
		curva.add_point(Vector2(1.0, 1.0))
		p.scale_amount_curve = curva
		var grad := Gradient.new()
		grad.set_color(0, Color(0.85, 0.88, 0.9, 0.22))
		grad.set_color(1, Color(0.85, 0.88, 0.9, 0.0))
		p.color_ramp = grad
		voz.stream = _sonido_fx("vapor")
		voz.volume_db = -14.0
		voz.autoplay = true
	else:
		# Chispas: rafagas sueltas de vez en cuando, con su chasquido.
		quad.size = Vector2(0.025, 0.025)
		p.amount = 18
		p.lifetime = 0.7
		p.one_shot = true
		p.explosiveness = 0.9
		p.direction = Vector3.DOWN
		p.spread = 70.0
		p.gravity = Vector3(0.0, -9.0, 0.0)
		p.initial_velocity_min = 0.8
		p.initial_velocity_max = 2.6
		var grad2 := Gradient.new()
		grad2.set_color(0, Color(1.0, 0.9, 0.5, 1.0))
		grad2.set_color(1, Color(1.0, 0.4, 0.1, 0.0))
		p.color_ramp = grad2
		voz.stream = _sonido_fx("chispas")
		voz.volume_db = -8.0
		p.emitting = false
		_chispas.append({"p": p, "voz": voz, "t": randf_range(0.5, 3.0)})
	pieza.add_child(p)
	p.add_child(voz)


static var _textura_mancha: Texture2D = null


# Una mancha blanca redonda que se desvanece hacia el borde (el vapor).
static func _mancha() -> Texture2D:
	if _textura_mancha == null:
		var g := Gradient.new()
		g.set_color(0, Color(1, 1, 1, 1))
		g.set_color(1, Color(1, 1, 1, 0))
		var t := GradientTexture2D.new()
		t.gradient = g
		t.fill = GradientTexture2D.FILL_RADIAL
		t.fill_from = Vector2(0.5, 0.5)
		t.fill_to = Vector2(1.0, 0.5)
		t.width = 64
		t.height = 64
		_textura_mancha = t
	return _textura_mancha


static func _sonido_fx(tipo: String) -> AudioStreamWAV:
	if _sonidos_fx.has(tipo):
		return _sonidos_fx[tipo]
	var fs := 22050
	var dur := 2.0 if tipo == "vapor" else 0.35
	var n := int(fs * dur)
	var datos := PackedByteArray()
	datos.resize(n * 2)
	var semilla := 777
	var lp := 0.0
	for i in n:
		var t := float(i) / fs
		semilla = (semilla * 1103515245 + 12345) & 0x7fffffff
		var r := float(semilla) / 0x7fffffff * 2.0 - 1.0
		var v := 0.0
		if tipo == "vapor":
			# Siseo: ruido sin graves, estable (se repite en bucle).
			lp += (r - lp) * 0.15
			v = (r - lp) * 0.5
		else:
			var golpe := 1.0 if sin(t * 210.0) * sin(t * 57.0) > 0.2 else 0.1
			v = r * golpe * exp(-t * 6.0) * 0.8
		datos.encode_s16(i * 2, int(clampf(v, -1.0, 1.0) * 32000.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = fs
	w.data = datos
	if tipo == "vapor":
		w.loop_mode = AudioStreamWAV.LOOP_FORWARD
		w.loop_end = n
	_sonidos_fx[tipo] = w
	return w


func _chisporrotea(delta: float) -> void:
	for c in _chispas:
		var p: CPUParticles3D = c["p"]
		if not p.is_visible_in_tree():
			continue
		c["t"] = float(c["t"]) - delta
		if float(c["t"]) <= 0.0:
			c["t"] = randf_range(1.2, 4.5)
			p.restart()
			p.emitting = true
			c["voz"].play()


func punto_entrada() -> Vector3:
	var e: Dictionary = desc.get("entrada", {})
	return Vector3(float(e.get("px", 0.0)), 0.1, float(e.get("pz", 0.0)))


func celda_de(local: Vector3) -> int:
	var cx := roundi(local.x / celda)
	var cz := roundi(local.z / celda)
	var d = _por_clave.get("%d,%d" % [cx, cz])
	return int(d["i"]) if d != null else -1


# ------------------------------------------------------------
#  Compañeros (s_estacion_estado)
# ------------------------------------------------------------

func pon_jugadores(lista: Array) -> void:
	var vistos := {}
	for j in lista:
		var id := str(j.get("id", ""))
		if id == "" or id == mi_id:
			continue
		vistos[id] = true
		var a = _avatares.get(id)
		var pos := Vector3(float(j.get("x", 0.0)), float(j.get("y", 0.0)), float(j.get("z", 0.0)))
		var rumbo := Vector3(float(j.get("hx", 0.0)), 0.0, float(j.get("hz", 1.0)))
		if a == null:
			var av = AVATAR.new()
			add_child(av)
			av.position = pos
			var at := str(j.get("atuendo", ""))
			av.viste(at if at != "" else "Piloto")
			a = {"nodo": av, "objetivo": pos, "rumbo": rumbo, "previa": pos, "arma": ""}
			_avatares[id] = a
		# Prenda a prenda, y al dia si se cambia de ropa dentro.
		var lk := str(j.get("look", ""))
		if lk != "" and a["nodo"].look != lk:
			a["nodo"].viste_look(lk)
		a["objetivo"] = pos
		if rumbo.length_squared() > 0.01:
			a["rumbo"] = rumbo.normalized()
		# El arma de la mano, la misma malla del personaje.
		var arma := str(j.get("arma", ""))
		if arma != a["arma"] and a["nodo"].get("equipo") != null:
			a["nodo"].equipo.equipar_arma(arma)
			a["arma"] = arma
	for id in _avatares.keys():
		if not vistos.has(id):
			_avatares[id]["nodo"].queue_free()
			_avatares.erase(id)


# ------------------------------------------------------------
#  Enemigos (s_estacion_estado.enemigos)
# ------------------------------------------------------------

func pon_enemigos(lista: Array) -> void:
	var vistos := {}
	for j in lista:
		var id := "e:" + str(j.get("id", ""))
		vistos[id] = true
		var pos := Vector3(float(j.get("x", 0.0)), 0.0, float(j.get("z", 0.0)))
		var rumbo := Vector3(float(j.get("hx", 0.0)), 0.0, float(j.get("hz", 1.0)))
		var a = _enemigos.get(id)
		if a == null:
			var av = AVATAR.new()
			add_child(av)
			av.position = pos
			av.viste(str(j.get("atuendo", "Pirata_Espacial")))
			var cartel := Label3D.new()
			cartel.billboard = BaseMaterial3D.BILLBOARD_ENABLED
			cartel.pixel_size = 0.0022
			cartel.font_size = 36
			cartel.position.y = 2.1
			cartel.modulate = Color(1.0, 0.45, 0.35)
			cartel.layers = CAPA_VISUAL
			cartel.no_depth_test = false
			av.add_child(cartel)
			a = {"nodo": av, "objetivo": pos, "rumbo": rumbo, "previa": pos, "arma": "", "cartel": cartel,
				"nombre": str(j.get("nombre", "")), "cae": false}
			_enemigos[id] = a
		if a["cae"]:
			continue
		a["objetivo"] = pos
		a["agacha"] = int(j.get("agacha", 0)) == 1
		if rumbo.length_squared() > 0.01:
			a["rumbo"] = rumbo.normalized()
		var arma := str(j.get("arma", ""))
		if arma != a["arma"] and a["nodo"].get("equipo") != null:
			a["nodo"].equipo.equipar_arma(arma)
			a["arma"] = arma
		# El cartel, solo si esta herido: nombre y su vida en barras.
		var salud := float(j.get("salud", 1.0))
		var maximo := maxf(float(j.get("max", 1.0)), 1.0)
		var barras := int(ceil(salud / maximo * 8.0))
		a["cartel"].text = "" if salud >= maximo else tr("%s
%s%s") % [a["nombre"], "▮".repeat(barras), "▯".repeat(8 - barras)]
	for id in _enemigos.keys():
		if not vistos.has(id) and not _enemigos[id]["cae"]:
			_enemigos[id]["nodo"].queue_free()
			_enemigos.erase(id)


# Uno cae: se queda tumbado un rato donde cayo y luego desaparece.
func enemigo_cae(id: String) -> void:
	var a = _enemigos.get("e:" + id)
	if a == null or a["cae"]:
		return
	a["cae"] = true
	a["cartel"].text = ""
	# Cae una vez y se queda en el suelo (sin repetir la caida).
	a["nodo"].fija("Morir", false)
	var t := create_tween()
	t.tween_interval(6.0)
	t.tween_callback(func():
		if _enemigos.has("e:" + id):
			_enemigos["e:" + id]["nodo"].queue_free()
			_enemigos.erase("e:" + id))


## Lo que grita (s_npc_grito): un bocadillo sobre la cabeza que se apaga solo.
func grita(id: String, texto: String) -> void:
	var av := _vivo_de(id)
	if av == null or texto == "":
		return
	var viejo := av.get_node_or_null("Grito")
	if viejo:
		viejo.free()
	var l := Label3D.new()
	l.name = "Grito"
	l.text = texto
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.pixel_size = 0.0028
	l.font_size = 40
	l.outline_size = 10
	l.modulate = Color(1.0, 0.93, 0.7)
	l.position.y = 2.45
	l.layers = CAPA_VISUAL
	av.add_child(l)
	var t := l.create_tween()
	t.tween_interval(1.6)
	t.tween_property(l, "modulate:a", 0.0, 0.5)
	t.tween_callback(l.queue_free)


## El cuerpo de un enemigo en pie ("e:<id>"), o null.
func _vivo_de(id: String) -> Node3D:
	var a = _enemigos.get(id)
	return a["nodo"] if a != null and not a["cae"] else null


func enemigos_vivos() -> int:
	var n := 0
	for id in _enemigos:
		if not _enemigos[id]["cae"]:
			n += 1
	return n


# Alguien de dentro -compañero o enemigo- acaba de disparar: su animacion.
func dispara_avatar(id: String) -> void:
	var a = _avatares.get(id)
	if a == null:
		a = _enemigos.get(id)
	if a == null or a.get("cae", false):
		return
	a["nodo"].accion("Disparar_Rifle" if a["arma"] == "Rifle" else "Disparar_Pistola")


func avatar_de(id: String) -> Node3D:
	var a = _avatares.get(id)
	if a == null:
		a = _enemigos.get(id)
	return a["nodo"] if a != null else null


# ------------------------------------------------------------
#  Bolsas de los que cayeron (s_estacion_bolsas)
# ------------------------------------------------------------

func pon_bolsas(lista: Array) -> void:
	var vistas := {}
	for b in lista:
		var id := str(b.get("id", ""))
		vistas[id] = true
		if _bolsas.has(id):
			_bolsas[id]["dato"] = b
			continue
		var raiz := Node3D.new()
		raiz.position = Vector3(float(b.get("px", 0.0)), 0.0, float(b.get("pz", 0.0)))
		add_child(raiz)
		# Un petate caido: una esfera aplastada y un cartel con de quien era.
		var m := MeshInstance3D.new()
		var esf := SphereMesh.new()
		esf.radius = 0.35
		esf.height = 0.4
		m.mesh = esf
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(0.35, 0.12, 0.08)
		mat.roughness = 0.9
		m.material_override = mat
		m.position.y = 0.18
		m.layers = CAPA_VISUAL
		raiz.add_child(m)
		var cartel := Label3D.new()
		# "Caja": lo que quedo en una caja abierta (estaciones.js, abreCajaEstacion).
		cartel.text = "Botín de la caja" if str(b.get("dueno", "")) == "Caja" else tr("Mochila de ") + str(b.get("dueno", "?"))
		cartel.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		cartel.font_size = 40
		cartel.pixel_size = 0.0022
		cartel.modulate = Color(1.0, 0.6, 0.4)
		cartel.position.y = 0.75
		cartel.layers = CAPA_VISUAL
		raiz.add_child(cartel)
		_bolsas[id] = {"nodo": raiz, "dato": b}
	for id in _bolsas.keys():
		if not vistas.has(id):
			_bolsas[id]["nodo"].queue_free()
			_bolsas.erase(id)


# La bolsa que se esta mirando a mano, o "".
func bolsa_apuntada(desde: Vector3, mira: Vector3, alcance: float) -> String:
	var mejor := ""
	var mejor_d := 0.0
	for id in _bolsas:
		var centro: Vector3 = _bolsas[id]["nodo"].position + Vector3(0.0, 0.2, 0.0)
		var hacia := centro - desde
		if hacia.length() > alcance:
			continue
		var alinea := hacia.normalized().dot(mira)
		if alinea > 0.8 and alinea > mejor_d and _a_la_vista(desde, centro, null):
			mejor = id
			mejor_d = alinea
	return mejor


func dueno_bolsa(id: String) -> String:
	return str(_bolsas[id]["dato"].get("dueno", "?")) if _bolsas.has(id) else ""


func _mueve_avatares(delta: float) -> void:
	for grupo in [_avatares, _enemigos]:
		for id in grupo:
			_mueve_uno(grupo[id], delta)


func _mueve_uno(a: Dictionary, delta: float) -> void:
	if a.get("cae", false):
		return
	var av: Node3D = a["nodo"]
	var antes := av.position
	# Suavizado exponencial hacia la ultima pose: a 10 Hz, ir derecho
	# daria tirones de 10 cm cada decima.
	av.position = antes.lerp(a["objetivo"], 1.0 - exp(-delta * 12.0))
	var r: Vector3 = a["rumbo"]
	var quiero := Basis.looking_at(r, Vector3.UP)
	av.basis = av.basis.slerp(quiero, 1.0 - exp(-delta * 10.0)).orthonormalized()
	# El personaje monta su ropa poco a poco: sus mallas se pasan a la capa
	# de la estacion mientras llegan, no en cada fotograma para siempre.
	a["t"] = float(a.get("t", 0.0)) + delta
	if a["t"] < 3.0:
		for m in av.find_children("*", "VisualInstance3D", true, false):
			m.layers = CAPA_VISUAL
	if delta > 0.0 and bool(a.get("agacha", false)) and av.has_method("mueve"):
		# Agachado tras un mueble (estacion_ia.js): la pose baja, como su caja de impacto.
		var va := av.basis.inverse() * ((av.position - antes) / delta)
		va.y = 0.0
		av.mueve(va, true, true, delta)
	elif delta > 0.0 and av.has_method("mueve_estimado"):
		var v := av.basis.inverse() * ((av.position - antes) / delta)
		av.mueve_estimado(v, delta)


# ------------------------------------------------------------
#  Cada fotograma
# ------------------------------------------------------------

func _process(delta: float) -> void:
	_mueve_avatares(delta)
	_chisporrotea(delta)
	_mueve_puertas(delta)
	_parpadeos()
	_t_visible -= delta
	if _t_visible <= 0.0:
		_t_visible = 0.25
		_actualiza_visibles(false)


func _quien_hay() -> Array:
	var out: Array = []
	if is_instance_valid(piloto):
		out.append(to_local(piloto.global_position))
	for id in _avatares:
		out.append(_avatares[id]["nodo"].position)
	# Los enemigos tambien abren: el servidor (Estaciones.mueveCorrederas)
	# usa la misma regla para saber que puertas tapan la vista y los tiros.
	for id in _enemigos:
		if not _enemigos[id]["cae"]:
			out.append(_enemigos[id]["nodo"].position)
	return out


func _mueve_puertas(delta: float) -> void:
	var gente := _quien_hay()
	for p in _puertas:
		var cerca := false
		# Con tarjeta y cerrada: ni se mueve ni deja de ser solida.
		if p["cerradura"] != "":
			if p["cuerpo"]:
				p["cuerpo"].collision_layer = CAPA
			continue
		for g in gente:
			if (g - p["cerrada"]).length() < RADIO_PUERTA:
				cerca = true
				break
		p["abierta"] = move_toward(float(p["abierta"]), 1.0 if cerca else 0.0, delta * 2.2)
		p["hoja"].position = p["cerrada"] + p["eje"] * float(p["abierta"]) * 2.5
		if p["cuerpo"]:
			# Abierta del todo o casi, no estorba; a medio cerrar, si.
			p["cuerpo"].collision_layer = 0 if float(p["abierta"]) > 0.6 else CAPA


func _parpadeos() -> void:
	var t := Time.get_ticks_msec() / 1000.0
	for c in _celdas:
		if not c["parpadea"] or not c["luz"].visible:
			continue
		var n := sin(t * 23.0 + c["i"]) * sin(t * 7.3 + c["i"] * 3.1)
		c["luz"].light_energy = float(c["energia"]) * (0.15 if n > 0.55 else 1.0)


# Solo se dibuja lo que esta a PASOS_VISIBLES del piloto por el grafo, y
# solo se encienden las MAX_LUCES mas cercanas: lo de detras de cuatro
# paredes no se ve, y cada luz encendida cuesta en cada pixel.
func _actualiza_visibles(forzar: bool) -> void:
	var desde := 0
	if is_instance_valid(piloto):
		desde = celda_de(to_local(piloto.global_position))
	if desde < 0:
		desde = maxi(_celda_piloto, 0)
	if desde == _celda_piloto and not forzar:
		return
	_celda_piloto = desde
	var dist := {}
	dist[desde] = 0
	var cola: Array = [desde]
	while not cola.is_empty():
		var i: int = cola.pop_front()
		var c = _celdas[i]
		for lado in 4:
			if int(c["puertas"][lado]) == 0:
				continue
			var v = _por_clave.get("%d,%d" % [int(c["x"]) + DX[lado], int(c["z"]) + DZ[lado]])
			if v != null and not dist.has(v["i"]):
				dist[v["i"]] = dist[i] + 1
				cola.append(v["i"])
	var orden: Array = []
	for c in _celdas:
		var d: int = dist.get(c["i"], 999)
		c["nodo"].visible = d <= PASOS_VISIBLES
		orden.append([d, c])
	orden.sort_custom(func(a, b): return a[0] < b[0])
	for k in orden.size():
		var encendida: bool = k < MAX_LUCES and orden[k][0] <= PASOS_VISIBLES
		orden[k][1]["luz"].visible = encendida
		orden[k][1]["luz"].shadow_enabled = sombras and encendida and k < LUCES_CON_SOMBRA
	for id in _cajas:
		var cj = _cajas[id]
		cj["nodo"].visible = dist.get(int(cj["dato"]["celda"]), 999) <= PASOS_VISIBLES
	# Una sala grande se ve entera si se ve cualquiera de sus cuatro celdas.
	var vistas := {}
	for c in _celdas:
		if int(c["grande"]) >= 0 and c["nodo"].visible:
			vistas[int(c["grande"])] = true
	for g in _grandes:
		_grandes[g].visible = vistas.has(g)


# Enciende o apaga las sombras de toda la estacion (luces y mallas), p. ej.
# desde el banco que mide lo que cuestan.
func pon_sombras(si: bool) -> void:
	sombras = si
	for mi in find_children("*", "MeshInstance3D", true, false):
		# Las que van sin sombra a proposito (los peligros) se quedan asi.
		if mi.has_meta("sin_sombra"):
			continue
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if si \
			else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_actualiza_visibles(true)


func luces_con_sombra() -> int:
	var n := 0
	for c in _celdas:
		if c["luz"].visible and c["luz"].shadow_enabled:
			n += 1
	return n


func celdas_visibles() -> int:
	var n := 0
	for c in _celdas:
		if c["nodo"].visible:
			n += 1
	return n


func luces_encendidas() -> int:
	var n := 0
	for c in _celdas:
		if c["luz"].visible:
			n += 1
	return n
