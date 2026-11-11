class_name ShipHullBuilder
extends RefCounted

# ============================================================
#  GENERADOR MODULAR DE CASCOS
#
#  No apila primitivas: ensambla un vocabulario de piezas segun
#  reglas y lo cuece en un unico ArrayMesh por clase de casco.
#
#  Convencion de la nave: proa hacia +Z, popa hacia -Z.
#  Las piezas se construyen alrededor de los anclajes que ya
#  existen en Ship.tscn (toberas en z=-2.4, cañones en x=+-3.6),
#  para no tener que recolocar los nodos funcionales.
#
#  Surface 0 = casco (ship_hull.gdshader)
#  Surface 1 = cristal de cabina
# ============================================================

# Un casco por (clase, semilla): se genera una vez y se comparte
# entre todas las naves iguales.
static var _cache: Dictionary = {}


static func get_hull(hull_class: String, seed_value: int) -> ArrayMesh:
	var key := "%s:%d" % [hull_class, seed_value]
	if _cache.has(key):
		return _cache[key]

	var mesh := _build_frigate(seed_value)
	_cache[key] = mesh
	return mesh


# ------------------------------------------------------------
#  PRIMITIVA BASE: tronco de piramide de seccion rectangular
#
#  Permite estrechar proa y popa de forma independiente, que es
#  lo que separa un volumen con caracter de una caja.
# ------------------------------------------------------------
static func _add_frustum(st: SurfaceTool, xform: Transform3D,
		front: Vector2, back: Vector2, length: float,
		front_shift: Vector3 = Vector3.ZERO) -> void:

	var hl := length * 0.5
	var f := front * 0.5
	var b := back * 0.5

	var v: Array[Vector3] = [
		Vector3(-f.x, -f.y, hl) + front_shift,
		Vector3(f.x, -f.y, hl) + front_shift,
		Vector3(f.x, f.y, hl) + front_shift,
		Vector3(-f.x, f.y, hl) + front_shift,
		Vector3(-b.x, -b.y, -hl),
		Vector3(b.x, -b.y, -hl),
		Vector3(b.x, b.y, -hl),
		Vector3(-b.x, b.y, -hl),
	]

	# Centro local antes de transformar: sirve para orientar las caras.
	var center := Vector3.ZERO
	for p in v:
		center += p
	center /= float(v.size())

	for i in range(v.size()):
		v[i] = xform * v[i]
	center = xform * center

	var faces := [
		[0, 1, 2, 3], [5, 4, 7, 6], [1, 5, 6, 2],
		[4, 0, 3, 7], [3, 2, 6, 7], [4, 5, 1, 0],
	]
	for face in faces:
		_add_quad(st, v[face[0]], v[face[1]], v[face[2]], v[face[3]], center)


static func _add_quad(st: SurfaceTool, a: Vector3, b: Vector3,
		c: Vector3, d: Vector3, center: Vector3) -> void:

	var n := (b - a).cross(c - a)
	if n.length_squared() < 0.0000001:
		return
	n = n.normalized()

	# El orden de los vertices se corrige contra el centro del volumen,
	# asi ninguna cara queda con la normal hacia dentro.
	var face_center := (a + b + c + d) * 0.25
	if n.dot(face_center - center) < 0.0:
		var tmp := b
		b = d
		d = tmp
		n = -n

	st.set_normal(n)
	st.set_uv(Vector2(0.0, 0.0)); st.add_vertex(a)
	st.set_uv(Vector2(1.0, 0.0)); st.add_vertex(b)
	st.set_uv(Vector2(1.0, 1.0)); st.add_vertex(c)

	st.set_normal(n)
	st.set_uv(Vector2(0.0, 0.0)); st.add_vertex(a)
	st.set_uv(Vector2(1.0, 1.0)); st.add_vertex(c)
	st.set_uv(Vector2(0.0, 1.0)); st.add_vertex(d)


static func _xf(pos: Vector3, rot_deg: Vector3 = Vector3.ZERO) -> Transform3D:
	var b := Basis.from_euler(Vector3(
		deg_to_rad(rot_deg.x), deg_to_rad(rot_deg.y), deg_to_rad(rot_deg.z)))
	return Transform3D(b, pos)


