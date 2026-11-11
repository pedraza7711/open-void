extends Node3D

# ============================================================
#  SOMBRA DE LA NAVE SOBRE EL SUELO
#
#  La referencia que usan los pilotos de verdad para saber a que altura van:
#  la sombra propia corriendo por el suelo. La sombra real del sol solo
#  llega a 400 m de la camara (directional_shadow_max_distance de
#  Main.tscn); volando a cierta altura con el sol bajo, cae mas lejos y
#  desaparece. Esta es una mancha suave (un Decal) en el punto donde cae la
#  sombra siguiendo la direccion del sol, que entra justo donde la real se
#  acaba -y no antes, o habria dos sombras superpuestas-.
#
#  Su tamaño sale de la caja de la malla visible de la nave, y se difumina
#  con la altura (penumbra).
# ============================================================

const PatchTerrain = preload("res://scripts/PlanetTerrain.gd")

# La sombra real se apaga a 400 m de la camara; esta entra desde 330.
const ENTRA := 330.0
const PLENA := 400.0
const ALTURA_MAX := 900.0

var _nave: Node3D = null
# La luz del sol. Si se deja nula se busca en /root/Main/StarLight (los
# bancos, que no montan Main.tscn, la pasan a mano).
var estrella: DirectionalLight3D = null
var _decal: Decal
var _tam := Vector2(20.0, 30.0)
var _t_caja := 0.0
var opacidad := 0.0


func _ready() -> void:
	top_level = true
	_decal = Decal.new()
	_decal.texture_albedo = _textura()
	_decal.modulate = Color(0.0, 0.0, 0.0, 0.0)
	_decal.albedo_mix = 1.0
	_decal.upper_fade = 0.2
	_decal.lower_fade = 0.2
	_decal.top_level = true
	_decal.visible = false
	add_child(_decal)


func configura(nave: Node3D) -> void:
	_nave = nave


static func _textura() -> GradientTexture2D:
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.55, 1.0])
	g.colors = PackedColorArray([Color(1, 1, 1, 1), Color(1, 1, 1, 0.7), Color(1, 1, 1, 0)])
	var t := GradientTexture2D.new()
	t.gradient = g
	t.fill = GradientTexture2D.FILL_RADIAL
	t.fill_from = Vector2(0.5, 0.5)
	t.fill_to = Vector2(1.0, 0.5)
	t.width = 64
	t.height = 64
	return t


func _mide() -> void:
	var pivote := _nave.get_node_or_null("VisualPivot") as Node3D
	if pivote == null:
		return
	var inv := _nave.global_transform.affine_inverse()
	var caja := AABB()
	var hay := false
	for mi in pivote.find_children("*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		if m == null or not m.is_visible_in_tree() or m.mesh == null:
			continue
		var c := (inv * m.global_transform) * m.get_aabb()
		caja = c if not hay else caja.merge(c)
		hay = true
	if hay:
		_tam = Vector2(caja.size.x, caja.size.z)


func _process(delta: float) -> void:
	if _nave == null or not is_instance_valid(_nave):
		return
	_t_caja -= delta
	if _t_caja <= 0.0:
		_t_caja = 5.0
		_mide()
	var cam := get_viewport().get_camera_3d()
	var planeta: Node3D = _nave._busca_planeta() if _nave.has_method("_busca_planeta") else null
	var star := estrella if estrella != null else get_node_or_null("/root/Main/StarLight") as DirectionalLight3D
	opacidad = 0.0
	if cam == null or planeta == null or star == null or not bool(_nave.get("is_in_atmosphere")) \
			or bool(_nave.get("is_landed")):
		_decal.visible = false
		return
	var al_sol := star.global_transform.basis.z.normalized()
	var c := planeta.global_position
	var pos := _nave.global_position
	var arriba := (pos - c).normalized()
	var alto_sol := al_sol.dot(arriba)
	if alto_sol < 0.15:
		_decal.visible = false
		return
	var semilla := float(planeta.get("terrain_seed") if planeta.get("terrain_seed") != null else 0.0)
	var mar := float(planeta.get("sea_level") if planeta.get("sea_level") != null else 0.0)
	var radio := float(planeta.get("planet_radius") if planeta.get("planet_radius") != null else 7000.0)
	# Donde cae la sombra: bajando por la direccion del sol hasta el suelo. Dos
	# pasadas bastan (la segunda corrige con el suelo del punto de la primera).
	var h := (pos - c).length() - PatchTerrain.surface_radius(arriba, radio, semilla, mar)
	if h > ALTURA_MAX or h < 2.0:
		_decal.visible = false
		return
	var p := pos - al_sol * (h / alto_sol)
	for _i in range(2):
		var n := (p - c).normalized()
		var h2 := (pos - c).dot(n) - PatchTerrain.surface_radius(n, radio, semilla, mar)
		p = pos - al_sol * (h2 / maxf(al_sol.dot(n), 0.15))
	var n_p := (p - c).normalized()
	var suelo := c + n_p * PatchTerrain.surface_radius(n_p, radio, semilla, mar)
	var dist := cam.global_position.distance_to(suelo)
	opacidad = smoothstep(ENTRA, PLENA, dist) * (1.0 - smoothstep(ALTURA_MAX * 0.5, ALTURA_MAX, h)) * 0.55
	_decal.visible = opacidad > 0.01
	if not _decal.visible:
		return
	# Penumbra: el sol mide medio grado, asi que a 260 m la sombra apenas se
	# difumina (2 m). Con 1 + h/300 se estiraba al doble y se aclaraba hasta
	# no verse.
	var crece := 1.0 + h / 1500.0
	var morro: Vector3 = _nave.morro_mundo() if _nave.has_method("morro_mundo") else _nave.global_basis.z
	var adelante := morro - n_p * morro.dot(n_p)
	if adelante.length_squared() < 0.001:
		adelante = n_p.cross(Vector3.RIGHT)
	var z := -adelante.normalized()
	var x := n_p.cross(z).normalized()
	_decal.size = Vector3(_tam.x * crece, 80.0, _tam.y * crece)
	_decal.global_transform = Transform3D(Basis(x, n_p, x.cross(n_p)), suelo)
	_decal.modulate = Color(0.0, 0.0, 0.0, opacidad)
