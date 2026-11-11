extends SceneTree
# Carga los scripts que tocan los hitos y las señales: si alguno no compila, lo dice.
func _initialize() -> void:
	var malos := 0
	for r in ["res://scripts/MFDLienzo.gd", "res://scripts/PantallaSpeeder.gd", "res://scripts/PantallaSpeederLienzo.gd",
			"res://scripts/AtmosphereRadar.gd", "res://scripts/Senales.gd", "res://scripts/HitosPlaneta.gd",
			"res://scripts/PuebloDesierto.gd", "res://scripts/PlanetSurface.gd", "res://scripts/RodajeRender.gd", "res://scripts/AvisosVuelo.gd"]:
		var s = load(r)
		if s == null or not (s as GDScript).can_instantiate():
			print("MAL no compila ", r)
			malos += 1
	print("OK compilan" if malos == 0 else "MAL")
	quit(malos)
