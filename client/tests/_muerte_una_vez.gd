extends SceneTree
# Un NPC abatido cae una vez y se queda en el suelo (no repite "Morir"):
#     godot --headless --path client -s res://tests/_muerte_una_vez.gd
const AVATAR := preload("res://scripts/AvatarPersonaje.gd")

func _initialize() -> void:
	_prueba.call_deferred()

func _prueba() -> void:
	var av = AVATAR.new()
	get_root().add_child(av)
	av.viste("Soldado_Imperial")
	for i in 60:
		await process_frame
	if av.animador == null or not av.animador.has_animation("Morir"):
		print("MAL sin animador o sin Morir")
		quit(1)
		return
	av.fija("Morir", false)
	var largo: float = av.animador.get_animation("Morir").length
	var reinicios := 0
	var antes := 0.0
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < int((largo * 3.0 + 1.0) * 1000.0):
		await process_frame
		var p: float = av.animador.current_animation_position if av.animador.is_playing() else largo
		if p < antes - 0.2:
			reinicios += 1
		antes = p
	print(("OK " if reinicios == 0 else "MAL ") + "Morir (%.1f s) se reinicia %d veces en %.1f s" % [largo, reinicios, largo * 3.0 + 1.0])
	# Y el probador sigue repitiendo las suyas.
	av.fija("Morir")
	reinicios = 0
	antes = 0.0
	t0 = Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < int((largo * 2.0 + 0.5) * 1000.0):
		await process_frame
		var p2: float = av.animador.current_animation_position
		if p2 < antes - 0.2:
			reinicios += 1
		antes = p2
	print(("OK " if reinicios >= 1 else "MAL ") + "con repite (probador) se repite: %d veces" % reinicios)
	quit(0)
