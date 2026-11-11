extends SceneTree

# Compila los scripts que toca el vuelo realista (20/10/2026). Un script que
# no compila en Godot no da error hasta que se carga: este banco lo carga.
#
#     "E:/godot naves/Godot_v4.7.2-stable_win64.exe" --headless --path "E:/naves mmo/client" --script tests/compila_vuelo.gd

const SCRIPTS := [
	"res://scripts/IFCS.gd", "res://scripts/PrediccionVuelo.gd", "res://scripts/IFCSHud.gd",
	"res://scripts/VibracionCabina.gd", "res://scripts/ShipAudio.gd", "res://scripts/AvisosVuelo.gd",
	"res://scripts/MFDLienzo.gd", "res://scripts/HudLimpio.gd", "res://scripts/AyudaJuego.gd",
	"res://scripts/FlightControls.gd", "res://scripts/ShipController.gd",
]


func _initialize() -> void:
	var mal := 0
	for r in SCRIPTS:
		var s = load(r)
		if s == null or not (s is GDScript) or not (s as GDScript).can_instantiate():
			print("FALLA: ", r)
			mal += 1
		else:
			print("ok  ", r)
	print("TODO CORRECTO" if mal == 0 else "%d FALLAN" % mal)
	quit(1 if mal else 0)
