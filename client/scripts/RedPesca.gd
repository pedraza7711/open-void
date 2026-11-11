extends Node3D

# ============================================================
#  LA RED DE PESCA, VISTA DESDE FUERA
#
#  La red de arrastre (server/modulos.js, 'red') cuelga de un cable bajo la
#  panza. Es lo que deja pescar por encima de las olas (server/juego/bucle.js,
#  bloque 1c: hasta PESCA_ALTURA = 25 m). Este nodo la dibuja:
#
#   - en rasante, el cable baja hacia atras arrastrado y la boca de la red
#     va en el agua entre dos boyas naranjas, con su estela de espuma;
#   - al pairo (amarizada), el cable cae recto y las boyas hacen corro;
#   - mas alto que el cable, cuelga en el aire sin llegar: se ve que no
#     alcanza, que es justo lo que dice el sonar.
#
#  Lo decide `nave.pesca` (lo que manda el servidor), asi que tambien se
#  ve la red de los demas pescadores. Sin red, o lejos del mar, no hay nada.
# ============================================================

const CABLE := 25.0           # m: el PESCA_ALTURA del servidor
const VER_HASTA := 45.0       # m de altura: por encima, recogida
const PANZA := 1.6            # m bajo el centro de la nave
const BOCA := 3.2             # m: media boca de la red
const LARGO_RED := 13.0
# Estados del servidor en los que la red va echada (o colgando).
const ECHADA := ["pescando", "pairo", "lento", "rapido", "fuera", "llena", "alto"]

const SHADER_MALLA := """
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;
uniform vec4 color : source_color = vec4(0.85, 0.82, 0.7, 0.75);
void fragment() {
	vec2 g = abs(fract(UV * vec2(28.0, 14.0)) - 0.5);
	float hilo = 1.0 - smoothstep(0.03, 0.09, min(g.x, g.y));
	ALBEDO = color.rgb;
	ALPHA = hilo * color.a * (1.0 - UV.y * 0.5);
}
"""

const SHADER_ESTELA := """
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;
uniform float fuerza = 1.0;
void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float lado = 1.0 - smoothstep(0.3, 1.0, abs(p.x));
	float largo = 1.0 - UV.y;
	float ondas = 0.55 + 0.45 * sin(UV.y * 40.0 - TIME * 9.0 + p.x * 6.0);
	ALBEDO = vec3(0.93, 0.97, 1.0);
	ALPHA = lado * largo * ondas * 0.55 * fuerza;
}
"""

var nave: Node3D = null

var _cable: MeshInstance3D
var _red: MeshInstance3D
var _estela: MeshInstance3D
var _mat_estela: ShaderMaterial
var _boyas: Array = []
var _antes := Vector3.ZERO
var _rumbo := Vector3.ZERO
var _t := 0.0


func _ready() -> void:
	top_level = true
	var mat_cable := StandardMaterial3D.new()
	mat_cable.albedo_color = Color(0.12, 0.12, 0.13)
	mat_cable.roughness = 0.6
	mat_cable.metallic = 0.4
	_cable = MeshInstance3D.new()
	var cil := CylinderMesh.new()
	cil.top_radius = 0.07
	cil.bottom_radius = 0.07
	cil.height = 1.0
	cil.radial_segments = 6
	_cable.mesh = cil
	_cable.material_override = mat_cable
	_cable.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_cable)

	# La red: un embudo de malla, boca delante y copo detras.
	_red = MeshInstance3D.new()
	var embudo := CylinderMesh.new()
	embudo.top_radius = BOCA
	embudo.bottom_radius = 0.35
	embudo.height = LARGO_RED
	embudo.radial_segments = 14
	embudo.rings = 4
	embudo.cap_top = false
	embudo.cap_bottom = false
	_red.mesh = embudo
	var mat_red := ShaderMaterial.new()
	var sh := Shader.new()
	sh.code = SHADER_MALLA
	mat_red.shader = sh
	_red.material_override = mat_red
	_red.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_red)

	_estela = MeshInstance3D.new()
	var plano := PlaneMesh.new()
	plano.size = Vector2(BOCA * 3.0, 30.0)
	_estela.mesh = plano
	_mat_estela = ShaderMaterial.new()
	var sh2 := Shader.new()
	sh2.code = SHADER_ESTELA
	_mat_estela.shader = sh2
	_estela.material_override = _mat_estela
	_estela.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_estela)

	var mat_boya := StandardMaterial3D.new()
	mat_boya.albedo_color = Color(1.0, 0.42, 0.08)
	mat_boya.emission_enabled = true
	mat_boya.emission = Color(1.0, 0.35, 0.05)
	mat_boya.emission_energy_multiplier = 0.35
	mat_boya.roughness = 0.5
	var esfera := SphereMesh.new()
	esfera.radius = 0.55
	esfera.height = 1.1
	esfera.radial_segments = 10
	esfera.rings = 5
	for i in 4:
		var b := MeshInstance3D.new()
		b.mesh = esfera
		b.material_override = mat_boya
		b.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(b)
		_boyas.append(b)
	visible = false


