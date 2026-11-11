extends SceneTree

# LO QUE PASA EN RUTA, EN EL JUEGO REAL (fase 4 de pasajeros)
#
#     VENTANA=1 FOTOS=<dir> node server/tests/viajeros_ruta_real.js
#
# Main.tscn de verdad, en el aire sobre un pueblo, con un encargo embarcado por el banco (dos
# turistas y un miedoso). Con c_viajeros_prueba se abre cada cosa sin esperar a su ocasion:
#   - el pronostico de rachas: la linea del HUD y [5] anuncia;
#   - la ventanilla a babor: los cuerpos se giran, la nave se ladea (danos del IFCS, alabeo
#     medido) y [5] es "vuelvan a sus asientos": se acaba el ladeo;
#   - la urgencia: la caja de [6]/[7] en rojo, [6] acepta, la ruta va al dispensario y la
#     cuenta atras sale en el HUD y en la pagina PASAJE;
#   - el rumor: se apunta en el Cuaderno con su zona (y se borra al acabar: el cuaderno es
#     user://, el de verdad del usuario).

const MANDOS := preload("res://tests/_a_los_mandos.gd")

var fallos := 0
var _red: Node
var _main: Node
var _nave: Node3D
var _eventos: Array = []


func comprueba(n: String, c: bool, d: String = "") -> void:
	if not c:
		fallos += 1
	print("  ", "OK  " if c else "MAL ", " ", n, "   ", d)


