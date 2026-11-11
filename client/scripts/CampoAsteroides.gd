extends Node3D

# ============================================================
#  CAMPO DE ASTEROIDES DE DECORADO
#
#  Miles de rocas sin colision ni red: solo se ven. Dos formas:
#    - "nube":   un enjambre alrededor de un yacimiento minable, para
#                que las cinco rocas que se pueden picar esten DENTRO de
#                un campo y no flotando solas en el vacio.
#    - "anillo": el gran cinturon del sistema, a decenas de km, que se
#                ve cruzar el cielo como un rio de piedras y polvo.
#
#  Las rocas se reparten por capas de tamano (grava, pequenas, medianas,
#  grandes y colosos) y cada capa se trocea en celdas: cada celda es un
#  MultiMesh con su propia caja, asi que el motor descarta lo que queda
#  fuera de pantalla y la grava lejana deja de dibujarse sola (rango de
#  visibilidad). La densidad no es uniforme: un ruido estirado a lo largo
#  del campo hace corrientes y claros, que es lo que en las referencias
#  separa un cinturon de una nube de puntos.
# ============================================================

const RocasMalla = preload("res://scripts/RocasMalla.gd")
const SHADER_ROCA := "res://shaders/asteroid_campo.gdshader"
const SHADER_BRUMA := "res://shaders/asteroid_bruma.gdshader"

# n: rocas de la capa con densidad 1. s: tamano (m). det: subdivisiones
# de la malla. celda: lado de la celda (m). vis: distancia a la que deja
# de dibujarse (0 = siempre). giro: rad/s de volteo.
const CAPAS_NUBE := [
	{"n": 9000, "s": [0.6, 2.6], "det": 1, "celda": 450.0, "vis": 1500.0, "giro": 0.12},
	{"n": 2600, "s": [2.6, 9.0], "det": 2, "celda": 900.0, "vis": 4500.0, "giro": 0.06},
	{"n": 620, "s": [9.0, 30.0], "det": 3, "celda": 1800.0, "vis": 14000.0, "giro": 0.025},
	{"n": 90, "s": [30.0, 95.0], "det": 4, "celda": 0.0, "vis": 0.0, "giro": 0.01},
	{"n": 7, "s": [95.0, 240.0], "det": 4, "celda": 0.0, "vis": 0.0, "giro": 0.004},
]

const CAPAS_ANILLO := [
	{"n": 7000, "s": [18.0, 60.0], "det": 2, "celda": 6000.0, "vis": 26000.0, "giro": 0.02},
	{"n": 1700, "s": [60.0, 180.0], "det": 3, "celda": 12000.0, "vis": 0.0, "giro": 0.008},
	{"n": 220, "s": [180.0, 520.0], "det": 4, "celda": 0.0, "vis": 0.0, "giro": 0.003},
]

static var _ruido_bruma: NoiseTexture2D = null

var _mats: Array[ShaderMaterial] = []
var _cfg: Dictionary = {}
var _ruido: FastNoiseLite
var _rng := RandomNumberGenerator.new()


## cfg:
##   forma: "nube" | "anillo"
##   radio (nube) o radio_in/radio_out (anillo), grosor
##   densidad, semilla
##   huecos: Array de [Vector3 local, radio] donde no puede caer nada
##   tinte: Color base de la roca; bruma: Color del polvo
##   calima: densidad de la calima del shader (1/m)
##   lienzos: cuantos carteles de bruma
func construir(cfg: Dictionary) -> void:
	_cfg = cfg
	_rng.seed = int(cfg.get("semilla", 1))
	_ruido = FastNoiseLite.new()
	_ruido.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_ruido.seed = int(cfg.get("semilla", 1))
	_ruido.fractal_type = FastNoiseLite.FRACTAL_FBM
	_ruido.fractal_octaves = 3
	_ruido.frequency = 1.0

	var anillo: bool = cfg.get("forma", "nube") == "anillo"
	var capas: Array = CAPAS_ANILLO if anillo else CAPAS_NUBE
	var densidad: float = float(cfg.get("densidad", 1.0))

	for capa in capas:
		_construye_capa(capa, densidad)
	_construye_bruma(int(cfg.get("lienzos", 70)))


## Direccion HACIA la estrella, en mundo: la calima brilla a contraluz.
func set_sol(dir: Vector3) -> void:
	for m in _mats:
		m.set_shader_parameter("sun_dir", dir)


# ------------------------------------------------------------
#  REPARTO
# ------------------------------------------------------------

