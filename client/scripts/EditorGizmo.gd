extends Node3D

# ============================================================
#  EL MANIPULADOR 3D DEL EDITOR DE MAPA
#
#  Flechas para mover por un eje, aros para girar alrededor de uno y cubitos para estirar por uno
#  (el del centro escala entero). Solo dibuja y dice que asa hay bajo el raton; las cuentas del
#  arrastre las hace EditorMapa.gd. Se dibuja siempre encima de todo y con el mismo tamaño en
#  pantalla, sea cual sea la distancia.
#
#  Vive en la raiz de la escena, sin padre escalado: su transformada es la del objeto elegido, con la
#  base ortonormal y diestra (los ejes de ese objeto o los de su marco).
# ============================================================

const COLORES := [Color(1.0, 0.25, 0.25), Color(0.35, 1.0, 0.35), Color(0.3, 0.55, 1.0)]
const AMARILLO := Color(1.0, 0.9, 0.2)
const TAMANO := 0.16                 # lo que mide en pantalla, como fraccion de la distancia

var modo := "mover"                  # mover | girar | escalar
var tam := 1.0                       # escala del dibujo (se ajusta a la distancia de la camara)
var _asas := {}                      # nombre -> {nodo, mat, color}
var _resaltada := ""


func _ready() -> void:
	top_level = true
	for i in 3:
		var eje: Vector3 = [Vector3.RIGHT, Vector3.UP, Vector3.BACK][i]
		# Flecha: palo y punta.
		var flecha := Node3D.new()
		var mat := _mat(COLORES[i])
		var palo := _malla(_cilindro(0.025, 0.025, 0.85), mat)
		palo.position = Vector3(0, 0.425, 0)
		var punta := _malla(_cilindro(0.0, 0.07, 0.2), mat)
		punta.position = Vector3(0, 0.95, 0)
		flecha.add_child(palo)
		flecha.add_child(punta)
		_orienta(flecha, eje)
		add_child(flecha)
		_asas["m%d" % i] = {"nodo": flecha, "mat": mat, "color": COLORES[i]}
		# Aro.
		var mat_a := _mat(COLORES[i])
		var toro := TorusMesh.new()
		toro.inner_radius = 0.9
		toro.outer_radius = 0.96
		toro.rings = 48
		var aro := _malla(toro, mat_a)
		_orienta(aro, eje)
		add_child(aro)
		_asas["r%d" % i] = {"nodo": aro, "mat": mat_a, "color": COLORES[i]}
		# Cubito de escala, con su palo.
		var mat_e := _mat(COLORES[i])
		var escala := Node3D.new()
		var palo_e := _malla(_cilindro(0.02, 0.02, 0.75), mat_e)
		palo_e.position = Vector3(0, 0.375, 0)
		var cubo := BoxMesh.new()
		cubo.size = Vector3.ONE * 0.14
		var c := _malla(cubo, mat_e)
		c.position = Vector3(0, 0.82, 0)
		escala.add_child(palo_e)
		escala.add_child(c)
		_orienta(escala, eje)
		add_child(escala)
		_asas["e%d" % i] = {"nodo": escala, "mat": mat_e, "color": COLORES[i]}
	var mat_u := _mat(Color(0.9, 0.9, 0.9))
	var cu := BoxMesh.new()
	cu.size = Vector3.ONE * 0.2
	var centro := _malla(cu, mat_u)
	add_child(centro)
	_asas["eu"] = {"nodo": centro, "mat": mat_u, "color": Color(0.9, 0.9, 0.9)}
	pon_modo(modo)


func pon_modo(m: String) -> void:
	modo = m
	for k in _asas:
		var visible_: bool = (k.begins_with("m") and m == "mover") or (k.begins_with("r") and m == "girar") \
			or (k.begins_with("e") and m == "escalar")
		(_asas[k]["nodo"] as Node3D).visible = visible_


# Coloca el manipulador y lo escala para que mida siempre lo mismo en pantalla.
func coloca(xf: Transform3D, cam: Camera3D) -> void:
	var b := xf.basis.orthonormalized()
	if b.determinant() < 0.0:
		b.z = -b.z
	tam = maxf(cam.global_position.distance_to(xf.origin) * TAMANO, 0.001)
	global_transform = Transform3D(b.scaled(Vector3.ONE * tam), xf.origin)


