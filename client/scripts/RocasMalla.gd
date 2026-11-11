extends RefCounted

# ============================================================
#  MALLAS DE ROCA HORNEADAS
#
#  El asteroide minable desplaza una esfera en el shader de vertices:
#  vale para cinco piedras, no para veinte mil. Aqui la silueta se
#  calcula una vez en la CPU y se guarda: una icosfera abollada con
#  ruido y luego partida por planos, que es lo que da las caras planas
#  y los cantos de roca fracturada de las referencias (nada de patatas).
#
#  Cada malla lleva sus LOD generados, asi que una roca de 200 m a
#  quince kilometros cuesta lo mismo que un guijarro.
# ============================================================

const VARIANTES := 6

# ------------------------------------------------------------
#  ASTEROIDES DE ROCKFORM (10/10/2026)
#
#  Dieciseis asteroides hechos en Blender con los nodos de RockForm
#  (blender/asteroides_rockform.py): patatas con crateres, binarios de
#  contacto, montones de escombros, lajas, esquirlas y trozos de corteza.
#  Cada uno en tres mallas: _hi (1600 tri), _lo (320 tri, para las
#  pequenas y lo lejano) y _mini (96 tri, para la grava: son miles a la
#  vez y cuentan los vertices). El detalle de la alta va en un atlas 4x4
#  comun: normal en rojo y verde, oclusion en azul (nada de color de
#  vertice: impedia generar los LOD). Medidas: centrados y con semieje
#  mayor 0,5.
#  SIN_ASTEROIDES_RF=1 vuelve a las icosferas de abajo.
# ------------------------------------------------------------
const ASTEROIDES_GLB := "res://assets/rocas/asteroides_rf.glb"
const ASTEROIDES_NORMAL := "res://assets/rocas/asteroides_rf_normal.png"

# [nombre, redonda]. Las redondas sirven de nucleo al asteroide minable;
# las demas, de fragmento o de decorado.
const ASTEROIDES_RF := [
	["ast_patata_a", true], ["ast_patata_b", true], ["ast_canto_a", true],
	["ast_bilobulo_a", true], ["ast_bilobulo_b", true], ["ast_escombros_a", true],
	["ast_escombros_b", true], ["ast_frag_a", false], ["ast_bilobulo_c", true],
	["ast_esquirla_b", false], ["ast_losa_a", false], ["ast_bloque_a", true],
	["ast_basalto_a", false], ["ast_cristal_a", false], ["ast_laja_a", false],
	["ast_hemis_a", true],
]

static var _cache: Dictionary = {}
static var _rf: Dictionary = {}
static var _rf_probado := false


## Si estan los asteroides de RockForm (y no se han apagado).
static func hay_rf() -> bool:
	if not _rf_probado:
		_rf_probado = true
		if OS.get_environment("SIN_ASTEROIDES_RF") != "1" and ResourceLoader.exists(ASTEROIDES_GLB):
			var escena := load(ASTEROIDES_GLB) as PackedScene
			if escena:
				var raiz := escena.instantiate()
				var pila: Array = [raiz]
				while not pila.is_empty():
					var n: Node = pila.pop_back()
					pila.append_array(n.get_children())
					if n is MeshInstance3D:
						_rf[String(n.name)] = (n as MeshInstance3D).mesh
				raiz.free()
				_encadena()
	return not _rf.is_empty()


# La importacion del glb no les pone LOD (las icosferas llevan siete), y el
# simplificador de Godot apenas puede con las costuras de UV. Pero ya hay
# tres versiones de cada asteroide con las mismas UV: se juntan sus
# vertices en una malla y la baja y la mini pasan a ser LOD de la alta.
# Distancias (error en unidades de malla) como las de las icosferas.
const LOD_LO := 0.05
const LOD_MINI := 0.16


