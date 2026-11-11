extends SceneTree

# ¿SE VE la niebla del bioma con la luz del juego?
#
#     "E:/godot naves/Godot_v4.7.2-stable_win64.exe" \
#         --path "E:/naves mmo/client" --script tests/ambiente_niebla.gd
#
# (necesita ventana: hace capturas)
#
# Este banco existe por un fallo concreto. Las densidades de la niebla
# se ajustaron mirando fotos de un banco que copiaba las luces del juego
# en color y energia... pero NO en `light_volumetric_fog_energy`, que es
# un parametro aparte y que Main.tscn baja a 0.5 en la estrella y a 0.3
# en el contraluz. El banco iluminaba la niebla al doble que la partida:
# alli se veia perfecta y en el juego no aparecia.
#
# Mirar una foto no lo habria cazado nunca, porque la foto estaba bien.
#
# LO QUE ESTE BANCO GARANTIZA, y lo que NO:
#
#   SI: que el FogVolume del bioma se dibuja con la iluminacion exacta
#       del juego, y que tiñe la imagen hacia el color de su bioma. Caza
#       que alguien apague volumetric_fog_enabled, que la caja se quede
#       fuera del alcance, o que la paleta se vuelva gris.
#
#   NO: si la niebla es lo bastante DENSA para verse jugando. Se ha
#       comprobado: con la densidad vieja -la que en la partida no se
#       veia- este banco da practicamente el mismo numero, porque aqui
#       la camara mira a lo largo de 400 u de niebla contra un plano y
#       hasta una capa fina satura. La densidad se sigue ajustando
#       mirando fotos de tests/planet_shots.gd con AMBIENTE=1.

const Ambiente = preload("res://scripts/AmbientePlaneta.gd")

# Cuanto tiene que cambiar la imagen, en distancia RGB media. Por debajo
# de 0.02 el cambio esta al nivel del ruido del tonemapper.
const CAMBIO_MINIMO := 0.05

var _cam: Camera3D
var _ambiente: Node3D
var _paso := 0
var _espera := 0
var _medidas: Array = []
var _casos: Array = []
var fallos := 0


func _initialize() -> void:
	var vp := get_root()
	vp.size = Vector2i(640, 400)

	var mundo := Node3D.new()
	vp.add_child(mundo)

	# --- Luces, COPIADAS de scenes/Main.tscn, incluida su aportacion a
	#     la niebla volumetrica, que es justo lo que se paso por alto.
	var star := DirectionalLight3D.new()
	star.light_color = Color(1.0, 0.96, 0.89)
	star.light_energy = 2.6
	star.light_specular = 1.2
	star.light_volumetric_fog_energy = 0.5
	mundo.add_child(star)
	star.rotation_degrees = Vector3(-42.0, 20.0, 0.0)

	var fill := DirectionalLight3D.new()
	fill.light_color = Color(0.34, 0.40, 0.52)
	fill.light_energy = 0.30
	fill.light_specular = 0.3
	fill.light_volumetric_fog_energy = 1.0
	mundo.add_child(fill)
	fill.rotation_degrees = Vector3(45.0, 210.0, 0.0)

	var rim := DirectionalLight3D.new()
	rim.light_color = Color(0.48, 0.64, 0.86)
	rim.light_energy = 0.55
	rim.light_specular = 0.8
	rim.light_volumetric_fog_energy = 0.3
	mundo.add_child(rim)
	rim.rotation_degrees = Vector3(-20.0, 120.0, 0.0)

	# --- Entorno, tambien el de Main.tscn ---
	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	# Cielo CLARO, no el negro del espacio. Contra un fondo negro
	# cualquier niebla domina, por fina que sea: la primera version de
	# este banco daba el mismo numero con la densidad buena y con la que
	# no se veia en el juego. Lo que hay que reproducir es la niebla
	# compitiendo con un cielo iluminado.
	e.background_color = Color(0.34, 0.48, 0.72)
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.22, 0.235, 0.27)
	e.ambient_light_energy = 0.24
	e.tonemap_mode = Environment.TONE_MAPPER_ACES
	e.tonemap_white = 6.0
	e.volumetric_fog_enabled = true
	e.volumetric_fog_density = 0.0006
	e.volumetric_fog_albedo = Color(0.35, 0.52, 0.85)
	e.volumetric_fog_emission = Color(0.02, 0.06, 0.16)
	e.volumetric_fog_emission_energy = 0.05
	e.volumetric_fog_anisotropy = 0.82
	e.volumetric_fog_length = 260.0
	e.volumetric_fog_detail_spread = 2.0
	env.environment = e
	mundo.add_child(env)

	# --- Suelo gris neutro ---
	# Neutro a proposito: sobre un suelo ya blanco no se podria
	# distinguir la niebla blanca del propio suelo.
	var suelo := MeshInstance3D.new()
	var plano := PlaneMesh.new()
	plano.size = Vector2(1200.0, 1200.0)
	suelo.mesh = plano
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.32, 0.32, 0.34)
	suelo.material_override = m
	mundo.add_child(suelo)

	_cam = Camera3D.new()
	_cam.fov = 70.0
	_cam.far = 4000.0
	mundo.add_child(_cam)
	# Rasante, mirando al horizonte: es donde se acumula camino optico.
	_cam.look_at_from_position(Vector3(0.0, 30.0, 0.0),
		Vector3(0.0, 22.0, -400.0), Vector3.UP)

	_ambiente = Ambiente.new()
	mundo.add_child(_ambiente)

	_casos = [
		{"nombre": "seco", "pesos": {}},
		{"nombre": "nieve", "pesos": {"nieve": 1.0, "desierto": 0.0, "agua": 0.0, "roca": 0.0, "verde": 0.0}},
		{"nombre": "desierto", "pesos": {"nieve": 0.0, "desierto": 1.0, "agua": 0.0, "roca": 0.0, "verde": 0.0}},
	]


