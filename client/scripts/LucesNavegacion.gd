extends Node3D

# ============================================================
#  LUCES DE NAVEGACION DE LA FREELANCER
#
#  El modelo ya trae los pilotos pintados (FL_Luz_Verde, FL_Luz_Roja,
#  FL_Luz): aqui se encienden de verdad, con su luz alrededor, como en un
#  avion:
#    - posicion: verde a estribor, rojo a babor, fijas con la nave viva
#      (motores o avionica encendidos)
#    - baliza: las dos rojas de la cola laten con los motores en marcha
#    - destellos: las blancas de las puntas traseras, doble destello cada
#      1,5 s, solo en vuelo
#
#  Cuelga de la raiz del .glb: todas las posiciones en coordenadas del .glb.
#  Tambien en las naves de otros jugadores: es lo que se ve de ellas de noche.
# ============================================================

const VERDE := Color(0.25, 1.0, 0.35)
const ROJO := Color(1.0, 0.12, 0.08)
const BLANCO := Color(1.0, 0.97, 0.92)

# Exterior nuevo (20/10/2026): alas con diedro y deriva en la punta, casco de
# planchas; sacadas de Nav_Ala, Nav_Casco y Nav_Cola del generador.
const POSICION := [
	[Vector3(18.05, 4.98, 3.35), VERDE],
	[Vector3(-18.05, 4.98, 3.35), ROJO],
]
const BALIZAS := [Vector3(4.28, 7.26, 17.19), Vector3(-4.28, 7.26, 17.19)]
const DESTELLOS := [Vector3(12.9, 3.29, 14.1), Vector3(-12.9, 3.29, 14.1)]

const PERIODO_DESTELLO := 1.5
const PERIODO_BALIZA := 1.1

var nave: Node = null

var _posicion: Array = []
var _balizas: Array = []
var _destellos: Array = []
var _t := 0.0


func _ready() -> void:
	name = "LucesNavegacion"
	for p in POSICION:
		_posicion.append(_luz(p[0], p[1], 7.0, 1.2, 0.24, 1.6))
	for p in BALIZAS:
		_balizas.append(_luz(p, ROJO, 9.0, 2.0, 0.2, 2.0))
	for p in DESTELLOS:
		_destellos.append(_luz(p, BLANCO, 14.0, 5.0, 0.22, 3.2))
	_t = randf() * PERIODO_DESTELLO


# Una luz: la bombilla (una esfera que brilla, para que se vea de lejos) y
# su OmniLight3D, sin sombras.
func _luz(pos: Vector3, col: Color, rango: float, energia: float, radio: float, halo: float) -> Array:
	var bombilla := MeshInstance3D.new()
	var esfera := SphereMesh.new()
	esfera.radius = radio
	esfera.height = radio * 2.0
	esfera.radial_segments = 12
	esfera.rings = 6
	bombilla.mesh = esfera
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = col
	mat.emission_enabled = true
	mat.emission = col
	mat.emission_energy_multiplier = 6.0
	bombilla.material_override = mat
	bombilla.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	bombilla.position = pos
	add_child(bombilla)
	var luz := OmniLight3D.new()
	luz.light_color = col
	luz.light_energy = energia
	luz.omni_range = rango
	luz.omni_attenuation = 1.6
	luz.shadow_enabled = false
	luz.position = pos
	add_child(luz)
	# El halo: de lejos una esfera de veinte centimetros es un pixel; lo que
	# se ve de una luz de noche es su resplandor.
	var h := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(halo, halo)
	h.mesh = q
	var hm := StandardMaterial3D.new()
	hm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	hm.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	hm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	hm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	hm.no_depth_test = false
	hm.albedo_texture = _textura_halo()
	hm.albedo_color = Color(col, 0.9)
	h.material_override = hm
	h.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	h.position = pos
	add_child(h)
	return [bombilla, luz, energia, h, col]


static var _halo_tex: Texture2D = null

static func _textura_halo() -> Texture2D:
	if _halo_tex == null:
		var g := Gradient.new()
		g.set_color(0, Color(1, 1, 1, 1))
		g.set_color(1, Color(1, 1, 1, 0))
		g.add_point(0.15, Color(1, 1, 1, 0.55))
		var t := GradientTexture2D.new()
		t.gradient = g
		t.fill = GradientTexture2D.FILL_RADIAL
		t.fill_from = Vector2(0.5, 0.5)
		t.fill_to = Vector2(1.0, 0.5)
		t.width = 64
		t.height = 64
		_halo_tex = t
	return _halo_tex


static func _pon(l: Array, nivel: float) -> void:
	var b: MeshInstance3D = l[0]
	var o: OmniLight3D = l[1]
	b.visible = nivel > 0.02
	o.visible = nivel > 0.02
	o.light_energy = float(l[2]) * nivel
	(b.material_override as StandardMaterial3D).emission_energy_multiplier = 6.0 * nivel
	var h: MeshInstance3D = l[3]
	h.visible = nivel > 0.02
	(h.material_override as StandardMaterial3D).albedo_color = Color(l[4], 0.9 * nivel)


func _process(delta: float) -> void:
	if nave == null or not is_instance_valid(nave):
		return
	_t += delta
	var motores: bool = nave.get("motores_on") != false
	var cab = nave.get("cabina")
	var avionica: bool = cab is Dictionary and bool(cab.get("avionica", true))
	var posada: bool = nave.get("is_landed") == true
	var guardada: bool = nave.get("guardada") == true
	var viva := (motores or avionica) and not guardada

	for l in _posicion:
		_pon(l, 1.0 if viva else 0.0)

	# Baliza: sube y baja, como una giratoria vista de lado.
	var b := 0.0
	if motores and not guardada:
		var f := fmod(_t, PERIODO_BALIZA) / PERIODO_BALIZA
		b = pow(maxf(0.0, sin(f * TAU)), 3.0)
	for l in _balizas:
		_pon(l, b)

	# Destellos: dos golpes secos de 60 ms, separados 0,18 s.
	var d := 0.0
	if viva and not posada:
		var ciclo := fmod(_t, PERIODO_DESTELLO)
		if ciclo < 0.06 or (ciclo > 0.18 and ciclo < 0.24):
			d = 1.0
	for l in _destellos:
		_pon(l, d)
