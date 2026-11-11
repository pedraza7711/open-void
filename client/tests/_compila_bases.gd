extends SceneTree
# Que los scripts de las bases del desierto a pie compilan (sin abrir el juego):
#     godot --headless --path client -s res://tests/_compila_bases.gd
func _initialize() -> void:
	for r in ["res://scripts/ArmaMano.gd", "res://scripts/fps/ViewModel.gd", "res://scripts/fps/Mirilla.gd",
			"res://scripts/GuardiasBase.gd", "res://scripts/ArmaSuperficie.gd", "res://scripts/HangarInterior.gd",
			"res://scripts/EstacionSesion.gd", "res://scripts/NetworkManager.gd", "res://scripts/BaseDesierto.gd",
			"res://scripts/EstacionAbandonada.gd", "res://scripts/MainManager.gd", "res://scripts/fps/Reticula.gd",
			"res://scripts/fps/Balistica.gd", "res://scripts/PilotFPSController.gd"]:
		var s = load(r)
		print("CARGA ", r, " ", "OK" if s != null and s.can_instantiate() else "MAL")
	quit(0)
