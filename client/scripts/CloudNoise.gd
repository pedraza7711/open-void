extends RefCounted
class_name CloudNoise

# ============================================================
#  TEXTURAS DE RUIDO PARA LAS NUBES VOLUMETRICAS
#
#  Aqui SI se puede usar FastNoiseLite. La restriccion de la funcion de
#  terreno -nada de ruido por tabla de hash- existe porque el servidor
#  la replica y cualquier divergencia hace aterrizar sobre una
#  superficie invisible. Las nubes no las replica nadie: son puramente
#  esteticas, asi que pueden usar el ruido que salga mas barato.
#
#  Y sale mucho mas barato: el marchado da decenas de pasos por pixel,
#  y cada uno con dos muestras de textura. Evaluar un fbm procedural en
#  ese bucle costaria un orden de magnitud mas.
#
#  Las texturas se generan UNA vez y se comparten entre todos los
#  planetas: son ruido, no dependen de la semilla del mundo. La
#  variedad entre planetas la pone la cobertura, que si es procedural
#  y lleva la semilla.
# ============================================================

# 64 celdas de lado. Subirlo mejora poco y multiplica el tiempo de
# generacion por el cubo.
const SHAPE_SIZE := 64
const DETAIL_SIZE := 32

static var _shape: ImageTexture3D = null
static var _detail: ImageTexture3D = null
# Las imagenes de la textura de forma, en la CPU: CruceNubes.gd muestrea la
# misma nube que se dibuja sin leer la textura de vuelta de la GPU (que en
# un banco sin ventana ni siquiera existe).
static var _shape_imgs: Array = []
static var _ultimas: Array = []


# Construye la textura DE FORMA SINCRONA.
#
# NoiseTexture3D genera en un hilo aparte y devuelve una textura vacia
# mientras tanto. El shader la muestreaba antes de tiempo, la densidad
# salia cero en todas partes y no se dibujaba una sola nube -y ademas el
# coste medido era enganosamente bajo, porque el marchado abandonaba en
# el primer paso. get_seamless_image_3d bloquea hasta tenerla.
static func _construye(ruido: FastNoiseLite, lado: int) -> ImageTexture3D:
	# SIN COSTURA de verdad. get_image_3d(..., false, true) no lo es (el
	# ultimo argumento es normalizar): cada repeticion de la textura
	# dejaba un corte recto, y desde el aire las nubes salian cruzadas por
	# lineas diagonales cada 1,5 km.
	var imagenes := ruido.get_seamless_image_3d(lado, lado, lado, false, 0.1, true)
	if imagenes == null or imagenes.is_empty():
		push_error("CloudNoise: get_seamless_image_3d no devolvio nada")
		return null
	_ultimas = imagenes
	var tex := ImageTexture3D.new()
	tex.create(imagenes[0].get_format(), lado, lado, lado, false, imagenes)
	return tex


# Ruido de FORMA: los cuerpos grandes de las nubes.
static func shape_texture() -> ImageTexture3D:
	if _shape != null:
		return _shape
	var ruido := FastNoiseLite.new()
	ruido.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	ruido.seed = 1337
	ruido.frequency = 0.032
	ruido.fractal_type = FastNoiseLite.FRACTAL_FBM
	ruido.fractal_octaves = 4
	ruido.fractal_lacunarity = 2.1
	ruido.fractal_gain = 0.5

	# Sin costura: la textura se repite por el mundo, y un borde visible
	# dibujaria una rejilla de cajas en el cielo.
	_shape = _construye(ruido, SHAPE_SIZE)
	_shape_imgs = _ultimas
	return _shape


static func shape_images() -> Array:
	if _shape == null:
		shape_texture()
	return _shape_imgs


# Ruido de DETALLE: deshilacha los bordes de lo que ya es nube.
static func detail_texture() -> ImageTexture3D:
	if _detail != null:
		return _detail
	var ruido := FastNoiseLite.new()
	ruido.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	ruido.seed = 4242
	ruido.frequency = 0.075
	ruido.fractal_type = FastNoiseLite.FRACTAL_FBM
	ruido.fractal_octaves = 3
	ruido.fractal_lacunarity = 2.3
	ruido.fractal_gain = 0.55

	_detail = _construye(ruido, DETAIL_SIZE)
	return _detail
