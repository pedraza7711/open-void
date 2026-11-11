extends SceneTree
func _initialize() -> void:
	var img := Image.load_from_file(OS.get_environment("SRC"))
	for y in [335, 345, 355, 365]:
		var c := img.get_pixel(500, y)
		print("y=%d  %.3f %.3f %.3f" % [y, c.r, c.g, c.b])
	quit()
