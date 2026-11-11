extends Node3D

# ============================================================
#  AMBIENTE DE LA GALERIA COMERCIAL DEL SUBTE
#
#  Lo que la hace un mercado vivo, al estilo de los de Star Wars Galaxies y The Old Republic: estandartes
#  colgando de las vigas, anuncios holograficos en las columnas, un planeta holografico girando sobre la
#  fuente, palmeras y plantas, un deslizador aparcado, pilas de cajas, farolas, los puestos del mercado con
#  su genero sobre el mostrador y algo de gente parada charlando.
#
#  Casi todo reutiliza piezas del catalogo de decoracion (res://assets/decoracion); lo demas es geometria
#  sencilla hecha aqui. Hijo del nodo "Galeria" del metro: unidades de modelo, como GaleriaTiendas.gd.
# ============================================================

const AVATAR := preload("res://scripts/AvatarPersonaje.gd")
const DECO := "res://assets/decoracion/%s.glb"

# Los puestos del mercado (los mismos de tools/blender_metro_esc.py): x, z. El cliente se acerca por -z.
const PUESTOS := [Vector2(-12.0, 14.5), Vector2(12.0, 14.5), Vector2(-14.0, 31.5), Vector2(14.0, 31.5),
	Vector2(-6.0, 19.0), Vector2(6.0, 19.0)]
const GENERO := [
	["nv_cesta_frutas", "nv_caja_especias", "jarra", "nv_jarra_metal"],
	["holoproyector_mini", "nv_terminal_portatil", "nv_caja_fusibles", "nv_holoproyector"],
	["cactus_pequeno", "maceta_pequena", "nv_flores_maceta", "nv_planta_bulbo"],
	["farolillo", "nv_lampara_lava", "lampara_mesa", "caja_joyas"],
	["nv_caja_suministros", "nv_caja_municion", "nv_caja_herramientas", "nv_caja_carga_pequena"],
	["jarron", "nv_holofoto", "nv_cesta_mascota", "nv_caja_recuerdos"],
]
const DETRAS := ["barril", "nv_barril_cerveza", "nv_caja_sellada", "nv_contenedor_estanco", "nv_barril_combustible", "nv_caja_alargada"]

# Lo suelto por la galeria: id, posicion, giro, lado maximo, alto maximo (0 = sin tope).
const SUELTO := [
	# (en la esquina de -x del fondo esta el ascensor de la cantina: CiudadMetro.CANT_ALTO)
	["palmera", Vector3(24.6, 0.0, 35.8), 1.2, 2.4, 6.0],
	["planta", Vector3(-16.0, 0.0, 36.3), 0.0, 1.1, 3.0],
	["planta", Vector3(-8.0, 0.0, 36.3), 0.0, 1.1, 3.0],
	["nv_arbolito_cristal", Vector3(0.0, 0.0, 36.3), 0.0, 1.1, 3.0],
	["planta", Vector3(8.0, 0.0, 36.3), 0.0, 1.1, 3.0],
	["planta", Vector3(16.0, 0.0, 36.3), 0.0, 1.1, 3.0],
	["nv_planta_carnivora", Vector3(-25.2, 0.0, 19.0), 0.0, 1.1, 3.0],
	["planta", Vector3(-25.2, 0.0, 27.0), 0.0, 1.1, 3.0],
	["planta", Vector3(25.2, 0.0, 19.0), 0.0, 1.1, 3.0],
	["nv_planta_carnivora", Vector3(25.2, 0.0, 27.0), 0.0, 1.1, 3.0],
	["farola", Vector3(-7.5, 0.0, 12.0), 0.0, 0.0, 0.0],
	["farola", Vector3(7.5, 0.0, 12.0), 0.0, 0.0, 0.0],
	["farola", Vector3(-7.5, 0.0, 34.0), 0.0, 0.0, 0.0],
	["farola", Vector3(7.5, 0.0, 34.0), 0.0, 0.0, 0.0],
	["moto_flotante", Vector3(-21.8, 0.0, 11.4), PI * 0.5, 3.0, 0.0],
	["nv_pale_cajas", Vector3(21.2, 0.0, 11.0), 0.2, 1.6, 0.0],
	["nv_cajas_apiladas", Vector3(23.4, 0.0, 11.2), -0.3, 1.6, 0.0],
	["nv_contenedor_criogenico", Vector3(24.6, 0.0, 12.6), 0.0, 1.2, 0.0],
	["barril", Vector3(-24.8, 0.0, 12.9), 0.0, 0.8, 0.0],
	["nv_barril_combustible", Vector3(-24.0, 0.0, 13.3), 0.0, 0.8, 0.0],
	["estatua_heroe", Vector3(0.0, 0.0, 33.6), 0.0, 1.6, 3.2],
	["terminal_datos", Vector3(-3.4, 0.0, 34.2), 0.0, 1.0, 0.0],
	["nv_cartel_recompensa", Vector3(3.4, 0.0, 34.4), 0.0, 1.2, 0.0],
]

