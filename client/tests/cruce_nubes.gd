extends SceneTree
# CruceNubes: dentro de la losa de nubes hay nube en una parte, fuera nada.
const SRC := "extends Node3D
var terrain_seed := 19.4
var planet_type := \"terrestrial\"
func nubes_base() -> float:
	return 21900.0
func nubes_techo() -> float:
	return 22560.0
"
func _initialize() -> void:
	var g := GDScript.new()
	g.source_code = SRC
	g.reload()
	var pl = g.new()
	var c = load("res://scripts/CruceNubes.gd").new()
	var dentro := 0
	var fuera := 0
	var n := 4000
	for i in range(n):
		var z := 1.0 - 2.0 * (float(i) + 0.5) / float(n)
		var rr := sqrt(maxf(0.0, 1.0 - z * z))
		var a := float(i) * 2.399963
		var d := Vector3(rr * cos(a), z, rr * sin(a))
		if c.densidad(d * 22200.0, pl) > 0.04:
			dentro += 1
		if c.densidad(d * 21500.0, pl) > 0.0 or c.densidad(d * 23000.0, pl) > 0.0:
			fuera += 1
	print("en la capa con nube: %.1f %%   fuera de la capa con nube: %d" % [100.0 * dentro / n, fuera])
	quit()
