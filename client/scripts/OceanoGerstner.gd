extends Node3D

# ============================================================
#  MALLA DE OCEANO
#
#  Cerca del jugador el mar es una malla de verdad, con olas de Gerstner
#  que desplazan sus vertices (ver planet_biomes.gdshader, `oc_modo`). Lejos
#  de ella sigue mandando el agua plana del parche, con olas solo en la
#  normal.
#
#  Son cuatro rejillas concentricas de 128x128 celdas, cada una con celdas
#  4 veces mayores que la anterior y con un hueco donde manda la mas fina:
#
#      celda   2,5 m   semiancho   160 m
#      celda    10 m   semiancho   640 m
#      celda    40 m   semiancho  2560 m
#      celda   160 m   semiancho 10240 m
#
#  Las rejillas NO son visuales solamente por casualidad: la colision y el
#  aterrizaje los resuelve el servidor sobre un nivel del mar plano. Las olas
#  miden unos metros y mueren en la orilla, asi que nada de esto cambia donde
#  esta el suelo.
#
#  Usan el MISMO material que el parche (uniformes de instancia para el
#  centro y el hueco), asi que el ambiente, la calima y las nubes les llegan
#  sin copiar nada.
# ============================================================

const CELDAS := [2.5, 10.0, 40.0, 160.0]
const LADO := 128                 # celdas por lado
const HUECO_FRACCION := 0.965     # el borde interior se solapa un poco: sin grietas
const ELEVACION := [0.18, 0.12, 0.06, 0.0]

var _radio := 7000.0
var _rejillas: Array = []         # MeshInstance3D
var _dq: Array = []               # ultima direccion cuantizada de cada rejilla
var _base: Array = []             # [t, b] de cada rejilla
# Las naves amarizadas que hunden el agua bajo su casco (ver _cascos()).
const OLAS := preload("res://scripts/OlasMar.gd")
const CASCOS_MAX := 4
const CASCOS_RADIO := 800.0      # m de la camara: mas lejos no se nota


func setup(material: ShaderMaterial, radio: float) -> void:
	_radio = radio
	for i in range(CELDAS.size()):
		var celda: float = CELDAS[i]
		var medio: float = celda * LADO * 0.5
		var mi := MeshInstance3D.new()
		mi.name = "Oceano_%d" % i
		mi.mesh = _malla(medio)
		mi.material_override = material
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		# Los vertices se recolocan en el shader: el recinto de la malla
		# plana no dice nada de donde acaban. Sin esto el motor los descarta.
		mi.custom_aabb = AABB(Vector3(-radio * 1.3, -radio * 1.3, -radio * 1.3), Vector3.ONE * radio * 2.6)
		mi.visible = false
		mi.set_instance_shader_parameter("oc_modo", 1.0)
		mi.set_instance_shader_parameter("oc_celda", celda)
		mi.set_instance_shader_parameter("oc_lift", ELEVACION[i])
		add_child(mi)
		_rejillas.append(mi)
		_dq.append(Vector3.UP)
		_base.append([Vector3.RIGHT, Vector3.BACK])


func _malla(medio: float) -> ArrayMesh:
	var n := LADO + 1
	var verts := PackedVector3Array()
	verts.resize(n * n)
	var paso := medio * 2.0 / LADO
	for j in range(n):
		for i in range(n):
			verts[j * n + i] = Vector3(-medio + i * paso, 0.0, -medio + j * paso)
	var idx := PackedInt32Array()
	idx.resize(LADO * LADO * 6)
	var k := 0
	for j in range(LADO):
		for i in range(LADO):
			var a := j * n + i
			idx[k] = a
			idx[k + 1] = a + 1
			idx[k + 2] = a + n
			idx[k + 3] = a + 1
			idx[k + 4] = a + n + 1
			idx[k + 5] = a + n
			k += 6
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_INDEX] = idx
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return m


