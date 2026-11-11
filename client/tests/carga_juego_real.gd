extends SceneTree

# CARGAR CAJAS EN EL JUEGO REAL (lado cliente)
#
#     VENTANA=1 FOTOS=<dir> node server/tests/carga_cliente_real.js
#
# Main.tscn de verdad, con el explorador (tiene bodega) posado en la pista de
# un puesto y cajas sembradas en el muelle (NAVES_TEST_CAJAS):
#   - H: el piloto se baja DENTRO de la nave (tiene interior) y sale por la
#     escotilla con E;
#   - se acerca a una caja del muelle (se le planta delante: caminar entre
#     edificios no es lo que se prueba) y la levanta con E: va en brazos,
#     anda mas despacio y no corre;
#   - vuelve a la escotilla y entra CON la caja (la E junto a la puerta es
#     para cruzarla, no para soltar la caja);
#   - en la bodega, el fantasma sale verde apuntando al suelo; E la coloca y
#     el servidor la da por cargada; apuntando a ella, R mantenida la amarra;
#   - el IFCS nota el peso;
#   - trae otras dos medianas y las apila encima apuntando al COSTADO de la
#     pila (la tapa de la tercera ya queda por encima de los ojos).

const MANDOS := preload("res://tests/_a_los_mandos.gd")