# ------------------------------------------------------------
#  CLASE FRAGATA
# ------------------------------------------------------------
static func _build_frigate(seed_value: int) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	_build_spine(st, rng)
	_build_nose(st, rng)
	_build_nacelles(st, rng)
	_build_pylons(st, rng)
	_build_dorsal(st, rng)
	_build_radiators(st, rng)
	_build_greeble(st, rng)
	_build_asymmetry(st, rng)

	var mesh := ArrayMesh.new()
	st.commit(mesh)

	# Cabina como superficie aparte para poder darle material de cristal.
	var glass := SurfaceTool.new()
	glass.begin(Mesh.PRIMITIVE_TRIANGLES)
	_build_canopy(glass)
	glass.commit(mesh)

	return mesh


# El espinazo se divide en tramos de seccion distinta: es lo que
# impide que el cuerpo se lea como un unico bloque alargado.
static func _build_spine(st: SurfaceTool, rng: RandomNumberGenerator) -> void:
	# z_centro, longitud, seccion proa (x,y), seccion popa (x,y)
	var segments := [
		[1.55, 1.30, Vector2(0.95, 0.62), Vector2(1.35, 0.85)],
		[0.35, 1.10, Vector2(1.35, 0.85), Vector2(1.62, 1.00)],
		[-0.75, 1.10, Vector2(1.62, 1.00), Vector2(1.50, 0.92)],
		[-1.85, 1.10, Vector2(1.50, 0.92), Vector2(1.10, 0.70)],
	]
	for s in segments:
		var jitter := rng.randf_range(0.94, 1.06)
		_add_frustum(st, _xf(Vector3(0.0, 0.0, s[0])),
			s[2] * jitter, s[3] * jitter, s[1])

	# Quilla ventral: rompe la silueta vista de perfil.
	_add_frustum(st, _xf(Vector3(0.0, -0.62, -0.35)),
		Vector2(0.85, 0.34), Vector2(1.05, 0.46), 2.60)


static func _build_nose(st: SurfaceTool, rng: RandomNumberGenerator) -> void:
	# Proa en dos tramos: uno afilado y una punta de sensores desplazada.
	_add_frustum(st, _xf(Vector3(0.0, 0.0, 2.55)),
		Vector2(0.42, 0.30), Vector2(0.95, 0.62), 0.70)
	_add_frustum(st, _xf(Vector3(0.0, -0.05, 3.05)),
		Vector2(0.14, 0.12), Vector2(0.40, 0.28), 0.42,
		Vector3(rng.randf_range(-0.05, 0.05), 0.0, 0.0))


# Las gondolas envuelven las toberas que ya existen en la escena.
static func _build_nacelles(st: SurfaceTool, rng: RandomNumberGenerator) -> void:
	for side in [-1.0, 1.0]:
		var x: float = 1.0 * side

		# Cuerpo de la gondola, desplazado del eje y abierto hacia fuera.
		_add_frustum(st, _xf(Vector3(x, -0.10, -1.75), Vector3(0.0, -2.0 * side, 0.0)),
			Vector2(0.62, 0.58), Vector2(0.86, 0.80), 1.85)

		# Anillo de tobera: seccion mayor, estrechandose hacia popa.
		_add_frustum(st, _xf(Vector3(x, -0.10, -2.78)),
			Vector2(0.94, 0.88), Vector2(0.74, 0.70), 0.36)

		# Pilon que une la gondola al espinazo.
		_add_frustum(st, _xf(Vector3(x * 0.55, -0.10, -1.60)),
			Vector2(0.90, 0.34), Vector2(0.70, 0.28), 0.55)

		# Refrigeracion sobre la gondola.
		var n := rng.randi_range(2, 3)
		for i in range(n):
			var z: float = -1.30 - float(i) * 0.42
			_add_frustum(st, _xf(Vector3(x, 0.34, z)),
				Vector2(0.52, 0.10), Vector2(0.58, 0.12), 0.24)


