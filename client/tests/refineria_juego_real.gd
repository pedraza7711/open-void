extends SceneTree

# LA REFINERIA DE A BORDO EN EL JUEGO REAL (lado cliente)
#
#     NAVES_REFINADO_S=6 NAVES_ENFRIADO_S=3 NAVES_RECALENTAR_S=4 NAVES_PURGA_S=3 \
#         BODEGA='{"Feldespato":12,"Piroxeno":6}' SCRIPT=refineria_juego_real \
#         VENTANA=1 FOTOS=<dir> node server/tests/carga_cliente_real.js
#
# Main.tscn de verdad, con la Freelancer en el aire sobre un puesto y la
# bodega de mineral sembrada:
#   - el boton "⚙ Refinar" del panel de la bodega esta (atajo);
#   - dentro de la nave, la PALANCA de la maquina refina: baja, las luces
#     de la bodega parpadean y el mineral (12 Feldespato + 6 Piroxeno son
#     tres cajas; quedan 2 y 1 en bruto) cae por el cristal del conducto;
#   - se ven las fases: triturado (polvo, temblor de camara), fundido
#     (chispas, aire que tiembla), y la caja sale AL ROJO: no se coge hasta
#     que se enfria;
#   - lejos de la maquina se oye amortiguada;
#   - la de la bandeja se levanta con E (aunque vaya sujeta) y se estiba con
#     [Y]; entonces sale la siguiente;
#   - con una caja hecha esperando, se recalienta (humo, pantalla, panel) y
#     el boton rojo la purga; la pantalla de carga tiene PURGAR;
#   - mirando la maquina con las manos vacias, la E refina (y dice por que no).

var fallos := 0
var _red: Node
var _main: Node
var _nave: Node3D
var _ultimo_resultado: Dictionary = {}


func comprueba(n: String, c: bool, d: String = "") -> void:
	if not c:
		fallos += 1
	print("  ", "OK  " if c else "MAL ", " ", n, "   ", d)


