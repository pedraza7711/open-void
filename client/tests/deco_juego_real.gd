extends SceneTree

# EL JUEGO REAL, ENTERO: la escena Main.tscn de verdad, contra el servidor de
# pruebas que deja listo server/tests/prepara_juego_real.js (puerto 8090,
# NAVES_TEST_POSADO=1: la nave ya esta posada a 15 m de la casa del piloto
# "Decorador"). Baja de la nave con [H] y decora con las teclas y clics de un
# jugador por el camino de entrada real (HangarInterior + PilotFPSController
# + DecoModo + NetworkManager + PlanetHousing), con el servidor midiendo la
# cercania de verdad.
#
#   NAVES_SERVIDOR=ws://127.0.0.1:8090 godot --path client --script tests/deco_juego_real.gd
#
# NECESITA VENTANA. Las capturas salen en SALIDA.

var fallos := 0
var _red: Node
var _main: Node
var _dir := ""
var _resultados: Array = []


func comprueba(n: String, c: bool, d: String = "") -> void:
	if not c:
		fallos += 1
	print("  ", "OK  " if c else "MAL ", " ", n, "   ", d)


func _initialize() -> void:
	_dir = OS.get_environment("SALIDA")
	if _dir == "":
		_dir = ProjectSettings.globalize_path("user://deco")
	DirAccess.make_dir_recursive_absolute(_dir)
	create_timer(170.0).timeout.connect(func():
		print("  MAL  el banco no termino en 170 s")
		quit(1))
	_arranca.call_deferred()


func _espera(cond: Callable, seg: float) -> bool:
	var t := 0.0
	while t < seg:
		if cond.call():
			return true
		await process_frame
		t += 1.0 / 60.0
	return cond.call()


func _tecla(k: Key) -> void:
	var e := InputEventKey.new()
	e.keycode = k
	e.physical_keycode = k
	e.pressed = true
	get_root().push_input(e)
	var s := InputEventKey.new()
	s.keycode = k
	s.physical_keycode = k
	s.pressed = false
	get_root().push_input(s)


func _clic(b: MouseButton) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = b
	e.pressed = true
	e.position = Vector2(640, 360)
	get_root().push_input(e)


func _foto(nombre: String) -> void:
	await process_frame
	await process_frame
	get_root().get_texture().get_image().save_png(_dir.path_join(nombre + ".png"))


func _res() -> Dictionary:
	var antes := _resultados.size()
	await _espera(func(): return _resultados.size() > antes, 6.0)
	return _resultados[_resultados.size() - 1] if _resultados.size() > antes else {}


func _fin() -> void:
	print("")
	print("TODO CORRECTO" if fallos == 0 else "%d FALLOS" % fallos)
	quit(0 if fallos == 0 else 1)


func _apunta(piloto: Node3D, cam: Camera3D, h: Node3D, dest: Vector3) -> void:
	var o := cam.global_position
	var dl := (h.to_global(dest) - o).normalized()
	var up: Vector3 = piloto.up_direction
	var plano := (dl - up * dl.dot(up)).normalized()
	var fwd0: Vector3 = -piloto.global_transform.basis.z
	var fwd_plano := (fwd0 - up * fwd0.dot(up)).normalized()
	var ang := fwd_plano.signed_angle_to(plano, up)
	# El yaw crece hacia la derecha; signed_angle_to crece hacia la izquierda.
	piloto.set("yaw", float(piloto.get("yaw")) - ang)
	piloto.call("_update_rotations")
	piloto.set("pitch", asin(clampf(dl.dot(up), -1.0, 1.0)))
	piloto.call("_update_rotations")


