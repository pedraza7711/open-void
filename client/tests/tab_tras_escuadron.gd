extends SceneTree

# TAB SIGUE SOLTANDO EL RATON TRAS ABRIR Y CERRAR EL PANEL F6
#
#     "E:/godot naves/Godot_v4.7.2-stable_win64.exe" --headless --path "E:/naves mmo/client" \
#         --script tests/tab_tras_escuadron.gd
#
# Se abre el panel de escuadron y amigos, se pulsa en el campo de nombre, se
# cierra (con F6 y con Esc) y TAB tiene que seguir llegando a FlightControls.

var fallos := 0


func comprueba(n: String, c: bool, d: String = "") -> void:
	if not c:
		fallos += 1
	print("  %s  %s%s" % ["OK " if c else "MAL", n, ("   " + d) if d != "" else ""])


func _initialize() -> void:
	_ejecuta.call_deferred()


func _frames(n: int) -> void:
	for i in range(n):
		await process_frame


func _tecla(k: Key) -> void:
	var e := InputEventKey.new()
	e.keycode = k
	e.pressed = true
	get_root().push_input(e)
	var s := e.duplicate()
	s.pressed = false
	get_root().push_input(s)


func _clic(c: Control) -> void:
	var p := c.get_global_rect().get_center()
	for pulsado in [true, false]:
		var e := InputEventMouseButton.new()
		e.button_index = MOUSE_BUTTON_LEFT
		e.pressed = pulsado
		e.position = p
		e.global_position = p
		get_root().push_input(e)


func _ejecuta() -> void:
	var fc = load("res://scripts/FlightControls.gd").new()
	get_root().add_child(fc)
	var esc = load("res://scripts/Escuadron.gd").new()
	get_root().add_child(esc)
	await _frames(3)

	for cierre in [KEY_F6, KEY_ESCAPE]:
		var antes: bool = fc.mouse_captured
		_tecla(KEY_TAB)
		await _frames(2)
		comprueba("TAB funciona antes del panel", fc.mouse_captured != antes)

		_tecla(KEY_F6)
		await _frames(3)
		comprueba("F6 abre el panel", esc.panel_abierto)
		_clic(esc._campo)
		await _frames(2)
		print("    foco tras clic: ", get_root().gui_get_focus_owner())
		_tecla(cierre)
		await _frames(3)
		comprueba("se cierra con %s" % OS.get_keycode_string(cierre), not esc.panel_abierto)
		print("    foco tras cerrar: ", get_root().gui_get_focus_owner())

		antes = fc.mouse_captured
		_tecla(KEY_TAB)
		await _frames(2)
		comprueba("TAB funciona tras cerrar con %s" % OS.get_keycode_string(cierre), fc.mouse_captured != antes)

	print("")
	print("TODO CORRECTO" if fallos == 0 else "%d FALLOS" % fallos)
	quit(0 if fallos == 0 else 1)