# Los pilones llevan la estructura hasta los cañones en x=+-3.6,
# barridos hacia popa para que la planta no sea un rectangulo.
static func _build_pylons(st: SurfaceTool, rng: RandomNumberGenerator) -> void:
	for side in [-1.0, 1.0]:
		var s: float = side

		# Tramo interior grueso.
		_add_frustum(st, _xf(Vector3(1.85 * s, -0.12, -0.15)),
			Vector2(1.60, 0.30), Vector2(1.60, 0.42), 1.70)

		# Tramo exterior mas fino y retrasado.
		_add_frustum(st, _xf(Vector3(3.05 * s, -0.12, -0.45)),
			Vector2(1.30, 0.20), Vector2(1.30, 0.30), 1.30)

		# Cabezal que sostiene el cañon (anclaje existente: x=+-3.6, z=0.6).
		_add_frustum(st, _xf(Vector3(3.60 * s, -0.18, 0.35)),
			Vector2(0.34, 0.30), Vector2(0.52, 0.46), 1.30)

		# Aleta vertical en la punta del pilon.
		var fin_h: float = rng.randf_range(0.55, 0.75)
		_add_frustum(st, _xf(Vector3(3.60 * s, fin_h * 0.5 - 0.1, -0.55), Vector3(-14.0, 0.0, 0.0)),
			Vector2(0.14, fin_h * 0.8), Vector2(0.18, fin_h), 0.90)


static func _build_dorsal(st: SurfaceTool, rng: RandomNumberGenerator) -> void:
	# Vela dorsal inclinada hacia popa.
	_add_frustum(st, _xf(Vector3(0.0, 0.86, -1.55), Vector3(-20.0, 0.0, 0.0)),
		Vector2(0.16, 0.55), Vector2(0.22, 0.95), 1.35)

	# Carena de union con el espinazo.
	_add_frustum(st, _xf(Vector3(0.0, 0.52, -1.10)),
		Vector2(0.44, 0.34), Vector2(0.62, 0.44), 1.40)

	if rng.randf() > 0.4:
		_add_frustum(st, _xf(Vector3(0.0, 1.32, -1.95), Vector3(-20.0, 0.0, 0.0)),
			Vector2(0.10, 0.10), Vector2(0.14, 0.16), 0.55)


# Placas finas: apenas tienen volumen, pero captan el contraluz
# y multiplican la lectura de escala de la silueta.
static func _build_radiators(st: SurfaceTool, rng: RandomNumberGenerator) -> void:
	for side in [-1.0, 1.0]:
		var tilt: float = rng.randf_range(24.0, 34.0) * side
		_add_frustum(st, _xf(Vector3(1.05 * side, 0.30, -1.20), Vector3(0.0, 0.0, tilt)),
			Vector2(1.15, 0.06), Vector2(1.35, 0.08), 1.10)


# Bloques pequeños distribuidos sobre las caras del espinazo.
# Es lo que engaña al ojo: sin esto el casco se lee como volumenes limpios.
static func _build_greeble(st: SurfaceTool, rng: RandomNumberGenerator) -> void:
	var count := rng.randi_range(26, 38)
	for i in range(count):
		var z: float = rng.randf_range(-2.20, 2.10)

		# Semiancho del espinazo a esa altura: los bloques deben apoyarse encima.
		var t: float = clamp(inverse_lerp(2.20, -2.30, z), 0.0, 1.0)
		var half_w: float = lerp(0.48, 0.78, sin(t * PI)) + 0.15
		var half_h: float = lerp(0.31, 0.50, sin(t * PI)) + 0.10

		var face := rng.randi_range(0, 3)
		var pos: Vector3
		var size: Vector3
		var sx: float = rng.randf_range(0.10, 0.34)
		var sz: float = rng.randf_range(0.12, 0.40)
		var sy: float = rng.randf_range(0.05, 0.16)

		match face:
			0: # dorso
				pos = Vector3(rng.randf_range(-half_w, half_w) * 0.75, half_h, z)
				size = Vector3(sx, sy, sz)
			1: # vientre
				pos = Vector3(rng.randf_range(-half_w, half_w) * 0.75, -half_h, z)
				size = Vector3(sx, sy, sz)
			2: # flanco babor
				pos = Vector3(-half_w, rng.randf_range(-half_h, half_h) * 0.7, z)
				size = Vector3(sy, sx, sz)
			_: # flanco estribor
				pos = Vector3(half_w, rng.randf_range(-half_h, half_h) * 0.7, z)
				size = Vector3(sy, sx, sz)

		_add_frustum(st, _xf(pos),
			Vector2(size.x, size.y), Vector2(size.x * 1.1, size.y * 1.1), size.z)