func _initialize() -> void:
	Engine.max_fps = 60
	create_timer(300.0).timeout.connect(func():
		print("  MAL  el banco no termino en 300 s")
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
	# Directo a la ventana: con Input.parse_input_event el evento dejaba de
	# llegar a los nodos en esta escena. (No cambia el estado de la tecla:
	# lo que se mantiene pulsado, como [Y], se pide aparte.)
	get_root().push_input(e)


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


func _hangar() -> Node:
	return _main.get("current_hangar_node")


func _piloto() -> CharacterBody3D:
	var h := _hangar()
	return h.fps_pilot if h != null and is_instance_valid(h.fps_pilot) else null


func _en_bandeja() -> Array:
	var out: Array = []
	for c in _red.cajas_en_mi_bodega():
		if str((c.get("ubicacion", {}) as Dictionary).get("zona", "")) == "salida_refineria":
			out.append(c)
	return out


func _mira(desde: Vector3, hacia: Vector3, pitch_deg: float) -> void:
	var ni: Node3D = _hangar()._nave_interior
	_piloto().setup_orientation(ni.global_transform.basis.y, ni.to_global(desde), ni.to_global(hacia))
	_piloto().pitch = deg_to_rad(pitch_deg)


# De pie en `desde`, con la mirada justo en `objetivo` (coordenadas del interior).
func _apunta(desde: Vector3, objetivo: Vector3) -> void:
	_mira(desde, objetivo, 0.0)
	await process_frame
	var ni: Node3D = _hangar()._nave_interior
	var cam: Camera3D = _piloto().camera
	var d := (ni.to_global(objetivo) - cam.global_position).normalized()
	_piloto().pitch = asin(clampf(d.dot(ni.global_transform.basis.y.normalized()), -1.0, 1.0))
	await process_frame
	await process_frame


# La camara que se ve (dentro de la nave, la copia de HangarInterior).
func _cam() -> Camera3D:
	return get_root().get_camera_3d()


func _ref() -> Node:
	return _hangar()._bodega.refineria


func _ve() -> Dictionary:
	return _ref().estado_visible()


func _carga() -> Node:
	return _hangar()._carga


func _arranca() -> void:
	_red = get_root().get_node("NetworkManager")
	_red.caja_result.connect(func(i): _ultimo_resultado = i)
	_main = (load("res://scenes/Main.tscn") as PackedScene).instantiate()
	get_root().add_child(_main)
	await _dura(0.5)
	if not _red.is_connected_to_host:
		_red.socket.connect_to_url(_red.server_url)
	comprueba("conecta", await _espera(func(): return _red.is_connected_to_host, 20.0))
	_red.send_json({"type": "c_auth", "name": "PilotoCarga", "password": "BancoIFCS123"})
	var lista := await _espera(func():
		var n = _main.get("local_ship_node")
		return n != null and n.prediccion.activa, 25.0)
	_nave = _main.get("local_ship_node")
	comprueba("la nave aparece", lista)
	if not lista:
		_fin()
		return
	comprueba("la Freelancer trae refineria (bodegas.json)", _red.carga_de_interior("scout").has("refineria"))
	await _espera(func(): return int(_main.ultimo_cargo_hold.get("Feldespato", 0)) == 12, 5.0)
	var boton: Button = _main.get("_refinar_boton")
	comprueba("hay boton Refinar en el panel (atajo) y se puede pulsar", boton != null and not boton.disabled, str(_main.ultimo_cargo_hold))

	print("--- Dentro: la palanca ---")
	# El juego arranca con el piloto de pie dentro de la nave, junto al
	# asiento (MainManager._arranca_junto_al_asiento); si no, H.
	if not await _espera(func(): return _hangar() != null and bool(_hangar()._dentro_de_nave), 6.0):
		await _toque(KEY_H)
	var dentro := await _espera(func(): return _hangar() != null and bool(_hangar()._dentro_de_nave), 10.0)
	comprueba("se entra en la nave", dentro)
	if not dentro:
		_fin()
		return
	await _dura(1.0)
	var bod = _hangar()._bodega
	comprueba("la bodega monta la refineria", bod != null and bod.refineria != null)
	_mira(Vector3(5.6, 0.1, 1.4), Vector3(2.4, 0.9, 2.3), -12.0)
	await _dura(0.8)
	await _foto("refineria_maquina")
	# La palanca, bajo el visor del horno.
	await _apunta(Vector3(3.7, 0.1, 1.25), Vector3(2.62, 1.12, 1.25))
	var mira := await _espera(func(): return str(_carga()._control_refineria) == "palanca", 3.0)
	comprueba("mirando la palanca", mira, "%s | %s" % [_carga()._control_refineria, _carga()._label.text])
	comprueba("el rotulo dice que la palanca refina", "palanca" in str(_carga()._label.text).to_lower(), _carga()._label.text)
	await _foto("refineria_palanca_arriba")
	await _toque(KEY_E)
	var ok := await _espera(func(): return int(_red.refineria.get("hechas", 0)) == 3, 4.0)
	comprueba("la palanca refina tres cajas", ok, str(_red.refineria))
	comprueba("el horno arranca en frio", bool(_red.refineria.get("arranca", false)))
	comprueba("la palanca baja", await _espera(func(): return bool(_ve()["palanca_abajo"]), 2.0))
	comprueba("las luces de la bodega parpadean", _hangar().luces_bodega_parpadeando())
	comprueba("el mineral cae por el conducto", int(_ve()["piedras"]) > 0, str(_ve()["piedras"]))
	await _espera(func(): return int(_main.ultimo_cargo_hold.get("Feldespato", 0)) == 2, 3.0)
	comprueba("el mineral sale de la bodega en el acto", int(_main.ultimo_cargo_hold.get("Feldespato", -1)) == 2
		and int(_main.ultimo_cargo_hold.get("Piroxeno", -1)) == 1, str(_main.ultimo_cargo_hold))
	await _foto("refineria_palanca_abajo")
	# El cristal del conducto, desde abajo.
	await _apunta(Vector3(2.2, 0.1, -0.7), Vector3(1.7, 3.4, 2.5))
	await _dura(0.25)
	await _foto("refineria_mineral_cayendo")

	print("--- Triturado ---")
	var tritura := await _espera(func(): return str(_ve()["fase"]) == "triturando", 3.0)
	comprueba("tritura", tritura, str(_ve()["fase"]))
	comprueba("sale polvo", await _espera(func(): return bool(_ve()["polvo"]), 2.0))
	comprueba("y suena", bool(_ve()["sonando"]))
	await _apunta(Vector3(3.4, 0.1, 1.0), Vector3(1.7, 1.6, 1.6))
	var tiembla := await _espera(func(): return absf(_cam().h_offset) > 0.0001 or absf(_cam().v_offset) > 0.0001, 2.5)
	comprueba("cerca, la prensa hace temblar la camara", tiembla)
	await _foto("refineria_triturando")
	comprueba("el panel lo dice", str(_main.get("_refinar_estado").text).begins_with("Refinando"), _main.get("_refinar_estado").text)

	print("--- Fundido ---")
	var funde := await _espera(func(): return str(_ve()["fase"]) == "fundiendo", 5.0)
	comprueba("funde", funde, str(_ve()["fase"]))
	await _dura(0.6)
	comprueba("saltan chispas", bool(_ve()["chispas"]))
	comprueba("el aire tiembla sobre la tolva", bool(_ve()["calima"]))
	comprueba("la camara deja de temblar", absf(_cam().h_offset) < 0.0001 and absf(_cam().v_offset) < 0.0001)
	await _apunta(Vector3(4.6, 0.1, 0.6), Vector3(1.7, 2.6, 2.4))
	await _dura(0.3)
	await _foto("refineria_fundiendo")

	print("--- Lejos, amortiguada ---")
	_mira(Vector3(13.0, 0.1, 0.0), Vector3(20.0, 1.5, 0.0), 0.0)
	var rumor = _main.get("refineria_rumor")
	comprueba("el rumor existe", rumor != null)
	comprueba("lejos de la maquina se oye amortiguada", rumor != null and await _espera(func(): return rumor.se_oye(), 3.0))

	print("--- La caja al rojo ---")
	_mira(Vector3(5.6, 0.1, 1.4), Vector3(2.4, 0.9, 2.3), -12.0)
	var hay := await _espera(func(): return _en_bandeja().size() == 1, 8.0)
	comprueba("sale una caja a la bandeja", hay)
	await _dura(0.9)
	await _foto("refineria_saliendo")
	comprueba("sale al rojo", await _espera(func(): return bool(_ve()["al_rojo"]), 2.0))
	var primera: Dictionary = _en_bandeja()[0] if hay else {}
	var id := str(primera.get("id", ""))
	comprueba("es de Feldespato refinado", str(primera.get("mineral", "")) == "Feldespato", str(primera.get("nombre", "")))
	var vista: Node3D = bod._cajas[id]["vista"] if bod._cajas.has(id) else null
	comprueba("lleva el logo", vista != null and vista.find_children("Logo*", "", true, false).size() == 5)
	_mira(Vector3(4.2, 0.1, 2.15), Vector3(3.08, 0.2, 2.15), -40.0)
	var apunta := await _espera(func(): return _carga()._objetivo == id, 3.0)
	comprueba("apunta a la caja de la bandeja", apunta, _carga()._objetivo)
	comprueba("y el rotulo dice que esta al rojo", "al rojo" in str(_carga()._label.text), _carga()._label.text)
	await _foto("refineria_al_rojo")
	_ultimo_resultado = {}
	await _toque(KEY_E)
	await _espera(func(): return not _ultimo_resultado.is_empty(), 3.0)
	comprueba("al rojo no se levanta", str(_ultimo_resultado.get("motivo", "")) == "caliente", str(_ultimo_resultado))
	var fria := await _espera(func(): return not bool(_ve()["al_rojo"]), 6.0)
	comprueba("y se enfria", fria)
	await _dura(0.3)
	await _foto("refineria_caja_fria")

	print("--- Levantarla y estibarla ---")
	var levantar := await _espera(func(): return "levantar" in str(_carga()._label.text), 4.0)
	comprueba("ya fria, el rotulo dice que se levanta con E", levantar, _carga()._label.text)
	await _toque(KEY_E)
	var brazos := await _espera(func(): return str(_red.caja_en_mano().get("id", "")) == id, 4.0)
	comprueba("la levanta aunque vaya sujeta", brazos, "%s | %s" % [_carga()._label.text, str(_ultimo_resultado)])
	var siguiente := await _espera(func(): return _en_bandeja().size() == 1 and str(_en_bandeja()[0].get("id", "")) != id, 10.0)
	comprueba("y sale la siguiente", siguiente)
	# [Y] mantenida acaba en esto (CargaAPie, pasado SEGUNDOS_ESTIBA).
	_red.send_caja_estiba()
	var estibada := await _espera(func():
		var c: Dictionary = _red.cajas.get(id, {})
		return str((c.get("ubicacion", {}) as Dictionary).get("zona", "")) == "bodega", 4.0)
	comprueba("[Y] la estiba en la bodega", estibada)

	print("--- Recalentamiento ---")
	# La segunda se queda en la bandeja: la tercera, hecha, espera y se recalienta.
	_mira(Vector3(5.6, 0.1, 1.4), Vector3(2.4, 0.9, 2.3), -12.0)
	var espera_alta := await _espera(func(): return float(_red.refineria_estado().get("esperaS", 0.0)) > 2.5, 16.0)
	comprueba("la caja hecha espera y sube la temperatura", espera_alta, str(_red.refineria_estado().get("esperaS", 0.0)))
	await _foto("refineria_temperatura_alta")
	var recal := await _espera(func(): return bool(_red.refineria_estado().get("recalentada", false)), 8.0)
	comprueba("se recalienta", recal)
	await _dura(0.8)
	comprueba("echa humo", bool(_ve()["humo"]))
	comprueba("la pantalla lo dice", "RECALENTADA" in str(_ref()._pantalla.text), _ref()._pantalla.text)
	_main._actualiza_refinar()
	comprueba("el panel lo dice", "Recalentada" in str(_main.get("_refinar_estado").text), _main.get("_refinar_estado").text)
	await _foto("refineria_recalentada")

	# La pantalla de carga de la cabina, con la refineria.
	var lienzo = load("res://scripts/MFDLienzo.gd").new()
	lienzo.modo = "carga"
	lienzo.pagina = 0
	lienzo.datos = {"usado": 12.0, "capacidad": 400.0, "peso": 192.0, "peso_max": 1500.0,
		"bodega": _main.ultimo_cargo_hold, "cajas": [{}, {}]}
	lienzo.position = Vector2(40, 40)
	lienzo.size = Vector2(1024, 585)
	var capa := CanvasLayer.new()
	capa.layer = 120
	get_root().add_child(capa)
	capa.add_child(lienzo)
	await _dura(0.3)
	lienzo.queue_redraw()
	await _dura(0.2)
	var ids: Array = []
	for b in lienzo.botones:
		ids.append(str(b["id"]))
	comprueba("la pantalla de carga tiene PURGAR activo", "ref:purgar" in ids, str(ids))
	await _foto("refineria_mfd_carga")
	capa.queue_free()

	print("--- La purga ---")
	await _apunta(Vector3(3.6, 0.1, 3.19), Vector3(2.62, 1.11, 3.19))
	var mira_p := await _espera(func(): return str(_carga()._control_refineria) == "purga", 3.0)
	comprueba("mirando el boton rojo", mira_p, "%s | %s" % [_carga()._control_refineria, _carga()._label.text])
	comprueba("el rotulo dice que purga", "purgar" in str(_carga()._label.text), _carga()._label.text)
	await _foto("refineria_boton_purga")
	await _toque(KEY_E)
	var purga := await _espera(func(): return float(_red.refineria_estado().get("purgaS", 0.0)) > 0.0, 3.0)
	comprueba("la purga", purga, str(_red.refineria))
	await _dura(0.3)
	comprueba("sale vapor", bool(_ve()["vapor_purga"]))
	comprueba("ya no esta recalentada", not bool(_red.refineria_estado().get("recalentada", true)))
	_mira(Vector3(6.0, 0.1, 0.6), Vector3(2.0, 1.6, 2.2), -4.0)
	await _dura(0.6)
	await _foto("refineria_purga")

	print("--- La E sobre la maquina ---")
	await _apunta(Vector3(4.0, 0.1, 3.0), Vector3(2.4, 1.5, 3.1))
	var mira2 := await _espera(func(): return bool(_carga()._mira_refineria), 3.0)
	comprueba("mirando la maquina con las manos vacias", mira2, _carga()._label.text)
	comprueba("el rotulo es el de la refineria", "Refinería" in str(_carga()._label.text), _carga()._label.text)
	await _foto("refineria_panel")
	_red.refineria.erase("ok")
	await _toque(KEY_E)
	var no := await _espera(func(): return _red.refineria.has("ok"), 3.0)
	comprueba("E refina, y como no queda 5 u de nada, dice por que no", no and not bool(_red.refineria.get("ok", true))
		and str(_red.refineria.get("motivo", "")) == "nada_que_refinar", str(_red.refineria))

	# Una foto de conjunto, desde el pasillo.
	_mira(Vector3(7.5, 0.1, 0.0), Vector3(2.5, 0.8, 2.2), -8.0)
	await _dura(0.8)
	await _foto("refineria_conjunto")
	# La placa de la rampa, en la pared de estribor delante de la bandeja: a
	# la vista, no tapada por la maquina.
	_mira(Vector3(3.3, 0.1, 2.3), Vector3(3.3, 1.3, 3.835), -10.0)
	await _dura(0.8)
	await _foto("refineria_botones_rampa")
	_fin()
