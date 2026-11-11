extends SceneTree

# JUGAR EN UN PLANETA GENERADO (lado cliente)
#
#     VENTANA=1 FOTOS=<dir> node server/tests/jugar_generado_real.js
#
# Main.tscn de verdad contra el servidor. El piloto arranca de pie dentro
# de su nave, 80 m sobre campo abierto de Luuman V (exotico purpura, el
# planeta generado del sistema de inicio), y hace lo que haria un jugador:
#   - se sienta a los mandos (por el camino del juego: el interior);
#   - [L] aterriza: la nave se posa en el terreno, no en una ciudad;
#   - [H] le levanta y le deja DENTRO de su nave (el interior caminable); va a
#     la escotilla y [E]: queda a pie junto a la nave, sobre el suelo. ([H]
#     dentro es volver a los mandos, no bajarse);
#   - camina unos segundos hacia delante: avanza de verdad y NO atraviesa el
#     suelo ni flota (la altura del piloto sigue al terreno de la receta);
#   - el aire que respira es el de su suelo: el ambiente lleva la paleta
#     derivada del planeta.
# Con FOTOS: bajando, posada, a pie, y mirando la nave; juntas en jugar.png.

const PatchTerrain = preload("res://scripts/PlanetTerrain.gd")
const MANDOS := preload("res://tests/_a_los_mandos.gd")
# El planeta y el sistema los dice el lanzador (server/tests/jugar_generado_real.js):
# desde el wipe del 15/10/2026, el del sistema de inicio (o su luna, con GRANDE=luna).
var ID := OS.get_environment("PLANETA_ID")
var SISTEMA := OS.get_environment("PLANETA_SISTEMA")

var fallos := 0
var _red: Node
var _main: Node
var _dir := ""
var _fotos: Array = []


func comprueba(n: String, c: bool, d: String = "") -> void:
	if not c:
		fallos += 1
	print("  ", "OK  " if c else "MAL ", " ", n, "   ", d)


