extends SceneTree

# LOS GIGANTES GASEOSOS EN EL JUEGO REAL
#
#     SITIO=G-3_-1:planet_G-3_-1_1:0.09816,0.427143,-0.89884 ALTO=420 \
#       MODULOS='{"sifon":1}' PLANETA=planet_G-3_-1_1 GASERA=planet_G-3_-1_1_city_1 \
#       SCRIPT=gas_real VENTANA=1 FOTOS=<dir> node server/tests/carga_cliente_real.js
#
# Main.tscn de verdad contra un servidor de verdad (server/gas.js): el piloto
# entra sobre una refineria flotante de un gaseoso y comprueba que
#   - el planeta tiene sus refinerias dibujadas (PlanetCity._add_gasera),
#   - la niebla de dentro existe y se enciende con la camara bajo las nubes,
#   - bajando con el sifon se recoge Hidrogeno arriba y Helio-3 abajo,
#   - y por debajo de la profundidad segura la presion se come el blindaje.
# Con FOTOS hace la hoja `gas.png`: la refineria de cerca y desde las nubes,
# y la nave a 300 y a 1000 m de profundidad.
#
# Las bajadas son con el teletransporte de los bancos (c_prueba_tp, solo con
# NAVES_TEST_CAJAS, que pone carga_cliente_real.js).

const Gas := preload("res://scripts/GasInterior.gd")
const PRESUMIR := preload("res://tests/_presumir.gd")

var fallos := 0
var _red: Node
var _main: Node
var _dir := ""
var ID := ""
var GASERA := ""


func comprueba(n: String, c: bool, d: String = "") -> void:
	if not c:
		fallos += 1
	print("  ", "OK  " if c else "MAL ", " ", n, "   ", d)


func _initialize() -> void:
	Engine.max_fps = 60
	create_timer(330.0).timeout.connect(func():
		print("  MAL  el banco no termino en 330 s")
		quit(1))
	ID = OS.get_environment("PLANETA")
	GASERA = OS.get_environment("GASERA")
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


