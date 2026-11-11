extends Node
## Primer autoload. En la beta el juego llega en dos paquetes (ver
## tools/publicar_beta.ps1): `codigo.pck`, que es el principal y cambia en
## cada publicacion, y `assets.pck`, con los modelos pesados, que cambia
## rara vez. El lanzador arranca con el de codigo y pasa la ruta del otro
## con `-- --assets=<ruta>`; aqui se monta antes de que nadie cargue nada.
##
## En el editor, o lanzando el juego a mano, no llega el argumento y no se
## hace nada: los assets ya estan en res://.

## Version publicada (la escribe el script de publicar). "dev" fuera de la beta.
var version: String = "dev"


func _init() -> void:
	var f := FileAccess.open("res://version.txt", FileAccess.READ)
	if f:
		version = f.get_as_text().strip_edges()
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--assets="):
			var ruta := arg.trim_prefix("--assets=")
			# replace_files = false: si un archivo esta en los dos paquetes,
			# manda el de codigo, que siempre es el mas reciente.
			if not ProjectSettings.load_resource_pack(ruta, false):
				push_error("[Paquetes] No se pudo montar " + ruta)
			else:
				print("[Paquetes] Montado ", ruta)
