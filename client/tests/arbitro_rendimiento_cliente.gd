extends SceneTree

# EL ARBITRO DEL RENDIMIENTO DEL CLIENTE (la CPU, no los graficos)
#
#     node server/tests/arbitro_rendimiento_cliente.js            (30 pilotos)
#     node server/tests/arbitro_rendimiento_cliente.js --rapido   (12, menos fotogramas)
#
# Main.tscn de verdad, SIN VENTANA: no se dibuja nada, asi que lo que se mide
# es lo que cuesta la CPU del juego (scripts, red, fisica), no la tarjeta. Lo
# lanza su .js, que levanta un servidor propio y le echa encima pilotos-bot
# volando alrededor del jugador cuando este se lo pide. Busca lo que un
# jugador notaria en un sitio lleno de gente:
#
#   RED        lo que cuesta cada fotograma atender la red (NetworkManager:
#              leer el estado del sistema y mover todas las naves con el)
#              con muchas naves alrededor. Se mide llamando a mano a su
#              _process, que es lo que hace el motor.
#   SCRIPTS    lo que cuesta todo el _process del juego por fotograma, y
#              cuantos fotogramas de mas de 33 ms (tirones) hay.
#
# Cada medida tiene un LIMITE (pasarlo es MAL: algo se ha estropeado) y una
# META (lo que se quiere; sin llegar sale META, el aviso de lo pendiente).
#   FUGAS      cuando los pilotos se van, sus naves desaparecen de la escena:
#              los nodos vuelven a donde estaban.
#
# El .js lo corre dos veces: con el estado por diferencias (lo de serie,
# DELTA=1) y con la foto completa de los clientes viejos (DELTA=0), y compara.
# Escribe [ARBITRO] lineas que el .js lee; sale con 1 si hay algun MAL.
# DESGLOSE_NAVE=1: ademas, los pasos de ShipController._process de una nave
# ajena cronometrados uno a uno (y lo que cuesta moverla).

var _red: Node
var _main: Node
var fallos := 0
var _marcas := {}
var rapido := OS.get_environment("RAPIDO") != ""
var delta := OS.get_environment("DELTA") != "0"
var n_bots := int(OS.get_environment("BOTS")) if OS.get_environment("BOTS") != "" else 30


class Marca extends Node:
	var clave := ""
	var dic: Dictionary
	func _process(_d: float) -> void:
		dic[clave] = Time.get_ticks_usec()


func comprueba(nombre: String, ok: bool, detalle: String = "") -> void:
	if not ok:
		fallos += 1
	print("  %s  [cliente%s] %s%s" % ["OK " if ok else "MAL", "" if delta else " viejo", nombre, ("   " + detalle) if detalle != "" else ""])


# Un LIMITE (pasarlo es MAL: algo se ha estropeado) y una META (lo que se
# quiere; no llegar es META, un aviso de lo pendiente, sin fallar).
func comprueba_meta(nombre: String, v: float, limite: float, meta: float, detalle: String) -> void:
	if v > limite:
		comprueba(nombre, false, "%s (limite %s)" % [detalle, str(limite)])
	elif v > meta:
		print("  META [cliente%s] %s   %s (meta %s, limite %s)" % ["" if delta else " viejo", nombre, detalle, str(meta), str(limite)])
	else:
		comprueba(nombre, true, "%s (meta %s)" % [detalle, str(meta)])


func _initialize() -> void:
	create_timer(240.0).timeout.connect(func():
		print("  MAL  el arbitro del cliente no termino en 240 s")
		quit(1))
	_corre.call_deferred()


func _espera(cond: Callable, seg: float) -> bool:
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < seg * 1000.0:
		if cond.call():
			return true
		await process_frame
	return cond.call()


func _pct(arr: Array, p: float) -> float:
	if arr.is_empty():
		return 0.0
	var a := arr.duplicate()
	a.sort()
	return float(a[clampi(int(p * (a.size() - 1)), 0, a.size() - 1)])


func _media(arr: Array) -> float:
	var s := 0.0
	for x in arr:
		s += float(x)
	return s / maxf(1.0, float(arr.size()))


