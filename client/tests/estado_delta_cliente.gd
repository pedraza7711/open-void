extends SceneTree

# EL CLIENTE REHACE EL ESTADO POR DIFERENCIAS IGUAL QUE LA FOTO COMPLETA
#
#     node server/tests/estado_delta_cliente.js
#
# El NetworkManager de verdad entra pidiendo diferencias (c_auth con delta: 1,
# s_world_delta) y, a la vez, un segundo socket de este banco entra con otro
# piloto pidiendo la foto completa de siempre. El lanzador pone pilotos a
# volar alrededor. En cada tick (mismo "n") lo que NetworkManager emite por
# world_state_updated tiene que ser lo que trae la foto: mismas entidades, en
# el mismo orden y con los mismos campos (cada uno se ve entero a si mismo y
# al otro sin CAMPOS_PRIVADOS). Ademas cuenta lo que cuesta rehacerlo.

const PRIVADOS := ["credits", "cargoHold", "cargoUsed", "cityPrices", "cityModules", "lotesPur", "detectorExtra",
	"cityShips", "rescatados", "enCantina", "torretas"]

var _red: Node
var _otro := WebSocketPeer.new()
var _otro_id := ""
var _de_red := {}     # n -> Array emitido por NetworkManager
var _de_otro := {}    # n -> Array de la foto completa
var _us := []         # microsegundos de cada mensaje de estado en NetworkManager
var fallos := 0


func comprueba(nombre: String, ok: bool, detalle: String = "") -> void:
	if not ok:
		fallos += 1
	print("  %s  %s%s" % ["OK " if ok else "MAL", nombre, ("   " + detalle) if detalle != "" else ""])


func _initialize() -> void:
	create_timer(90.0).timeout.connect(func():
		print("  MAL  el banco no termino en 90 s")
		quit(1))
	_corre.call_deferred()


func _espera(cond: Callable, seg: float) -> bool:
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < seg * 1000.0:
		if cond.call():
			return true
		await process_frame
	return cond.call()


func _corre() -> void:
	_red = get_root().get_node("NetworkManager")
	_red.world_state_updated.connect(func(ships: Array):
		_de_red[_red._ws_n] = ships)
	await _espera(func(): return _red.is_connected_to_host, 20.0)
	# El tiempo de cada mensaje de estado, envolviendo la entrada de NetworkManager.
	_red.send_json({"type": "c_auth", "name": "DeltaGodot", "password": "Delta12345", "delta": 1})
	_otro.inbound_buffer_size = 4 * 1024 * 1024
	_otro.connect_to_url(_red.server_url)
	var ok_otro := await _espera(func():
		_otro.poll()
		return _otro.get_ready_state() == WebSocketPeer.STATE_OPEN, 10.0)
	_otro.send_text(JSON.stringify({"type": "c_auth", "name": "FotoGodot", "password": "Delta12345"}))
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 12000:
		_otro.poll()
		while _otro.get_available_packet_count() > 0:
			var d = JSON.parse_string(_otro.get_packet().get_string_from_utf8())
			if not d is Dictionary:
				continue
			if d.get("type") == "s_init":
				_otro_id = str(d.get("playerId", ""))
			elif d.get("type") == "s_world_state":
				_de_otro[int(d.get("n", -1))] = d.get("ships", [])
		await process_frame
	comprueba("los dos entran", ok_otro and _red.local_player_id != "" and _otro_id != "")

	var comparados := 0
	var distintos := 0
	var primero := ""
	for n in _de_otro:
		if not _de_red.has(n):
			continue
		comparados += 1
		var a: Array = _de_red[n]
		var b: Array = _de_otro[n]
		var mal := ""
		if a.size() != b.size():
			mal = "n=%d: %d entidades frente a %d" % [n, a.size(), b.size()]
		for i in range(mini(a.size(), b.size())):
			if mal != "":
				break
			var ea: Dictionary = a[i].duplicate()
			var eb: Dictionary = b[i].duplicate()
			if str(ea.get("id")) != str(eb.get("id")):
				mal = "n=%d: orden distinto (%s / %s)" % [n, ea.get("id"), eb.get("id")]
				break
			var id := str(eb.get("id"))
			# Cada uno se ve entero; al otro, sin lo privado.
			if id == _red.local_player_id or id == _otro_id:
				for k in PRIVADOS:
					ea.erase(k)
					eb.erase(k)
			if _canon(ea) != _canon(eb):
				for k in eb.keys() + ea.keys():
					if JSON.stringify(ea.get(k)) != JSON.stringify(eb.get(k)):
						mal = "n=%d %s.%s: delta %s / foto %s" % [n, id, k, JSON.stringify(ea.get(k)), JSON.stringify(eb.get(k))]
						break
		if mal != "":
			distintos += 1
			if primero == "":
				primero = mal
	comprueba("se comparan muchos ticks", comparados >= 60, str(comparados))
	comprueba("NetworkManager rehace lo mismo que la foto completa", distintos == 0,
		("%d distintos; %s" % [distintos, primero]) if distintos else "")
	# Lo propio, con lo privado: esta y es un diccionario completo.
	var ultimo = _de_red.get(_red._ws_n, [])
	var mio := {}
	for s in ultimo:
		if str(s.get("id")) == _red.local_player_id:
			mio = s
	comprueba("la entrada propia trae lo privado", mio.has("credits") and mio.has("cargoHold"), str(mio.keys().size()) + " campos")
	print(("\n%d MAL" % fallos) if fallos else "\nTODO CORRECTO")
	quit(1 if fallos else 0)


func _canon(d: Dictionary) -> String:
	var ks := d.keys()
	ks.sort()
	var partes := PackedStringArray()
	for k in ks:
		var v = d[k]
		if v is Dictionary:
			v = _canon(v)
		partes.append(str(k) + "=" + JSON.stringify(v))
	return "|".join(partes)