func _fin() -> void:
	print("")
	print("TODO CORRECTO" if fallos == 0 else "%d FALLOS" % fallos)
	quit(0 if fallos == 0 else 1)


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
	var hay := await _espera(func():
		var p = _main.active_ships.get(ID)
		return p != null and is_instance_valid(p) and p.is_entity_configured, 30.0)
	comprueba("el gaseoso esta en el mundo", hay, ID)
	if not hay:
		_fin()
		return
	var planeta: Node3D = _main.active_ships[ID]
	var nave: Node3D = _main.local_ship_node
	var P := planeta.global_position
	comprueba("es un gaseoso", planeta.es_gaseoso())
	var nubes: float = planeta.radio_gas(planeta.planet_radius)

	print("--- Refinerias flotantes ---")
	var ciudades := _busca(planeta, "Ciudades")
	comprueba("hay nodo de ciudades", ciudades != null)
	var holder: Node3D = null
	var n_gaseras := 0
	if ciudades != null:
		for h in ciudades.get_children():
			if str(h.get_meta("ciudad_id", "")).begins_with(ID + "_city_"):
				n_gaseras += 1
			if str(h.get_meta("ciudad_id", "")) == GASERA:
				holder = h
	comprueba("estan las refinerias del servidor", n_gaseras >= 2, str(n_gaseras))
	comprueba("y la de este sitio", holder != null, GASERA)
	if holder == null:
		_fin()
		return
	var geo := holder.get_node_or_null("Geometria") as MeshInstance3D
	comprueba("con su malla construida", await _espera(func(): return geo != null and geo.mesh != null, 20.0),
		"%d vertices" % (geo.mesh.get_faces().size() if geo != null and geo.mesh != null else 0))
	var deck_r := (holder.global_position - P).length()
	comprueba("flotando sobre las nubes", deck_r - nubes > 150.0, "%.0f m sobre la capa" % (deck_r - nubes))
	var interior := _busca(planeta, "GasInterior")
	comprueba("hay niebla interior", interior != null)

	var arriba := (holder.global_position - P).normalized()
	var al_sol := Vector3(-0.302, 0.822, -0.483)
	var star := _main.get_node_or_null("StarLight") as DirectionalLight3D
	if star:
		al_sol = star.global_transform.basis.z.normalized()
	var lado := (al_sol - arriba * al_sol.dot(arriba))
	var tang := lado.normalized().cross(arriba).normalized() if lado.length() > 0.05 else arriba.cross(Vector3.UP).normalized()

	var cam := Camera3D.new()
	cam.fov = 70.0
	cam.near = 0.5
	cam.far = 150000.0
	_main.add_child(cam)

	if _dir != "":
		cam.make_current()
		await _fotogramas(60)
		var c := holder.global_position
		# De cerca, a la altura de la cubierta y algo por encima, con el sol de lado.
		await _foto(cam, "a_refineria", c + arriba * 140.0 - tang * 520.0, c - arriba * 60.0, arriba)
		# Desde las nubes mirando arriba: el cuenco, el tallo y los sifones.
		await _foto(cam, "b_desde_nubes", P + arriba.rotated(tang, 0.03) * (nubes + 15.0), c - arriba * 120.0, arriba)
		# Lejos: la plataforma sobre el horizonte de nubes.
		await _foto(cam, "c_lejos", c + arriba * 260.0 - tang * 2600.0, c, arriba)
		if PRESUMIR.activo():
			var frente := tang.cross(arriba).normalized()
			# Alta: la refineria sobre el mar de nubes, con la curva del planeta.
			await _foto(cam, "p_alta", c + arriba * 700.0 - tang * 1100.0 + frente * 300.0, c - arriba * 150.0, arriba)
			# A contraluz, con el sol detras de la plataforma.
			await _foto(cam, "p_contraluz", c + arriba * 60.0 + tang * 650.0 + frente * 120.0, c + arriba * 20.0, arriba)
			# Rasante sobre la capa de nubes, mirando a la refineria a lo lejos.
			var rasa := P + (arriba.rotated(tang, -0.01) * (nubes + 25.0))
			await _foto(cam, "p_rasante", rasa - frente * 900.0, c, arriba)
			await _foto(cam, "p_rasante_b", P + arriba.rotated(frente, 0.012) * (nubes + 40.0), c + arriba * 30.0, arriba)

	print("--- Bajar a por gas ---")
	# Un poco al lado de la refineria, fuera de su plataforma.
	var dir_bajada := arriba.rotated(tang, 0.06)
	var bajada := func(prof: float) -> void:
		var p := P + dir_bajada * (nubes - prof)
		_red.send_json({"type": "c_prueba_tp", "x": p.x, "y": p.y, "z": p.z})
	if PRESUMIR.activo() and _dir != "":
		# Entrando en las nubes: la nave entre jirones.
		bajada.call(60.0)
		await _espera(func(): return nave.gas_prof > 30.0, 15.0)
		await _foto_lado(cam, nave, P, "p_entra_nubes", 75.0)
		bajada.call(160.0)
		await _espera(func(): return nave.gas_prof > 130.0, 15.0)
		await _foto_lado(cam, nave, P, "p_nubes_160", 80.0)
	bajada.call(300.0)
	comprueba("a 300 m el servidor la ve dentro", await _espera(func(): return absf(nave.gas_prof - 300.0) < 30.0, 15.0),
		"%.0f m" % nave.gas_prof)
	comprueba("y el sifon recoge", await _espera(func(): return nave.gas_estado == "recogiendo", 10.0), nave.gas_estado)
	comprueba("Hidrogeno en la bodega", await _espera(func(): return int(nave.cargo_hold.get("Hidrógeno", 0)) >= 1, 15.0),
		str(nave.cargo_hold.get("Hidrógeno", 0)))
	var blindaje := float(nave.armor_hp)
	comprueba("a 300 m la presion no hace nada", absf(float(nave.armor_hp) - blindaje) < 0.5)
	if _dir != "":
		await _foto_nave(cam, nave, P, "d_dentro_300")
		if PRESUMIR.activo():
			await _foto_lado(cam, nave, P, "p_sifon_300", 70.0)
		comprueba("con la camara dentro, la niebla se enciende", interior._mi.visible, "%.0f m" % interior.profundidad_camara)
	bajada.call(1000.0)
	comprueba("a 1000 m", await _espera(func(): return absf(nave.gas_prof - 1000.0) < 30.0, 15.0), "%.0f m" % nave.gas_prof)
	comprueba("la presion se come el blindaje", await _espera(func(): return float(nave.armor_hp) < blindaje - 5.0, 12.0),
		"%.0f -> %.0f" % [blindaje, float(nave.armor_hp)])
	comprueba("y sale Helio-3", await _espera(func(): return int(nave.cargo_hold.get("Helio-3", 0)) >= 1, 16.0),
		str(nave.cargo_hold.get("Helio-3", 0)))
	if _dir != "":
		await _foto_nave(cam, nave, P, "e_dentro_1000")
		if PRESUMIR.activo():
			await _foto_lado(cam, nave, P, "p_sifon_1000", 65.0)
	# Arriba otra vez, antes de que la presion la mate.
	bajada.call(-200.0)
	comprueba("al subir deja de estar dentro", await _espera(func(): return nave.gas_prof <= 0.0, 15.0))
	if _dir != "":
		await _hoja()
	_fin()


