extends Node3D

# ============================================================
#  EL SUELO REACCIONA
#
#  - Polvo bajo la nave cuando vuela a pocos metros, del color del suelo
#    (arena, pasto seco, nieve, espuma sobre el agua, esporas), y una
#    rafaga al posarse y al despegar.
#  - La hierba se aparta al paso del piloto y se aplasta y ondea bajo la
#    nave (el chorro de los motores). Lo hace el shader del pasto
#    (vegetacion_viento.gdshader, "pisa"); aqui solo se le dice donde.
#  - Huellas en nieve, arena y barro, que se borran solas.
#  - Ondas en el agua al pisarla.
#
#  Todo visual y derivado: nada viaja por la red. Las pisadas las detecta
#  SonidoAmbiente (señal `pisada`), que ya sabe en que suelo cae cada paso.
#  Se cuelga de la nave del jugador local.
# ============================================================

const PatchTerrain = preload("res://scripts/PlanetTerrain.gd")
const SPRITE = preload("res://scripts/SpriteSuave.gd")
const SONIDO = preload("res://scripts/SonidoAmbiente.gd")

# Altura (sobre el terreno) por debajo de la cual el chorro levanta polvo.
const ALTO_POLVO := 35.0
const HUELLAS_MAX := 90
const HUELLA_VIDA := 45.0
const ONDA_VIDA := 1.4

# Color del polvo segun el suelo (sRGB, alfa = opacidad).
const COLOR_POLVO := {
	"arena": Color(0.86, 0.72, 0.50, 0.75),
	"hierba_seca": Color(0.82, 0.68, 0.42, 0.70),
	"hierba": Color(0.66, 0.64, 0.52, 0.45),
	"musgo": Color(0.86, 0.62, 0.40, 0.55),
	"nieve": Color(0.95, 0.97, 1.00, 0.80),
	"barro": Color(0.40, 0.36, 0.26, 0.50),
	"agua": Color(0.88, 0.94, 0.97, 0.70),
	"roca": Color(0.62, 0.60, 0.57, 0.55),
	"metal": Color(0.60, 0.60, 0.60, 0.0),
}
# Color de las huellas (se multiplica sobre el suelo).
# Con contraste de sobra: sobre la nieve, que el tono del entorno satura
# casi a blanco, una huella tenue no se ve.
const COLOR_HUELLA := {
	"nieve": Color(0.24, 0.33, 0.50, 1.0),
	"arena": Color(0.48, 0.36, 0.22, 0.75),
	"barro": Color(0.10, 0.08, 0.05, 0.85),
}

var _nave: Node = null
var _sonido: Node = null
# Para las naves ajenas: solo el polvo, sin tocar la hierba (que es de la
# nave del jugador) ni escuchar pisadas.
var solo_polvo := false

var _polvo: GPUParticles3D
var _mat_polvo: ParticleProcessMaterial
var _rafaga: GPUParticles3D
var _mat_rafaga: ParticleProcessMaterial
var _estaba_posada := false
var _t_suelo := 0.0
var _suelo_nave := "roca"

var _tex_huella: ImageTexture
var _huellas: Array = []     # [Decal, nacimiento]
var _mat_onda: ShaderMaterial
var _ondas: Array = []       # [MeshInstance3D, nacimiento]


func _ready() -> void:
	top_level = true
	_polvo = _crea_polvo(false)
	_mat_polvo = _polvo.process_material
	_rafaga = _crea_polvo(true)
	_mat_rafaga = _rafaga.process_material
	_tex_huella = _textura_huella()
	_mat_onda = ShaderMaterial.new()
	_mat_onda.shader = load("res://shaders/onda_agua.gdshader")


func configura(nave: Node, sonido: Node) -> void:
	_nave = nave
	_sonido = sonido
	_estaba_posada = bool(nave.get("is_landed"))
	if sonido and sonido.has_signal("pisada"):
		sonido.pisada.connect(_on_pisada)


# ------------------------------------------------------------
#  Polvo
# ------------------------------------------------------------

