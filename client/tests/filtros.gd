extends SceneTree

# Que cada filtro haga ALGO:
#
#     "E:/godot naves/Godot_v4.7.2-stable_win64.exe" \
#         --path "E:/naves mmo/client" --script tests/filtros.gd
#
# Sin --headless: hace falta ventana para que el render devuelva pixeles.
#
# Un shader de pantalla completa es de lo mas facil de romper en
# silencio: si no compila, o si el quad se cula, o si el uniforme no
# llega, no hay error por consola y la imagen sale exactamente igual que
# sin filtro. Aqui se compara pixel a pixel contra la imagen limpia y se
# exige una diferencia; ademas se guarda una captura de cada uno para
# poder mirarlos.

const Post = preload("res://scripts/PostProceso.gd")
const SALIDA := "user://filtros"

var _cam: Camera3D
var _velo: MeshInstance3D
var _post: Node3D
var _mundo: Node3D
var _paso := 0
var _limpia: Image
# "transparencias" no es un filtro: es la comprobacion de que encender
# uno no se come los objetos TRANSPARENTES de la escena. Va la ultima
# porque necesita las demas ya apagadas.
var _orden := ["barril", "ojo_pez", "gran_angular", "aberracion", "grano",
	"desenfoque", "transparencias"]
var _fallos := 0
var _contraste_movida := 0.0


func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute(SALIDA)
	var vp := get_root()
	vp.size = Vector2i(960, 600)

	_mundo = Node3D.new()
	vp.add_child(_mundo)

	var luz := DirectionalLight3D.new()
	luz.light_energy = 2.2
	_mundo.add_child(luz)
	luz.rotation_degrees = Vector3(-40.0, 35.0, 0.0)

	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color(0.03, 0.05, 0.09)
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.4, 0.45, 0.5)
	e.ambient_light_energy = 0.5
	# Niebla volumetrica como la del juego: forma parte de lo que un
	# filtro de pantalla puede comerse.
	e.volumetric_fog_enabled = true
	e.volumetric_fog_density = 0.0006
	e.volumetric_fog_albedo = Color(0.35, 0.52, 0.85)
	e.volumetric_fog_length = 260.0
	env.environment = e
	_mundo.add_child(env)

	# Un tablero de cajas: hace falta CONTRASTE y bordes por todas partes,
	# o una distorsion de lente no se nota en la comparacion de pixeles.
	var rng := RandomNumberGenerator.new()
	rng.seed = 4242
	for i in range(160):
		var caja := MeshInstance3D.new()
		var m := BoxMesh.new()
		m.size = Vector3(rng.randf_range(0.4, 1.4), rng.randf_range(0.4, 2.6),
			rng.randf_range(0.4, 1.4))
		caja.mesh = m
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(rng.randf(), rng.randf(), rng.randf())
		caja.material_override = mat
		_mundo.add_child(caja)
		caja.position = Vector3(rng.randf_range(-14, 14), rng.randf_range(-8, 8),
			rng.randf_range(-22, -3))

	# Una CONCHA transparente que ENVUELVE a la camara, que es la forma
	# que tiene la atmosfera del planeta, mas la niebla volumetrica de
	# arriba.
	#
	# El banco solo tenia cajas opacas, y el fallo vivia justo en la otra
	# combinacion: en un shader ESPACIAL la textura de pantalla es una
	# copia tomada ANTES del pase transparente, asi que al encender un
	# filtro desaparecian la atmosfera y las nubes y el cielo del planeta
	# se quedaba negro.
	#
	# Aviso: la primera version de esta comprobacion usaba un velo plano
	# delante de las cajas y NO reproducia el fallo: pasaba con el shader
	# roto. La reproduccion de referencia sigue siendo
	# `FILTRO=<clave> SOLO=50_agua` en tests/planet_shots.gd, que monta
	# las capas de verdad del planeta.
	_velo = MeshInstance3D.new()
	var vs := SphereMesh.new()
	vs.radius = 40.0
	vs.height = 80.0
	vs.radial_segments = 48
	vs.rings = 24
	_velo.mesh = vs
	_velo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var vm := StandardMaterial3D.new()
	vm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	vm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	vm.albedo_color = Color(0.15, 0.55, 0.85, 0.55)
	vm.cull_mode = BaseMaterial3D.CULL_FRONT
	_velo.material_override = vm
	_mundo.add_child(_velo)
	_velo.position = Vector3(0.0, 0.0, 0.0)

	_cam = Camera3D.new()
	_mundo.add_child(_cam)
	_cam.look_at_from_position(Vector3(0, 0, 6), Vector3(0, 0, -10), Vector3.UP)

	_post = Post.new()
	_mundo.add_child(_post)


# Maquina de estados sencilla: un filtro por turno, encendido ANTES de
# la foto. La primera version media el filtro i y encendia el i+1 en el
# mismo bloque, o sea que fotografiaba cada filtro apagado; y daba por
# bueno el desenfoque porque movia la camara, que cambia la imagen ella
# sola.
const ESPERA := 5

var _turno := -1
var _reloj := 0


