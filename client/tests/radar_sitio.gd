extends SceneTree

# ¿Donde acaba el radar en pantalla? Se carga la escena real y se mide
# su rectangulo, en vez de suponer que la colocacion es correcta.

var _pasos := 0

func _process(_d: float) -> bool:
	_pasos += 1
	if _pasos == 1:
		var escena: PackedScene = load("res://scenes/Main.tscn")
		get_root().add_child(escena.instantiate())
		return false
	if _pasos < 8:
		return false

	var vp := get_root()
	print("viewport: ", vp.size)
	var radar := vp.find_child("RadarAtmosferico", true, false)
	if radar == null:
		print("FALLA: el nodo del radar no existe")
		return true

	var r: Rect2 = radar.get_global_rect()
	print("radar: pos=", r.position, "  tam=", r.size, "  visible=", radar.visible)

	var dentro := r.position.x >= 0 and r.position.y >= 0 \
		and r.position.x + r.size.x <= float(vp.size.x) \
		and r.position.y + r.size.y <= float(vp.size.y)
	if dentro:
		print("PASA: el radar cae entero dentro de la pantalla")
	else:
		print("FALLA: el radar cae FUERA de la pantalla (viewport 0,0 - %d,%d)"
			% [vp.size.x, vp.size.y])
	return true
