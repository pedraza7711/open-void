extends SceneTree

# UNA CAJA GRANDE CON LA TRANSPALETA, EN EL JUEGO REAL
#
#     SCRIPT=carga_grande_juego_real node server/tests/carga_cliente_real.js
#
# Main.tscn de verdad, la Freelancer posada en la pista de un puesto y una
# caja L (220-600 kg) en el muelle:
#   - sin transpaleta no se levanta;
#   - [G] coge la transpaleta del muelle; con ella, [E] la levanta;
#   - se sube por la rampa y [E] entra con la caja y la transpaleta;
#   - dentro, el fantasma sale verde y [E] la coloca en la bodega;
#   - al volver a los mandos la transpaleta se queda (el servidor la suelta).

var fallos := 0
var _red: Node
var _main: Node
var _nave: Node3D
const MANDOS := preload("res://tests/_a_los_mandos.gd")
var _puesto_id := ""


func comprueba(n: String, c: bool, d: String = "") -> void:
	if not c:
		fallos += 1
	print("  ", "OK  " if c else "MAL ", " ", n, "   ", d)


func _initialize() -> void:
	_puesto_id = OS.get_environment("PUESTO_ID")
	Engine.max_fps = 60
	create_timer(320.0).timeout.connect(func():
		print("  MAL  el banco no termino en 320 s")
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


func _planeta() -> Node3D:
	var naves: Dictionary = _main.get("active_ships")
	return naves.get((OS.get_environment("PLANETA_ID") if OS.has_environment("PLANETA_ID") else "planet_G0_0_1")) if naves else null


func _hangar() -> Node:
	return _main.get("current_hangar_node")


func _piloto() -> CharacterBody3D:
	var h := _hangar()
	return h.fps_pilot if h != null and is_instance_valid(h.fps_pilot) else null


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
		return n != null and n.prediccion.activa and _planeta() != null, 25.0)
	_nave = _main.get("local_ship_node")
	comprueba("la nave aparece sobre el puesto", lista)
	if not lista:
		_fin()
		return
	comprueba("el servidor manda las bodegas", _red.bodegas.get("clases", {}).has("scout"))

	# Se arranca de pie dentro de la nave: sin sentarse, J/B/Ctrl los recibe
	# el piloto a pie y la nave no se posa (tests/_a_los_mandos.gd).
	comprueba("se sienta a los mandos", await MANDOS.sienta(self, _main))
	print("--- Aterrizar en la pista ---")
	await _toque(KEY_J)
	await _espera(func(): return bool(_nave.ifcs_estado.get("nivelar", false)), 2.0)
	await _toque(KEY_B)
	await _dura(0.3)
	await _toque(KEY_B)
	await _dura(2.0)
	_tecla(KEY_CTRL, true)
	await _espera(func(): return bool(_nave.is_landed), 45.0)
	_tecla(KEY_CTRL, false)
	comprueba("posada en el puesto", _nave.is_landed and _nave.landed_puesto_id == _puesto_id, _nave.landed_puesto_id)
	await _dura(1.0)

	print("--- Cajas en el muelle ---")
	_red.send_json({"type": "c_caja_prueba", "puestoId": _puesto_id, "producto": "componentes", "talla": "L", "n": 1})
	var hay := await _espera(func(): return _red.cajas.size() >= 1, 5.0)
	comprueba("llegan las cajas del muelle", hay, "%d cajas" % _red.cajas.size())
	var ids: Array = _red.cajas.keys()
	ids.sort()
	var id_caja: String = ids[0]
	var pc = _planeta().planet_puestos
	var dibujada := await _espera(func(): return pc._cajas_nodos.has(id_caja), 5.0)
	comprueba("se dibujan en los pales", dibujada)

	print("--- Bajarse y salir por la rampa ---")
	await _toque(KEY_H)
	var dentro := await _espera(func(): return _hangar() != null and bool(_hangar()._dentro_de_nave), 10.0)
	comprueba("se entra directo al interior", dentro)
	if not dentro:
		_fin()
		return
	await _dura(1.0)
	var piloto := _piloto()
	var ni: Node3D = _hangar()._nave_interior
	piloto.setup_orientation(ni.global_transform.basis.y, ni.to_global(Vector3(0.4, 0.05, 0.0)), ni.to_global(Vector3(-2.0, 0.05, 0.0)))
	await _espera(func(): return bool(_hangar()._near_salida_interior), 3.0)
	await _toque(KEY_E)
	comprueba("sale por la rampa", await _espera(func(): return not bool(_hangar()._dentro_de_nave), 5.0))
	await _dura(1.0)
	piloto = _piloto()

	print("--- La caja grande ---")
	var nodo_caja: Node3D = pc._cajas_nodos[id_caja]
	var arriba: Vector3 = piloto.up_direction
	piloto.setup_orientation(arriba, nodo_caja.get_parent().to_global(nodo_caja.position + Vector3(0.0, 0.0, 1.8)), nodo_caja.global_position)
	piloto.pitch = deg_to_rad(-25.0)
	await _dura(0.6)
	await _espera(func(): return _hangar()._carga._objetivo == id_caja, 3.0)
	await _toque(KEY_E)
	await _dura(0.8)
	comprueba("sin transpaleta no se levanta", _red.caja_en_mano().is_empty(), _hangar()._carga._label.text)
	await _toque(KEY_G)
	comprueba("[G] coge la transpaleta del muelle", await _espera(func(): return bool(_red.con_transpaleta), 3.0))
	await _dura(0.4)
	await _espera(func(): return _hangar()._carga._objetivo == id_caja, 3.0)
	await _toque(KEY_E)
	var en_brazos := await _espera(func(): return str(_red.caja_en_mano().get("id", "")) == id_caja, 4.0)
	comprueba("con ella, [E] la levanta", en_brazos)
	await _foto("grande_transpaleta")

	print("--- Por la rampa, a la bodega ---")
	var esc: Dictionary = _hangar()._escotilla_datos.get(_nave, {})
	var puerta: Vector3 = esc.get("puerta", esc["pos"])
	piloto.setup_orientation(arriba, puerta - arriba * 0.1, puerta + (_nave.global_position - puerta))
	await _espera(func(): return _hangar()._interior_cerca != null, 3.0)
	await _toque(KEY_E)
	dentro = await _espera(func(): return bool(_hangar()._dentro_de_nave), 5.0)
	comprueba("entra con la caja y la transpaleta", dentro and not _red.caja_en_mano().is_empty() and bool(_red.con_transpaleta))
	await _dura(0.8)
	piloto = _piloto()
	ni = _hangar()._nave_interior
	var arriba_i: Vector3 = ni.global_transform.basis.y
	piloto.setup_orientation(arriba_i, ni.to_global(Vector3(4.0, 0.1, -0.3)), ni.to_global(Vector3(6.0, 0.1, -1.9)))
	piloto.pitch = deg_to_rad(-30.0)
	var verde := await _espera(func(): return bool(_hangar()._carga._propuesta.get("ok", false)), 4.0)
	comprueba("el fantasma de la grande sale verde en la bodega", verde, str(_hangar()._carga._propuesta))
	await _foto("grande_fantasma")
	await _toque(KEY_E)
	var cargada := await _espera(func():
		return str(((_red.cajas.get(id_caja, {}) as Dictionary).get("ubicacion", {}) as Dictionary).get("tipo", "")) == "bodega", 4.0)
	comprueba("la coloca en la bodega", cargada)
	await _dura(0.6)
	await _foto("grande_en_bodega")

	print("--- A los mandos: la transpaleta se queda ---")
	await _toque(KEY_H)
	var a_bordo := await _espera(func(): return _hangar() == null, 6.0)
	await _dura(1.0)
	comprueba("vuelve a los mandos y la suelta", a_bordo and not bool(_red.con_transpaleta))
	_fin()
