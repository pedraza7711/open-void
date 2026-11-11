extends SceneTree

# LOS PELIGROS Y LAS PUERTAS CON TARJETA, EN EL JUEGO REAL (con ventana)
#
#     ESTACION=1 NIVEL=3 SEMILLA=5 NAVES_TEST_SIN_ENEMIGOS=1 \
#     MOCHILA='{"huecos":[{"id":"celula_energia","n":60},{"id":"parche_traje","n":2},{"id":"botiquin","n":4}],"equipado":{"arma":"blaster","cargador":8},"kit":true}' \
#     SCRIPT=estacion_peligros VENTANA=1 FOTOS=<dir> node server/tests/carga_cliente_real.js
#
# Recorre una estacion de nivel 3 con los cinco peligros y una foto de cada
# uno: la puerta con tarjeta (cerrada, su tarjeta en la caja, abierta), la
# sala sin presion (con el parche puesto), un arco electrico chasqueando, la
# radiacion, una torreta que dispara y se rompe a tiros y una mina que pita y
# revienta. Los enemigos, quietos (NAVES_TEST_SIN_ENEMIGOS).

const DX := [0, 1, 0, -1]
const DZ := [-1, 0, 1, 0]

var fallos := 0
var _red: Node
var _main: Node
var ses: Node
var est: Node3D
var p: CharacterBody3D
var desc: Dictionary


func comprueba(n: String, c: bool, d: String = "") -> void:
	if not c:
		fallos += 1
	print("  ", "OK  " if c else "MAL ", " ", n, "   ", d)


func _initialize() -> void:
	get_root().size = Vector2i(1600, 900)
	create_timer(240.0).timeout.connect(func():
		print("  MAL  el banco no termino en 240 s")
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


func _tecla(k: Key, pulsada: bool) -> void:
	var e := InputEventKey.new()
	e.keycode = k
	e.physical_keycode = k
	e.pressed = pulsada
	Input.parse_input_event(e)


func _toque(k: Key) -> void:
	_tecla(k, true)
	await process_frame
	await process_frame
	_tecla(k, false)
	await process_frame


# Pone al piloto en `sitio` (coordenadas de la estacion) mirando a `mira`.
func _ve(sitio: Vector3, mira: Vector3) -> void:
	p.velocity = Vector3.ZERO
	p.setup_orientation(Vector3.UP, est.to_global(Vector3(sitio.x, 0.1, sitio.z)),
		est.to_global(Vector3(mira.x, 0.1, mira.z)))
	await _dura(0.15)
	var ojo: Vector3 = est.to_local(p.camera.global_position)
	var d: Vector3 = mira - ojo
	p.pitch = atan2(d.y, Vector2(d.x, d.z).length())
	p._update_rotations()


func _peligro(tipo: String) -> Dictionary:
	for h in desc.get("peligros", []):
		if str(h["tipo"]) == tipo and est.peligros.nodo_de(str(h["id"])) != null:
			return h
	return {}


func _centro(i: int) -> Vector3:
	return est.centro_celda(desc["celdas"][i])


func _cura() -> void:
	if ses.salud < 70:
		ses._usa_botiquin()
		await _espera(func(): return ses.salud >= 90, 4.0)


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
		return n != null and n.prediccion.activa and _main.estacion_cercana() != null, 25.0)
	comprueba("la nave aparece junto a la estacion", lista)
	if not lista:
		_fin()
		return
	await _dura(1.0)
	await _toque(KEY_H)
	var dentro := await _espera(func(): return _main.estacion_sesion != null, 6.0)
	comprueba("entra en la estacion", dentro)
	if not dentro:
		_fin()
		return
	ses = _main.estacion_sesion
	est = ses.estacion
	p = ses.piloto
	desc = est.desc
	await _dura(1.0)
	comprueba("se montan todos los peligros", est.peligros != null and est.peligros.cuantos() == desc["peligros"].size(),
		"%d de %d" % [est.peligros.cuantos() if est.peligros else 0, desc["peligros"].size()])
	await _toque(KEY_R)
	# El piloto termina de asentarse en la esclusa antes de moverlo.
	await _dura(2.0)
	await _puerta()
	await _vacio()
	await _arco()
	await _radiacion()
	await _cura()
	await _torreta()
	await _cura()
	await _mina()
	_fin()


