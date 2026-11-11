extends SceneTree

func _init() -> void:
	var h: Node3D = load("res://scenes/HangarEstacion.tscn").instantiate()
	get_root().add_child(h)
	await process_frame
	var plat: Node3D = h._plataforma
	var piston: Node3D = h._piston
	var nave := Node3D.new()
	nave.add_to_group(&"naves")
	get_root().add_child(nave)
	nave.global_position = Vector3(0, plat.global_position.y + 1.2, 0)
	var z0: float = nave.global_position.y
	print("inicio -> plataforma %.2f  nave %.2f" % [plat.position.y, nave.global_position.y])

	var f := 0
	while f < 6000 and plat.position.y > 0.16:
		await process_frame
		f += 1
	print("bajada -> frames=%d plataforma %.2f  piston %.2f  nave %.2f (descendio %.2f)"
		% [f, plat.position.y, piston.scale.y, nave.global_position.y, z0 - nave.global_position.y])

	nave.global_position = Vector3(0, 60, 0)
	f = 0
	while f < 6000 and plat.position.y < 7.24:
		await process_frame
		f += 1
	print("subida -> frames=%d plataforma %.2f  piston %.2f" % [f, plat.position.y, piston.scale.y])
	quit(0)
