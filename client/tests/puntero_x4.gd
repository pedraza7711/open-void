extends SceneTree

# Banco del puntero de vuelo estilo X4 (FlightControls.gd): coloca el puntero
# a varias distancias del centro, comprueba los ejes que salen y guarda una
# foto del dibujo.
#   godot --path client --script tests/puntero_x4.gd   (SALIDA=carpeta)

func _initialize() -> void:
	_corre.call_deferred()


func _corre() -> void:
	var fondo := ColorRect.new()
	fondo.color = Color(0.03, 0.04, 0.07)
	fondo.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(fondo)
	var fc: Node = load("res://scripts/FlightControls.gd").new()
	root.add_child(fc)
	await process_frame
	fc.mouse_captured = true
	var r := 1.0
	var fallos := 0
	for caso in [[Vector2.ZERO, 0.0, 0.0], [Vector2(0.03, 0), 0.0, 0.0],
			[Vector2(r, 0), 1.0, 0.0], [Vector2(0, -r), 0.0, 1.0], [Vector2(-r * 2.0, 0), -1.0, 0.0]]:
		fc._puntero = caso[0]
		if fc._puntero.length() > r:
			fc._puntero = fc._puntero.normalized()
		fc._ejes_x4()
		var ok: bool = absf(fc._yaw - caso[1]) < 0.01 and absf(fc._pitch - caso[2]) < 0.01
		print("puntero %s -> guinada %.2f cabeceo %.2f %s" % [caso[0], fc._yaw, fc._pitch, "ok" if ok else "MAL"])
		if not ok:
			fallos += 1
	fc._puntero = Vector2(r * 0.7, -r * 0.35)
	for i in 4:
		await process_frame
	var salida := OS.get_environment("SALIDA")
	if salida != "":
		root.get_texture().get_image().save_png(salida.path_join("puntero_x4.png"))
	print("%d fallos" % fallos)
	quit(1 if fallos else 0)
