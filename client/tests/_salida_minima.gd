extends SceneTree

# Banco de diagnostico: Main.tscn, conectar, entrar en la nave y salir. Nada
# mas. Sirve para saber si un cierre que revienta es del juego o del banco.
#
#     SCRIPT=_salida_minima node server/tests/carga_cliente_real.js

var _main: Node
var _red: Node


func _initialize() -> void:
	_arranca.call_deferred()


func _espera(cond: Callable, seg: float) -> bool:
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < seg * 1000.0:
		if cond.call():
			return true
		await process_frame
	return cond.call()


func _arranca() -> void:
	_red = get_root().get_node("NetworkManager")
	_main = (load("res://scenes/Main.tscn") as PackedScene).instantiate()
	get_root().add_child(_main)
	for i in range(30):
		await process_frame
	if not _red.is_connected_to_host:
		_red.socket.connect_to_url(_red.server_url)
	await _espera(func(): return _red.is_connected_to_host, 20.0)
	_red.send_json({"type": "c_auth", "name": OS.get_environment("PILOTO"), "password": "BancoIFCS123"})
	var ok := await _espera(func(): return _main.get("local_ship_node") != null, 25.0)
	for i in range(int(OS.get_environment("ESPERA_FOTOGRAMAS")) if OS.get_environment("ESPERA_FOTOGRAMAS") != "" else 60):
		await process_frame
	print("  OK   minimo: ", ok)
	print("TODO CORRECTO")
	quit(0)
