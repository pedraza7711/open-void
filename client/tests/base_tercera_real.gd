extends SceneTree

# EL ARMA EN TERCERA PERSONA JUNTO A UNA BASE DEL DESIERTO, EN EL JUEGO DE VERDAD
#
#     BASE=1 BASE_A=2500 ALTO=6 NAVES_BASES_POR_PLANETA=1 NAVES_TEST_SIN_ENEMIGOS=1 SCRIPT=base_tercera_real VENTANA=1 #         FOTOS=<dir> node server/tests/carga_cliente_real.js
#
# (Sin NAVES_TEST_SIN_ENEMIGOS el francotirador de la base suele tumbar al
# piloto antes de acabar las fotos.)
#
# El piloto se baja, entra en la zona de la base (arma en la mano) y pasa a
# tercera persona (P): los brazos del FPS, que cuelgan de la camara, tienen
# que desaparecer y el arma la tiene que llevar el cuerpo. Al volver a
# primera persona, vuelven. En tercera el cuerpo empuña el arma apuntando a
# la cruz (tambien mirando arriba y abajo) y el rayo sale de la boca del
# cañon. Fotos: primera, tercera, tercera disparando, arriba y abajo; las
# de tercera, tambien desde un lado ("_lado"), donde se ve el brazo y el rayo.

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


# Cuanto se desvia (grados) el cañon del arma del cuerpo de la linea de la boca
# a lo que hay bajo la cruz.
func _desvio(arma: Node, av: Node) -> float:
	var nodo: Node3D = av.nodo_arma()
	if nodo == null:
		return 180.0
	var boca: Vector3 = av.boca_global()
	var dir := -nodo.global_basis.z.normalized()
	var quiero: Vector3 = (arma._mira()["fin"] - boca).normalized()
	return rad_to_deg(dir.angle_to(quiero))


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
	# --- El speeder, sacado por la rampa (se monta luego junto a la base) ---
	var g_sp: Node = hangar.get("_garaje")
	var sp: Node3D = null
	if g_sp:
		var raiz: Node3D = nave.nomad_root
		var arr: Vector3 = piloto.up_direction
		var fuera_r: Vector3 = raiz.global_transform * Vector3(7.5, 0.0, 21.0)
		piloto.global_position = fuera_r + arr * 0.3
		piloto.setup_orientation(arr, fuera_r, raiz.global_transform * Vector3(0.0, 1.0, 22.0))
		await _fotogramas(60)
		_tecla(KEY_J, true)
		await _fotogramas(3)
		_tecla(KEY_J, false)
		await _espera(func(): return g_sp.estado == "fuera", 15.0)
		sp = g_sp.speeder
	_comprueba("saca el speeder", sp != null and is_instance_valid(sp))

	var sitio: Vector3 = en_suelo.call(Vector3(0, 0, 75), 0.05)
	var up := (sitio - P).normalized()
	piloto.setup_orientation(up, sitio + up * 0.2, holder.to_global(Vector3(0, 4, 0)))
	var en_zona := await _espera(func(): return sup.activo() and sup.arma != null and is_instance_valid(sup.arma), 15.0)
	_comprueba("al acercarse entra en la zona y saca el arma", en_zona, sup.nombre_base)
	if not en_zona:
		_fin()
		return
	var arma: Node3D = sup.arma
	await _espera(func(): return arma.arma != "" and arma.vm != null and arma.vm.arma != "", 10.0)
	await _fotogramas(60)
	var vm: Node3D = arma.vm
	var lienzo = vm.get("_aparte")
	var se_ve_fps := func() -> bool:
		return vm.visible and (lienzo == null or (lienzo as CanvasLayer).visible)
	_comprueba("en primera persona se ven los brazos con el arma", se_ve_fps.call(), arma.arma)
	await _foto("1_primera")

	var vista = piloto.get("vista")
	vista.alterna()
	await _fotogramas(30)
	_comprueba("pasa a tercera persona", bool(vista.activa))
	_comprueba("  y los brazos del FPS desaparecen", not se_ve_fps.call())
	var eq = vista.avatar.equipo
	var nodo := eq.modelo.find_child("%s_Arma_%s" % [eq.cuerpo, arma.modelo()], true, false) as Node3D if eq else null
	_comprueba("  y el cuerpo lleva el arma", nodo != null and nodo.is_visible_in_tree(), arma.modelo())
	_comprueba("  y lo empuña apuntando a la cruz", _desvio(arma, vista.avatar) < 4.0, "%.1f°" % _desvio(arma, vista.avatar))
	await _foto("2_tercera")
	await _foto_lado("2_tercera_lado", vista.avatar)
	arma.recarga()
	await _espera(func(): return arma.cargador > 0 and not arma.recargando(), 8.0)
	var boca_antes: Vector3 = arma.boca_global()
	await _dispara(arma)
	var boca: Vector3 = arma.boca_global()
	var cañon: Vector3 = vista.avatar.boca_global()
	await _foto("3_tercera_disparo")
	await _dispara(arma)
	await _foto_lado("3_tercera_disparo_lado", vista.avatar)
	_comprueba("  el rayo sale del cuerpo, no de delante de la camara",
		boca.distance_to(vista.avatar.global_position) < 2.0, "%.2f m" % boca.distance_to(vista.avatar.global_position))
	_comprueba("  sale de la boca del cañon del cuerpo", cañon.distance_to(boca) < 0.01, "%.3f m" % cañon.distance_to(boca))
	_comprueba("  y el disparo da un golpe (retroceso)", boca.distance_to(boca_antes) > 0.01, "%.3f m" % boca.distance_to(boca_antes))

	# Mirando arriba y abajo, el tronco sigue al cabeceo.
	for c in [["5_tercera_arriba", 0.45], ["6_tercera_abajo", -0.4]]:
		piloto.pitch = c[1]
		piloto._update_rotations()
		await _fotogramas(30)
		_comprueba("  apunta mirando %s" % ("arriba" if c[1] > 0.0 else "abajo"), _desvio(arma, vista.avatar) < 4.0,
			"%.1f°" % _desvio(arma, vista.avatar))
		await _dispara(arma)
		await _foto(c[0])
		await _dispara(arma)
		await _foto_lado(c[0] + "_lado", vista.avatar)
	piloto.pitch = 0.0
	piloto._update_rotations()

	vista.alterna()
	await _fotogramas(30)
	_comprueba("al volver a primera persona vuelven los brazos", not bool(vista.activa) and se_ve_fps.call())
	await _foto("4_primera_otra_vez")

	# --- Con el arma en la mano, subirse al speeder (camara de fuera) ---
	if sp:
		var izq := (piloto.global_basis.x).normalized()
		var donde: Vector3 = en_suelo.call(holder.to_local(piloto.global_position - izq * 4.0), 0.0)
		sp.global_position = donde + up * 0.3
		await _fotogramas(30)
		var lado: Vector3 = sp.punto_bajada()
		piloto.global_position = lado
		piloto.setup_orientation(sp.arriba, lado, sp.global_position)
		await _fotogramas(20)
		_comprueba("monta en el speeder", g_sp.interactua())
		await _fotogramas(60)
		sp.primera_persona = false
		await _fotogramas(30)
		_comprueba("en el speeder no quedan los brazos del FPS pintados", not se_ve_fps.call())
		await _foto("5_speeder_fuera")
		g_sp._desmonta()
		await _fotogramas(40)
		_comprueba("al bajarse vuelven los brazos", se_ve_fps.call())
		await _foto("6_bajado")
	_fin()
