extends SceneTree

# Junta en una imagen lo que hay que poder comparar: el rotulo desde el
# aire y la MISMA bodega valorada en dos ciudades distintas.

var _paso := 0
var _dir := "user://shots"


func _process(_d: float) -> bool:
	_paso += 1
	if _paso == 1:
		var vp := get_root()
		vp.size = Vector2i(1180, 1180)
		var fondo := ColorRect.new()
		fondo.color = Color(0.06, 0.07, 0.09)
		fondo.set_anchors_preset(Control.PRESET_FULL_RECT)
		vp.add_child(fondo)

		_texto("Desde el aire ya se sabe qué es cada ciudad", 24, 26, 26, fondo)
		var aire := Image.load_from_file(_dir + "/06_ciudad_aire.png")
		aire.resize(1128, 634)
		_imagen(aire, 26, 66, fondo)

		_texto("La misma bodega, dos ciudades: 180 Feldespato, 60 Corindón, 95 Piroxeno",
			24, 26, 726, fondo)
		# Solo el panel, recortado de la captura de 900x620.
		var reg := Rect2i(455, 8, 430, 300)
		_imagen(Image.load_from_file(_dir + "/mercado_1.png").get_region(reg), 26, 766, fondo)
		_imagen(Image.load_from_file(_dir + "/mercado_2.png").get_region(reg), 620, 766, fondo)
		_texto("Feldespato a 14, Piroxeno a 35", 17, 30, 1090, fondo)
		_texto("Feldespato a 4, Piroxeno a 60", 17, 624, 1090, fondo)
		_texto("El mineral raro vale un 71 % más en el astillero; el común, un 71 % menos.",
			18, 26, 1130, fondo)
	if _paso == 20:
		get_root().get_texture().get_image().save_png(_dir + "/ciudades_comparacion.png")
		print("guardada ciudades_comparacion.png")
		return true
	return false


func _texto(t: String, tam: int, x: int, y: int, padre: Node) -> void:
	var l := Label.new()
	l.text = t
	l.position = Vector2(x, y)
	l.add_theme_font_size_override("font_size", tam)
	l.add_theme_color_override("font_color", Color(0.92, 0.94, 0.97))
	padre.add_child(l)


func _imagen(img: Image, x: int, y: int, padre: Node) -> void:
	var tr := TextureRect.new()
	tr.texture = ImageTexture.create_from_image(img)
	tr.position = Vector2(x, y)
	padre.add_child(tr)
