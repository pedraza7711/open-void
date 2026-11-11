extends Node

# ============================================================
#  EL MAPA EDITADO (para todos los jugadores)
#
#  Dibuja lo que los admins han cambiado del mundo con el editor de mapa (server/editor_mapa.js):
#  objetos colocados -con su escala, sus colores por pieza y su colision- y piezas fijas del juego
#  movidas, recoloreadas u ocultas. Autoload: /root/MapaEditado.
#
#  MARCOS. Cada sitio del juego registra el nodo en cuyas coordenadas se guarda lo suyo:
#      sistema  el contenedor de las naves (coordenadas del servidor)      MainManager
#      planeta  el contenedor del planeta (centro en el del planeta)        ShipController
#      ciudad   el holder de cada ciudad (base zurda, cubierta en y = 0)    PlanetCity
#      hangar   el modelo del hangar (unidades de modelo, escala 3,2)       HangarCiudad
#      subte    el metro (mismas unidades que el hangar)                    CiudadMetro
#  Al registrarse se pide su contenido al servidor; al salir del arbol se suelta todo. Las
#  estaciones abandonadas no son un marco: alli no hay nada editado.
#
#  UNIDAD. En hangar y subte una persona mide 1,8; en los demas marcos el piloto va a escala 3,2
#  (HangarCiudad.ESCALA). La "unidad" de cada marco es cuanto mide alli un metro de persona, y es la
#  escala con la que el editor pone lo nuevo.
#
#  COLISION. Lo solido lleva una caja por objeto en la capa del piloto a pie (4), colgada de un nodo
#  sin escala y diestro -una forma bajo una base escalada o especular no la resuelve bien Godot, igual
#  que en el hangar y el metro-. En el espacio las naves no la ven: su choque lo lleva el servidor.
# ============================================================

const AVATAR := preload("res://scripts/AvatarPersonaje.gd")
const CAPA := 4
const ESCALA_PILOTO := 3.2
# Meta de los nodos de estructura (CiudadMetro._pon): no se eligen ni se mueven como pieza fija.
const ESTRUCTURA := "editor_estructura"

signal marco_listo(clave: String)
signal objeto_cambiado(clave_marco: String, id: String)

# "tipo:ref" -> {tipo, ref, nodo, prioridad, contiene, unidad, raiz, fisica, objetos: {id: nodo},
#                datos: {id: obj}, fijas: {clave: valor}, cuerpos: {id: [StaticBody3D]}}
var _marcos := {}
var _modelos := {}                   # ruta -> PackedScene
var _materiales := {}                # firma -> Material
# Mientras el editor esta abierto se ven tambien las luces (una bola) y lo que no tiene malla.
var ver_ayudas := false


func _ready() -> void:
	var red := _red()
	if red == null:
		return
	red.editor_marco.connect(_al_marco)
	red.editor_cambio.connect(_al_cambio)
	red.editor_disenos_cambio.connect(_al_cambiar_disenos)
	if red.has_signal("auth_success"):
		red.auth_success.connect(func(_n, _t): _pide_todos())


func _red() -> Node:
	return get_node_or_null("/root/NetworkManager")


# ------------------------------------------------------------
#  Marcos
# ------------------------------------------------------------

# `contiene(punto_global) -> bool` dice si un punto cae en este marco (para saber donde colocar);
# entre los que lo contienen gana el de mas prioridad.
func registra_marco(tipo: String, ref: String, nodo: Node3D, prioridad: int = 0, contiene: Callable = Callable(),
		unidad: float = ESCALA_PILOTO) -> void:
	if ref == "" or nodo == null:
		return
	var clave := tipo + ":" + ref
	if _marcos.has(clave):
		var viejo: Dictionary = _marcos[clave]
		if viejo["nodo"] == nodo:
			return
		quita_marco(tipo, ref)
	var raiz := Node3D.new()
	raiz.name = "Editado"
	nodo.add_child(raiz)
	var fisica := Node3D.new()
	fisica.name = "FisicaEditado"
	nodo.add_child(fisica)
	_marcos[clave] = {"tipo": tipo, "ref": ref, "nodo": nodo, "prioridad": prioridad, "contiene": contiene,
		"unidad": unidad, "raiz": raiz, "fisica": fisica, "objetos": {}, "datos": {}, "fijas": {}, "cuerpos": {},
		"listo": false}
	nodo.tree_exiting.connect(quita_marco.bind(tipo, ref), CONNECT_ONE_SHOT)
	_pide(clave)