func _initialize() -> void:
	Engine.max_fps = 60
	create_timer(280.0).timeout.connect(func():
		print("  MAL  el banco no termino en 280 s")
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
	print("  (foto %s)" % nombre)


func _fin() -> void:
	print("")
	print("TODO CORRECTO" if fallos == 0 else "%d FALLOS" % fallos)
	quit(0 if fallos == 0 else 1)


func _planeta() -> Node3D:
	var naves: Dictionary = _main.get("active_ships")
	return naves.get("planet_G0_0_1") if naves else null


func _hud() -> Node:
	return get_root().get_tree().get_first_node_in_group("viajeros_hud")


func _cabina() -> Node:
	return get_root().get_tree().get_first_node_in_group("viajeros_cabina")


func _a_bordo() -> int:
	var n := 0
	for c in _red.viajeros_activos:
		for v in c.get("viajeros", []):
			if str(v.get("estado", "")) == "a_bordo":
				n += 1
	return n


func _prueba(que: String, extra: Dictionary = {}) -> void:
	var m := {"type": "c_viajeros_prueba", "que": que}
	m.merge(extra)
	_red.send_json(m)


func _hubo(tipo: String) -> Dictionary:
	for e in _eventos:
		if str(e.get("tipo", "")) == tipo:
			return e
	return {}


## El alabeo de la nave (grados): positivo con el ala de estribor arriba (caida a babor).
func _alabeo() -> float:
	var u: Vector3 = (_nave.global_position - _planeta().global_position).normalized()
	return rad_to_deg(asin(clampf(_nave.global_basis.x.normalized().dot(u), -1.0, 1.0)))


func _ventanilla() -> String:
	for c in _red.viajeros_activos:
		if c.get("ventanilla") is Dictionary:
			return str(c["ventanilla"].get("lado", ""))
	return ""


func _arranca() -> void:
	_red = get_root().get_node("NetworkManager")
	_main = (load("res://scenes/Main.tscn") as PackedScene).instantiate()
	get_root().add_child(_main)
	await _dura(0.5)
	if not _red.is_connected_to_host:
		_red.socket.connect_to_url(_red.server_url)
	comprueba("conecta", await _espera(func(): return _red.is_connected_to_host, 20.0))
	_red.viajeros_evento.connect(func(e): _eventos.append(e))
	_red.send_json({"type": "c_auth", "name": "PilotoRuta", "password": "BancoRuta123"})
	var lista := await _espera(func():
		var n = _main.get("local_ship_node")
		return n != null and n.prediccion.activa and _planeta() != null, 25.0)
	_nave = _main.get("local_ship_node")
	comprueba("la nave aparece", lista)
	if not lista:
		_fin()
		return
	comprueba("se sienta a los mandos", await MANDOS.sienta(self, _main))
	await _dura(2.0)

	print("--- Embarque (banco) ---")
	_prueba("embarca", {"puestoId": OS.get_environment("PUESTO_ID"), "tipos": ["turista", "turista", "miedoso"]})
	comprueba("tres viajeros a bordo en vuelo", await _espera(func(): return _a_bordo() == 3, 8.0), "%d" % _a_bordo())
	var vc := _cabina()
	comprueba("sentados", await _espera(func(): return vc != null and vc.cuerpos().size() == 3, 6.0))
	await _dura(1.0)

	print("--- Pronostico de rachas ---")
	_prueba("pronostico")
	comprueba("llega el aviso", await _espera(func(): return not _hubo("pronostico").is_empty(), 5.0))
	await _dura(0.6)
	var al: Array = _hud().alerta_pasaje()
	comprueba("el HUD dice RACHAS y [5]", str(al[0]).contains("RACHAS") and str(al[0]).contains("[5]"), str(al[0]))
	await _foto("ruta_1_pronostico")
	await _toque(KEY_5)
	comprueba("[5] anuncia", await _espera(func(): return _hud()._anuncio_hasta > _hud()._t, 4.0))

	print("--- La ventanilla ---")
	_prueba("ventanilla", {"lado": "babor"})
	comprueba("se juntan en la ventanilla de babor", await _espera(func(): return _ventanilla() == "babor", 5.0))
	comprueba("los cuerpos de los turistas se giran", await _espera(func():
		return vc.cuerpos().filter(func(c): return c.ventana != Vector3.ZERO).size() >= 2, 5.0))
	comprueba("el IFCS recibe el ladeo (ala de babor)", await _espera(func(): return float(_nave.prediccion.danos.get("alaB", 1.0)) < 0.99, 5.0),
		"alaB %.3f" % float(_nave.prediccion.danos.get("alaB", 1.0)))
	# Lo que tuerce, en la telemetria del IFCS del cliente (positivo = ala de babor abajo, como en
	# ifcs.js) y el giro que queda (la asistencia corrige solo una parte): la media de wr en 3 s.
	var wr := 0.0
	var n := 0
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 3000:
		await process_frame
		wr += float(_nave.prediccion.e.get("wr", 0.0))
		n += 1
	wr /= maxf(1.0, n)
	var av := float(_nave.prediccion.t.get("avAla", 0.0))
	print("  par por la ventanilla: %.2f °/s², giro medio %.3f" % [av, wr])
	comprueba("la gente en babor tuerce la nave hacia babor (también parada en el aire)", av > 0.5, "%.2f °/s²" % av)
	comprueba("y la nave gira hacia ese lado", wr > 0.0, "%.3f" % wr)
	await _pasaje("ruta_2_ventanilla_pasaje")
	await _foto("ruta_3_ventanilla_hud")
	comprueba("el HUD ofrece «vuelvan a sus asientos»", str(_hud()._anuncio.text).contains("Vuelvan"), str(_hud()._anuncio.text))
	await _toque(KEY_5)
	comprueba("[5]: vuelven a sus asientos", await _espera(func(): return _ventanilla() == "", 5.0))
	comprueba("y se acaba el ladeo", await _espera(func(): return float(_nave.prediccion.danos.get("alaB", 1.0)) >= 0.999, 5.0))
	comprueba("los cuerpos vuelven a mirar al frente", await _espera(func():
		return vc.cuerpos().all(func(c): return c.ventana == Vector3.ZERO), 5.0))

	print("--- La urgencia ---")
	_prueba("urgencia")
	var pide := await _espera(func(): return not _hubo("desvio").is_empty(), 5.0)
	comprueba("alguien se pone mal (caja de [6]/[7])", pide and str(_hubo("desvio").get("clase", "")) == "urgencia" and _hud()._desvio.visible,
		str(_hubo("desvio").get("texto", "")))
	await _dura(0.5)
	await _foto("ruta_4_urgencia_pide")
	await _toque(KEY_6)
	comprueba("[6] acepta", await _espera(func(): return not _hubo("desvio_si").is_empty(), 5.0))
	var destino := str(_hubo("desvio").get("destino", ""))
	comprueba("la ruta va al dispensario", await _espera(func(): return str(_main.ruta_id).ends_with(destino), 4.0),
		"%s → %s" % [str(_main.ruta_id), str(_main.ruta_nombre)])
	comprueba("la cuenta atrás en el HUD", await _espera(func(): return str(_hud().alerta_pasaje()[0]).contains("URGENCIA"), 5.0),
		str(_hud().alerta_pasaje()[0]))
	await _dura(0.8)
	await _foto("ruta_5_urgencia_rumbo")
	await _pasaje("ruta_6_urgencia_pasaje")

	print("--- El rumor ---")
	var sn := get_root().get_tree().get_first_node_in_group("senales")
	var antes_c: Array = sn.cuaderno.keys()
	_prueba("rumor")
	var oido := await _espera(func(): return not _hubo("rumor").is_empty(), 5.0)
	comprueba("un viajero cuenta un rumor", oido, str(_hubo("rumor").get("texto", "")))
	var nuevos: Array = []
	if oido:
		await _dura(0.5)
		nuevos = sn.cuaderno.keys().filter(func(k): return not antes_c.has(k))
		comprueba("se apunta en el cuaderno, con su zona", nuevos.size() == 1 and str(sn.cuaderno[nuevos[0]].get("k", "")) == "rumor"
			and float(sn.cuaderno[nuevos[0]].get("radio", 0)) > 0, str(nuevos))
		await _foto("ruta_7_rumor_hud")
		var cu = _main.get("cuaderno_hitos")
		if cu:
			cu.visible = true
			await _dura(4.0)
			await _foto("ruta_8_cuaderno")
			cu.visible = false
	# El cuaderno es el de verdad del usuario: fuera lo que puso el banco
	for k in nuevos:
		sn.cuaderno.erase(k)
	sn._guarda_cuaderno()
	var tipos := {}
	for e in _eventos:
		tipos[str(e.get("tipo", ""))] = int(tipos.get(str(e.get("tipo", "")), 0)) + 1
	print("  eventos: %s" % str(tipos))
	_fin()


# La pagina PASAJE de la pantalla de carga (con la linea de lo que pasa en ruta).
func _pasaje(foto: String) -> void:
	var vp := SubViewport.new()
	vp.size = Vector2i(1024, 640)
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	get_root().add_child(vp)
	var mfd: Control = load("res://scripts/MFDLienzo.gd").new()
	mfd.size = Vector2(1024, 640)
	mfd.modo = "carga"
	vp.add_child(mfd)
	for i in 10:
		mfd.datos = _nave._datos_avionica()
		mfd.pagina = mfd.paginas().find("PASAJE")
		mfd.queue_redraw()
		await _dura(0.2)
	var dir := OS.get_environment("FOTOS")
	if dir != "" and DisplayServer.get_name() != "headless":
		vp.get_texture().get_image().save_png(dir.path_join(foto + ".png"))
		print("  (foto %s)" % foto)
	vp.queue_free()
	await _dura(0.3)
