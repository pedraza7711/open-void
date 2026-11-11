extends SceneTree

# EL ARMA DE OTRO JUGADOR, EN EL JUEGO DE VERDAD
#
#     NAVES_TEST_SIN_ENEMIGOS=1 BASE=1 BASE_A=2500 ALTO=6 NAVES_BASES_POR_PLANETA=1 TIRADOR=1 #         SCRIPT=arma_remota_real VENTANA=1 FOTOS=<dir> node server/tests/carga_cliente_real.js
#
# "Tirador" (server/tests/_companero_tirador.js) se baja junto a la base con
# la pistola en la mano y dispara cada 1,5 s. PilotoCarga se baja tambien y
# lo mira de lado. Su cuerpo (ShipController, avatar remoto) tiene que
# empuñar la pistola apuntando al frente (no los brazos caidos), dar el
# golpe de cada disparo y que el rayo le salga de la boca del arma.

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


func _tecla(k: Key, si: bool) -> void:
	var e := InputEventKey.new()
	e.keycode = k
	e.physical_keycode = k
	e.pressed = si
	Input.parse_input_event(e)


func _comprueba(nombre: String, ok: bool, detalle := "") -> void:
	if not ok:
		_fallos += 1
	print("  %s  %s   %s" % ["OK " if ok else "MAL", nombre, detalle])


func _foto(nombre: String) -> void:
	if _dir == "":
		return
	await _fotogramas(3)
	var img := get_root().get_texture().get_image()
	img.save_png(_dir.path_join(nombre + ".png"))
	print("  foto " + nombre)
	Engine.time_scale = 1.0


# Espera a poder disparar (recargando si hace falta) y dispara.
func _dispara(arma: Node) -> void:
	await _espera(func(): return not arma.recargando() and arma.ahora() - arma._ultimo > 0.8, 5.0)
	if arma.cargador <= 0:
		arma.recarga()
		await _espera(func(): return arma.cargador > 0 and not arma.recargando(), 8.0)
	# El rayo se apaga en 0,16 s y con la ventana el juego va lento: a camara
	# lenta hasta la foto, para que salga (y el retroceso, a medias).
	Engine.time_scale = 0.08
	arma.dispara()
	await _fotogramas(2)


# Una foto desde el costado derecho del piloto, a la altura del pecho, con
# una camara de paso: desde detras el cuerpo tapa el arma.
func _foto_lado(nombre: String, av: Node3D) -> void:
	if _dir == "":
		return
	var antes := get_root().get_camera_3d()
	var cam := Camera3D.new()
	cam.fov = 50.0
	av.get_parent().add_child(cam)
	var b := av.global_basis
	var k := b.y.length()
	var x := b.x.normalized()
	var y := b.y.normalized()
	var z := b.z.normalized()
	var pecho := av.global_position + y * 1.3 * k
	cam.global_position = pecho + (x * 2.4 - z * 1.2 + y * 0.2) * k
	cam.look_at(pecho - z * 0.7 * k, y)
	cam.make_current()
	await _foto(nombre)
	if antes:
		antes.make_current()
	cam.queue_free()


func _fin() -> void:
	print("TODO CORRECTO" if _fallos == 0 else "%d FALLOS" % _fallos)
	quit(0 if _fallos == 0 else 1)


