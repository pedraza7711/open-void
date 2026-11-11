extends RefCounted

# FOTOS PARA ENSENAR (PRESUMIR=1 en los bancos que lo usan)
#
# Los bancos fotografian lo que comprueban, con el HUD, los subtitulos y los
# avisos encima. Con PRESUMIR=1 se quitan todas las capas 2D antes de cada
# foto, para que la imagen sirva de captura del juego.

static func activo() -> bool:
	return OS.get_environment("PRESUMIR") != ""


# Esconde todo lo 2D de la pantalla: HUD, subtitulos de la IA y la torre,
# avisos, menus. Lo que se pinta en un SubViewport (las pantallas de la
# cabina) no se toca: es parte de la escena.
static func oculta_hud(arbol: SceneTree) -> void:
	var raiz := arbol.get_root()
	for c in raiz.find_children("*", "CanvasLayer", true, false):
		if c.get_viewport() == raiz:
			(c as CanvasLayer).visible = false
	for c in raiz.find_children("*", "Control", true, false):
		if c.get_viewport() == raiz and (c.get_parent() is CanvasLayer or not (c.get_parent() is CanvasItem)):
			(c as Control).visible = false
