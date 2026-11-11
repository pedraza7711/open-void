extends SceneTree

# BANCO: los pueblos, puestos y asentamientos del mar en la pagina MAPA del MFD
#
#     PUEBLO=dia FLOTANTE=1 ALTO=300 SCRIPT=mapa_pueblos VENTANA=1 FOTOS=<dir> node server/tests/carga_cliente_real.js
#
# La nave aparece sobre un asentamiento del mar. Comprueba que MapaMovil.capas
# trae los puestos del planeta (con el del mar marcado) y pinta la pagina MAPA
# en un lienzo propio para la foto, a dos alcances.

const MFD := preload("res://scripts/MFDLienzo.gd")

var _red: Node
var _main: Node
var _fallos := 0
var _dir := ""


func _initialize() -> void:
	get_root().size = Vector2i(1280, 720)
	create_timer(150.0).timeout.connect(func():
		print("  MAL  el banco no termino en 150 s")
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


func comprueba(n: String, ok: bool, d := "") -> void:
	if not ok:
		_fallos += 1
	print("  %s  %s   %s" % ["OK " if ok else "MAL", n, d])


func _arranca() -> void:
	_red = get_root().get_node("NetworkManager")
	_main = (load("res://scenes/Main.tscn") as PackedScene).instantiate()
	get_root().add_child(_main)
	await create_timer(0.5).timeout
	if not _red.is_connected_to_host:
		_red.socket.connect_to_url(_red.server_url)
	await _espera(func(): return _red.is_connected_to_host, 20.0)
	_red.send_json({"type": "c_auth", "name": "PilotoCarga", "password": "BancoIFCS123"})
	var hay := await _espera(func():
		var n = _main.active_ships.get(_red.local_player_id)
		return n != null and is_instance_valid(n), 30.0)
	comprueba("la nave aparece", hay)
	if not hay:
		quit(1)
		return
	var nave: Node3D = _main.active_ships.get(_red.local_player_id)
	nave.set("avionica_a_pie", true)
	var mapa := get_root().find_child("MapaMovil", true, false)
	var con := await _espera(func(): return mapa != null and mapa.textura != null, 40.0)
	comprueba("el mapa tiene relieve", con)
	if not con:
		quit(1)
		return
	mapa.zoom = 0
	mapa.acerca(0)
	await _espera(func(): return not mapa.marco_textura.is_empty(), 20.0)
	var pid := str(mapa._planeta.get("player_id"))
	var crudos: Array = _red.get_puestos_for_planet(pid)
	print("    planeta del mapa %s: %d puestos en el cliente" % [pid, crudos.size()])
	var arriba: Vector3 = (nave.global_position - mapa._planeta.global_position)
	print("    nave a %.0f m del centro; base del planeta %s" % [arriba.length(), mapa._planeta.global_transform.basis])
	for x in crudos:
		var n := Vector3(float(x.get("nx")), float(x.get("ny")), float(x.get("nz")))
		print("      %s %s %s  cos %.4f" % [x.get("nombre"), x.get("estilo", "-"), x.get("deckRadius"), n.dot(arriba.normalized())])
	var capas: Dictionary = mapa.capas(nave)
	var pus: Array = capas.get("puestos", [])
	var mar := pus.filter(func(x): return bool(x["mar"]))
	comprueba("el mapa trae los puestos del planeta", pus.size() > 0, "%d puestos" % pus.size())
	comprueba("hay un asentamiento del mar marcado", mar.size() > 0, "%d del mar" % mar.size())
	var cerca := INF
	for x in pus:
		cerca = minf(cerca, (x["p"] as Vector2).length())
	comprueba("el del mar queda bajo la nave", cerca < 1000.0, "%.0f m" % cerca)
	for x in pus:
		print("    %s %s  %.0f m  radio %.0f" % ["MAR" if x["mar"] else "   ", x["nombre"], (x["p"] as Vector2).length(), x["radio"]])

	# Un lienzo MFD propio en la pagina MAPA, para la foto.
	var vp := SubViewport.new()
	vp.size = Vector2i(1024, 640)
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	var l: Control = MFD.new()
	l.size = Vector2(vp.size)
	l.modo = "nav"
	l.pagina = (l.paginas() as Array).find("MAPA")
	vp.add_child(l)
	get_root().add_child(vp)
	for alc in [0, 2]:
		mapa.zoom = alc
		mapa.acerca(0)
		await _espera(func(): return not mapa.marco_textura.is_empty(), 20.0)
		for i in 10:
			l.queue_redraw()
			await process_frame
		await RenderingServer.frame_post_draw
		if _dir != "":
			var ruta := _dir.path_join("mapa_pueblos_%d.png" % alc)
			vp.get_texture().get_image().save_png(ruta)
			print("    foto ", ruta)
	print("FALLOS: %d" % _fallos)
	quit(1 if _fallos > 0 else 0)