static func _encadena() -> void:
	for a in ASTEROIDES_RF:
		var n: String = a[0]
		if not (_rf.has(n + "_hi") and _rf.has(n + "_lo") and _rf.has(n + "_mini")):
			continue
		_rf[n + "_hi"] = _junta([_rf[n + "_hi"], _rf[n + "_lo"], _rf[n + "_mini"]], [LOD_LO, LOD_MINI])
		_rf[n + "_lo"] = _junta([_rf[n + "_lo"], _rf[n + "_mini"]], [LOD_MINI])


static func _junta(mallas: Array, distancias: Array) -> ArrayMesh:
	var pos := PackedVector3Array()
	var nor := PackedVector3Array()
	var tan := PackedFloat32Array()
	var uv := PackedVector2Array()
	var indices: Array[PackedInt32Array] = []
	for m: Mesh in mallas:
		var arr := m.surface_get_arrays(0)
		var base := pos.size()
		pos.append_array(arr[Mesh.ARRAY_VERTEX])
		nor.append_array(arr[Mesh.ARRAY_NORMAL])
		tan.append_array(arr[Mesh.ARRAY_TANGENT])
		uv.append_array(arr[Mesh.ARRAY_TEX_UV])
		var idx := PackedInt32Array(arr[Mesh.ARRAY_INDEX])
		for i in idx.size():
			idx[i] += base
		indices.append(idx)
	var out := []
	out.resize(Mesh.ARRAY_MAX)
	out[Mesh.ARRAY_VERTEX] = pos
	out[Mesh.ARRAY_NORMAL] = nor
	out[Mesh.ARRAY_TANGENT] = tan
	out[Mesh.ARRAY_TEX_UV] = uv
	out[Mesh.ARRAY_INDEX] = indices[0]
	var lods := {}
	for i in distancias.size():
		lods[float(distancias[i])] = indices[i + 1]
	var am := ArrayMesh.new()
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, out, [], lods)
	return am


## Cuantas formas distintas hay para repartir.
static func variantes() -> int:
	return ASTEROIDES_RF.size() if hay_rf() else VARIANTES


## Asteroide de RockForm: `detalle` 1 da la mini, 2 la baja y 3+ la
## alta (como las subdivisiones de la icosfera). null si no hay glb.
## `redonda` limita a las que sirven de nucleo.
static func malla_rf(variante: int, detalle: int, redonda := false) -> Mesh:
	if not hay_rf():
		return null
	var lista := ASTEROIDES_RF
	if redonda:
		lista = ASTEROIDES_RF.filter(func(a): return a[1])
	var nombre: String = lista[posmod(variante, lista.size())][0]
	var sufijo := "_hi"
	if detalle <= 1:
		sufijo = "_mini"
	elif detalle == 2:
		sufijo = "_lo"
	return _rf.get(nombre + sufijo)


static func normal_rf() -> Texture2D:
	return load(ASTEROIDES_NORMAL) as Texture2D


## Malla de roca de radio ~0.5 (como la SphereMesh de siempre).
## `detalle` es el numero de subdivisiones de la icosfera (1..5).
## Con los asteroides de RockForm cargados devuelve uno de ellos.
static func malla(variante: int, detalle: int) -> Mesh:
	var rf := malla_rf(variante, detalle)
	if rf:
		return rf
	var clave := "%d_%d" % [variante % VARIANTES, detalle]
	if _cache.has(clave):
		return _cache[clave]
	var m := _construye(variante % VARIANTES, detalle)
	_cache[clave] = m
	return m


