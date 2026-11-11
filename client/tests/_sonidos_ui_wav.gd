extends SceneTree

# Guarda los sonidos de la interfaz (SonidosUI.gd) como WAV para oirlos.
#     SALIDA=<carpeta> godot --headless --path client --script tests/_sonidos_ui_wav.gd

func _initialize() -> void:
	var S = load("res://scripts/SonidosUI.gd")
	var dir := OS.get_environment("SALIDA")
	S._tono_clic().save_to_wav(dir.path_join("ui_clic.wav"))
	S._tono_roce().save_to_wav(dir.path_join("ui_roce_al_pasar.wav"))
	S._tono_abre().save_to_wav(dir.path_join("ui_abre_panel.wav"))
	print("TODO CORRECTO")
	quit(0)
