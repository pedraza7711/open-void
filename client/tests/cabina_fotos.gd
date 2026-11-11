extends SceneTree

# FOTOS DE LA CABINA DE LA FREELANCER, EN EL JUEGO REAL (con ventana)
#
#     SCRIPT=cabina_fotos VENTANA=1 FOTOS=<dir> node server/tests/carga_cliente_real.js
#
# Sentado a los mandos, como un jugador, y en primera persona. Para juzgar
# como se ve la cabina (materiales, luz, piezas), sin comprobar nada:
#   00_de_pie      de pie junto al asiento (la copia de la cabina por la que
#                  se camina, HangarInterior), al aparecer
#   01_frente      la vista de siempre
#   02_izquierda   la consola y la pantalla de la izquierda
#   03_derecha     la de la derecha
#   04_abajo       el pedestal, las palancas y el regazo
#   05_techo       el panel del techo
#   06_noche       de noche (sin sol y casi sin cielo): las luces de la cabina
#   07_noche_abajo de noche, mirando al pedestal
#   08_apagadas    de noche con LUCES CABINA apagadas: solo las pantallas
#   09_combate     con las armas armadas (luz roja de combate)
#   10_racimo      de cerca, el racimo de relojes y la tira de avisos
#   11_consola_techo  la consola colgada del lomo (disyuntores e interruptores)
# VISTAS=01,04 saca solo esas.

const MANDOS := preload("res://tests/_a_los_mandos.gd")

var _red: Node
var _main: Node
var _nave: Node3D
var _cam: Camera3D


func _initialize() -> void:
	get_root().size = Vector2i(1600, 900)
	create_timer(200.0).timeout.connect(func():
		print("  MAL  el banco no termino en 200 s")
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


func _mira(guinada: float, cabeceo: float, seg: float) -> void:
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < seg * 1000.0:
		_cam.set("_look_yaw", guinada)
		_cam.set("_look_pitch", cabeceo)
		await process_frame


func _quiere(id: String) -> bool:
	var v := OS.get_environment("VISTAS")
	return v == "" or id in v.split(",")


func _foto(nombre: String) -> void:
	var dir := OS.get_environment("FOTOS")
	if dir == "" or DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	get_root().get_texture().get_image().save_png(dir.path_join(nombre + ".png"))
	print("  foto ", nombre)


# Noche de mentira: sin sol y con el cielo y el ambiente casi a cero.
func _noche() -> void:
	for l in get_root().find_children("*", "DirectionalLight3D", true, false):
		(l as DirectionalLight3D).visible = false
	for w in get_root().find_children("*", "WorldEnvironment", true, false):
		var e: Environment = (w as WorldEnvironment).environment
		if e:
			e.background_energy_multiplier = 0.03
			e.ambient_light_energy = 0.03
			e.ambient_light_sky_contribution = 0.0


func _arranca() -> void:
	_red = get_root().get_node("NetworkManager")
	_main = (load("res://scenes/Main.tscn") as PackedScene).instantiate()
	get_root().add_child(_main)
	await _dura(0.5)
	if not _red.is_connected_to_host:
		_red.socket.connect_to_url(_red.server_url)
	await _espera(func(): return _red.is_connected_to_host, 20.0)
	_red.send_json({"type": "c_auth", "name": "PilotoCarga", "password": "BancoIFCS123"})
	var lista := await _espera(func():
		var n = _main.get("local_ship_node")
		return n != null and n.prediccion.activa, 25.0)
	_nave = _main.get("local_ship_node")
	if not lista:
		print("  MAL  la nave no aparece")
		quit(1)
		return
	_cam = _main.get("camera")
	if _quiere("00"):
		await _espera(func():
			var h = _main.get("current_hangar_node")
			return h != null and bool(h._dentro_de_nave), 10.0)
		await _dura(3.0)
		await _foto("00_de_pie")
	if not await MANDOS.sienta(self, _main):
		print("  MAL  no se sienta")
		quit(1)
		return
	if not _cam.cockpit_mode:
		_cam.pon_vista_cabina(true)
	# Que se vayan los avisos de llegada antes de las fotos.
	await _dura(4.0)
	var vistas := [["01_frente", 0.0, 0.0], ["02_izquierda", 0.95, -0.35], ["03_derecha", -0.95, -0.35],
		["04_abajo", 0.0, -0.95], ["05_techo", 0.0, 0.9], ["11_consola_techo", 0.0, 0.5]]
	for v in vistas:
		if _quiere(str(v[0]).substr(0, 2)):
			await _mira(v[1], v[2], 1.2)
			await _foto(v[0])
	if _quiere("10"):
		var fov := _cam.fov
		_cam.fov = 35.0
		await _mira(0.0, -0.12, 1.2)
		await _foto("10_racimo")
		_cam.fov = fov
	if _quiere("09"):
		_main.set("armas_armadas", true)
		await _mira(0.0, -0.1, 1.6)
		await _foto("09_combate")
		_main.set("armas_armadas", false)
	if _quiere("06") or _quiere("07") or _quiere("08"):
		_noche()
		await _mira(0.0, -0.2, 1.5)
		await _foto("06_noche")
		await _mira(0.0, -0.95, 1.2)
		await _foto("07_noche_abajo")
		_nave.call("accion_cabina", "luces_cabina")
		await _mira(0.0, -0.4, 1.5)
		await _foto("08_apagadas")
	print("")
	print("TODO CORRECTO")
	quit(0)
