extends Node3D

# ============================================================
#  VORTICES EN LAS PUNTAS DE LAS ALAS
#
#  En aire humedo, al tirar fuerte de la palanca, el vapor se condensa en el
#  nucleo del torbellino de cada punta de ala y deja dos hilos blancos que
#  se deshacen enseguida (las fotos de cazas virando sobre el mar). Aqui:
#  dos cintas finas que salen de las puntas, encaradas a la camara, que
#  aparecen con la carga (las G de la maniobra) y la humedad (sobre el agua).
#
#  La carga sale de la aceleracion REAL de la nave (cambio de velocidad
#  perpendicular a la marcha), no del estado del IFCS: asi vale tambien
#  para las naves ajenas, que no lo mandan.
#
#  Las puntas salen de la caja de la malla visible de la nave (el modelo que
#  sea), no de nodos con nombre: el Freelancer no los tiene.
# ============================================================

const PatchTerrain = preload("res://scripts/PlanetTerrain.gd")

const G_INICIO := 2.0
const G_PLENO := 5.0
const VEL_INICIO := 60.0
# Corta: con 1,6 s a 170 m/s cada hilo medía casi 300 m y se leia como un
# laser. Los de las fotos son cortos y se deshacen enseguida.
const VIDA := 0.7
const PASO := 1.2
const PUNTOS_MAX := 120

var _nave: Node3D = null
var _cintas: Array[MeshInstance3D] = []
var _mallas: Array[ImmediateMesh] = []
var _puntos: Array = [[], []]      # por punta: [pos, nacimiento, intensidad]
var _puntas := [Vector3.ZERO, Vector3.ZERO]
var _t_caja := 0.0
var _vel := Vector3.ZERO
var _vel_ant := Vector3.ZERO
var _pos_ant := Vector3.ZERO
var _carga := 0.0
var _reloj := 0.0
var intensidad := 0.0


func _ready() -> void:
	top_level = true
	var mat := ShaderMaterial.new()
	mat.shader = load("res://shaders/vortice_ala.gdshader")
	for i in range(2):
		var m := ImmediateMesh.new()
		var mi := MeshInstance3D.new()
		mi.mesh = m
		mi.material_override = mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.top_level = true
		mi.extra_cull_margin = 16384.0
		add_child(mi)
		_cintas.append(mi)
		_mallas.append(m)


func configura(nave: Node3D) -> void:
	_nave = nave


# Puntas de ala en el espacio de la nave: los extremos laterales de la caja
# de su malla visible, un poco por detras del centro.
func _mide_puntas() -> void:
	var pivote := _nave.get_node_or_null("VisualPivot") as Node3D
	# la copia de una nave del modo director (DirectorNaveFx) da la de su copia
	if pivote == null and _nave.has_method("pivote_visual"):
		pivote = _nave.pivote_visual()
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
	if not hay or caja.size.x < 1.0:
		return
	var centro := caja.get_center()
	var semi := caja.size.x * 0.48
	var atras := centro.z - caja.size.z * 0.12
	_puntas = [Vector3(centro.x + semi, centro.y, atras), Vector3(centro.x - semi, centro.y, atras)]


func _process(delta: float) -> void:
	if _nave == null or not is_instance_valid(_nave) or delta <= 0.0:
		return
	_reloj += delta
	_t_caja -= delta
	if _t_caja <= 0.0:
		_t_caja = 5.0
		_mide_puntas()

	var pos := _nave.global_position
	if _pos_ant == Vector3.ZERO:
		_pos_ant = pos
	var v := (pos - _pos_ant) / delta
	_pos_ant = pos
	if v.length() > 3000.0:
		v = _vel
	_vel = _vel.lerp(v, clampf(delta * 8.0, 0.0, 1.0))
	var a := (_vel - _vel_ant) / delta
	_vel_ant = _vel
	var vel := _vel.length()
	var marcha := _vel / maxf(vel, 0.001)
	var a_perp := a - marcha * a.dot(marcha)
	_carga = lerpf(_carga, a_perp.length() / 9.81, clampf(delta * 5.0, 0.0, 1.0))

	var k := 0.0
	var planeta: Node3D = _nave._busca_planeta() if _nave.has_method("_busca_planeta") else null
	if planeta != null and bool(_nave.get("is_in_atmosphere")) and not bool(_nave.get("is_landed")):
		var mar := float(planeta.get("sea_level") if planeta.get("sea_level") != null else 0.0)
		var semilla := float(planeta.get("terrain_seed") if planeta.get("terrain_seed") != null else 0.0)
		var n := (pos - planeta.global_position).normalized()
		var sobre_agua := mar > 0.0 and PatchTerrain.elevation(n, semilla, float(planeta.get("planet_radius") if planeta.get("planet_radius") != null else 7000.0)) < mar
		var humedad := 1.0 if sobre_agua else 0.5
		k = clampf((_carga - G_INICIO) / (G_PLENO - G_INICIO), 0.0, 1.0) \
			* clampf((vel - VEL_INICIO) / 80.0, 0.0, 1.0) * humedad
	intensidad = k

	var b := _nave.global_transform
	for i in range(2):
		var lista: Array = _puntos[i]
		while not lista.is_empty() and _reloj - float(lista[0][1]) > VIDA:
			lista.pop_front()
		if k > 0.02:
			var p: Vector3 = b * (_puntas[i] as Vector3)
			if lista.is_empty() or (lista[lista.size() - 1][0] as Vector3).distance_to(p) > PASO:
				lista.append([p, _reloj, k])
				if lista.size() > PUNTOS_MAX:
					lista.pop_front()
		_dibuja(i)


func _dibuja(i: int) -> void:
	var m := _mallas[i]
	m.clear_surfaces()
	var lista: Array = _puntos[i]
	var cam := get_viewport().get_camera_3d()
	if lista.size() < 2 or cam == null:
		return
	var verts: Array = []
	for j in range(lista.size() - 1):
		var pa: Vector3 = lista[j][0]
		var pb: Vector3 = lista[j + 1][0]
		var ea := _reloj - float(lista[j][1])
		var eb := _reloj - float(lista[j + 1][1])
		var dir := (pb - pa).normalized()
		# Encarada a la camara: el ancho, perpendicular a la cinta y a la vista.
		var lado := dir.cross(cam.global_position - pa).normalized()
		var wa := 0.25 + ea * 1.4
		var wb := 0.25 + eb * 1.4
		var ia := float(lista[j][2])
		var ib := float(lista[j + 1][2])
		var v := [[pa - lado * wa, -1.0, ea, ia], [pa + lado * wa, 1.0, ea, ia],
			[pb - lado * wb, -1.0, eb, ib], [pb + lado * wb, 1.0, eb, ib]]
		for idx in [0, 1, 2, 1, 3, 2]:
			verts.append(v[idx])
	m.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	for e in verts:
		m.surface_set_color(Color(1, 1, 1, e[3]))
		m.surface_set_uv(Vector2(e[1], e[2] / VIDA))
		m.surface_add_vertex(e[0])
	m.surface_end()