func quita_marco(tipo: String, ref: String) -> void:
	var clave := tipo + ":" + ref
	var m = _marcos.get(clave)
	if m == null:
		return
	_marcos.erase(clave)
	# Si se quita a mano (cambio de sistema), el nodo sigue vivo: sin esto,
	# volver a registrarlo en el mismo nodo choca con la conexion vieja.
	var nodo = m["nodo"]
	var al_salir := Callable(self, "quita_marco").bind(tipo, ref)
	if is_instance_valid(nodo) and nodo.tree_exiting.is_connected(al_salir):
		nodo.tree_exiting.disconnect(al_salir)
	for n in [m["raiz"], m["fisica"]]:
		if is_instance_valid(n):
			n.queue_free()


func marcos() -> Dictionary:
	return _marcos


func marco(clave: String) -> Dictionary:
	return _marcos.get(clave, {})


# El marco en el que cae un punto del mundo: el de mas prioridad entre los que lo contienen.
func marco_en(punto: Vector3) -> Dictionary:
	var mejor := {}
	for clave in _marcos:
		var m: Dictionary = _marcos[clave]
		if not is_instance_valid(m["nodo"]) or not (m["nodo"] as Node3D).is_inside_tree():
			continue
		var c: Callable = m["contiene"]
		if c.is_valid() and not bool(c.call(punto)):
			continue
		if mejor.is_empty() or int(m["prioridad"]) > int(mejor["prioridad"]):
			mejor = m
	return mejor


func _pide(clave: String) -> void:
	var red := _red()
	var m = _marcos.get(clave)
	if red == null or m == null or not bool(red.get("is_connected_to_host")):
		return
	red.send_editor_pide(str(m["tipo"]), str(m["ref"]))


func _pide_todos() -> void:
	for clave in _marcos:
		_pide(clave)


# ------------------------------------------------------------
#  Lo que llega del servidor
# ------------------------------------------------------------

func _al_marco(d: Dictionary) -> void:
	var mc: Dictionary = d.get("marco", {})
	var clave := str(mc.get("tipo", "")) + ":" + str(mc.get("ref", ""))
	var m = _marcos.get(clave)
	if m == null:
		return
	# Todo de nuevo: lo que habia fuera, lo que llega dentro.
	for id in (m["objetos"] as Dictionary).keys():
		_quita_objeto(m, id)
	for k in (m["fijas"] as Dictionary).keys():
		_restaura_fija(m, k)
	m["fijas"] = {}
	for o in d.get("objetos", []):
		if o is Dictionary:
			_pon_objeto(m, o)
	var fijas: Dictionary = d.get("fijas", {}) if d.get("fijas") is Dictionary else {}
	for k in fijas:
		_aplica_fija(m, str(k), fijas[k])
	m["listo"] = true
	marco_listo.emit(clave)


func _al_cambio(d: Dictionary) -> void:
	if bool(d.get("recarga", false)):
		_pide_todos()
		return
	for c in d.get("cambios", []):
		if not (c is Dictionary):
			continue
		var col := str(c.get("coleccion", ""))
		var clave := str(c.get("clave", ""))
		var valor = c.get("valor")
		match col:
			"objetos":
				# Puede cambiar de marco: se quita de donde este y se pone donde toque.
				for k in _marcos:
					if (_marcos[k]["objetos"] as Dictionary).has(clave):
						_quita_objeto(_marcos[k], clave)
				if valor is Dictionary:
					var mc: Dictionary = valor.get("marco", {})
					var m = _marcos.get(str(mc.get("tipo", "")) + ":" + str(mc.get("ref", "")))
					if m != null:
						_pon_objeto(m, valor)
						objeto_cambiado.emit(str(m["tipo"]) + ":" + str(m["ref"]), clave)
			"fijas":
				var mk := clave.get_slice("/", 0)
				var m = _marcos.get(mk)
				if m == null:
					continue
				_restaura_fija(m, clave)
				(m["fijas"] as Dictionary).erase(clave)
				if valor is Dictionary:
					_aplica_fija(m, clave, valor)


