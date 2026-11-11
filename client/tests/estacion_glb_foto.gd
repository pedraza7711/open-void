extends SceneTree

# La estacion normal (entity_type "station") con el modelo de la refineria:
#   godot --path client -s tests/estacion_glb_foto.gd  (FOTO=<png>)

func _initialize() -> void:
	get_root().size = Vector2i(1280, 800)
	_arranca.call_deferred()


func _arranca() -> void:
	var ruta := "res://scenes/Ship.tscn" if ResourceLoader.exists("res://scenes/Ship.tscn") else "res://Ship.tscn"
	var nave = (load(ruta) as PackedScene).instantiate()
	nave.set_process(false)
	nave.set_physics_process(false)
	get_root().add_child(nave)
	nave.player_id = "estacion_prueba"
	nave.ship_name = "Estacion Comercial"
	nave.configure_as_station()
	print("  muelles: ", nave.station_docks)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.01, 0.01, 0.02)
	env.environment.glow_enabled = true
	get_root().add_child(env)
	var sol := DirectionalLight3D.new()
	sol.rotation_degrees = Vector3(-35, 40, 0)
	get_root().add_child(sol)
	var cam := Camera3D.new()
	cam.far = 5000.0
	get_root().add_child(cam)
	cam.look_at_from_position(nave.global_position + Vector3(230, 120, 260), nave.global_position)
	cam.current = true
	for i in 10:
		await process_frame
	await RenderingServer.frame_post_draw
	var foto := OS.get_environment("FOTO")
	if foto != "":
		get_root().get_texture().get_image().save_png(foto)
	quit(0)
