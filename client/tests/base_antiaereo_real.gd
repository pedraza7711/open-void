extends SceneTree

# LOS ANTIAEREOS DE UNA BASE, EN EL JUEGO DE VERDAD
#
#     BASE=1 BASE_A=1600 ALTO=300 NAVES_BASES_POR_PLANETA=1 SCRIPT=base_antiaereo_real VENTANA=1 \
#         FOTOS=<dir> node server/tests/carga_cliente_real.js
#
# La nave arranca en el aire a 1,6 km de una base de Kaisu: dentro de su zona
# de fuego. Tiene que llegar el aviso (s_base_aviso), salir misiles de la
# base hacia la nave y alcanzarla. Una camara libre junto a la base saca
# fotos de los misiles subiendo de los lanzadores y de la persecucion.

var ID := (OS.get_environment("PLANETA_ID") if OS.has_environment("PLANETA_ID") else "planet_G0_0_1")  # el planeta lo dice el lanzador (antes, planet_jita_2)

var _red: Node
var _main: Node
var _dir := ""
var _fallos := 0
var _avisos: Array = []
var _lanzados: Array = []
var _impactos := 0


func _initialize() -> void:
	Engine.max_fps = 60
	create_timer(240.0).timeout.connect(func():
		print("  MAL  el banco no termino en 240 s")
		quit(1))
	_dir = OS.get_environment("FOTOS")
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


func _arranca() -> void:
	_red = get_root().get_node("NetworkManager")
	_red.base_aviso.connect(func(d): _avisos.append(d))
	_red.missile_launched.connect(func(d):
		if str(d.get("baseId", "")) != "":
			_lanzados.append(d))
	_red.missile_hit.connect(func(d):
		if str(d.get("attackerId", "")).begins_with("sam:"):
			_impactos += 1)
	_main = (load("res://scenes/Main.tscn") as PackedScene).instantiate()
	get_root().add_child(_main)
	await _fotogramas(30)
	if not _red.is_connected_to_host:
		_red.socket.connect_to_url(_red.server_url)
	await _espera(func(): return _red.is_connected_to_host, 20.0)
	_red.send_json({"type": "c_auth", "name": OS.get_environment("PILOTO"), "password": "BancoIFCS123"})
	await _espera(func(): return _main.get("local_ship_node") != null, 25.0)
	var hay := await _espera(func():
		var p = _main.active_ships.get(ID)
		return p != null and is_instance_valid(p) and p.is_entity_configured, 25.0)
	if not hay:
		_comprueba("aparece el planeta", false)
		quit(1)
		return
	var planeta: Node3D = _main.active_ships[ID]
	var bases: Node = planeta.get("planet_bases")
	var b: Dictionary = _red.get_bases_for_planet(ID)[0]
	await _espera(func(): return bases.nodo_de(str(b.get("id"))) != null, 20.0)
	var holder: Node3D = bases.nodo_de(str(b.get("id")))

	var aviso := await _espera(func(): return not _avisos.is_empty(), 15.0)
	_comprueba("llega el aviso de zona antiaerea", aviso, str(_avisos[0].get("texto", "")) if aviso else "")
	var lanza := await _espera(func(): return not _lanzados.is_empty(), 15.0)
	_comprueba("la base lanza misiles", lanza, "%d" % _lanzados.size())

	# Camara junto al lanzador del primer misil, mirando hacia arriba
	var cam := Camera3D.new()
	cam.fov = 70.0
	cam.near = 0.3
	cam.far = 150000.0
	_main.add_child(cam)
	for c in _main.find_children("*", "Camera3D", true, false):
		if c != cam:
			(c as Camera3D).current = false
			c.process_mode = Node.PROCESS_MODE_DISABLED
	var up := holder.global_transform.basis.y.normalized()
	var plano: Dictionary = b.get("plano", {})
	var v0: Dictionary = (plano.get("vls", []) as Array)[0]
	var vls_pos := holder.to_global(Vector3(float(v0.get("x", 0)), float(v0.get("y", 0)), float(v0.get("z", 0))))
	var nave: Node3D = _main.local_ship_node
	var fotos := 0
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 30000 and fotos < 6:
		var desde := vls_pos + holder.global_transform.basis.x * 30.0 + up * 6.0
		var hacia := nave.global_position if fotos % 2 == 1 else vls_pos + up * 60.0
		cam.look_at_from_position(desde, hacia, up)
		cam.make_current()
		await _fotogramas(45)
		get_root().get_texture().get_image().save_png(_dir.path_join("sam_%d.png" % fotos))
		fotos += 1
	var pega := await _espera(func(): return _impactos > 0, 25.0)
	_comprueba("los misiles alcanzan a la nave", pega, "%d impactos, %d lanzados" % [_impactos, _lanzados.size()])
	print("\n%s" % ("Todo bien" if _fallos == 0 else "%d FALLO(S)" % _fallos))
	quit(1 if _fallos else 0)