func _al_cambiar_disenos() -> void:
	# Lo colocado a partir de un diseño se rehace con su version nueva.
	for k in _marcos:
		var m: Dictionary = _marcos[k]
		for id in (m["datos"] as Dictionary).keys():
			var o: Dictionary = m["datos"][id]
			if str(o.get("fuente", {}).get("tipo", "")) == "diseno":
				_quita_objeto(m, id)
				_pon_objeto(m, o)


# ------------------------------------------------------------
#  Objetos colocados
# ------------------------------------------------------------

func _pon_objeto(m: Dictionary, o: Dictionary) -> void:
	var id := str(o.get("id", ""))
	var n := construye(o, float(m["unidad"]))
	if n == null:
		return
	n.name = "Ed_" + id
	n.set_meta("editor_id", id)
	(m["raiz"] as Node3D).add_child(n)
	n.transform = transformada(o)
	aplica_colores(n, o.get("colores", {}))
	# El alcance de una luz va en unidades del marco: la escala de los nodos no estira una luz.
	var p: Dictionary = o.get("props", {}) if o.get("props") is Dictionary else {}
	for l in n.find_children("*", "Light3D", true, false):
		_ajusta_luz(l, float(p.get("alcance", 8.0)))
	m["objetos"][id] = n
	m["datos"][id] = o
	if bool(o.get("solido", false)):
		_colision.call_deferred(m, id)


func _quita_objeto(m: Dictionary, id: String) -> void:
	var n = (m["objetos"] as Dictionary).get(id)
	if n != null and is_instance_valid(n):
		n.queue_free()
	m["objetos"].erase(id)
	m["datos"].erase(id)
	for b in (m["cuerpos"] as Dictionary).get(id, []):
		if is_instance_valid(b):
			b.queue_free()
	m["cuerpos"].erase(id)


# Mueve un objeto ya dibujado a otra transformada (el editor, mientras arrastra; el servidor lo
# confirmara con un cambio).
func mueve_local(clave_marco: String, id: String, xf: Transform3D) -> void:
	var m = _marcos.get(clave_marco)
	if m == null or not (m["objetos"] as Dictionary).has(id):
		return
	(m["objetos"][id] as Node3D).transform = xf


static func transformada(o: Dictionary) -> Transform3D:
	var p: Array = o.get("pos", [0, 0, 0])
	var r: Array = o.get("rot", [0, 0, 0, 1])
	var e: Array = o.get("escala", [1, 1, 1])
	var q := Quaternion(float(r[0]), float(r[1]), float(r[2]), float(r[3])).normalized()
	return compone(q, Vector3(float(e[0]), float(e[1]), float(e[2])), Vector3(float(p[0]), float(p[1]), float(p[2])))


# Posicion, giro y escala -la escala en los ejes DEL OBJETO: giro * escala, no Basis.scaled(), que
# estira en los ejes del padre y con un objeto girado lo deformaba-, y si va espejado (una x invertida:
# los carteles de una ciudad, cuya base es zurda).
static func compone(q: Quaternion, e: Vector3, p: Vector3, espejo: bool = false) -> Transform3D:
	var b := Basis(q) * Basis.from_scale(e)
	if espejo:
		b.x = -b.x
	return Transform3D(b, p)


# Lo contrario: {q, e (siempre positiva), espejo}.
static func descompone(b: Basis) -> Dictionary:
	var espejo := b.determinant() < 0.0
	if espejo:
		b.x = -b.x
	var e := Vector3(b.x.length(), b.y.length(), b.z.length())
	return {"q": b.orthonormalized().get_rotation_quaternion(), "e": e, "espejo": espejo}


