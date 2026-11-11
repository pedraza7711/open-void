extends SceneTree

# LOS CAMINOS Y LAS CARAVANAS EN EL JUEGO DE VERDAD (CaminosPlaneta.gd, CaravanasPlaneta.gd)
#
#     NAVES_ADMINS=PilotoCarga CIUDAD=1 SCRIPT=caminos_real VENTANA=1 FOTOS=<dir> node server/tests/carga_cliente_real.js
#
# Entra junto a la ciudad, abre el modo foto (admin) y:
#   1. espera la red (c_caminos_pide -> s_caminos) y que el shader reciba los tramos cercanos;
#   2. fotos desde el aire (300 m y 1500 m) sobre la pista que sale de la ciudad;
#   3. fotos a ras de suelo en la pista (con su atrezzo) y en un poste de señales;
#   4. busca una caravana en marcha, se pone delante y la graba pasando (FOTOS/video/*.png); con la
#      camara en medio de la pista comprueba que se aparta;
#   5. caravanas en el radar de la nave;
#   6. fps a 250 m sobre la pista con caminos y caravanas y sin ellos.
# VIDEO=0 no graba los fotogramas del video.

const PT := preload("res://scripts/PlanetTerrain.gd")

var _main: Node
var _foto: Node
var _cont: Node3D
var _cam: Node
var _car: Node
var _dir := ""
var _fallos := 0