func _process(_d: float) -> bool:
	_reloj += 1

	if _turno == -1:
		if _reloj < 4:
			return false
		_limpia = _foto("00_sin_filtros")
		_siguiente()
		return false

	# La niebla volumetrica REPROYECTA el fotograma anterior. La prueba de
	# transparencias compara colores medios contra la imagen limpia, y con
	# cinco fotogramas la niebla aun venia arrastrada de cuando la camara
	# se movia para el desenfoque: el color medio se desplazaba 0.094 y la
	# prueba fallaba sin que hubiera ningun fallo.
	var espera: int = 45 if _orden[_turno] == "transparencias" else ESPERA
	if _reloj < espera:
		# El desenfoque solo tiene algo que emborronar si la camara se
		# esta moviendo: su vector sale de comparar dos fotogramas.
		if _orden[_turno] == "desenfoque":
			_cam.position += Vector3(0.55, 0.2, 0.0)
		return false

	var clave: String = _orden[_turno]
	var img := _foto("%02d_%s" % [_turno + 1, clave])

	if clave == "transparencias":
		# El velo azul tiene que seguir ahi con el filtro encendido. Se
		# compara el color MEDIO: el grano no lo mueve -su ruido es
		# simetrico- pero perder el velo lo cambia por completo.
		var m_limpia := _media(_limpia)
		var m_filtro := _media(img)
		var d := Vector3(m_limpia.r - m_filtro.r, m_limpia.g - m_filtro.g,
			m_limpia.b - m_filtro.b).length()
		var pasa := d < 0.06
		print("  %-14s color medio se desplaza %.3f   %s" % [clave, d,
			"OK" if pasa else "MAL: el filtro se come lo transparente"])
		if not pasa:
			_fallos += 1
		_post.activa("grano", false)
		_siguiente()
		return false

	if clave == "desenfoque":
		# Este no se puede comparar contra la imagen limpia: la camara se
		# ha movido y la imagen cambia por eso solo. Lo que se mide es el
		# CONTRASTE local, que es lo que un emborronado tiene que bajar.
		var con_filtro := _contraste(img)
		var pasa := con_filtro < _contraste_movida * 0.9
		print("  %-14s contraste %.4f frente a %.4f sin filtro   %s" % [
			clave, con_filtro, _contraste_movida,
			"OK" if pasa else "MAL: no emborrona"])
		if not pasa:
			_fallos += 1
	else:
		var dif := _diferencia(_limpia, img)
		# Un 0.4% de pixeles cambiados basta para distinguir "hace algo"
		# de "no hace nada", y es poco exigente a proposito: un grano
		# suave mueve pocos pixeles.
		var pasa := dif > 0.004
		print("  %-14s cambia el %.2f%% de la imagen   %s" % [
			clave, dif * 100.0, "OK" if pasa else "MAL: no hace nada"])
		if not pasa:
			_fallos += 1

	_post.activa(clave, false)
	_siguiente()
	return false


func _siguiente() -> void:
	_turno += 1
	_reloj = 0
	if _turno >= _orden.size():
		print("")
		print("TODO CORRECTO" if _fallos == 0 else str(_fallos) + " COMPROBACIONES FALLIDAS")
		quit(0 if _fallos == 0 else 1)
		return
	if _orden[_turno] == "desenfoque":
		# Referencia con la camara moviendose IGUAL pero sin filtro, que
		# es lo unico contra lo que tiene sentido comparar.
		for i in range(ESPERA):
			_cam.position += Vector3(0.55, 0.2, 0.0)
		_contraste_movida = _contraste(_foto("%02d_sin_desenfoque" % (_turno + 1)))
	elif _orden[_turno] == "transparencias":
		# La camara vuelve a su sitio: la del desenfoque la ha movido, y
		# la referencia limpia se tomo desde el sitio original.
		_cam.look_at_from_position(Vector3(0, 0, 6), Vector3(0, 0, -10), Vector3.UP)
		# Se usa el grano porque no desplaza un solo pixel: cualquier
		# cambio del color medio es perdida de la escena, no del filtro.
		_post.activa("grano", true)
		return
	_post.activa(_orden[_turno], true)


func _foto(nombre: String) -> Image:
	var img := get_root().get_texture().get_image()
	img.save_png("%s/%s.png" % [SALIDA, nombre])
	return img


# Fraccion de pixeles que cambian de forma apreciable.
func _diferencia(a: Image, b: Image) -> float:
	var distintos := 0
	var total := 0
	for y in range(0, a.get_height(), 2):
		for x in range(0, a.get_width(), 2):
			total += 1
			var ca := a.get_pixel(x, y)
			var cb := b.get_pixel(x, y)
			if absf(ca.r - cb.r) + absf(ca.g - cb.g) + absf(ca.b - cb.b) > 0.02:
				distintos += 1
	return float(distintos) / maxf(float(total), 1.0)


func _media(img: Image) -> Color:
	var r := 0.0
	var g := 0.0
	var b := 0.0
	var n := 0
	for y in range(0, img.get_height(), 3):
		for x in range(0, img.get_width(), 3):
			var c := img.get_pixel(x, y)
			r += c.r
			g += c.g
			b += c.b
			n += 1
	return Color(r / n, g / n, b / n)


# Contraste local: cuanto se diferencian los pixeles contiguos. Un
# emborronado lo baja; es la forma de comprobar un desenfoque sin poder
# comparar dos imagenes tomadas desde el mismo sitio.
func _contraste(img: Image) -> float:
	var suma := 0.0
	var n := 0
	for y in range(0, img.get_height(), 3):
		for x in range(0, img.get_width() - 2, 3):
			var a := img.get_pixel(x, y)
			var b := img.get_pixel(x + 2, y)
			suma += absf(a.r - b.r) + absf(a.g - b.g) + absf(a.b - b.b)
			n += 1
	return suma / maxf(float(n), 1.0)
