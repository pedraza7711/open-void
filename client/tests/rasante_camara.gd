extends SceneTree
# VibracionCabina.rasante: sube volando bajo y rapido, nada alto o despacio.
const SRC := "extends Node
var is_landed := false
var motores_on := true
var is_in_atmosphere := true
var current_speed := 0.0
var hull_hp := 100.0
var altitude := 0
"
func _initialize() -> void:
	var g := GDScript.new()
	g.source_code = SRC
	g.reload()
	for caso in [[10, 220.0], [10, 60.0], [200, 220.0], [40, 220.0]]:
		var n = g.new()
		n.altitude = caso[0]
		n.current_speed = caso[1]
		var v = load("res://scripts/VibracionCabina.gd").new()
		for i in range(300):
			v.actualiza(1.0 / 60.0, n, false)
		print("altura %d m  velocidad %d  ->  rasante %.2f  intensidad %.2f  fov +%.1f" % [caso[0], int(caso[1]), v.rasante, v.intensidad, 7.0 * v.rasante])
	quit()
