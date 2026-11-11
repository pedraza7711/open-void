extends SceneTree

# DECORAR DESDE EL CLIENTE CONTRA UN SERVIDOR DE VERDAD
#
# No se lanza a mano: lo arranca tests/deco_cliente_red.js, que levanta el
# servidor con una casa sembrada y comprueba al final lo que quedo escrito
# en disco.
#
# Aqui se usa el cliente REAL -NetworkManager conectado por WebSocket, la
# casa dibujada, el modo de decoracion-, se apunta con la camara y se
# confirma como lo haria un jugador, y se comprueba que:
#
#   - cada colocacion, movimiento y borrado llega al servidor, vuelve
#     aceptado, y se ve en la casa;
#   - lo que el servidor rechaza NO aparece;
#   - los avisos del propio servidor y las respuestas no duplican nada.
#
# Al terminar imprime "FINAL <json>" con los muebles que el cliente ve, para
# que el orquestador los compare con el archivo del servidor.

const Vivienda := preload("res://scripts/PlanetHousing.gd")
const DecoModo := preload("res://scripts/DecoModo.gd")

const PID := "planet_jita_1"

var fallos := 0
var _red: Node
var _planeta: Node3D
var _viv: Node3D
var _cam: Camera3D
var _pilot: Node3D
var _modo: Node
var _resultados: Array = []


class PlanetaFalso extends Node3D:
	var player_id: String = ""
	var planet_housing = null
	var planet_radius: float = 7000.0
	var terrain_seed: float = 0.0
	var sea_level: float = 0.0


class PilotoFalso extends Node3D:
	var is_mouse_captured: bool = true

	func _capture_mouse(v: bool) -> void:
		is_mouse_captured = v


func comprueba(nombre: String, cond: bool, detalle: String = "") -> void:
	if cond:
		print("  OK   ", nombre, "   ", detalle)
	else:
		fallos += 1
		print("  MAL  ", nombre, "   ", detalle)


func _initialize() -> void:
	_red = get_root().get_node_or_null("NetworkManager")
	# Perro guardian: si algo se cuelga o una corrutina muere por un error, el
	# banco no se queda esperando para siempre.
	create_timer(150.0).timeout.connect(func():
		print("  MAL  el banco no termino en 150 s")
		quit(1))
	_arranca.call_deferred()


func _fin() -> void:
	print("")
	print("TODO CORRECTO" if fallos == 0 else "%d FALLOS" % fallos)
	quit(0 if fallos == 0 else 1)


func _espera_hasta(cond: Callable, max_frames: int) -> bool:
	for i in range(max_frames):
		if cond.call():
			return true
		await process_frame
	return cond.call()


func _pide_resultado(max_frames: int = 240) -> Dictionary:
	var antes := _resultados.size()
	var ok := await _espera_hasta(func(): return _resultados.size() > antes, max_frames)
	return _resultados[_resultados.size() - 1] if ok else {}


func _mira(desde: Vector3, hacia: Vector3) -> void:
	var h: Node3D = _viv.nodo_de_casa(str(_red.mi_casa_en(PID)["id"]))
	_cam.look_at_from_position(h.to_global(desde), h.to_global(hacia), Vector3.UP)


func _tecla(k: Key) -> void:
	var e := InputEventKey.new()
	e.keycode = k
	e.pressed = true
	get_root().push_input(e)


func _clic(b: MouseButton) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = b
	e.pressed = true
	e.position = Vector2(800, 450)
	get_root().push_input(e)


func _muebles() -> Dictionary:
	return _viv.muebles_de(str(_red.mi_casa_en(PID)["id"]))


