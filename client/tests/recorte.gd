extends SceneTree
# Recorta y amplia una region de una captura para inspeccionarla.
func _initialize() -> void:
	var src: String = OS.get_environment("SRC")
	var dst: String = OS.get_environment("DST")
	var x := int(OS.get_environment("X"))
	var y := int(OS.get_environment("Y"))
	var w := int(OS.get_environment("W"))
	var h := int(OS.get_environment("H"))
	var img := Image.load_from_file(src)
	var cut := img.get_region(Rect2i(x, y, w, h))
	cut.resize(w * 4, h * 4, Image.INTERPOLATE_NEAREST)
	cut.save_png(dst)
	print("ok ", dst)
	quit()
