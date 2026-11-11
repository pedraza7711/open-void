extends Node3D

# ============================================================
#  DECORACION DE LA BAHIA DEL HANGAR
#
#  Lo que la hace un muelle de atraque vivo, al estilo de los de Star Wars Galaxies y The Old
#  Republic: franjas de peligro pintadas alrededor de la plataforma, el numero de bahia en el suelo
#  y en la pared, estandartes sobre la mezzanina, pantallas holograficas de estado, carga apilada,
#  bidones de combustible, un surtidor, lamparas de taller, un deslizador aparcado y un par de
#  mecanicos trabajando.
#
#  Hijo del modelo del hangar (hangar_estacion.glb): coordenadas del MODELO, donde una persona mide
#  1,8, el suelo de la bahia esta en Y0 y la bahia va de -15,5 a 15,5. Lo del suelo esquiva la
#  plataforma, el pozo, el terminal (5,7; 11,6), la puerta sur y el paso al subte (pared este, z 6,7):
#  lo comprueba tests/hangar_decoracion.gd.
# ============================================================

const AVATAR := preload("res://scripts/AvatarPersonaje.gd")
const DECO := "res://assets/decoracion/%s.glb"
const Y0 := 0.9                      # el suelo de la bahia
const MURO := 14.7                   # la cara de dentro de los muros

# Piezas del catalogo por la bahia: id, x, z, giro, lado maximo, alto maximo (0 = sin tope).
const PIEZAS := [
	["nv_cajas_apiladas", -13.6, -9.2, 0.3, 1.8, 0.0],
	["nv_contenedor_estanco", -9.4, -13.8, 0.0, 1.8, 0.0],
	["lampara_taller", 1.9, -13.7, PI, 0.0, 2.8],
	["nv_contenedor_criogenico", 9.8, -13.8, 0.0, 1.4, 0.0],
	["nv_barril_combustible", 13.8, -9.6, 0.0, 0.9, 0.0],
	["nv_barril_combustible", 13.0, -10.4, 0.6, 0.9, 0.0],
	["nv_caja_sellada", 10.6, -12.9, 0.2, 1.1, 0.0],
	["moto_flotante", -12.9, 4.9, 0.0, 3.0, 0.0],
	["nv_caja_herramientas", -13.8, 1.9, PI * 0.5, 0.9, 0.0],
	["lampara_taller", -11.4, 7.4, -PI * 0.5, 0.0, 2.8],
	["nv_pale_cajas", -11.2, 13.3, 0.0, 1.8, 0.0],
	["nv_barril_combustible", -13.7, 11.4, 0.0, 0.9, 0.0],
	["nv_caja_carga_pequena", -13.2, 12.6, 0.4, 0.8, 0.0],
	["nv_caja_suministros", -10.4, -11.9, -0.3, 0.8, 0.0],
	["nv_caja_municion", 12.9, -11.6, 0.0, 0.8, 0.0],
]
# Estandartes en los muros, por encima de la mezzanina: muro, posicion a lo largo.
const ESTANDARTES := [["N", -11.8], ["N", 11.8], ["S", -9.0], ["S", 9.0], ["O", -9.0], ["O", 9.0], ["E", -9.0], ["E", 9.5]]
const COLORES := [
	[Color(0.5, 0.08, 0.07), Color(0.95, 0.75, 0.3), "✦"],
	[Color(0.08, 0.14, 0.4), Color(0.8, 0.85, 0.95), "◈"],
]
# Pantallas de estado en los muros laterales: muro, posicion, texto.
const PANTALLAS := [
	["O", -4.5, "ATRAQUE\nAUTORIZADO"], ["O", 4.5, "COMBUSTIBLE\n87 %"],
	["E", -4.5, "BAHÍA 07\nOPERATIVA"], ["E", 1.5, "CAMPO DE FUERZA\nACTIVO"],
]
# Mecanicos: posicion, hacia donde miran, atuendo.
const GENTE := [
	[Vector3(-6.6, Y0, 10.4), Vector3(-0.5, 0.0, 0.9), "Tecnico"],
	[Vector3(-9.4, Y0, -2.6), Vector3(1.0, 0.0, 0.4), "Femenino_Ingeniero_Droides"],
]

var _hangar: Node3D
var _solidos: Array = []             # [nodo, Rect2 huella en planta] de lo que se puede tropezar
var _rotulos: Array = []             # los textos: se voltean al hornear si la base es zurda
var _pantallas: Array = []           # materiales, para el parpadeo
var _t := 0.0


