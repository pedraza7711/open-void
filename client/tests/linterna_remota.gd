extends SceneTree

# LA LINTERNA DE OTRO JUGADOR, EN EL JUEGO REAL
#
#     MAR=1 NADADOR=1 LUZ=1 VENTANA=1 SCRIPT=linterna_remota FOTOS=<dir> node server/tests/carga_cliente_real.js
#
# PilotoCarga amariza y sale por la escotilla; el otro piloto
# (_companero_nadador.js) nada con la linterna encendida (footLuz). Comprueba
# que a su avatar le sale el haz (ShipController._foco_pie), que apunta
# hacia donde mira y que sigue el cabeceo al bucear. Para la foto se apaga
# el sol: de dia una linterna no se ve.

var _main: Node = null
var fallos := 0


func _initialize() -> void:
	get_root().size = Vector2i(1280, 720)
	_arranca.call_deferred()


func _seg(s: float) -> void:
	await create_timer(s).timeout


func comprueba(n: String, c: bool, d: String = "") -> void:
	if not c:
		fallos += 1
	print("  ", "OK  " if c else "MAL ", " ", n, "   ", d)


func _apaga_sol(nodo: Node) -> void:
	if nodo is DirectionalLight3D:
		nodo.visible = false
	if nodo is WorldEnvironment and nodo.environment:
		nodo.environment.ambient_light_energy = 0.03
		nodo.environment.background_energy_multiplier = 0.05
	for h in nodo.get_children():
		_apaga_sol(h)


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
	await _seg(3.0)
	_main.dock_in_hangar()
	await _seg(3.0)
	var hi: Node = _main.get("current_hangar_node")
	hi._sale_por_escotilla()
	await _seg(2.0)
	var p: CharacterBody3D = hi.get("fps_pilot")
	var fotos := OS.get_environment("FOTOS")

	var con_luz := 0
	var apunta_bien := 0
	var cabeceo_buceo := false
	var foto_hecha := 0
	for i in 70:
		await _seg(0.5)
		var otro: Node3D = null
		for id in _main.active_ships:
			var n = _main.active_ships[id]
			if is_instance_valid(n) and n != nave and n.get("entity_type") == "ship" and bool(n.get("is_on_foot")):
				otro = n
		if otro == null:
			continue
		var av: Node3D = otro.get("avatar_a_pie")
		var foco: SpotLight3D = otro.get("_foco_pie")
		if foco == null or not foco.is_visible_in_tree():
			print("    t=%.1f sin haz" % (i * 0.5))
			continue
		con_luz += 1
		# El haz mira al frente del avatar (su -Z), salvo el cabeceo.
		var frente: Vector3 = -av.global_basis.z
		var haz: Vector3 = -foco.global_basis.z
		if haz.dot(frente) > 0.9:
			apunta_bien += 1
		if int(otro.get("_pie_nado")) == 2 and haz.dot(av.global_basis.y) < -0.2:
			cabeceo_buceo = true
		print("    t=%.1f nado=%d haz·frente=%.2f haz·arriba=%.2f" % [i * 0.5, int(otro.get("_pie_nado")),
			haz.dot(frente), haz.dot(av.global_basis.y)])

		if fotos != "" and foto_hecha < 2 and con_luz in [4, 30]:
			foto_hecha += 1
			_apaga_sol(get_root())
			var arriba: Vector3 = (av.global_position - nave._busca_planeta().global_position).normalized()
			var cam_juego := get_root().get_camera_3d()
			var cam := Camera3D.new()
			_main.add_child(cam)
			var der: Vector3 = av.global_basis.x
			cam.global_position = av.global_position + arriba * 3.0 + der * 5.0 + frente * 1.0
			cam.look_at(av.global_position + frente * 6.0, arriba)
			cam.current = true
			for k in 3:
				await RenderingServer.frame_post_draw
			DirAccess.make_dir_recursive_absolute(fotos)
			get_root().get_texture().get_image().save_png(fotos + "/linterna_remota_%d.png" % foto_hecha)
			cam.queue_free()
			if cam_juego:
				cam_juego.current = true

	comprueba("al otro le sale el haz de la linterna", con_luz > 20, "%d muestras" % con_luz)
	comprueba("apunta hacia donde mira", apunta_bien >= con_luz * 0.6, "%d/%d" % [apunta_bien, con_luz])
	comprueba("buceando mirando abajo, el haz baja", cabeceo_buceo)
	comprueba("la propia linterna sigue apagada", not p.linterna.encendida())
	print("TODO CORRECTO" if fallos == 0 else "%d FALLOS" % fallos)
	quit(0 if fallos == 0 else 1)