# El nodo de un objeto segun su fuente, sin colocar. La escala del objeto se aplica fuera; aqui,
# lo que en un marco de otra escala tiene que medir lo mismo que una persona lo multiplica `unidad`
# en el editor al crearlo, no aqui.
func construye(o: Dictionary, _unidad: float = 1.0) -> Node3D:
	var f: Dictionary = o.get("fuente", {})
	var ref := str(f.get("ref", ""))
	var p: Dictionary = o.get("props", {}) if o.get("props") is Dictionary else {}
	match str(f.get("tipo", "")):
		"deco":
			var red := _red()
			var ruta := "res://assets/decoracion/%s.glb" % ref
			if red != null and red.get("deco_catalogo") is Dictionary and red.deco_catalogo.has(ref):
				ruta = str(red.deco_catalogo[ref].get("modelo", ruta))
			return _modelo(ruta)
		"modelo", "nave":
			return _modelo(ref)
		"copia":
			return _copia_fija(ref)
		"diseno":
			var red := _red()
			var d = red.editor_disenos.get(ref) if red != null else null
			if not (d is Dictionary):
				return _caja_perdida()
			return construye_diseno(d.get("formas", []))
		"forma":
			var n := Node3D.new()
			n.add_child(_forma({"prim": ref, "pos": [0, 0, 0], "rot": [0, 0, 0, 1], "escala": [1, 1, 1],
				"color": [0.75, 0.75, 0.78]}))
			return n
		"luz":
			return _luz(p)
		"texto":
			var n := Node3D.new()
			var l := Label3D.new()
			l.name = "Texto"
			l.text = str(p.get("texto", "Texto"))
			l.font_size = 64
			l.pixel_size = 0.01 * float(p.get("tamano", 1.0))
			l.outline_size = 8
			var c: Array = p.get("color", [1, 1, 1])
			l.modulate = Color(float(c[0]), float(c[1]), float(c[2]))
			l.shaded = float(p.get("brillo", 0.0)) <= 0.0
			n.add_child(l)
			return n
		"personaje":
			var av = AVATAR.new()
			var look := str(p.get("look", ""))
			if look == "" or not av.viste_look(look):
				av.viste(str(p.get("atuendo", "Piloto")))
			var anim := str(p.get("anim", "Idle"))
			av.ready.connect(func(): av.fija(anim), CONNECT_ONE_SHOT)
			return av
	return null


# Un duplicado de una pieza fija del juego (`clave` = "<marco>/<ruta>[#i]"): se clona la que hay
# dibujada, tal como es en el juego (sin lo que el editor le haya cambiado), con la raiz en el origen.
# Si aun no esta (los edificios de una ciudad se plantan en otro hilo), una caja de espera que
# reaplica() cambia por la copia buena.
func _copia_fija(clave: String) -> Node3D:
	var m = _marcos.get(clave.get_slice("/", 0))
	var n: Node3D = nodo_fijo(m, clave) if m != null else null
	if n == null:
		var espera := _caja_perdida()
		espera.set_meta("copia_pendiente", true)
		return espera
	var i := indice_fijo(clave)
	if i >= 0:
		var mmi := n as MultiMeshInstance3D
		if mmi == null or mmi.multimesh == null or mmi.multimesh.mesh == null:
			return _caja_perdida()
		var raiz := Node3D.new()
		var mi := MeshInstance3D.new()
		mi.name = "Malla"
		mi.mesh = mmi.multimesh.mesh
		mi.material_override = mmi.material_override
		mi.cast_shadow = mmi.cast_shadow
		raiz.add_child(mi)
		return raiz
	var c := n.duplicate() as Node3D
	if c == null:
		return _caja_perdida()
	c.transform = Transform3D.IDENTITY
	c.visible = true
	for k in ["_ed_xf", "_ed_vis"]:
		if c.has_meta(k):
			c.remove_meta(k)
	quita_colores(c)
	return c


# Lo que va a ser la transformada de una copia de una pieza fija, en la raiz de su marco: la que tiene
# ahora en el mundo (para una instancia de MultiMesh, la de esa instancia).
func xf_de_fija(clave_marco: String, nodo: Node3D) -> Transform3D:
	var m = _marcos.get(clave_marco)
	if m == null or nodo == null:
		return Transform3D.IDENTITY
	return (m["raiz"] as Node3D).global_transform.affine_inverse() * nodo.global_transform


func _modelo(ruta: String) -> Node3D:
	if not _modelos.has(ruta):
		_modelos[ruta] = load(ruta) as PackedScene if ResourceLoader.exists(ruta) else null
	var ps: PackedScene = _modelos[ruta]
	if ps == null:
		return _caja_perdida()
	var n := ps.instantiate() as Node3D
	return n if n != null else _caja_perdida()


# Lo que no se puede dibujar (un modelo que ya no esta): una caja magenta, para que se vea y se borre.
func _caja_perdida() -> Node3D:
	var n := Node3D.new()
	var mi := MeshInstance3D.new()
	mi.mesh = BoxMesh.new()
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(1, 0, 1)
	mi.material_override = m
	mi.position.y = 0.5
	n.add_child(mi)
	return n


