extends SceneTree
func _initialize() -> void:
	for r in ["res://scripts/TorreControl.gd", "res://scripts/PasilloAproximacion.gd", "res://scripts/HudCristal.gd", "res://scripts/InstrumentosSonoros.gd", "res://scripts/SeguimientoContrato.gd", "res://scripts/IANave.gd", "res://scripts/MainManager.gd", "res://scripts/NetworkManager.gd", "res://scripts/SalpicaduraAgua.gd", "res://scripts/MapaMovil.gd", "res://scripts/MFDLienzo.gd", "res://scripts/CameraOrbit.gd", "res://scripts/ShipController.gd"]:
		var s = load(r)
		print(r, " -> ", "OK" if s != null and s.can_instantiate() else "MAL")
	var i = load("res://scripts/InstrumentosSonoros.gd").new()
	get_root().add_child(i)
	await process_frame
	for k in i._cantos: print("canto ", k, " ", i._cantos[k] != null and i._cantos[k].get_length() > 0.2)
	quit()