func _initialize() -> void:
	get_root().size = Vector2i(1280, 720)
	# Sin vsync: los fps de verdad, no los 60 del monitor.
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	_dir = OS.get_environment("FOTOS")
	if _dir == "":
		_dir = ProjectSettings.globalize_path("res://../_capturas_director/caminos")
	DirAccess.make_dir_recursive_absolute(_dir)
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
	_cam = planeta.find_child("Caminos", true, false) if planeta else null
	_car = planeta.find_child("Caravanas", true, false) if planeta else null
	_comprueba("hay CaminosPlaneta y CaravanasPlaneta en el planeta", _cam != null and _car != null)
	if _cam == null or _car == null:
		quit(1)
		return
	_cont = _cam.get_parent()
	# 1. la red
	var t1 := Time.get_ticks_msec()
	while _cam.red.is_empty() and Time.get_ticks_msec() - t1 < 20000:
		await process_frame
	var n_tramos: int = _cam.tramos.size()
	var km := 0.0
	for t in _cam.tramos:
		km += float(t["largo"]) / 1000.0
	_comprueba("llega la red de caminos (%d tramos, %.0f km, %d rutas, %d postes de señales, en %.1f s)" % [n_tramos, km,
		(_cam.red.get("rutas", []) as Array).size(), (_cam.red.get("cruces", []) as Array).size(), (Time.get_ticks_msec() - t1) / 1000.0], n_tramos > 0)
	if n_tramos == 0:
		quit(1)
		return
	await _espera(1.0)
	_comprueba("el shader del terreno recibe tramos cercanos (%d)" % _cam.segmentos_en_shader(), _cam.segmentos_en_shader() > 0)
	# La radio del radar: desde la nave en la ciudad.
	var cars_radar := 0
	for i in 20:
		await _espera(0.2)
		cars_radar = maxi(cars_radar, _car.en_radar.size())
	_comprueba("hay caravanas en el radar de la nave (%d)" % cars_radar, cars_radar > 0)
	print("  cargueros volando cerca de la ciudad: %d" % _car._cargueros.size())
	_foto._entra()
	await _espera(1.0)
	_foto.interfaz_visible(false)

	# El tramo que sale de la ciudad (o el mas largo)
	var tr := _tramo_ciudad()
	var s_ver := minf(1600.0, float(tr["largo"]) * 0.5)
	var q: Array = _cam.punto_tramo(tr, s_ver)
	var d: Vector3 = q[0]
	var tg: Vector3 = q[1]
	# 2. desde el aire
	for alto in [300.0, 900.0]:
		_camara_aire(d, tg, alto)
		await _espera(5.0)
		await _shot("aire_%dm" % int(alto))
	# 3. a ras de suelo, en la pista
	_camara_suelo(d, tg, 1.8, 0.0)
	await _espera(6.0)
	await _shot("suelo_pista")
	_camara_suelo(d, tg, 9.0, 14.0)
	await _espera(3.0)
	await _shot("suelo_pista_lado")
	# el tendido de postes y los mojones (un tramo con postes, cerca de un km redondo)
	for t in _cam.tramos:
		if bool(t["postes"]) and float(t["largo"]) > 1200.0:
			var qp: Array = _cam.punto_tramo(t, 1000.0)
			_camara_suelo(qp[0], qp[1], 4.5, -9.0)
			await _espera(6.0)
			await _shot("postes_mojon")
			break
	# una pasarela en un vado, si la hay
	for t in _cam.tramos:
		var ag: Array = t["agua"]
		if not ag.is_empty():
			var cum: PackedFloat64Array = t["cum"]
			var sv: float = (cum[int(ag[0][0])] + cum[int(ag[0][1])]) * 0.5
			var qv: Array = _cam.punto_tramo(t, sv)
			_camara_mira(qv[0], qv[1], 18.0, 5.0)
			await _espera(6.0)
			await _shot("pasarela_vado")
			break
	# el muelle frente a un puesto flotante
	for n in _cam.nodos:
		if str(n.get("tipo", "")) == "muelle":
			var o: Vector3 = n["orilla"]
			var m: Vector3 = n["mar"]
			var tgm := (m - o)
			tgm = (tgm - o * tgm.dot(o)).normalized()
			_camara_mira((o + tgm * (30.0 / float(_cam.planet_radius))).normalized(), tgm, 40.0, 12.0)
			await _espera(6.0)
			await _shot("muelle")
			break
	# el poste de señales de un cruce (o de la salida de un pueblo)
	var cruces: Array = _cam.red.get("cruces", [])
	var cruce: Dictionary = {}
	for c in cruces:
		if cruce.is_empty() or str(_cam.red["nodos"][int(c["nodo"])].get("tipo")) == "cruce":
			cruce = c
			if str(_cam.red["nodos"][int(c["nodo"])].get("tipo")) == "cruce":
				break
	if not cruce.is_empty():
		var dc := Vector3(float(cruce["d"][0]), float(cruce["d"][1]), float(cruce["d"][2])).normalized()
		var r0: Dictionary = cruce["rotulos"][0]
		var tt: Dictionary = _cam.tramos[int(r0["tramo"])]
		var tgc: Vector3 = _cam._rumbo_desde(tt, int(r0["sentido"]))
		_camara_mira(dc, tgc, 30.0, 12.0)
		await _espera(5.0)
		var senales := 0
		var poste := Vector3.ZERO
		for k in _cam._cruces_montados:
			senales += 1
			var nd = _cam._cruces_montados[k]
			if is_instance_valid(nd) and poste == Vector3.ZERO:
				var mmi := nd.get_node_or_null("cm_senal") as MultiMeshInstance3D
				if mmi:
					var pl: Vector3 = _cam.to_local(mmi.global_transform * mmi.multimesh.get_instance_transform(0).origin)
					if pl.normalized().dot(dc) > cos(60.0 / float(_cam.planet_radius)):
						poste = pl
		_comprueba("el poste de señales se monta (%d montados)" % senales, senales > 0 and poste != Vector3.ZERO)
		if poste != Vector3.ZERO:
			# De frente al poste, a 11 m y a la altura de los rotulos.
			var R: float = _cam.planet_radius
			var pd := poste.normalized()
			var der := tgc.cross(pd).normalized()
			var cd := (pd - der * (11.0 / R) + tgc * (3.0 / R)).normalized()
			var pos := _cont.to_global(cd * (maxf(_suelo(cd), _suelo(pd)) + 3.0))
			var arriba := (_cont.global_basis * pd).normalized()
			_foto.pon_camara(Transform3D(Basis.IDENTITY, pos).looking_at(_cont.to_global(pd * (poste.length() + 2.5)), arriba), 55.0, {})
			_foto.toma_mando_desde_camara()
			await _espera(3.0)
		await _shot("cruce_senal")

	# 4. una caravana
	var objetivo := _caravana_cercana(d)
	_comprueba("hay una caravana en marcha que seguir", not objetivo.is_empty())
	if not objetivo.is_empty():
		await _graba_caravana(objetivo)
	# 6. fps a 250 m
	_camara_aire(d, tg, 250.0)
	await _espera(4.0)
	var con := await _fps(4.0)
	var mats: Array = _cam._materiales()
	_cam.set_process(false)
	for m in mats:
		m.set_shader_parameter("camino_n", 0)
	await _espera(1.5)
	var sin_pista := await _fps(4.0)
	_car.set_process(false)
	_cam.visible = false
	_car.visible = false
	await _espera(1.5)
	var sin := await _fps(4.0)
	print("  fps a 250 m sin la pista del shader (con atrezzo y caravanas): %.1f" % sin_pista)
	_cam.visible = true
	_car.visible = true
	_cam.set_process(true)
	_car.set_process(true)
	_cam._ult_sel = Vector3.ZERO
	print("  fps a 250 m: con caminos y caravanas %.1f, sin ellos %.1f" % [con, sin])
	_comprueba("caminos y caravanas cuestan poco (menos de un 8 %% de fps)", con >= sin * 0.92)
	_foto._sale()
	print("FOTOS: " + _dir)
	quit(0 if _fallos == 0 else 1)