# Anuncios de las columnas.
const ANUNCIOS := [
	["SABACC\ncada noche", Color(1.0, 0.35, 0.3)],
	["SPEEDERS\nZORBA", Color(0.3, 0.85, 1.0)],
	["HOLONOTICIAS\n24 h", Color(0.4, 1.0, 0.55)],
	["ESPECIAS\nDEL BORDE", Color(1.0, 0.75, 0.25)],
	["REPUESTOS\ncompra · venta", Color(0.85, 0.5, 1.0)],
	["CANTINA\nnivel -3", Color(1.0, 0.45, 0.75)],
	["VIAJES\nA LA ÓRBITA", Color(0.35, 0.7, 1.0)],
	["MÉDICO\n24 h", Color(0.5, 1.0, 0.9)],
]
const ESTANDARTES := [
	[Color(0.55, 0.08, 0.07), Color(0.95, 0.75, 0.3), "✦"],
	[Color(0.08, 0.14, 0.4), Color(0.8, 0.85, 0.95), "◈"],
	[Color(0.1, 0.32, 0.18), Color(0.85, 0.8, 0.45), "❖"],
	[Color(0.35, 0.1, 0.4), Color(0.9, 0.7, 0.95), "✧"],
]
# Gente parada: posicion, hacia donde mira, atuendo.
const GENTE := [
	[Vector3(-9.2, 0.0, 25.4), Vector3(1.0, 0.0, 0.7), "Contrabandista"],
	[Vector3(-8.2, 0.0, 26.1), Vector3(-1.0, 0.0, -0.7), "Femenino_Bailarina_Cantina"],
	[Vector3(12.3, 0.0, 12.9), Vector3(0.0, 0.0, 1.0), "Nomada_Desierto"],
	[Vector3(18.0, 0.0, 22.5), Vector3(1.0, 0.0, 0.0), "Femenino_Colono"],
	[Vector3(-3.0, 0.0, 30.5), Vector3(0.3, 0.0, -1.0), "Jugador_Sabacc"],
]

var _metro: Node3D
var _holo: Node3D
var _anuncios: Array = []             # materiales, para el parpadeo
var _solidos: Array = []              # lo que tiene colision
var _t := 0.0


func prepara(metro: Node3D) -> void:
	_metro = metro
	_puestos()
	for s in SUELTO:
		var n := _pon(str(s[0]), s[1], float(s[2]), float(s[3]), float(s[4]))
		if n != null:
			_solidos.append(n)
	_holograma()
	_estandartes()
	_columnas()
	_suelo()
	_gente()


# ------------------------------------------------------------
#  Piezas del catalogo
# ------------------------------------------------------------

# Pone una pieza con la base en pos.y, a lo sumo `lado` de ancho y `alto` de alto (0 = sin tope).
func _pon(id: String, pos: Vector3, giro: float, lado: float = 0.0, alto: float = 0.0) -> Node3D:
	var ruta := DECO % id
	if not ResourceLoader.exists(ruta):
		push_warning("GaleriaAmbiente: falta " + ruta)
		return null
	var escena := load(ruta) as PackedScene
	if escena == null:
		return null
	var n := escena.instantiate() as Node3D
	n.name = "Ambiente_" + id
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
	return n


# La caja del modelo ya girado, sin escala ni posicion (no hace falta que este en el arbol).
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


func _puestos() -> void:
	var azar := RandomNumberGenerator.new()
	azar.seed = 1234
	for i in PUESTOS.size():
		var p: Vector2 = PUESTOS[i]
		var genero: Array = GENERO[i]
		for k in genero.size():
			_pon(str(genero[k]), Vector3(p.x - 1.2 + k * 0.8, 1.25, p.y - 0.15), azar.randf_range(-0.3, 0.3), 0.62, 0.7)
		var b := _pon(DETRAS[i], Vector3(p.x - 1.35, 0.0, p.y + 1.15), 0.0, 0.75, 1.1)
		if b != null:
			_solidos.append(b)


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


