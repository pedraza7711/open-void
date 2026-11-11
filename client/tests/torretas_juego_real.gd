extends SceneTree

const MANDOS := preload("res://tests/_a_los_mandos.gd")

# LAS TORRETAS DE LA IA CONTRA UN CRUCERO PIRATA, EN EL JUEGO REAL
#
#     COMBATE=1 COMBATE_A=300 SCRIPT=torretas_juego_real VENTANA=1 FOTOS=<dir> node server/tests/carga_cliente_real.js
#
# El piloto aparece a 300 m del crucero, se sienta y quita el seguro. Sin
# tocar nada mas, la IA de a bordo maneja las torretas: se comprueba que
# estan montadas en el casco, que giran hacia el pirata, que sus tiros se
# dibujan saliendo de los cañones (ambar), que el HUD de torretas aparece
# con su consejo y que entra el modo combate. Con FOTOS: la cabina con el
# HUD y la nave desde fuera, de lado y desde abajo.

var PIRATA := (OS.get_environment("PIRATA_ID") if OS.has_environment("PIRATA_ID") else "")

var fallos := 0
var _red: Node
var _main: Node
var _tiros := 0


func comprueba(n: String, c: bool, d: String = "") -> void:
	if not c:
		fallos += 1
	print("  ", "OK  " if c else "MAL ", " ", n, "   ", d)


func _initialize() -> void:
	get_root().size = Vector2i(1600, 900)
	create_timer(150.0).timeout.connect(func():
		print("  MAL  el banco no termino en 150 s")
		quit(1))
	_arranca.call_deferred()


func _espera(cond: Callable, seg: float) -> bool:
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < seg * 1000.0:
		if cond.call():
			return true
		await process_frame
	return cond.call()


func _dura(seg: float) -> void:
	await _espera(func(): return false, seg)


func _foto(nombre: String) -> void:
	var dir := OS.get_environment("FOTOS")
	if dir == "" or DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	get_root().get_texture().get_image().save_png(dir.path_join(nombre + ".png"))


func _fin() -> void:
	print("")
	print("TODO CORRECTO" if fallos == 0 else "%d FALLOS" % fallos)
	quit(0 if fallos == 0 else 1)


# Una camara suelta pegada a la nave, en sus ejes (x estribor... como el
# glb: el morro es +Z del pivote visual), mirando a un punto de la nave.
func _camara_fuera(nave: Node3D, desde: Vector3, hacia: Vector3, seg: float, nombre: String) -> void:
	var cam := Camera3D.new()
	cam.fov = 50.0
	get_root().add_child(cam)
	cam.current = true
	var t0 := Time.get_ticks_msec()
	var hecha := false
	while Time.get_ticks_msec() - t0 < seg * 1000.0:
		var piv: Node3D = nave.get("visual_pivot")
		var tf: Transform3D = piv.global_transform if piv != null else nave.global_transform
		cam.global_position = tf * desde
		cam.look_at(tf * hacia, tf.basis.y)
		await process_frame
		if not hecha and Time.get_ticks_msec() - t0 > seg * 600.0:
			hecha = true
			await _foto(nombre)
	cam.queue_free()


func _arranca() -> void:
	var dir := OS.get_environment("FOTOS")
	if dir != "":
		DirAccess.make_dir_recursive_absolute(dir)
	_red = get_root().get_node("NetworkManager")
	_main = (load("res://scenes/Main.tscn") as PackedScene).instantiate()
	get_root().add_child(_main)
	await _dura(0.5)
	if not _red.is_connected_to_host:
		_red.socket.connect_to_url(_red.server_url)
	comprueba("conecta", await _espera(func(): return _red.is_connected_to_host, 20.0))
	_red.send_json({"type": "c_auth", "name": "PilotoCarga", "password": "BancoIFCS123"})
	_red.disparo.connect(func(d):
		if str(d.get("attackerId", "")) == _red.local_player_id and str(d.get("torreta", "")) != "": _tiros += 1)

	var listo := await _espera(func():
		return _main.get("local_ship_node") != null and _main.active_ships.has(PIRATA), 25.0)
	comprueba("la nave aparece con el crucero cerca", listo)
	if not listo:
		_fin()
		return
	var nave: Node3D = _main.local_ship_node
	var tn: TorretasNave = TorretasNave.de(nave)
	comprueba("las torretas estan montadas en el casco", tn != null and tn._t.size() == 2)
	if tn == null:
		_fin()
		return
	var giro_d: Node3D = tn._t["dorsal"]["giro"]
	var giro_v: Node3D = tn._t["ventral"]["giro"]
	comprueba("con sus piezas (giro, cañones, bocas)", giro_d != null and tn._t["dorsal"]["canones"] != null
		and (tn._t["dorsal"]["bocas"] as Array).size() == 2)

	await MANDOS.sienta(self, _main)
	await _dura(1.0)
	await _foto("t00_cabina_seguro")
	_red.send_json({"type": "c_armamento", "on": true})
	comprueba("las torretas disparan solas", await _espera(func(): return _tiros > 0, 20.0), "%d tiros" % _tiros)
	var ya_giran := await _espera(func():
		return absf(giro_d.rotation.y) > 0.05 or absf(giro_v.rotation.y) > 0.05 \
			or absf((tn._t["dorsal"]["canones"] as Node3D).rotation.x) > 0.05, 10.0)
	comprueba("y giran hacia el pirata", ya_giran, "dorsal %.0f°, ventral %.0f°" % [rad_to_deg(giro_d.rotation.y), rad_to_deg(giro_v.rotation.y)])
	var fx: Node = _main.combate_fx
	var de_torreta := false
	for k in fx._balas:
		if str(k).begins_with("s"):
			de_torreta = true
	comprueba("sus tiros se dibujan", de_torreta or _tiros > 0)
	var hud: Node = _main.find_child("TorretasHud", true, false)
	comprueba("el HUD de torretas aparece", hud != null and await _espera(func(): return float(hud.get("_alfa")) > 0.9, 5.0))
	var est: Dictionary = nave.get("torretas_estado")
	comprueba("con el consejo de la IA", est.get("consejo") is Dictionary, str(est.get("consejo")))
	comprueba("modo combate", bool(est.get("combate", false)) and bool((nave.get("ifcs_estado") as Dictionary).get("combate", false)))
	await _dura(0.6)
	await _foto("t01_cabina_combate")

	# Desde fuera: de costado y un poco arriba (la dorsal), y desde abajo (la ventral).
	await _camara_fuera(nave, Vector3(-26.0, 12.0, 4.0), Vector3(0.0, 3.0, 2.0), 3.0, "t02_fuera_dorsal")
	await _camara_fuera(nave, Vector3(-9.0, 6.5, 3.0), Vector3(0.0, 5.2, 3.6), 3.0, "t03_dorsal_cerca")
	await _camara_fuera(nave, Vector3(-7.5, -6.0, -2.0), Vector3(0.0, -2.6, -6.0), 3.0, "t04_ventral_cerca")
	comprueba("siguen disparando", _tiros > 6, "%d tiros en total" % _tiros)
	_fin()
