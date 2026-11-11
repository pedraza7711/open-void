extends SceneTree
# ¿Cuanto cuesta generar el ruido 3D? La generacion "sin costura" de
# Godot mezcla varias copias del volumen y es mucho mas cara de lo que
# parece; conviene medirlo antes de meterlo en el arranque del juego.
func _initialize() -> void:
	for caso in [[32, false], [32, true], [64, false]]:
		var lado: int = caso[0]
		var costura: bool = caso[1]
		var r := FastNoiseLite.new()
		r.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
		r.frequency = 0.032
		r.fractal_type = FastNoiseLite.FRACTAL_FBM
		r.fractal_octaves = 4
		var t0 := Time.get_ticks_msec()
		var im = r.get_image_3d(lado, lado, lado, false, costura)
		var ms := Time.get_ticks_msec() - t0
		print("lado=%d  sin_costura=%s  ->  %d ms  (%d capas)"
			% [lado, str(costura), ms, im.size() if im else -1])
	quit()