# --- Puerta con tarjeta ---
func _puerta() -> void:
	var cerr: Dictionary = desc["cerraduras"][0]
	var lado := int(cerr["lado"])
	var puerta := Vector3(float(cerr["px"]), 0.0, float(cerr["pz"]))
	var delante := puerta - Vector3(DX[lado], 0, DZ[lado]) * 1.8
	comprueba("la puerta con tarjeta esta montada y cerrada", est.es_cerradura(str(cerr["id"])))
	await _ve(delante, puerta + Vector3(0, 1.3, 0))
	await _dura(0.6)
	comprueba("delante de la puerta: pide la tarjeta", ses._pie.text.contains("tarjeta"),
		"%s  (en %s, puerta %s, mirada '%s')" % [ses._pie.text, est.to_local(p.global_position), puerta, ses._cerradura_mirada])
	await _foto("pel_01_puerta_cerrada")
	# Su tarjeta, en su caja.
	var cj: Dictionary = {}
	for c in desc["cajas"]:
		for x in c.get("extra", []):
			if str(x["id"]) == str(cerr["llave"]):
				cj = c
	var caja := Vector3(float(cj["px"]), 0.0, float(cj["pz"]))
	var cc := _centro(int(cj["celda"]))
	var hacia := Vector3(signf(cc.x - caja.x), 0.0, signf(cc.z - caja.z)) * 1.3
	await _ve(caja + hacia, caja + Vector3(0, 0.3, 0))
	await _dura(0.4)
	ses._interactua()
	var tiene := await _espera(func(): return ses.tengo_tarjeta(int(str(cerr["llave"]).right(1))), 4.0)
	comprueba("la tarjeta sale de su caja", tiene, ses._aviso.text)
	await _ve(delante, puerta + Vector3(0, 1.3, 0))
	await _dura(0.5)
	comprueba("  y ahora la puerta se puede abrir", ses._pie.text.contains("[E]"), ses._pie.text)
	ses._interactua()
	var abierta := await _espera(func(): return not est.es_cerradura(str(cerr["id"])), 4.0)
	comprueba("se abre con ella", abierta)
	await _dura(1.5)
	await _foto("pel_02_puerta_abierta")


# --- Sala sin presion ---
func _vacio() -> void:
	var h := _peligro("vacio")
	if h.is_empty():
		comprueba("hay una sala sin presion", false)
		return
	var c: Dictionary = desc["celdas"][int(h["celda"])]
	var s := int((c["puertas"] as Array).find(1))
	var centro := _centro(int(h["celda"]))
	var sitio := centro + Vector3(DX[s], 0, DZ[s]) * 2.6
	await _ve(sitio, centro + Vector3(0, 1.8, 0) - Vector3(DX[s], 0, DZ[s]) * 3.0)
	var en := await _espera(func(): return ses.zona == "vacio" and ses.sello > 0, 4.0)
	comprueba("sin presion: el HUD lo dice y el parche se pone", en, ses._zona_txt.text)
	await _dura(0.6)
	await _foto("pel_03_sin_presion")


# --- Arco electrico ---
func _arco() -> void:
	var h := _peligro("arco")
	if h.is_empty():
		comprueba("hay un arco", false)
		return
	var arco := Vector3(float(h["px"]), 0.0, float(h["pz"]))
	var paso := Vector3(0, 0, 3.2) if int(h["eje"]) == 0 else Vector3(3.2, 0, 0)
	await _ve(arco + paso, arco + Vector3(0, 1.3, 0))
	var chasquea := await _espera(func(): return est.peligros._arcos_activos.has(str(h["id"])), 5.0)
	comprueba("el arco chasquea a ratos", chasquea)
	await _dura(0.1)
	await _foto("pel_04_arco")
	# Cruzarlo en mal momento: da.
	var antes: int = ses.salud
	await _ve(arco, arco + paso * -1.0)
	var da := await _espera(func(): return ses.salud < antes, 5.0)
	comprueba("  cruzarlo encendido quita vida", da, "salud %d" % ses.salud)
	await _ve(arco - paso, arco - paso * 2.0)


