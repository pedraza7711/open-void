extends SceneTree

# LA RULETA POR LA RED, CON EL JUEGO DE VERDAD
#
#     SCRIPT=ruleta_red_real node server/tests/cantina_cliente_real.js
#
# Main.tscn contra el servidor de prueba: entra en la cantina, pide la mesa y, en una ronda de apuestas,
# pone fichas exactamente como lo hace el panel (RuletaPano.apuesta_en en sitios del paño: un pleno, un
# cuadro, una docena y rojo) y una anunciada; espera el giro y comprueba que lo cobrado cuadra con las
# reglas (las mismas cuentas que server/ruleta.js).

const PANO := preload("res://scripts/RuletaPano.gd")

var fallos := 0
var _red: Node
var _main: Node
var _mesa: Dictionary = {}
var _resp: Array = []
var _res: Array = []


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


## Lo que devuelve una apuesta con el numero n (las reglas de server/ruleta.js).
static func devuelve(tipo: String, numeros: Array, cantidad: int, n: int) -> int:
	var cubre: Array = numeros
	match tipo:
		"docena": cubre = range((int(numeros[0]) - 1) * 12 + 1, int(numeros[0]) * 12 + 1)
		"rojo": cubre = PANO.ROJOS
	if cubre.has(n):
		return cantidad * (int(PANO.PAGO[tipo]) + 1)
	if n == 0 and tipo == "rojo":
		return cantidad / 2
	return 0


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
	_red.ruleta.connect(func(d): _mesa = d)
	_red.ruleta_respuesta.connect(func(d): _resp.append(d))
	_red.ruleta_resultado.connect(func(d): _res.append(d))
	_red.send_json({"type": "c_cantina_entra"})
	await _espera(func(): return false, 0.5)
	_red.send_json({"type": "c_ruleta_mesa"})
	var ok := await _espera(func(): return str(_mesa.get("fase", "")) == "apuestas" and float(_mesa.get("quedan", 0)) > 5000.0, 40.0)
	comprueba("la mesa de la cantina abre las apuestas", ok, "ronda %s" % str(_mesa.get("ronda", "?")))
	var saldo0 := int(_mesa.get("credits", 0))
	# Como el panel: sitios del paño -> apuesta.
	var sitios := [Vector2(6.5, 1.5), Vector2(6.95, 1.05), Vector2(6.0, 3.4), Vector2(6.0, 4.2)]
	var cantidades := [50, 20, 100, 200]
	var puestas: Array = []
	for i in sitios.size():
		var a := PANO.apuesta_en(sitios[i])
		puestas.append([str(a["tipo"]), a["numeros"], int(cantidades[i])])
		_red.send_json({"type": "c_ruleta_apuesta", "tipo": a["tipo"], "numeros": a["numeros"], "cantidad": cantidades[i]})
	_red.send_json({"type": "c_ruleta_apuesta", "anunciada": "huerfanos", "cantidad": 10})
	await _espera(func(): return _resp.size() >= 5, 8.0)
	comprueba("el servidor acepta lo que manda el panel", _resp.size() >= 5 and _resp.all(func(r): return bool(r.get("ok", false))),
		str(_resp.map(func(r): return r.get("motivo", "ok") if not r.get("ok", false) else "ok")))
	ok = await _espera(func(): return not _res.is_empty(), 60.0)
	var r: Dictionary = _res[0] if ok else {}
	var n := int(r.get("numero", -1))
	var esperado := 0
	for p in puestas:
		esperado += devuelve(p[0], p[1], p[2], n)
	# Huerfanos: 1, 6/9, 14/17, 17/20, 31/34 con 10 por ficha.
	for h in [[[1], 35], [[6, 9], 17], [[14, 17], 17], [[17, 20], 17], [[31, 34], 17]]:
		if (h[0] as Array).has(n):
			esperado += 10 * (int(h[1]) + 1)
	comprueba("el giro paga lo que dicen las reglas", ok and int(r.get("vuelve", -1)) == esperado,
		"sale el %d: vuelve %s, esperado %d" % [n, str(r.get("vuelve", "?")), esperado])
	comprueba("y el saldo cuadra", int(r.get("credits", -1)) == saldo0 - 370 - 50 + esperado,
		"%d -> %s" % [saldo0, str(r.get("credits", "?"))])
	print("\n" + ("--- todo bien" if fallos == 0 else "--- %d fallo(s)" % fallos))
	quit(1 if fallos else 0)
