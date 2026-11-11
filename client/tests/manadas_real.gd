extends SceneTree

# LAS MANADAS DE YERMONES EN EL JUEGO DE VERDAD (ManadasPlaneta.gd, Yermon.gd)
#
#     NAVES_ADMINS=PilotoCarga CIUDAD=1 SCRIPT=manadas_real VENTANA=1 FOTOS=<dir> node server/tests/carga_cliente_real.js
#
# Entra junto a la ciudad, abre el modo foto (admin) y:
#   1. cuenta las manadas a menos de 20 km y comprueba que el horario es determinista;
#   2. una manada parada: fotos desde el aire (250 m), a ras de suelo (45 m) y de cerca (14 m);
#   3. una manada en marcha: vídeo de 5 s andando a su lado (FOTOS/video/*.png; VIDEO=0 lo quita);
#   4. el susto: la cámara a 18 m de un yermón -> tiene que salir al galope;
#   5. fps a 60 m de la manada con manadas y sin ellas.

var _main: Node
var _foto: Node
var _man: Node
var _cont: Node3D
var _dir := ""
var _fallos := 0


func _initialize() -> void:
	get_root().size = Vector2i(1280, 720)
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	_dir = OS.get_environment("FOTOS")
	if _dir == "":
		_dir = ProjectSettings.globalize_path("res://../_fotos_yermon/juego")
	DirAccess.make_dir_recursive_absolute(_dir + "/video")
	create_timer(600.0).timeout.connect(func():
		print("MAL el banco no termino en 600 s")
		quit(1))
	_arranca.call_deferred()


func _espera(s: float) -> void:
	await create_timer(s).timeout


func _comprueba(txt: String, ok: bool) -> void:
	if not ok:
		_fallos += 1
	print(("OK " if ok else "MAL ") + txt)


func _shot(nombre: String) -> void:
	await RenderingServer.frame_post_draw
	get_root().get_texture().get_image().save_png("%s/%s.png" % [_dir, nombre])


