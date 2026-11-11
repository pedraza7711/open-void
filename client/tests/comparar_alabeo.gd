extends SceneTree

# Junta las dos capturas en una sola imagen rotulada, que es lo que se
# puede mirar de un vistazo en un movil.

var _paso := 0
var _dir := "user://shots"


func _process(_d: float) -> bool:
	_paso += 1
	if _paso == 1:
		var vp := get_root()
		vp.size = Vector2i(1280, 2240)
		var fondo := ColorRect.new()
		fondo.color = Color(0.06, 0.07, 0.09)
		fondo.size = Vector2(1280, 2240)
		vp.add_child(fondo)
		_pon("vista_nivelada.png", 40, "Alas a nivel", fondo)
		_pon("vista_alabeo_izq.png", 790, "35 grados a la izquierda, SIN tocar los mandos", fondo)
		_pon("vista_alabeo_der.png", 1540, "55 grados a la derecha, tampoco se endereza", fondo)
	if _paso == 20:
		var img := get_root().get_texture().get_image()
		img.save_png(_dir + "/vista_comparacion.png")
		print("guardada vista_comparacion.png")
		return true
	return false


func _pon(archivo: String, y: int, texto: String, padre: Node) -> void:
	var et := Label.new()
	et.text = texto
	et.position = Vector2(24, y)
	et.add_theme_font_size_override("font_size", 30)
	et.add_theme_color_override("font_color", Color(1, 1, 1))
	padre.add_child(et)

	var tex := ImageTexture.create_from_image(Image.load_from_file(_dir + "/" + archivo))
	var tr := TextureRect.new()
	tr.texture = tex
	tr.position = Vector2(24, y + 46)
	tr.size = Vector2(1232, 693)
	tr.stretch_mode = TextureRect.STRETCH_SCALE
	padre.add_child(tr)
