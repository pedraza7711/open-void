extends SceneTree

# LAS TRAGAPERRAS POR LA RED, CON EL JUEGO DE VERDAD
#
#     SCRIPT=tragaperras_red_real node server/tests/cantina_cliente_real.js
#
# Main.tscn contra el servidor de prueba: entra en la cantina, pide la tabla y tira varias veces como lo
# hace el panel (TragaperrasPanel: c_tragaperras_tira con la apuesta por linea y las lineas). Comprueba
# que cada linea que dice ganadora lo es de verdad en los rodillos que llegan (mismo simbolo o comodin
# desde la izquierda, por las filas de TragaperrasSimbolos.LINEAS) y que el saldo cuadra tirada a tirada.

const SIM := preload("res://scripts/TragaperrasSimbolos.gd")

var fallos := 0
var _red: Node
var _main: Node
var _info: Dictionary = {}
var _resp: Array = []


func comprueba(n: String, c: bool, d: String = "") -> void:
	if not c:
		fallos += 1
	print("  ", "OK  " if c else "MAL ", " ", n, "   ", d)


func _initialize() -> void:
	create_timer(200.0).timeout.connect(func():
		print("  MAL  el banco no termino")
		quit(1))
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
	await _espera(func(): return false, 0.5)
	if not _red.is_connected_to_host:
		_red.socket.connect_to_url(_red.server_url)
	await _espera(func(): return _red.is_connected_to_host, 20.0)
	_red.send_json({"type": "c_auth", "name": OS.get_environment("PILOTO"), "password": "BancoIFCS123"})
	comprueba("entra en el juego", await _espera(func(): return _main.get("local_ship_node") != null, 25.0))
	_red.tragaperras_info.connect(func(d): _info = d)
	_red.tragaperras_resultado.connect(func(d): _resp.append(d))
	_red.tragaperras_respuesta.connect(func(d): _resp.append(d))
	_red.send_json({"type": "c_cantina_entra"})
	await _espera(func(): return false, 0.5)
	_red.send_json({"type": "c_tragaperras_info", "maquina": 2})
	comprueba("llega la tabla de premios", await _espera(func(): return not _info.is_empty(), 8.0)
		and (_info.get("tabla", {}) as Dictionary).has("estrella") and int(_info.get("bote", 0)) > 0,
		"bote %s, RTP %s" % [str(_info.get("bote", "?")), str(_info.get("rtp", "?"))])
	var saldo := int(_info.get("credits", 0))
	var cuadra := 0
	var lineas_bien := 0
	var lineas_total := 0
	var tiradas := 12
	for k in tiradas:
		await _espera(func(): return false, 0.8)
		var n := _resp.size()
		_red.send_json({"type": "c_tragaperras_tira", "maquina": 2, "apuesta": 2, "lineas": 20})
		await _espera(func(): return _resp.size() > n, 5.0)
		var r: Dictionary = _resp[_resp.size() - 1] if _resp.size() > n else {}
		if not r.has("rodillos"):
			print("    tirada %d: %s" % [k, str(r)])
			continue
		var rod: Array = r["rodillos"]
		for g in r.get("ganadoras", []):
			lineas_total += 1
			var filas: Array = SIM.LINEAS[int(g["linea"]) - 1]
			var ok := true
			for i in int(g["n"]):
				var s := str(rod[i][int(filas[i])])
				if s != str(g["simbolo"]) and s != "agujero":
					ok = false
			if ok:
				lineas_bien += 1
		if int(r.get("credits", -1)) == saldo - int(r.get("apostado", 0)) + int(r.get("premio", 0)):
			cuadra += 1
		saldo = int(r.get("credits", saldo))
	comprueba("cada tirada: el saldo cuadra", cuadra == tiradas, "%d/%d, saldo %d" % [cuadra, tiradas, saldo])
	comprueba("las lineas ganadoras lo son en los rodillos que llegan", lineas_bien == lineas_total, "%d/%d" % [lineas_bien, lineas_total])
	print("\n" + ("--- todo bien" if fallos == 0 else "--- %d fallo(s)" % fallos))
	quit(1 if fallos else 0)
