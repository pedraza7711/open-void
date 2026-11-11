extends SceneTree

# DIAGNOSTICO DEL MAR EN EL JUEGO REAL: ¿flota la nave? ¿nada el piloto?
#
#     MAR=1 ALTO=4 SCRIPT=mar_diag node server/tests/carga_cliente_real.js
#
# Entra como PilotoCarga sobre mar abierto, espera a que la nave se pose
# sola, mide el vaiven del casco, desembarca y anda hacia delante midiendo
# si el piloto nada.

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
		if is_instance_valid(nave) and bool(nave.get("is_landed")):
			break
	if not is_instance_valid(nave):
		print("MAL sin nave"); quit(1); return
	print("--- nave: landed=", nave.get("is_landed"), " amarizada=", nave.get("amarizada"),
		" ciudad='", nave.get("landed_city_id"), "' patas=", (nave.get("_patas_nodos") as Array).size(),
		" modelo=", nave.get("ship_model"))
	var piv: Node3D = nave.get("visual_pivot")
	var planeta: Node3D = nave._busca_planeta()
	print("    planeta=", planeta.name if planeta else "null", " sea=", planeta.get("sea_level") if planeta else 0)
	await _seg(10.0)
	for i in 16:
		await _seg(0.5)
		var c := planeta.global_position
		print("    t=%.1f  r_nodo=%.2f  r_visual=%.2f  basis_y=%s ola=%.2f" % [i * 0.5,
			nave.global_position.distance_to(c), piv.global_position.distance_to(c),
			str(piv.global_basis.y.normalized()),
			preload("res://scripts/OlasMar.gd").altura_en(planeta, nave.global_position)])

	# Reloj del shader (TIME) contra el de OlasMar, leido de la GPU.
	var sv := SubViewport.new()
	sv.size = Vector2i(2, 2)
	sv.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	var cr := ColorRect.new()
	cr.size = Vector2(2, 2)
	var sh := Shader.new()
	sh.code = "shader_type canvas_item; global uniform float olas_tiempo; void fragment(){ float t = olas_tiempo; COLOR = vec4(mod(floor(t), 256.0) / 255.0, floor(t / 256.0) / 255.0, fract(t), 1.0); }"
	var smat := ShaderMaterial.new()
	smat.shader = sh
	cr.material = smat
	sv.add_child(cr)
	get_root().add_child(sv)
	for k in 4:
		await _seg(0.5)
		await RenderingServer.frame_post_draw
		var px := sv.get_texture().get_image().get_pixel(0, 0)
		var t_gpu := roundf(px.r * 255.0) + roundf(px.g * 255.0) * 256.0 + px.b
		print("    RELOJ shader=%.2f  OlasMar=%.2f  dif=%.2f" % [t_gpu, preload("res://scripts/OlasMar.gd").reloj(), preload("res://scripts/OlasMar.gd").reloj() - t_gpu])
	print("--- desembarco")
	_main.dock_in_hangar()
	await _seg(3.0)
	var hi: Node = _main.get("current_hangar_node")
	if hi == null:
		print("MAL sin HangarInterior"); quit(1); return
	print("    dentro=", hi.get("_dentro_de_nave"), " sin_exterior=", hi.get("_sin_exterior"))
	hi._sale_por_escotilla()
	await _seg(2.0)
	var p: CharacterBody3D = hi.get("fps_pilot")
	print("    piloto: dentro=", hi.get("_dentro_de_nave"), " planet_node=", p.get("planet_node"))
	p.usar_mando = true
	if OS.get_environment("TERCERA") != "":
		var vt := p.find_child("VistaTercera", true, false)
		if vt:
			vt.alterna()
	var fotos := OS.get_environment("FOTOS")
	# Marcas: roja en la lamina segun OlasMar (sobre la vertical del piloto,
	# 2 m por delante), verde a la altura de sus pies.
	var marcas: Array[MeshInstance3D] = []
	for col in [Color(1, 0, 0), Color(0, 1, 0)]:
		var m := MeshInstance3D.new()
		var esf := SphereMesh.new()
		esf.radius = 0.25
		esf.height = 0.5
		var mat := StandardMaterial3D.new()
		mat.albedo_color = col
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		esf.material = mat
		m.mesh = esf
		_main.add_child(m)
		marcas.append(m)
	for i in 40:
		# 0-5 a flote quieto, 6-11 nadando, 12-21 buceando hacia delante,
		# 22-27 quieto abajo (sigue bajando), 28-39 suelta: vuelve solo arriba.
		p.mando = Vector2.ZERO if i < 6 or (i >= 22) else Vector2(0.0, -1.0)   # -y = adelante (W)
		p.bucear_mando = 1 if i >= 12 and i < 28 else 0
		await _seg(0.5)
		for k in 30:
			await process_frame
			var cc: Vector3 = planeta.global_position
			var delante: Vector3 = p.global_position - p.global_basis.z * 2.0
			var arr := (delante - cc).normalized()
			var lam := float(p.get("_lamina_r"))
			marcas[0].global_position = cc + arr * lam
			marcas[1].global_position = cc + arr * (p.global_position.distance_to(cc))
		var c2: Vector3 = planeta.global_position
		var nave_r := nave.global_position.distance_to(c2)
		print("    buceo=%.2f prof_cam=%.2f fis=%d ms=%d" % [float(p.get("buceo")), float(p.agua.prof_cam), Engine.get_physics_frames(), Time.get_ticks_msec()])
		print("    t=%.1f nadando=%s en_suelo=%s r=%.2f lamina_r=%.2f (r-lam=%.2f) vel=%.2f a_nave=%.1f nave_r=%.2f" % [i * 0.5,
			str(p.get("nadando")), str(p.get("_en_suelo")), p.global_position.distance_to(c2),
			float(p.get("_lamina_r")), p.global_position.distance_to(c2) - float(p.get("_lamina_r")),
			p.velocity.length(), p.global_position.distance_to(nave.global_position), nave_r])
		if fotos != "" and i % 2 == 0:
			DirAccess.make_dir_recursive_absolute(fotos)
			get_root().get_texture().get_image().save_png(fotos + "/nado_%02d.png" % i)
	quit(0)