# La simetria perfecta es lo que mas delata a la geometria generada.
# Estas piezas van solo en un costado, elegido por la semilla.
static func _build_asymmetry(st: SurfaceTool, rng: RandomNumberGenerator) -> void:
	var side: float = 1.0 if rng.randf() > 0.5 else -1.0

	# Mastil de sensores.
	_add_frustum(st, _xf(Vector3(0.72 * side, 0.48, 0.95), Vector3(-30.0, 0.0, 12.0 * side)),
		Vector2(0.07, 0.07), Vector2(0.11, 0.11), 1.05)
	_add_frustum(st, _xf(Vector3(0.86 * side, 0.92, 0.72), Vector3(-30.0, 0.0, 12.0 * side)),
		Vector2(0.26, 0.05), Vector2(0.20, 0.05), 0.20)

	# Contenedor de carga adosado al costado contrario.
	_add_frustum(st, _xf(Vector3(-0.98 * side, -0.30, -0.55)),
		Vector2(0.30, 0.38), Vector2(0.34, 0.42), 1.25)


static func _build_canopy(st: SurfaceTool) -> void:
	# Cristal hundido en el casco, no una ampolla sobrepuesta.
	_add_frustum(st, _xf(Vector3(0.0, 0.38, 1.62), Vector3(-6.0, 0.0, 0.0)),
		Vector2(0.34, 0.16), Vector2(0.62, 0.30), 0.95)


# ------------------------------------------------------------
#  RESTOS: la misma fragata, partida en dos
#
#  Item 14 / bug de "la nave a la deriva es un asteroide": el servidor
#  ya marca `modelo: 'restos'` en los restos de batalla, de recompensa y
#  de una señal de socorro, pero `ShipController.configure_as_asteroid`
#  lo ignoraba y siempre dibujaba un cluster de rocas. Mecanicamente
#  SIGUE siendo un asteroide -se apunta, se le saca carga-, pero ahora
#  se ve lo que dice el texto del evento.
#
#  Reutiliza el mismo vocabulario de piezas que `_build_frigate` -para
#  que un resto se lea como "esto fue una fragata", no como una forma
#  nueva- pero las reparte entre dos grupos rigidos (proa/popa) segun
#  su Z original y les aplica un desplazamiento y un giro propios, como
#  si la explosion hubiera separado el casco en dos mitades a la
#  deriva. La gondola de un lado -elegido por semilla- se pierde
#  entera y se dispersa en escombros sueltos.
# ------------------------------------------------------------

const _CORTE_Z := -0.55
const _GRIETA := 0.65

# Combina la transform LOCAL de una pieza (como la construirian
# _build_spine/_build_nose/etc.) con el giro+desplazamiento rigido del
# grupo -proa o popa- al que le toque por su Z. Sustituye a `_xf` para
# cualquier pieza que sobreviva partida.
static func _xf_resto(pos: Vector3, rot_deg: Vector3, side_pivot: float,
		group_offset: Vector3, group_rot: Basis) -> Transform3D:
	var local_basis := Basis.from_euler(Vector3(
		deg_to_rad(rot_deg.x), deg_to_rad(rot_deg.y), deg_to_rad(rot_deg.z)))
	var pivot := Vector3(0.0, 0.0, side_pivot)
	var rel := pos - pivot
	var new_origin: Vector3 = pivot + group_rot * rel + group_offset
	return Transform3D(group_rot * local_basis, new_origin)


