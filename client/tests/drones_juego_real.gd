extends SceneTree

# DRONES DE MINERIA EN EL JUEGO REAL (lado cliente)
#
#     node server/tests/drones_cliente_real.js
#
# Main.tscn de verdad. El servidor de pruebas deja al piloto a unos metros de
# un asteroide (ESCENA=asteroide) o posado en un planeta (ESCENA=planeta):
#   - al minar salen los drones de la nave, se alejan y vuelven;
#   - al parar, vuelven todos y el enjambre desaparece.
# Con FOTOS=<dir> guarda como se ve, con una camara propia bien encuadrada.

const MANDOS := preload("res://tests/_a_los_mandos.gd")

var fallos := 0
var _red: Node
var _main: Node
var _dir := ""


func comprueba(n: String, c: bool, d: String = "") -> void:
	if not c:
		fallos += 1
	print("  ", "OK  " if c else "MAL ", " ", n, "   ", d)


func _initialize() -> void:
	Engine.max_fps = 60
	_dir = OS.get_environment("FOTOS")
	if _dir != "":
		DirAccess.make_dir_recursive_absolute(_dir)
	create_timer(150.0).timeout.connect(func():
		print("  MAL  el banco no termino en 150 s")
		quit(1))
	_arranca.call_deferred()


func _espera(cond: Callable, seg: float) -> bool:
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < seg * 1000.0:
		if cond.call():
			return true
		await process_frame
	return cond.call()


func _dura(seg: float) -> void:
	await _espera(func(): return false, seg)


func _foto(nombre: String) -> void:
	if _dir == "":
		return
	await process_frame
	await process_frame
	get_root().get_texture().get_image().save_png(_dir.path_join(nombre + ".png"))


func _fin() -> void:
	print("")
	print("TODO CORRECTO" if fallos == 0 else "%d FALLOS" % fallos)
	quit(0 if fallos == 0 else 1)


func _drones_fuera(dm: Node, id: String) -> Array:
	var e: Dictionary = dm._enjambres.get(id, {})
	var out := []
	for d in e.get("drones", []):
		if d["fuera"]:
			out.append(d)
	return out


func _arranca() -> void:
	var escena := OS.get_environment("ESCENA")
	var objetivo := OS.get_environment("OBJETIVO")
	_red = get_root().get_node("NetworkManager")
	_main = (load("res://scenes/Main.tscn") as PackedScene).instantiate()
	get_root().add_child(_main)
	await _dura(0.5)
	if not _red.is_connected_to_host:
		_red.socket.connect_to_url(_red.server_url)
	comprueba("conecta", await _espera(func(): return _red.is_connected_to_host, 20.0))
	_red.send_json({"type": "c_auth", "name": "PilotoDrones", "password": "BancoDrones123"})
	comprueba("entra en la nave", await _espera(func(): return _main.get("local_ship_node") != null, 25.0))
	var nave: Node3D = _main.local_ship_node
	# Se arranca de pie dentro de la nave, y el detector solo suena pilotando.
	comprueba("se sienta a los mandos", await MANDOS.sienta(self, _main))
	var dm: Node = _main.get("drones_mineria")
	comprueba("MainManager crea los drones", dm != null)
	comprueba("ve el objetivo", await _espera(func(): return _main.active_ships.has(objetivo), 15.0), objetivo)
	if dm == null or not _main.active_ships.has(objetivo):
		_fin()
		return
	if escena == "planeta" or escena == "detector":
		comprueba("posada", await _espera(func(): return bool(nave.get("is_landed")), 15.0))
	await _dura(1.5)
	var det: Node = _main.get("detector_yacimientos")
	if escena == "planeta":
		comprueba("el detector sabe que esta encima del yacimiento", det != null and not det.dentro.is_empty(),
			str(det.dentro.get("name", "")) if det else "")
	if escena == "detector":
		await _detector(det, nave)
		_fin()
		return

	_main.lock_target_by_id(objetivo)
	await _dura(0.5)
	_red.send_mine_asteroid(objetivo)
	var yo: String = _red.local_player_id
	comprueba("al minar salen los drones", await _espera(func(): return _drones_fuera(dm, yo).size() > 0, 8.0))

	# Una camara propia: de lado, viendo la nave y a donde van los drones.
	var roca: Node3D = _main.active_ships[objetivo]
	var cam := Camera3D.new()
	cam.far = 20000.0
	get_root().add_child(cam)
	# Fuera del sistema de inicio el cliente rehace la nave propia al cambiar de sistema: la de ahora.
	nave = _main.local_ship_node
	var p: Vector3 = nave.global_position
	var q: Vector3
	var arriba: Vector3
	if escena == "planeta":
		arriba = (p - roca.global_position).normalized()
		q = p
	else:
		arriba = Vector3.UP
		q = roca.global_position
	var medio := (p + q) * 0.5
	var eje := (q - p)
	var largo := maxf(eje.length(), 30.0)
	var lado := (eje.cross(arriba).normalized() if eje.length() > 1.0 else arriba.cross(Vector3.RIGHT).normalized())
	cam.global_position = medio + lado * largo * 0.9 + arriba * largo * 0.35
	if escena == "planeta":
		cam.global_position = p + lado * 70.0 + arriba * 32.0
	cam.look_at(medio, arriba)
	cam.make_current()

	var lejos := 0.0
	var t0 := Time.get_ticks_msec()
	var n := 0
	while Time.get_ticks_msec() - t0 < 9000:
		await process_frame
		for d in _drones_fuera(dm, yo):
			lejos = maxf(lejos, (d["pos"] as Vector3).distance_to(p))
		if Time.get_ticks_msec() - t0 > 900 * (n + 1) and n < 8:
			await _foto("%s_%d" % [escena, n])
			n += 1
	comprueba("se alejan de la nave", lejos > 15.0, "%.0f m" % lejos)
	var pulsos_ok: bool = dm._enjambres.has(yo) and float(dm._enjambres[yo]["t"]) < 8.0
	comprueba("van al compas de los pulsos del servidor", pulsos_ok)

	# Parar: vuelven todos y el enjambre se deshace.
	_red.send_mine_asteroid(objetivo)
	comprueba("al parar vuelven y desaparecen", await _espera(func(): return not dm._enjambres.has(yo), 10.0))
	if escena == "planeta":
		await _foto_termica(nave, "termica_encima")
	_fin()


