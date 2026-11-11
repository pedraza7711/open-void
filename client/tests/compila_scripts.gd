extends SceneTree
# Carga los scripts tocados y dice si compilan (con los autoloads del proyecto).
#   godot --headless --path client -s res://tests/compila_scripts.gd
func _initialize() -> void:
	var fallos := 0
	for n in ["ShipController", "HangarInterior", "CiudadMetro", "ModoAPie", "NetworkManager",
			"PilotFPSController", "NaveInterior", "PilotoSentado", "MainManager"]:
		var s := load("res://scripts/%s.gd" % n) as GDScript
		var ok := s != null and s.can_instantiate()
		if not ok:
			fallos += 1
		print(("OK   " if ok else "MAL  ") + n)
	print("TODO CORRECTO" if fallos == 0 else "%d FALLOS" % fallos)
	quit(0 if fallos == 0 else 1)