# Una pieza del casco intacto, ya clasificada en proa o popa segun su Z.
static func _resto_pieza(st: SurfaceTool, rng: RandomNumberGenerator,
		pos: Vector3, rot_deg: Vector3, front: Vector2, back: Vector2, length: float,
		rot_proa: Basis, off_proa: Vector3, rot_popa: Basis, off_popa: Vector3,
		front_shift: Vector3 = Vector3.ZERO) -> void:
	var xf: Transform3D
	if pos.z > _CORTE_Z:
		xf = _xf_resto(pos, rot_deg, _CORTE_Z, off_proa, rot_proa)
	else:
		xf = _xf_resto(pos, rot_deg, _CORTE_Z, off_popa, rot_popa)
	_add_frustum(st, xf, front, back, length, front_shift)


static func get_wreck_hull(seed_value: int) -> ArrayMesh:
	var key := "wreck:%d" % seed_value
	if _cache.has(key):
		return _cache[key]

	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value

	# El lado que pierde la gondola se decide UNA vez: la geometria rota y
	# el rescoldo del motor que sobrevive tienen que coincidir en el
	# mismo lado, y cada uno tira de su propio SurfaceTool.
	var lado_perdido: float = 1.0 if rng.randf() > 0.5 else -1.0

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_build_wreck(st, rng, lado_perdido)

	var mesh := ArrayMesh.new()
	st.commit(mesh)

	# Superficie 1: no hay cabina que enseñar -si sobrevivio, quedo del
	# lado que se perdio con la gondola-, asi que aqui va el rescoldo del
	# motor superviviente. Comparte el material de cristal/emisivo que ya
	# usa la cabina en una nave sana, tintado por la fila "restos" de
	# ModelosNave.gd (naranja de brasa), asi que no hace falta un tercer
	# material solo para esto.
	var brasa := SurfaceTool.new()
	brasa.begin(Mesh.PRIMITIVE_TRIANGLES)
	_build_wreck_ember(brasa, -lado_perdido)
	brasa.commit(mesh)

	_cache[key] = mesh
	return mesh


