extends RefCounted
class_name StationBuilder

# ============================================================
#  ESTACIONES ESPACIALES
#
#  Hasta ahora las estaciones NO tenian configuracion propia: en
#  ShipController no habia rama para el tipo "station", asi que se
#  quedaban con la malla por defecto de Ship.tscn. Es decir, una
#  estacion comercial de mil toneladas se dibujaba como un caza.
#
#  ESTRUCTURA
#
#  Se arma por piezas, como el casco de las naves, para que tres
#  estaciones del mismo tipo no salgan identicas:
#
#    espinazo   - el eje central del que cuelga todo
#    anillo     - habitacion rotatoria, la silueta que la identifica
#    brazos     - muelles de atraque, con su bahia iluminada
#    paneles    - solares y radiadores
#    antenas    - mastiles y balizas
#
#  ESCALA
#
#  Una nave mide 7,7 unidades de largo. Una estacion ronda las 180:
#  veinticuatro veces la nave. Ese contraste es justo lo que hace que
#  se lea como una estructura enorme y no como un objeto mas.
#
#  PUNTOS DE ATRAQUE
#
#  Los muelles se devuelven aparte, con su posicion y su orientacion
#  en el espacio de la estacion. Todavia no los usa nadie, pero es lo
#  que hara falta el dia que haya comercio o misiones: sin ellos habria
#  que deducir a ojo donde se acopla una nave.
# ============================================================

const RADIO_ANILLO := 62.0
const GROSOR_ANILLO := 11.0
const LARGO_ESPINAZO := 150.0

const COLOR_CASCO := Color(0.085, 0.088, 0.095, 0.0)
const COLOR_PLACA := Color(0.055, 0.058, 0.064, 0.0)
const COLOR_PANEL := Color(0.030, 0.042, 0.075, 0.0)
const COLOR_VENTANA := Color(0.95, 0.88, 0.62, 1.0)
const COLOR_BALIZA_ROJA := Color(1.0, 0.16, 0.12, 1.0)
const COLOR_BAHIA := Color(0.35, 0.85, 1.0, 1.0)

# Malla y muelles cacheados por (tipo, semilla): varias estaciones del
# mismo modelo comparten geometria en vez de duplicarla.
static var _cache: Dictionary = {}


static func get_station(tipo: String, semilla: int) -> Dictionary:
	var clave := "%s_%d" % [tipo, semilla]
	if _cache.has(clave):
		return _cache[clave]

	var rng := RandomNumberGenerator.new()
	rng.seed = hash(clave)

	var casco := SurfaceTool.new()
	casco.begin(Mesh.PRIMITIVE_TRIANGLES)
	var luz := SurfaceTool.new()
	luz.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Sombreado PLANO. generate_normals promedia las normales de los
	# vertices que coinciden en posicion, asi que sin esto las cajas
	# contiguas del anillo se funden en bultos redondeados y la estacion
	# pierde toda su lectura de estructura metalica.
	casco.set_smooth_group(-1)
	luz.set_smooth_group(-1)

	var muelles: Array = []

	_espinazo(casco, luz, tipo, rng)
	_anillo(casco, luz, tipo, rng)
	_brazos(casco, luz, muelles, tipo, rng)
	_paneles(casco, luz, tipo, rng)
	_antenas(casco, luz, rng)

	var mesh := ArrayMesh.new()
	casco.generate_normals()
	casco.commit(mesh)
	luz.generate_normals()
	luz.commit(mesh)

	var resultado := {"mesh": mesh, "docks": muelles}
	_cache[clave] = resultado
	return resultado


# ------------------------------------------------------------
#  Piezas
# ------------------------------------------------------------

static func _espinazo(st: SurfaceTool, luz: SurfaceTool, tipo: String,
		rng: RandomNumberGenerator) -> void:
	st.set_color(COLOR_CASCO)
	# Tramos de seccion distinta: un unico cilindro se lee como un tubo.
	var z := -LARGO_ESPINAZO * 0.5
	var tramos := 5
	for i in range(tramos):
		var largo := LARGO_ESPINAZO / float(tramos)
		var ancho: float = 15.0 + rng.randf_range(-3.0, 7.0)
		if i == tramos - 1:
			ancho *= 0.7
		_prisma(st, Vector3(0.0, 0.0, z + largo * 0.5),
			Vector3(ancho, ancho * 0.85, largo), 8)
		z += largo

	# Bloque de mando en un extremo, con su franja de ventanas.
	var mando := Vector3(0.0, 0.0, LARGO_ESPINAZO * 0.5 + 9.0)
	st.set_color(COLOR_PLACA)
	_prisma(st, mando, Vector3(26.0, 20.0, 20.0), 6)
	luz.set_color(COLOR_VENTANA)
	for i in range(3):
		_caja(luz, mando + Vector3(0.0, 6.0 - float(i) * 5.5, 10.2),
			Vector3(20.0, 2.0, 0.6))

	# Deposito abultado en el otro, mas gordo en una refineria.
	var gordo := 1.5 if tipo == "refineria" else 1.0
	st.set_color(COLOR_CASCO)
	_prisma(st, Vector3(0.0, 0.0, -LARGO_ESPINAZO * 0.5 - 12.0),
		Vector3(30.0 * gordo, 30.0 * gordo, 26.0), 10)