var fallos := 0
var _red: Node
var _main: Node
var _nave: Node3D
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
	# Se arranca de pie dentro de la nave: hay que sentarse para volar.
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
	_red.send_json({"type": "c_caja_prueba", "puestoId": _puesto_id, "producto": "componentes", "talla": "M", "n": 3})
	_red.send_json({"type": "c_caja_prueba", "puestoId": _puesto_id, "producto": "muestras", "talla": "S", "n": 1})
	var hay := await _espera(func(): return _red.cajas.size() >= 4, 5.0)
	comprueba("llegan las cajas del muelle", hay, "%d cajas" % _red.cajas.size())
	var ids: Array = _red.cajas.keys()
	ids.sort()
	var id_caja: String = ids[0]
	var pc = _planeta().planet_puestos
	var dibujada := await _espera(func(): return pc._cajas_nodos.has(id_caja), 5.0)
	comprueba("se dibujan en los pales", dibujada)

	print("--- Bajarse: dentro de la nave, y fuera por la escotilla ---")
	await _toque(KEY_H)
	var dentro := await _espera(func(): return _hangar() != null and bool(_hangar()._dentro_de_nave), 10.0)
	comprueba("el explorador tiene interior: se entra directo", dentro)
	if not dentro:
		_fin()
		return
	await _dura(1.0)
	await _foto("carga_interior_vacio")
	var piloto := _piloto()
	var ni: Node3D = _hangar()._nave_interior
	# Hasta la escotilla (un paso atras) y E para salir
	piloto.setup_orientation(ni.global_transform.basis.y, ni.to_global(Vector3(0.4, 0.05, 0.0)), ni.to_global(Vector3(-2.0, 0.05, 0.0)))
	await _espera(func(): return bool(_hangar()._near_salida_interior), 3.0)
	await _toque(KEY_E)
	var fuera := await _espera(func(): return not bool(_hangar()._dentro_de_nave), 5.0)
	comprueba("sale por la escotilla al suelo", fuera)
	await _dura(1.0)
	piloto = _piloto()

	print("--- Levantar una caja del muelle ---")
	var nodo_caja: Node3D = pc._cajas_nodos[id_caja]
	var arriba: Vector3 = piloto.up_direction
	var holder: Node3D = nodo_caja.get_parent()
	var junto: Vector3 = holder.to_global(nodo_caja.position + Vector3(0.0, 0.0, 1.6))
	piloto.setup_orientation(arriba, junto, nodo_caja.global_position)
	piloto.pitch = deg_to_rad(-25.0)
	await _dura(0.6)
	await _foto("carga_muelle")
	var apunta := await _espera(func(): return _hangar()._carga._objetivo == id_caja, 3.0)
	comprueba("apunta a la caja", apunta, _hangar()._carga._objetivo)
	await _toque(KEY_E)
	var en_brazos := await _espera(func(): return str(_red.caja_en_mano().get("id", "")) == id_caja, 4.0)
	comprueba("la levanta: va en brazos", en_brazos)
	await _dura(0.5)
	comprueba("con peso: mas despacio y sin correr", piloto.factor_carga < 1.0 and piloto.sin_correr,
		"factor %.2f" % piloto.factor_carga)
	await _foto("carga_en_brazos")

	print("--- Entrar con ella por la escotilla ---")
	var esc: Dictionary = _hangar()._escotilla_datos.get(_nave, {})
	comprueba("hay escotilla", not esc.is_empty())
	var puerta: Vector3 = esc.get("puerta", esc["pos"])
	piloto.setup_orientation(arriba, puerta - arriba * 0.1, puerta + (_nave.global_position - puerta))
	await _espera(func(): return _hangar()._interior_cerca != null, 3.0)
	await _toque(KEY_E)
	dentro = await _espera(func(): return bool(_hangar()._dentro_de_nave), 5.0)
	comprueba("entra con la caja en brazos (no la suelta en la puerta)", dentro and not _red.caja_en_mano().is_empty())
	await _dura(1.0)

	# El servidor pierde el "a pie" (como tras reiniciarlo y volver a entrar
	# sin cerrar el juego): el cliente tiene que curarse solo al colocar.
	_red.send_json({"type": "c_board"})
	await _dura(0.4)

	print("--- Colocarla en la bodega (con el servidor sin saber que va a pie) ---")
	piloto = _piloto()
	ni = _hangar()._nave_interior
	var arriba_i: Vector3 = ni.global_transform.basis.y
	# En la Freelancer se estiba a las bandas del pasillo (bodegas.json):
	# apuntando a la de babor.
	piloto.setup_orientation(arriba_i, ni.to_global(Vector3(1.8, 0.1, -1.8)), ni.to_global(Vector3(4.0, 0.1, -1.8)))
	piloto.pitch = deg_to_rad(-38.0)
	var verde := await _espera(func(): return bool(_hangar()._carga._propuesta.get("ok", false)), 4.0)
	comprueba("el fantasma sale verde apuntando al suelo de la bodega", verde, str(_hangar()._carga._propuesta))
	await _dura(0.4)
	await _foto("carga_fantasma")
	await _toque(KEY_E)
	var cargada := await _espera(func():
		var c: Dictionary = _red.cajas.get(id_caja, {})
		return str((c.get("ubicacion", {}) as Dictionary).get("tipo", "")) == "bodega", 4.0)
	comprueba("el servidor la da por cargada en la bodega (se le vuelve a decir que va a pie)", cargada,
		_hangar()._carga._label.text)
	var bod = _hangar()._bodega
	await _espera(func(): return bod != null and bod._cajas.has(id_caja), 3.0)
	comprueba("se dibuja en la bodega, con colision", bod != null and bod._cajas.has(id_caja))
	# Y en la bodega de la nave que vuela (ShipController, "CARGA DE LA NAVE
	# PROPIA"): el interior (x, y, z) es (-z, y+1,37-3, x-17,3) en el pivote
	# visual de la nave (el que se inclina al posarse).
	var en_casco: bool = _nave._carga_nodos.has(id_caja)
	var u_c: Dictionary = _red.cajas[id_caja]["ubicacion"]
	var esperado := Vector3(-float(u_c["z"]), float(u_c["y"]) + 1.37 - 3.0, float(u_c["x"]) - 17.3)
	var donde_casco: Vector3 = _nave.visual_pivot.to_local((_nave._carga_nodos[id_caja][0] as Node3D).global_position) if en_casco else Vector3.INF
	comprueba("y en la bodega del casco que vuela", en_casco and donde_casco.distance_to(esperado) < 0.05,
		"%s (esperada %s)" % [donde_casco, esperado])

	print("--- Amarrarla ---")
	var c_datos: Dictionary = _red.cajas[id_caja]
	var u: Dictionary = c_datos["ubicacion"]
	var cx := float(u["x"])
	var cz := float(u["z"])
	piloto.setup_orientation(arriba_i, ni.to_global(Vector3(cx - 1.3, 0.1, cz)), ni.to_global(Vector3(cx, 0.1, cz)))
	piloto.pitch = deg_to_rad(-42.0)
	var mira := await _espera(func(): return _hangar()._carga._objetivo == id_caja, 3.0)
	comprueba("apunta a la caja colocada", mira, _hangar()._carga._objetivo)
	_tecla(KEY_R, true)
	var amarrada := await _espera(func():
		var c: Dictionary = _red.cajas.get(id_caja, {})
		return bool((c.get("ubicacion", {}) as Dictionary).get("amarrada", false)), 4.0)
	_tecla(KEY_R, false)
	comprueba("R mantenida la amarra", amarrada, "%s | objetivo %s" % [_hangar()._carga._aviso, _hangar()._carga._objetivo])
	await _dura(0.6)
	piloto.setup_orientation(arriba_i, ni.to_global(Vector3(1.1, 0.1, 0.0)), ni.to_global(Vector3(cx, 0.4, cz)))
	piloto.pitch = deg_to_rad(-14.0)
	await _dura(0.5)
	await _foto("carga_amarrada")
	await _dura(0.6)
	var carga_ifcs := float(_nave.ifcs_estado.get("carga", 0.0))
	comprueba("el IFCS nota el peso de la caja", carga_ifcs > 0.05, "carga %.3f" % carga_ifcs)

	print("--- Apilar apuntando al costado de la pila ---")
	var medianas: Array = []
	for k in ids:
		if k != id_caja and str(_red.cajas[k].get("talla", "")) == "M":
			medianas.append(k)
	comprueba("quedan dos medianas en el muelle", medianas.size() >= 2, str(medianas))
	var nivel := 1
	for otra in medianas.slice(0, 2):
		if not await _trae(otra, pc):
			_fin()
			return
		var y_esperada := 0.08 + 0.8 * nivel
		piloto = _piloto()
		ni = _hangar()._nave_interior
		# En el pasillo, de cara al costado de la caja de arriba de la pila.
		var desde := Vector3(cx, 0.1, 0.0)
		var blanco := Vector3(cx, y_esperada - 0.4, cz + 0.5)
		piloto.setup_orientation(arriba_i, ni.to_global(desde), ni.to_global(Vector3(blanco.x, 0.1, blanco.z)))
		await _dura(0.3)
		var al_blanco: Vector3 = ni.to_global(blanco) - piloto.camera.global_position
		piloto.pitch = asin(clampf(al_blanco.normalized().dot(arriba_i), -1.0, 1.0))
		var ok_apila := await _espera(func():
			var pr: Dictionary = _hangar()._carga._propuesta
			return bool(pr.get("ok", false)) and absf(float(pr.get("y", 0.0)) - y_esperada) < 0.01, 4.0)
		comprueba("apuntando al costado, el fantasma sale verde encima (y %.2f)" % y_esperada, ok_apila,
			str(_hangar()._carga._propuesta))
		await _dura(0.3)
		await _foto("carga_apilada_%d" % nivel)
		await _toque(KEY_E)
		var puesta := await _espera(func():
			var u2: Dictionary = (_red.cajas.get(otra, {}) as Dictionary).get("ubicacion", {})
			return str(u2.get("tipo", "")) == "bodega" and absf(float(u2.get("y", 0.0)) - y_esperada) < 0.01, 4.0)
		var u3: Dictionary = (_red.cajas.get(otra, {}) as Dictionary).get("ubicacion", {})
		comprueba("el servidor la apila a %.2f, centrada" % y_esperada, puesta
			and absf(float(u3.get("x", 0.0)) - cx) < 0.05 and absf(float(u3.get("z", 0.0)) - cz) < 0.05, str(u3))
		nivel += 1
	piloto = _piloto()
	piloto.setup_orientation(arriba_i, ni.to_global(Vector3(cx + 3.0, 0.1, 0.6)), ni.to_global(Vector3(cx, 1.2, cz)))
	piloto.pitch = deg_to_rad(8.0)
	await _dura(0.5)
	await _foto("carga_pila")

	print("--- Estibar sola con [Y], desde el pie de la rampa ---")
	var pequena := ""
	for k in ids:
		if str(_red.cajas[k].get("talla", "")) == "S":
			pequena = k
	if await _trae(pequena, pc, false):
		# (Esperando a que se vaya el aviso de la caja anterior.)
		await _espera(func(): return str(_hangar()._carga._label.text).contains("[Y]"), 4.0)
		var texto: String = _hangar()._carga._label.text
		comprueba("al pie de la rampa ofrece [Y] y dice el peso de la bodega", texto.contains("[Y]")
			and texto.contains("⚖ Bodega") and texto.contains("/ 1500 kg"), texto.replace("\n", " | "))
		_tecla(KEY_Y, true)
		await _dura(0.4)
		var a_medias: String = _hangar()._carga._label.text
		comprueba("[Y] hay que mantenerla: a medias, aun en brazos", not _red.caja_en_mano().is_empty()
			and a_medias.contains("estibando"), a_medias)
		await _dura(0.9)
		_tecla(KEY_Y, false)
		var estibada := await _espera(func():
			var u4: Dictionary = (_red.cajas.get(pequena, {}) as Dictionary).get("ubicacion", {})
			return str(u4.get("tipo", "")) == "bodega", 4.0)
		var u5: Dictionary = (_red.cajas.get(pequena, {}) as Dictionary).get("ubicacion", {})
		# Al fondo de la bodega, antes de los compartimentos (x 11,3-13,3).
		comprueba("mantenida 1 s, la manda a la bodega, al fondo", estibada and str(u5.get("zona", "")) == "bodega"
			and float(u5.get("x", 0.0)) > 10.0, str(u5))
		# Desde fuera, por la rampa: la carga se ve en la bodega del casco.
		var pie_r: Vector3 = _hangar()._escotilla_datos[_nave].get("puerta")
		var fuera_p := _piloto()
		var umbral: Vector3 = _hangar()._escotilla_datos[_nave]["pos"]
		fuera_p.setup_orientation(arriba_real(), pie_r - (umbral - pie_r).normalized() * 2.0, umbral)
		fuera_p.pitch = deg_to_rad(6.0)
		await _dura(0.8)
		await _foto("carga_desde_fuera")
	_fin()


