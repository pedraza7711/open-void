extends SceneTree

# LOS HITOS EN EL JUEGO DE VERDAD (HitosPlaneta.gd, server/hitos.js)
#
#     NAVES_ADMINS=PilotoCarga CIUDAD=1 SCRIPT=hitos_real VENTANA=1 FOTOS=<dir> node server/tests/carga_cliente_real.js
#
# Entra junto a la ciudad, abre el modo foto (admin: sin limite de distancia) y:
#   1. espera a que el servidor mande los hitos cercanos (c_hitos_pide -> s_hitos);
#   2. visita hasta 12 de familias distintas: pone la camara a unos 45 m, espera a que se monten y
#      les hace una foto (FOTOS/hito_NN_<tipo>.png); comprueba que tienen piezas y colision;
#   3. sobrevuela a 250 m y mide los fps con los hitos y sin ellos.

const PT := preload("res://scripts/PlanetTerrain.gd")

var _main: Node
var _foto: Node
var _cont: Node3D
var _hitos: Node
var _dir := ""
var _fallos := 0


func _initialize() -> void:
	get_root().size = Vector2i(1280, 720)
	_dir = OS.get_environment("FOTOS")
	if _dir == "":
		_dir = ProjectSettings.globalize_path("res://../_capturas_director/hitos")
	DirAccess.make_dir_recursive_absolute(_dir)
	create_timer(420.0).timeout.connect(func():
		print("MAL el banco no termino en 420 s")
		quit(1))
	_arranca.call_deferred()


func _espera(s: float) -> void:
	await create_timer(s).timeout


func _comprueba(txt: String, ok: bool) -> void:
	if not ok:
		_fallos += 1
	print(("OK " if ok else "MAL ") + txt)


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
	_foto._entra()
	await _espera(1.0)
	_foto.interfaz_visible(false)
	var nave: Node3D = _main.local_ship_node
	var planeta: Node3D = _foto.planeta_cercano(nave.global_position)
	_hitos = planeta.find_child("Hitos", true, false) if planeta else null
	_comprueba("hay HitosPlaneta en el planeta", _hitos != null)
	if _hitos == null:
		quit(1)
		return
	_cont = _hitos.get_parent()
	# 1. llegan los hitos
	var t1 := Time.get_ticks_msec()
	while _hitos.conocidos().is_empty() and Time.get_ticks_msec() - t1 < 15000:
		await process_frame
	var conocidos: Dictionary = _hitos.conocidos()
	_comprueba("el servidor manda los hitos cercanos (%d en %.1f s)" % [conocidos.size(), (Time.get_ticks_msec() - t1) / 1000.0],
		conocidos.size() >= 5)
	# Las señales: en el radar (desde la nave, en la ciudad) y [R] identifica la mas cercana.
	var sen: Node = _main.get("senales")
	await _espera(1.0)
	_comprueba("hay señales de hitos en el radar (%d)" % (sen.en_radar.size() if sen else -1), sen != null and sen.en_radar.size() > 0)
	if sen and sen.en_radar.size() > 0:
		var txt: String = sen.escaneo()
		print("  [R] -> " + txt)
		_comprueba("el escaner identifica la mas cercana", txt != "" and sen.identificados.size() == 1)
		var s0: Dictionary = sen.en_radar[0]
		print("  señal: %s a %.1f km, error %.0f m" % [s0["firma"], float(s0["dist"]) / 1000.0, float(s0["err"])])
	# 2. visitas: los mas cercanos de familias distintas primero
	var c_nave := _cont.to_local(nave.global_position).normalized()
	var lista := conocidos.values()
	lista.sort_custom(func(a, b): return _d(a).distance_to(c_nave) < _d(b).distance_to(c_nave))
	var elegidos: Array = []
	var kits := {}
	for h in lista:
		if not kits.has(h["k"]) and elegidos.size() < 12:
			kits[h["k"]] = true
			elegidos.append(h)
	for h in lista:
		if elegidos.size() >= 12:
			break
		if not elegidos.has(h):
			elegidos.append(h)
	var n := 0
	var sin_piezas := 0
	var traza := OS.get_environment("TRAZA_PARCHE") == "1"
	for h in elegidos:
		await _visita(h)
		if traza:
			var sf: Node = _cont.get_node("PlanetSurface")
			for fr in range(90):
				await process_frame
				if fr % 6 == 0:
					var cd := _cont.to_local(_foto.camara().global_position).normalized()
					print("    f%d centro a %.0f m, tarea %d, morph %.2f, medio %.0f" % [fr, sf._patch_center.distance_to(cd) * _hitos.planet_radius,
						sf._build_task, sf._morph, sf._patch_half_size])
		var t2 := Time.get_ticks_msec()
		while not _hitos.montados().has(h["id"]) and Time.get_ticks_msec() - t2 < 8000:
			await process_frame
		var nodo: Node3D = _hitos._montados.get(h["id"])
		var mallas := 0
		var cajas := 0
		if nodo:
			for c in nodo.get_children():
				if c is MultiMeshInstance3D:
					mallas += 1
				elif c is StaticBody3D:
					cajas += c.get_child_count()
		if mallas == 0:
			sin_piezas += 1
		await _espera(3.0)
		await RenderingServer.frame_post_draw
		var ruta := "%s/hito_%02d_%s.png" % [_dir, n, h["t"]]
		get_root().get_texture().get_image().save_png(ruta)
		var suelo_c := PT.surface_radius(_d(h), _hitos.planet_radius, _surfv("terrain_seed"), _surfv("sea_level"))
		var vista: float = _cont.get_node("PlanetSurface").altura_vista(_d(h))
		print("  %s «%s» (%s, %s): %d piezas distintas, %d cajas; suelo servidor %.1f, cliente %+.1f, dibujado %+.1f" % [h["t"], h["nm"], h["k"],
			h.get("es", "?"), mallas, cajas, float(h["r0"]), suelo_c - float(h["r0"]), vista - float(h["r0"])])
		n += 1
	_comprueba("los %d hitos visitados se montan con piezas" % n, sin_piezas == 0 and n > 0)
	# 3. fps a 250 m
	var c: Dictionary = elegidos[0]
	var d := _d(c)
	var r := PT.surface_radius(d, _hitos.planet_radius, _surfv("terrain_seed"), _surfv("sea_level"))
	var pos := _cont.to_global(d * (r + 250.0))
	var arriba := (_cont.global_basis * d).normalized()
	var lado := arriba.cross(Vector3.RIGHT if absf(arriba.x) < 0.9 else Vector3.FORWARD).normalized()
	_foto.pon_camara(Transform3D(Basis.IDENTITY, pos).looking_at(pos + lado * 1000.0 - arriba * 250.0, arriba), 70.0, {})
	_foto.toma_mando_desde_camara()
	await _espera(3.0)
	var con := await _fps(3.0)
	_hitos.visible = false
	await _espera(1.0)
	var sin := await _fps(3.0)
	_hitos.visible = true
	print("  fps a 250 m: con hitos %.1f, sin hitos %.1f (%d montados)" % [con, sin, _hitos.montados().size()])
	_comprueba("los hitos cuestan poco (menos de un 12 %% de fps)", con >= sin * 0.88)
	await RenderingServer.frame_post_draw
	get_root().get_texture().get_image().save_png("%s/hitos_desde_250m.png" % _dir)
	_foto._sale()
	await _espera(1.0)
	# 4. El Cuaderno: con lo descubierto (aqui, los hitos cercanos apuntados a mano) y su mapa.
	var cu: Dictionary = sen.cuaderno
	var guardado := cu.duplicate(true)
	var k := 0
	for h in _hitos.conocidos().values():
		cu[h["id"]] = {"nm": h["nm"], "t": h["t"], "k": h["k"], "f": h["f"], "nx": h["nx"], "ny": h["ny"], "nz": h["nz"],
			"planeta": _hitos.planet_id, "primero": k % 3 == 0, "cuando": "2026-10-23T18:%02d:00" % k,
			"bit": ["Último registro: «Perdemos altitud».", "La caja negra sigue grabando. Lleva años grabando viento."]}
		k += 1
	_main.abre_cuaderno()
	var panel: Control = _main.cuaderno_hitos
	var t3 := Time.get_ticks_msec()
	while panel._texturas.is_empty() and Time.get_ticks_msec() - t3 < 30000:
		await process_frame
	_comprueba("el cuaderno se abre con su mapa (%.1f s) y lista %d hitos" % [(Time.get_ticks_msec() - t3) / 1000.0, panel._lista.item_count],
		panel.visible and not panel._texturas.is_empty() and panel._lista.item_count == k)
	if panel._ids.size() > 3:
		panel._elige(str(panel._ids[3]))
	await _espera(0.6)
	await RenderingServer.frame_post_draw
	get_root().get_texture().get_image().save_png("%s/cuaderno.png" % _dir)
	panel.visible = false
	sen.cuaderno = guardado
	print("FOTOS: " + _dir)
	quit(0 if _fallos == 0 else 1)


