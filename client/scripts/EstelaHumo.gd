extends MeshInstance3D
## La estela de un misil: una cinta de humo que mira siempre a la camara.
##
## Se le van dando puntos (`agrega`) mientras el misil vuela. Cada punto
## envejece por su cuenta: nace estrecho y caliente -naranja, pegado a la
## tobera- y se va abriendo y enfriando hasta humo gris que se desvanece.
## Cuando el misil revienta, `suelta()` deja de aceptar puntos y la estela
## se queda donde estaba, apagandose sola, y se borra al acabar: el humo no
## desaparece de golpe con el misil.

const VIDA := 1.8            # s que dura un punto
const ANCHO_INICIAL := 0.25
const ANCHO_FINAL := 1.5
const CADA := 0.025          # s entre puntos

var _puntos: Array = []      # [{p: Vector3, t: float}]
var _desde_ultimo := 0.0
var _suelta := false
var _malla := ImmediateMesh.new()


func _ready() -> void:
	top_level = true
	global_transform = Transform3D.IDENTITY
	mesh = _malla
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.vertex_color_use_as_albedo = true
	m.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	material_override = m


## Un punto nuevo en la cola. Solo se guarda cada `CADA` segundos: a 150
## m/s un punto por fotograma son centenares de tramos para nada.
func agrega(p: Vector3, delta: float) -> void:
	if _suelta:
		return
	_desde_ultimo += delta
	if _puntos.is_empty() or _desde_ultimo >= CADA:
		_desde_ultimo = 0.0
		_puntos.append({"p": p, "t": 0.0})
	else:
		# Entre punto y punto, el ultimo sigue a la tobera: sin esto la
		# estela va a tirones detras del misil.
		_puntos[-1]["p"] = p


## El misil ya no esta: la estela se apaga sola y se borra al acabar.
func suelta() -> void:
	_suelta = true


func _process(delta: float) -> void:
	for pt in _puntos:
		pt["t"] += delta
	while not _puntos.is_empty() and _puntos[0]["t"] > VIDA:
		_puntos.pop_front()
	if _suelta and _puntos.is_empty():
		queue_free()
		return
	_dibuja()


func _dibuja() -> void:
	_malla.clear_surfaces()
	if _puntos.size() < 2:
		return
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var ojo := cam.global_position
	_malla.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	var n := _puntos.size()
	for i in n:
		var p: Vector3 = _puntos[i]["p"]
		var edad: float = _puntos[i]["t"] / VIDA
		# El tramo, para saber hacia donde abrir la cinta.
		var a: Vector3 = _puntos[maxi(i - 1, 0)]["p"]
		var b: Vector3 = _puntos[mini(i + 1, n - 1)]["p"]
		var tramo := (b - a)
		if tramo.length_squared() < 0.0001:
			tramo = Vector3.FORWARD
		var lado := tramo.cross(ojo - p).normalized()
		# De lejos se engorda: a cuatrocientos metros una cinta de metro y
		# medio es un pelo, y la estela es lo que dice por donde viene.
		var ancho := lerpf(ANCHO_INICIAL, ANCHO_FINAL, sqrt(edad)) * maxf(1.0, p.distance_to(ojo) / 120.0)
		# De naranja vivo en la tobera a humo gris. Gris medio y no claro:
		# sobre las nubes de un planeta el humo blanco desaparece.
		var caliente := clampf(1.0 - edad * 3.5, 0.0, 1.0)
		var c := Color(0.5, 0.48, 0.46).lerp(Color(3.0, 1.4, 0.4), caliente)
		c.a = pow(1.0 - edad, 1.5) * lerpf(0.4, 0.95, caliente)
		# La punta nueva se afila para no dejar un corte recto en la tobera.
		if i == n - 1 and not _suelta:
			ancho *= 0.3
		_malla.surface_set_color(c)
		_malla.surface_add_vertex(p + lado * ancho * 0.5)
		_malla.surface_set_color(c)
		_malla.surface_add_vertex(p - lado * ancho * 0.5)
	_malla.surface_end()
