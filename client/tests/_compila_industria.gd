extends SceneTree
# Que los scripts del taller, el gremio y el mercado compilan (sin abrir el juego):
#     godot --headless --path client -s res://tests/_compila_industria.gd
func _initialize() -> void:
	for r in ["res://scripts/TallerPanel.gd", "res://scripts/IndustriaCiudad.gd", "res://scripts/CityMarket.gd",
			"res://scripts/AlmacenPanel.gd", "res://scripts/HangarInterior.gd", "res://scripts/ProspeccionSpeeder.gd",
			"res://scripts/NetworkManager.gd", "res://scripts/MainManager.gd", "res://scripts/DecoModo.gd",
			"res://scripts/DecoNave.gd", "res://scripts/DetectorYacimientos.gd", "res://scripts/AyudaJuego.gd", "res://scripts/ArmeriaCiudad.gd"]:
		var s = load(r)
		print("CARGA ", r, " ", "OK" if s != null and s.can_instantiate() else "MAL")
	quit(0)