func _luz(p: Dictionary) -> Node3D:
	var n := Node3D.new()
	var c: Array = p.get("color", [1, 1, 1])
	var col := Color(float(c[0]), float(c[1]), float(c[2]))
	var l: Light3D
	if bool(p.get("foco", false)):
		var s := SpotLight3D.new()
		s.spot_angle = float(p.get("angulo", 35.0))
		s.spot_range = float(p.get("alcance", 8.0))
		l = s
	else:
		var o := OmniLight3D.new()
		o.omni_range = float(p.get("alcance", 8.0))
		l = o
	l.name = "Luz"
	l.light_color = col
	l.light_energy = float(p.get("energia", 2.0))
	l.shadow_enabled = false
	n.add_child(l)
	# Una bola que solo se ve con el editor abierto, para poder elegirla.
	var bola := MeshInstance3D.new()
	bola.name = "AyudaLuz"
	var sm := SphereMesh.new()
	sm.radius = 0.15
	sm.height = 0.3
	bola.mesh = sm
	var mb := StandardMaterial3D.new()
	mb.albedo_color = col
	mb.emission_enabled = true
	mb.emission = col
	mb.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	bola.material_override = mb
	bola.visible = ver_ayudas
	bola.add_to_group("ayuda_editor")
	n.add_child(bola)
	return n


func _ajusta_luz(l: Light3D, alcance: float) -> void:
	# La escala del PADRE (una luz no hereda escala: su propia transformada siempre mide 1), y medida como
	# largo del eje, no con get_scale(): en una base especular (ciudad, hangar) get_scale() sale negativo
	# y la luz se quedaba con alcance negativo, apagada.
	var padre := l.get_parent_node_3d()
	var k := padre.global_transform.basis.x.length() if padre != null else 1.0
	if l is OmniLight3D:
		(l as OmniLight3D).omni_range = alcance * k
	elif l is SpotLight3D:
		(l as SpotLight3D).spot_range = alcance * k


# ------------------------------------------------------------
#  Formas y diseños
# ------------------------------------------------------------

static func malla_de(prim: String) -> Mesh:
	match prim:
		"caja":
			return BoxMesh.new()
		"cilindro":
			var c := CylinderMesh.new()
			c.top_radius = 0.5
			c.bottom_radius = 0.5
			c.height = 1.0
			return c
		"esfera":
			var s := SphereMesh.new()
			s.radius = 0.5
			s.height = 1.0
			return s
		"cono":
			var c := CylinderMesh.new()
			c.top_radius = 0.0
			c.bottom_radius = 0.5
			c.height = 1.0
			return c
		"rampa":
			var p := PrismMesh.new()
			p.left_to_right = 0.0
			return p
		"toro":
			var t := TorusMesh.new()
			t.inner_radius = 0.3
			t.outer_radius = 0.5
			return t
		"capsula":
			var k := CapsuleMesh.new()
			k.radius = 0.25
			k.height = 1.0
			return k
		"plano":
			var q := BoxMesh.new()
			q.size = Vector3(1.0, 0.02, 1.0)
			return q
	return BoxMesh.new()


func _forma(f: Dictionary) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = "Forma"
	mi.mesh = malla_de(str(f.get("prim", "caja")))
	mi.transform = transformada(f)
	var c: Array = f.get("color", [0.7, 0.7, 0.72])
	# Como material de SUPERFICIE, no como material_override: este taparia los colores por pieza.
	mi.set_surface_override_material(0, material_de({"color": c, "emite": f.get("emite", 0.0), "metal": f.get("metal", 0.0),
		"alfa": f.get("alfa", 1.0)}, null))
	return mi


# Un diseño hecho con formas: una malla por forma (lo mismo que dibuja el taller).
func construye_diseno(formas: Array) -> Node3D:
	var n := Node3D.new()
	for i in formas.size():
		if formas[i] is Dictionary:
			var mi := _forma(formas[i])
			mi.name = "Forma_%d" % i
			n.add_child(mi)
	return n


# ------------------------------------------------------------
#  Colores por pieza
# ------------------------------------------------------------

# Las piezas coloreables de un nodo: "<ruta del MeshInstance3D>#<superficie>" -> MeshInstance3D.
static func piezas(raiz: Node) -> Dictionary:
	var r := {}
	var lista: Array = [raiz] if raiz is MeshInstance3D else []
	lista.append_array(raiz.find_children("*", "MeshInstance3D", true, false))
	for mi in lista:
		var m := mi as MeshInstance3D
		if m.mesh == null or m.is_in_group("ayuda_editor"):
			continue
		var ruta := str(raiz.get_path_to(m))
		for s in m.mesh.get_surface_count():
			r["%s#%d" % [ruta, s]] = m
	return r