func _arranca() -> void:
	_red = get_root().get_node("NetworkManager")
	_red.base_cae.connect(func(d): _caidas.append(d))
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
		_fin()
		return
	var planeta: Node3D = _main.active_ships[ID]
	var lista: Array = _red.get_bases_for_planet(ID)
	if lista.is_empty():
		_comprueba("llega la base", false)
		_fin()
		return
	var b: Dictionary = lista[0]
	var base_id := str(b.get("id"))
	var plano: Dictionary = b.get("plano", {})
	var bases: Node = planeta.get("planet_bases")
	await _espera(func(): return bases != null and bases.nodo_de(base_id) != null, 25.0)
	var holder: Node3D = bases.nodo_de(base_id) if bases else null
	_comprueba("la base se monta a 2,5 km", holder != null)
	if holder == null:
		_fin()
		return

	# --- Posarse y bajarse lejos ---
	var nave: Node3D = _main.local_ship_node
	_red.send_land()
	var posada := await _espera(func(): return bool(nave.get("is_landed")), 40.0)
	_comprueba("la nave se posa lejos de la base", posada)
	await _fotogramas(20)
	_main.dock_in_hangar()
	await _espera(func():
		var h = _main.get("current_hangar_node")
		return h != null and is_instance_valid(h) and is_instance_valid(h.get("fps_pilot")), 15.0)
	var hangar: Node = _main.get("current_hangar_node")
	# Con interior (la nave arranca dentro): se sale por la escotilla.
	if hangar and bool(hangar.get("_dentro_de_nave")):
		await _fotogramas(30)
		hangar._sale_por_escotilla()
		await _espera(func(): return not bool(hangar.get("_dentro_de_nave")), 10.0)
	var piloto: CharacterBody3D = hangar.fps_pilot if hangar else null
	_comprueba("el piloto se baja", piloto != null and not bool(hangar.get("_dentro_de_nave")))
	await _espera(func(): return hangar != null and hangar.get_node_or_null("ArmaSuperficie") != null, 5.0)
	var sup: Node = hangar.get_node_or_null("ArmaSuperficie") if hangar else null
	_comprueba("lleva ArmaSuperficie, dormido", sup != null and not sup.activo())
	if piloto == null or sup == null:
		_fin()
		return

	# --- A un sitio con un guardia a la vista ---
	var P := planeta.global_position
	var R: float = planeta.planet_radius
	var en_suelo := func(local: Vector3, alto: float) -> Vector3:
		var w := holder.to_global(local)
		var d := (w - P).normalized()
		var dl: Vector3 = planeta.global_transform.basis.inverse() * d
		var r: float = PatchTerrain.surface_radius(dl, R, planeta.terrain_seed, planeta.sea_level)
		return P + d * (r + alto)
	# --- De pie a un lado del tirador (en -6, 80), mirandole ---
	var sitio: Vector3 = en_suelo.call(Vector3(5, 0, 84), 0.05)
	var up := (sitio - P).normalized()
	var tirador_g: Vector3 = en_suelo.call(Vector3(-6, 0, 80), 1.2)
	piloto.setup_orientation(up, sitio + up * 0.2, tirador_g)
	await _espera(func(): return sup.activo(), 15.0)
	var yo := str(_red.local_player_id)
	var cuerpo: Node3D = null
	var buscar := func() -> Node3D:
		for n in get_root().get_tree().get_nodes_in_group("avatar_remoto"):
			if n.is_visible_in_tree() and str(n.name) != "AvatarAPie_" + yo:
				return n.get_node_or_null("Malla") as Node3D
		return null
	await _espera(func(): return buscar.call() != null, 40.0)
	cuerpo = buscar.call()
	_comprueba("se ve al otro jugador a pie", cuerpo != null,
		"yo=%s avatares=%s naves=%s" % [yo, str(get_root().get_tree().get_nodes_in_group("avatar_remoto").map(func(n): return "%s %s" % [n.name, n.is_visible_in_tree()])),
		str(_main.active_ships.keys().map(func(k): return "%s:%s:%s" % [k, _main.active_ships[k].get("entity_type"), _main.active_ships[k].get("is_on_foot")]).filter(func(t): return not str(t).begins_with("planet") and not str(t).begins_with("npc")))])
	if cuerpo == null:
		_fin()
		return
	await _espera(func(): return cuerpo.equipo != null and str(cuerpo.equipo.arma_actual) != "", 10.0)
	_comprueba("  con la pistola en la mano", str(cuerpo.equipo.arma_actual) == "Pistola", str(cuerpo.equipo.arma_actual))
	_comprueba("  empuñandola (pose de apuntar)", cuerpo.empuna())
	_comprueba("  apuntando a donde mira (con su cabeceo)", cuerpo.get("mira") != null)
	var nodo: Node3D = cuerpo.nodo_arma()
	_comprueba("  y el arma se ve", nodo != null and nodo.is_visible_in_tree())
	# Sus disparos: el golpe en el cuerpo y el rayo desde la boca.
	var suyos := []
	_red.mano_disparo.connect(func(d):
		if str(d.get("por", "")) != yo and not str(d.get("por", "")).begins_with("g:"):
			suyos.append(Time.get_ticks_msec()))
	var golpe := false
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 6000 and not golpe:
		await process_frame
		if not suyos.is_empty() and float(cuerpo.get("_t_retroceso")) < 0.2:
			golpe = true
	_comprueba("sus disparos llegan", not suyos.is_empty(), "%d" % suyos.size())
	_comprueba("  y cada uno le da el golpe del retroceso", golpe)
	# La boca del cañon delante del pecho, hacia donde mira (no en los pies).
	var boca = cuerpo.boca_global()
	var bc := cuerpo.global_basis
	var pecho := cuerpo.global_position + bc.y.normalized() * 1.3
	_comprueba("  la boca del arma va delante, a la altura del pecho", boca != null
		and (boca as Vector3).distance_to(pecho) < 1.2 and ((boca as Vector3) - pecho).dot(-bc.z.normalized()) > 0.1,
		"%.2f m" % ((boca as Vector3).distance_to(pecho) if boca != null else -1.0))
	await _fotogramas(10)
	await _foto("1_desde_mi_vista")
	await _espera(func(): return float(cuerpo.get("_t_retroceso")) < 0.05, 3.0)
	await _foto_lado("2_de_lado", cuerpo)
	_fin()
