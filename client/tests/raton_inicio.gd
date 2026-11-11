extends SceneTree

# RATON AL ARRANCAR Y BOTON DE SALIR: abre Main.tscn (sin servidor), comprueba
# que con el login delante el cursor esta libre y que el boton de salir se ve;
# luego simula el login y comprueba que el raton vuelve a capturarse y que el
# boton se esconde.
#
#   godot --path client --script tests/raton_inicio.gd
#
# NECESITA VENTANA. Las capturas salen en SALIDA (o user://raton).

var fallos := 0
var _dir := ""


func comprueba(n: String, c: bool, d: String = "") -> void:
	if not c:
		fallos += 1
	print("  ", "OK  " if c else "MAL ", " ", n, "   ", d)


func _initialize() -> void:
	_dir = OS.get_environment("SALIDA")
	if _dir == "":
		_dir = ProjectSettings.globalize_path("user://raton")
	DirAccess.make_dir_recursive_absolute(_dir)
	_arranca.call_deferred()


func _foto(nombre: String) -> void:
	await process_frame
	await process_frame
	get_root().get_texture().get_image().save_png(_dir.path_join(nombre + ".png"))


func _arranca() -> void:
	change_scene_to_file("res://scenes/Main.tscn")
	for i in 30:
		await process_frame
	var main := current_scene
	var login := main.find_child("LoginPanel", true, false)
	comprueba("sale el login", login != null)
	comprueba("con el login el raton esta libre", Input.mouse_mode == Input.MOUSE_MODE_VISIBLE)
	var fc := main.get_node_or_null("FlightControls")
	comprueba("los mandos lo saben", fc != null and not fc.mouse_captured)
	await _foto("raton_1_login")

	# Entrar como si el servidor hubiera aceptado.
	get_root().get_node("NetworkManager").auth_success.emit("Prueba", "x")
	await create_timer(1.0).timeout
	comprueba("al entrar se captura el raton", Input.mouse_mode == Input.MOUSE_MODE_CAPTURED)

	# Tab: cursor libre y aparece el boton de salir.
	fc._set_capture(false)
	for i in 5:
		await process_frame
	var boton: Button = null
	for n in main.get_children():
		if n.get_script() and str(n.get_script().resource_path).ends_with("BotonSalir.gd"):
			boton = n._boton
	comprueba("con el cursor suelto se ve el boton de salir", boton != null and boton.visible)
	boton.pressed.emit()
	await _foto("raton_2_salir")
	fc._set_capture(true)
	for i in 3:
		await process_frame
	print("RESULTADO: ", "todo bien" if fallos == 0 else str(fallos) + " fallos")
	quit(fallos)
