extends SceneTree

# La pantalla de muerte, sin tener que dejarse matar. Se disparan las
# mismas señales que emite NetworkManager al llegar los mensajes del
# servidor, asi que lo que se ve es lo que se vera jugando.

var _paso := 0
var _pantalla: Control


func _process(_d: float) -> bool:
	_paso += 1
	if _paso == 1:
		var vp := get_root()
		vp.size = Vector2i(1280, 720)
		var fondo := ColorRect.new()
		fondo.color = Color(0.05, 0.06, 0.10)
		fondo.set_anchors_preset(Control.PRESET_FULL_RECT)
		vp.add_child(fondo)
		_pantalla = load("res://scripts/DeathScreen.gd").new()
		vp.add_child(_pantalla)
		return false

	if _paso == 5:
		var nm := get_root().get_node_or_null("NetworkManager")
		if nm == null:
			print("no hay NetworkManager")
			return true
		nm.emit_signal("you_died", {
			"killerName": "Piloto_player_2", "killerId": "player_2", "seconds": 8,
		})
		return false

	if _paso == 40:
		get_root().get_texture().get_image().save_png("user://shots/muerte.png")
		print("guardada muerte.png")
		return true
	return false