func eje(i: int) -> Vector3:
	return global_transform.basis[i].normalized()


# El asa que hay bajo un rayo del raton (origen y direccion en el mundo), o "".
func asa_bajo(o: Vector3, d: Vector3) -> String:
	if not visible:
		return ""
	var c := global_position
	var mejor := ""
	var mejor_t := INF
	for i in 3:
		var a := eje(i)
		match modo:
			"mover":
				var r := _rayo_segmento(o, d, c, c + a * tam * 1.05)
				if r.x < tam * 0.09 and r.y < mejor_t:
					mejor_t = r.y
					mejor = "m%d" % i
			"girar":
				var den := d.dot(a)
				if absf(den) > 1e-4:
					var t := (c - o).dot(a) / den
					if t > 0.0:
						var p := o + d * t
						if absf(p.distance_to(c) - tam * 0.93) < tam * 0.09 and t < mejor_t:
							mejor_t = t
							mejor = "r%d" % i
			"escalar":
				var t := _rayo_esfera(o, d, c + a * tam * 0.82, tam * 0.12)
				if t < mejor_t:
					mejor_t = t
					mejor = "e%d" % i
	if modo == "escalar":
		var t := _rayo_esfera(o, d, c, tam * 0.16)
		if t < mejor_t:
			mejor = "eu"
	return mejor


func resalta(nombre: String) -> void:
	if nombre == _resaltada:
		return
	if _asas.has(_resaltada):
		(_asas[_resaltada]["mat"] as StandardMaterial3D).albedo_color = _asas[_resaltada]["color"]
	_resaltada = nombre
	if _asas.has(nombre):
		(_asas[nombre]["mat"] as StandardMaterial3D).albedo_color = AMARILLO


# ------------------------------------------------------------ geometria

# Distancia minima entre un rayo y un segmento, y el parametro del rayo donde se da.
static func _rayo_segmento(o: Vector3, d: Vector3, a: Vector3, b: Vector3) -> Vector2:
	var u := d.normalized()
	var v := b - a
	var w := o - a
	var aa := u.dot(u)
	var bb := u.dot(v)
	var cc := v.dot(v)
	var dd := u.dot(w)
	var ee := v.dot(w)
	var den := aa * cc - bb * bb
	var s := 0.0
	var t := 0.0
	if den > 1e-8:
		s = clampf((bb * ee - cc * dd) / den, 0.0, INF)
		t = clampf((aa * ee - bb * dd) / den, 0.0, 1.0)
	var p := o + u * s
	var q := a + v * t
	return Vector2(p.distance_to(q), s)


static func _rayo_esfera(o: Vector3, d: Vector3, c: Vector3, r: float) -> float:
	var u := d.normalized()
	var oc := o - c
	var b := oc.dot(u)
	var disc := b * b - (oc.dot(oc) - r * r)
	if disc < 0.0:
		return INF
	var t := -b - sqrt(disc)
	return t if t > 0.0 else INF


# El parametro sobre el eje (c + a*s) mas cercano a un rayo: lo que se ha arrastrado por ese eje.
static func param_en_eje(o: Vector3, d: Vector3, c: Vector3, a: Vector3) -> float:
	var u := d.normalized()
	var w := c - o
	var b := a.dot(u)
	var den := 1.0 - b * b
	if den < 1e-6:
		return 0.0
	return (b * u.dot(w) - a.dot(w)) / den


# ------------------------------------------------------------ utilidades

func _mat(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.no_depth_test = true
	m.render_priority = 100
	return m


func _malla(mesh: Mesh, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi


static func _cilindro(r_arriba: float, r_abajo: float, alto: float) -> CylinderMesh:
	var c := CylinderMesh.new()
	c.top_radius = r_arriba
	c.bottom_radius = r_abajo
	c.height = alto
	c.radial_segments = 12
	return c


# Gira un nodo cuyo "arriba" es +y para que apunte a `eje`.
static func _orienta(n: Node3D, eje: Vector3) -> void:
	if eje == Vector3.UP:
		return
	if eje == Vector3.RIGHT:
		n.rotation = Vector3(0, 0, -PI * 0.5)
	else:
		n.rotation = Vector3(PI * 0.5, 0, 0)