func prepara(hangar: Node3D) -> void:
	_hangar = hangar
	name = "Decoracion"
	for p in PIEZAS:
		var n := _pon(str(p[0]), Vector3(float(p[1]), Y0, float(p[2])), float(p[3]), float(p[4]), float(p[5]))
		if n != null:
			_solidos.append(n)
	_franjas()
	_suelo_pintado()
	_rotulo_bahia()
	_estandartes()
	_pantallas_estado()
	_surtidor(Vector3(-1.6, Y0, -14.0))
	_gente()
	_luces()


# ------------------------------------------------------------
#  Piezas del catalogo
# ------------------------------------------------------------

func _pon(id: String, pos: Vector3, giro: float, lado: float = 0.0, alto: float = 0.0) -> Node3D:
	var ruta := DECO % id
	if not ResourceLoader.exists(ruta):
		push_warning("HangarDecoracion: falta " + ruta)
		return null
	var escena := load(ruta) as PackedScene
	if escena == null:
		return null
	var n := escena.instantiate() as Node3D
	n.name = "Deco_" + id
	n.rotation.y = giro
	var caja := _caja_local(n)
	var s := 1.0
	if lado > 0.0:
		s = minf(s, lado / maxf(maxf(caja.size.x, caja.size.z), 0.01))
	if alto > 0.0:
		s = minf(s, alto / maxf(caja.size.y, 0.01))
	n.scale = Vector3.ONE * s
	n.position = pos - Vector3(0.0, caja.position.y * s, 0.0)
	add_child(n)
	for g in n.find_children("*", "GeometryInstance3D", true, false):
		(g as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	n.set_meta("huella", Rect2(pos.x + caja.position.x * s, pos.z + caja.position.z * s, caja.size.x * s, caja.size.z * s))
	n.set_meta("alto", caja.size.y * s)
	return n


func _caja_local(n: Node3D) -> AABB:
	var caja := AABB()
	var primero := true
	var giro := Transform3D(Basis(Vector3.UP, n.rotation.y), Vector3.ZERO)
	for v in n.find_children("*", "VisualInstance3D", true, false):
		var vi := v as VisualInstance3D
		var a: AABB = (giro * _relativa(vi, n)) * vi.get_aabb()
		caja = a if primero else caja.merge(a)
		primero = false
	return caja


func _relativa(hijo: Node3D, raiz: Node3D) -> Transform3D:
	var xf := Transform3D.IDENTITY
	var n: Node = hijo
	while n != null and n != raiz:
		if n is Node3D:
			xf = (n as Node3D).transform * xf
		n = n.get_parent()
	return xf


# ------------------------------------------------------------
#  Geometria propia
# ------------------------------------------------------------

func _mat(c: Color, emite: float = 0.0, aditivo: bool = false, alfa: float = 1.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(c.r, c.g, c.b, alfa)
	m.roughness = 0.7
	if emite > 0.0:
		m.emission_enabled = true
		m.emission = c
		m.emission_energy_multiplier = emite
	if aditivo:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m


func _caja(padre: Node3D, tam: Vector3, pos: Vector3, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = tam
	mi.mesh = b
	mi.material_override = mat
	mi.position = pos
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	padre.add_child(mi)
	return mi


func _texto(padre: Node3D, texto: String, pos: Vector3, fuente: int, pixel: float, color: Color) -> Label3D:
	var l := Label3D.new()
	l.text = texto
	l.font_size = fuente
	l.pixel_size = pixel
	l.modulate = color
	l.outline_size = 6
	l.shaded = false
	l.position = pos
	padre.add_child(l)
	_rotulos.append(l)
	return l


# Un nodo pegado a un muro, con su +z mirando hacia dentro de la bahia; `a` es la posicion a lo largo.
func _en_muro(muro: String, a: float, y: float, separacion: float = 0.0) -> Node3D:
	var n := Node3D.new()
	var d := MURO - separacion
	match muro:
		"N":
			n.position = Vector3(a, y, -d)
			n.rotation.y = 0.0
		"S":
			n.position = Vector3(a, y, d)
			n.rotation.y = PI
		"O":
			n.position = Vector3(-d, y, a)
			n.rotation.y = PI * 0.5
		"E":
			n.position = Vector3(d, y, a)
			n.rotation.y = -PI * 0.5
	add_child(n)
	return n


# Franjas amarillas y negras de peligro alrededor del pozo, pintadas en diagonal.
func _franjas() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_normal(Vector3.UP)
	var r0 := 6.85
	var r1 := 7.45
	var ancho := 0.35
	var y := Y0 + 0.012
	var fondo := r1 - r0
	for lado in 4:
		var giro := Basis(Vector3.UP, lado * PI * 0.5)
		var t := -r1
		while t < r1 - fondo:
			var a := Vector3(t, y, -r0)
			var b := Vector3(t + ancho, y, -r0)
			var c := Vector3(t + ancho + fondo, y, -r1)
			var d := Vector3(t + fondo, y, -r1)
			for q: Vector3 in [a, b, c, a, c, d]:
				st.add_vertex(giro * q)
			t += ancho * 2.0
	var mi := MeshInstance3D.new()
	mi.name = "FranjasPeligro"
	mi.mesh = st.commit()
	var m := _mat(Color(0.95, 0.72, 0.08), 0.25)
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	# Y el borde, una linea blanca continua.
	for lado in 4:
		var n := Node3D.new()
		n.rotation.y = lado * PI * 0.5
		add_child(n)
		_caja(n, Vector3(2.0 * r1 + 0.1, 0.01, 0.06), Vector3(0.0, y, -r1 - 0.05), _mat(Color(0.9, 0.9, 0.85), 0.2))


# El numero de bahia pintado en el suelo, y flechas hacia el subte y el terminal.
func _suelo_pintado() -> void:
	var pintura := Color(0.95, 0.75, 0.2)
	var l := _texto(self, "BAHÍA 07", Vector3(-4.2, Y0 + 0.015, 9.6), 220, 0.008, pintura)
	l.rotation.x = -PI * 0.5
	l.outline_size = 0
	l.modulate.a = 0.85
	var s := _texto(self, "SUBTE ▶", Vector3(10.6, Y0 + 0.015, 6.7), 120, 0.01, Color(0.4, 0.85, 1.0))
	s.rotation.x = -PI * 0.5
	s.outline_size = 0
	var t := _texto(self, "TERMINAL ▼", Vector3(5.7, Y0 + 0.015, 8.9), 110, 0.009, Color(0.4, 0.85, 1.0))
	t.rotation.x = -PI * 0.5
	t.outline_size = 0


# El rotulo de la bahia, colgado bajo el frente de la oficina norte de la mezzanina (encima de ella ya
# esta el techo): a la vista desde toda la bahia y por encima de las cabezas.
func _rotulo_bahia() -> void:
	var n := _en_muro("N", 0.0, 3.3, MURO - 10.85)
	_caja(n, Vector3(9.0, 0.8, 0.1), Vector3(0.0, 0.0, 0.0), _mat(Color(0.06, 0.06, 0.08)))
	var naranja := _mat(Color(1.0, 0.55, 0.15), 2.2)
	_caja(n, Vector3(9.0, 0.05, 0.14), Vector3(0.0, 0.4, 0.02), naranja)
	_caja(n, Vector3(9.0, 0.05, 0.14), Vector3(0.0, -0.4, 0.02), naranja)
	_texto(n, "◈  BAHÍA DE ATRAQUE 07  ◈", Vector3(0.0, 0.0, 0.08), 90, 0.006, Color(1.0, 0.8, 0.5))


# Estandartes de tela colgados de los muros por encima de la mezzanina.
func _estandartes() -> void:
	for i in ESTANDARTES.size():
		var e: Array = ESTANDARTES[i]
		var c: Array = COLORES[i % COLORES.size()]
		var n := _en_muro(str(e[0]), float(e[1]), 7.6, 0.08)
		var tela := _mat(c[0])
		var borde := _mat(c[1], 0.3)
		_caja(n, Vector3(2.2, 0.1, 0.1), Vector3(0.0, 2.35, 0.0), _mat(Color(0.3, 0.3, 0.32)))
		_caja(n, Vector3(1.8, 4.4, 0.03), Vector3(0.0, 0.1, 0.0), tela)
		for x in [-0.87, 0.87]:
			_caja(n, Vector3(0.1, 4.4, 0.04), Vector3(x, 0.1, 0.0), borde)
		for sx in [-1.0, 1.0]:
			var p := _caja(n, Vector3(0.95, 0.55, 0.03), Vector3(sx * 0.44, -2.3, 0.0), tela)
			p.rotation.z = sx * 0.45
		_texto(n, str(c[2]), Vector3(0.0, 0.6, 0.03), 200, 0.007, c[1])


# Pantallas holograficas de estado sobre la mezzanina de los muros laterales.
func _pantallas_estado() -> void:
	for p in PANTALLAS:
		var n := _en_muro(str(p[0]), float(p[1]), 6.9, 0.1)
		_caja(n, Vector3(3.2, 1.9, 0.08), Vector3.ZERO, _mat(Color(0.05, 0.05, 0.07)))
		var panel := _mat(Color(0.25, 0.75, 1.0), 0.8, true, 0.3)
		_caja(n, Vector3(3.0, 1.7, 0.01), Vector3(0.0, 0.0, 0.05), panel)
		_pantallas.append(panel)
		for y in [-0.9, 0.9]:
			_caja(n, Vector3(3.2, 0.05, 0.1), Vector3(0.0, y, 0.03), _mat(Color(0.3, 0.8, 1.0), 2.2))
		_texto(n, str(p[2]), Vector3(0.0, 0.0, 0.07), 70, 0.0075, Color(0.75, 0.95, 1.0))


# Un surtidor de combustible: poste con pantalla, manguera enrollada y franja de aviso.
func _surtidor(pos: Vector3) -> void:
	var n := Node3D.new()
	n.name = "Surtidor"
	n.position = pos
	add_child(n)
	var gris := _mat(Color(0.3, 0.32, 0.35))
	_caja(n, Vector3(1.0, 2.0, 0.7), Vector3(0.0, 1.0, 0.0), gris)
	_caja(n, Vector3(1.04, 0.18, 0.74), Vector3(0.0, 1.55, 0.0), _mat(Color(0.95, 0.7, 0.1), 0.3))
	_caja(n, Vector3(0.6, 0.35, 0.02), Vector3(0.0, 1.2, 0.36), _mat(Color(0.3, 1.0, 0.5), 1.8))
	var toro := TorusMesh.new()
	toro.inner_radius = 0.18
	toro.outer_radius = 0.26
	var mi := MeshInstance3D.new()
	mi.mesh = toro
	mi.material_override = _mat(Color(0.08, 0.08, 0.08))
	mi.position = Vector3(0.62, 1.0, 0.0)
	mi.rotation.z = PI * 0.5
	n.add_child(mi)
	var r := _texto(n, "COMBUSTIBLE", Vector3(0.0, 1.8, 0.36), 40, 0.006, Color(0.1, 0.1, 0.1))
	r.outline_size = 0
	n.set_meta("huella", Rect2(pos.x - 0.5, pos.z - 0.35, 1.3, 0.7))
	n.set_meta("alto", 2.0)
	_solidos.append(n)


func _gente() -> void:
	for g in GENTE:
		var av = AVATAR.new()
		av.name = "Mecanico"
		var n := str(g[2])
		if not ResourceLoader.exists("%s/%s_%s.tres" % [AVATAR.CARPETA_CONJUNTOS, AVATAR.cuerpo_de(n), AVATAR.sin_cuerpo(n)]):
			n = "Tecnico"
		av.viste(n)
		var dir: Vector3 = g[1]
		av.position = g[0]
		av.rotation.y = atan2(-dir.x, -dir.z)     # su frente es -z
		add_child(av)
		var p: Vector3 = g[0]
		av.set_meta("huella", Rect2(p.x - 0.3, p.z - 0.3, 0.6, 0.6))
		av.set_meta("alto", 1.8)
		_solidos.append(av)


# Relleno bajo la mezzanina, en el centro de cada muro, y un toque calido junto a la carga.
func _luces() -> void:
	for p: Vector3 in [Vector3(-11.0, 3.6, 0.0), Vector3(11.0, 3.6, 0.0), Vector3(0.0, 3.6, -11.0), Vector3(0.0, 3.6, 11.0)]:
		_hangar._omni(p, 12.0, 2.6, Color(1.0, 0.93, 0.82))
	_hangar._omni(Vector3(-10.4, 3.0, -10.2), 6.0, 1.4, Color(1.0, 0.7, 0.4))
	_hangar._omni(Vector3(10.6, 3.0, -10.4), 6.0, 1.4, Color(1.0, 0.7, 0.4))


# ------------------------------------------------------------
#  Horneado (lo llama el hangar cuando ya sabe su transformada)
# ------------------------------------------------------------

func hornea() -> void:
	var espejo := _hangar.global_transform.basis.determinant() < 0.0
	for l in _rotulos:
		if is_instance_valid(l):
			(l as Label3D).scale.x = -1.0 if espejo else 1.0
	for n in _solidos:
		if not is_instance_valid(n) or not (n as Node).has_meta("huella"):
			continue
		var r: Rect2 = n.get_meta("huella")
		var alto: float = n.get_meta("alto")
		_hangar._caja_fisica(r.position.x, r.end.x, Y0, Y0 + minf(alto, 2.2), r.position.y, r.end.y, _hangar._fisica)


# Para el banco: la huella en planta de todo lo que hay en el suelo.
func huellas() -> Array:
	var r: Array = []
	for n in _solidos:
		if is_instance_valid(n) and (n as Node).has_meta("huella"):
			r.append([n.get_meta("huella"), str(n.name)])
	return r


func _process(delta: float) -> void:
	_t += delta
	for i in _pantallas.size():
		var m: StandardMaterial3D = _pantallas[i]
		var f := 0.85 + 0.15 * sin(_t * (1.1 + i * 0.4) + i)
		if fmod(_t + i * 2.3, 11.0) < 0.07:
			f = 0.25
		m.emission_energy_multiplier = 0.8 * f