func _detector(det: Node, nave: Node3D) -> void:
	comprueba("MainManager crea el detector", det != null)
	if det == null:
		return
	comprueba("mide la distancia al borde", det.distancia > 350.0 and det.distancia < 550.0, "%.0f m" % det.distancia)
	comprueba("fuera de la zona", det.dentro.is_empty())
	comprueba("a menos de 600 m sale en el radar", det.en_radar.size() >= 1, "%d" % det.en_radar.size())
	var pito := await _espera(func(): return det._pitido.playing, 4.0)
	comprueba("suena el pitido", pito)
	_main.escaneo_disponible_ms = 0
	_main.activar_escaneo()
	var texto: String = _main._aviso_ext
	comprueba("el escaneo da la direccion aproximada", (texto.begins_with("📡 Firma mineral débil") or texto.begins_with("📡 Firma química submarina")) and "a unos 1 km" in texto, texto)
	var planeta: Node3D = _main.active_ships.get((OS.get_environment("PLANETA_ID") if OS.has_environment("PLANETA_ID") else "planet_G0_0_1"))
	var arriba: Vector3 = (nave.global_position - planeta.global_position).normalized()
	var cont: Array = nave._contactos_radar(arriba, nave.global_transform.basis.z)
	var hay := cont.filter(func(k): return str(k.get("tipo", "")) == "yacimiento")
	comprueba("el radar de la cabina lo pinta", hay.size() == 1,
		"a %.0f m" % (Vector2(float(hay[0]["x"]), float(hay[0]["y"])).length() * 9000.0) if hay.size() else "")
	await _foto_termica(nave, "termica_a_800m")


## Foto desde la cabina con el visor termico, mirando a `hacia` (si se da).
func _foto_termica(nave: Node3D, nombre: String) -> void:
	if _dir == "":
		return
	var cam = _main.get("camera")
	var propia := get_root().get_viewport().get_camera_3d()
	if propia and propia != cam:
		propia.queue_free()
	if cam:
		cam.make_current()
		cam.cockpit_mode = true
	nave.set_cockpit_view(true)
	nave.vision = "termica"
	nave._vision_de = "termica"
	nave._barrido = 1.0
	await _dura(2.5)
	var cr = nave.get("_cristal")
	print("  [visor] freelancer=", nave.get("es_freelancer"), " en_cabina=", nave.get("_en_cabina"),
		" cristal=", cr, " material=", cr.get_surface_override_material(0) if cr else null)
	await _foto(nombre)
	nave.vision = "normal"
	nave._vision_de = "normal"
	await _dura(0.5)
	await _foto(nombre + "_normal")
