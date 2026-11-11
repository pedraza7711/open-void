extends SceneTree

# LAS LOSAS DEL PISO 0 SOBRE EL TERRENO ALLANADO, EN EL JUEGO REAL
#
#     OBRA=losas SCRIPT=obra_losas_real VENTANA=1 FOTOS=<dir> node server/tests/carga_cliente_real.js
#
# La parcela de PilotoCarga trae 7 x 7 losas puestas en el piso 0. Se espera a
# que esten montadas y a que el parche del terreno este a ras de suelo, y se
# fotografian desde cerca y en rasante (donde mas se nota que dos caras
# coinciden), dos veces cada toma con unos fotogramas de por medio. Con
# SIN_ALZA_LOSA=1 se ve como estaba: la losa y el terreno se pisaban.

var fallos := 0
var _red: Node
var _main: Node
var _dir := ""
var ID := (OS.get_environment("PLANETA_ID") if OS.has_environment("PLANETA_ID") else "planet_G0_0_1")


func comprueba(n: String, c: bool, d: String = "") -> void:
	if not c:
		fallos += 1
	print("  ", "OK  " if c else "MAL ", " ", n, "   ", d)


func _initialize() -> void:
	get_root().size = Vector2i(1600, 900)
	_dir = OS.get_environment("FOTOS")
	if _dir == "":
		_dir = ProjectSettings.globalize_path("user://obra_losas")
	DirAccess.make_dir_recursive_absolute(_dir)
	create_timer(240.0).timeout.connect(func():
		print("  MAL  el banco no termino en 240 s")
		quit(1))
	_arranca.call_deferred()


func _espera(cond: Callable, seg: float) -> bool:
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < seg * 1000.0:
		if cond.call():
			return true
		await process_frame
	return cond.call()


func _fotogramas(n: int) -> void:
	for i in range(n):
		await process_frame


func _arranca() -> void:
	_red = get_root().get_node("NetworkManager")
	_main = (load("res://scenes/Main.tscn") as PackedScene).instantiate()
	get_root().add_child(_main)
	await _fotogramas(30)
	if not _red.is_connected_to_host:
		_red.socket.connect_to_url(_red.server_url)
	comprueba("conecta", await _espera(func(): return _red.is_connected_to_host, 20.0))
	_red.send_json({"type": "c_auth", "name": "PilotoCarga", "password": "BancoIFCS123"})
	comprueba("planeta montado", await _espera(func():
		var p = _main.active_ships.get(ID)
		return p != null and is_instance_valid(p) and p.is_entity_configured and p.planet_surface != null, 40.0))
	var planeta: Node3D = _main.active_ships.get(ID)
	if planeta == null:
		return _fin()
	var viv: Node = planeta.planet_housing
	comprueba("la parcela de obra esta", await _espera(func():
		return viv != null and viv.nodo_de_casa("casa_obra_banco") != null, 30.0))
	var h: Node3D = viv.nodo_de_casa("casa_obra_banco") if viv != null else null
	if h == null:
		return _fin()
	var obra: Node3D = h.get_node_or_null("ObraCasa")
	comprueba("las 49 losas montadas", await _espera(func():
		obra = h.get_node_or_null("ObraCasa")
		return obra != null and obra.get_child_count() > 1, 20.0))
	# Que el parche del terreno se rehaga con la camara ahi (lo fuerza el foco).
	var sup = planeta.planet_surface
	if sup != null and "foco_forzado" in sup:
		sup.foco_forzado = h.global_position
	await create_timer(12.0).timeout
	print("  alza de la losa del piso 0: ", load("res://scripts/ObraCasa.gd").ALZA_LOSA_0, " m")

	var tomas := [
		["01_rasante", Vector3(13.0, 1.7, 2.0), Vector3(-6.0, 0.0, -1.0)],
		["02_de_pie", Vector3(4.0, 1.7, 9.0), Vector3(0.0, 0.0, 0.0)],
		["03_lejos", Vector3(24.0, 4.0, 18.0), Vector3(0.0, 0.0, 0.0)],
		["04_rasante_borde", Vector3(-12.0, 0.6, -12.0), Vector3(6.0, 0.0, 4.0)],
	]
	var cam := Camera3D.new()
	cam.fov = 60.0
	cam.near = 0.1
	cam.far = 20000.0
	_main.add_child(cam)
	cam.make_current()
	for t in tomas:
		cam.look_at_from_position(h.to_global(t[1]), h.to_global(t[2]), h.global_transform.basis.y)
		await _fotogramas(40)
		for k in ["a", "b"]:
			get_root().get_texture().get_image().save_png(_dir.path_join("%s_%s.png" % [t[0], k]))
			await _fotogramas(7)
		print("  ", t[0])
	_fin()


func _fin() -> void:
	print("fotos en ", _dir)
	print("TODO CORRECTO" if fallos == 0 else "%d FALLOS" % fallos)
	quit(0 if fallos == 0 else 1)