# Mide n fotogramas: lo que cuesta la red (NetworkManager._process llamado a
# mano), todo el _process y el fotograma entero.
func _mide(n: int) -> Dictionary:
	var red := []
	var proc := []
	var foto := []
	var fis := []
	var t0 := Time.get_ticks_usec()
	for i in range(n):
		await process_frame
		var t1 := Time.get_ticks_usec()
		foto.append((t1 - t0) / 1000.0)
		# La red: lo mismo que haria el motor con NetworkManager, cronometrado.
		var r0 := Time.get_ticks_usec()
		_red._process(get_root().get_process_delta_time())
		red.append((Time.get_ticks_usec() - r0) / 1000.0)
		fis.append(Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0)
		if _marcas.has("p1") and _marcas.has("p0"):
			proc.append((int(_marcas["p1"]) - int(_marcas["p0"])) / 1000.0)
		t0 = Time.get_ticks_usec()
	var tirones := 0
	for f in foto:
		if f > 33.0:
			tirones += 1
	return {"red_media": _media(red), "red_p95": _pct(red, 0.95), "red_max": _pct(red, 1.0),
		"proc_p50": _pct(proc, 0.5), "proc_p95": _pct(proc, 0.95), "fis_p95": _pct(fis, 0.95), "foto_p95": _pct(foto, 0.95), "tirones": tirones,
		"naves": _main.active_ships.size(), "nodos": int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT))}


func _linea(nombre: String, r: Dictionary) -> void:
	print("   · %s: red media %.2f ms, p95 %.2f, peor %.2f | _process p50 %.2f p95 %.2f | fisica p95 %.2f | fotograma p95 %.1f, %d de >33 ms | %d naves, %d nodos" % [
		nombre, r.red_media, r.red_p95, r.red_max, r.proc_p50, r.proc_p95, r.fis_p95, r.foto_p95, r.tirones, r.naves, r.nodos])