static func _construye(variante: int, detalle: int) -> Mesh:
	var datos := _icosfera(clampi(detalle, 0, 5))
	var verts: PackedVector3Array = datos[0]
	var indices: PackedInt32Array = datos[1]

	var rng := RandomNumberGenerator.new()
	rng.seed = 7919 * (variante + 1)

	var ruido := FastNoiseLite.new()
	ruido.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	ruido.seed = variante * 131 + 17
	ruido.frequency = 1.1
	ruido.fractal_type = FastNoiseLite.FRACTAL_FBM
	ruido.fractal_octaves = 4

	var crestas := FastNoiseLite.new()
	crestas.noise_type = FastNoiseLite.TYPE_CELLULAR
	crestas.seed = variante * 977 + 3
	crestas.frequency = 2.3
	crestas.cellular_return_type = FastNoiseLite.RETURN_DISTANCE2_SUB

	# Planos de fractura: cada uno rebana un casquete de la roca.
	var planos: Array = []
	for i in range(rng.randi_range(5, 9)):
		var n := Vector3(rng.randfn(), rng.randfn(), rng.randfn()).normalized()
		planos.append([n, rng.randf_range(0.55, 0.9)])

	# Alargada o achatada, como casi todas las de verdad.
	var estira := Vector3(rng.randf_range(0.95, 1.35), rng.randf_range(0.6, 0.9), rng.randf_range(0.75, 1.05))

	for i in range(verts.size()):
		var d := verts[i]
		var r := 1.0 + ruido.get_noise_3dv(d * 1.3) * 0.32
		r += crestas.get_noise_3dv(d) * 0.07
		var p := d * r
		for pl in planos:
			var n: Vector3 = pl[0]
			var corte: float = pl[1]
			var h := p.dot(n)
			if h > corte:
				# Casi plano, con un pelo de ruido para que no parezca serrado.
				p -= n * (h - corte) * 0.94
		verts[i] = p * estira * 0.5

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for v in verts:
		st.add_vertex(v)
	for idx in indices:
		st.add_index(idx)
	st.generate_normals()
	var arrays := st.commit_to_arrays()

	if detalle < 3:
		var am := ArrayMesh.new()
		am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		return am

	var im := ImporterMesh.new()
	im.add_surface(Mesh.PRIMITIVE_TRIANGLES, arrays)
	im.generate_lods(60.0, 0.0, [])
	return im.get_mesh()


# Icosfera unitaria: [vertices, indices].
static func _icosfera(subdiv: int) -> Array:
	var t := (1.0 + sqrt(5.0)) / 2.0
	var v := PackedVector3Array([
		Vector3(-1, t, 0), Vector3(1, t, 0), Vector3(-1, -t, 0), Vector3(1, -t, 0),
		Vector3(0, -1, t), Vector3(0, 1, t), Vector3(0, -1, -t), Vector3(0, 1, -t),
		Vector3(t, 0, -1), Vector3(t, 0, 1), Vector3(-t, 0, -1), Vector3(-t, 0, 1),
	])
	for i in range(v.size()):
		v[i] = v[i].normalized()
	var f := PackedInt32Array([
		0, 11, 5, 0, 5, 1, 0, 1, 7, 0, 7, 10, 0, 10, 11,
		1, 5, 9, 5, 11, 4, 11, 10, 2, 10, 7, 6, 7, 1, 8,
		3, 9, 4, 3, 4, 2, 3, 2, 6, 3, 6, 8, 3, 8, 9,
		4, 9, 5, 2, 4, 11, 6, 2, 10, 8, 6, 7, 9, 8, 1,
	])
	for _s in range(subdiv):
		var medios := {}
		var nf := PackedInt32Array()
		for k in range(0, f.size(), 3):
			var a := f[k]
			var b := f[k + 1]
			var c := f[k + 2]
			var ab := _medio(a, b, v, medios)
			var bc := _medio(b, c, v, medios)
			var ca := _medio(c, a, v, medios)
			nf.append_array([a, ab, ca, b, bc, ab, c, ca, bc, ab, bc, ca])
		f = nf
	# SurfaceTool espera el sentido horario de Godot: se invierte cada cara.
	for k in range(0, f.size(), 3):
		var tmp := f[k + 1]
		f[k + 1] = f[k + 2]
		f[k + 2] = tmp
	return [v, f]


static func _medio(a: int, b: int, v: PackedVector3Array, medios: Dictionary) -> int:
	var clave := mini(a, b) * 100000 + maxi(a, b)
	if medios.has(clave):
		return medios[clave]
	v.append(((v[a] + v[b]) * 0.5).normalized())
	var i := v.size() - 1
	medios[clave] = i
	return i