# --- Radiacion ---
func _radiacion() -> void:
	var h := _peligro("radiacion")
	if h.is_empty():
		comprueba("hay radiacion", false)
		return
	var centro := Vector3(float(h["px"]), 0.0, float(h["pz"]))
	var c: Dictionary = desc["celdas"][int(h["celda"])]
	var s := int((c["puertas"] as Array).find(1))
	await _ve(centro + Vector3(DX[s], 0, DZ[s]) * 2.4, centro + Vector3(0, 1.0, 0))
	var en := await _espera(func(): return ses.zona == "radiacion", 3.0)
	comprueba("radiacion: el HUD y el Geiger", en, ses._zona_txt.text)
	await _dura(1.0)
	await _foto("pel_05_radiacion")
	await _ve(centro + Vector3(DX[s], 0, DZ[s]) * 3.6, centro + Vector3(DX[s], 0, DZ[s]) * 6.0)


# --- Torreta ---
func _torreta() -> void:
	var h := _peligro("torreta")
	if h.is_empty():
		comprueba("hay una torreta", false)
		return
	var tor := Vector3(float(h["px"]), float(h["py"]), float(h["pz"]))
	var c: Dictionary = desc["celdas"][int(h["celda"])]
	var centro := _centro(int(h["celda"]))
	var sitio := Vector3.INF
	var espacio := est.get_world_3d().direct_space_state
	for s in 4:
		if int(c["puertas"][s]) == 0:
			continue
		var q := centro + Vector3(DX[s], 0, DZ[s]) * 2.2
		var rq := PhysicsRayQueryParameters3D.create(est.to_global(tor - Vector3(0, 0.25, 0)), est.to_global(q + Vector3(0, 1.5, 0)), 32)
		if espacio.intersect_ray(rq).is_empty():
			sitio = q
			break
	comprueba("hay sitio desde donde se ve la torreta", sitio != Vector3.INF)
	if sitio == Vector3.INF:
		return
	var antes: int = ses.salud
	var tiros := [0]
	var cuenta := func(d: Dictionary):
		if str(d.get("por", "")).begins_with("t:"):
			tiros[0] += 1
	_red.mano_disparo.connect(cuenta)
	await _ve(sitio, tor)
	var dispara := await _espera(func(): return tiros[0] >= 2, 8.0)
	comprueba("la torreta dispara al que ve", dispara, "%d tiros, salud %d -> %d" % [tiros[0], antes, ses.salud])
	_red.mano_disparo.disconnect(cuenta)
	await _foto("pel_06_torreta")
	var rota := false
	for k in 12:
		if not est.peligros.nodo_de(str(h["id"])) or est.peligros._p.get(str(h["id"])) == null:
			rota = true
			break
		await _ve(sitio, tor)
		if ses.arma.cargador == 0:
			await _toque(KEY_R)
			await _dura(2.0)
		ses.arma.dispara()
		await _dura(0.7)
	rota = rota or est.peligros._p.get(str(h["id"])) == null
	comprueba("  y se rompe a tiros", rota)
	await _dura(0.8)
	await _foto("pel_07_torreta_rota")


# --- Mina ---
func _mina() -> void:
	var h := _peligro("mina")
	if h.is_empty():
		comprueba("hay una mina", false)
		return
	var mina := Vector3(float(h["px"]), 0.0, float(h["pz"]))
	var centro := _centro(int(h["celda"]))
	var hacia := (mina - centro)
	hacia = hacia.normalized() if hacia.length() > 0.1 else Vector3(0, 0, 1)
	await _ve(mina + hacia * 2.8, mina)
	await _dura(0.8)
	await _foto("pel_08_mina")
	var antes: int = ses.salud
	await _ve(mina + hacia * 0.9, mina + hacia * 3.0)
	var pita := await _espera(func(): return est.peligros._minas_armadas.has(str(h["id"])), 2.0)
	comprueba("la mina pita al pisarla", pita)
	# Atras, que revienta.
	await _ve(mina + hacia * 2.2, mina)
	var revienta := await _espera(func(): return est.peligros._p.get(str(h["id"])) == null, 3.0)
	comprueba("  y revienta", revienta)
	await _dura(0.08)
	await _foto("pel_09_mina_revienta")
	await _dura(0.5)
	comprueba("  y hace daño", ses.salud < antes, "salud %d" % ses.salud)