func _crea_polvo(rafaga: bool) -> GPUParticles3D:
	var p := GPUParticles3D.new()
	# Con 420 particulas de 2,5-5,5 m y alfa 0,5 el polvo eran cuatro motas
	# vistas a 60 m: tiene que leerse como una nube.
	p.amount = 260 if rafaga else 700
	p.lifetime = 2.8 if rafaga else 3.4
	p.one_shot = rafaga
	p.explosiveness = 0.85 if rafaga else 0.0
	p.emitting = false
	# En el MUNDO: la nave se mueve y el polvo se queda donde se levanto.
	p.local_coords = false
	p.top_level = true
	# Caja de visibilidad a mano: con local_coords falso el motor descarta el
	# sistema entero con la caja de por defecto, sin un error (ver skill).
	p.visibility_aabb = AABB(Vector3(-160, -40, -160), Vector3(320, 120, 320))
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var m := ParticleProcessMaterial.new()
	m.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_RING
	m.emission_ring_axis = Vector3(0, 1, 0)
	m.emission_ring_radius = 14.0
	m.emission_ring_inner_radius = 4.0
	m.emission_ring_height = 0.5
	# Direccion y gravedad en el espacio del EMISOR, que ya va orientado con
	# la vertical del sitio.
	# El polvo tiene que SUBIR: pegado al suelo tiene su mismo color y no se
	# distingue de el (medido: sobre arena y nieve no se veia a 60 m). Se lee
	# cuando se levanta y se recorta contra lo que hay detras.
	m.direction = Vector3(0, 1, 0)
	m.spread = 35.0
	m.initial_velocity_min = 3.0
	m.initial_velocity_max = 7.0
	m.radial_velocity_min = 10.0 if rafaga else 8.0
	m.radial_velocity_max = 22.0 if rafaga else 16.0
	m.damping_min = 1.5
	m.damping_max = 3.0
	m.gravity = Vector3(0, 0.6, 0)
	m.scale_min = 3.0
	m.scale_max = 8.0
	var curva := Curve.new()
	curva.add_point(Vector2(0.0, 0.35))
	curva.add_point(Vector2(1.0, 1.0))
	var ct := CurveTexture.new()
	ct.curve = curva
	m.scale_curve = ct
	var rampa := Gradient.new()
	rampa.offsets = PackedFloat32Array([0.0, 0.15, 1.0])
	rampa.colors = PackedColorArray([Color(1, 1, 1, 0), Color(1, 1, 1, 1), Color(1, 1, 1, 0)])
	var gt := GradientTexture1D.new()
	gt.gradient = rampa
	m.color_ramp = gt
	p.process_material = m
	var quad := QuadMesh.new()
	quad.size = Vector2(1.0, 1.0)
	var qm := StandardMaterial3D.new()
	qm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	qm.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	# Sin esto el billboard DESCARTA la escala de cada particula: todas salian
	# de 1 m por mucho que se pidieran 6-14 (medido en tests/polvo_aislado.gd).
	qm.billboard_keep_scale = true
	qm.vertex_color_use_as_albedo = true
	qm.vertex_color_is_srgb = true
	# Una mancha que llena el cuadro. SpriteSuave.punto() es un punto pequeño
	# en el centro (para copos): con el, cada bocanada de 6 m se veia como
	# una mota de medio metro.
	qm.albedo_texture = _textura_bocanada()
	qm.cull_mode = BaseMaterial3D.CULL_DISABLED
	qm.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	qm.roughness = 1.0
	quad.material = qm
	p.draw_pass_1 = quad
	add_child(p)
	return p


func _process(delta: float) -> void:
	if _nave == null or not is_instance_valid(_nave):
		return
	var planeta: Node3D = _nave._busca_planeta() if _nave.has_method("_busca_planeta") else null
	_actualiza_polvo(planeta, delta)
	if not solo_polvo:
		_actualiza_pisadores(planeta)
	_envejece(delta)


# Punto del terreno bajo `pos` y su vertical, o [] sin planeta.
func _suelo_bajo(planeta: Node3D, pos: Vector3) -> Array:
	var rel := pos - planeta.global_position
	var n := rel.normalized()
	var semilla := float(planeta.get("terrain_seed") if planeta.get("terrain_seed") != null else 0.0)
	var mar := float(planeta.get("sea_level") if planeta.get("sea_level") != null else 0.0)
	var radio := float(planeta.get("planet_radius") if planeta.get("planet_radius") != null else 7000.0)
	var r := PatchTerrain.surface_radius(n, radio, semilla, mar)
	return [planeta.global_position + n * r, n, rel.length() - r]


