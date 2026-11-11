extends SceneTree

# COLOCAR LA CASA SOBRE EL TERRENO ALLANADO, EN EL JUEGO DE VERDAD
#
#     CASA=1 \
#       ALTO=30 CREDITOS=5000 SCRIPT=casa_colocar_real VENTANA=1 FOTOS=<dir> \
#       node server/tests/carga_cliente_real.js
#
# Main.tscn contra el servidor. El lanzador elige una parcela de verdad del
# planeta del inicio (CASA_DIR) y deja la nave a 45 m. El piloto aterriza alli,
# baja por la escotilla y hace lo que haria un jugador:
#   - [V] abre el panel y "Elegir el sitio desde arriba": vista cenital;
#   - apunta al sitio, gira la casa con [Q] dos veces (30°) y fija con clic;
#   - reclama la parcela desde el panel.
# Y se comprueba:
#   - la casa queda donde se apunto y con el giro elegido;
#   - NO hay losa: la geometria de la casa no pasa de su zocalo;
#   - la malla del parche esta ALLANADA a la cota de la casa en la zona plana
#     y en el talud queda entre la cota y el relieve;
#   - el suelo del piloto (NetworkManager.nivela_casas) coincide con la malla;
#   - ni arboles, ni rocas, ni pasto dentro de la parcela con su talud.
# Con FOTOS: antes y despues desde el aire, la vista cenital con el fantasma,
# y la casa vista a pie; juntas en casa.png.

