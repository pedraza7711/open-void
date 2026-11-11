extends SceneTree
func _initialize() -> void:
	var img := Image.load_from_file(OS.get_environment("SRC"))
	for pt in [[200,150],[640,360],[1100,600]]:
		var c := img.get_pixel(pt[0], pt[1])
		print("(%d,%d) = %.3f %.3f %.3f" % [pt[0], pt[1], c.r, c.g, c.b])
	quit()