func _malla(padre: Node3D, malla: Mesh, pos: Vector3, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = malla
	mi.material_override = mat
	mi.position = pos
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	padre.add_child(mi)
	return mi


func _caja(padre: Node3D, tam: Vector3, pos: Vector3, mat: Material) -> MeshInstance3D:
	var b := BoxMesh.new()
	b.size = tam
	return _malla(padre, b, pos, mat)


func _texto(padre: Node3D, texto: String, pos: Vector3, giro: float, fuente: int, pixel: float, color: Color) -> Label3D:
	var l: Label3D = _metro._rotulo(padre, texto, pos, giro, fuente, pixel, color, 6)
	l.shaded = false
	return l


# Un planeta holografico girando sobre la fuente, con su cono de luz desde el surtidor.
func _holograma() -> void:
	_holo = Node3D.new()
	_holo.name = "Holograma"
	_holo.position = Vector3(0.0, 7.2, 23.0)
	add_child(_holo)
	var cian := Color(0.35, 0.85, 1.0)
	var esfera := SphereMesh.new()
	esfera.radius = 1.7
	esfera.height = 3.4
	esfera.radial_segments = 24
	esfera.rings = 12
	_malla(_holo, esfera, Vector3.ZERO, _mat(cian, 1.4, true, 0.18))
	# Paralelos y meridianos, finos y brillantes.
	for k in range(-2, 3):
		var ang := float(k) * 0.5
		var toro := TorusMesh.new()
		toro.inner_radius = 1.7 * cos(ang) - 0.025
		toro.outer_radius = 1.7 * cos(ang) + 0.025
		_malla(_holo, toro, Vector3(0.0, 1.7 * sin(ang), 0.0), _mat(cian, 2.5, true, 0.6))
	for k in 3:
		var toro := TorusMesh.new()
		toro.inner_radius = 1.68
		toro.outer_radius = 1.73
		var mer := _malla(_holo, toro, Vector3.ZERO, _mat(cian, 2.5, true, 0.5))
		mer.rotation = Vector3(PI * 0.5, 0.0, 0.0)
		mer.rotate_y(k * PI / 3.0)
	# Un anillo planetario y una luna.
	var anillo := TorusMesh.new()
	anillo.inner_radius = 2.3
	anillo.outer_radius = 2.9
	var mi := _malla(_holo, anillo, Vector3.ZERO, _mat(Color(1.0, 0.75, 0.4), 1.6, true, 0.3))
	mi.scale = Vector3(1.0, 0.04, 1.0)
	mi.rotation.z = 0.35
	var luna := SphereMesh.new()
	luna.radius = 0.3
	luna.height = 0.6
	_malla(_holo, luna, Vector3(3.4, 0.4, 0.0), _mat(Color(0.8, 0.95, 1.0), 2.0, true, 0.5))
	# Cono de luz desde el surtidor de la fuente.
	var cono := CylinderMesh.new()
	cono.top_radius = 1.5
	cono.bottom_radius = 0.12
	cono.height = 2.4
	_malla(self, cono, Vector3(0.0, 4.6 + 1.2, 23.0), _mat(cian, 0.8, true, 0.07))
	_metro._luz(self, Vector3(0.0, 6.2, 23.0), 10.0, 1.2, cian)


# Estandartes de tela colgando de las vigas del techo, de cara a la entrada.
func _estandartes() -> void:
	var i := 0
	for x in [-18.0, -6.0, 6.0, 18.0]:
		for z in [16.5, 29.5]:
			var e: Array = ESTANDARTES[i % ESTANDARTES.size()]
			var n := Node3D.new()
			n.position = Vector3(x, 0.0, z)
			add_child(n)
			var tela := _mat(e[0])
			var borde := _mat(e[1], 0.3)
			_caja(n, Vector3(1.9, 0.08, 0.08), Vector3(0.0, 10.35, 0.0), _mat(Color(0.3, 0.3, 0.32)))     # barra
			_caja(n, Vector3(1.5, 3.6, 0.03), Vector3(0.0, 8.5, 0.0), tela)
			_caja(n, Vector3(0.1, 3.6, 0.04), Vector3(-0.72, 8.5, 0.0), borde)
			_caja(n, Vector3(0.1, 3.6, 0.04), Vector3(0.72, 8.5, 0.0), borde)
			# La punta en pico, con dos cajas giradas.
			for s in [-1.0, 1.0]:
				var p := _caja(n, Vector3(0.8, 0.5, 0.03), Vector3(s * 0.37, 6.55, 0.0), tela)
				p.rotation.z = s * 0.45
			for cara in [-1.0, 1.0]:
				_texto(n, str(e[2]), Vector3(0.0, 8.9, cara * 0.03), 0.0 if cara > 0.0 else PI, 160, 0.006, e[1])
			i += 1


# Anuncios holograficos en las columnas, mirando al centro de la galeria.
func _columnas() -> void:
	var i := 0
	for x in [-20.0, -10.0, 10.0, 20.0]:
		for z in [14.0, 30.0]:
			var a: Array = ANUNCIOS[i]
			var s := -signf(float(x))               # hacia el centro
			var n := Node3D.new()
			n.position = Vector3(x + s * 0.62, 5.6, z)
			n.rotation.y = s * PI * 0.5             # su +z mira hacia el centro
			add_child(n)
			var c: Color = a[1]
			_caja(n, Vector3(1.6, 2.1, 0.06), Vector3(0.0, 0.0, -0.02), _mat(Color(0.05, 0.05, 0.07)))
			var panel := _mat(c, 0.9, true, 0.35)
			_caja(n, Vector3(1.45, 1.95, 0.01), Vector3(0.0, 0.0, 0.02), panel)
			_anuncios.append(panel)
			for y in [-0.99, 0.99]:
				_caja(n, Vector3(1.6, 0.04, 0.05), Vector3(0.0, y, 0.02), _mat(c, 2.5))
			_texto(n, str(a[0]), Vector3(0.0, 0.0, 0.035), 0.0, 60, 0.0055, c.lightened(0.55))
			i += 1


# Un anillo de luz en el suelo alrededor de la fuente, con guias hacia fuera.
func _suelo() -> void:
	var toro := TorusMesh.new()
	toro.inner_radius = 6.25
	toro.outer_radius = 6.45
	var mi := _malla(self, toro, Vector3(0.0, 0.01, 23.0), _mat(Color(0.3, 0.8, 1.0), 1.8))
	mi.scale = Vector3(1.0, 0.03, 1.0)
	for k in 8:
		var ang := float(k) * TAU / 8.0 + TAU / 16.0
		var d := Vector3(cos(ang), 0.0, sin(ang))
		var tira := _caja(self, Vector3(0.12, 0.02, 2.2), Vector3(0.0, 0.012, 23.0) + d * 7.7, _mat(Color(0.3, 0.8, 1.0), 1.2))
		tira.rotation.y = atan2(d.x, d.z)


func _gente() -> void:
	for g in GENTE:
		var av = AVATAR.new()
		av.name = "Paseante"
		var n := str(g[2])
		if not ResourceLoader.exists("%s/%s_%s.tres" % [AVATAR.CARPETA_CONJUNTOS, AVATAR.cuerpo_de(n), AVATAR.sin_cuerpo(n)]):
			n = "Mercader"
		av.viste(n)
		var dir: Vector3 = g[1]
		av.position = g[0]
		av.rotation.y = atan2(-dir.x, -dir.z)      # su frente es -z
		add_child(av)
		_solidos.append(av)


# ------------------------------------------------------------
#  Colision y animacion
# ------------------------------------------------------------

func colisiones() -> void:
	var gal := get_parent() as Node3D
	for n in _solidos:
		if not is_instance_valid(n):
			continue
		var caja := AABB()
		if n.has_method("viste"):
			caja = AABB((n as Node3D).position - Vector3(0.3, 0.0, 0.3), Vector3(0.6, 1.8, 0.6))
		else:
			var primero := true
			for v in (n as Node3D).find_children("*", "VisualInstance3D", true, false):
				var vi := v as VisualInstance3D
				var a: AABB = ((n as Node3D).transform * _relativa(vi, n)) * vi.get_aabb()
				caja = a if primero else caja.merge(a)
				primero = false
		if caja.size == Vector3.ZERO:
			continue
		var o := gal.position
		_metro._caja(o.x + caja.position.x, o.x + caja.end.x, o.y + maxf(caja.position.y, 0.0), o.y + minf(caja.end.y, 2.2),
			o.z + caja.position.z, o.z + caja.end.z)


func _process(delta: float) -> void:
	_t += delta
	if _holo != null:
		_holo.rotation.y += delta * 0.25
		_holo.position.y = 7.2 + sin(_t * 0.7) * 0.12
	# Un parpadeo suave en los anuncios, cada uno a su ritmo, y de vez en cuando un corte.
	for i in _anuncios.size():
		var m: StandardMaterial3D = _anuncios[i]
		var f := 0.85 + 0.15 * sin(_t * (1.3 + i * 0.37) + i)
		if fmod(_t + i * 1.7, 9.0) < 0.08:
			f = 0.3
		m.emission_energy_multiplier = 0.9 * f