func _tramo_ciudad() -> Dictionary:
	var mejor: Dictionary = {}
	for t in _cam.tramos:
		var na: Dictionary = _cam.nodos[int(t["a"])]
		var nb: Dictionary = _cam.nodos[int(t["b"])]
		var de_ciudad := str(na["tipo"]) == "ciudad" or str(nb["tipo"]) == "ciudad"
		if de_ciudad and float(t["largo"]) > 2500.0:
			return t
		if mejor.is_empty() or float(t["largo"]) > float(mejor["largo"]):
			mejor = t
	return mejor


func _suelo(d: Vector3) -> float:
	var s: Node = _cont.get_node_or_null("PlanetSurface")
	# Con el mar: sobre el agua, la lamina (la camara no se mete debajo).
	return PT.surface_radius(d, float(_cam.planet_radius), float(s.get("terrain_seed")) if s else 0.0, float(s.get("sea_level")) if s else 0.0)


## Camara a `alto` m sobre la pista, algo atras y mirando adelante y abajo.
func _camara_aire(d: Vector3, tg: Vector3, alto: float) -> void:
	var R: float = _cam.planet_radius
	var dp := (d - tg * (alto * 0.9 / R)).normalized()
	var pos := _cont.to_global(dp * (_suelo(dp) + alto))
	var mira := _cont.to_global(d * _suelo(d))
	var arriba := (_cont.global_basis * d).normalized()
	_foto.pon_camara(Transform3D(Basis.IDENTITY, pos).looking_at(mira, arriba), 65.0, {})
	_foto.toma_mando_desde_camara()


## Camara en la pista (o a `lado` m), a `alto` m, mirando a lo largo de ella.
func _camara_suelo(d: Vector3, tg: Vector3, alto: float, lado: float) -> void:
	var R: float = _cam.planet_radius
	var der := tg.cross(d).normalized()
	var dp := (d + der * (lado / R)).normalized()
	var pos := _cont.to_global(dp * (_suelo(dp) + alto))
	var dl := (d + tg * (60.0 / R)).normalized()
	var mira := _cont.to_global(dl * (_suelo(dl) + 1.5))
	var arriba := (_cont.global_basis * d).normalized()
	_foto.pon_camara(Transform3D(Basis.IDENTITY, pos).looking_at(mira, arriba), 70.0, {})
	_foto.toma_mando_desde_camara()


## Camara a `lejos` m de `d` (hacia el rumbo), a `alto` m, mirando a d.
func _camara_mira(d: Vector3, tg: Vector3, lejos: float, alto: float) -> void:
	var R: float = _cam.planet_radius
	var der := tg.cross(d).normalized()
	var dp := (d + (tg * 0.6 + der * 0.8).normalized() * (lejos / R)).normalized()
	var pos := _cont.to_global(dp * (_suelo(dp) + alto))
	var mira := _cont.to_global(d * (_suelo(d) + 2.2))
	var arriba := (_cont.global_basis * d).normalized()
	_foto.pon_camara(Transform3D(Basis.IDENTITY, pos).looking_at(mira, arriba), 60.0, {})
	_foto.toma_mando_desde_camara()


