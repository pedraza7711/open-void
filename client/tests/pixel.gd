extends SceneTree
func _initialize() -> void:
	var img := Image.load_from_file(OS.get_environment("SRC"))
	for pt in [[200,300],[840,300],[640,600],[430,470],[640,60]]:
		var c := img.get_pixel(pt[0], pt[1])
		print("(%4d,%3d) sRGB %.3f %.3f %.3f" % [pt[0], pt[1], c.r, c.g, c.b])
	quit()
