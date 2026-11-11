extends SceneTree

# EL INTERIOR DE UNA BASE DEL DESIERTO, EN EL JUEGO DE VERDAD
#
#     BASE=1 BASE_A=2500 ALTO=6 NAVES_BASES_POR_PLANETA=1 NAVES_TEST_SIN_ENEMIGOS=1 SCRIPT=base_interior_real \
#         VENTANA=1 FOTOS=<dir> node server/tests/carga_cliente_real.js
#
# Se posa lejos, se baja y va (de golpe) a la compuerta del heroe de la base:
#   - ArmaSuperficie ofrece entrar ("[E] Entrar en ...") y se entra,
#   - dentro, EstacionAbandonada monta el kit de la base (bi_*) y sus salas
#     colosales de 3 x 3; se fotografia cada una desde lo alto de una esquina,
#   - desde la esclusa se sale: el piloto de superficie vuelve, a pie,
#     delante de la compuerta, y el arma de nuevo en la mano.
# Sin IA (NAVES_TEST_SIN_ENEMIGOS) para que nadie interrumpa las fotos.

const ESTACION := preload("res://scripts/EstacionAbandonada.gd")
var ID := (OS.get_environment("PLANETA_ID") if OS.has_environment("PLANETA_ID") else "planet_G0_0_1")  # el planeta lo dice el lanzador (antes, planet_jita_2)

var _red: Node
var _main: Node
var _dir := ""
var _fallos := 0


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