func _surfv(k: String) -> float:
	var s: Node = _cont.get_node_or_null("PlanetSurface")
	return float(s.get(k)) if s else 0.0


func _d(h: Dictionary) -> Vector3:
	return Vector3(float(h["nx"]), float(h["ny"]), float(h["nz"])).normalized()


## Camara a ~45 m del hito, a 18 m de altura, mirando a su centro.
func _visita(h: Dictionary) -> void:
	var d := _d(h)
	var r0 := float(h.get("r0", 0.0))
	var radio := clampf(float((h.get("pl", {}) as Dictionary).get("radio", 20)), 12.0, 60.0)
	var ex: Array = h["ex"]
	var vx := Vector3(float(ex[0]), float(ex[1]), float(ex[2]))
	var lejos := radio * 0.9 + 14.0
	var p_loc := d * r0 + vx * lejos
	var dc := p_loc.normalized()
	var suelo := PT.surface_radius(dc, _hitos.planet_radius, _surfv("terrain_seed"), _surfv("sea_level"))
	# por encima de lo mas alto entre la camara y el hito (que no lo tape una loma)
	var techo := maxf(suelo, r0)
	for f in [0.25, 0.5, 0.75]:
		var q := (d * r0).lerp(p_loc, f).normalized()
		techo = maxf(techo, PT.surface_radius(q, _hitos.planet_radius, _surfv("terrain_seed"), _surfv("sea_level")))
	p_loc = dc * (techo + 10.0 + radio * 0.35)
	var pos := _cont.to_global(p_loc)
	var centro := _cont.to_global(d * (r0 + 3.0))
	var arriba := (_cont.global_basis * d).normalized()
	_foto.pon_camara(Transform3D(Basis.IDENTITY, pos).looking_at(centro, arriba), 65.0, {})
	_foto.toma_mando_desde_camara()


func _fps(s: float) -> float:
	var n := 0
	var t0 := Time.get_ticks_usec()
	while Time.get_ticks_usec() - t0 < int(s * 1e6):
		await process_frame
		n += 1
	return n / s