func _arranca() -> void:
	await process_frame
	var token := OS.get_environment("NAVES_TOKEN")
	var nombre := OS.get_environment("NAVES_NOMBRE")

	print("=== Conexion ===")
	var conectado := await _espera_hasta(func(): return _red.is_connected_to_host, 300)
	comprueba("se conecta al servidor de prueba", conectado, str(_red.server_url))
	if not conectado:
		_fin()
		return
	_red.deco_result.connect(func(info): _resultados.append(info))
	_red.send_json({"type": "c_auth", "name": nombre, "password": "BancoDeco123", "token": token})
	var listo := await _espera_hasta(func(): return _red.deco_lista.size() > 0 and not _red.mi_casa_en(PID).is_empty(), 400)
	comprueba("recibe el catalogo", _red.deco_lista.size() >= 150, str(_red.deco_lista.size()))
	comprueba("y reconoce su casa como suya", listo and bool(_red.mi_casa_en(PID).get("mio")))
	if not listo:
		_fin()
		return
	var casa: Dictionary = _red.mi_casa_en(PID)
	comprueba("la casa llega con el mueble que ya tenia", (casa["objetos"] as Array).size() == 1, str((casa["objetos"] as Array).size()))

	# --- La casa y el modo, montados como en el juego ---
	_planeta = PlanetaFalso.new()
	_planeta.player_id = PID
	_planeta.position = Vector3(40321.0, 12000.0, -33000.0)
	get_root().add_child(_planeta)
	_viv = Vivienda.new()
	_planeta.add_child(_viv)
	_planeta.planet_housing = _viv
	_viv.planet_id = PID
	_viv.setup(7000.0, _red.get_houses_for_planet(PID))
	_cam = Camera3D.new()
	get_root().add_child(_cam)
	_cam.make_current()
	var dir := Vector3(float(casa["nx"]), float(casa["ny"]), float(casa["nz"])).normalized()
	_cam.global_position = _planeta.global_position + dir * (float(casa["deckRadius"]) + 5.0)
	await process_frame
	_viv._process(0.6)
	await process_frame
	var h: Node3D = _viv.nodo_de_casa(str(casa["id"]))
	comprueba("la casa se dibuja con su mueble", h != null and _muebles().size() == 1)
	if h == null:
		_fin()
		return

	_pilot = PilotoFalso.new()
	get_root().add_child(_pilot)
	_pilot.global_position = h.global_position + h.global_transform.basis.y
	_modo = DecoModo.new()
	get_root().add_child(_modo)
	_modo.setup(_pilot, _planeta, null)
	_modo.camara_forzada = _cam
	await process_frame
	_modo.alterna()
	comprueba("entra en el modo de decoracion", _modo.estado == "editar")

	print("")
	print("=== Colocar ===")
	_modo.inicia_colocacion("mesa")
	_mira(Vector3(0, 1.7, 2.5), Vector3(2, 0, 0.5))
	_modo._process(0.016)
	comprueba("el fantasma sale verde", bool(_modo.ultima.get("ok")), str(_modo.ultima))
	var pos_esperada: Dictionary = _modo.ultima.duplicate()
	comprueba("confirmar envia la peticion", _modo.confirma())
	comprueba("y mientras contesta no acepta otra", _modo.esperando and not _modo.confirma())
	var r := await _pide_resultado()
	comprueba("el servidor la acepta", bool(r.get("ok")), str(r))
	comprueba("y la coloca donde decia el fantasma",
		bool(r.get("ok")) and absf(float(r["obj"]["x"]) - float(pos_esperada["x"])) < 1e-6
		and absf(float(r["obj"]["z"]) - float(pos_esperada["z"])) < 1e-6)
	await _espera_hasta(func(): return _muebles().size() == 2, 120)
	comprueba("aparece dibujada en la casa", _muebles().size() == 2, str(_muebles().size()))
	await process_frame
	comprueba("una sola vez", h.get_node("Muebles").get_child_count() == 2, str(h.get_node("Muebles").get_child_count()))
	comprueba("y sigue en modo colocar para poner mas", _modo.estado == "colocando" and not _modo.esperando)
	var mesa_id := str(r["obj"]["id"])

	print("")
	print("=== Lo que el servidor rechaza no aparece ===")
	_red.send_deco_place("sofa", -2.0, 0.1, 0.0)   # pisando a medias el sofa que ya hay
	r = await _pide_resultado()
	comprueba("el servidor rechaza pisar a medias", not bool(r.get("ok")) and str(r.get("motivo")) == "ocupado", str(r))
	await process_frame
	comprueba("y no se dibuja nada nuevo", _muebles().size() == 2)
	_red.send_deco_place("fuente", 0.0, 0.0, 0.0)    # de exterior, dentro de la casa
	r = await _pide_resultado()
	comprueba("ni una pieza de exterior dentro", not bool(r.get("ok")) and str(r.get("motivo")) == "solo_exterior", str(r))
	comprueba("el fantasma rojo ni siquiera se envia",
		(func():
			_mira(Vector3(0, 1.7, 2.5), Vector3(-2, 0, 0.1))
			_modo._process(0.016)
			return not bool(_modo.ultima.get("ok")) and not _modo.confirma()).call())

	print("")
	print("=== Una pieza de pared ===")
	_modo.atras()
	_modo.inicia_colocacion("tapiz_desierto")
	_mira(Vector3(1.0, 1.6, 1.0), Vector3(1.5, 1.5, -3.3))
	_modo._process(0.016)
	comprueba("apunta al muro y el fantasma es valido", bool(_modo.ultima.get("ok")), str(_modo.ultima))
	_modo.confirma()
	r = await _pide_resultado()
	comprueba("el servidor lo pega al muro", bool(r.get("ok")) and float(r["obj"]["z"]) < -3.2, str(r))
	var tapiz_id := str(r["obj"]["id"])
	await _espera_hasta(func(): return _muebles().size() == 3, 120)
	comprueba("y se dibuja en el muro", _muebles().size() == 3)

	print("")
	print("=== Mover ===")
	_modo.atras()
	_mira(Vector3(0, 1.7, 2.5), Vector3(2.0, 0.3, 0.5))
	_modo._process(0.016)
	comprueba("apuntar a la mesa la selecciona", _modo.seleccionado_id == mesa_id, _modo.seleccionado_id)
	_modo.agarra()
	comprueba("[G] la agarra", _modo.estado == "moviendo")
	_mira(Vector3(0, 1.7, 2.5), Vector3(-2.0, 0, 0.8))
	_modo._process(0.016)
	var nueva: Dictionary = _modo.ultima.duplicate()
	comprueba("el fantasma se pone en el sitio nuevo", bool(nueva.get("ok")), str(nueva))
	_modo.confirma()
	r = await _pide_resultado()
	comprueba("el servidor acepta mover", bool(r.get("ok")) and str(r.get("op")) == "move", str(r))
	await _espera_hasta(func(): return _muebles().has(mesa_id) and (_muebles()[mesa_id] as Node3D).visible \
		and absf((_muebles()[mesa_id] as Node3D).position.x - float(nueva["x"])) < 1e-4, 120)
	comprueba("la mesa se ve en su sitio nuevo y visible",
		_muebles().has(mesa_id) and (_muebles()[mesa_id] as Node3D).visible
		and absf((_muebles()[mesa_id] as Node3D).position.x - float(nueva["x"])) < 1e-4)
	comprueba("solo hay una mesa", _muebles().size() == 3, str(_muebles().size()))
	comprueba("y el modo vuelve a editar", _modo.estado == "editar")

	print("")
	print("=== Quitar ===")
	_mira(Vector3(0, 1.7, 2.5), Vector3(1.0, 1.5, -3.3))
	_modo._process(0.016)
	comprueba("apuntar al tapiz lo selecciona", _modo.seleccionado_id == tapiz_id, _modo.seleccionado_id)
	_modo.quita_seleccionado()
	r = await _pide_resultado()
	comprueba("el servidor acepta quitarlo", bool(r.get("ok")) and str(r.get("op")) == "remove", str(r))
	await _espera_hasta(func(): return not _muebles().has(tapiz_id), 120)
	comprueba("y desaparece de la casa", not _muebles().has(tapiz_id) and _muebles().size() == 2)
	comprueba("y de los datos", (_red.mi_casa_en(PID)["objetos"] as Array).size() == 2)

	print("")
	print("=== Rotar y mover con giro ===")
	_modo.inicia_colocacion("silla")
	_modo.rota(PI / 2.0)
	_mira(Vector3(0, 1.7, 2.5), Vector3(-3.8, 0, 1.5))
	_modo._process(0.016)
	var esperado_giro := float(_modo.ultima.get("giro", 99.0))
	_modo.confirma()
	r = await _pide_resultado()
	comprueba("una silla girada un cuarto de vuelta", bool(r.get("ok")) and absf(float(r["obj"]["giro"]) - esperado_giro) < 1e-6
		and absf(absf(float(r["obj"]["giro"])) - PI / 2.0) < 1e-3, str(r))
	_modo.sale()

	print("")
	print("=== Con teclas y raton de verdad (por el camino de la entrada) ===")
	await process_frame
	_tecla(KEY_B)
	comprueba("[B] entra en el modo y abre el catalogo", _modo.estado == "editar" and _modo._panel.visible)
	var idx := -1
	for i in range(_modo._lista.item_count):
		if str(_modo._lista.get_item_metadata(i)) == "planta":
			idx = i
	comprueba("la planta esta en la lista", idx >= 0)
	_modo._lista.select(idx)
	_modo._lista.item_activated.emit(idx)
	comprueba("doble clic en la lista empieza a colocarla", _modo.estado == "colocando" and _modo.tipo_actual == "planta" and not _modo._panel.visible)
	comprueba("nace de cara a la puerta", absf(absf(_modo.giro) - PI) < 1e-6, str(_modo.giro))
	var g0: float = _modo.giro
	_tecla(KEY_Z)
	_tecla(KEY_Q)
	_tecla(KEY_Z)
	comprueba("[Z]/[Q] giran un paso neto", absf(wrapf(_modo.giro - g0 - _modo.PASO_GIRO, -PI, PI)) < 1e-5, str(_modo.giro))
	_clic(MOUSE_BUTTON_WHEEL_UP)
	comprueba("la rueda gira", absf(wrapf(_modo.giro - g0, -PI, PI)) < 1e-5, str(_modo.giro))
	_mira(Vector3(0, 1.7, 2.5), Vector3(3.2, 0, 2.0))
	_modo._process(0.016)
	var antes_n := _muebles().size()
	_clic(MOUSE_BUTTON_LEFT)
	r = await _pide_resultado()
	comprueba("clic izquierdo coloca la planta", bool(r.get("ok")) and str(r.get("op")) == "place", str(r))
	var planta_id := str(r["obj"]["id"]) if bool(r.get("ok")) else ""
	await _espera_hasta(func(): return _muebles().size() == antes_n + 1, 120)
	comprueba("y se dibuja", _muebles().has(planta_id))
	_clic(MOUSE_BUTTON_RIGHT)
	comprueba("clic derecho vuelve a editar", _modo.estado == "editar")
	_mira(Vector3(0, 1.7, 2.5), Vector3(float(r["obj"]["x"]), 0.4, float(r["obj"]["z"])))
	_modo._process(0.016)
	comprueba("apuntar a la planta la selecciona", _modo.seleccionado_id == planta_id, _modo.seleccionado_id)
	_tecla(KEY_G)
	comprueba("[G] la agarra", _modo.estado == "moviendo")
	_mira(Vector3(0, 1.7, 2.5), Vector3(3.0, 0, -0.6))
	_modo._process(0.016)
	var destino: Dictionary = _modo.ultima.duplicate()
	_clic(MOUSE_BUTTON_LEFT)
	r = await _pide_resultado()
	comprueba("clic la deja en el sitio nuevo", bool(r.get("ok")) and str(r.get("op")) == "move"
		and absf(float(r["obj"]["x"]) - float(destino.get("x", 99.0))) < 1e-6, str(r))
	await _espera_hasta(func(): return _muebles().has(planta_id) and (_muebles()[planta_id] as Node3D).visible, 120)
	comprueba("la planta esta visible en su sitio nuevo", _muebles().has(planta_id) and (_muebles()[planta_id] as Node3D).visible)
	_mira(Vector3(0, 1.7, 2.5), Vector3(float(destino["x"]), 0.4, float(destino["z"])))
	_modo._process(0.016)
	_tecla(KEY_X)
	r = await _pide_resultado()
	comprueba("[X] la quita", bool(r.get("ok")) and str(r.get("op")) == "remove", str(r))
	await _espera_hasta(func(): return not _muebles().has(planta_id), 120)
	comprueba("y desaparece", not _muebles().has(planta_id) and _muebles().size() == antes_n)
	_tecla(KEY_ESCAPE)
	comprueba("[Esc] sale del modo", _modo.estado == "")

	print("")
	print("=== Apilar: una planta sobre una mesa ===")
	_modo.sale()
	_modo.estado = "editar"
	_modo.inicia_colocacion("mesa")
	_modo.giro = 0.0
	_mira(Vector3(0, 1.7, 3.0), Vector3(3.2, 0, 1.0))
	_modo._process(0.016)
	comprueba("la mesa se puede poner", bool(_modo.ultima.get("ok")), str(_modo.ultima))
	_modo.confirma()
	r = await _pide_resultado()
	var mesa2 := str(r["obj"]["id"]) if bool(r.get("ok")) else ""
	comprueba("el servidor acepta la mesa", bool(r.get("ok")), str(r))
	await _espera_hasta(func(): return _muebles().has(mesa2), 120)

	# Apuntar al borde de la tapa: el fantasma se corre para que el baul quepa entero.
	_modo.atras()
	_modo.inicia_colocacion("baul")
	_modo.giro = 0.0
	_mira(Vector3(0, 1.7, 3.0), Vector3(3.7, 0.77, 1.0))
	_modo._process(0.016)
	comprueba("un baul apuntado al borde de la mesa queda DONDE se apunta, sobresaliendo (sin anclajes)", bool(_modo.ultima.get("ok")) and str(_modo.ultima.get("sobre", "")) == mesa2 and absf(float(_modo.ultima.get("x", 9.0)) - 3.7) < 0.03, str(_modo.ultima))

	_modo.atras()
	_modo.inicia_colocacion("planta")
	_modo.giro = 0.0
	# Se apunta a la tapa de la mesa: el rayo llega ahi antes que al suelo.
	_mira(Vector3(0, 1.7, 3.0), Vector3(3.2, 0.77, 1.0))
	_modo._process(0.016)
	comprueba("el fantasma de la planta sale verde sobre la mesa", bool(_modo.ultima.get("ok")), str(_modo.ultima))
	comprueba("y sabe que va apoyada, a la altura de la tapa", str(_modo.ultima.get("sobre", "")) == mesa2 and absf(float(_modo.ultima.get("y", 0.0)) - 0.77) < 0.01, str(_modo.ultima))
	var fant: Node3D = _modo._fantasma
	comprueba("el fantasma esta dibujado a esa altura", fant != null and absf(fant.position.y - 0.77) < 0.01, str(fant.position if fant else "sin fantasma"))
	_modo.confirma()
	r = await _pide_resultado()
	var planta2 := str(r["obj"]["id"]) if bool(r.get("ok")) else ""
	comprueba("el servidor la deja apoyada en la mesa", bool(r.get("ok")) and str(r["obj"].get("sobre", "")) == mesa2, str(r))
	await _espera_hasta(func(): return _muebles().has(planta2), 120)
	comprueba("la planta se dibuja SOBRE la mesa", _muebles().has(planta2) and absf((_muebles()[planta2] as Node3D).position.y - 0.77) < 0.01)

	# Apuntar al borde: el fantasma se recoloca para que quepa, no sale rojo por centimetros.
	_modo.atras()
	_modo.inicia_colocacion("baul")
	_modo.giro = 0.0
	_mira(Vector3(0, 1.7, 3.0), Vector3(3.2, 1.16, 1.0))
	_modo._process(0.016)
	comprueba("un baul apuntado a la planta se apila encima de ella (sobre cualquier cosa)", bool(_modo.ultima.get("ok", false)) and str(_modo.ultima.get("sobre", "")) == planta2, str(_modo.ultima))
	_modo.atras()

	print("")
	print("=== Lo de encima viaja con la mesa ===")
	_mira(Vector3(0, 1.7, 3.0), Vector3(3.9, 0.4, 1.0))
	_modo._process(0.016)
	comprueba("apuntar a la mesa (no a la planta) la selecciona", _modo.seleccionado_id == mesa2, _modo.seleccionado_id)
	_modo.agarra()
	comprueba("al agarrarla, tambien se oculta lo que lleva encima", not (_muebles()[planta2] as Node3D).visible and not (_muebles()[mesa2] as Node3D).visible)
	_mira(Vector3(0, 1.7, 3.0), Vector3(3.2, 0, -1.0))
	_modo._process(0.016)
	_modo.confirma()
	r = await _pide_resultado()
	comprueba("el servidor acepta mover la mesa", bool(r.get("ok", false)) and str(r.get("op")) == "move" and (r.get("hijos", []) as Array).size() == 1, str(r))
	await _espera_hasta(func(): return _muebles().has(planta2) and (_muebles()[planta2] as Node3D).visible and absf((_muebles()[planta2] as Node3D).position.z - float(r["obj"]["z"])) < 0.6, 180)
	var np: Node3D = _muebles()[planta2]
	var nm: Node3D = _muebles()[mesa2]
	comprueba("la planta llega con la mesa, visible y a su altura", np.visible and nm.visible and absf(np.position.y - 0.77) < 0.01 and absf(np.position.z - nm.position.z) < 0.6, "planta %s mesa %s" % [np.position, nm.position])

	print("")
	print("=== Quitar: primero lo de arriba ===")
	_mira(Vector3(0, 1.7, 3.0), Vector3(3.9, 0.4, -1.0))
	_modo._process(0.016)
	comprueba("se selecciona la mesa", _modo.seleccionado_id == mesa2, _modo.seleccionado_id)
	_modo.quita_seleccionado()
	r = await _pide_resultado()
	comprueba("con la planta encima no se quita", not bool(r.get("ok", true)) and str(r.get("motivo")) == "tiene_encima", str(r))
	comprueba("y sigue dibujada", _muebles().has(mesa2))
	_mira(Vector3(0, 1.7, 3.0), Vector3(3.2, 1.2, -1.0))
	_modo._process(0.016)
	comprueba("apuntar arriba selecciona la planta", _modo.seleccionado_id == planta2, _modo.seleccionado_id)
	_modo.quita_seleccionado()
	r = await _pide_resultado()
	comprueba("la planta se quita", bool(r.get("ok")), str(r))
	await _espera_hasta(func(): return not _muebles().has(planta2), 120)
	_mira(Vector3(0, 1.7, 3.0), Vector3(3.9, 0.4, -1.0))
	_modo._process(0.016)
	_modo.quita_seleccionado()
	r = await _pide_resultado()
	comprueba("y ahora si la mesa", bool(r.get("ok")), str(r))
	await _espera_hasta(func(): return not _muebles().has(mesa2), 120)
	_modo.sale()

	# El estado final que ve el cliente.
	var finales: Array = []
	for o in (_red.mi_casa_en(PID)["objetos"] as Array):
		finales.append(o)
	print("FINAL " + JSON.stringify(finales))
	_fin()