func _arranca() -> void:
	var red: Node = get_root().get_node("NetworkManager")
	_main = (load("res://scenes/Main.tscn") as PackedScene).instantiate()
	get_root().add_child(_main)
	await _espera(0.5)
	if not red.is_connected_to_host:
		red.socket.connect_to_url(red.server_url)
	var t0 := Time.get_ticks_msec()
	while not red.is_connected_to_host and Time.get_ticks_msec() - t0 < 20000:
		await process_frame
	red.send_json({"type": "c_auth", "name": "PilotoCarga", "password": "BancoIFCS123"})
	await _espera(25.0)
	if not bool(red.get("es_admin")) and red.has_method("send_editor"):
		red.send_editor("soy_admin")
		await _espera(2.0)
	_foto = _main.get_node("ModoFoto")
	var nave: Node3D = _main.local_ship_node
	var planeta: Node3D = _foto.planeta_cercano(nave.global_position)
	_man = planeta.find_child("Manadas", true, false) if planeta else null
	_comprueba("hay ManadasPlaneta en el planeta", _man != null)
	if _man == null:
		quit(1)
		return
	_cont = _man.get_parent()
	var nd: Vector3 = _cont.to_local(nave.global_position).normalized()

	# 1. cuántas hay y el horario
	var t_pre := Time.get_ticks_msec()
	var lista := _busca(nd, 20000.0)
	print("  %d manadas a menos de 20 km (buscar y preparar: %d ms)" % [lista.size(), Time.get_ticks_msec() - t_pre])
	_comprueba("hay manadas cerca de la ciudad (%d)" % lista.size(), lista.size() > 0)
	if lista.is_empty():
		quit(1)
		return
	var M0: Dictionary = lista[0]
	var t: float = _man.CARAVANAS.ahora()
	var e1: Dictionary = _man._estado(M0, t)
	var e2: Dictionary = _man._estado(M0, t)
	_comprueba("el horario es determinista (mismo sitio dos veces)", (e1["d"] as Vector3).is_equal_approx(e2["d"]))
	var parada := {}
	var marcha := {}
	for M in lista:
		var e: Dictionary = _man._estado(M, t + 20.0)
		if not bool(e["anda"]) and float(e["dur"]) - float(e["dentro"]) > 90.0 and parada.is_empty():
			parada = M
		if bool(e["anda"]) and float(e["dur"]) - float(e["dentro"]) > 40.0 and float(e["dentro"]) > 25.0 and marcha.is_empty():
			marcha = M
	print("  parada: %s  en marcha: %s" % [parada.get("clave", "-"), marcha.get("clave", "-")])

	_foto._entra()
	await _espera(1.0)
	_foto.interfaz_visible(false)

	# 2. manada parada
	if not parada.is_empty():
		var E: Dictionary = _man._estado(parada, _man.CARAVANAS.ahora())
		var d: Vector3 = E["d"]
		var tg: Vector3 = E["rumbo"]
		_camara_mira(d, tg, 260.0, 250.0)
		await _espera(6.0)
		var montados: Array = _man.montados()
		_comprueba("se montan los yermones al acercarse (%d)" % montados.size(), montados.size() > 0)
		await _shot("aire_250m")
		_camara_mira(d, tg, 75.0, 4.0)
		await _espera(4.0)
		await _shot("suelo_45m")
		var anims := {}
		for y in _man.montados():
			anims[y["anim"]] = int(anims.get(y["anim"], 0)) + 1
		print("  haciendo: %s" % anims)
		# de cerca: el yermón más próximo a esa cámara
		var uno := _mas_cercano(d)
		if uno != null:
			var pd: Vector3 = _cont.to_local(uno.global_position).normalized()
			var fwd: Vector3 = -(_cont.global_basis.inverse() * uno.global_basis.z).normalized()
			# con teleobjetivo desde 40 m: a menos de 32 m la cámara ya los asusta
			_camara_mira(pd, fwd, 40.0, 2.5, 20.0)
			await _espera(3.0)
			await _shot("cerca_tele")
			_camara_mira(pd, -fwd.cross(pd).normalized(), 42.0, 1.8, 18.0)
			await _espera(2.0)
			await _shot("cerca_lado")
		# 5. fps con y sin
		_camara_mira(d, tg, 60.0, 6.0)
		await _espera(3.0)
		var con := await _fps(4.0)
		_man._apagado = true
		_man._quita_todas()
		await _espera(1.0)
		var sin := await _fps(4.0)
		_man._apagado = false
		await _espera(2.0)
		print("  fps a 60 m: con manada %.1f, sin %.1f" % [con, sin])
		_comprueba("las manadas cuestan menos de un 15 %% (%.1f -> %.1f fps)" % [sin, con], con >= sin * 0.85)

	# 3. el susto
	var cerca := _mas_cercano(_cont.to_local(_foto.get_viewport().get_camera_3d().global_position).normalized())
	if cerca != null:
		var pd: Vector3 = _cont.to_local(cerca.global_position).normalized()
		var tb := _tangentes(pd)
		_camara_suelo_en((pd + tb[0] * (16.0 / float(_man.planet_radius))).normalized(), pd, 1.7)
		for k in 5:
			await _espera(0.5)
			var cam_l: Vector3 = _cont.to_local(_foto.get_viewport().get_camera_3d().global_position)
			print("  susto t=%.1f amenazas=%d cam_alto=%.1f" % [k * 0.5, _man._amenazas(cam_l).size(),
				cam_l.length() - _man._suelo(cam_l.normalized())])
			for clave in _man._montadas.keys():
				for mb in _man._manadas[clave]["miembros"]:
					if mb.get("nodo") == cerca:
						print("    dist=%.1f t_susto=%.1f alerta=%.1f v=%.2f anim=%s susto=%s" % [
							(mb["d"] as Vector3).angle_to(cam_l.normalized()) * _man.planet_radius,
							mb["t_susto"], mb["alerta"], (mb["v"] as Vector3).length(), cerca.anim, mb["susto"]])
		await _shot("susto")
		var huyen := 0
		for y in _man.montados():
			if str(y["anim"]) in ["galope", "trotar"]:
				huyen += 1
		_comprueba("al acercarse a 16 m huyen (%d al trote o galope)" % huyen, huyen > 0)
	# 4. en marcha: vídeo
	marcha = _elige_marcha(lista)
	print("  en marcha ahora: %s" % marcha.get("clave", "-"))
	if not marcha.is_empty():
		var video := OS.get_environment("VIDEO") != "0"
		for f in (150 if video else 60):
			var E: Dictionary = _man._estado(marcha, _man.CARAVANAS.ahora())
			var d: Vector3 = E["d"]
			var tg: Vector3 = E["rumbo"]
			# a 60 m: más cerca, algún miembro de la fila queda a menos de 32 m y huye
			_camara_lado(d, tg, 60.0, 9.0)
			await process_frame
			if f == 40 or not video:
				await _shot("marcha")
			if video and f % 2 == 0 and f >= 0:
				await _shot("video/%04d" % (f / 2))
		var Em: Dictionary = _man._estado(marcha, _man.CARAVANAS.ahora())
		print("  marcha: anda=%s dentro=%.0f/%.0f montada=%s" % [Em["anda"], Em["dentro"], Em["dur"], _man._montadas.has(marcha["clave"])])
		for mb in marcha["miembros"]:
			if mb.has("nodo") and is_instance_valid(mb["nodo"]):
				var meta: Vector3 = _man._sitio(marcha, Em, mb)
				print("    falta=%.1f m v=%.2f anim=%s" % [(meta.angle_to(mb["d"])) * _man.planet_radius,
					(mb["v"] as Vector3).length(), mb["nodo"].anim])
		var andan := 0
		for y in _man.montados():
			if y["manada"] == marcha["clave"] and str(y["anim"]) in ["caminar", "trotar"]:
				andan += 1
		_comprueba("la manada en marcha va andando (%d caminando)" % andan, andan > 0)

	print("FIN banco manadas: %d fallos" % _fallos)
	quit(0 if _fallos == 0 else 1)