static func _build_wreck(st: SurfaceTool, rng: RandomNumberGenerator, lado_perdido: float) -> void:
	var lado_vivo: float = -lado_perdido

	var rot_proa := Basis.from_euler(Vector3(deg_to_rad(6.0), deg_to_rad(9.0), deg_to_rad(-4.0)))
	var off_proa := Vector3(-0.35, 0.22, _GRIETA * 0.5)
	var rot_popa := Basis.from_euler(Vector3(deg_to_rad(-5.0), deg_to_rad(-11.0), deg_to_rad(6.0)))
	var off_popa := Vector3(0.30, -0.18, -_GRIETA * 0.5)

	var pieza := func(pos: Vector3, rot_deg: Vector3, front: Vector2, back: Vector2, length: float):
		_resto_pieza(st, rng, pos, rot_deg, front, back, length,
			rot_proa, off_proa, rot_popa, off_popa)

	# --- Espinazo, igual que _build_spine ---
	var segments := [
		[1.55, 1.30, Vector2(0.95, 0.62), Vector2(1.35, 0.85)],
		[0.35, 1.10, Vector2(1.35, 0.85), Vector2(1.62, 1.00)],
		[-0.75, 1.10, Vector2(1.62, 1.00), Vector2(1.50, 0.92)],
		[-1.85, 1.10, Vector2(1.50, 0.92), Vector2(1.10, 0.70)],
	]
	for s in segments:
		pieza.call(Vector3(0.0, 0.0, s[0]), Vector3.ZERO, s[2], s[3], s[1])
	pieza.call(Vector3(0.0, -0.62, -0.35), Vector3.ZERO,
		Vector2(0.85, 0.34), Vector2(1.05, 0.46), 2.60)

	# --- Nariz, igual que _build_nose ---
	pieza.call(Vector3(0.0, 0.0, 2.55), Vector3.ZERO,
		Vector2(0.42, 0.30), Vector2(0.95, 0.62), 0.70)
	pieza.call(Vector3(0.0, -0.05, 3.05), Vector3.ZERO,
		Vector2(0.14, 0.12), Vector2(0.40, 0.28), 0.42)

	# --- Dorsal, igual que _build_dorsal ---
	pieza.call(Vector3(0.0, 0.86, -1.55), Vector3(-20.0, 0.0, 0.0),
		Vector2(0.16, 0.55), Vector2(0.22, 0.95), 1.35)
	pieza.call(Vector3(0.0, 0.52, -1.10), Vector3.ZERO,
		Vector2(0.44, 0.34), Vector2(0.62, 0.44), 1.40)

	# --- El lado VIVO conserva gondola, pilon, aleta y radiadores ---
	var x: float = 1.0 * lado_vivo
	pieza.call(Vector3(x, -0.10, -1.75), Vector3(0.0, -2.0 * lado_vivo, 0.0),
		Vector2(0.62, 0.58), Vector2(0.86, 0.80), 1.85)
	pieza.call(Vector3(x, -0.10, -2.78), Vector3.ZERO,
		Vector2(0.94, 0.88), Vector2(0.74, 0.70), 0.36)
	pieza.call(Vector3(x * 0.55, -0.10, -1.60), Vector3.ZERO,
		Vector2(0.90, 0.34), Vector2(0.70, 0.28), 0.55)
	for i in range(2):
		var z: float = -1.30 - float(i) * 0.42
		pieza.call(Vector3(x, 0.34, z), Vector3.ZERO,
			Vector2(0.52, 0.10), Vector2(0.58, 0.12), 0.24)

	pieza.call(Vector3(1.85 * lado_vivo, -0.12, -0.15), Vector3.ZERO,
		Vector2(1.60, 0.30), Vector2(1.60, 0.42), 1.70)
	pieza.call(Vector3(3.05 * lado_vivo, -0.12, -0.45), Vector3.ZERO,
		Vector2(1.30, 0.20), Vector2(1.30, 0.30), 1.30)
	pieza.call(Vector3(3.60 * lado_vivo, -0.18, 0.35), Vector3.ZERO,
		Vector2(0.34, 0.30), Vector2(0.52, 0.46), 1.30)
	pieza.call(Vector3(3.60 * lado_vivo, 0.22, -0.55), Vector3(-14.0, 0.0, 0.0),
		Vector2(0.14, 0.55), Vector2(0.18, 0.65), 0.90)

	# --- Bordes quemados de la fractura, a ambos lados de la grieta ---
	var za := _CORTE_Z + _GRIETA * 0.5 + 0.05
	var zb := _CORTE_Z - _GRIETA * 0.5 - 0.05
	for i in range(4):
		var ang := float(i) * 90.0 + rng.randf_range(-15.0, 15.0)
		var w := rng.randf_range(0.5, 1.0)
		var h := rng.randf_range(0.4, 0.75)
		_add_frustum(st, _xf(Vector3(rng.randf_range(-0.15, 0.15), rng.randf_range(-0.05, 0.25), za),
				Vector3(rng.randf_range(-8.0, 8.0), rng.randf_range(-8.0, 8.0), ang)),
			Vector2(w, h), Vector2(w * 1.05, h * 1.05), 0.06)
		_add_frustum(st, _xf(Vector3(rng.randf_range(-0.15, 0.15), rng.randf_range(-0.1, 0.15), zb),
				Vector3(rng.randf_range(-8.0, 8.0), rng.randf_range(-8.0, 8.0), ang)),
			Vector2(w * 1.1, h * 1.1), Vector2(w * 1.15, h * 1.15), 0.06)

	# --- Costillas del armazon expuestas, cruzando el hueco ---
	for i in range(5):
		var rx := rng.randf_range(-0.5, 0.5)
		var ry := rng.randf_range(-0.3, 0.35)
		_add_frustum(st, _xf(Vector3(rx, ry, _CORTE_Z), Vector3(90.0, 0.0, rng.randf_range(-10.0, 10.0))),
			Vector2(0.03, 0.03), Vector2(0.03, 0.03), _GRIETA + 0.35)

	# --- Munon quemado donde se arranco la gondola perdida, con espigas ---
	var xm: float = 0.62 * lado_perdido
	_add_frustum(st, _xf(Vector3(xm, -0.05, _CORTE_Z + 0.05), Vector3(4.0, -8.0 * lado_perdido, 10.0)),
		Vector2(0.55, 0.5), Vector2(0.62, 0.56), 0.14)
	for i in range(3):
		_add_frustum(st,
			_xf(Vector3(xm + rng.randf_range(-0.1, 0.2), -0.05 + rng.randf_range(-0.1, 0.1), _CORTE_Z + 0.05),
				Vector3(rng.randf_range(60.0, 120.0), rng.randf_range(-40.0, 40.0), rng.randf_range(0.0, 360.0))),
			Vector2(0.02, 0.02), Vector2(0.015, 0.015), rng.randf_range(0.15, 0.32))

	# --- La gondola, el pilon y la aleta perdidos, ahora escombro suelto ---
	var offsets := [
		Vector3(1.6, -1.3, 0.6), Vector3(1.9, -0.6, 0.3), Vector3(2.1, -1.8, -0.2),
		Vector3(1.4, -2.2, 0.5), Vector3(1.7, -0.9, -0.5), Vector3(2.3, -1.1, 0.7),
		Vector3(1.5, -1.6, -0.4), Vector3(2.0, -2.0, 0.2), Vector3(1.8, -1.4, 0.9),
		Vector3(1.3, -0.7, -0.3),
	]
	var restos_sueltos := [
		[Vector2(0.62, 0.58), Vector2(0.86, 0.80), 1.85],
		[Vector2(0.94, 0.88), Vector2(0.74, 0.70), 0.36],
		[Vector2(0.90, 0.34), Vector2(0.70, 0.28), 0.55],
		[Vector2(1.60, 0.30), Vector2(1.60, 0.42), 1.70],
		[Vector2(1.30, 0.20), Vector2(1.30, 0.30), 1.30],
		[Vector2(0.34, 0.30), Vector2(0.52, 0.46), 1.30],
		[Vector2(0.14, 0.55), Vector2(0.18, 0.65), 0.90],
	]
	for i in range(restos_sueltos.size()):
		var base: Vector3 = offsets[i % offsets.size()]
		# Los offsets estan pensados para el lado +X; en el lado -X se
		# reflejan, asi que la nube de escombros siempre cae hacia donde
		# de verdad se arranco la gondola.
		var off := Vector3(base.x * lado_perdido, base.y, base.z)
		var rot := Vector3(rng.randf_range(0.0, 360.0), rng.randf_range(0.0, 360.0), rng.randf_range(0.0, 360.0))
		_add_frustum(st, _xf(off, rot), restos_sueltos[i][0], restos_sueltos[i][1], restos_sueltos[i][2])

	# --- Chatarra menuda dispersa alrededor ---
	var n_chatarra := rng.randi_range(8, 12)
	for i in range(n_chatarra):
		var ang2 := rng.randf_range(0.0, TAU)
		var dist := rng.randf_range(1.2, 2.8)
		var pos := Vector3(lado_perdido * (0.6 + cos(ang2) * dist * 0.6), sin(ang2) * dist * 0.5, rng.randf_range(-1.1, 1.3))
		var s := rng.randf_range(0.05, 0.15)
		_add_frustum(st,
			_xf(pos, Vector3(rng.randf_range(0.0, 360.0), rng.randf_range(0.0, 360.0), rng.randf_range(0.0, 360.0))),
			Vector2(s, s * rng.randf_range(0.5, 1.3)), Vector2(s * 1.1, s * 1.1 * rng.randf_range(0.5, 1.3)), s * 2.0)


# El anillo de tobera del motor superviviente, como unica pieza de la
# superficie 1 -brilla con el material de "cristal" de la nave, que la
# fila "restos" ya tinta de color brasa.
static func _build_wreck_ember(st: SurfaceTool, lado_vivo: float) -> void:
	var rot_popa := Basis.from_euler(Vector3(deg_to_rad(-5.0), deg_to_rad(-11.0), deg_to_rad(6.0)))
	var off_popa := Vector3(0.30, -0.18, -_GRIETA * 0.5)
	var xf := _xf_resto(Vector3(1.0 * lado_vivo, -0.10, -2.90), Vector3.ZERO,
		_CORTE_Z, off_popa, rot_popa)
	_add_frustum(st, xf, Vector2(0.76, 0.70), Vector2(0.60, 0.56), 0.05)