static func _anillo(st: SurfaceTool, luz: SurfaceTool, tipo: String,
		rng: RandomNumberGenerator) -> void:
	# El anillo de habitacion es lo que da silueta a la estacion.
	var lados := 26
	st.set_color(COLOR_CASCO)
	for k in range(lados):
		var a := TAU * float(k) / float(lados)
		var a2 := TAU * float(k + 1) / float(lados)
		var p1 := Vector3(cos(a) * RADIO_ANILLO, sin(a) * RADIO_ANILLO, 0.0)
		var p2 := Vector3(cos(a2) * RADIO_ANILLO, sin(a2) * RADIO_ANILLO, 0.0)
		var centro := (p1 + p2) * 0.5
		var largo := p1.distance_to(p2) * 1.05
		var giro := atan2(centro.y, centro.x)
		_caja_giro(st, centro, Vector3(GROSOR_ANILLO, GROSOR_ANILLO, largo),
			Vector3(0.0, 0.0, giro), Vector3(0.0, 0.0, 1.0))

		# Ventanas hacia fuera: es donde vive la gente.
		if k % 2 == 0:
			luz.set_color(COLOR_VENTANA)
			var fuera: Vector3 = centro.normalized() * (GROSOR_ANILLO * 0.52)
			_caja_giro(luz, centro + fuera,
				Vector3(0.6, GROSOR_ANILLO * 0.45, largo * 0.62),
				Vector3(0.0, 0.0, giro), Vector3(0.0, 0.0, 1.0))

	# Radios que unen el anillo al espinazo.
	st.set_color(COLOR_PLACA)
	var radios := 4 if tipo != "pirata" else 3
	for k in range(radios):
		var a := TAU * float(k) / float(radios) + rng.randf() * 0.2
		var dir := Vector3(cos(a), sin(a), 0.0)
		_caja_giro(st, dir * (RADIO_ANILLO * 0.5),
			Vector3(5.0, 5.0, RADIO_ANILLO),
			Vector3(0.0, 0.0, a + PI * 0.5), Vector3(0.0, 0.0, 1.0))


static func _brazos(st: SurfaceTool, luz: SurfaceTool, muelles: Array,
		tipo: String, rng: RandomNumberGenerator) -> void:
	var cuantos := 4
	if tipo == "comercial":
		cuantos = 6
	elif tipo == "pirata":
		cuantos = 3

	for k in range(cuantos):
		var a := TAU * float(k) / float(cuantos) + 0.3
		var dir := Vector3(cos(a), sin(a), 0.0)
		var z := -34.0 + float(k % 2) * 68.0

		# Brazo desde el espinazo hacia fuera.
		var largo := 46.0 + rng.randf_range(-6.0, 10.0)
		var base := dir * 12.0 + Vector3(0.0, 0.0, z)
		st.set_color(COLOR_PLACA)
		_caja_giro(st, base + dir * (largo * 0.5),
			Vector3(7.0, 7.0, largo), Vector3(0.0, 0.0, a + PI * 0.5),
			Vector3(0.0, 0.0, 1.0))

		# Muelle en la punta: un cajon con la bahia iluminada por dentro.
		var punta: Vector3 = base + dir * largo
		st.set_color(COLOR_CASCO)
		_caja_giro(st, punta, Vector3(22.0, 16.0, 26.0),
			Vector3(0.0, 0.0, a + PI * 0.5), Vector3(0.0, 0.0, 1.0))
		# Boca de la bahia, mirando hacia fuera.
		luz.set_color(COLOR_BAHIA)
		_caja_giro(luz, punta + dir * 11.2,
			Vector3(0.6, 10.0, 16.0), Vector3(0.0, 0.0, a + PI * 0.5),
			Vector3(0.0, 0.0, 1.0))
		# Balizas de aproximacion.
		luz.set_color(COLOR_BALIZA_ROJA)
		for s in [-1.0, 1.0]:
			_caja(luz, punta + dir * 11.0 + Vector3(0.0, 0.0, s * 13.5),
				Vector3(3.0, 3.0, 3.0))

		# El punto de atraque queda POR DELANTE de la boca, que es donde
		# una nave se detendria; y mirando hacia fuera.
		muelles.append({
			"pos": punta + dir * 26.0,
			"dir": dir,
			"nombre": "muelle_%d" % k,
		})


static func _paneles(st: SurfaceTool, luz: SurfaceTool, tipo: String,
		rng: RandomNumberGenerator) -> void:
	st.set_color(COLOR_PANEL)
	var pares := 3 if tipo != "pirata" else 2
	for k in range(pares):
		var z := -50.0 + float(k) * 44.0
		for s in [-1.0, 1.0]:
			var brazo := Vector3(0.0, s * 24.0, z)
			st.set_color(COLOR_PLACA)
			_caja(st, Vector3(0.0, s * 14.0, z), Vector3(3.0, 20.0, 3.0))
			st.set_color(COLOR_PANEL)
			_caja(st, brazo + Vector3(0.0, s * 20.0, 0.0),
				Vector3(1.2, 38.0, 26.0))