## La caravana en marcha mas cercana a `d`: {ruta, salida}.
func _caravana_cercana(d: Vector3) -> Dictionary:
	var t: float = _car.ahora() + 10.0
	var mejor: Dictionary = {}
	var dm := INF
	for k in _car._rutas.size():
		var P: Dictionary = _car._rutas[k]
		for x in _car.activas(P, t):
			var e: Dictionary = x["estado"]
			if str(e["fase"]) != "marcha" or float(e["recorrido"]) < 200.0 or float(P["largo"]) - float(e["recorrido"]) < 600.0:
				continue
			var p: Vector3 = _car._en_ruta(P, int(x["salida"]["sentido"]), float(e["recorrido"]))[0]
			# Mejor un tren de carga (el mas vistoso) aunque este algo mas lejos.
			var m := acos(clampf(p.dot(d), -1.0, 1.0))
			# Cerca de la ciudad: el modo foto toma la vertical de alli y a mucha distancia la camara sale girada.
			if m * float(_cam.planet_radius) > 20000.0:
				continue
			m += 0.0 if str(x["salida"]["tipo"]) == "tren" else 0.06
			if m < dm:
				dm = m
				mejor = {"ruta": k, "salida": x["salida"]}
	return mejor


## Delante de la caravana, en su pista: la ve venir y pasar (fotogramas para el video), y comprueba
## que se aparta de la camara puesta en medio.
func _graba_caravana(o: Dictionary) -> void:
	var P: Dictionary = _car._rutas[int(o["ruta"])]
	var c: Dictionary = o["salida"]
	var sentido: int = c["sentido"]
	var t: float = _car.ahora()
	var e: Dictionary = _car.estado(P, c, t)
	# 140 m por delante de donde estara en 2 s.
	var r_cam: float = float(e["recorrido"]) + float(c["vel"]) * 2.0 + 140.0
	var q: Array = _car._en_ruta(P, sentido, r_cam)
	var d: Vector3 = q[0]
	var tg: Vector3 = q[1]
	# Camara en la pista, mirando hacia la caravana que viene (al reves del rumbo).
	var R: float = _cam.planet_radius
	var pos := _cont.to_global(d * (_suelo(d) + 1.7))
	var dl := (d - tg * (80.0 / R)).normalized()
	var arriba := (_cont.global_basis * d).normalized()
	_foto.pon_camara(Transform3D(Basis.IDENTITY, pos).looking_at(_cont.to_global(dl * (_suelo(dl) + 2.0)), arriba), 62.0, {})
	_foto.toma_mando_desde_camara()
	print("  caravana: %s con %d remolques, %.1f m/s, ruta %d (%.1f km)" % [c["tipo"], int(c["remolques"]), float(c["vel"]),
		int(o["ruta"]), float(P["largo"]) / 1000.0])
	var clave := "%d:%d" % [int(o["ruta"]), int(c["j"])]
	var video := OS.get_environment("VIDEO") != "0"
	var dir_v := _dir + "/video"
	if video:
		DirAccess.make_dir_recursive_absolute(dir_v)
	var off_max := 0.0
	var montada := false
	var cerca_min := INF
	var f := 0
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 16000:
		await process_frame
		var g: Dictionary = _car._vis.get(clave, {})
		if not g.is_empty():
			montada = true
			off_max = maxf(off_max, absf(float(g["off"])))
			var n0: Node3D = g["nodos"][0]
			cerca_min = minf(cerca_min, n0.global_position.distance_to(pos))
		if video and (Time.get_ticks_msec() - t0) >= f * 66:
			await RenderingServer.frame_post_draw
			var img := get_root().get_texture().get_image()
			img.resize(960, 540, Image.INTERPOLATE_BILINEAR)
			img.save_jpg("%s/f%04d.jpg" % [dir_v, f], 0.88)
			f += 1
		if f == 75:
			await _shot("caravana_llega")
	_comprueba("la caravana se monta al acercarse", montada)
	_comprueba("pasa cerca de la camara (%.1f m)" % cerca_min, cerca_min < 30.0)
	_comprueba("se aparta de la camara puesta en la pista (%.1f m de lado)" % off_max, off_max > 2.5)
	# Una de lado, de cerca, para ver los remolques
	var t2: float = _car.ahora()
	var e2: Dictionary = _car.estado(P, c, t2)
	if not e2.is_empty():
		var q2: Array = _car._en_ruta(P, sentido, float(e2["recorrido"]) + float(c["vel"]) * 3.0 - 8.0)
		_camara_mira(q2[0], q2[1], 26.0, 6.0)
		await _espera(3.0)
		await _shot("caravana_lado")


func _fps(s: float) -> float:
	var n := 0
	var t0 := Time.get_ticks_usec()
	while Time.get_ticks_usec() - t0 < int(s * 1e6):
		await process_frame
		n += 1
	return n / s
