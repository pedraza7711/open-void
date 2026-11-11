extends RefCounted

# ============================================================
#  CERRAR EL JUEGO SIN AUDIO VIVO
#
#  Godot se caia a veces al cerrar (0xC0000005) si quedaban reproductores
#  sonando con su stream: el hilo de audio mezclaba lo que el motor ya estaba
#  liberando. Lo destapo el banco de la radio (radio_en_juego, 2 de cada 10).
#  Antes de salir se para y se suelta todo el audio y se dejan pasar dos
#  fotogramas. Lo usan el boton Salir, el de la pantalla de entrada y el
#  cierre de la ventana (NetworkManager, que es autoload).
# ============================================================


static func silencia(raiz: Node) -> void:
	if raiz == null:
		return
	var todos: Array = raiz.find_children("*", "AudioStreamPlayer", true, false)
	todos.append_array(raiz.find_children("*", "AudioStreamPlayer2D", true, false))
	todos.append_array(raiz.find_children("*", "AudioStreamPlayer3D", true, false))
	for a in todos:
		a.stop()
		a.stream = null


static func cierra(arbol: SceneTree, codigo: int = 0) -> void:
	silencia(arbol.root)
	await arbol.process_frame
	await arbol.process_frame
	arbol.quit(codigo)
