extends SceneTree

# UN CONTRATO DE PRINCIPIO A FIN, EN EL JUEGO REAL
#
#     VENTANA=1 FOTOS=<dir> node server/tests/contrato_cliente_real.js
#
# Main.tscn de verdad, con el explorador sobre el Puerto Industrial de Jita
# Prime. El bucle entero de la idea:
#   terminal -> aceptar -> recoger las cajas del muelle -> meterlas en la
#   bodega y amarrarlas (todas menos una) -> despegar -> [salto al destino:
#   el vuelo entre puestos lo cubren los bancos del IFCS] -> un acelerón con
#   una caja suelta (golpe) -> aterrizar -> desamarrar y descargar -> dejar
#   cada caja en SU bahia -> recibo y cobro.
# Se comprueba lo que ve el jugador en cada paso (panel, seguimiento, fantasma,
# avisos, recibo) y lo que dice el servidor (ubicacion de cada caja, creditos).

const MANDOS := preload("res://tests/_a_los_mandos.gd")

var fallos := 0
var _red: Node
var _main: Node
var _nave: Node3D
var _puesto_id := ""
var _golpes := 0
var _evento: Dictionary = {}
# En las dos bandas de la bodega de la Freelancer (bodegas.json: z de 0,8 a
# 3,5 a cada lado del pasillo), con sitio de sobra por delante y por
# detras para que la suelta resbale y golpee.
const POS_BODEGA := [Vector2(7.0, -2.2), Vector2(7.0, 2.2), Vector2(5.8, -2.2), Vector2(5.8, 2.2),
	Vector2(4.6, -2.2), Vector2(4.6, 2.2)]


func comprueba(n: String, c: bool, d: String = "") -> void:
	if not c:
		fallos += 1
	print("  ", "OK  " if c else "MAL ", " ", n, "   ", d)


