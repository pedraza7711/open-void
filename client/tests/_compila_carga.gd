extends SceneTree
func _initialize() -> void:
	for r in ["res://scripts/CargaAPie.gd", "res://scripts/Bodega.gd", "res://scripts/BodegaReglas.gd",
			"res://scripts/CajasModelos.gd", "res://scripts/PuestosCarga.gd", "res://scripts/HangarInterior.gd",
			"res://scripts/NetworkManager.gd", "res://scripts/DecoNave.gd", "res://scripts/PilotFPSController.gd",
			"res://scripts/AtmosphereRadar.gd", "res://scripts/NaveInterior.gd", "res://scripts/ModelosNave.gd", "res://scripts/ContratosPanel.gd", "res://scripts/SeguimientoContrato.gd", "res://scripts/MainManager.gd"]:
		var s = load(r)
		print("CARGA ", r, " ", "OK" if s != null and s.can_instantiate() else "MAL")
	quit(0)
