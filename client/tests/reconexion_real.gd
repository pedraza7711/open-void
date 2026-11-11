extends SceneTree

# LA RECONEXION AUTOMATICA, CON EL JUEGO DE VERDAD
#
#     node server/tests/reconexion_cliente_real.js        (VENTANA=1 para verlo)
#
# El banco de node levanta el servidor; aqui se entra con un piloto, se juega
# un rato y se avisa con "CORTA AHORA". El banco apaga el servidor y lo vuelve
# a encender. El juego tiene que:
#   - recargar la escena (el mundo de antes ya no vale),
#   - volver a conectar solo, con sus esperas,
#   - y entrar otra vez con el mismo piloto sin que nadie pulse nada.

var fallos := 0
var _red: Node
var _main: Node
# El piloto guardado del usuario: el login automatico lo reescribe, y al
# acabar se deja como estaba.
var _piloto_cfg := PackedByteArray()
var _habia_cfg := false


func comprueba(n: String, c: bool, d: String = "") -> void:
	if not c:
		fallos += 1
	print("  ", "OK  " if c else "MAL ", " ", n, "   ", d)


func _initialize() -> void:
	Engine.max_fps = 60
	create_timer(170.0).timeout.connect(func():
		print("  MAL  el banco no termino en 170 s")
		_sal(1))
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


func _sal(codigo: int) -> void:
	if _habia_cfg:
		var f := FileAccess.open("user://piloto.cfg", FileAccess.WRITE)
		if f:
			f.store_buffer(_piloto_cfg)
	else:
		DirAccess.remove_absolute(ProjectSettings.globalize_path("user://piloto.cfg"))
	quit(codigo)


func _login() -> Node:
	var m := current_scene
	return m.get_node_or_null("CanvasLayer/HUD/LoginPanel") if m else null


func _arranca() -> void:
	_habia_cfg = FileAccess.file_exists("user://piloto.cfg")
	if _habia_cfg:
		_piloto_cfg = FileAccess.get_file_as_bytes("user://piloto.cfg")
	_red = get_root().get_node("NetworkManager")
	_main = (load("res://scenes/Main.tscn") as PackedScene).instantiate()
	get_root().add_child(_main)
	# Como en el juego: Main es LA escena, la que se recarga.
	current_scene = _main
	await _dura(0.5)
	if not _red.is_connected_to_host:
		_red.socket.connect_to_url(_red.server_url)
	comprueba("conecta", await _espera(func(): return _red.is_connected_to_host, 20.0))
	# El login automatico de despues sale de aqui, como el piloto guardado.
	_red.piloto_nombre = OS.get_environment("PILOTO")
	_red.piloto_password = OS.get_environment("CLAVE")
	_red.send_json({"type": "c_auth", "name": _red.piloto_nombre, "password": _red.piloto_password})
	comprueba("entra", await _espera(func(): return _red.autenticado, 15.0))
	await _dura(15.0)
	var id_antes: String = _red.local_player_id

	print("CORTA AHORA")
	comprueba("nota el corte", await _espera(func(): return not _red.is_connected_to_host, 20.0))
	comprueba("recarga la escena", await _espera(func():
		return is_instance_valid(current_scene) and current_scene != _main, 5.0))
	comprueba("el login vuelve, avisando del corte", await _espera(func():
		return _login() != null and "conexión" in str(_login().status_label.text), 5.0),
		str(_login().status_label.text) if _login() else "")
	comprueba("vuelve a conectar solo", await _espera(func(): return _red.is_connected_to_host, 90.0))
	comprueba("y entra con el mismo piloto", await _espera(func(): return _red.autenticado, 20.0),
		"%s -> %s" % [id_antes, _red.local_player_id])
	comprueba("el login se va", await _espera(func(): return _login() == null, 5.0))
	comprueba("con su nave en el mundo nuevo", await _espera(func():
		return current_scene.get("local_ship_node") != null, 15.0))
	await _dura(5.0)
	print("")
	print("TODO CORRECTO" if fallos == 0 else "%d FALLOS" % fallos)
	_sal(0 if fallos == 0 else 1)