# DONDE se va el tiempo de una nave ajena: a cada nodo suyo con _process se
# le quita y lo llama este banco, cronometrado, unos fotogramas. Por script.
func _desglose() -> void:
	var ajena: Node = null
	var ajena_id := ""
	for id in _main.active_ships:
		var s = _main.active_ships[id]
		if is_instance_valid(s) and s != _main.local_ship_node and str(id).begins_with("player_"):
			ajena = s
			ajena_id = str(id)
			break
	if ajena == null:
		return
	var nodos := []
	var fisica := 0
	var pila := [ajena]
	while not pila.is_empty():
		var nd: Node = pila.pop_back()
		pila.append_array(nd.get_children())
		if nd.is_physics_processing():
			fisica += 1
		if nd.is_processing() and nd.has_method("_process"):
			nodos.append(nd)
	var ms := {}
	for nd in nodos:
		nd.set_process(false)
	for f in range(120):
		await process_frame
		_red._process(get_root().get_process_delta_time())
		var dt := get_root().get_process_delta_time()
		for nd in nodos:
			if not is_instance_valid(nd):
				continue
			var t0 := Time.get_ticks_usec()
			nd._process(dt)
			var sc = nd.get_script()
			var k: String = (sc.resource_path.get_file() if sc else nd.get_class())
			ms[k] = float(ms.get(k, 0.0)) + (Time.get_ticks_usec() - t0) / 1000.0
	for nd in nodos:
		if is_instance_valid(nd):
			nd.set_process(true)
	var total := 0.0
	for k in ms:
		total += ms[k] / 120.0
	print("   · una nave ajena: %d nodos con _process (%.3f ms por fotograma en total), %d con _physics_process" % [nodos.size(), total, fisica])
	# Lo que tiene de fisica (se mueve con ella cada fotograma).
	var cuerpos := {}
	var formas := 0
	var formas_activas := 0
	for nd in ajena.find_children("*", "CollisionObject3D", true, false):
		var k: String = nd.get_class() + (" (capa 0)" if (nd as CollisionObject3D).collision_layer == 0 else "")
		if nd is Area3D and (nd as Area3D).monitoring:
			k += " vigilando"
		cuerpos[k] = int(cuerpos.get(k, 0)) + 1
	for cs in ajena.find_children("*", "CollisionShape3D", true, false):
		formas += 1
		if not (cs as CollisionShape3D).disabled:
			formas_activas += 1
	print("        fisica: %s; %d formas (%d activas)" % [JSON.stringify(cuerpos), formas, formas_activas])
	if OS.get_environment("DESGLOSE_NAVE") == "1":
		var casco: Array = ajena.get("_cuerpos_casco")
		for nd in ajena.find_children("*", "CollisionObject3D", true, false):
			print("        cuerpo %s (%s) %d formas%s, modo %d" % [nd.name, str(ajena.get_path_to(nd)).get_slice("/", 0) + "/.../" + String(nd.get_parent().name),
				nd.find_children("*", "CollisionShape3D", true, false).size(), " [casco]" if nd in casco else "", nd.process_mode])
	var ks := ms.keys()
	ks.sort_custom(func(a, b): return ms[a] > ms[b])
	for k in ks.slice(0, 8):
		print("        %-34s %.3f ms" % [k, ms[k] / 120.0])
	print("[ARBITRO] desglose %s" % JSON.stringify({"nodos": nodos.size(), "ms": total, "fisica": fisica}))
	# DESGLOSE_NAVE=1: los pasos de ShipController._process de esa nave, uno a uno.
	if OS.get_environment("DESGLOSE_NAVE") == "1":
		var pasos := {
			"_actualiza_colision_casco": func(): ajena._actualiza_colision_casco(),
			"_actualiza_efectos_remotos": func(): ajena._actualiza_efectos_remotos(0.016),
			"_avionica_viva": func(): ajena._avionica_viva(),
			"estado_cabina": func(): ajena.estado_cabina(),
			"avisos_cabina": func(): ajena.avisos_cabina(0.016),
			"valores_relojes": func(): ajena.valores_relojes(),
			"_luz_de_combate": func(): ajena._luz_de_combate(0.016),
			"_actualiza_calor": func(): ajena._actualiza_calor(0.016),
			"_avanza_avatar_a_pie": func(): ajena._avanza_avatar_a_pie(0.016),
			"_avanza_speeder_remoto": func(): ajena._avanza_speeder_remoto(0.016),
			"_caida_hangar": func(): ajena._caida_hangar(),
			"_aplica_actitud": func(): ajena._aplica_actitud(0.016),
		}
		for k in pasos:
			var t0 := Time.get_ticks_usec()
			for i in range(200):
				pasos[k].call()
			print("        paso %-28s %.4f ms" % [k, (Time.get_ticks_usec() - t0) / 1000.0 / 200.0])
		# Lo que cuesta aplicarle a esa nave su entrada del estado (update_server_state).
		var suya := {}
		var coge := func(ships: Array):
			suya["todas"] = ships
			for s in ships:
				if str(s.get("id")) == ajena_id:
					suya["d"] = s
		_red.world_state_updated.connect(coge)
		await _espera(func():
			_red._process(get_root().get_process_delta_time())
			return suya.has("d"), 3.0)
		_red.world_state_updated.disconnect(coge)
		if suya.has("d"):
			var u0 := Time.get_ticks_usec()
			for i in range(50):
				ajena.update_server_state((suya["d"] as Dictionary).duplicate())
			print("        paso %-28s %.4f ms por mensaje" % ["update_server_state", (Time.get_ticks_usec() - u0) / 1000.0 / 50.0])
			# El mensaje entero otra vez (las mismas naves: no se quita ni se crea ninguna).
			var todas: Array = suya["todas"]
			var w0 := Time.get_ticks_usec()
			for i in range(10):
				_main._on_world_state_updated(todas.map(func(x): return (x as Dictionary).duplicate()))
			print("        paso %-28s %.4f ms por mensaje (%d naves)" % ["_on_world_state_updated", (Time.get_ticks_usec() - w0) / 1000.0 / 10.0, todas.size()])
			var j0 := Time.get_ticks_usec()
			var texto := JSON.stringify({"type": "s_world_state", "ships": todas})
			var j1 := Time.get_ticks_usec()
			for i in range(10):
				JSON.parse_string(texto)
			print("        paso %-28s %.4f ms (foto completa de %d KB)" % ["JSON.parse", (Time.get_ticks_usec() - j1) / 1000.0 / 10.0, texto.length() / 1024])
		var primera := 0.0
		var segunda := 0.0
		for f in range(60):
			await process_frame
			_red._process(get_root().get_process_delta_time())
			ajena.set_process(false)
			var a0 := Time.get_ticks_usec()
			ajena._process(0.016)
			var a1 := Time.get_ticks_usec()
			ajena._process(0.016)
			var a2 := Time.get_ticks_usec()
			primera += (a1 - a0) / 1000.0 / 60.0
			segunda += (a2 - a1) / 1000.0 / 60.0
		ajena.set_process(true)
		print("        paso %-28s %.4f ms (y la segunda del mismo fotograma %.4f)" % ["_process 1a del fotograma", primera, segunda])
		var CAB = ajena.get("CABINA")
		var mas := {}
		if ajena.get("_consola") != null and CAB != null:
			mas["CABINA.actualiza"] = func(): CAB.actualiza([ajena.get("_consola")], ajena.estado_cabina(), 0.016)
		if CAB != null and not ajena.get("_lentes_avisos").is_empty():
			mas["CABINA.pon_avisos"] = func(): CAB.pon_avisos(ajena.get("_lentes_avisos"), ajena.avisos_cabina(0.016), 1.0)
		if CAB != null and not ajena.get("_agujas").is_empty():
			mas["CABINA.pon_agujas"] = func(): CAB.pon_agujas(ajena.get("_agujas"), ajena.valores_relojes(), 0.016)
		if ajena.get("lluvia") != null:
			mas["actualiza_lluvia"] = func(): ajena.actualiza_lluvia()
		if ajena.get("ambiente") != null:
			mas["actualiza_ambiente"] = func(): ajena.actualiza_ambiente(0.016)
		mas["_process entero"] = func(): ajena._process(0.016)
		# Lo que le cuesta al motor mover una nave de ~1000 nodos (propagar la transformacion).
		var vaiven := [1.0]
		mas["mover (global_position)"] = func():
			vaiven[0] = -vaiven[0]
			ajena.global_position += Vector3(0.001 * vaiven[0], 0, 0)
		mas["girar (rotation y)"] = func():
			vaiven[0] = -vaiven[0]
			ajena.rotation_degrees.y += 0.001 * vaiven[0]
		var piv = ajena.get("visual_pivot")
		if piv != null:
			mas["girar el pivote"] = func():
				vaiven[0] = -vaiven[0]
				piv.rotation.x += 0.0001 * vaiven[0]
		print("        (la nave: %d nodos)" % ajena.get_child_count(true))
		for k in mas:
			var t0 := Time.get_ticks_usec()
			for i in range(200):
				mas[k].call()
			print("        paso %-28s %.4f ms" % [k, (Time.get_ticks_usec() - t0) / 1000.0 / 200.0])