func _foto(nombre: String) -> void:
	if _dir == "":
		return
	await _fotogramas(3)
	get_root().get_texture().get_image().save_png(_dir.path_join(nombre + ".png"))
	print("  foto " + nombre)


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
	await _espera(func():
		var p = _main.active_ships.get(ID)
		return p != null and is_instance_valid(p) and p.is_entity_configured, 25.0)
	var planeta: Node3D = _main.active_ships.get(ID)
	var lista: Array = _red.get_bases_for_planet(ID)
	if planeta == null or lista.is_empty():
		_comprueba("aparece el planeta con su base", false)
		_fin()
		return
	var b: Dictionary = lista[0]
	var base_id := str(b.get("id"))
	var plano: Dictionary = b.get("plano", {})
	var bases: Node = planeta.get("planet_bases")
	await _espera(func(): return bases != null and bases.nodo_de(base_id) != null, 25.0)
	var holder: Node3D = bases.nodo_de(base_id)

	# --- Posarse lejos, bajarse y salir por la escotilla ---
	var nave: Node3D = _main.local_ship_node
	_red.send_land()
	await _espera(func(): return bool(nave.get("is_landed")), 40.0)
	await _fotogramas(20)
	_main.dock_in_hangar()
	await _espera(func():
		var h = _main.get("current_hangar_node")
		return h != null and is_instance_valid(h) and is_instance_valid(h.get("fps_pilot")), 15.0)
	var hangar: Node = _main.get("current_hangar_node")
	if hangar and bool(hangar.get("_dentro_de_nave")):
		await _fotogramas(30)
		hangar._sale_por_escotilla()
		await _espera(func(): return not bool(hangar.get("_dentro_de_nave")), 10.0)
	var piloto: CharacterBody3D = hangar.fps_pilot
	await _espera(func(): return hangar.get_node_or_null("ArmaSuperficie") != null, 5.0)
	var sup: Node = hangar.get_node_or_null("ArmaSuperficie")

	# --- A la compuerta del heroe ---
	var pu: Dictionary = plano.get("puerta", {})
	var frente: Vector3 = [Vector3(0, 0, -1), Vector3(1, 0, 0), Vector3(0, 0, 1), Vector3(-1, 0, 0)][int(pu.get("lado", 0))]
	var puerta := Vector3(float(pu.get("x", 0)), float(pu.get("y", 0)), float(pu.get("z", 0)))
	var up := holder.global_transform.basis.y.normalized()
	piloto.setup_orientation(up, holder.to_global(puerta + frente * 2.5 + Vector3(0, 0.3, 0)), holder.to_global(puerta + Vector3(0, 1.5, 0)))
	var listo := await _espera(func(): return sup.activo() and sup.get("_en_compuerta"), 15.0)
	_comprueba("junto a la compuerta ofrece entrar", listo, str(sup.get("_pie").text) if sup.get("_pie") else "")
	await _foto("int_00_compuerta")
	_red.send_base_entra(base_id)
	var dentro := await _espera(func(): return _main.get("estacion_sesion") != null, 10.0)
	_comprueba("entra en el interior de la base", dentro)
	if not dentro:
		_fin()
		return
	var ses: Node = _main.estacion_sesion
	await _fotogramas(60)
	var est: Node3D = ses.estacion
	_comprueba("  con el kit de la base", str(est.get("_pre")) == "bi_")
	_comprueba("  y el desembarco de fuera en pausa", hangar.process_mode == Node.PROCESS_MODE_DISABLED)
	await _foto("int_01_esclusa")

	# --- Las colosales, desde lo alto de una esquina ---
	var desc: Dictionary = ses.datos.get("desc", {})
	var vistas := {}
	var cam := Camera3D.new()
	cam.fov = 75.0
	cam.cull_mask = ESTACION.CAPA_VISUAL
	cam.environment = ses.piloto.camera.environment
	est.add_child(cam)
	var C := float(desc.get("celda", 8.0))
	for c in desc.get("celdas", []):
		if int(c.get("tam", 2)) != 3 or int(c.get("parte", -1)) != 0 or vistas.has(str(c["mod"])):
			continue
		vistas[str(c["mod"])] = true
		var x0 := float(c["x"]) * C
		var z0 := float(c["z"]) * C
		var centro := Vector3(x0 + C, 0.0, z0 + C)
		# El piloto dentro de la sala (para que se vea: solo se dibuja lo cercano).
		ses.piloto.setup_orientation(Vector3.UP, est.to_global(centro + Vector3(C * 0.5, 0.1, 0.0)), est.to_global(centro))
		await _fotogramas(10)
		cam.global_position = est.to_global(Vector3(x0 - 3.0, 5.6, z0 - 3.0))
		cam.look_at(est.to_global(centro + Vector3(0, 1.2, 0)), Vector3.UP)
		cam.make_current()
		await _fotogramas(25)
		await _foto("int_sala_" + str(c["mod"]))
		# Y a la altura de los ojos, desde una puerta.
		cam.global_position = est.to_global(centro + Vector3(C * 1.45, 1.7, 0.0))
		cam.look_at(est.to_global(centro + Vector3(0, 1.8, 0)), Vector3.UP)
		await _fotogramas(10)
		await _foto("int_sala_" + str(c["mod"]) + "_ojos")
	_comprueba("hay un centro de mando colosal", vistas.has("mando_central"), str(vistas.keys()))
	cam.queue_free()
	ses.piloto.camera.make_current()

	# --- Fuera, por la esclusa ---
	var sal: Dictionary = desc.get("entrada", {}).get("salida", {})
	ses.piloto.setup_orientation(Vector3.UP, est.to_global(Vector3(float(sal.get("px", 0)), 0.1, float(sal.get("pz", 0)) + 0.5)),
		est.to_global(Vector3(0, 1.5, -10)))
	await _fotogramas(20)
	_red.send_estacion_sale()
	var fuera := await _espera(func(): return _main.get("estacion_sesion") == null, 10.0)
	_comprueba("sale de la base", fuera)
	await _fotogramas(30)
	_comprueba("  y el desembarco de fuera vuelve", hangar.process_mode != Node.PROCESS_MODE_DISABLED)
	await _espera(func(): return bases.nodo_de(base_id) != null, 10.0)
	holder = bases.nodo_de(base_id)
	var d := holder.to_local(piloto.global_position) - puerta
	_comprueba("  a pie, delante de la compuerta", Vector2(d.x, d.z).length() < 5.0, "%.1f m" % Vector2(d.x, d.z).length())
	var arma := await _espera(func(): return sup.activo() and sup.arma != null and is_instance_valid(sup.arma), 10.0)
	_comprueba("  con el arma otra vez en la mano", arma)
	await _fotogramas(30)
	await _foto("int_02_fuera")
	_fin()
