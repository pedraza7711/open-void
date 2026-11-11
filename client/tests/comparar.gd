extends SceneTree
# Compara dos capturas en los mismos puntos.
func _initialize() -> void:
	var a := Image.load_from_file(OS.get_environment("A"))
	var b := Image.load_from_file(OS.get_environment("B"))
	print("punto            antes              ahora")
	for pt in [[640,360],[640,120],[420,360],[880,600],[640,620]]:
		var ca := a.get_pixel(pt[0], pt[1])
		var cb := b.get_pixel(pt[0], pt[1])
		print("(%4d,%3d)  %.3f %.3f %.3f   %.3f %.3f %.3f"
			% [pt[0], pt[1], ca.r, ca.g, ca.b, cb.r, cb.g, cb.b])
	quit()
