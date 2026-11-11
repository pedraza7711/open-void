extends SceneTree
# Imprime una fila de pixeles de una captura, sin pasar por la vista.
func _initialize() -> void:
	var img := Image.load_from_file(OS.get_environment("SRC"))
	var y := int(OS.get_environment("Y"))
	var x0 := int(OS.get_environment("X0"))
	var x1 := int(OS.get_environment("X1"))
	var line := ""
	for x in range(x0, x1):
		line += "%d " % int(img.get_pixel(x, y).r * 255.0)
	print(line)
	quit()