# `dir`: direccion unitaria (en el espacio local del planeta) bajo la camara.
# `parche`: la malla del parche, que deja de pintar agua bajo las rejillas.
func actualiza(dir: Vector3, parche: MeshInstance3D, altitud: float = 100.0) -> void:
	for i in range(_rejillas.size()):
		var celda: float = CELDAS[i]
		# Cada rejilla se ancla a una retícula: si siguiera a la camara sin
		# mas, sus vertices resbalarian bajo las olas y el mar centellearia.
		var nq := _radio / celda
		var q := ((dir * nq).round() / nq).normalized()
		_dq[i] = q
		var arriba := Vector3.UP if absf(q.y) < 0.9 else Vector3.RIGHT
		var t := arriba.cross(q).normalized()
		var b := q.cross(t)
		_base[i] = [t, b]
		var mi: MeshInstance3D = _rejillas[i]
		mi.visible = OS.get_environment("SIN_OCEANO") != "1"
		mi.set_instance_shader_parameter("oc_alt", altitud)
		mi.set_instance_shader_parameter("oc_centro", q)
		mi.set_instance_shader_parameter("oc_t", t)
		mi.set_instance_shader_parameter("oc_b", b)
		if i > 0:
			var medio_in: float = CELDAS[i - 1] * LADO * 0.5 * HUECO_FRACCION
			mi.set_instance_shader_parameter("oc_hueco_centro", _dq[i - 1])
			mi.set_instance_shader_parameter("oc_hueco_t", _base[i - 1][0])
			mi.set_instance_shader_parameter("oc_hueco_b", _base[i - 1][1])
			mi.set_instance_shader_parameter("oc_hueco_medio", medio_in)
	# El parche no pinta agua bajo la rejilla mas exterior.
	if parche != null:
		var u := CELDAS.size() - 1
		parche.set_instance_shader_parameter("oc_hueco_centro", _dq[u])
		parche.set_instance_shader_parameter("oc_hueco_t", _base[u][0])
		parche.set_instance_shader_parameter("oc_hueco_b", _base[u][1])
		parche.set_instance_shader_parameter("oc_hueco_medio", CELDAS[u] * LADO * 0.5 * HUECO_FRACCION)
	_cascos()


# LAS OLAS NO ATRAVIESAN LOS CASCOS. Cada nave amarizada cercana da su
# huella (ShipController.huella_flotacion()): en el shader, dentro de ella
# el agua no sube por encima de la linea de flotacion del casco. Todo en el
# espacio del planeta, que es el de los vertices de la rejilla.
func _cascos() -> void:
	if _rejillas.is_empty():
		return
	var mat := (_rejillas[0] as MeshInstance3D).material_override as ShaderMaterial
	if mat == null:
		return
	var p0 := PackedVector3Array()
	var u := PackedVector3Array()
	var f := PackedVector3Array()
	var medio := PackedVector2Array()
	var main := get_node_or_null("/root/Main")
	var cam := get_viewport().get_camera_3d()
	if main and cam and "active_ships" in main:
		var inv := (_rejillas[0] as Node3D).global_transform.affine_inverse()
		var huellas: Array = []
		for id in main.active_ships:
			var n = main.active_ships[id]
			if not is_instance_valid(n) or not n.has_method("huella_flotacion"):
				continue
			var d2: float = cam.global_position.distance_squared_to(n.global_position)
			if d2 > CASCOS_RADIO * CASCOS_RADIO:
				continue
			var h: Dictionary = n.huella_flotacion()
			if not h.is_empty():
				huellas.append([d2, h])
		huellas.sort_custom(func(a, b): return a[0] < b[0])
		for k in mini(huellas.size(), CASCOS_MAX):
			var h: Dictionary = huellas[k][1]
			p0.append(inv * ((h["p0"] as Vector3)))
			u.append((inv.basis * (h["u"] as Vector3)).normalized())
			f.append((inv.basis * (h["f"] as Vector3)).normalized())
			medio.append(h["medio"])
	var n_cascos := p0.size()
	if OS.get_environment("SIN_CASCOS") == "1":
		n_cascos = 0                 # para comparar en los bancos (casco_olas.gd)
	while p0.size() < CASCOS_MAX:
		p0.append(Vector3.ZERO)
		u.append(Vector3.UP)
		f.append(Vector3.BACK)
		medio.append(Vector2.ZERO)
	# Los remansos de los asentamientos del mar (OlasMar.remansos): los dos mas cerca de la camara.
	var rems: Array = OLAS.remansos_de(float(mat.get_shader_parameter("terrain_seed")))
	if rems.size() > 1:
		var dc: Vector3 = _dq[0]
		rems.sort_custom(func(a, b): return (a[0] as Vector3).distance_squared_to(dc) < (b[0] as Vector3).distance_squared_to(dc))
	var rc := PackedVector3Array([Vector3.UP, Vector3.UP])
	var rr := PackedFloat32Array([0.0, 0.0])
	for k in mini(rems.size(), OLAS.REMANSO_MAX):
		rc[k] = rems[k][0]
		rr[k] = float(rems[k][1])
	mat.set_shader_parameter("remanso_n", mini(rems.size(), OLAS.REMANSO_MAX))
	mat.set_shader_parameter("remanso_c", rc)
	mat.set_shader_parameter("remanso_r", rr)
	mat.set_shader_parameter("casco_n", n_cascos)
	mat.set_shader_parameter("casco_p0", p0)
	mat.set_shader_parameter("casco_u", u)
	mat.set_shader_parameter("casco_f", f)
	mat.set_shader_parameter("casco_medio", medio)


func apaga(parche: MeshInstance3D) -> void:
	for mi in _rejillas:
		mi.visible = false
	if parche != null:
		parche.set_instance_shader_parameter("oc_hueco_medio", 0.0)
