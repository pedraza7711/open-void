extends SceneTree

# LA NAVE POSADA NO PUEDE QUEDAR ATRAVESADA POR EL TERRENO
#
#     EN_MANDOS=1 DESIERTO=1 ALTO=60 \   (o SITIO=<sistema>:<planeta>:<dir> para otro sitio)
#         SCRIPT=asiento_real VENTANA=1 FOTOS=<dir> node server/tests/carga_cliente_real.js
#
# Main.tscn de verdad: la nave baja con [L] sobre un sitio de un planeta y,
# ya posada, se mide la panza TAL COMO SE DIBUJA (pivote visual, con el
# asiento aplicado) contra la funcion exacta del terreno, que es la que da
# la malla del parche de cerca. Hueco negativo = el relieve atraviesa el casco.
# Tres fotos alrededor de la nave, cada una tambien SIN la esfera lejana:
# lo que cambie es esfera pintada donde ya esta el parche (una losa con
# textura de terreno cruzando el cielo y la nave, en los planetas de canon).

const PatchTerrain = preload("res://scripts/PlanetTerrain.gd")
var ID := ""
var _red: Node
var _main: Node
var _dir := ""


func _initialize() -> void:
	Engine.max_fps = 60
	create_timer(300.0).timeout.connect(func():
		print("  MAL  el banco no termino en 300 s")
		quit(1))
	ID = OS.get_environment("PLANETA_ID")  # lo dice el lanzador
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


func _pulsa(tecla: Key) -> void:
	for pulsado in [true, false]:
		var ev := InputEventKey.new()
		ev.keycode = tecla
		ev.physical_keycode = tecla
		ev.pressed = pulsado
		Input.parse_input_event(ev)
		await process_frame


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
		return p != null and is_instance_valid(p) and p.is_entity_configured, 30.0)
	if not hay:
		print("  MAL  no aparece el planeta")
		quit(1)
		return
	var planeta: Node3D = _main.active_ships[ID]
	var nave: Node3D = _main.local_ship_node
	var R: float = planeta.planet_radius
	var P := planeta.global_position
	var semilla: float = planeta.terrain_seed
	var mar: float = planeta.sea_level
	await _espera(func(): return planeta.planet_surface._has_patch, 30.0)
	await _fotogramas(60)
	if not await _espera(func(): return bool(nave.get("can_land")), 15.0):
		print("  MAL  el servidor no ofrece aterrizar")
		quit(1)
		return
	await _pulsa(KEY_L)
	if not await _espera(func(): return bool(nave.get("is_landed")), 60.0):
		print("  MAL  no se posa")
		quit(1)
		return
	await _fotogramas(240)
	var pivote: Node3D = nave.visual_pivot
	var d := (pivote.global_position - P).normalized()
	print("  posada: modelo %s  freelancer %s  patas %d  ciudad '%s'  amarizada %s" % [
		nave.get("ship_model"), nave.get("es_freelancer"), nave._patas_nodos.size(),
		nave.get("landed_city_id"), nave.get("amarizada")])
	print("  asiento: alza %.2f  giro %.1f grados  calculado %s" % [nave._asiento_alza,
		rad_to_deg(nave._asiento_q.get_angle()), not nave._asiento_res.is_empty()])
	print("  pendiente del sitio: %.1f grados" % rad_to_deg(acos(clampf(
		PatchTerrain.surface_normal(d, R, semilla, mar).dot(d), -1.0, 1.0))))
	var xf := pivote.global_transform
	var peor := INF
	var bajo := 0
	var panza: PackedVector3Array = nave._panza_freelancer
	for q in panza:
		var w: Vector3 = xf * q - P
		var h := w.length() - PatchTerrain.surface_radius(w.normalized(), R, semilla, mar)
		peor = minf(peor, h)
		if h < 0.0:
			bajo += 1
	print("  panza: %d puntos, %d bajo el suelo, hueco minimo %.2f m" % [panza.size(), bajo, peor])

	var cam := Camera3D.new()
	cam.fov = 60.0
	cam.near = 0.3
	cam.far = 150000.0
	_main.add_child(cam)
	cam.make_current()
	var ref := Vector3.UP if absf(d.y) < 0.9 else Vector3.RIGHT
	var lado := ref.cross(d).normalized()
	for k in 3:
		var giro := lado.rotated(d, TAU * k / 3.0 + 0.4)
		var d2 := (d + giro * 34.0 / R).normalized()
		var pos := P + d2 * (PatchTerrain.surface_radius(d2, R, semilla, mar) + 6.0)
		cam.look_at_from_position(pos, pivote.global_position, d)
		await _fotogramas(20)
		var con := get_root().get_texture().get_image()
		con.save_png(_dir.path_join("posada_%d.png" % k))
		# La misma toma sin la esfera lejana. Con `layers`: su `visible` lo
		# vuelve a encender PlanetSurface en cada fotograma.
		var esfera: MeshInstance3D = planeta.planet_surface.far_sphere
		var capas := esfera.layers
		esfera.layers = 0
		await _fotogramas(6)
		var sin := get_root().get_texture().get_image()
		sin.save_png(_dir.path_join("posada_%d_sin_esfera.png" % k))
		esfera.layers = capas
		var cambia := _diferencia(con, sin)
		esfera_peor = maxf(esfera_peor, cambia)
		print("  toma %d: la esfera lejana tapa el %.2f %% de la imagen" % [k, cambia * 100.0])
	# Cerca de la nave todo lo que se ve es parche: la esfera solo puede
	# poner el horizonte lejano (medido: hasta 3,1 %). Sin recortarla en
	# Kalu V tapaba 16-41 % junto a una meseta y 7 % en una garganta.
	var ok := peor > -0.05 and esfera_peor < 0.05
	print("  RESULTADO: ", "BIEN" if ok else "MAL")
	quit(0 if ok else 1)


var esfera_peor := 0.0


# Fraccion de pixeles que cambian de forma visible.
func _diferencia(a: Image, b: Image) -> float:
	var n := 0
	var cambia := 0
	for y in range(0, a.get_height(), 2):
		for x in range(0, a.get_width(), 2):
			var ca := a.get_pixel(x, y)
			var cb := b.get_pixel(x, y)
			n += 1
			if absf(ca.r - cb.r) + absf(ca.g - cb.g) + absf(ca.b - cb.b) > 0.06:
				cambia += 1
	return float(cambia) / float(maxi(n, 1))