func _process(delta: float) -> void:
	_t += delta
	if nave == null or not is_instance_valid(nave):
		visible = false
		return
	var estado := str(nave.get("pesca")) if nave.get("pesca") != null else ""
	var alt := float(nave.get("altitude")) if nave.get("altitude") != null else 9999.0
	var pairo := estado == "pairo" or (bool(nave.get("amarizada")) and bool(nave.get("is_landed")))
	if not bool(nave.get("red_pesca")) or not (estado in ECHADA) or (alt > VER_HASTA and not pairo):
		visible = false
		_antes = nave.global_position
		return
	visible = true

	var arriba: Vector3 = nave.get("arriba_servidor") if nave.get("arriba_servidor") is Vector3 else Vector3.UP
	if arriba.length_squared() < 0.5:
		arriba = Vector3.UP
	arriba = arriba.normalized()
	var pos := nave.global_position
	# Hacia donde va, por el plano del agua (de un fotograma a otro, suavizado).
	var mov := pos - _antes
	_antes = pos
	mov -= arriba * mov.dot(arriba)
	var vel := mov.length() / maxf(delta, 0.0001)
	if vel > 1.0:
		_rumbo = _rumbo.lerp(mov.normalized(), clampf(delta * 3.0, 0.0, 1.0))
	if _rumbo.length_squared() < 0.01:
		var morro: Vector3 = nave.global_transform.basis.z
		_rumbo = (morro - arriba * morro.dot(arriba))
	_rumbo = (_rumbo - arriba * _rumbo.dot(arriba)).normalized() if _rumbo.length_squared() > 0.0001 else Vector3.FORWARD
	var atras := -_rumbo
	var lado := _rumbo.cross(arriba).normalized()

	var panza := pos - arriba * PANZA
	var agua := pos - arriba * maxf(alt, 0.0)
	if pairo:
		# Recto abajo; la red, vertical bajo las boyas.
		var fondo := agua - arriba * 6.0
		_pon_cable(panza, fondo)
		_pon_red(fondo, -arriba, 0.6)
		for i in _boyas.size():
			var a := TAU * float(i) / float(_boyas.size()) + _t * 0.15
			var p: Vector3 = agua + (lado * cos(a) + _rumbo * sin(a)) * (BOCA + 1.2) \
				+ arriba * (0.2 + 0.15 * sin(_t * 1.7 + float(i)))
			(_boyas[i] as Node3D).global_position = p
			(_boyas[i] as Node3D).visible = true
		_estela.visible = false
		return

	# En rasante: el arrastre tira del cable hacia atras.
	var arrastre := clampf(vel / 45.0, 0.15, 0.85)
	var largo := minf(Ajustes.f("pesca_altura", CABLE), maxf(alt, 0.0) + 1.0)
	var alcanza := alt <= Ajustes.f("pesca_altura", CABLE)
	var fin: Vector3
	if alcanza:
		var horizontal := sqrt(maxf(Ajustes.f("pesca_altura", CABLE) * Ajustes.f("pesca_altura", CABLE) - largo * largo, 0.0)) * arrastre + largo * arrastre * 0.6
		fin = agua + atras * horizontal + arriba * 0.3
	else:
		# Cuelga en el aire: no llega al agua.
		fin = panza - arriba * Ajustes.f("pesca_altura", CABLE) * (1.0 - arrastre * 0.3) + atras * Ajustes.f("pesca_altura", CABLE) * arrastre * 0.5
	_pon_cable(panza, fin)
	# La red sigue detras de la boca, medio hundida.
	_pon_red(fin + atras * LARGO_RED * 0.5 - arriba * (1.2 if alcanza else 0.0), atras, 1.0 if alcanza else 0.35)
	for i in _boyas.size():
		var b := _boyas[i] as Node3D
		if i < 2 and alcanza:
			b.global_position = fin + lado * (BOCA + 0.4) * (1.0 if i == 0 else -1.0) \
				+ arriba * (0.25 + 0.2 * sin(_t * 3.0 + float(i) * 2.0))
			b.visible = true
		else:
			b.visible = false
	_estela.visible = alcanza and vel > 5.0
	if _estela.visible:
		_mat_estela.set_shader_parameter("fuerza", clampf(vel / 30.0, 0.3, 1.0))
		var centro := fin + atras * 15.0 + arriba * 0.35
		_estela.global_transform = Transform3D(Basis(lado, arriba, -atras), centro)


func _pon_cable(a: Vector3, b: Vector3) -> void:
	var d := b - a
	var l := d.length()
	if l < 0.01:
		_cable.visible = false
		return
	_cable.visible = true
	var y := d / l
	var x := y.cross(Vector3.UP if absf(y.dot(Vector3.UP)) < 0.95 else Vector3.RIGHT).normalized()
	var z := x.cross(y)
	_cable.global_transform = Transform3D(Basis(x, y * l, z), (a + b) * 0.5)


# El embudo de la red con el eje en `dir` (de la boca al copo), centrado en `c`.
# `abierta`: 1 echada, menos recogida.
func _pon_red(c: Vector3, dir: Vector3, abierta: float) -> void:
	var y := -dir.normalized()   # el cilindro tiene la boca (top) arriba: hacia delante
	var x := y.cross(Vector3.UP if absf(y.dot(Vector3.UP)) < 0.95 else Vector3.RIGHT).normalized()
	var z := x.cross(y)
	_red.global_transform = Transform3D(Basis(x * abierta, y * (0.5 + 0.5 * abierta), z * abierta), c)
