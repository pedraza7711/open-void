extends SceneTree

# LAS OLAS NO ATRAVIESAN EL CASCO (OceanoGerstner._cascos + planet_biomes)
#
#     SITIO=... ALTO=4 VENTANA=1 SCRIPT=casco_olas FOTOS=<dir> [SIN_CASCOS=1] \
#         node server/tests/carga_cliente_real.js
#
# La nave amariza sola; una camara aparte la mira desde 30 m, a ras de agua,
# por cuatro lados, y saca fotos. Con SIN_CASCOS=1, como era antes.

var _main: Node = null


func _initialize() -> void:
	get_root().size = Vector2i(1280, 720)
	_arranca.call_deferred()


func _seg(s: float) -> void:
	await create_timer(s).timeout


func _arranca() -> void:
	var red: Node = get_root().get_node("NetworkManager")
	_main = (load("res://scenes/Main.tscn") as PackedScene).instantiate()
	get_root().add_child(_main)
	await _seg(0.5)
	if not red.is_connected_to_host:
		red.socket.connect_to_url(red.server_url)
	var t0 := Time.get_ticks_msec()
	while not red.is_connected_to_host and Time.get_ticks_msec() - t0 < 20000:
		await process_frame
	red.send_json({"type": "c_auth", "name": "PilotoCarga", "password": "BancoIFCS123"})
	var nave: Node3D = null
	t0 = Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 60000:
		await _seg(0.5)
		nave = _main.get("local_ship_node")
		if is_instance_valid(nave) and bool(nave.get("amarizada")) and bool(nave.get("is_landed")):
			break
	await _seg(8.0)
	var h: Dictionary = nave.huella_flotacion()
	var planeta: Node3D = nave._busca_planeta()
	print("  OK  huella: ", h)
	var oc = planeta.find_child("*Oceano*", true, false)
	print("  OK  oceano: ", oc)
	for mi in planeta.find_children("Oceano_*", "MeshInstance3D", true, false):
		var m: ShaderMaterial = (mi as MeshInstance3D).material_override
		print("  OK  ", mi.name, " visible=", mi.visible, " casco_n=", m.get_shader_parameter("casco_n"), " p0=", m.get_shader_parameter("casco_p0"), " medio=", m.get_shader_parameter("casco_medio"))
		break
	var fotos := OS.get_environment("FOTOS")
	DirAccess.make_dir_recursive_absolute(fotos)
	var cam := Camera3D.new()
	cam.fov = 60.0
	_main.add_child(cam)
	if OS.get_environment("PRESUMIR") != "":
		preload("res://tests/_presumir.gd").oculta_hud(self)
	for i in (8 if OS.get_environment("SOLO_DATOS") == "" else 0):
		var c := planeta.global_position
		var piv: Node3D = nave.get("visual_pivot")
		var arriba := (piv.global_position - c).normalized()
		var eje := Vector3.UP if absf(arriba.y) < 0.9 else Vector3.RIGHT
		var t := eje.cross(arriba).normalized()
		var b := arriba.cross(t)
		var ang := i * TAU / 8.0 + 0.4
		var lado := t * cos(ang) + b * sin(ang)
		# El mismo instante con y sin recorte: dos fotogramas seguidos.
		for modo in (["si"] if OS.get_environment("PRESUMIR") != "" else ["si", "no"]):
			OS.set_environment("SIN_CASCOS", "1" if modo == "no" else "")
			var lejos := 26.0 if OS.get_environment("PRESUMIR") == "" else 34.0 + (i % 2) * 14.0
			var alto := 9.0 if OS.get_environment("PRESUMIR") == "" else 2.5 + (i % 2) * 6.0
			cam.global_position = piv.global_position + lado * lejos + arriba * alto
			cam.look_at(piv.global_position - arriba * 1.0, arriba)
			cam.current = true
			await process_frame
			await RenderingServer.frame_post_draw
			await RenderingServer.frame_post_draw
			get_root().get_texture().get_image().save_png(fotos + "/casco_%02d_%s.png" % [i, modo])
		await _seg(0.8)
	quit(0)