# Un sitio candidato y su probabilidad de quedarse (0..1).
func _candidato() -> Array:
	if _cfg.get("forma", "nube") == "anillo":
		var r_in: float = _cfg.get("radio_in", 16000.0)
		var r_out: float = _cfg.get("radio_out", 28000.0)
		var grosor: float = _cfg.get("grosor", 1800.0)
		var ang := _rng.randf() * TAU
		var r := lerpf(r_in, r_out, _rng.randf())
		var u := (r - r_in) / (r_out - r_in)
		# Perfil del anillo: denso en el centro, deshilachado en los bordes.
		var perfil := pow(sin(u * PI), 0.7)
		# Corrientes: el ruido se estira a lo largo de la orbita.
		var largo := ang * (r_in + r_out) * 0.5
		var n := _ruido.get_noise_3d(largo / 9000.0, r / 2200.0, 0.0) * 0.5 + 0.5
		var grueso := grosor * (0.45 + n)
		var y := _rng.randfn(0.0, grueso * 0.3)
		var p := Vector3(cos(ang) * r, y, sin(ang) * r)
		return [p, perfil * smoothstep(0.25, 0.75, n)]

	var radio: float = _cfg.get("radio", 1400.0)
	var grosor_n: float = _cfg.get("grosor", radio * 0.45)
	# Elipsoide aplanado; la densidad cae hacia el borde.
	var q := Vector3(_rng.randfn(), _rng.randfn() * (grosor_n / radio), _rng.randfn()) * radio * 0.5
	var caida := exp(-q.length_squared() / (radio * radio * 0.55))
	# El ruido estirado en X hace vetas, como un trozo de cinturon.
	var m := _ruido.get_noise_3d(q.x / (radio * 0.9), q.y / (radio * 0.3), q.z / (radio * 0.35)) * 0.5 + 0.5
	return [q, caida * (0.15 + 0.85 * smoothstep(0.3, 0.7, m))]


func _en_hueco(p: Vector3, s: float) -> bool:
	for h in _cfg.get("huecos", []):
		var c: Vector3 = h[0]
		var r: float = h[1]
		if p.distance_squared_to(c) < (r + s) * (r + s):
			return true
	return false


func _construye_capa(capa: Dictionary, densidad: float) -> void:
	var total := int(float(capa["n"]) * densidad)
	if total <= 0:
		return
	var s_min: float = capa["s"][0]
	var s_max: float = capa["s"][1]
	var celda: float = capa["celda"]
	var tinte: Color = _cfg.get("tinte", Color(0.15, 0.145, 0.14))

	# Celda -> PackedFloat32Array con 16 floats por roca (3x4 + custom).
	var celdas: Dictionary = {}
	var puestas := 0
	var intentos := 0
	while puestas < total and intentos < total * 12:
		intentos += 1
		var c := _candidato()
		if _rng.randf() > float(c[1]):
			continue
		var p: Vector3 = c[0]
		var s := lerpf(s_min, s_max, pow(_rng.randf(), 2.4))
		if _en_hueco(p, s):
			continue
		puestas += 1

		var b := Basis(Vector3(_rng.randfn(), _rng.randfn(), _rng.randfn()).normalized(), _rng.randf() * TAU)
		b = b.scaled(Vector3(s, s * _rng.randf_range(0.7, 1.0), s * _rng.randf_range(0.75, 1.1)))

		var clave := Vector3i.ZERO
		if celda > 0.0:
			clave = Vector3i(floori(p.x / celda), floori(p.y / celda), floori(p.z / celda))
		if not celdas.has(clave):
			celdas[clave] = PackedFloat32Array()
		var buf: PackedFloat32Array = celdas[clave]
		var o := p - _centro_celda(clave, celda)

		# Tinte: casi todas oscuras; alguna mas clara, de hielo o silicato.
		var k := _rng.randf_range(0.7, 1.25)
		var t := Color(tinte.r * k, tinte.g * k, tinte.b * k * _rng.randf_range(0.95, 1.1))
		if _rng.randf() < 0.07:
			t = t.lerp(Color(0.42, 0.44, 0.47), 0.6)
		buf.append_array([b.x.x, b.y.x, b.z.x, o.x, b.x.y, b.y.y, b.z.y, o.y, b.x.z, b.y.z, b.z.z, o.z,
			t.r, t.g, t.b, _rng.randf()])
		celdas[clave] = buf

	var mat := _material_roca(float(capa["giro"]), int(capa["det"]) >= 3)
	for clave in celdas:
		_variantes_en_celda(celdas[clave], capa, mat, _centro_celda(clave, celda))


