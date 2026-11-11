extends SceneTree
func _initialize() -> void:
	for r in ["res://scripts/ShipController.gd", "res://scripts/EstelaAgua.gd", "res://scripts/RompienteCosta.gd", "res://scripts/SalpicaduraAgua.gd", "res://scripts/AmbientePlaneta.gd", "res://scripts/SonidoAmbiente.gd", "res://scripts/ReaccionesSuelo.gd", "res://scripts/CameraOrbit.gd", "res://scripts/VibracionCabina.gd"]:
		var s = load(r)
		print(r, " -> ", "OK" if s != null and s.can_instantiate() else "FALLO")
	quit()