func _busca(n: Node, nombre: String) -> Node:
	if n.name == nombre:
		return n
	for h in n.get_children():
		var r := _busca(h, nombre)
		if r != null:
			return r
	return null


func _foto(cam: Camera3D, nombre: String, desde: Vector3, hacia: Vector3, arriba: Vector3) -> void:
	cam.make_current()
	cam.look_at_from_position(desde, hacia, arriba)
	if PRESUMIR.activo():
		PRESUMIR.oculta_hud(self)
	await _fotogramas(90)
	get_root().get_texture().get_image().save_png(_dir.path_join(nombre + ".png"))
	print("  foto ", nombre)


# Detras y algo por encima de la nave, mirandola: como la camara de persecucion.
func _foto_nave(cam: Camera3D, nave: Node3D, P: Vector3, nombre: String) -> void:
	await _fotogramas(30)
	var arriba := (nave.global_position - P).normalized()
	var morro: Vector3 = nave.global_transform.basis.z
	morro = (morro - arriba * morro.dot(arriba)).normalized()
	if morro.length() < 0.5:
		morro = arriba.cross(Vector3.RIGHT).normalized()
	await _foto(cam, nombre, nave.global_position - morro * 60.0 + arriba * 18.0, nave.global_position, arriba)


# De costado y un poco por debajo, a tres cuartos: se ve la silueta entera
# de la nave con la niebla del gaseoso detras.
func _foto_lado(cam: Camera3D, nave: Node3D, P: Vector3, nombre: String, lejos: float) -> void:
	await _fotogramas(30)
	var arriba := (nave.global_position - P).normalized()
	var morro: Vector3 = nave.global_transform.basis.z
	morro = (morro - arriba * morro.dot(arriba)).normalized()
	if morro.length() < 0.5:
		morro = arriba.cross(Vector3.RIGHT).normalized()
	var lado := morro.cross(arriba).normalized()
	var desde := nave.global_position + (lado * 0.8 + morro * 0.6).normalized() * lejos + arriba * lejos * 0.12
	await _foto(cam, nombre, desde, nave.global_position + arriba * 1.0, arriba)


func _hoja() -> void:
	var nombres := [["a_refineria", "Refinería flotante"], ["b_desde_nubes", "Desde las nubes"],
		["c_lejos", "Sobre el mar de nubes"], ["d_dentro_300", "Dentro, a 300 m (hidrógeno)"],
		["e_dentro_1000", "A 1000 m (helio-3, presión)"]]
	var vp := get_root()
	_main.queue_free()
	await process_frame
	var ancho := 640
	var alto := 360
	vp.size = Vector2i(24 * 2 + ancho * 2 + 16, 3 * (alto + 54) + 20)
	var fondo := ColorRect.new()
	fondo.color = Color(0.06, 0.07, 0.09)
	fondo.size = Vector2(vp.size)
	vp.add_child(fondo)
	for k in range(nombres.size()):
		var x := 24 + (k % 2) * (ancho + 16)
		var y := 14 + (k / 2) * (alto + 54)
		var et := Label.new()
		et.text = str(nombres[k][1])
		et.position = Vector2(x, y)
		et.add_theme_font_size_override("font_size", 24)
		et.add_theme_color_override("font_color", Color(1, 1, 1))
		fondo.add_child(et)
		var im := Image.load_from_file(_dir.path_join(str(nombres[k][0]) + ".png"))
		if im == null:
			continue
		var tr := TextureRect.new()
		tr.texture = ImageTexture.create_from_image(im)
		tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		tr.position = Vector2(x, y + 36)
		tr.size = Vector2(ancho, alto)
		tr.clip_contents = true
		fondo.add_child(tr)
	await _fotogramas(12)
	vp.get_texture().get_image().save_png(_dir.path_join("gas.png"))
	print("  hoja ", _dir.path_join("gas.png"))
