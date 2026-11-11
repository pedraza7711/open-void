@tool
extends EditorScenePostImport
## Script de importación para freelancer_max.glb.
## Al importar un glTF, Godot añade a cada animación una pista de un solo fotograma para cada
## pieza que se anima en otras animaciones. Eso hace que abrir el cajón cierre la taquilla o que
## bajar la rampa recoja el tren. Este script borra esas pistas, así cada animación mueve solo
## sus piezas y se pueden combinar.
## Uso: en el panel Importar del .glb, Import Script → este archivo, y luego Reimportar.


func _post_import(escena: Node) -> Object:
	for ap in escena.find_children("*", "AnimationPlayer", true, false):
		for nombre in ap.get_animation_list():
			var anim: Animation = ap.get_animation(nombre)
			for i in range(anim.get_track_count() - 1, -1, -1):
				if anim.track_get_key_count(i) <= 1:
					anim.remove_track(i)
	return escena
