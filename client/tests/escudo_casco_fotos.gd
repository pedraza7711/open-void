extends SceneTree

# ESCUDO CON LA FORMA DEL CASCO (ShipController._escudo_del_casco)
#
#     FOTOS=<carpeta> "E:/godot naves/Godot_v4.7.2-stable_win64.exe" \
#         --path "E:/naves mmo/client" --script tests/escudo_casco_fotos.gd
#
# Monta la Freelancer en el espacio, le pega en el escudo y saca fotos
# desde varios lados en el pico del destello. Comprueba que la piel se
# monta, que se apaga al acabar y que la burbuja esferica no sale.

var fallos := 0
var _fotos := ""


func comprueba(n: String, c: bool, d := "") -> void:
	if not c:
		fallos += 1
	print("  ", "OK  " if c else "MAL ", " ", n, "   ", d)


func _initialize() -> void:
	OS.set_environment("NAVES_SERVIDOR", "ws://127.0.0.1:1")
	_fotos = OS.get_environment("FOTOS")
	_ejecuta.call_deferred()


func _ejecuta() -> void:
	var entorno := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.01, 0.01, 0.02)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.25, 0.27, 0.32)
	env.glow_enabled = true
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	entorno.environment = env
	get_root().add_child(entorno)
	var sol := DirectionalLight3D.new()
	sol.rotation_degrees = Vector3(-35, 40, 0)
	get_root().add_child(sol)

	var nave: Node3D = (load("res://scenes/Ship.tscn") as PackedScene).instantiate()
	get_root().add_child(nave)
	nave.setup("p2", "Otro", false, {"id": "p2", "name": "Otro", "entityType": "ship", "isNPC": false,
		"x": 0.0, "y": 0.0, "z": 0.0, "speed": 0.0, "shield": 100.0, "armor": 100.0, "hull": 100.0,
		"altitude": 0})
	for i in 30:
		await process_frame

	var cam := Camera3D.new()
	cam.fov = 55.0
	get_root().add_child(cam)
	cam.current = true

	comprueba("sin golpe, la burbuja no se ve", not nave.shield_bubble.visible)
	var vistas := {
		"tres_cuartos": Vector3(38, 16, 42),
		"lado": Vector3(60, 4, 0),
		"arriba": Vector3(5, 70, -10),
		"cola": Vector3(-25, 10, -55),
	}
	for nombre in vistas:
		cam.look_at_from_position(nave.global_position + vistas[nombre], nave.global_position)
		nave.trigger_shield_hit()
		for i in 3:
			await process_frame
		await _foto(nombre)
	comprueba("hay piel de escudo", nave._escudo_piel.size() > 0, "%d piezas" % nave._escudo_piel.size())
	comprueba("la burbuja esferica no sale", not nave.shield_bubble.visible)
	for i in 40:
		await process_frame
	var alguna := false
	for p in nave._escudo_piel:
		alguna = alguna or p.visible
	comprueba("al acabar el destello se apaga", not alguna)
	print("")
	print("TODO CORRECTO" if fallos == 0 else "%d FALLO(S)" % fallos)
	quit(0 if fallos == 0 else 1)


func _foto(nombre: String) -> void:
	if _fotos == "":
		return
	await RenderingServer.frame_post_draw
	get_root().get_texture().get_image().save_png(_fotos.path_join("escudo_%s.png" % nombre))