static func _antenas(st: SurfaceTool, luz: SurfaceTool,
		rng: RandomNumberGenerator) -> void:
	st.set_color(COLOR_PLACA)
	for s in [-1.0, 1.0]:
		var alto := 34.0 + rng.randf_range(0.0, 14.0)
		var p := Vector3(s * 9.0, 0.0, LARGO_ESPINAZO * 0.5 - 20.0)
		_caja(st, p + Vector3(0.0, alto * 0.5, 0.0), Vector3(2.0, alto, 2.0))
		luz.set_color(COLOR_BALIZA_ROJA)
		_caja(luz, p + Vector3(0.0, alto, 0.0), Vector3(3.4, 3.4, 3.4))


# ------------------------------------------------------------
#  Utilidades de malla
# ------------------------------------------------------------

# Godot toma como cara frontal la de bobinado HORARIO vista desde fuera.
static func _quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
	st.add_vertex(a); st.add_vertex(c); st.add_vertex(b)
	st.add_vertex(a); st.add_vertex(d); st.add_vertex(c)


static func _caja(st: SurfaceTool, centro: Vector3, medidas: Vector3) -> void:
	_caja_giro(st, centro, medidas, Vector3.ZERO, Vector3.ZERO)


static func _caja_giro(st: SurfaceTool, centro: Vector3, medidas: Vector3,
		giro: Vector3, eje: Vector3) -> void:
	var b := Basis.IDENTITY
	if eje.length_squared() > 0.0001:
		b = Basis(eje.normalized(), giro.z)
	else:
		b = Basis.from_euler(giro)
	var h := medidas * 0.5

	var v := [
		Vector3(-h.x, -h.y, -h.z), Vector3(h.x, -h.y, -h.z),
		Vector3(h.x, h.y, -h.z), Vector3(-h.x, h.y, -h.z),
		Vector3(-h.x, -h.y, h.z), Vector3(h.x, -h.y, h.z),
		Vector3(h.x, h.y, h.z), Vector3(-h.x, h.y, h.z),
	]
	var p: Array = []
	for q in v:
		p.append(centro + b * (q as Vector3))

	_quad(st, p[4], p[5], p[6], p[7])   # +Z
	_quad(st, p[1], p[0], p[3], p[2])   # -Z
	_quad(st, p[5], p[1], p[2], p[6])   # +X
	_quad(st, p[0], p[4], p[7], p[3])   # -X
	_quad(st, p[3], p[7], p[6], p[2])   # +Y
	_quad(st, p[0], p[1], p[5], p[4])   # -Y


# Prisma de N lados a lo largo de Z. Da secciones octogonales, que se
# leen como casco industrial y no como una caja.
static func _prisma(st: SurfaceTool, centro: Vector3, medidas: Vector3,
		lados: int) -> void:
	var hz := medidas.z * 0.5
	for k in range(lados):
		var a := TAU * float(k) / float(lados)
		var a2 := TAU * float(k + 1) / float(lados)
		var r1 := Vector3(cos(a) * medidas.x * 0.5, sin(a) * medidas.y * 0.5, 0.0)
		var r2 := Vector3(cos(a2) * medidas.x * 0.5, sin(a2) * medidas.y * 0.5, 0.0)
		_quad(st,
			centro + r1 + Vector3(0, 0, -hz),
			centro + r2 + Vector3(0, 0, -hz),
			centro + r2 + Vector3(0, 0, hz),
			centro + r1 + Vector3(0, 0, hz))
	# Tapas.
	for s in [-1.0, 1.0]:
		var c := centro + Vector3(0, 0, hz * s)
		for k in range(lados):
			var a := TAU * float(k) / float(lados)
			var a2 := TAU * float(k + 1) / float(lados)
			var r1 := Vector3(cos(a) * medidas.x * 0.5, sin(a) * medidas.y * 0.5, 0.0)
			var r2 := Vector3(cos(a2) * medidas.x * 0.5, sin(a2) * medidas.y * 0.5, 0.0)
			if s > 0.0:
				st.add_vertex(c); st.add_vertex(c + r1); st.add_vertex(c + r2)
			else:
				st.add_vertex(c); st.add_vertex(c + r2); st.add_vertex(c + r1)


static func materials() -> Array:
	var casco := StandardMaterial3D.new()
	casco.vertex_color_use_as_albedo = true
	casco.roughness = 0.62
	casco.metallic = 0.55

	var luz := StandardMaterial3D.new()
	luz.vertex_color_use_as_albedo = true
	luz.emission_enabled = true
	luz.emission = Color(1, 1, 1)
	luz.emission_energy_multiplier = 3.2
	luz.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED

	return [casco, luz]