const PatchTerrain = preload("res://scripts/PlanetTerrain.gd")
const MANDOS := preload("res://tests/_a_los_mandos.gd")
var ID := (OS.get_environment("PLANETA_ID") if OS.has_environment("PLANETA_ID") else "planet_G0_0_1")  # el planeta lo dice el lanzador (antes, planet_jita_1)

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
	create_timer(420.0).timeout.connect(func():
		print("  MAL  el banco no termino en 420 s")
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


# Foto desde una camara propia en `desde`, mirando a `mira`.
func _foto_desde(desde: Vector3, mira: Vector3, arriba: Vector3, nombre: String, rotulo: String, espera := 60) -> void:
	if _dir == "":
		return
	var antes := get_root().get_viewport().get_camera_3d()
	var cam := Camera3D.new()
	cam.fov = 60.0
	cam.far = 150000.0
	cam.near = 0.3
	_main.add_child(cam)
	cam.look_at_from_position(desde, mira, arriba)
	cam.make_current()
	await _fotogramas(espera)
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


func _clic(pos: Vector2) -> void:
	for pulsado in [true, false]:
		var ev := InputEventMouseButton.new()
		ev.button_index = MOUSE_BUTTON_LEFT
		ev.position = pos
		ev.global_position = pos
		ev.pressed = pulsado
		Input.parse_input_event(ev)
		await process_frame


func _fin() -> void:
	print("")
	print("TODO CORRECTO" if fallos == 0 else "%d FALLOS" % fallos)
	await _cierra_ordenado()
	quit(0 if fallos == 0 else 1)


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


func _sobre_suelo(planeta: Node3D, p: Vector3) -> float:
	var rel := p - planeta.global_position
	return rel.length() - PatchTerrain.surface_radius(rel.normalized(), planeta.planet_radius,
		planeta.terrain_seed, planeta.sea_level)


func _metros(a: Vector3, b: Vector3, R: float) -> float:
	return acos(clampf(a.normalized().dot(b.normalized()), -1.0, 1.0)) * R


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
	comprueba("Jita Prime I esta montado", await _espera(func():
		var p = _main.active_ships.get(ID)
		return p != null and is_instance_valid(p) and p.is_entity_configured and p.planet_surface != null, 25.0))
	var planeta: Node3D = _main.active_ships.get(ID)
	if planeta == null:
		await _fin()
		return
	var R: float = planeta.planet_radius
	var c := OS.get_environment("CASA_DIR").split(",")
	var sitio := Vector3(float(c[0]), float(c[1]), float(c[2])).normalized()

	print("--- Aterrizar y bajar ---")
	comprueba("a los mandos", await MANDOS.sienta(self, _main))
	await _espera(func(): return _main.get("current_hangar_node") == null, 10.0)
	var nave: Node3D = _main.local_ship_node
	await _espera(func(): return bool(nave.get("can_land")), 15.0)
	await _pulsa(KEY_L)
	comprueba("se posa", await _espera(func(): return bool(nave.get("is_landed")), 60.0))
	await _fotogramas(30)
	await _pulsa(KEY_H)
	comprueba("[H]: dentro de su nave", await _espera(func():
		var h = _main.get("current_hangar_node")
		return h != null and is_instance_valid(h) and bool(h.get("_dentro_de_nave")), 20.0))
	var hangar: Node = _main.get("current_hangar_node")
	if hangar == null:
		await _fin()
		return
	await _fotogramas(30)
	hangar._near_salida_interior = true
	hangar._on_pilot_interact()
	comprueba("[E] en la escotilla: a pie", await _espera(func(): return not bool(hangar.get("_dentro_de_nave")), 10.0))
	var piloto: Node3D = hangar.get("fps_pilot")
	await _fotogramas(90)
	comprueba("el sitio queda a tiro (menos de 150 m)", _metros(piloto.global_position - planeta.global_position, sitio, R) < 150.0,
		"%.1f m" % _metros(piloto.global_position - planeta.global_position, sitio, R))
	var sup: Node = planeta.planet_surface
	await _espera(func(): return sup._has_patch and sup._build_task == -1 and sup._sembrado_task == -1, 30.0)
	await _fotogramas(120)

	# Antes: el sitio desde el aire, en diagonal.
	var C: Vector3 = planeta.global_position
	var t_eje := sitio.cross(Vector3.UP if absf(sitio.y) < 0.9 else Vector3.RIGHT).normalized()
	var suelo0 := PatchTerrain.surface_radius(sitio, R, planeta.terrain_seed, planeta.sea_level)
	var centro0 := C + sitio * suelo0
	var desde_aire := centro0 + t_eje * 55.0 + sitio * 38.0
	await _foto_desde(desde_aire, centro0, sitio, "1_antes", "Antes: el sitio, desde el aire")

	print("--- Vista cenital ---")
	var panel = _main.housing_panel
	panel.open_terminal()
	comprueba("el panel se abre", await _espera(func(): return panel.visible and not _red.estilos_casa.is_empty(), 10.0))
	panel._a_cenital()
	var colocar: Node = get_first_node_in_group("colocar_casa")
	comprueba("entra en la vista cenital", colocar != null and bool(colocar.activo))
	if colocar == null or not colocar.activo:
		await _fin()
		return
	comprueba("el piloto se queda quieto", bool(piloto.get("quieto")))
	# La camara sobre el sitio y el "raton" en el centro de la pantalla.
	colocar._centro = sitio
	colocar._adelante = (colocar._adelante - sitio * colocar._adelante.dot(sitio)).normalized()
	var centro_pantalla := get_root().get_visible_rect().size * 0.5
	colocar.raton_forzado = centro_pantalla
	await _fotogramas(10)
	comprueba("el fantasma cae en el sitio apuntado", colocar._objetivo != Vector3.ZERO
		and _metros(colocar._objetivo, sitio, R) < 1.0, "%.2f m" % _metros(colocar._objetivo, sitio, R))
	await _pulsa(KEY_Q)
	await _pulsa(KEY_Q)
	comprueba("[Q] dos veces: 30°", absf(colocar.giro - deg_to_rad(30.0)) < 0.001, "%.1f°" % rad_to_deg(colocar.giro))
	comprueba("el servidor dice que el sitio vale", await _espera(func():
		return not colocar._respuesta.is_empty() and not colocar._sucio and bool(colocar._respuesta.get("ok", false)), 10.0),
		str(colocar._respuesta.get("motivo", "")))
	await _fotogramas(60)
	await _foto("2_cenital", "Vista cenital: fantasma, zona plana y talud")
	await _clic(centro_pantalla)
	comprueba("el clic fija el sitio y vuelve al panel", not colocar.activo and panel.visible
		and not _red.sitio_casa.is_empty(), str(_red.sitio_casa))
	comprueba("la camara vuelve al piloto", get_root().get_viewport().get_camera_3d() != null
		and get_root().get_viewport().get_camera_3d().name != "CamaraCenital")
	comprueba("el piloto vuelve a moverse", not bool(piloto.get("quieto")))

	print("--- Reclamar ---")
	comprueba("el panel deja reclamar el sitio elegido", await _espera(func(): return not panel._btn_reclamar.disabled, 10.0),
		panel._estado.text)
	panel._btn_reclamar.emit_signal("pressed")
	comprueba("la casa es nuestra", await _espera(func(): return not _red.mi_casa().is_empty(), 10.0))
	var casa: Dictionary = _red.mi_casa()
	if casa.is_empty():
		await _fin()
		return
	var n_casa := Vector3(float(casa["nx"]), float(casa["ny"]), float(casa["nz"]))
	comprueba("donde se apunto", _metros(n_casa, sitio, R) < 1.0, "a %.2f m" % _metros(n_casa, sitio, R))
	comprueba("con el giro elegido", absf(float(casa.get("giro", 0.0)) - deg_to_rad(30.0)) < 0.001, "%.4f rad" % float(casa.get("giro", 0.0)))
	comprueba("el sitio elegido se olvida tras reclamar", _red.sitio_casa.is_empty())
	var cota := float(casa["deckRadius"])
	var r0 := float(casa["platformRadius"])
	var r1 := r0 + float(casa.get("talud", 0.0))
	comprueba("zona plana y talud", r0 > 10.0 and r1 > r0, "%.0f + %.0f m" % [r0, r1 - r0])

	# La malla allanada y la siembra rehecha.
	await _fotogramas(30)
	comprueba("el parche se rehace con la casa", await _espera(func():
		return sup._firma_casas != "" and sup._has_patch and sup._build_task == -1, 20.0))
	await _espera(func(): return not sup._sem_sucio and sup._sembrado_task == -1 and sup._pasto_task == -1 and sup._has_patch, 30.0)
	await _fotogramas(90)
	var en_plano := 0
	var peor_plano := 0.0
	var fuera_talud := 0
	var en_talud := 0
	var peor_suelo := 0.0
	for v in sup._malla_verts:
		var d := (v as Vector3).normalized()
		var m := d.distance_to(n_casa) * R
		var r: float = (v as Vector3).length()
		if m < r0 - 0.5:
			en_plano += 1
			peor_plano = maxf(peor_plano, absf(r - cota))
		elif m > r0 + 0.5 and m < r1 - 0.5:
			en_talud += 1
			var terr := PatchTerrain.surface_radius(d, R, planeta.terrain_seed, planeta.sea_level)
			if r < minf(cota, terr) - 0.6 or r > maxf(cota, terr) + 0.6:
				fuera_talud += 1
		if m < r1 + 5.0:
			var s: float = _red.nivela_casas(_red.get_houses_for_planet(ID), d, R,
				PatchTerrain.surface_radius(d, R, planeta.terrain_seed, planeta.sea_level))
			peor_suelo = maxf(peor_suelo, absf(s - r))
	comprueba("la malla esta ALLANADA a la cota de la casa", en_plano > 20 and peor_plano < 0.01,
		"%d vertices, peor %.4f m" % [en_plano, peor_plano])
	comprueba("en el talud queda entre la cota y el relieve", en_talud > 10 and fuera_talud == 0,
		"%d vertices, %d fuera" % [en_talud, fuera_talud])
	comprueba("lo que pisa el piloto es lo que se ve (malla vs nivela_casas)", peor_suelo < 0.6,
		"peor %.3f m" % peor_suelo)
	var dentro := 0
	var clases := ""
	for clase in sup._actual.keys():
		var dd: Dictionary = sup._actual[clase]
		var xfs: Array = dd.get("xf", [])
		var muere: Array = dd.get("muere", [])
		for i in range(xfs.size()):
			# Las que se estan desvaneciendo (muere > 0) ya no cuentan.
			if i < muere.size() and float(muere[i]) > 0.0:
				continue
			if (xfs[i] as Transform3D).origin.normalized().distance_to(n_casa) * R < r1:
				dentro += 1
				clases += str(clase) + " "
				break
	comprueba("ni arboles, ni rocas, ni pasto en la parcela", dentro == 0, clases)

	# La casa dibujada: sin losa.
	var viv: Node = planeta.planet_housing
	comprueba("la casa se construye", await _espera(func():
		return viv.nodo_de_casa(str(casa["id"])) != null, 10.0))
	var nodo: Node3D = viv.nodo_de_casa(str(casa["id"]))
	if nodo != null:
		var geo := nodo.get_node_or_null("Geometria") as MeshInstance3D
		var caja := geo.get_aabb() if geo else AABB()
		# La losa de antes media 52 m de lado; la casa con su camino, unos 10 x 13.
		comprueba("sin losa: solo la casa, su zocalo y el camino", geo != null and caja.size.x < 16.0 and caja.size.z < 16.0,
			"%.1f x %.1f m" % [caja.size.x, caja.size.z])
		var rel := nodo.global_position - C
		comprueba("asentada a la cota", absf(rel.length() - cota) < 0.01, "%.3f m" % (rel.length() - cota))

	print("--- Fotos ---")
	await _foto_desde(desde_aire, C + n_casa * cota, n_casa, "3_despues", "Después: la casa sobre el terreno allanado")
	var lado := t_eje.rotated(n_casa, deg_to_rad(30.0))
	await _foto_desde(C + n_casa * cota + lado * 24.0 + n_casa * 1.7, C + n_casa * (cota + 2.0), n_casa,
		"4_a_pie", "A pie, a 24 m")
	await _foto_desde(C + n_casa * cota - lado * 32.0 + n_casa * 16.0, C + n_casa * cota, n_casa,
		"5_cerca", "De cerca, desde 16 m de alto")
	await _foto_desde(C + n_casa * (cota + 55.0) + t_eje * 2.0, C + n_casa * cota, t_eje.cross(n_casa),
		"6_cenital", "Desde arriba: la casa girada 30°")
	await _foto_desde(C + n_casa * cota + t_eje * 260.0 + n_casa * 140.0, C + n_casa * cota, n_casa,
		"7_lejos", "Desde lejos (260 m, 140 m de alto)", 150)

	# --- Mudarla desde arriba, a otro sitio y con otro giro ---
	var c2 := OS.get_environment("CASA2_DIR")
	if c2 != "":
		print("--- Mudar desde arriba ---")
		var p2 := c2.split(",")
		var sitio2 := Vector3(float(p2[0]), float(p2[1]), float(p2[2])).normalized()
		panel.open_terminal()
		await _espera(func(): return panel.visible, 5.0)
		panel._a_cenital()
		comprueba("con casa, la vista cenital empieza con su giro", colocar.activo
			and absf(colocar.giro - deg_to_rad(30.0)) < 0.001, "%.1f°" % rad_to_deg(colocar.giro))
		colocar._centro = sitio2
		colocar._adelante = (colocar._adelante - sitio2 * colocar._adelante.dot(sitio2)).normalized()
		colocar.raton_forzado = centro_pantalla
		await _fotogramas(10)
		for i in range(3):
			await _pulsa(KEY_E)
		comprueba("[E] tres veces: 30° - 45° = 345°", absf(colocar.giro - deg_to_rad(345.0)) < 0.001, "%.1f°" % rad_to_deg(colocar.giro))
		comprueba("el sitio nuevo vale", await _espera(func():
			return not colocar._respuesta.is_empty() and not colocar._sucio and bool(colocar._respuesta.get("ok", false)), 10.0),
			str(colocar._respuesta.get("motivo", "")))
		await _clic(centro_pantalla)
		comprueba("de vuelta en el panel, listo para mudar", await _espera(func(): return not panel._btn_mudar.disabled, 10.0),
			panel._btn_mudar.text)
		panel._pulsa("mudar")
		panel._pulsa("mudar")
		comprueba("la casa se muda al sitio elegido", await _espera(func():
			var cm: Dictionary = _red.mi_casa()
			return not cm.is_empty() and _metros(Vector3(float(cm["nx"]), float(cm["ny"]), float(cm["nz"])), sitio2, R) < 1.0, 10.0))
		var casa2: Dictionary = _red.mi_casa()
		comprueba("con su giro nuevo", absf(float(casa2.get("giro", 0.0)) - deg_to_rad(345.0)) < 0.001, "%.4f rad" % float(casa2.get("giro", 0.0)))
		await _fotogramas(30)
		await _espera(func(): return sup._has_patch and sup._build_task == -1, 20.0)
		await _fotogramas(60)
		var cota2 := float(casa2["deckRadius"])
		var viejo_peor := 0.0
		var nuevo_peor := 0.0
		var nv := 0
		for v in sup._malla_verts:
			var d := (v as Vector3).normalized()
			var r: float = (v as Vector3).length()
			if d.distance_to(n_casa) * R < r0 - 0.5:
				viejo_peor = maxf(viejo_peor, absf(r - PatchTerrain.surface_radius(d, R, planeta.terrain_seed, planeta.sea_level)))
			if d.distance_to(sitio2) * R < r0 - 0.5:
				nv += 1
				nuevo_peor = maxf(nuevo_peor, absf(r - cota2))
		comprueba("el sitio viejo recupera su relieve", viejo_peor < 0.6, "peor %.3f m" % viejo_peor)
		comprueba("y el nuevo queda allanado", nv > 20 and nuevo_peor < 0.01, "%d vertices, peor %.4f m" % [nv, nuevo_peor])
		var lado2 := t_eje.rotated(sitio2, deg_to_rad(-60.0))
		await _foto_desde(C + sitio2 * cota2 - lado2 * 32.0 + sitio2 * 16.0, C + sitio2 * cota2, sitio2,
			"8_mudada", "Mudada desde arriba, girada 345°")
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
	_main = null
	await process_frame
	var ancho := 640
	var alto := 360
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
		et.text = str(_fotos[k][1])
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
	vp.get_texture().get_image().save_png(_dir.path_join("casa.png"))
	print("  hoja ", _dir.path_join("casa.png"))