func _actualiza_polvo(planeta: Node3D, delta: float) -> void:
	var posada: bool = bool(_nave.get("is_landed"))
	var sobre_ciudad: bool = str(_nave.get("town_city_id")) != "" or str(_nave.get("landed_city_id")) != ""
	if planeta == null or not bool(_nave.get("is_in_atmosphere")) or sobre_ciudad:
		_polvo.emitting = false
		_estaba_posada = posada
		return
	var s := _suelo_bajo(planeta, (_nave as Node3D).global_position)
	var punto: Vector3 = s[0]
	var arriba: Vector3 = s[1]
	var alt: float = s[2]
	_t_suelo -= delta
	if _t_suelo <= 0.0:
		_t_suelo = 0.4
		if _sonido and _sonido.has_method("suelo_en"):
			_suelo_nave = _sonido.suelo_en(punto)
		else:
			_suelo_nave = SONIDO.suelo_de(planeta, punto)
	var col: Color = COLOR_POLVO.get(_suelo_nave, COLOR_POLVO["roca"])
	# Algo mas clara que el suelo: el polvo en el aire dispersa la luz.
	var a_col := col.a
	col = col.lerp(Color(1, 1, 1), 0.25)
	col.a = a_col
	var bx := arriba.cross(Vector3.FORWARD if absf(arriba.z) < 0.9 else Vector3.RIGHT).normalized()
	var xf := Transform3D(Basis(bx, arriba, bx.cross(arriba)), punto + arriba * 0.5)
	_polvo.global_transform = xf
	_rafaga.global_transform = xf
	_mat_polvo.color = col
	_mat_rafaga.color = col

	var k := 0.0
	if not posada and alt < ALTO_POLVO:
		k = pow(1.0 - alt / ALTO_POLVO, 1.5)
	# El anillo se abre con la altura: el chorro llega al suelo mas disperso.
	_mat_polvo.emission_ring_radius = 10.0 + maxf(alt, 0.0) * 0.4
	_polvo.amount_ratio = k
	_polvo.emitting = k > 0.03 and col.a > 0.0

	# Rafaga al posarse y al despegar.
	if posada != _estaba_posada and alt < ALTO_POLVO and col.a > 0.0:
		_rafaga.restart()
		_rafaga.emitting = true
	_estaba_posada = posada


# ------------------------------------------------------------
#  Hierba que se aparta
# ------------------------------------------------------------

# El piloto a pie que sigue SonidoAmbiente, o null. Al subir a la nave ese
# nodo se libera, y SonidoAmbiente lo suelta en su _process: si este corre
# antes en el mismo fotograma, la referencia ya apunta a una instancia
# liberada, y asignarla a una variable con tipo es un error de script.
func _piloto_vivo() -> CharacterBody3D:
	var p = _sonido._piloto if _sonido else null
	return p as CharacterBody3D if is_instance_valid(p) else null


func _actualiza_pisadores(planeta: Node3D) -> void:
	if planeta == null:
		return
	var sup = planeta.get("planet_surface")
	if sup == null or not sup.has_method("set_pisadores"):
		return
	var pos := PackedVector4Array()
	var fz := PackedFloat32Array()
	# El piloto.
	var piloto := _piloto_vivo()
	if piloto:
		var esc: float = float(piloto.get("_escala")) if piloto.get("_escala") != null else 1.0
		var pp := piloto.global_position
		pos.append(Vector4(pp.x, pp.y, pp.z, 0.9 * esc))
		fz.append(1.0)
	# La nave: aplasta bajo el casco posada, ondea bajo el chorro en vuelo.
	if bool(_nave.get("is_in_atmosphere")):
		var s := _suelo_bajo(planeta, (_nave as Node3D).global_position)
		var alt: float = s[2]
		var punto: Vector3 = s[0]
		if bool(_nave.get("is_landed")):
			pos.append(Vector4(punto.x, punto.y, punto.z, 11.0))
			fz.append(1.0)
		elif alt < 25.0:
			pos.append(Vector4(punto.x, punto.y, punto.z, 14.0 + alt * 0.3))
			# Mayor que 1: el shader lo lee como chorro y lo hace ondear.
			fz.append(1.0 + 0.8 * (1.0 - alt / 25.0))
	sup.set_pisadores(pos, fz)


# ------------------------------------------------------------
#  Huellas y ondas
# ------------------------------------------------------------

func _on_pisada(pos: Vector3, arriba: Vector3, suelo: String, adelante: Vector3) -> void:
	var piloto := _piloto_vivo()
	var esc: float = 1.0
	if piloto and piloto.get("_escala") != null:
		esc = float(piloto.get("_escala"))
	if COLOR_HUELLA.has(suelo):
		_huella(pos, arriba, adelante, COLOR_HUELLA[suelo], esc)
	if suelo == "agua":
		_onda(pos, arriba, esc)


func _huella(pos: Vector3, arriba: Vector3, adelante: Vector3, col: Color, esc: float) -> void:
	if adelante.length_squared() < 0.01:
		return
	var d := Decal.new()
	d.texture_albedo = _tex_huella
	d.modulate = col
	d.albedo_mix = 1.0
	# Alta: el parche que se dibuja puede quedar unos decimetros por encima o
	# por debajo del terreno exacto, y con 30 cm de caja la huella caia fuera.
	d.size = Vector3(0.26, 1.6, 0.46) * esc
	d.upper_fade = 0.15
	d.lower_fade = 0.15
	d.top_level = true
	add_child(d)
	var z := -adelante.normalized()
	var x := arriba.cross(z).normalized()
	d.global_transform = Transform3D(Basis(x, arriba, x.cross(arriba)), pos)
	_huellas.append([d, Time.get_ticks_msec() / 1000.0, col.a])
	if _huellas.size() > HUELLAS_MAX:
		var vieja = _huellas.pop_front()
		(vieja[0] as Decal).queue_free()