func _busca(nd: Vector3, radio: float) -> Array:
	var out: Array = []
	var vistas := {}
	var paso: float = _man.CELDA * 0.5
	var x := -radio
	while x <= radio:
		var y := -radio
		while y <= radio:
			var c: Vector3i = _man._celda(_man._mueve_dir(nd, x, y))
			if not vistas.has(c):
				vistas[c] = true
				var M: Dictionary = _man._manada(c)
				if not M.is_empty():
					_man._prepara(M)
					out.append(M)
			y += paso
		x += paso
	out.sort_custom(func(a, b): return (a["casa"] as Vector3).dot(nd) > (b["casa"] as Vector3).dot(nd))
	return out


## Una manada que va a seguir andando al menos 40 s más.
func _elige_marcha(lista: Array) -> Dictionary:
	var t: float = _man.CARAVANAS.ahora()
	for M in lista:
		var e: Dictionary = _man._estado(M, t)
		var asustada := false
		for mb in M["miembros"]:
			if float(mb.get("t_susto", 0.0)) > 0.0:
				asustada = true
		if not asustada and bool(e["anda"]) and float(e["dur"]) - float(e["dentro"]) > 40.0 and float(e["dentro"]) > 20.0:
			return M
	return {}


func _tangentes(d: Vector3) -> Array:
	return _man._tangentes(d)


func _mas_cercano(d: Vector3) -> Node3D:
	var mejor: Node3D = null
	var dm := INF
	for y in get_nodes_in_group("yermon"):
		var pd: Vector3 = _cont.to_local((y as Node3D).global_position).normalized()
		var a := pd.angle_to(d)
		if a < dm:
			dm = a
			mejor = y
	return mejor


func _fps(s: float) -> float:
	var n := 0
	var t0 := Time.get_ticks_usec()
	while Time.get_ticks_usec() - t0 < int(s * 1e6):
		await process_frame
		n += 1
	return n / s


## Para colocar la cámara: el más alto entre el relieve dibujado y el analítico (lejos de la nave el
## parche fino no llega y la cámara quedaba dentro de las laderas).
func _suelo(d: Vector3) -> float:
	return maxf(_man._suelo(d), PlanetTerrain.surface_radius(d, _man.planet_radius, _man.terrain_seed, _man.sea_level))


## Cámara a `lejos` m de d, a `alto` m, mirando a d.
func _camara_mira(d: Vector3, tg: Vector3, lejos: float, alto: float, fov := 60.0) -> void:
	var R: float = _man.planet_radius
	var der := tg.cross(d).normalized()
	var dp := (d + (tg * 0.6 + der * 0.8).normalized() * (lejos / R)).normalized()
	var pos := _cont.to_global(dp * (_suelo(dp) + alto))
	var mira := _cont.to_global(d * (_suelo(d) + 1.8))
	var arriba := (_cont.global_basis * d).normalized()
	_foto.pon_camara(Transform3D(Basis.IDENTITY, pos).looking_at(mira, arriba), fov, {})
	_foto.toma_mando_desde_camara()


## Cámara de lado, para ver andar.
func _camara_lado(d: Vector3, tg: Vector3, lejos: float, alto: float) -> void:
	var R: float = _man.planet_radius
	var der := tg.cross(d).normalized()
	var dp := (d + der * (lejos / R) - tg * (8.0 / R)).normalized()
	var pos := _cont.to_global(dp * (_suelo(dp) + alto))
	var mira := _cont.to_global((d - tg * (8.0 / R)).normalized() * (_suelo(d) + 1.8))
	var arriba := (_cont.global_basis * d).normalized()
	_foto.pon_camara(Transform3D(Basis.IDENTITY, pos).looking_at(mira, arriba), 60.0, {})
	_foto.toma_mando_desde_camara()


func _camara_suelo_en(d: Vector3, mira_d: Vector3, alto: float) -> void:
	var pos := _cont.to_global(d * (_suelo(d) + alto))
	var mira := _cont.to_global(mira_d * (_suelo(mira_d) + 1.8))
	var arriba := (_cont.global_basis * d).normalized()
	_foto.pon_camara(Transform3D(Basis.IDENTITY, pos).looking_at(mira, arriba), 65.0, {})
	_foto.toma_mando_desde_camara()
