extends RefCounted
class_name SpriteSuave

# ============================================================
#  SPRITES DE PARTICULA
#
#  Un QuadMesh sin textura es un CUADRADO. Con transparencia y sin
#  textura de alfa, un copo de nieve o una gota de espuma se dibujan
#  literalmente como recuadros blancos de borde recto: el fallo se ve
#  al instante en cuanto la particula ocupa mas de tres pixeles, y es
#  lo que separa "nieve" de "cuadraditos flotando".
#
#  Las texturas se generan aqui y se guardan una sola vez: son dos
#  imagenes de 32 y 16x64 pixeles, no vale la pena tenerlas como
#  archivos en disco ni construirlas por cada capa de particulas.
# ============================================================

static var _punto: ImageTexture = null
static var _estria: ImageTexture = null


# Disco con caida suave hacia el borde. Para copos y gotas de espuma.
static func punto() -> ImageTexture:
	if _punto != null:
		return _punto
	var n := 32
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	var c := (float(n) - 1.0) * 0.5
	for y in range(n):
		for x in range(n):
			var d := Vector2(float(x) - c, float(y) - c).length() / c
			# Nucleo ancho y caida corta. Con un nucleo estrecho y la
			# caida al cuadrado los copos quedaban tan tenues que la
			# nevada desaparecia: se paso de cuadrados a nada.
			var a := clampf(1.0 - smoothstep(0.30, 1.0, d), 0.0, 1.0)
			img.set_pixel(x, y, Color(1.0, 1.0, 1.0, a))
	_punto = ImageTexture.create_from_image(img)
	return _punto


# Estria alargada, con las puntas desvanecidas. Para arena arrastrada y
# lluvia. Sin las puntas suaves, una estria es un palo con dos extremos
# cortados a escuadra.
static func estria() -> ImageTexture:
	if _estria != null:
		return _estria
	var w := 16
	var h := 64
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	var cx := (float(w) - 1.0) * 0.5
	for y in range(h):
		var t := float(y) / float(h - 1)
		# Punta delantera mas afilada que la trasera: una estria tiene
		# sentido de la marcha.
		var largo := smoothstep(0.0, 0.22, t) * (1.0 - smoothstep(0.72, 1.0, t))
		for x in range(w):
			var d := absf(float(x) - cx) / cx
			var ancho := 1.0 - smoothstep(0.15, 1.0, d)
			img.set_pixel(x, y, Color(1.0, 1.0, 1.0, clampf(largo * ancho, 0.0, 1.0)))
	_estria = ImageTexture.create_from_image(img)
	return _estria