func _arranca() -> void:
	_red = get_root().get_node("NetworkManager")
	_main = (load("res://scenes/Main.tscn") as PackedScene).instantiate()
	get_root().add_child(_main)
	get_root().size = Vector2i(1280, 720)
	var con := await _espera(func(): return _red.is_connected_to_host and _red.local_player_id != "", 20.0)
	comprueba("el juego conecta y recibe su nave", con)
	_red.deco_result.connect(func(i): _resultados.append(i))
	_red.send_json({"type": "c_auth", "name": "Decorador", "password": "BancoDeco123"})
	await _espera(func(): return _main.get("local_ship_node") != null and bool(_main.get("local_ship_node").get("is_landed")), 20.0)
	var nave = _main.get("local_ship_node")
	print("DEBUG nave=", nave, " landed=", nave.get("is_landed") if nave else "-", " pos=", nave.global_position if nave else "-", " ships=", _main.active_ships.keys())
	comprueba("la nave esta posada junto a la casa", nave != null and bool(nave.get("is_landed")))
	comprueba("llega el catalogo y la casa es suya", _red.deco_lista.size() >= 150 and not _red.mi_casa_en((OS.get_environment("PLANETA_ID") if OS.has_environment("PLANETA_ID") else "planet_G0_0_1")).is_empty(),
		str(_red.deco_lista.size()))
	if nave == null or not bool(nave.get("is_landed")):
		_fin()
		return
	await _espera(func(): return false, 2.0)

	print("=== Bajar de la nave ===")
	_tecla(KEY_H)
	await _espera(func(): return _main.get("current_hangar_node") != null and is_instance_valid(_main.get("current_hangar_node")) and _main.get("current_hangar_node").get("fps_pilot") != null, 8.0)
	var hangar = _main.get("current_hangar_node")
	comprueba("[H] baja a caminar", hangar != null)
	if hangar == null:
		_fin()
		return
	var piloto: Node3D = hangar.get("fps_pilot")
	var modo: Node = hangar.get_node_or_null("DecoModo")
	comprueba("el modo de decoracion esta montado", modo != null)
	await _espera(func(): return false, 2.5)
	var viv = null
	for n in _main.active_ships.values():
		if is_instance_valid(n) and n.get("entity_type") == "planet":
			viv = n.get("planet_housing")
	comprueba("la casa esta dibujada", viv != null and viv.nodo_de_casa("casa_real") != null)
	var h: Node3D = viv.nodo_de_casa("casa_real") if viv != null else null
	if modo == null or h == null:
		_fin()
		return
	var d := piloto.global_position.distance_to(h.global_position)
	comprueba("el piloto esta cerca de la casa", d < 40.0, "%.1f m" % d)
	await _foto("juego_01_a_pie")

	# Entrar en la casa: se coloca al piloto en la puerta, como si hubiera caminado.
	piloto.global_position = h.to_global(Vector3(0, 0.1, 5.5))
	piloto.velocity = Vector3.ZERO
	await _espera(func(): return false, 1.5)

	print("=== Decorar con teclas y clics ===")
	_tecla(KEY_B)
	comprueba("[B] entra en el modo", modo.estado == "editar" and modo._panel.visible, str(modo.estado))
	await _foto("juego_02_catalogo")
	var idx := -1
	for i in range(modo._lista.item_count):
		if str(modo._lista.get_item_metadata(i)) == "sofa":
			idx = i
	modo._lista.select(idx)
	modo._lista.item_activated.emit(idx)
	comprueba("elige el sofa", modo.estado == "colocando")
	var cam: Camera3D = get_root().get_camera_3d()
	comprueba("hay camara del piloto", cam != null)
	if cam == null:
		_fin()
		return
	piloto.set("is_mouse_captured", true)
	_apunta(piloto, cam, h, Vector3(-1.5, 0.0, -0.5))
	await _espera(func(): return false, 0.3)
	comprueba("el fantasma es valido", bool(modo.ultima.get("ok")), str(modo.ultima))
	await _foto("juego_03_fantasma")
	_clic(MOUSE_BUTTON_LEFT)
	var r := await _res()
	comprueba("clic: el servidor lo acepta (con cercania real)", bool(r.get("ok")), str(r))
	var id := str(r["obj"]["id"]) if bool(r.get("ok")) else ""
	await _espera(func(): return viv.muebles_de("casa_real").has(id), 4.0)
	comprueba("y el sofa se dibuja", viv.muebles_de("casa_real").has(id))
	_clic(MOUSE_BUTTON_RIGHT)
	await _espera(func(): return false, 0.3)
	_apunta(piloto, cam, h, Vector3(float(r["obj"]["x"]), 0.4, float(r["obj"]["z"])))
	await _espera(func(): return false, 0.4)
	comprueba("apuntar al sofa lo selecciona", modo.seleccionado_id == id, modo.seleccionado_id)
	await _foto("juego_04_seleccion")
	_tecla(KEY_G)
	_apunta(piloto, cam, h, Vector3(1.5, 0.0, 0.5))
	await _espera(func(): return false, 0.3)
	_clic(MOUSE_BUTTON_LEFT)
	r = await _res()
	comprueba("[G] + clic lo mueve", bool(r.get("ok")) and str(r.get("op")) == "move", str(r))
	await _espera(func(): return false, 0.5)
	await _foto("juego_05_movido")
	_apunta(piloto, cam, h, Vector3(float(r["obj"]["x"]), 0.4, float(r["obj"]["z"])))
	await _espera(func(): return false, 0.4)
	_tecla(KEY_X)
	r = await _res()
	comprueba("[X] lo quita", bool(r.get("ok")) and str(r.get("op")) == "remove", str(r))
	await _espera(func(): return not viv.muebles_de("casa_real").has(id), 4.0)
	comprueba("y desaparece", not viv.muebles_de("casa_real").has(id))

	# Se deja un mueble puesto para comprobar la persistencia al reconectar.
	_tecla(KEY_B)
	idx = -1
	for i in range(modo._lista.item_count):
		if str(modo._lista.get_item_metadata(i)) == "mesa":
			idx = i
	modo._lista.select(idx)
	modo._lista.item_activated.emit(idx)
	_apunta(piloto, cam, h, Vector3(1.0, 0.0, -1.0))
	await _espera(func(): return false, 0.3)
	_clic(MOUSE_BUTTON_LEFT)
	r = await _res()
	comprueba("deja una mesa puesta para la persistencia", bool(r.get("ok")), str(r))
	await _espera(func(): return false, 0.5)
	await _foto("juego_06_final")
	var mesa_real := str(r["obj"]["id"])
	var mx := float(r["obj"]["x"])
	var mz := float(r["obj"]["z"])

	print("=== Apilar en el juego real: una planta sobre esa mesa ===")
	_clic(MOUSE_BUTTON_RIGHT)
	_tecla(KEY_B)
	idx = -1
	for i in range(modo._lista.item_count):
		if str(modo._lista.get_item_metadata(i)) == "planta":
			idx = i
	modo._lista.select(idx)
	modo._lista.item_activated.emit(idx)
	_apunta(piloto, cam, h, Vector3(mx, 0.77, mz))
	await _espera(func(): return false, 0.3)
	comprueba("el fantasma de la planta sobre la mesa sale verde y apoyado", bool(modo.ultima.get("ok")) and str(modo.ultima.get("sobre", "")) == mesa_real, str(modo.ultima))
	await _foto("juego_10_planta_sobre_mesa_fantasma")
	_clic(MOUSE_BUTTON_LEFT)
	r = await _res()
	comprueba("clic: el servidor la deja apoyada", bool(r.get("ok")) and str(r["obj"].get("sobre", "")) == mesa_real and absf(float(r["obj"]["y"]) - 0.77) < 0.01, str(r))
	var planta_real := str(r["obj"]["id"]) if bool(r.get("ok")) else ""
	await _espera(func(): return viv.muebles_de("casa_real").has(planta_real), 4.0)
	await _espera(func(): return false, 0.4)
	await _foto("juego_11_planta_sobre_mesa")
	_clic(MOUSE_BUTTON_RIGHT)
	_apunta(piloto, cam, h, Vector3(mx + 0.72, 0.4, mz))
	await _espera(func(): return false, 0.4)
	comprueba("apuntar a la mesa la selecciona", modo.seleccionado_id == mesa_real, modo.seleccionado_id)
	_tecla(KEY_X)
	r = await _res()
	comprueba("[X] con la planta encima: el servidor dice que no", not bool(r.get("ok", true)) and str(r.get("motivo")) == "tiene_encima", str(r))
	await _foto("juego_12_no_se_quita")
	_apunta(piloto, cam, h, Vector3(mx, 1.3, mz))
	await _espera(func(): return false, 0.4)
	comprueba("apuntar arriba selecciona la planta", modo.seleccionado_id == planta_real, modo.seleccionado_id)
	_tecla(KEY_X)
	r = await _res()
	comprueba("la planta se quita", bool(r.get("ok")), str(r))
	_apunta(piloto, cam, h, Vector3(mx + 0.72, 0.4, mz))
	await _espera(func(): return false, 0.4)
	_tecla(KEY_G)
	_apunta(piloto, cam, h, Vector3(mx, 0.0, mz))
	await _espera(func(): return false, 0.3)
	_clic(MOUSE_BUTTON_RIGHT)
	_tecla(KEY_ESCAPE)
	_tecla(KEY_ESCAPE)
	comprueba("sale del modo de decoracion", modo.estado == "")

	print("=== Almacen (tecla [K] y botones) ===")
	var alm: Node = hangar.get_node_or_null("AlmacenPanel")
	comprueba("el panel del almacen esta montado", alm != null)
	if alm == null:
		_fin()
		return
	var res_alm: Array = []
	_red.home_result.connect(func(i): res_alm.append(i))
	_tecla(KEY_K)
	comprueba("[K] abre el almacen", alm.visible_panel and alm._panel.visible, alm.por_que_no())
	await _espera(func(): return false, 0.8)
	comprueba("la bodega marca 12 de Feldespato", int(nave.cargo_hold.get("Feldespato", 0)) == 12, str(nave.cargo_hold))
	await _foto("juego_07_almacen")
	var fila: Node = alm._filas.get_node_or_null("Fila_Feldespato")
	comprueba("hay fila de Feldespato", fila != null)
	var botones_guardar: Array = fila.get_child(2).get_children()
	(botones_guardar[1] as Button).pressed.emit()   # Guardar 10
	await _espera(func(): return res_alm.size() > 0, 6.0)
	comprueba("guardar 10: el servidor acepta", res_alm.size() > 0 and bool(res_alm[0].get("ok")) and int(res_alm[0].get("movido", 0)) == 10, str(res_alm))
	await _espera(func(): return int(nave.cargo_hold.get("Feldespato", 0)) == 2, 4.0)
	comprueba("la bodega baja a 2", int(nave.cargo_hold.get("Feldespato", 0)) == 2, str(nave.cargo_hold))
	comprueba("el almacen sube a 10", int(_red.mi_casa_en((OS.get_environment("PLANETA_ID") if OS.has_environment("PLANETA_ID") else "planet_G0_0_1")).get("almacen", {}).get("Feldespato", 0)) == 10)
	await _espera(func(): return false, 0.7)
	fila = alm._filas.get_node_or_null("Fila_Feldespato")
	var botones_sacar: Array = fila.get_child(4).get_children()
	(botones_sacar[0] as Button).pressed.emit()   # Sacar 1
	await _espera(func(): return res_alm.size() > 1, 6.0)
	comprueba("sacar 1: el servidor acepta", res_alm.size() > 1 and bool(res_alm[1].get("ok")) and int(res_alm[1].get("movido", 0)) == 1, str(res_alm))
	await _espera(func(): return false, 0.8)
	await _foto("juego_08_almacen_tras")
	_tecla(KEY_K)
	comprueba("[K] lo cierra", not alm.visible_panel)

	print("=== Sombras dentro de la casa (ajuste de filtros) ===")
	var post = _main.get_node_or_null("PostProceso")
	var sombra: Light3D = h.get_node_or_null("LuzSombra")
	var omni: Light3D = h.get_node_or_null("LuzInterior")
	comprueba("la casa tiene su foco de sombras y el filtro tiene la casilla", sombra != null and omni != null and post != null and post._casillas.has("sombras_casa"))
	comprueba("por defecto: sombras encendidas", sombra.visible and sombra.shadow_enabled and post.sombras_casa)
	var e_con: float = omni.light_energy
	post.activa("sombras_casa", false)
	await _espera(func(): return false, 0.3)
	comprueba("al apagarlas el foco se apaga y la luz de ambiente sube", not sombra.visible and omni.light_energy > e_con, "%s -> %s" % [e_con, omni.light_energy])
	comprueba("y se guarda en los ajustes", bool(ConfigFile.new().load("user://filtros.cfg") == OK))
	post.activa("sombras_casa", true)
	await _espera(func(): return false, 0.3)
	comprueba("al encenderlas vuelve todo", sombra.visible and absf(omni.light_energy - e_con) < 1e-4)

	print("=== Estilos de casa ([V]) ===")
	var panel_v = _main.get("housing_panel")
	_tecla(KEY_V)
	await _espera(func(): return panel_v._estilo_opt.item_count == 31, 6.0)
	comprueba("el panel de vivienda ofrece los 31 estilos", panel_v.visible and panel_v._estilo_opt.item_count == 31, str(panel_v._estilo_opt.item_count))
	comprueba("y trae la opcion de cambiar el de MI casa", panel_v._btn_cambiar.visible and not panel_v._btn_reclamar.visible)
	comprueba("la casa de partida es la basica, sin cascara", h.get_node_or_null("Estilo") == null)
	var i_marmol := -1
	for i in range(panel_v._estilo_opt.item_count):
		if str(panel_v._estilo_opt.get_item_metadata(i)) == "marmol":
			i_marmol = i
	panel_v._estilo_opt.select(i_marmol)
	panel_v._estilo_opt.item_selected.emit(i_marmol)
	await _espera(func(): return false, 0.8)
	comprueba("elegir Marmol enseña su vista previa 3D y su descripcion", panel_v._vista.visible and panel_v._vista._modelo != null and panel_v._estilo_desc.text.contains("Mármol"), panel_v._estilo_desc.text)
	comprueba("y el boton dice lo que cuesta (600 + 100 de obras)", panel_v._btn_cambiar.text.contains("700") and not panel_v._btn_cambiar.disabled, panel_v._btn_cambiar.text)
	await _foto("juego_16_panel_estilos")
	var res_e: Array = []
	_red.housing_style_result.connect(func(i): res_e.append(i))
	panel_v._btn_cambiar.pressed.emit()
	await _espera(func(): return res_e.size() > 0, 6.0)
	comprueba("cambiar a Marmol: el servidor cobra 700", res_e.size() > 0 and bool(res_e[0].get("ok")) and int(res_e[0].get("coste", 0)) == 700, str(res_e))
	await _espera(func(): return str(_red.mi_casa().get("estilo", "")) == "marmol", 4.0)
	comprueba("el cliente recuerda el estilo nuevo", str(_red.mi_casa().get("estilo", "")) == "marmol")
	await _espera(func(): return viv.nodo_de_casa("casa_real") != null and viv.nodo_de_casa("casa_real").get_node_or_null("Estilo") != null, 8.0)
	h = viv.nodo_de_casa("casa_real")
	comprueba("la casa se rehace con la cascara de Marmol, sin perder la puerta", h != null and h.get_node_or_null("Estilo") != null)
	comprueba("y el panel ya no ofrece cambiar al mismo estilo", panel_v._btn_cambiar.disabled)
	_tecla(KEY_V)
	await _espera(func(): return false, 0.4)
	comprueba("los muebles siguen donde estaban tras el cambio (la mesa)", viv.muebles_de("casa_real").has(mesa_real))
	await _foto("juego_17_casa_marmol")

	print("=== Inventario y tienda de decoracion ===")
	var inv0: Dictionary = _red.deco_inventario
	comprueba("el servidor NO abre todo el catalogo: solo lo que se tiene", not _red.deco_todo)
	comprueba("se conserva el kit de mudanza (cama, sillas...) ", int(inv0.get("cama", 0)) == 1 and int(inv0.get("silla", 0)) == 2, str(inv0))
	var tienda = _main.get("deco_tienda")
	comprueba("la tienda esta montada", tienda != null)
	var res_t: Array = []
	_red.deco_buy_result.connect(func(i): res_t.append(i))
	tienda.forzar_abierta = true
	tienda.abre()
	await _espera(func(): return false, 0.4)
	var it := -1
	for i in range(tienda._lista.item_count):
		if str(tienda._lista.get_item_metadata(i)) == "plato":
			it = i
	comprueba("el plato esta en la tienda, con su precio", it >= 0 and tienda._lista.get_item_text(it).contains("25 cr"), tienda._lista.get_item_text(it) if it >= 0 else "no esta")
	tienda._lista.select(it)
	tienda._lista.item_selected.emit(it)
	await _espera(func(): return false, 0.6)
	comprueba("cada fila de la tienda lleva su miniatura", tienda._lista.get_item_icon(0) != null and tienda._lista.get_item_icon(it) != null)
	comprueba("la vista previa 3D de la pieza elegida esta visible, con su modelo", tienda._vista.visible and tienda._vista._modelo != null)
	var giro0: float = tienda._vista._pivote.rotation.y
	await _espera(func(): return false, 0.5)
	comprueba("y gira sobre su eje", absf(tienda._vista._pivote.rotation.y - giro0) > 0.1)
	await _foto("juego_13_tienda")
	tienda._btn1.pressed.emit()
	await _espera(func(): return res_t.size() > 0, 6.0)
	comprueba("comprar un plato: el servidor lo cobra y lo da", res_t.size() > 0 and bool(res_t[0].get("ok")) and int(res_t[0].get("coste", 0)) == 25 and int(res_t[0]["inventario"].get("plato", 0)) == 1, str(res_t))
	comprueba("el cliente recuerda el inventario", int(_red.deco_inventario.get("plato", 0)) == 1)
	comprueba("y baja el saldo", int(res_t[0].get("credits", 0)) == 1275, str(res_t[0].get("credits", "?")))
	tienda.cierra()
	_tecla(KEY_B)
	comprueba("el catalogo de decorar SOLO enseña lo que se tiene", modo._lista.item_count > 0 and modo._lista.item_count <= 12, str(modo._lista.item_count))
	var ip := -1
	for i in range(modo._lista.item_count):
		if str(modo._lista.get_item_metadata(i)) == "plato":
			ip = i
	comprueba("el plato sale con su cantidad", ip >= 0 and modo._lista.get_item_text(ip).contains("×1"), modo._lista.get_item_text(ip) if ip >= 0 else "no sale")
	var iv := -1
	for i in range(modo._lista.item_count):
		if str(modo._lista.get_item_metadata(i)) == "vaso":
			iv = i
	comprueba("y lo que no se tiene no sale (el vaso)", iv < 0)
	modo._lista.select(ip)
	modo._lista.item_selected.emit(ip)
	await _espera(func(): return false, 0.6)
	comprueba("el catalogo de decorar tambien: miniatura en la fila y vista previa girando", modo._lista.get_item_icon(ip) != null and modo._vista.visible and modo._vista._modelo != null)
	await _foto("juego_15_catalogo_con_vista")
	modo._lista.item_activated.emit(ip)
	_apunta(piloto, cam, h, Vector3(mx, 0.77, mz))
	await _espera(func(): return false, 0.3)
	comprueba("el fantasma del plato sobre la mesa es valido", bool(modo.ultima.get("ok", false)), str(modo.ultima))
	_clic(MOUSE_BUTTON_LEFT)
	r = await _res()
	comprueba("clic: el plato se coloca y sale del inventario", bool(r.get("ok")) and not r["inventario"].has("plato"), str(r))
	comprueba("era la ultima unidad: se sale de colocar", modo.estado == "editar")
	await _foto("juego_14_plato_colocado")
	var plato_id := str(r["obj"]["id"]) if bool(r.get("ok")) else ""
	_apunta(piloto, cam, h, Vector3(float(r["obj"]["x"]), 0.78, float(r["obj"]["z"])))
	await _espera(func(): return false, 0.4)
	_tecla(KEY_X)
	r = await _res()
	comprueba("quitar el plato lo devuelve al inventario", bool(r.get("ok")) and int(r["inventario"].get("plato", 0)) == 1, str(r))
	_tecla(KEY_ESCAPE)
	_tecla(KEY_ESCAPE)

	print("=== Reaparecer en casa ([V] y morir) ===")
	var hp = _main.get("housing_panel")
	_tecla(KEY_V)
	await _espera(func(): return false, 0.5)
	comprueba("[V] abre el panel de vivienda con la casilla", hp.visible and hp._chk_reaparecer.visible)
	var res_r: Array = []
	_red.home_respawn.connect(func(i): res_r.append(i))
	hp._chk_reaparecer.button_pressed = true
	await _espera(func(): return res_r.size() > 0, 5.0)
	comprueba("marcarla: el servidor la acepta", res_r.size() > 0 and bool(res_r[0].get("ok")) and bool(res_r[0].get("valor")), str(res_r))
	comprueba("y el cliente la recuerda", bool(_red.mi_casa().get("reaparecer", false)))
	_tecla(KEY_V)
	_tecla(KEY_H)
	await _espera(func(): return _main.get("current_hangar_node") == null, 5.0)
	comprueba("vuelve a la nave con [H]", _main.get("current_hangar_node") == null)
	var resp: Array = []
	_red.respawned.connect(func(i): resp.append(i))
	_red.send_json({"type": "c_test_kill"})
	await _espera(func(): return resp.size() > 0, 20.0)
	comprueba("muere y reaparece", resp.size() > 0)
	comprueba("el aviso dice que es en casa", resp.size() > 0 and bool(resp[0].get("enCasa", false)))
	await _espera(func(): return false, 1.5)
	nave = _main.get("local_ship_node")
	comprueba("la nave esta posada", bool(nave.get("is_landed")))
	var dnave: float = nave.global_position.distance_to(h.global_position)
	comprueba("a unos 15 m de la casa", absf(dnave - 15.0) < 5.0, "%.1f m" % dnave)
	await _foto("juego_09_reaparece")
	_fin()