# Sale por la rampa, levanta del muelle la caja `id` y vuelve a entrar con
# ella en brazos.
func arriba_real() -> Vector3:
	return _piloto().up_direction


func _trae(id: String, pc, entrar := true) -> bool:
	var piloto := _piloto()
	var ni: Node3D = _hangar()._nave_interior
	piloto.setup_orientation(ni.global_transform.basis.y, ni.to_global(Vector3(0.4, 0.05, 0.0)), ni.to_global(Vector3(-2.0, 0.05, 0.0)))
	await _espera(func(): return bool(_hangar()._near_salida_interior), 3.0)
	await _toque(KEY_E)
	if not await _espera(func(): return not bool(_hangar()._dentro_de_nave), 5.0):
		comprueba("sale a por la caja %s" % id, false)
		return false
	await _dura(0.8)
	piloto = _piloto()
	var nodo: Node3D = pc._cajas_nodos.get(id)
	if nodo == null:
		comprueba("la caja %s esta en el muelle" % id, false)
		return false
	var arriba: Vector3 = piloto.up_direction
	piloto.setup_orientation(arriba, nodo.get_parent().to_global(nodo.position + Vector3(0.0, 0.0, 1.6)), nodo.global_position)
	piloto.pitch = deg_to_rad(-25.0)
	await _dura(0.6)
	await _foto("carga_muelle_" + id)
	var la_ve := await _espera(func(): return _hangar()._carga._objetivo == id, 3.0)
	await _toque(KEY_E)
	if not await _espera(func(): return str(_red.caja_en_mano().get("id", "")) == id, 4.0):
		comprueba("levanta la caja %s" % id, false, "apunta a '%s' (%s), aviso '%s'" % [
			_hangar()._carga._objetivo, la_ve, _hangar()._carga._aviso])
		return false
	var puerta: Vector3 = _hangar()._escotilla_datos[_nave].get("puerta")
	piloto.setup_orientation(arriba, puerta - arriba * 0.1, puerta + (_nave.global_position - puerta))
	await _espera(func(): return _hangar()._interior_cerca != null, 3.0)
	if not entrar:
		await _dura(0.3)
		return _hangar()._interior_cerca != null
	await _toque(KEY_E)
	var dentro := await _espera(func(): return bool(_hangar()._dentro_de_nave), 5.0)
	comprueba("vuelve a entrar con la caja %s" % id, dentro and not _red.caja_en_mano().is_empty())
	await _dura(0.8)
	return dentro
