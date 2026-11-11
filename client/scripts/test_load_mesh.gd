@tool
extends SceneTree

func _init():
	print("=== PROBANDO CARGA DE GLTFDocument RUNTIME EN GODOT ===")
	var glb_path = "res://previews/base.glb"
	var abs_path = ProjectSettings.globalize_path(glb_path)
	print("Ruta absoluta del GLB: ", abs_path)
	
	var doc = GLTFDocument.new()
	var state = GLTFState.new()
	var err = doc.append_from_file(abs_path, state)
	print("append_from_file error code = ", err)
	if err == OK:
		var node = doc.generate_scene(state)
		print("¡Nave GLTF generada con ÉXITO! Nodo: ", node.name, " (", node.get_class(), ")")
		for child in node.get_children():
			print(" - Hijo 3D: ", child.name, " (", child.get_class(), ")")
	else:
		print("ERROR al cargar con GLTFDocument code: ", err)
	quit()
