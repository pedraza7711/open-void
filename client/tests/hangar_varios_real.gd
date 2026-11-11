extends SceneTree

# VARIOS PILOTOS EN EL MISMO HANGAR (juego real)
#
#     CIUDAD=1 HANGAR_VECINOS=2 SCRIPT=hangar_varios_real VENTANA=1 FOTOS=<dir> node server/tests/carga_cliente_real.js
#
# 12/10/2026. Llegan tres pilotos a la vez sobre el pozo: los dos vecinos (server/tests/_companero_hangar.js)
# piden pista antes, asi que este espera su turno en la cola; baja solo cuando le toca, sale a pie, los vecinos
# sacan su nave y despues el la suya. Lo que se mira:
#   - nunca dos naves a la vez en la boca del pozo, ni dos naves visibles encima una de otra;
#   - en la bahia se ve UNA nave: la propia (las de los vecinos esperan en "su" bahia y no se dibujan);
#   - la plataforma dibujada va con la nave propia.

const HANGAR := preload("res://scripts/HangarCiudad.gd")

var fallos := 0
var _red: Node
var _main: Node
var _nave: Node3D
var _max_boca := 0
var _encima := 0
var _vigila := false
var _denegado: Dictionary = {}


func comprueba(n: String, c: bool, d: String = "") -> void:
	if not c:
		fallos += 1
	print("  ", "OK  " if c else "MAL ", " ", n, "   ", d)


func _initialize() -> void:
	get_root().size = Vector2i(1600, 900)
	create_timer(420.0).timeout.connect(func():
		print("  MAL  el banco no termino en 420 s")
		quit(1))
	_arranca.call_deferred()


func _espera(cond: Callable, seg: float) -> bool:
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < seg * 1000.0:
		if _vigila:
			_mide()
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
	print("  FOTO     ", nombre)


func _fin() -> void:
	print("")
	print("TODO CORRECTO" if fallos == 0 else "%d FALLOS" % fallos)
	quit(0 if fallos == 0 else 1)


# Las naves posadas en la ciudad del jugador (la suya y las de los vecinos).
func _en_ciudad() -> Array:
	var r := []
	for n in _main.active_ships.values():
		if n != null and is_instance_valid(n) and n.get("entity_type") == "ship" and n.is_landed and str(n.landed_city_id) != "":
			r.append(n)
	return r


func _mide() -> void:
	var boca := 0
	var vis := []
	for n in _en_ciudad():
		if str(n.hangar_fase) in ["espera", "baja", "sube"]:
			boca += 1
		if n.visible and not n.guardada:
			vis.append(n)
	_max_boca = maxi(_max_boca, boca)
	for i in vis.size():
		for j in range(i + 1, vis.size()):
			if (vis[i] as Node3D).global_position.distance_to((vis[j] as Node3D).global_position) < 20.0:
				_encima += 1