func _onda(pos: Vector3, arriba: Vector3, esc: float) -> void:
	var planeta: Node3D = _nave._busca_planeta() if _nave and _nave.has_method("_busca_planeta") else null
	var p := pos
	if planeta:
		# Sobre la lamina de agua, no sobre el fondo que pisa el piloto.
		var radio := float(planeta.get("planet_radius") if planeta.get("planet_radius") != null else 7000.0)
		var mar := float(planeta.get("sea_level") if planeta.get("sea_level") != null else 0.0)
		var r_mar := radio + PatchTerrain.MIN_HEIGHT + mar * PatchTerrain.amplitud(radio)
		var rel := pos - planeta.global_position
		p = planeta.global_position + rel.normalized() * maxf(rel.length(), r_mar)
	var mi := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(2.4, 2.4) * esc
	q.orientation = PlaneMesh.FACE_Y
	mi.mesh = q
	mi.material_override = _mat_onda
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.top_level = true
	add_child(mi)
	var x := arriba.cross(Vector3.FORWARD if absf(arriba.z) < 0.9 else Vector3.RIGHT).normalized()
	# Holgada sobre el pie: el suelo dibujado no es el exacto.
	mi.global_transform = Transform3D(Basis(x, arriba, x.cross(arriba)), p + arriba * 0.25 * esc)
	mi.set_instance_shader_parameter("progreso", 0.0)
	_ondas.append([mi, Time.get_ticks_msec() / 1000.0])


func _envejece(_delta: float) -> void:
	var t := Time.get_ticks_msec() / 1000.0
	var quedan: Array = []
	for h in _huellas:
		var d: Decal = h[0]
		var edad: float = t - float(h[1])
		if edad > HUELLA_VIDA:
			d.queue_free()
			continue
		var m := d.modulate
		m.a = float(h[2]) * (1.0 - smoothstep(HUELLA_VIDA * 0.6, HUELLA_VIDA, edad))
		d.modulate = m
		quedan.append(h)
	_huellas = quedan
	var ondas: Array = []
	for o in _ondas:
		var mi: MeshInstance3D = o[0]
		var e: float = (t - float(o[1])) / ONDA_VIDA
		if e >= 1.0:
			mi.queue_free()
			continue
		mi.set_instance_shader_parameter("progreso", e)
		ondas.append(o)
	_ondas = ondas


# Bocanada de polvo: degradado radial que ocupa todo el cuadro.
static func _textura_bocanada() -> GradientTexture2D:
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.55, 1.0])
	# Nucleo tenue y borde muy suave: con alfa 1 en el centro cada bocanada se
	# leia como una burbuja de borde duro.
	g.colors = PackedColorArray([Color(1, 1, 1, 0.55), Color(1, 1, 1, 0.25), Color(1, 1, 1, 0)])
	var t := GradientTexture2D.new()
	t.gradient = g
	t.fill = GradientTexture2D.FILL_RADIAL
	t.fill_from = Vector2(0.5, 0.5)
	t.fill_to = Vector2(1.0, 0.5)
	t.width = 64
	t.height = 64
	return t


# Suela de bota, generada: talon y planta, borde suave. La punta mira a -Z
# de la textura (arriba de la imagen).
static func _textura_huella() -> ImageTexture:
	var w := 48
	var h := 96
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	for y in range(h):
		for x in range(w):
			var u := (float(x) + 0.5) / float(w) * 2.0 - 1.0
			var v := (float(y) + 0.5) / float(h)
			# Planta (arriba) y talon (abajo), dos elipses.
			var planta := Vector2(u / 0.85, (v - 0.32) / 0.28).length()
			var talon := Vector2(u / 0.70, (v - 0.78) / 0.18).length()
			var a := maxf(1.0 - smoothstep(0.75, 1.0, planta), 1.0 - smoothstep(0.75, 1.0, talon))
			# Taco de la suela: rayas.
			# Suave: con rayas a todo o nada la suela parecia un codigo de barras.
			a *= 0.88 + 0.12 * sin(v * 70.0)
			img.set_pixel(x, y, Color(1, 1, 1, a))
	return ImageTexture.create_from_image(img)