# Un material a partir del original de la pieza y del color que le toca (cacheado por firma).
func material_de(c: Dictionary, base: Material) -> Material:
	var firma := "%s|%s" % [str(base.get_instance_id()) if base != null else "-", JSON.stringify(c)]
	if _materiales.has(firma):
		return _materiales[firma]
	var m: StandardMaterial3D
	if base is StandardMaterial3D:
		m = (base as StandardMaterial3D).duplicate()
	else:
		m = StandardMaterial3D.new()
	if c.has("color"):
		var col: Array = c["color"]
		m.albedo_color = Color(float(col[0]), float(col[1]), float(col[2]), m.albedo_color.a)
	if c.has("emite") and float(c["emite"]) > 0.0:
		m.emission_enabled = true
		m.emission = m.albedo_color
		m.emission_energy_multiplier = float(c["emite"])
	if c.has("metal"):
		m.metallic = float(c["metal"])
	if c.has("rugosidad"):
		m.roughness = float(c["rugosidad"])
	if c.has("alfa") and float(c["alfa"]) < 0.999:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.albedo_color.a = float(c["alfa"])
	_materiales[firma] = m
	return m


func aplica_colores(raiz: Node, colores) -> void:
	if not (colores is Dictionary):
		return
	var ps := piezas(raiz)
	for k in colores:
		var mi: MeshInstance3D = ps.get(str(k))
		if mi == null:
			continue
		var s := int(str(k).get_slice("#", 1))
		# Una malla con material_override (muchas piezas del juego hechas en codigo) lo usa en todas sus
		# superficies y tapa los de superficie: entonces el color va en ese override.
		if mi.material_override != null or mi.has_meta("_ed_orig_mo"):
			if not mi.has_meta("_ed_orig_mo"):
				mi.set_meta("_ed_orig_mo", mi.material_override)
			mi.material_override = material_de(colores[k], mi.get_meta("_ed_orig_mo"))
			continue
		var base: Material = mi.get_active_material(s)
		# El original, antes del primer cambio, para poder volver a el.
		var clave_orig := "_ed_orig_%d" % s
		if not mi.has_meta(clave_orig):
			mi.set_meta(clave_orig, mi.get_surface_override_material(s))
		else:
			var o = mi.get_meta(clave_orig)
			base = o if o != null else mi.mesh.surface_get_material(s)
		mi.set_surface_override_material(s, material_de(colores[k], base))


func quita_colores(raiz: Node) -> void:
	var lista: Array = [raiz] if raiz is MeshInstance3D else []
	lista.append_array(raiz.find_children("*", "MeshInstance3D", true, false))
	for mi in lista:
		var m := mi as MeshInstance3D
		if m.mesh == null:
			continue
		if m.has_meta("_ed_orig_mo"):
			m.material_override = m.get_meta("_ed_orig_mo")
			m.remove_meta("_ed_orig_mo")
		for s in m.mesh.get_surface_count():
			var k := "_ed_orig_%d" % s
			if m.has_meta(k):
				m.set_surface_override_material(s, m.get_meta(k))
				m.remove_meta(k)


# ------------------------------------------------------------
#  Piezas fijas del juego
# ------------------------------------------------------------

func nodo_fijo(m: Dictionary, clave: String) -> Node3D:
	var ruta := clave.substr(clave.find("/") + 1).get_slice("#", 0)
	return resuelve(m["nodo"], ruta) as Node3D


# La ruta de una pieza desde su marco, estable entre partidas. Los nodos creados en codigo sin nombre
# (textos, personajes, piezas repetidas) llevan uno automatico ("@Label3D@1234") que cambia cada vez:
# esos tramos se guardan por su posicion entre sus hermanos ("$7"), que no cambia porque se construyen
# siempre en el mismo orden.
static func ruta_de(marco_nodo: Node, n: Node) -> String:
	var tramos: PackedStringArray = []
	var x := n
	while x != null and x != marco_nodo:
		var nombre := str(x.name)
		tramos.insert(0, ("$%d" % x.get_index()) if nombre.contains("@") else nombre)
		x = x.get_parent()
	if x == null:
		return ""
	return "/".join(tramos)


