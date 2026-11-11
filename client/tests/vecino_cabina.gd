extends SceneTree

# EL VECINO EN SU CABINA, EN EL JUEGO REAL (con ventana)
#
#     VECINO=1 SCRIPT=vecino_cabina VENTANA=1 FOTOS=<dir> node server/tests/carga_cliente_real.js
#
# Con VECINO=1 otra Freelancer flota a 45 m (server/tests/_companero_cabina.js)
# y su piloto mira, mueve palancas, sube el asiento y pulsa botones. Comprueba
# que se ve sentado y que lo que hace llega (campo `cabina`), y la fotografia
# por el cristal. Para jugarlo a mano: SCRIPT=estacion_jugar.

const MANDOS := preload("res://tests/_a_los_mandos.gd")

var fallos := 0
var _red: Node
var _main: Node


func comprueba(n: String, c: bool, d: String = "") -> void:
	if not c:
		fallos += 1
	print("  ", "OK  " if c else "MAL ", " ", n, "   ", d)


func _initialize() -> void:
	get_root().size = Vector2i(1600, 900)
	create_timer(180.0).timeout.connect(func():
		print("  MAL  el banco no termino en 180 s")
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


func _vecino() -> Node3D:
	for id in _main.active_ships:
		var n = _main.active_ships[id]
		if is_instance_valid(n) and str(n.ship_name) == "Vecino":
			return n
	return null


func _arranca() -> void:
	_red = get_root().get_node("NetworkManager")
	_main = (load("res://scenes/Main.tscn") as PackedScene).instantiate()
	get_root().add_child(_main)
	await _dura(0.5)
	if not _red.is_connected_to_host:
		_red.socket.connect_to_url(_red.server_url)
	comprueba("conecta", await _espera(func(): return _red.is_connected_to_host, 20.0))
	_red.send_json({"type": "c_auth", "name": "PilotoCarga", "password": "BancoIFCS123"})
	comprueba("la nave aparece", await _espera(func():
		var n = _main.get("local_ship_node")
		return n != null and n.prediccion.activa, 25.0))
	comprueba("se sienta a los mandos", await MANDOS.sienta(self, _main))
	comprueba("el vecino esta ahi", await _espera(func(): return _vecino() != null, 15.0))
	var v: Node3D = _vecino()
	if v == null:
		return _fin()
	comprueba("  con su piloto sentado", await _espera(func():
		var p = v.get("piloto_sentado")
		return p != null and p.visible and p._esq != null, 10.0))
	var p = v.get("piloto_sentado")
	var vio_mirada := false
	var vio_mano := false
	var vio_palanca := false
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 14000:
		vio_mirada = vio_mirada or p.cabeza.length() > 0.5
		vio_mano = vio_mano or p.pulsando()
		vio_palanca = vio_palanca or p._incl_der.length() > deg_to_rad(4.0)
		await process_frame
	comprueba("  gira la cabeza", vio_mirada)
	comprueba("  pulsa botones con la mano", vio_mano)
	comprueba("  mueve las palancas", vio_palanca)
	# Por su cristal, desde delante y algo arriba de su morro.
	var cam: Camera3D = _main.get("camera")
	cam.set_process(false)
	var g: Transform3D = v.nomad_root.global_transform
	cam.global_transform = Transform3D.IDENTITY
	cam.look_at_from_position(g * Vector3(-1.5, 5.2, -19.5), g * Vector3(0.0, 3.5, -13.8), g.basis.y)
	cam.fov = 40.0
	for i in 3:
		await _espera(func(): return p.pulsando(), 6.0)
		await _dura(p.PULSA_IDA)
		await _foto("vecino_%d" % i)
		await _dura(1.0)
	_fin()


func _fin() -> void:
	print("")
	print("TODO CORRECTO" if fallos == 0 else "%d FALLOS" % fallos)
	quit(0 if fallos == 0 else 1)
