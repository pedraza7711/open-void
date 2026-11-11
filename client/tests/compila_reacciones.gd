extends SceneTree
func _initialize() -> void:
	for r in ["res://scripts/ShipController.gd", "res://scripts/PilotoAPie.gd", "res://scripts/PilotFPSController.gd", "res://scripts/SonidoAmbiente.gd", "res://scripts/ReaccionesSuelo.gd", "res://scripts/AmbientePlaneta.gd", "res://scripts/PlanetSurface.gd", "res://scripts/HangarInterior.gd", "res://scripts/ModoAPie.gd"]:
		var s = load(r)
		print(r, " -> ", "OK" if s != null and s.can_instantiate() else "FALLO")
	quit()
