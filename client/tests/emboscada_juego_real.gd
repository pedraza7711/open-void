extends SceneTree

const MANDOS := preload("res://tests/_a_los_mandos.gd")

# UNA EMBOSCADA PIRATA A BAJA ALTURA, EN EL JUEGO REAL
#
#     NAVES_EMB_PROB=0.6 NAVES_EMB_CADA_S=3 NAVES_EMB_SEGURIDAD_MAX=1.01 COMBATE=1 COMBATE_SIS=G1_3 \
#       ATMO=300 ATMO_LEJOS=1 ATMO_SIN_PIRATAS=1 SCRIPT=emboscada_juego_real VENTANA=1 FOTOS=<dir> \
#       node server/tests/carga_cliente_real.js
#
# El piloto aparece a 300 m sobre tierra adentro de un planeta, lejos de la
# ciudad; se sienta, quita el seguro y pone la asistencia (se queda quieto).
# Con el dado trucado sale enseguida una emboscada (server/emboscadas.js): se
# comprueba que los piratas aparecen en el mundo del cliente, bajos, que la IA
# avisa por donde (subtitulo) y que las torretas les disparan. Con FOTOS: la
# cabina con el aviso, un pirata a ras de suelo y la Laborer disparandole.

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
	create_timer(170.0).timeout.connect(func():
		print("  MAL  el banco no termino en 170 s")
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


func _piratas() -> Array:
	var out := []
	for k in _main.active_ships:
		if str(k).begins_with("emb") and is_instance_valid(_main.active_ships[k]):
			out.append(_main.active_ships[k])
	return out


# Una camara suelta que sigue a `objeto` desde `desde` (en metros, ejes del
# mundo relativos al objeto) mirando a `hacia` (otro nodo).
func _camara(objeto: Node3D, hacia: Node3D, lado: float, alto: float, seg: float, nombre: String) -> void:
	var cam := Camera3D.new()
	cam.fov = 55.0
	get_root().add_child(cam)
	cam.current = true
	var t0 := Time.get_ticks_msec()
	var hecha := false
	while Time.get_ticks_msec() - t0 < seg * 1000.0:
		if not is_instance_valid(objeto) or not is_instance_valid(hacia):
			break
		var arriba: Vector3 = objeto.global_position.normalized() if objeto.global_position.length() > 1.0 else Vector3.UP
		var nave = _main.local_ship_node
		var planeta: Node3D = nave._busca_planeta() if nave != null and nave.has_method("_busca_planeta") else null
		if planeta != null:
			arriba = (objeto.global_position - planeta.global_position).normalized()
		var a := (hacia.global_position - objeto.global_position)
		var lat := a.cross(arriba).normalized()
		cam.global_position = objeto.global_position - a.normalized() * 30.0 + lat * lado + arriba * alto
		cam.look_at(hacia.global_position.lerp(objeto.global_position, 0.25), arriba)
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
	comprueba("la nave aparece", await _espera(func(): return _main.get("local_ship_node") != null, 25.0))
	await MANDOS.sienta(self, _main)
	_red.send_json({"type": "c_ifcs", "orden": "asistido", "valor": true})
	_red.send_json({"type": "c_armamento", "on": true})
	await _dura(1.0)
	# La nave propia se puede rehacer al sentarse: siempre la de ahora.
	var nave: Node3D = _main.local_ship_node
	var alt0 := float(nave.get("altitude")) if nave.get("altitude") != null else -1.0
	comprueba("vuela bajo sobre tierra", alt0 > 150.0 and alt0 < 600.0, "%.0f m" % alt0)

	comprueba("sale una emboscada", await _espera(func(): return _piratas().size() > 0, 60.0), "%d piratas" % _piratas().size())
	if _piratas().is_empty():
		_fin()
		return
	# Todo lo que diga la IA (urgente tras urgente: «modo combate» pisa el «ultimo»).
	var oidos := {}
	var dicho := await _espera(func():
		var n := get_first_node_in_group_ia()
		if n != null:
			oidos[str((n.get("ultimo") as Dictionary).get("momento", ""))] = true
		for k in oidos:
			if str(k).begins_with("emboscada_"):
				return true
		return false, 8.0)
	comprueba("la IA avisa por donde vienen", dicho, ", ".join(oidos.keys()))
	await _dura(0.8)
	await _foto("e00_cabina_aviso")
	nave = _main.local_ship_node
	var p: Node3D = _piratas()[0]
	var cerca := await _espera(func(): return is_instance_valid(p) and p.global_position.distance_to(nave.global_position) < 900.0, 40.0)
	comprueba("se acercan", cerca, "%.0f m" % (p.global_position.distance_to(nave.global_position) if is_instance_valid(p) else -1.0))
	comprueba("las torretas les disparan", await _espera(func(): return _tiros > 0, 30.0), "%d tiros" % _tiros)
	if is_instance_valid(p):
		await _camara(p, nave, 14.0, 6.0, 3.0, "e01_pirata_rasante")
	nave = _main.local_ship_node
	if is_instance_valid(p):
		await _camara(nave, p, 30.0, 14.0, 3.0, "e02_laborer_dispara")
	await _foto("e03_cabina_combate")
	comprueba("siguen disparando", _tiros > 3, "%d tiros" % _tiros)
	_fin()


func get_first_node_in_group_ia() -> Node:
	return get_first_node_in_group("ia_nave")
