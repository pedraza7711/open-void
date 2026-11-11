extends RefCounted

# A LOS MANDOS, COMO UN JUGADOR (para los bancos *_juego_real.gd)
#
# Del 1/10 al 23/10/2026 el juego arrancaba con el piloto DE PIE dentro de su
# nave, junto al asiento (MainManager._arranca_junto_al_asiento). Desde el
# 23/10 arranca ya sentado, en vista de cabina; DE_PIE_AL_ENTRAR=1 devuelve
# lo de antes y este ayudante sigue sirviendo para los dos. Los bancos que
# vuelan pulsaban J/B/Ctrl/W nada mas aparecer la nave, y esas teclas las
# recibia el piloto a pie, no la nave: no se posaba, no aceleraba, y todo lo
# de despues fallaba en cadena.
#
#     const MANDOS := preload("res://tests/_a_los_mandos.gd")
#     comprueba("a los mandos", await MANDOS.sienta(self, _main))
#
# Espera a que el piloto este dentro, lo pone delante del asiento, pulsa E
# (la tecla de verdad, no la funcion) y espera a que se acabe de sentar y el
# juego vuelva a la nave. Si el juego no lo mete dentro (EN_MANDOS=1, o una
# nave sin asiento), ya esta a los mandos y no hace nada.


static func _tecla(tree: SceneTree, k: Key) -> void:
	for pulsada in [true, false]:
		var e := InputEventKey.new()
		e.keycode = k
		e.physical_keycode = k
		e.pressed = pulsada
		Input.parse_input_event(e)
		await tree.process_frame
		await tree.process_frame


static func _espera(tree: SceneTree, cond: Callable, seg: float) -> bool:
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < seg * 1000.0:
		if cond.call():
			return true
		await tree.process_frame
	return cond.call()


static func sienta(tree: SceneTree, main: Node, seg: float = 15.0) -> bool:
	var dentro := func() -> bool:
		var h = main.get("current_hangar_node")
		return h != null and bool(h._dentro_de_nave)
	# El arranque espera 1 s y a que se monte el casco antes de meterlo dentro.
	# Arrancando ya sentado la camara pasa a la cabina sin meterlo dentro.
	var sentado := func() -> bool:
		var cam = main.get("camera")
		return dentro.call() or (cam != null and bool(cam.cockpit_mode) and main.a_los_mandos())
	await _espera(tree, sentado, 8.0)
	if not dentro.call():
		return main.get("current_hangar_node") == null
	var h: Node = main.get("current_hangar_node")
	# Se levanta del asiento al aparecer (la camara sube): hasta que acabe no anda.
	await _espera(tree, func(): return float(h._levantandose) < 0.0, 3.0)
	var ni: Node3D = h._nave_interior
	var donde: Vector3 = h._asiento["donde"]
	h.fps_pilot.setup_orientation(ni.global_transform.basis.y, ni.to_global(donde + Vector3(0, 0.1, 0)),
		ni.to_global(donde + Vector3(3, 0.1, 0)))
	if not await _espera(tree, func(): return bool(h._asiento_cerca), 3.0):
		return false
	await _tecla(tree, KEY_E)
	return await _espera(tree, func(): return main.get("current_hangar_node") == null, seg)
