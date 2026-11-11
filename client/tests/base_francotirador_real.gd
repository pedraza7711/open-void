extends SceneTree

# EL FRANCOTIRADOR CONTRA UNA BASE DEL DESIERTO, EN EL JUEGO DE VERDAD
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


func _foto(nombre: String) -> void:
	if _dir == "":
		return
	await _fotogramas(3)
	var img := get_root().get_texture().get_image()
	img.save_png(_dir.path_join(nombre + ".png"))
	print("  foto " + nombre)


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
	var espacio := piloto.get_world_3d().direct_space_state
	var visible_desde := func(ojo: Vector3, blanco: Vector3) -> bool:
		var q := PhysicsRayQueryParameters3D.create(ojo, blanco, 1)
		q.exclude = [piloto.get_rid()]
		var r := espacio.intersect_ray(q)
		if not r.is_empty() and (r["position"] as Vector3).distance_to(blanco) > 0.8:
			return false
		# El relieve, cada 5 m
		var l := ojo.distance_to(blanco)
		for k in range(1, int(l / 5.0)):
			var p := ojo.lerp(blanco, k * 5.0 / l)
			var dl: Vector3 = planeta.global_transform.basis.inverse() * (p - P).normalized()
			if (p - P).length() < PatchTerrain.surface_radius(dl, R, planeta.terrain_seed, planeta.sea_level) + 0.2:
				return false
		return true
	var guardia: Dictionary = {}
	var sitio := Vector3.INF
	for g in plano.get("guardias", []):
		if str(g.get("tipo", "")) == "patrulla":
			continue
		var gl := Vector3(float(g.get("x", 0)), float(g.get("y", 0)), float(g.get("z", 0)))
		var cabeza := holder.to_global(gl + Vector3(0, 1.3, 0))
		for k in range(36):
			var a := k / 36.0 * TAU
			var r := 70.0 + (k % 3) * 25.0
			var s: Vector3 = en_suelo.call(gl + Vector3(sin(a) * r, 0, cos(a) * r), 0.05)
			var ojo := s + (s - P).normalized() * 1.7
			if visible_desde.call(ojo, cabeza):
				sitio = s
				break
		if sitio != Vector3.INF:
			guardia = g
			break
	_comprueba("hay un sitio desde el que se ve un guardia", sitio != Vector3.INF,
		str(guardia.get("id", "")) + " " + str(guardia.get("tipo", "")))
	if sitio == Vector3.INF:
		_fin()
		return
	var g_local := Vector3(float(guardia.get("x", 0)), float(guardia.get("y", 0)), float(guardia.get("z", 0)))
	var up := (sitio - P).normalized()
	piloto.setup_orientation(up, sitio + up * 0.2, holder.to_global(g_local))
	var en_zona := await _espera(func(): return sup.activo() and sup.arma != null and is_instance_valid(sup.arma), 15.0)
	_comprueba("al acercarse entra en la zona y saca el arma", en_zona, sup.nombre_base)
	if not en_zona:
		_fin()
		return
	var arma: Node3D = sup.arma
	await _espera(func(): return sup.guardias != null and sup.guardias.vivos() > 0, 10.0)
	_comprueba("los guardias de fuera aparecen", sup.guardias != null and sup.guardias.vivos() > 0,
		"%d" % (sup.guardias.vivos() if sup.guardias else 0))
	await _espera(func(): return arma.armas_llevadas().has("rifle_precision"), 10.0)
	_comprueba("el kit trae el rifle de precision", arma.armas_llevadas().has("rifle_precision"), str(arma.armas_llevadas()))
	arma.equipa("rifle_precision")
	await _espera(func(): return arma.arma == "rifle_precision", 6.0)
	_comprueba("cambia al rifle de precision", arma.arma == "rifle_precision")
	arma.recarga()
	await _espera(func(): return arma.cargador == 5 and not arma.recargando(), 8.0)

	# --- Apuntar con la mira ---
	var apunta := func():
		var gw := holder.to_global(g_local + Vector3(0, 1.25, 0))
		piloto.setup_orientation(up, piloto.global_position, gw)
		var d: Vector3 = (gw - piloto.camera.global_position).normalized()
		piloto.pitch = asin(clampf(d.dot(piloto.up_direction), -1.0, 1.0))
		piloto._update_rotations()
	apunta.call()
	arma.fuerza_apuntar = true
	var mira := await _espera(func(): return arma.con_mira(), 5.0)
	_comprueba("con el rifle apuntado sale la mira a pantalla completa", mira)
	_comprueba("  y el FPS se oculta", mira and not arma.vm.visible)
	apunta.call()
	await _fotogramas(20)
	await _foto("mira_x4")
	arma.vm.zoom_mult = 2.0
	await _fotogramas(30)
	_comprueba("la rueda pasa a x8", piloto.zoom_fov > 7.0, "%.1f" % piloto.zoom_fov)
	await _foto("mira_x8")
	arma.vm.zoom_mult = 1.0
	await _fotogramas(15)
	for intento in range(3):
		apunta.call()
		await process_frame
		apunta.call()
		arma.dispara()
		var cae := await _espera(func(): return _caidas.any(func(c): return str(c.get("id")) == str(guardia.get("id"))), 4.0)
		if cae:
			break
		await _espera(func(): return arma.cargador > 0 and not arma.recargando(), 3.0)
	_comprueba("el guardia cae", _caidas.any(func(c): return str(c.get("id")) == str(guardia.get("id"))), str(_caidas))
	var alarma := await _espera(func(): return sup.alarma, 5.0)
	_comprueba("la base entra en alarma", alarma)
	_comprueba("  con balizas y sirena", sup.guardias != null and sup.guardias.alarma)
	arma.fuerza_apuntar = false
	await _fotogramas(30)
	piloto.setup_orientation(up, piloto.global_position, holder.to_global(Vector3(0, 8, 0)))
	await _fotogramas(40)
	await _foto("alarma")
	# Rendimiento: con la base montada, los guardias, la alarma y el arma en la
	# mano, sin tope de fotogramas, mirando al centro de la base.
	Engine.max_fps = 0
	await _fotogramas(30)
	var t0 := Time.get_ticks_usec()
	var n := 0
	var peor := 0.0
	var antes := t0
	while Time.get_ticks_usec() - t0 < 5000000:
		await process_frame
		var ahora := Time.get_ticks_usec()
		peor = maxf(peor, (ahora - antes) / 1000.0)
		antes = ahora
		n += 1
	var fps := n / ((Time.get_ticks_usec() - t0) / 1000000.0)
	print("  medida FPS junto a la base en alarma: %.0f de media, peor fotograma %.1f ms (%d guardias)" % [fps, peor,
		sup.guardias.vivos() if sup.guardias and is_instance_valid(sup.guardias) else 0])
	_comprueba("rendimiento jugable junto a la base (>= 30 FPS)", fps >= 30.0, "%.0f FPS" % fps)
	_fin()