static func resuelve(marco_nodo: Node, ruta: String) -> Node:
	var x := marco_nodo
	for t in ruta.split("/", false):
		if x == null:
			return null
		if t.begins_with("$"):
			var i := int(t.substr(1))
			x = x.get_child(i) if i >= 0 and i < x.get_child_count() else null
		else:
			x = x.get_node_or_null(NodePath(t))
	return x


# Las piezas de un MultiMesh (los edificios y el mobiliario de las ciudades) no son nodos: su clave
# acaba en "#<indice>" y se cambia la transformada de esa instancia. Sin colores: un MultiMesh los
# comparte todos.
static func indice_fijo(clave: String) -> int:
	var ruta := clave.substr(clave.find("/") + 1)
	return int(ruta.get_slice("#", 1)) if ruta.contains("#") else -1


static func xf_fija(v: Dictionary, xf: Transform3D) -> Transform3D:
	var dc := descompone(xf.basis)
	var q: Quaternion = dc["q"]
	var e: Vector3 = dc["e"]
	var p := xf.origin
	if v.has("pos"):
		p = Vector3(float(v["pos"][0]), float(v["pos"][1]), float(v["pos"][2]))
	if v.has("rot"):
		q = Quaternion(float(v["rot"][0]), float(v["rot"][1]), float(v["rot"][2]), float(v["rot"][3])).normalized()
	if v.has("escala"):
		e = Vector3(float(v["escala"][0]), float(v["escala"][1]), float(v["escala"][2]))
	return compone(q, e, p, bool(dc["espejo"]))


func _aplica_instancia(n: Node3D, i: int, v: Dictionary) -> void:
	var mmi := n as MultiMeshInstance3D
	if mmi == null or mmi.multimesh == null or i < 0 or i >= mmi.multimesh.instance_count:
		return
	var orig: Dictionary = mmi.get_meta("_ed_mm", {})
	if not orig.has(i):
		orig[i] = mmi.multimesh.get_instance_transform(i)
		mmi.set_meta("_ed_mm", orig)
	var xf := xf_fija(v, orig[i])
	if bool(v.get("oculto", false)):
		xf = Transform3D(Basis.from_scale(Vector3.ZERO), xf.origin)
	mmi.multimesh.set_instance_transform(i, xf)
	_arrastra_azotea(mmi, i, xf)


func _restaura_instancia(n: Node3D, i: int) -> void:
	var mmi := n as MultiMeshInstance3D
	if mmi == null or not mmi.has_meta("_ed_mm"):
		return
	var orig: Dictionary = mmi.get_meta("_ed_mm")
	if orig.has(i):
		mmi.multimesh.set_instance_transform(i, orig[i])
		_arrastra_azotea(mmi, i, orig[i])


# Los trastos de azotea de un edificio de ciudad (PlanetCity._planta_azotea) van con el.
static func _arrastra_azotea(mmi: MultiMeshInstance3D, i: int, xf: Transform3D) -> void:
	var hijos: Dictionary = mmi.get_meta("azotea", {})
	for e in hijos.get(i, []):
		var hijo: MultiMeshInstance3D = e[0]
		if is_instance_valid(hijo):
			hijo.multimesh.set_instance_transform(int(e[1]), xf * (e[2] as Transform3D))


# Apunta como es una pieza fija antes de tocarla (el editor la mueve en local antes de que el servidor
# lo confirme, y restaurar tiene que volver a como era de verdad).
func guarda_original(n: Node3D, instancia: int = -1) -> void:
	if n == null:
		return
	if instancia >= 0:
		var mmi := n as MultiMeshInstance3D
		if mmi == null or mmi.multimesh == null:
			return
		var orig: Dictionary = mmi.get_meta("_ed_mm", {})
		if not orig.has(instancia):
			orig[instancia] = mmi.multimesh.get_instance_transform(instancia)
			mmi.set_meta("_ed_mm", orig)
	elif not n.has_meta("_ed_xf"):
		n.set_meta("_ed_xf", n.transform)
		n.set_meta("_ed_vis", n.visible)


