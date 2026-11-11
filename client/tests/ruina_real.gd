extends SceneTree

# UNA RUINA EN EL JUEGO DE VERDAD (planeta del inicio)
#
#     RUINA=wreck SCRIPT=ruina_real VENTANA=1 FOTOS=<dir> node server/tests/carga_cliente_real.js
#     (RUINA=outpost|wreck|station_ruin, o 0/1/2; SIN_RUINAS=1 no las dibuja)
#
# El lanzador deja la nave 60 m sobre el centro de la ruina (server/ruinas.js). Aqui se espera a que
# llegue el poi con su plano, se comprueba que PlanetCity la monta con RuinasPlaneta.gd (piezas,
# colision, a ras del suelo) y una camara libre la fotografia desde el aire y a pie de varias
# piezas. Mide los fps mirando la ruina con ella y sin ella.

const PatchTerrain = preload("res://scripts/PlanetTerrain.gd")
# (en tiempo de ejecucion: precargado, compila antes que los autoloads y falla por NetworkManager)
var PUEBLO: GDScript = null
var ID := (OS.get_environment("PLANETA_ID") if OS.has_environment("PLANETA_ID") else "planet_G0_0_1")

var _red: Node
var _main: Node
var _dir := ""
var _fallos := 0


func _initialize() -> void:
	Engine.max_fps = 0 if OS.get_environment("SIN_VSYNC") != "" else 60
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


var _cam: Camera3D
var _planeta: Node3D


func _foto(nombre: String) -> void:
	await _fotogramas(10)
	var surf: Node = _planeta.planet_surface
	if surf:
		await _espera(func(): return surf._has_patch and surf._build_task == -1, 30.0)
	for k in range(60):
		_cam.make_current()
		await process_frame
	if _dir == "":
		return
	var img := get_root().get_viewport().get_texture().get_image()
	img.save_png(_dir.path_join(nombre + ".png"))


func _fps(seg: float) -> float:
	await _fotogramas(10)
	var t0 := Time.get_ticks_msec()
	var n := 0
	while Time.get_ticks_msec() - t0 < seg * 1000.0:
		await process_frame
		n += 1
	return n / ((Time.get_ticks_msec() - t0) / 1000.0)