func _arranca() -> void:
	_red = get_root().get_node("NetworkManager")
	_main = (load("res://scenes/Main.tscn") as PackedScene).instantiate()
	get_root().add_child(_main)
	await _dura(0.5)
	if not _red.is_connected_to_host:
		_red.socket.connect_to_url(_red.server_url)
	comprueba("conecta", await _espera(func(): return _red.is_connected_to_host, 20.0))
	_red.send_json({"type": "c_auth", "name": "PilotoCarga", "password": "BancoIFCS123"})
	var lista := await _espera(func():
		var n = _main.get("local_ship_node")
		return n != null and n.prediccion.activa, 25.0)
	_nave = _main.get("local_ship_node")
	comprueba("la nave aparece sobre la ciudad", lista)
	if not lista:
		_fin()
		return
	_red.aterrizaje_denegado.connect(func(d): _denegado = d)
	_red.hangar_result.connect(func(d): print("  MEDIDA   s_hangar_result ", d))
	# Los vecinos piden pista al entrar; este, un poco despues.
	await _dura(4.0)
	_vigila = true
	_red.send_land()
	comprueba("con los vecinos antes, este espera en la cola con su puesto",
		await _espera(func(): return not _denegado.is_empty(), 5.0) and int(_denegado.get("puesto", 0)) >= 2,
		str(_denegado))
	# Una foto con un vecino bajando por el pozo y este esperando arriba.
	var vecino_baja := await _espera(func():
		for n in _en_ciudad():
			if n != _nave and str(n.hangar_fase) == "baja":
				return true
		return false, 60.0)
	await _dura(1.5)
	var cam_cola := Camera3D.new()
	_main.add_child(cam_cola)
	var hg0: Node3D = (_main.get("modo_a_pie"))._hangar(_nave)
	if hg0 != null:
		var up0: Vector3 = hg0.global_transform.basis.y.normalized()
		cam_cola.global_position = hg0.global_position + up0 * 140.0 + hg0.global_transform.basis.z.normalized() * 150.0
		cam_cola.look_at(hg0.global_position + up0 * 55.0, up0)
		var antes := get_root().get_camera_3d()
		cam_cola.current = true
		await _dura(0.5)
		await _foto("varios_1_en_cola")
		if antes != null:
			antes.current = true
	cam_cola.queue_free()
	comprueba("un vecino baja por el pozo mientras este espera", vecino_baja)

	var modo = _main.get("modo_a_pie")
	var a_pie := await _espera(func(): return modo != null and modo.a_pie(), 150.0)
	comprueba("cuando le toca baja solo (sin volver a pedir), se guarda y sale a pie", a_pie,
		"fase %s guardada %s" % [_nave.hangar_fase, _nave.guardada])
	if not a_pie:
		_fin()
		return
	comprueba("nunca dos naves a la vez en la boca del pozo", _max_boca <= 1, "max %d" % _max_boca)
	await _dura(1.0)
	await _foto("varios_2_bahia")

	# Los vecinos sacan su nave (a los 15 y 20 s de guardarla): esperan en SU bahia, aqui no se ven.
	var vecinos_fuera := await _espera(func():
		var k := 0
		for n in _en_ciudad():
			if n != _nave and str(n.hangar_fase) == "plataforma":
				k += 1
		return k >= 2, 90.0)
	comprueba("los dos vecinos sacan su nave", vecinos_fuera)
	await _dura(1.0)
	# Con la propia guardada, la plataforma ensena la ultima que ha salido: se ve UNA, la otra esta en su bahia.
	var vistas := 0
	for n in _en_ciudad():
		if n != _nave and str(n.hangar_fase) == "plataforma" and n.visible:
			vistas += 1
	comprueba("en la bahia se ve UNA nave de vecino, no las dos una encima de otra", vistas == 1, "%d" % vistas)
	await _foto("varios_3_vecinos_fuera")

	# Ahora este pide la suya: sale aunque las otras dos esten esperando a sus pilotos.
	var ultima := -10000
	var mia := await _espera(func():
		var f := str(_nave.hangar_fase)
		if not f.begins_with("pedida") and f != "carga" and f != "plataforma" and Time.get_ticks_msec() - ultima > 2000:
			ultima = Time.get_ticks_msec()
			_red.send_hangar_pedir()
		return f == "plataforma" and not _nave.guardada, 60.0)
	comprueba("con las otras dos esperando, este saca la suya", mia, "fase %s" % _nave.hangar_fase)
	await _dura(1.5)
	comprueba("la propia se ve en la plataforma", _nave.visible)
	var otras := 0
	for n in _en_ciudad():
		if n != _nave and str(n.hangar_fase) == "plataforma" and n.visible:
			otras += 1
	comprueba("y las de los vecinos no: solo la propia en la bahia", otras == 0, "%d" % otras)
	var hg: Node3D = modo._hangar(_nave)
	comprueba("la plataforma dibujada es la de la nave propia, abajo en la bahia",
		hg != null and absf(hg.caida() - (HANGAR.ELEVADOR_ARRIBA - HANGAR.ELEVADOR_ABAJO) * HANGAR.ESCALA) < 0.5,
		"caida %.1f" % (hg.caida() if hg != null else -1.0))
	comprueba("nunca dos naves visibles una encima de otra", _encima == 0, "%d" % _encima)
	# Mirando a la nave desde el piloto.
	var piloto = modo.piloto
	if piloto != null:
		var arriba: Vector3 = hg.global_transform.basis.y.normalized()
		var desde: Vector3 = _nave.global_position + hg.global_transform.basis.z.normalized() * 38.0 + arriba * 3.0
		piloto.aparece(desde, arriba, _nave.global_position - desde)
	await _dura(1.5)
	await _foto("varios_4_mi_nave")
	_fin()
