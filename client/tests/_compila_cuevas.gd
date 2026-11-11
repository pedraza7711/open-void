extends SceneTree
func _initialize() -> void:
	for r in ["res://scripts/Tolmo.gd", "res://scripts/CuevasPlaneta.gd", "res://scripts/PilotFPSController.gd",
			"res://scripts/LuzSitio.gd", "res://scripts/ShipController.gd", "res://scripts/NetworkManager.gd"]:
		var s = load(r)
		print(("OK " if s != null and s.can_instantiate() else "MAL ") + r)
	quit(0)