func _arranca() -> void:
	PUEBLO = load("res://scripts/PuebloDesierto.gd")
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
	var rid := OS.get_environment("RUINA_ID")
	# (las lambdas capturan por valor: se busca dentro y se vuelve a buscar fuera)
	await _espera(func(): return planeta.find_child("Ruina_" + rid, true, false) != null, 30.0)
	var ruina := planeta.find_child("Ruina_" + rid, true, false) as Node3D
	_comprueba("PlanetCity monta la ruina con RuinasPlaneta.gd", ruina != null, rid)
	if ruina == null:
		quit(1)
		return
	var plano: Dictionary = ruina.get("plano")
	var piezas: Array = plano.get("piezas", [])
	print("  ruina %s (%s): %d piezas, radio %s m" % [rid, plano.get("tipo"), piezas.size(), plano.get("radio")])
	var mallas := 0
	for h in ruina.get_children():
		if h is MultiMeshInstance3D and (h as MultiMeshInstance3D).multimesh.mesh != null:
			mallas += 1
	var tipos := {}
	for p in piezas:
		tipos[str(p.get("n"))] = true
	_comprueba("cargan todas las mallas del kit", mallas == tipos.size(), "%d de %d" % [mallas, tipos.size()])
	var cuerpo := ruina.get_node_or_null("Estructura")
	_comprueba("las piezas tienen colision", cuerpo != null and cuerpo.get_child_count() > 20,
		"%d cajas" % (cuerpo.get_child_count() if cuerpo else 0))

	# a ras del suelo: la y de cada pieza contra el terreno del cliente en su sitio
	var P := planeta.global_position
	var R: float = planeta.planet_radius
	var peor := 0.0
	for p in piezas:
		var w := ruina.to_global(Vector3(float(p["x"]), float(p["y"]), float(p["z"])))
		var dl: Vector3 = planeta.global_transform.basis.inverse() * (w - P).normalized()
		var r_t: float = PatchTerrain.surface_radius(dl, R, planeta.terrain_seed, planeta.sea_level)
		var d := (w - P).length() - r_t
		if d > peor:
			peor = d
	_comprueba("ninguna pieza flota sobre el terreno del cliente", peor < 0.3, "la mas alta %.2f m" % peor)
	# Y contra el terreno DIBUJADO (el parche): la cuenta puede cuadrar y la malla no.
	var sup := planeta.find_child("PlanetSurface", true, false)
	if sup != null and sup.has_method("altura_vista"):
		await _fotogramas(120)
		var peor_v := 0.0
		for p in piezas:
			var w := ruina.to_global(Vector3(float(p["x"]), float(p["y"]), float(p["z"])))
			var dl: Vector3 = planeta.global_transform.basis.inverse() * (w - P).normalized()
			var r_v: float = sup.altura_vista(dl)
			var d := (w - P).length() - r_v
			print("    %-22s sobre lo dibujado %+.2f m" % [str(p["n"]), d])
			peor_v = maxf(peor_v, d)
		_comprueba("ninguna pieza flota sobre el terreno DIBUJADO", peor_v < 0.5, "la mas alta %.2f m" % peor_v)

	# fotos
	var cam := Camera3D.new()
	cam.fov = 60.0
	cam.near = 0.2
	cam.far = 150000.0
	_main.add_child(cam)
	cam.make_current()
	_cam = cam
	_planeta = planeta
	# (como pueblo_real: fuera las otras camaras, el piloto y el HUD)
	for c in _main.find_children("*", "Camera3D", true, false):
		if c != cam:
			(c as Camera3D).current = false
			c.process_mode = Node.PROCESS_MODE_DISABLED
	for nn in _main.find_children("*", "CharacterBody3D", true, false):
		nn.process_mode = Node.PROCESS_MODE_DISABLED
	for c in _main.find_children("*", "CanvasLayer", true, false):
		(c as CanvasLayer).visible = false
	var up := ruina.global_transform.basis.y.normalized()
	var sobre := func(x: float, z: float, alto: float) -> Vector3:
		var w := ruina.to_global(Vector3(x, 0.0, z))
		var dl: Vector3 = planeta.global_transform.basis.inverse() * (w - P).normalized()
		var r_t: float = PatchTerrain.surface_radius(dl, R, planeta.terrain_seed, planeta.sea_level)
		return P + (w - P).normalized() * (r_t + alto)
	var centro: Vector3 = sobre.call(0.0, 0.0, 2.0)
	# LLEGADA=1: como un jugador que llega volando y se baja a pie (05/11/2026: la ruina se vio
	# flotando sobre un suelo liso). La camara viene desde 3 km a 300 m de alto, baja sobre la
	# ruina y luego "camina" por ella; cada segundo, cuanto flota la peor pieza sobre lo DIBUJADO.
	if OS.get_environment("LLEGADA") != "":
		var sup2 := planeta.find_child("PlanetSurface", true, false)
		var flota := func() -> Vector2:
			var Pn := planeta.global_position
			var peor2 := -INF
			for p in piezas:
				var w := ruina.to_global(Vector3(float(p["x"]), float(p["y"]), float(p["z"])))
				var dl: Vector3 = planeta.global_transform.basis.inverse() * (w - Pn).normalized()
				peor2 = maxf(peor2, (w - Pn).length() - float(sup2.altura_vista(dl)))
			var cd: Vector3 = planeta.global_transform.basis.inverse() * (cam.global_position - Pn).normalized()
			var pc = sup2.get("_patch_center")
			var lejos_c := (cd.distance_to(pc) * R) if pc is Vector3 else -1.0
			return Vector2(peor2, lejos_c)
		var ruta: Array = []
		for i in range(30):   # 30 s volando: de 3 km a 300 m de alto hasta 130 m, a 300 m de la ruina
			var f := float(i) / 29.0
			ruta.append([sobre.call(lerpf(3000.0, 300.0, f), 600.0 * (1.0 - f), lerpf(300.0, 130.0, f)), 1.0])
		for i in range(5):    # 5 s parado ahi (el parche se hace grande, centrado ahi)
			ruta.append([sobre.call(300.0, 0.0, 130.0), 1.0])
		for i in range(5):    # 5 s bajando al suelo, alli mismo
			ruta.append([sobre.call(300.0, 0.0, lerpf(130.0, 1.7, float(i + 1) / 5.0)), 1.0])
		for i in range(10):   # 10 s andando hasta la ruina (a ~26 m/s: el banco no tiene todo el dia)
			ruta.append([sobre.call(lerpf(300.0, 40.0, float(i + 1) / 10.0), 0.0, 1.7), 1.0])
		for i in range(20):   # 20 s a pie, dando vueltas a 40 m del centro
			var a := TAU * float(i) / 20.0
			ruta.append([sobre.call(cos(a) * 40.0, sin(a) * 40.0, 1.7), 1.0])
		var peor_l := -INF
		var n_paso := 0
		for paso in ruta:
			n_paso += 1
			var desde: Vector3 = cam.global_position
			var hasta: Vector3 = paso[0]
			var t0 := Time.get_ticks_msec()
			while Time.get_ticks_msec() - t0 < int(float(paso[1]) * 1000.0):
				var k: float = float(Time.get_ticks_msec() - t0) / (float(paso[1]) * 1000.0)
				cam.global_position = desde.lerp(hasta, k)
				cam.look_at(sobre.call(0.0, 0.0, 2.0), up)
				await process_frame
			var m: Vector2 = flota.call()
			peor_l = maxf(peor_l, m.x) if n_paso > 50 else peor_l
			print("    llegada %2d: peor pieza %+.2f m sobre lo dibujado, camara a %.0f m del centro del parche" % [n_paso, m.x, m.y])
		await _foto("ruina_llegada_a_pie")
		_comprueba("a pie tras llegar volando, nada flota", peor_l < 0.5, "%.2f m" % peor_l)
	for k in range(3):
		var ang := TAU * k / 3.0 + 0.4
		cam.global_position = sobre.call(cos(ang) * 150.0, sin(ang) * 150.0, 70.0)
		cam.look_at(centro, up)
		await _foto("ruina_aire_%d" % k)
	# a pie, junto a las tres piezas mas grandes
	var grandes := piezas.duplicate()
	var alto_de := func(p) -> float:
		return float(((PUEBLO.kit().get("alturas", {}) as Dictionary).get(str(p["n"]), 1.0)))
	grandes.sort_custom(func(a, b): return alto_de.call(a) > alto_de.call(b))
	for k in range(mini(3, grandes.size())):
		var p: Dictionary = grandes[k]
		var px := float(p["x"])
		var pz := float(p["z"])
		var dir2 := Vector2(px, pz).normalized() if Vector2(px, pz).length() > 1.0 else Vector2(1, 0)
		var dist := maxf(14.0, alto_de.call(p) * 1.6)
		var desde := Vector2(px, pz) + dir2.rotated(0.7) * dist
		cam.global_position = sobre.call(desde.x, desde.y, 1.7)
		cam.look_at(sobre.call(px, pz, alto_de.call(p) * 0.35), up)
		await _foto("ruina_pie_%d_%s" % [k, str(p["n"])])

	# fps mirando la ruina desde el aire, con y sin ella
	cam.global_position = sobre.call(80.0, 80.0, 45.0)
	cam.look_at(centro, up)
	var con := await _fps(4.0)
	ruina.visible = false
	var sin := await _fps(4.0)
	ruina.visible = true
	print("  medida fps: con la ruina %.1f, sin ella %.1f" % [con, sin])
	_comprueba("la ruina cuesta poco", con >= sin - 6.0, "%.1f / %.1f fps" % [con, sin])

	print("TODO CORRECTO" if _fallos == 0 else "FALLOS: %d" % _fallos)
	quit(0 if _fallos == 0 else 1)
