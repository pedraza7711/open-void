extends Node

# Carga todos los scripts de res://scripts/ y dice cuales no compilan.
#
#     Godot --headless --path client res://tests/compila_todo.tscn
#
# Sirve para cambios que tocan muchos archivos a la vez (por ejemplo, cablear
# los ajustes del mando con tools/ajustes_cablea.js): un error de sintaxis en
# un script que no se usa en el banco que se este mirando no saltaria si no.

func _ready() -> void:
	var malos: Array[String] = []
	var dir := DirAccess.open("res://scripts")
	var n := 0
	for f in dir.get_files():
		if not f.ends_with(".gd"):
			continue
		n += 1
		var s: Script = load("res://scripts/" + f)
		if s == null or not s.can_instantiate():
			malos.append(f)
	print("")
	print("%d scripts, %d no compilan" % [n, malos.size()])
	for m in malos:
		print("  MAL  " + m)
	get_tree().quit(1 if malos.size() > 0 else 0)