func _initialize() -> void:
	Engine.max_fps = 60
	create_timer(380.0).timeout.connect(func():
		print("  MAL  el banco no termino en 380 s")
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


func _foto(nombre: String, rotulo: String) -> void:
	if _dir == "":
		return
	await _fotogramas(4)
	var ruta := _dir.path_join(nombre + ".png")
	get_root().get_texture().get_image().save_png(ruta)
	_fotos.append([ruta, rotulo])


# Una foto desde FUERA de la nave: la camara del juego, con el piloto a los
# mandos, esta dentro de la cabina y no enseña el planeta.
func _foto_fuera(nave: Node3D, arriba: Vector3, nombre: String, rotulo: String) -> void:
	if _dir == "":
		return
	var antes := get_root().get_viewport().get_camera_3d()
	var cam := Camera3D.new()
	cam.fov = 65.0
	cam.far = 150000.0
	cam.near = 0.5
	_main.add_child(cam)
	var lado := arriba.cross(Vector3.UP if absf(arriba.y) < 0.9 else Vector3.RIGHT).normalized()
	cam.look_at_from_position(nave.global_position + lado * 70.0 + arriba * 25.0, nave.global_position, arriba)
	cam.make_current()
	await _fotogramas(45)
	await _foto(nombre, rotulo)
	cam.queue_free()
	if antes != null and is_instance_valid(antes):
		antes.make_current()
	await process_frame


func _pulsa(tecla: Key) -> void:
	for pulsado in [true, false]:
		var ev := InputEventKey.new()
		ev.keycode = tecla
		ev.physical_keycode = tecla
		ev.pressed = pulsado
		Input.parse_input_event(ev)
		await process_frame


func _fin() -> void:
	print("")
	print("TODO CORRECTO" if fallos == 0 else "%d FALLOS" % fallos)
	await _cierra_ordenado()
	quit(0 if fallos == 0 else 1)


# Salir con Main montado y el parche de un planeta construyendose en otro
# hilo hacia que Godot reventara al cerrar (0xC0000005) sin ventana, despues
# de TODO CORRECTO: el banco pasaba y el proceso fallaba. Se espera a que no
# quede ninguna tarea de superficie y se libera Main antes de salir.
func _cierra_ordenado() -> void:
	if _main == null or not is_instance_valid(_main):
		return
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 15000:
		var ocupado := false
		for n in _main.active_ships.values():
			if not is_instance_valid(n):
				continue
			var su = n.get("planet_surface")
			if su != null and is_instance_valid(su) and (su._build_task != -1 or su._sembrado_task != -1 or su._pasto_task != -1):
				ocupado = true
		if not ocupado:
			break
		await process_frame
	var interior: Node = _main.get("current_hangar_node")
	if interior != null and is_instance_valid(interior):
		interior.queue_free()
	_main.queue_free()
	for i in range(10):
		await process_frame


# Altura sobre el terreno de la receta (o sobre el agua) en el punto `p`.
func _sobre_suelo(planeta: Node3D, p: Vector3) -> float:
	var rel := p - planeta.global_position
	return rel.length() - PatchTerrain.surface_radius(rel.normalized(), planeta.planet_radius,
		planeta.terrain_seed, planeta.sea_level)


func _arranca() -> void:
	_red = get_root().get_node("NetworkManager")
	_main = (load("res://scenes/Main.tscn") as PackedScene).instantiate()
	get_root().add_child(_main)
	await _fotogramas(30)
	if not _red.is_connected_to_host:
		_red.socket.connect_to_url(_red.server_url)
	comprueba("conecta", await _espera(func(): return _red.is_connected_to_host, 20.0))
	_red.send_json({"type": "c_auth", "name": OS.get_environment("PILOTO"), "password": "BancoIFCS123"})
	comprueba("entra en la nave", await _espera(func(): return _main.get("local_ship_node") != null, 25.0))
	comprueba("en " + SISTEMA, await _espera(func(): return _red.current_system_id == SISTEMA, 15.0))
	comprueba("Luuman V esta montado", await _espera(func():
		var p = _main.active_ships.get(ID)
		return p != null and is_instance_valid(p) and p.is_entity_configured and p.planet_surface != null, 20.0))
	var planeta: Node3D = _main.active_ships.get(ID)
	if planeta == null:
		await _fin()
		return

	print("--- A los mandos ---")
	# Como un jugador: ante el asiento y [E] (tests/_a_los_mandos.gd).
	comprueba("a los mandos, como un jugador", await MANDOS.sienta(self, _main))
	comprueba("sentado a los mandos", await _espera(func(): return (_main.get("current_hangar_node") == null
		and not bool(_main.local_ship_node.get("is_parked"))), 10.0))
	var nave: Node3D = _main.local_ship_node
	var alt0 := _sobre_suelo(planeta, nave.global_position)
	comprueba("en el aire sobre Luuman V", alt0 > 40.0 and alt0 < 120.0, "%.0f m" % alt0)
	# Que el parche de terreno este hecho bajo la nave antes de la foto.
	await _espera(func(): return planeta.planet_surface._has_patch, 30.0)
	var sol := (_main.get_node("StarLight") as DirectionalLight3D).global_transform.basis.z.normalized()
	var arriba := (nave.global_position - planeta.global_position).normalized()
	comprueba("el sitio esta de dia", arriba.dot(sol) > 0.3, "sol a %.0f grados sobre el horizonte" % rad_to_deg(asin(clampf(arriba.dot(sol), -1.0, 1.0))))
	await _fotogramas(120)
	await _foto_fuera(nave, arriba, "1_bajando", "A 80 m: antes de aterrizar")

	print("--- [L] aterrizar ---")
	comprueba("el servidor ofrece aterrizar", await _espera(func(): return bool(nave.get("can_land")), 10.0))
	await _pulsa(KEY_L)
	var posada := await _espera(func(): return bool(nave.get("is_landed")), 60.0)
	comprueba("se posa", posada, "a %.1f m del suelo" % _sobre_suelo(planeta, nave.global_position))
	comprueba("en campo abierto, no en una ciudad", str(nave.get("landed_city_id")) == "")
	await _fotogramas(150)
	await _foto_fuera(nave, arriba, "2_posada", "Posada en campo abierto")
	if not posada:
		await _hoja()
		await _fin()
		return

	print("--- Salir por la escotilla ---")
	# Asi se juega hoy: posada, [H] levanta al piloto y le deja DENTRO de su
	# nave (el interior caminable). Ahi [H] es volver a los mandos. Para pisar
	# el planeta se va a la escotilla y se pulsa [E], como en
	# client/tests/interior_salida_escotilla.gd.
	# Posada, el piloto sigue a los mandos: [H] le levanta y le deja dentro.
	await _fotogramas(30)
	await _pulsa(KEY_H)
	comprueba("[H] le levanta: dentro de su nave", await _espera(func():
		var h = _main.get("current_hangar_node")
		return h != null and is_instance_valid(h) and bool(h.get("_dentro_de_nave")), 20.0))
	var hangar: Node = _main.get("current_hangar_node")
	if hangar == null:
		await _hoja()
		await _fin()
		return
	await _fotogramas(30)
	hangar._near_salida_interior = true
	hangar._on_pilot_interact()
	comprueba("[E] en la escotilla: sale al terreno", await _espera(func(): return not bool(hangar.get("_dentro_de_nave")), 10.0))
	var piloto: Node3D = hangar.get("fps_pilot")
	if piloto == null or not is_instance_valid(piloto):
		await _hoja()
		await _fin()
		return
	await _fotogramas(120)
	var h0 := _sobre_suelo(planeta, piloto.global_position)
	var dpil := (piloto.global_position - planeta.global_position).normalized()
	var r_ex: float = PatchTerrain.surface_radius(dpil, planeta.planet_radius, planeta.terrain_seed, planeta.sea_level)
	print("  piloto: planeta=", piloto.get("planet_node"), " suelo_bajo-exacto=%.3f m, nadando=%s, distancia-exacto=%.3f" % [
		float(piloto._suelo_bajo(dpil, planeta.planet_radius, planeta.terrain_seed, planeta.sea_level)) - r_ex,
		piloto.get("nadando"), (piloto.global_position - planeta.global_position).length() - r_ex])
	comprueba("de pie sobre el suelo, ni hundido ni flotando", h0 > -0.5 and h0 < 3.0, "%.2f m" % h0)
	comprueba("junto a su nave", piloto.global_position.distance_to(nave.global_position) < 40.0,
		"a %.1f m" % piloto.global_position.distance_to(nave.global_position))
	await _foto("3_a_pie", "A pie, recién bajado")

	print("--- Caminar ---")
	var p0 := piloto.global_position
	piloto.usar_mando = true
	piloto.mando = Vector2(0, -1)
	var peor_alto := -INF
	var peor_bajo := INF
	for i in range(240):
		await process_frame
		var hh := _sobre_suelo(planeta, piloto.global_position)
		peor_alto = maxf(peor_alto, hh)
		peor_bajo = minf(peor_bajo, hh)
	piloto.mando = Vector2.ZERO
	var andado := piloto.global_position.distance_to(p0)
	comprueba("avanza de verdad", andado > 4.0, "%.1f m en 4 s" % andado)
	comprueba("siguiendo el terreno: no se hunde ni flota", peor_bajo > -0.6 and peor_alto < 3.0,
		"entre %.2f y %.2f m sobre el suelo" % [peor_bajo, peor_alto])
	var nave_amb: Node = _main.local_ship_node
	# Todo planeta es de receta desde el wipe: todos traen paleta propia.
	if true:
		comprueba("el aire es el de su suelo (paleta derivada)", (nave_amb.ambiente != null
			and not nave_amb.ambiente._paleta_planeta.is_empty()))
	await _fotogramas(30)
	await _foto("4_caminando", "Caminando")
	# Mirar la nave: el piloto se da la vuelta. La vista la lleva su `yaw`, no
	# la rotacion del nodo (girar el nodo no movia la camara).
	piloto.yaw += PI
	await _fotogramas(60)
	await _foto("5_la_nave", "Mirando atrás, a la nave")
	piloto.usar_mando = false
	await _hoja()
	await _fin()


func _hoja() -> void:
	if _dir == "" or _fotos.is_empty():
		return
	var vp := get_root()
	var interior: Node = _main.get("current_hangar_node")
	if interior != null and is_instance_valid(interior):
		interior.queue_free()
	_main.queue_free()
	await process_frame
	var ancho := 560
	var alto := 315
	var filas := int(ceil(_fotos.size() / 2.0))
	vp.size = Vector2i(24 * 2 + ancho * 2 + 16, filas * (alto + 50) + 20)
	var fondo := ColorRect.new()
	fondo.color = Color(0.06, 0.07, 0.09)
	fondo.size = Vector2(vp.size)
	vp.add_child(fondo)
	for k in range(_fotos.size()):
		var x := 24 + (k % 2) * (ancho + 16)
		var y := 14 + (k / 2) * (alto + 50)
		var et := Label.new()
		et.text = OS.get_environment("PLANETA_NOMBRE") + " · " + str(_fotos[k][1])
		et.position = Vector2(x, y)
		et.add_theme_font_size_override("font_size", 22)
		fondo.add_child(et)
		var im := Image.load_from_file(str(_fotos[k][0]))
		if im == null:
			continue
		var tr := TextureRect.new()
		tr.texture = ImageTexture.create_from_image(im)
		tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		tr.position = Vector2(x, y + 34)
		tr.size = Vector2(ancho, alto)
		tr.clip_contents = true
		fondo.add_child(tr)
	await _fotogramas(12)
	vp.get_texture().get_image().save_png(_dir.path_join("jugar.png"))
	print("  hoja ", _dir.path_join("jugar.png"))
