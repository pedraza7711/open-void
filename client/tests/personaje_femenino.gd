extends SceneTree

# Los dos cuerpos del personaje (AvatarPersonaje.gd): el atuendo
# "Femenino_X" cambia al cuerpo femenino y "X" vuelve al masculino, con sus
# animaciones y su ropa. Con ventana saca fotos en user://personaje/:
#
#     "E:/godot naves/Godot_v4.7.2-stable_win64.exe" --path "E:/naves mmo/client" \
#         --script tests/personaje_femenino.gd

var fallos := 0


func comprueba(n: String, c: bool, d := "") -> void:
	if not c:
		fallos += 1
	print("  ", "OK  " if c else "MAL ", " ", n, "   ", d)


func _initialize() -> void:
	OS.set_environment("NAVES_SERVIDOR", "ws://127.0.0.1:1")
	get_root().size = Vector2i(900, 700)
	_ejecuta.call_deferred()


func _ejecuta() -> void:
	var Avatar = load("res://scripts/AvatarPersonaje.gd")
	var mundo := Node3D.new()
	get_root().add_child(mundo)
	var sol := DirectionalLight3D.new()
	sol.light_energy = 1.6
	mundo.add_child(sol)
	sol.rotation_degrees = Vector3(-35, 30, 0)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.12, 0.16, 0.22)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.6, 0.65, 0.75)
	var we := WorldEnvironment.new()
	we.environment = env
	mundo.add_child(we)
	var cam := Camera3D.new()
	cam.fov = 35.0
	mundo.add_child(cam)
	cam.look_at_from_position(Vector3(0, 1.1, 4.6), Vector3(0, 0.95, 0))

	var fem: PackedStringArray = Avatar.atuendos("Femenino")
	var mas: PackedStringArray = Avatar.atuendos("Masculino")
	comprueba("73 atuendos en cada cuerpo", fem.size() == 73 and mas.size() == 73, "%d / %d" % [fem.size(), mas.size()])
	comprueba("el nombre lleva el cuerpo", Avatar.cuerpo_de("Femenino_Piloto") == "Femenino"
		and Avatar.cuerpo_de("Piloto") == "Masculino" and Avatar.sin_cuerpo("Femenino_Piloto") == "Piloto")

	var a = Avatar.new()
	a.rotation.y = PI
	mundo.add_child(a)
	await process_frame
	comprueba("de fabrica, masculino con el mono de piloto", a.cuerpo == "Masculino" and a.atuendo == "Piloto")
	await _foto("masculino_piloto")

	comprueba("viste Femenino_Piloto", a.viste("Femenino_Piloto"))
	await process_frame
	comprueba("y cambia al cuerpo femenino", a.cuerpo == "Femenino" and a.atuendo == "Femenino_Piloto",
		"%s / %s" % [a.cuerpo, a.atuendo])
	comprueba("con sus animaciones", a.animador != null and a.animador.has_animation("Caminar")
		and a.animador.has_animation("Salto_Aire"))
	comprueba("un solo modelo colgado", a.get_children().filter(func(n): return n.name.begins_with("Modelo")).size() == 1)
	a.mueve(Vector3(0, 0, -4.0), true, false, 0.1)
	for i in 20:
		await process_frame
	comprueba("corre", a.animador.current_animation == "Correr", a.animador.current_animation)
	await _foto("femenino_piloto_corriendo")
	a.mueve(Vector3.ZERO, true, false, 0.1)
	for nombre in ["Noble", "Contrabandista"]:
		comprueba("viste Femenino_" + nombre, a.viste("Femenino_" + nombre))
		for i in 5:
			await process_frame
		await _foto("femenino_" + nombre.to_lower())
	comprueba("un atuendo que no existe no cambia nada", not a.viste("Femenino_No_Existe") and a.atuendo == "Femenino_Contrabandista")
	comprueba("vuelve al masculino", a.viste("Noble") and a.cuerpo == "Masculino")
	await _foto("masculino_noble")

	# El probador: se viste por huecos, mezclando estilos. Parte de un look
	# conocido: si no, leeria el que tenga guardado quien juega en este equipo
	# (user://personaje.cfg) y lo que se comprueba dependeria de eso.
	var red := get_root().get_node("NetworkManager")
	red.look = ""
	red.atuendo = ""
	var menu = load("res://scripts/MenuAtuendo.gd").new()
	get_root().add_child(menu)
	await process_frame
	menu.abre()
	await process_frame
	comprueba("el probador abre en el cuerpo del atuendo puesto", menu._cuerpo == "Masculino"
		and menu._avatar.look.begins_with("Masculino|") and menu._avatar.look.contains("Piloto_Casco"), menu._avatar.look)
	menu._botones_cuerpo["Femenino"].emit_signal("pressed")
	await process_frame
	comprueba("el boton Femenino lista los suyos", menu._cuerpo == "Femenino" and menu._nombres.size() == 73
		and str(menu._nombres[0]).begins_with("Femenino_"), str(menu._nombres[0]) if menu._nombres.size() else "")
	comprueba("y prueba lo mismo en ese cuerpo", menu._avatar.cuerpo == "Femenino"
		and menu._avatar.look.begins_with("Femenino|") and menu._avatar.look.contains("Piloto_Casco"), menu._avatar.look)
	# Mezclar: otro casco y otras botas, sin tocar el resto.
	menu._pon_hueco("Cabeza")
	var fila := -1
	for i in menu._filas.size():
		if str(menu._filas[i]["tipo"]) == "pieza" and not str(menu._filas[i]["valor"]).begins_with("Piloto_"):
			fila = i
			break
	menu._al_elegir(fila)
	var casco := str(menu._filas[fila]["valor"])
	menu._pon_hueco("Pies")
	for i in menu._filas.size():
		if str(menu._filas[i]["tipo"]) == "pieza" and not str(menu._filas[i]["valor"]).begins_with("Piloto_"):
			fila = i
			break
	menu._al_elegir(fila)
	var botas := str(menu._filas[fila]["valor"])
	await process_frame
	var lleva: Dictionary = menu._avatar.equipo.equipado
	comprueba("se mezclan un casco y unas botas de otros estilos con el mono de piloto",
		lleva.has("Cabeza") and str(lleva["Cabeza"]["item"].id) == casco and lleva.has("Pies")
		and str(lleva["Pies"]["item"].id) == botas and lleva.has("Torso") and str(lleva["Torso"]["item"].id) == "Piloto_Mono",
		menu._avatar.look)
	menu._pon_hueco("Cabeza")
	menu._al_elegir(0)
	comprueba("  y con «Nada» se quita el casco", not menu._avatar.equipo.equipado.has("Cabeza"))
	await _foto("probador_mezcla")
	menu.cierra()
	print("")
	print("TODO CORRECTO" if fallos == 0 else "%d FALLO(S)" % fallos)
	quit(0 if fallos == 0 else 1)


func _foto(nombre: String) -> void:
	for i in 4:
		await process_frame
	if DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	DirAccess.make_dir_recursive_absolute("user://personaje")
	get_root().get_texture().get_image().save_png("user://personaje/%s.png" % nombre)