func _process(_delta: float) -> bool:
	if _paso >= _casos.size():
		_juzga()
		return true

	var caso: Dictionary = _casos[_paso]
	if caso["pesos"].is_empty():
		_ambiente.apaga()
	else:
		_ambiente.set_ambiente(caso["pesos"], 30.0, Vector3.UP, false, true)

	# La niebla volumetrica REPROYECTA el fotograma anterior: hacen falta
	# unos cuantos para que se llene. Con dos, la medida sale a medias.
	_espera += 1
	if _espera < 40:
		return false
	_espera = 0

	var img := get_root().get_texture().get_image()
	_medidas.append({"nombre": caso["nombre"], "color": _media(img)})
	_paso += 1
	return false


func _media(img: Image) -> Color:
	var r := 0.0
	var g := 0.0
	var b := 0.0
	var n := 0
	# Solo la MITAD SUPERIOR: abajo manda el suelo, que no cambia con la
	# niebla tanto como el aire que hay sobre el horizonte.
	for y in range(0, int(img.get_height() * 0.5), 3):
		for x in range(0, img.get_width(), 3):
			var c := img.get_pixel(x, y)
			r += c.r
			g += c.g
			b += c.b
			n += 1
	return Color(r / n, g / n, b / n)


# Color normalizado: el matiz sin el brillo.
func _croma(c: Color) -> Vector3:
	var v := Vector3(c.r, c.g, c.b)
	return v.normalized() if v.length_squared() > 0.000001 else Vector3.ZERO


func _juzga() -> void:
	var seco: Color = _medidas[0]["color"]
	print("")
	print("  %-9s R=%.3f G=%.3f B=%.3f" % ["seco", seco.r, seco.g, seco.b])

	for i in range(1, _medidas.size()):
		var m: Dictionary = _medidas[i]
		var c: Color = m["color"]
		var d := Vector3(c.r - seco.r, c.g - seco.g, c.b - seco.b).length()
		var nombre := str(m["nombre"])
		print("  %-9s R=%.3f G=%.3f B=%.3f   cambio %.3f" % [nombre, c.r, c.g, c.b, d])
		if d < CAMBIO_MINIMO:
			fallos += 1
			print("       MAL  la niebla de %s no cambia la imagen (%.3f < %.3f)" % [
				nombre, d, CAMBIO_MINIMO])
			continue

		# Y no basta con que cambie: el resultado tiene que PARECERSE mas
		# al color del bioma de lo que se parecia la imagen seca. Una
		# niebla gris que solo sube el brillo no da sensacion de nada.
		#
		# Se compara la CROMATICIDAD -el color normalizado-, no el color
		# a secas: asi la prueba no depende de lo claro que sea el
		# cielo. Y no se compara la DIRECCION del cambio, que fue el
		# primer intento: sobre un cielo azul el cambio va del azul al
		# color de la niebla, que no apunta al color de la niebla.
		var meta := _croma(Ambiente.PALETA[nombre]["niebla"])
		var antes := _croma(seco).dot(meta)
		var ahora := _croma(c).dot(meta)
		if ahora < antes + 0.05:
			fallos += 1
			print("       MAL  no se acerca al color de %s (%.2f -> %.2f)" % [
				nombre, antes, ahora])
		else:
			print("       OK   se acerca al color de %s (%.2f -> %.2f)" % [
				nombre, antes, ahora])

	print("")
	print("TODO CORRECTO" if fallos == 0 else "%d FALLOS" % fallos)
	quit(0 if fallos == 0 else 1)