# Vuelve a aplicar las piezas fijas de un marco: para lo que se construye despues de registrarlo
# (los edificios de una ciudad se plantan en otro hilo).
func reaplica(tipo: String, ref: String) -> void:
	var m = _marcos.get(tipo + ":" + ref)
	if m == null:
		return
	for k in (m["fijas"] as Dictionary).keys():
		_aplica_fija(m, k, m["fijas"][k])
	# Las copias de piezas que aun no estaban se rehacen ahora (las de cualquier marco: la pieza
	# original puede ser de este y la copia estar en otro).
	for k in _marcos:
		var mk: Dictionary = _marcos[k]
		for id in (mk["objetos"] as Dictionary).keys():
			var n = mk["objetos"][id]
			if is_instance_valid(n) and (n as Node).has_meta("copia_pendiente"):
				var o: Dictionary = mk["datos"][id]
				_quita_objeto(mk, id)
				_pon_objeto(mk, o)


func _aplica_fija(m: Dictionary, clave: String, v: Dictionary) -> void:
	m["fijas"][clave] = v
	var n := nodo_fijo(m, clave)
	if n != null and indice_fijo(clave) >= 0:
		_aplica_instancia(n, indice_fijo(clave), v)
		return
	if n == null:
		return
	# Las ediciones viejas de una estructura (la galeria entera movida) se ignoran: su colision no la sigue.
	if n.has_meta(ESTRUCTURA):
		return
	if not n.has_meta("_ed_xf"):
		n.set_meta("_ed_xf", n.transform)
		n.set_meta("_ed_vis", n.visible)
	n.transform = xf_fija(v, n.get_meta("_ed_xf"))
	n.visible = not bool(v.get("oculto", false)) and bool(n.get_meta("_ed_vis"))
	quita_colores(n)
	aplica_colores(n, v.get("colores", {}))


func _restaura_fija(m: Dictionary, clave: String) -> void:
	var n := nodo_fijo(m, clave)
	if n != null and indice_fijo(clave) >= 0:
		_restaura_instancia(n, indice_fijo(clave))
		return
	if n == null or not n.has_meta("_ed_xf"):
		return
	n.transform = n.get_meta("_ed_xf")
	n.visible = n.get_meta("_ed_vis")
	quita_colores(n)


# ------------------------------------------------------------
#  Colision
# ------------------------------------------------------------

# Una caja por objeto solido, en el nodo fisico del marco (sin escala y diestro).
func _colision(m: Dictionary, id: String) -> void:
	var n = (m["objetos"] as Dictionary).get(id)
	if n == null or not is_instance_valid(n) or not (n as Node3D).is_inside_tree():
		return
	var fisica: Node3D = m["fisica"]
	var b := (m["nodo"] as Node3D).global_transform.basis.orthonormalized()
	if b.determinant() < 0.0:
		b.z = -b.z
	fisica.global_transform = Transform3D(b, (m["nodo"] as Node3D).global_position)
	for c in (m["cuerpos"] as Dictionary).get(id, []):
		if is_instance_valid(c):
			c.queue_free()
	var caja := caja_de(n)
	if caja.size == Vector3.ZERO:
		return
	var w := (n as Node3D).global_transform
	var centro := w * caja.get_center()
	var ejes := w.basis
	var tam := Vector3(caja.size.x * ejes.x.length(), caja.size.y * ejes.y.length(), caja.size.z * ejes.z.length())
	var bb := ejes.orthonormalized()
	if bb.determinant() < 0.0:
		bb.z = -bb.z
	var cuerpo := StaticBody3D.new()
	cuerpo.collision_layer = CAPA
	cuerpo.collision_mask = 0
	cuerpo.set_meta("editor_id", id)
	var forma := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = tam.max(Vector3.ONE * 0.02)
	forma.shape = bs
	cuerpo.add_child(forma)
	fisica.add_child(cuerpo)
	cuerpo.global_transform = Transform3D(bb, centro)
	m["cuerpos"][id] = [cuerpo]


# La caja de un nodo en sus propias coordenadas (sin su transformada).
static func caja_de(n: Node3D) -> AABB:
	var caja := AABB()
	var primero := true
	var inv := n.global_transform.affine_inverse()
	for v in n.find_children("*", "VisualInstance3D", true, false):
		var vi := v as VisualInstance3D
		if vi.is_in_group("ayuda_editor") or vi is Light3D:
			continue
		var a: AABB = (inv * vi.global_transform) * vi.get_aabb()
		caja = a if primero else caja.merge(a)
		primero = false
	return caja


func muestra_ayudas(si: bool) -> void:
	ver_ayudas = si
	for n in get_tree().get_nodes_in_group("ayuda_editor"):
		(n as Node3D).visible = si