# Dentro de una celda las rocas se reparten entre varias mallas, para que
# dos vecinas no tengan la misma silueta.
func _variantes_en_celda(buf: PackedFloat32Array, capa: Dictionary, mat: ShaderMaterial, centro: Vector3) -> void:
	var n := buf.size() / 16
	var variantes := mini(RocasMalla.VARIANTES, maxi(1, n / 4))
	# Cada celda arranca en una forma distinta del catalogo: con los
	# asteroides de RockForm hay dieciseis y asi salen todas en el campo.
	var base := _rng.randi_range(0, RocasMalla.variantes() - 1)
	var partes: Array = []
	for v in range(variantes):
		partes.append(PackedFloat32Array())
	for i in range(n):
		var parte: PackedFloat32Array = partes[i % variantes]
		parte.append_array(buf.slice(i * 16, i * 16 + 16))
		partes[i % variantes] = parte

	for v in range(variantes):
		var parte: PackedFloat32Array = partes[v]
		if parte.is_empty():
			continue
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_custom_data = true
		mm.mesh = RocasMalla.malla(base + v, int(capa["det"]))
		mm.instance_count = parte.size() / 16
		mm.buffer = parte

		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		mmi.material_override = mat
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mmi.position = centro
		var vis: float = capa["vis"]
		if vis > 0.0:
			mmi.visibility_range_end = vis + float(capa["celda"]) * 0.87
		add_child(mmi)


func _centro_celda(clave: Vector3i, celda: float) -> Vector3:
	if celda <= 0.0:
		return Vector3.ZERO
	return (Vector3(clave) + Vector3(0.5, 0.5, 0.5)) * celda


func _material_roca(giro: float, grande := false) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = load(SHADER_ROCA)
	mat.set_shader_parameter("spin", giro)
	mat.set_shader_parameter("haze_color", _cfg.get("bruma", Color(0.32, 0.46, 0.66)))
	mat.set_shader_parameter("haze_density", float(_cfg.get("calima", 0.00035)))
	if RocasMalla.hay_rf():
		mat.set_shader_parameter("horneada", true)
		mat.set_shader_parameter("normal_atlas", RocasMalla.normal_rf())
		mat.set_shader_parameter("grano_extra", grande)
	_mats.append(mat)
	return mat


# ------------------------------------------------------------
#  BRUMA
# ------------------------------------------------------------
func _construye_bruma(cuantos: int) -> void:
	if cuantos <= 0:
		return
	var anillo: bool = _cfg.get("forma", "nube") == "anillo"
	var base: float = _cfg.get("radio", 1400.0) * 0.55
	if anillo:
		base = float(_cfg.get("grosor", 1800.0)) * 2.2
	var color: Color = _cfg.get("bruma", Color(0.32, 0.46, 0.66))

	var buf := PackedFloat32Array()
	var puestos := 0
	var intentos := 0
	while puestos < cuantos and intentos < cuantos * 30:
		intentos += 1
		var c := _candidato()
		if _rng.randf() > float(c[1]):
			continue
		var p: Vector3 = c[0]
		var s := base * _rng.randf_range(0.5, 1.3)
		if _en_hueco(p, s * 0.2):
			continue
		puestos += 1
		var k := _rng.randf_range(0.6, 1.2)
		var t := Color(color.r * k, color.g * k * _rng.randf_range(0.9, 1.1), color.b * k)
		buf.append_array([s, 0.0, 0.0, p.x, 0.0, s, 0.0, p.y, 0.0, 0.0, s, p.z,
			t.r, t.g, t.b, _rng.randf()])

	var quad := QuadMesh.new()
	quad.size = Vector2(2.0, 2.0)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = quad
	mm.instance_count = puestos
	mm.buffer = buf

	var mat := ShaderMaterial.new()
	mat.shader = load(SHADER_BRUMA)
	mat.set_shader_parameter("intensity", float(_cfg.get("brillo_bruma", 0.05)))
	mat.set_shader_parameter("soft_distance", base * 0.15)
	mat.set_shader_parameter("noise_tex", _textura_ruido())
	_mats.append(mat)

	var mmi := MultiMeshInstance3D.new()
	mmi.name = "Bruma"
	mmi.multimesh = mm
	mmi.material_override = mat
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# El cartel gira en el shader: la caja del MultiMesh no lo sabe.
	mmi.extra_cull_margin = base * 1.5
	add_child(mmi)


static func _textura_ruido() -> NoiseTexture2D:
	if _ruido_bruma:
		return _ruido_bruma
	var n := FastNoiseLite.new()
	n.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	n.fractal_type = FastNoiseLite.FRACTAL_FBM
	n.fractal_octaves = 5
	n.frequency = 0.012
	n.seed = 4242
	var t := NoiseTexture2D.new()
	t.width = 256
	t.height = 256
	t.seamless = true
	t.generate_mipmaps = true
	t.noise = n
	_ruido_bruma = t
	return t