func _corre() -> void:
	Engine.max_fps = 60
	_red = get_root().get_node("NetworkManager")
	_main = (load("res://scenes/Main.tscn") as PackedScene).instantiate()
	get_root().add_child(_main)
	var m0 := Marca.new()
	m0.clave = "p0"; m0.dic = _marcas; m0.process_priority = -1000000
	get_root().add_child(m0)
	var m1 := Marca.new()
	m1.clave = "p1"; m1.dic = _marcas; m1.process_priority = 1000000
	get_root().add_child(m1)
	await _espera(func(): return _red.is_connected_to_host, 20.0)
	var auth := {"type": "c_auth", "name": OS.get_environment("PILOTO"), "password": "ArbitroCli123"}
	if delta:
		auth["delta"] = 1
	_red.send_json(auth)
	var ok := await _espera(func(): return _main.get("local_ship_node") != null, 30.0)
	comprueba("el jugador entra", ok)
	if not ok:
		quit(1)
		return
	# El motor ya no atiende la red: la atiende _mide (cronometrada).
	_red.set_process(false)
	for i in range(90):
		await process_frame
		_red._process(get_root().get_process_delta_time())
	var nave: Node3D = _main.local_ship_node
	var n := 240 if rapido else 600

	var solo := await _mide(n / 2)
	_linea("solo", solo)

	# Que vengan los bots, alrededor del jugador.
	var p := nave.global_position
	print("[ARBITRO] trae_bots %s %d" % [JSON.stringify([p.x, p.y, p.z]), n_bots])
	var llegan := false
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 40000:
		await process_frame
		_red._process(get_root().get_process_delta_time())
		if _main.active_ships.size() >= solo.naves + n_bots:
			llegan = true
			break
	comprueba("llegan los %d pilotos" % n_bots, llegan, "%d naves" % _main.active_ships.size())
	for i in range(60):
		await process_frame
		_red._process(get_root().get_process_delta_time())
	var lleno := await _mide(n)
	_linea("%d pilotos maniobrando" % n_bots, lleno)
	await _desglose()
	print("[ARBITRO] resultado %s" % JSON.stringify({"delta": delta, "solo": solo, "lleno": lleno}))
	comprueba_meta("atender la red cuesta poco con la multitud", lleno.red_p95, 10.0, 4.0,
		"p95 %.2f ms por fotograma" % lleno.red_p95)
	comprueba_meta("ningun fotograma se va en la red", lleno.red_max, 16.0, 8.0, "peor %.2f ms" % lleno.red_max)
	comprueba_meta("todos los scripts juntos caben en 60 fps", lleno.proc_p95, 16.0, 8.0,
		"_process p95 %.2f ms" % lleno.proc_p95)
	comprueba_meta("sin tirones de CPU", 100.0 * lleno.tirones / n, 2.0, 0.0,
		"%d de %d fotogramas de mas de 33 ms (%.1f %%)" % [lleno.tirones, n, 100.0 * lleno.tirones / n])

	# Se van: sus naves tienen que desaparecer de la escena.
	print("[ARBITRO] quita_bots")
	t0 = Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 15000:
		await process_frame
		_red._process(get_root().get_process_delta_time())
		if _main.active_ships.size() <= solo.naves:
			break
	for i in range(120):
		await process_frame
		_red._process(get_root().get_process_delta_time())
	var despues := await _mide(60)
	_linea("se han ido", despues)
	comprueba("las naves de los que se van desaparecen", despues.naves <= solo.naves, "%d -> %d naves" % [solo.naves, despues.naves])
	comprueba("los nodos vuelven a donde estaban", despues.nodos <= solo.nodos + 40,
		"%d -> %d -> %d nodos" % [solo.nodos, lleno.nodos, despues.nodos])
	print("[ARBITRO] fin %d" % fallos)
	quit(1 if fallos else 0)
