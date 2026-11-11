extends SceneTree
# Comprueba que el ruido 3D tiene contenido, mirando las imagenes de
# origen: ImageTexture3D.get_data() devuelve vacio en esta version.
const Nubes = preload("res://scripts/CloudNoise.gd")

func _mide(nombre: String, r: FastNoiseLite, lado: int) -> void:
	var caps := r.get_image_3d(lado, lado, lado, false, true)
	if caps.is_empty():
		print("%s: SIN IMAGENES" % nombre)
		return
	var img: Image = caps[caps.size() / 2]
	var lo := 999.0
	var hi := -999.0
	var suma := 0.0
	var n := 0
	for y in img.get_height():
		for x in img.get_width():
			var v: float = img.get_pixel(x, y).r
			lo = minf(lo, v); hi = maxf(hi, v); suma += v; n += 1
	print("%-8s capas=%d %dx%d  min=%.3f max=%.3f media=%.3f  %s"
		% [nombre, caps.size(), img.get_width(), img.get_height(),
		lo, hi, suma / n, "OK" if hi - lo > 0.25 else "SIN CONTRASTE"])

func _initialize() -> void:
	var f := FastNoiseLite.new()
	f.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	f.seed = 1337; f.frequency = 0.032
	f.fractal_type = FastNoiseLite.FRACTAL_FBM
	f.fractal_octaves = 4; f.fractal_lacunarity = 2.1; f.fractal_gain = 0.5
	_mide("forma", f, 64)

	var d := FastNoiseLite.new()
	d.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	d.seed = 4242; d.frequency = 0.075
	d.fractal_type = FastNoiseLite.FRACTAL_FBM
	d.fractal_octaves = 3; d.fractal_lacunarity = 2.3; d.fractal_gain = 0.55
	_mide("detalle", d, 32)

	# Y que la textura se cree de verdad.
	var t = Nubes.shape_texture()
	print("textura de forma: ", "NULA" if t == null else "%dx%dx%d" % [t.get_width(), t.get_height(), t.get_depth()])
	quit()
