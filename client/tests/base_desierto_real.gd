extends SceneTree

# UNA BASE DEL DESIERTO EN EL JUEGO DE VERDAD (Kaisu)
#
#     BASE=1 NAVES_BASES_POR_PLANETA=1 SCRIPT=base_desierto_real VENTANA=1 FOTOS=<dir> \
#         node server/tests/carga_cliente_real.js
#
# El lanzador escribe una base en data/bases.json (BASE_SEMILLA cambia cual)
# y deja la nave a 2 km. Aqui se espera a que llegue en s_init y a que
# BaseDesierto.gd la monte, y una camara libre la fotografia: desde el aire,
# desde lejos a ras de suelo, desde donde se pondria un francotirador, desde
# el patio y delante de la compuerta. Comprueba de paso que la cubierta es
# suelo (suelo_de_puesto) y que hay colision en las piezas.

const PatchTerrain = preload("res://scripts/PlanetTerrain.gd")
var ID := (OS.get_environment("PLANETA_ID") if OS.has_environment("PLANETA_ID") else "planet_G0_0_1")  # el planeta lo dice el lanzador (antes, planet_jita_2)

var _red: Node
var _main: Node
var _dir := ""
var _fallos := 0


func _initialize() -> void:
	Engine.max_fps = 60
	create_timer(300.0).timeout.connect(func():
		print("  MAL  el banco no termino en 300 s")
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
	var lista: Array = _red.get_bases_for_planet(ID)
	_comprueba("llega la base en s_init", lista.size() > 0, "%d base(s)" % lista.size())
	if lista.is_empty():
		quit(1)
		return
	var b: Dictionary = lista[0]
	var plano: Dictionary = b.get("plano", {})
	print("  base %s: %s, %s, %d piezas, %d guardias" % [b.get("id"), plano.get("arquetipo"), b.get("faccion"),
		(plano.get("piezas", []) as Array).size(), (plano.get("guardias", []) as Array).size()])
	var bases: Node = planeta.get("planet_bases")
	_comprueba("ShipController monta BasesDesierto", bases != null)
	if bases == null:
		quit(1)
		return
	var hecha := await _espera(func(): return bases.nodo_de(str(b.get("id"))) != null, 20.0)
	_comprueba("la base se monta a 2 km", hecha)
	var holder: Node3D = bases.nodo_de(str(b.get("id")))
	if holder == null:
		quit(1)
		return
	# Asiento: cada pieza a la cota del terreno (sin losa). Se mira la puerta
	# del heroe contra el relieve que se dibuja.
	var P := planeta.global_position
	var R: float = planeta.planet_radius
	var pu0: Dictionary = plano.get("puerta", {})
	var wp := holder.to_global(Vector3(float(pu0.get("x", 0)), float(pu0.get("y", 0)), float(pu0.get("z", 0))))
	var dl0: Vector3 = planeta.global_transform.basis.inverse() * (wp - P).normalized()
	var r_t: float = PatchTerrain.surface_radius(dl0, R, planeta.terrain_seed, planeta.sea_level)
	var alto_puerta := (wp - P).length() - r_t
	_comprueba("la compuerta esta a ras de suelo", absf(alto_puerta) < 0.6, "%.2f m" % alto_puerta)
	var cuerpo := holder.find_child("Estructura", true, false)
	_comprueba("las piezas tienen colision", cuerpo != null and cuerpo.get_child_count() > 50,
		"%d cajas" % (cuerpo.get_child_count() if cuerpo else 0))

	var cam := Camera3D.new()
	cam.fov = 60.0
	cam.near = 0.3
	cam.far = 150000.0
	_main.add_child(cam)
	cam.make_current()
	var up := holder.global_transform.basis.y.normalized()
	var muro: Dictionary = plano.get("muro", {})
	var mx := float(muro.get("mx", 80))
	var mz := float(muro.get("mz", 80))
	var pu: Dictionary = plano.get("puerta", {})
	var puerta := Vector3(float(pu.get("x", 0)), 0.0, float(pu.get("z", 0)))
	var lado := int(pu.get("lado", 0))
	var frente: Vector3 = [Vector3(0, 0, -1), Vector3(1, 0, 0), Vector3(0, 0, 1), Vector3(-1, 0, 0)][lado]
	var en_suelo := func(local: Vector3, alto: float) -> Vector3:
		var w := holder.to_global(local)
		var d := (w - P).normalized()
		var dl: Vector3 = planeta.global_transform.basis.inverse() * d
		var r: float = PatchTerrain.surface_radius(dl, R, planeta.terrain_seed, planeta.sea_level)
		return P + d * (r + alto)
	var tomas := [
		["aire", holder.to_global(Vector3(mx * 1.6, maxf(mx, mz) * 1.3, mz * 1.8)), holder.to_global(Vector3(0, 10, 0)), 60.0],
		["lejos", en_suelo.call(Vector3(-mx * 5.0, 0, -mz * 4.0), 30.0), holder.to_global(Vector3(0, 25, 0)), 60.0],
		["francotirador", en_suelo.call(Vector3(mx + 220.0, 0, mz * 0.2), 1.6), holder.to_global(Vector3(0, 6, 0)), 18.0],
		["patio", en_suelo.call(puerta + frente * 30.0 + Vector3(12, 0, 0), 1.7), holder.to_global(Vector3(0, 14, 0)), 65.0],
		["compuerta", en_suelo.call(puerta + frente * 13.0, 2.0), holder.to_global(puerta + Vector3(0, float(pu.get("y", 0)) + 2.6, 0)), 65.0],
	]
	# El piloto arranca de pie dentro de la nave y su camara se reclama cada
	# fotograma: se apagan todas las demas mientras duran las fotos.
	for c in _main.find_children("*", "Camera3D", true, false):
		if c != cam:
			(c as Camera3D).current = false
			c.process_mode = Node.PROCESS_MODE_DISABLED
	for n in _main.find_children("*", "CharacterBody3D", true, false):
		n.process_mode = Node.PROCESS_MODE_DISABLED
	for c in _main.find_children("*", "CanvasLayer", true, false):
		(c as CanvasLayer).visible = false
	for t in tomas:
		cam.fov = float(t[3])
		cam.look_at_from_position(t[1], t[2], up)
		cam.make_current()
		await _fotogramas(10)
		var surf: Node = planeta.planet_surface
		await _espera(func(): return surf._has_patch and surf._build_task == -1, 30.0)
		for k in range(90):
			cam.make_current()
			await process_frame
		var nombre := "base_%s.png" % t[0]
		get_root().get_texture().get_image().save_png(_dir.path_join(nombre))
		print("  foto ", nombre)
	print("\n%s" % ("Todo bien" if _fallos == 0 else "%d FALLO(S)" % _fallos))
	quit(1 if _fallos else 0)