func _initialize() -> void:
	_puesto_id = OS.get_environment("PUESTO_ID")
	Engine.max_fps = 60
	create_timer(420.0).timeout.connect(func():
		print("  MAL  el banco no termino en 420 s")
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


func _pc() -> Node:
	return _planeta().planet_puestos


# Posicion global de un punto local de un puesto (montado o no).
func _en_puesto(pid: String, local: Vector3) -> Vector3:
	var p: Dictionary = _red.find_puesto(pid)
	var pc = _pc()
	# (Por la instancia y no con preload: precargar PuestosCarga.gd desde un
	# --script lo compila antes de que exista el autoload NetworkManager.)
	return pc.to_global(pc.origen_de(p) + pc.base_de(p) * local)


func _aterriza() -> bool:
	await _toque(KEY_J)
	await _espera(func(): return bool(_nave.ifcs_estado.get("nivelar", false)), 2.0)
	if str(_nave.ifcs_estado.get("modo", "")) != "precision":
		await _toque(KEY_B)
		await _dura(0.3)
		if str(_nave.ifcs_estado.get("modo", "")) != "precision":
			await _toque(KEY_B)
	await _dura(2.5)
	_tecla(KEY_CTRL, true)
	var ok := await _espera(func(): return bool(_nave.is_landed), 60.0)
	_tecla(KEY_CTRL, false)
	return ok


# Desde dentro de la nave, a la escotilla y fuera.
func _sal_por_la_escotilla() -> bool:
	var ni: Node3D = _hangar()._nave_interior
	_piloto().setup_orientation(ni.global_transform.basis.y, ni.to_global(Vector3(0.4, 0.05, 0.0)), ni.to_global(Vector3(-2.0, 0.05, 0.0)))
	await _espera(func(): return bool(_hangar()._near_salida_interior), 3.0)
	await _dura(0.3)
	await _toque(KEY_E)
	return await _espera(func(): return not bool(_hangar()._dentro_de_nave), 5.0)


# Desde fuera, a la escotilla y dentro.
func _entra_por_la_escotilla() -> bool:
	var esc: Dictionary = _hangar()._escotilla_datos.get(_nave, {})
	var arriba: Vector3 = esc["arriba"]
	# Donde se pisa para entrar: la escotilla, o el pie de la rampa.
	var puerta: Vector3 = esc.get("puerta", esc["pos"])
	_piloto().setup_orientation(arriba, puerta - arriba * 0.1, puerta + (_nave.global_position - puerta))
	await _espera(func(): return _hangar()._interior_cerca != null, 3.0)
	await _toque(KEY_E)
	return await _espera(func(): return bool(_hangar()._dentro_de_nave), 5.0)


# De pie en el interior, en (x, z), mirando a +x con la cabeza inclinada.
func _en_bodega(x: float, z: float, cabeceo_grados: float, mira_x: float = 1.0) -> void:
	var ni: Node3D = _hangar()._nave_interior
	var arriba: Vector3 = ni.global_transform.basis.y
	_piloto().setup_orientation(arriba, ni.to_global(Vector3(x, 0.1, z)), ni.to_global(Vector3(x + 3.0 * mira_x, 0.1, z)))
	_piloto().pitch = deg_to_rad(cabeceo_grados)


func _ubicacion(id: String) -> Dictionary:
	return ((_red.cajas.get(id, {}) as Dictionary).get("ubicacion", {}) as Dictionary)


func _amarra(id: String, poner: bool) -> bool:
	await _espera(func(): return _hangar()._carga._objetivo == id, 3.0)
	await _dura(0.2)
	_tecla(KEY_R, true)
	var vistos := {}
	var ok := await _espera(func():
		vistos[str(_hangar()._carga._objetivo)] = int(vistos.get(str(_hangar()._carga._objetivo), 0)) + 1
		var k := "r_desde>=0" if float(_hangar()._carga._r_desde) >= 0.0 else "r_desde<0"
		vistos[k] = int(vistos.get(k, 0)) + 1
		var kp := "R pulsada" if Input.is_physical_key_pressed(KEY_R) else "R suelta"
		vistos[kp] = int(vistos.get(kp, 0)) + 1
		var dn := "dentro" if bool(_hangar()._carga._dentro()) else "fuera"
		vistos[dn] = int(vistos.get(dn, 0)) + 1
		var em := "manos vacias" if _red.caja_en_mano().is_empty() else "con caja"
		vistos[em] = int(vistos.get(em, 0)) + 1
		return bool(_ubicacion(id).get("amarrada", false)) == poner, 4.0)
	_tecla(KEY_R, false)
	if not ok:
		print("  DEPURA amarra %s -> %s: objetivos vistos %s, r_caja %s, aviso %s" % [id, poner, vistos,
			_hangar()._carga._r_caja, _hangar()._carga._aviso])
	await _dura(0.2)
	return ok


func _arranca() -> void:
	_red = get_root().get_node("NetworkManager")
	_main = (load("res://scenes/Main.tscn") as PackedScene).instantiate()
	get_root().add_child(_main)
	await _dura(0.5)
	if not _red.is_connected_to_host:
		_red.socket.connect_to_url(_red.server_url)
	comprueba("conecta", await _espera(func(): return _red.is_connected_to_host, 20.0))
	_red.send_json({"type": "c_auth", "name": "PilotoContrato", "password": "BancoIFCS123"})
	var lista := await _espera(func():
		var n = _main.get("local_ship_node")
		return n != null and n.prediccion.activa and _planeta() != null, 25.0)
	_nave = _main.get("local_ship_node")
	comprueba("la nave aparece sobre el puerto", lista)
	if not lista:
		_fin()
		return
	_red.carga_golpe.connect(func(_d): _golpes += 1)
	_red.contrato_evento.connect(func(d): _evento = d)
	# Se arranca de pie dentro de la nave: hay que sentarse para volar.
	comprueba("se sienta a los mandos", await MANDOS.sienta(self, _main))
	comprueba("aterriza en el puerto", await _aterriza(), _nave.landed_puesto_id)

	print("--- La terminal de contratos ---")
	await _toque(KEY_H)
	await _espera(func(): return _hangar() != null and bool(_hangar()._dentro_de_nave), 10.0)
	comprueba("sale al muelle", await _sal_por_la_escotilla())
	var m: Dictionary = _red.modelo_de_puesto(_red.find_puesto(_puesto_id))
	var tp: Array = m["terminal"]["pos"]
	var mira_t: Array = m["terminal"]["mira"]
	var p_t := _en_puesto(_puesto_id, Vector3(float(tp[0]), 0.05, float(tp[2])))
	_piloto().setup_orientation(_piloto().up_direction, p_t, _en_puesto(_puesto_id, Vector3(float(mira_t[0]), 1.2, float(mira_t[2]))))
	await _espera(func(): return not _hangar()._carga._terminal.is_empty(), 5.0)
	comprueba("junto a la terminal se ofrece [E]", not _hangar()._carga._terminal.is_empty(), _hangar()._carga._label.text)
	await _toque(KEY_E)
	var panel = _main.contratos_panel
	var hay := await _espera(func(): return panel.abierto and panel._datos.get("ofertas", []).size() > 0, 6.0)
	comprueba("se abre el tablon con ofertas", hay, "%d ofertas" % panel._datos.get("ofertas", []).size())
	await _dura(0.6)
	await _foto("contrato_terminal")
	# Un contrato local que quepa en el explorador
	var elegida := -1
	var ofertas: Array = panel._datos["ofertas"]
	for k in range(ofertas.size()):
		var o: Dictionary = ofertas[k]
		if str(o["alcance"]) == "local" and int(o["nCajas"]) <= 6 and float(o["kg"]) <= 760 \
				and float(o["repTuya"]) >= float(o["repMin"]) and str(o["talla"]) != "L":
			elegida = k
			break
	var resumen := []
	for o in ofertas:
		resumen.append("%s %s %dx%s %dkg rep%s/%s%s" % [o["id"], o["alcance"], int(o["nCajas"]), o["talla"], int(o["kg"]), o["repTuya"], o["repMin"], " MENOR" if bool(o.get("menor", false)) else ""])
	comprueba("hay un contrato local para el explorador", elegida >= 0, str(resumen))
	if elegida < 0:
		_fin()
		return
	var oferta: Dictionary = ofertas[elegida]
	var filas: Array = panel._ofertas.get_children().filter(func(n): return n is PanelContainer)
	var boton: Button = (filas[elegida] as Node).find_children("*", "Button", true, false)[0]
	_red.contrato_result.connect(func(d): print("  MEDIDA   respuesta del servidor: ", d.get("accion", ""), " ok=", d.get("ok", ""), " ", d.get("motivo", "")))
	boton.emit_signal("pressed")
	var aceptado := await _espera(func(): return _red.mis_contratos.size() == 1, 5.0)
	comprueba("[Aceptar] crea el contrato", aceptado, str(oferta["id"]))
	var c: Dictionary = _red.mis_contratos[0] if aceptado else {}
	await _espera(func():
		var n := 0
		for k in _red.cajas.values():
			if str(k.get("contratoId", "")) == str(c.get("id", "")) and str(_ubicacion(str(k["id"])).get("tipo", "")) == "muelle":
				n += 1
		return n == int(c.get("nCajas", -1)), 5.0)
	var ids: Array = []
	for k in _red.cajas.values():
		if str(k.get("contratoId", "")) == str(c.get("id", "")):
			ids.append(str(k["id"]))
	ids.sort()
	comprueba("sus cajas esperan en el muelle", ids.size() == int(c.get("nCajas", 0)), "%d cajas" % ids.size())
	panel.cierra()
	await _dura(0.8)
	var pc = _pc()
	await _espera(func(): return ids.all(func(i): return pc._cajas_nodos.has(i)), 5.0)
	var primero: Node3D = pc._cajas_nodos[ids[0]]
	_piloto().setup_orientation(_piloto().up_direction, primero.get_parent().to_global(primero.position + Vector3(2.5, 0, 3.0)),
		primero.global_position)
	await _dura(0.8)
	await _foto("contrato_muelle")
	comprueba("el seguimiento dice que hay que recogerlas",
		_main.seguimiento_contratos._lineas.size() == 1 and "Recoger" in str(_main.seguimiento_contratos._lineas[0]["texto"]),
		str(_main.seguimiento_contratos._lineas))

	print("--- Cargar: muelle -> bodega, amarrando todas menos una ---")
	_red.caja_result.connect(func(d): if not bool(d.get("ok", true)): print("  MEDIDA   caja rechazada: ", d))
	var arriba_f: Vector3 = _piloto().up_direction
	for i in range(ids.size()):
		var id: String = ids[i]
		var nodo: Node3D = pc._cajas_nodos[id]
		var holder: Node3D = nodo.get_parent()
		_piloto().setup_orientation(arriba_f, holder.to_global(nodo.position + Vector3(0.0, 0.0, 1.6)), nodo.global_position)
		_piloto().pitch = deg_to_rad(-25.0)
		# Otra vez, ya asentado: tras un salto grande (de dentro de la nave al
		# muelle) la referencia del piloto se transporta el primer fotograma.
		await physics_frame
		await physics_frame
		_piloto().setup_orientation(_piloto().up_direction, holder.to_global(nodo.position + Vector3(0.0, 0.0, 1.6)), nodo.global_position)
		_piloto().pitch = deg_to_rad(-25.0)
		await _espera(func(): return _hangar()._carga._objetivo == id, 3.0)
		# La pose a pie sale cada 0,1 s: tras plantar al piloto, que el
		# servidor sepa donde esta antes de pedirle la caja.
		await _dura(0.35)
		await _toque(KEY_E)
		var cogida := await _espera(func(): return str(_ubicacion(id).get("tipo", "")) == "mano", 4.0)
		if not cogida:
			await _foto("fallo_levantar_%s" % id)
			var cam_act := get_root().get_camera_3d()
			comprueba("levanta la caja %s" % id, false, "%s | objetivo '%s' | fisica %s | camara %s | a %.1f m de la caja | pitch %.1f | dot %.2f" % [
				_hangar()._carga._label.text, _hangar()._carga._objetivo, _piloto().is_physics_processing(),
				cam_act.name if cam_act else "-", _piloto().global_position.distance_to(nodo.global_position),
				rad_to_deg(_piloto().pitch), (-cam_act.global_transform.basis.z).dot((nodo.global_position - cam_act.global_position).normalized())])
			break
		if not await _entra_por_la_escotilla():
			comprueba("entra con la caja %s" % id, false)
			break
		var dest: Vector2 = POS_BODEGA[i]
		_en_bodega(dest.x - 1.2, dest.y, -55.0)
		var verde := await _espera(func(): return bool(_hangar()._carga._propuesta.get("ok", false)), 4.0)
		await _toque(KEY_E)
		var cargada := await _espera(func(): return str(_ubicacion(id).get("tipo", "")) == "bodega", 4.0)
		if not (verde and cargada):
			comprueba("coloca la caja %s en %s" % [id, str(dest)], false, str(_hangar()._carga._propuesta) + " apuntado=" + str(_hangar()._apuntado) + " dentro=" + str(_hangar()._dentro_de_nave))
			break
		if i < ids.size() - 1:
			if not await _amarra(id, true):
				comprueba("amarra la caja %s" % id, false)
		if i < ids.size() - 1:
			if not await _sal_por_la_escotilla():
				comprueba("vuelve a salir", false)
				break
			arriba_f = _piloto().up_direction
	var en_bodega := ids.filter(func(i): return str(_ubicacion(i).get("tipo", "")) == "bodega").size()
	var amarradas := ids.filter(func(i): return bool(_ubicacion(i).get("amarrada", false))).size()
	comprueba("todas en la bodega, todas amarradas menos una", en_bodega == ids.size() and amarradas == ids.size() - 1,
		"%d a bordo, %d amarradas" % [en_bodega, amarradas])
	_en_bodega(0.9, 0.9, -12.0)
	await _dura(0.6)
	await _foto("contrato_bodega")

	print("--- Viaje ---")
	await _toque(KEY_H)
	var a_bordo := await _espera(func(): return _hangar() == null and _nave.prediccion.activa and not _nave.is_landed, 8.0)
	if not a_bordo:
		# Posada: vuelve a la cabina y hay que despegar
		await _espera(func(): return _hangar() == null, 5.0)
	_tecla(KEY_SPACE, true)
	await _espera(func(): return not _nave.is_landed and float(_nave.altitude) > 25.0, 15.0)
	_tecla(KEY_SPACE, false)
	comprueba("despega con la carga", not _nave.is_landed, "alt %d | hangar %s | posada %s | prediccion %s | a_bordo %s | motores %s listos %s | manual %s | hud %s" % [int(_nave.altitude),
		_hangar(), _nave.is_landed, _nave.prediccion.activa, a_bordo, _nave.motores_on, _nave.motores_listos(),
		_nave.get("manual_flight"), _main.hud_label.text if _main.hud_label else ""])
	var dp: Dictionary = _red.find_puesto(str(c["destino"]))
	var md: Dictionary = _red.modelo_de_puesto(dp)
	var pista: Array = md["pista"]["centro"]
	var sobre := _en_puesto(str(c["destino"]), Vector3(float(pista[0]), 60.0, float(pista[2])))
	_red.send_json({"type": "c_prueba_tp", "x": sobre.x, "y": sobre.y, "z": sobre.z})
	await _espera(func(): return _nave.global_position.distance_to(sobre) < 20.0, 6.0)
	await _dura(2.0)
	# Un acelerón a fondo con postcombustion y un frenazo: la caja suelta resbala.
	_golpes = 0
	_tecla(KEY_W, true)
	_tecla(KEY_SHIFT, true)
	await _dura(2.2)
	_tecla(KEY_SHIFT, false)
	_tecla(KEY_W, false)
	_tecla(KEY_X, true)
	await _dura(0.6)
	await _foto("contrato_golpe")
	await _dura(2.0)
	_tecla(KEY_X, false)
	# Si en ese eje la suelta estaba encajada (contra el mamparo o entre otras
	# cajas) no tiene hacia donde ir: se prueba de lado, a un costado y al otro.
	for tecla in [KEY_E, KEY_Q]:
		if _golpes > 0:
			break
		_tecla(tecla, true)
		_tecla(KEY_SHIFT, true)
		await _dura(2.0)
		_tecla(KEY_SHIFT, false)
		_tecla(tecla, false)
		await _dura(1.5)
	comprueba("la caja suelta golpea en la bodega (aviso en pantalla)", _golpes > 0,
		"%d avisos: %s" % [_golpes, _main.seguimiento_contratos._aviso])
	var suelta: String = ids[ids.size() - 1]
	comprueba("la suelta se ha movido y dañado; las amarradas no",
		int((_red.cajas[suelta] as Dictionary).get("estado", 100)) < 100
		and ids.slice(0, ids.size() - 1).all(func(i): return int((_red.cajas[i] as Dictionary).get("estado", 100)) == 100),
		"suelta al %d %%" % int((_red.cajas[suelta] as Dictionary).get("estado", 100)))
	var estado_suelta := int((_red.cajas[suelta] as Dictionary).get("estado", 100))
	# De vuelta sobre la pista y abajo
	_red.send_json({"type": "c_prueba_tp", "x": sobre.x, "y": sobre.y, "z": sobre.z})
	await _dura(2.0)
	comprueba("aterriza en el destino", await _aterriza() and _nave.landed_puesto_id == str(c["destino"]), _nave.landed_puesto_id)

	print("--- Descargar y entregar en el Almacén %d ---" % int(c["bahia"]))
	await _toque(KEY_H)
	await _espera(func(): return _hangar() != null and bool(_hangar()._dentro_de_nave), 10.0)
	var bahia: Dictionary = {}
	for b in md["bahias"]:
		if int(b["n"]) == int(c["bahia"]):
			bahia = b
	var bc: Array = bahia["centro"]
	var entregadas := 0
	# Primero la mas cercana a la escotilla (x menor): la suelta que ha salido
	# despedida puede haber acabado detras de otras, como haria un jugador.
	var orden := ids.duplicate()
	orden.sort_custom(func(a, b): return float(_ubicacion(a).get("x", 0.0)) < float(_ubicacion(b).get("x", 0.0)))
	for k in range(orden.size()):
		var i := orden.size() - 1 - k
		var id: String = orden[k]
		var u := _ubicacion(id)
		_en_bodega(float(u["x"]) - 1.3, float(u["z"]), -42.0)
		if bool(u.get("amarrada", false)):
			await _amarra(id, false)
		await _espera(func(): return _hangar()._carga._objetivo == id, 3.0)
		await _toque(KEY_E)
		if not await _espera(func(): return str(_ubicacion(id).get("tipo", "")) == "mano", 4.0):
			comprueba("descarga %s" % id, false, "%s | aviso: %s" % [_hangar()._carga._label.text, _hangar()._carga._aviso])
			break
		if not await _sal_por_la_escotilla():
			break
		var ante := _en_puesto(str(c["destino"]), Vector3(float(bc[0]), 0.05, float(bc[2]) + 1.3))
		_piloto().setup_orientation(_piloto().up_direction, ante, _en_puesto(str(c["destino"]), Vector3(float(bc[0]), 0.05, float(bc[2]) - 2.0)))
		await _dura(0.4)
		if entregadas == 0:
			await _foto("contrato_bahia")
		await _toque(KEY_E)
		if await _espera(func(): return str(_ubicacion(id).get("tipo", "entregada")) == "entregada" or not _red.cajas.has(id), 4.0):
			entregadas += 1
		else:
			comprueba("entrega %s" % id, false, _hangar()._carga._label.text)
			break
		if i > 0 and not await _entra_por_la_escotilla():
			break
	comprueba("todas entregadas en su bahia", entregadas == ids.size(), "%d/%d" % [entregadas, ids.size()])
	var liquidado := await _espera(func(): return str(_evento.get("tipo", "")) == "liquidado", 6.0)
	comprueba("llega el recibo", liquidado)
	await _dura(0.8)
	await _foto("contrato_recibo")
	if liquidado:
		var r: Dictionary = _evento["recibo"]
		var conceptos := ""
		for l in r["lineas"]:
			conceptos += str(l["concepto"]) + " | "
		comprueba("el recibo tiene el pago base, pero no el bono de carga asegurada", "Pago base" in conceptos
			and not "asegurada" in conceptos, conceptos)
		comprueba("y el descuento por la caja dañada", "dañada" in conceptos)
		# Entrega perfecta: 2 + min(3, base/3000); la caja dañada la rebaja
		# (media del estado, x6): nunca llega a lo de una perfecta.
		var peor := estado_suelta
		comprueba("cobra, y la reputacion va con el estado de la carga", int(r["total"]) > 0
			and float(r["reputacion"]) < 2.0 + minf(3.0, float(c["pagoBase"]) / 3000.0) - (0.05 if peor < 95 else -0.05),
			"%d cr, rep %s, peor caja %d %%" % [int(r["total"]), str(r["reputacion"]), peor])
	comprueba("ya no quedan contratos en curso", _red.mis_contratos.is_empty())
	_fin()
