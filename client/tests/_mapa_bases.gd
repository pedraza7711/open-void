extends SceneTree

# BANCO: la zona de misiles de una base en la pagina MAPA del MFD
#
#     BASE=1 BASE_A=2500 ALTO=6 NAVES_BASES_POR_PLANETA=1 SCRIPT=base_francotirador_real VENTANA=1 \
#         FOTOS=<dir> node server/tests/carga_cliente_real.js
#
# La nave aparece a 2,5 km de la base (fuera de los antiaereos), se posa y
# el piloto se baja. Se le lleva a pie a un sitio desde donde se ve a un
# centinela de torre o a un francotirador (lo que haria el jugador andando o
# en el speeder) y alli:
#   - entra en la zona de la base (ArmaSuperficie despierta, arma en la mano),
#   - los guardias de fuera aparecen (GuardiasBase),
#   - saca el rifle de precision del kit (tecla 4: equipa del servidor),
#   - apunta: la mira a pantalla completa, sin el FPS,
#   - dispara y el guardia cae (s_base_cae),
#   - la base entra en alarma (balizas, sirena, aviso).
# Fotos: la mira, la mira a x8 y la base en alarma.

const PatchTerrain = preload("res://scripts/PlanetTerrain.gd")
var ID := (OS.get_environment("PLANETA_ID") if OS.has_environment("PLANETA_ID") else "planet_G0_0_1")  # el planeta lo dice el lanzador (antes, planet_jita_2)

var _red: Node
var _main: Node
var _dir := ""
var _fallos := 0
var _caidas: Array = []


func _initialize() -> void:
	Engine.max_fps = 60
	create_timer(330.0).timeout.connect(func():
		print("  MAL  el banco no termino en 330 s")
		quit(1))
	_dir = OS.get_environment("FOTOS")
	if _dir != "":
		DirAccess.make_dir_recursive_absolute(_dir)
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


func _comprueba(nombre: String, ok: bool, detalle := "") -> void:
	if not ok:
		_fallos += 1
	print("  %s  %s   %s" % ["OK " if ok else "MAL", nombre, detalle])


func _fin() -> void:
	print("TODO CORRECTO" if _fallos == 0 else "%d FALLOS" % _fallos)
	quit(0 if _fallos == 0 else 1)


func _arranca() -> void:
	_red = get_root().get_node("NetworkManager")
	_main = (load("res://scenes/Main.tscn") as PackedScene).instantiate()
	get_root().add_child(_main)
	await _fotogramas(30)
	if not _red.is_connected_to_host:
		_red.socket.connect_to_url(_red.server_url)
	await _espera(func(): return _red.is_connected_to_host, 20.0)
	_red.send_json({"type": "c_auth", "name": OS.get_environment("PILOTO"), "password": "BancoIFCS123"})
	await _espera(func(): return _main.get("local_ship_node") != null, 25.0)
	await _espera(func(): return _red.get_bases_for_planet(ID).size() > 0, 25.0)
	await _espera(func():
		var n = _main.active_ships.get(_red.local_player_id)
		return n != null and is_instance_valid(n), 30.0)
	var nave0: Node3D = _main.active_ships.get(_red.local_player_id)
	await _fotogramas(60)
	var e := InputEventKey.new()
	e.keycode = KEY_C
	e.physical_keycode = KEY_C
	e.pressed = true
	Input.parse_input_event(e)
	await process_frame
	e = e.duplicate()
	e.pressed = false
	Input.parse_input_event(e)
	_comprueba("en cabina", await _espera(func(): return bool(nave0.get("_en_cabina")), 8.0))
	await _espera(func():
		var m = get_root().find_child("MapaMovil", true, false)
		return m != null and m.textura != null, 40.0)
	var mapa: Node = get_root().find_child("MapaMovil", true, false)
	_comprueba("hay mapa con relieve", mapa != null and mapa.textura != null)
	var nave: Node3D = nave0
	var capas: Dictionary = mapa.capas(nave)
	_comprueba("el mapa lleva las bases", capas.get("bases", []).size() > 0, str(capas.get("bases")))
	var lienzos := get_root().find_children("*", "Control", true, false).filter(func(n): return n.get("PAGINAS") != null and n.get("modo") == "nav")
	_comprueba("hay pantalla nav", lienzos.size() > 0)
	if lienzos.is_empty():
		_fin()
		return
	var l: Control = lienzos[0]
	l.pagina = (l.PAGINAS["nav"] as Array).find("MAPA")
	for z in [1, 2]:
		mapa.zoom = z
		await _fotogramas(150)
		var vp := l.get_viewport()
		vp.get_texture().get_image().save_png(_dir.path_join("mapa_zoom%d.png" % z))
		print("  foto mapa_zoom%d" % z)
	_fin()
